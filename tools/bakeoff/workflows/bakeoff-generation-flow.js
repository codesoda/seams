// Generation-only half of a split bake-off. The coordinator must run the
// registered deterministic validator before passing these candidates to
// bakeoff-flow.js with preGeneratedCandidates + preJudgeEvidence.
/* global args, agent, parallel, phase, log */
export const meta = {
  name: 'bakeoff_generation',
  description: 'Generate blinded bake-off candidates for external deterministic validation',
  phases: [{ title: 'Generate' }],
};

let cfg = args;
if (typeof cfg === 'string') cfg = JSON.parse(cfg);
if (!cfg || !Array.isArray(cfg.tasks) || !Array.isArray(cfg.variants)) {
  throw new Error('bakeoff config missing');
}
if (cfg.variants.some((variant) => Array.isArray(variant.pipeline))) {
  throw new Error('generation-only split flow does not support pipeline variants; use the full bakeoff flow');
}
const blindDir = cfg.resultsDir + '/blind';
const auditDir = cfg.auditDir || null;
const workspaceRoot = cfg.workspaceRoot || null;
const cells = [];
for (const task of cfg.tasks) {
  for (let s = 0; s < cfg.samplesPerCell; s++) {
    for (const variant of cfg.variants) cells.push({ variant, task, sample: s + 1 });
  }
}
const mapping = cells.map((cell, i) => ({
  candidate: 'candidate-' + (i + 1),
  file: blindDir + '/candidate-' + (i + 1) + '.md',
  variant: cell.variant.id,
  variantLabel: cell.variant.label,
  task: cell.task.id,
  sample: cell.sample,
}));

phase('Generate');
const generationJobs = [];
for (let i = 0; i < mapping.length; i++) {
  const pipeline = cells[i].variant.pipeline;
  const passes = Array.isArray(pipeline) ? pipeline.filter((step) => !step.merge) : [cells[i].variant];
  const merges = Array.isArray(pipeline) ? pipeline.filter((step) => step.merge) : [];
  if (Array.isArray(pipeline) && (passes.length === 0 || merges.length !== 1)) {
    throw new Error('pipeline variant ' + cells[i].variant.id + ' must have generator pass(es) and exactly one merge step');
  }
  for (let p = 0; p < passes.length; p++) {
    generationJobs.push({
      cellIndex: i,
      passIndex: p,
      step: passes[p],
      file: Array.isArray(pipeline)
        ? cfg.resultsDir + '/pipeline/' + mapping[i].candidate + '/pass-' + (p + 1) + '.md'
        : mapping[i].file,
    });
  }
}
const generationResults = await parallel(generationJobs.map((job) => () => {
  const m = mapping[job.cellIndex];
  const cell = cells[job.cellIndex];
  return agent([
    'You are generating one candidate artifact for a blind evaluation.',
    '',
    '1. Read the task file: ' + cell.task.file,
    '2. Read your variant briefing file: ' + cell.variant.file,
    '   This briefing is your ONLY authority for style and approach.',
    '3. Do the task exactly as the task file specifies, following every rule in it.',
    '4. Write the complete artifact to: ' + job.file,
    '   (create parent directories if needed)',
    ...(workspaceRoot
      ? [
          '5. Use this candidate-specific workspace and no other candidate workspace: ' + workspaceRoot + '/' + m.candidate,
          ...(auditDir ? ['6. Write task-requested mechanical audit evidence to: ' + auditDir + '/' + m.candidate + '.json'] : []),
        ]
      : []),
    '',
    'Timing protocol (do these exactly):',
    '- FIRST action, before reading anything: run `date -u +%s` via bash and remember the value as STARTED.',
    '- LAST action, after writing the artifact: run `date -u +%s` again as FINISHED, then write',
    '  {"started_epoch": STARTED, "finished_epoch": FINISHED} as JSON to ' + job.file.replace(/\.md$/, '.meta.json'),
    '',
    'Do not read other candidate or pipeline-pass files under ' + cfg.resultsDir + '.',
    ...(workspaceRoot ? ['Do not read or modify another candidate workspace under ' + workspaceRoot + '.'] : []),
    ...(auditDir ? ['Do not read another candidate audit under ' + auditDir + '.'] : []),
    'Do not mention or hint at the briefing in the artifact.',
    'When done, reply with exactly: WROTE ' + job.file,
  ].join('\n'), {
    label: 'gen ' + m.candidate + ' p' + (job.passIndex + 1),
    tier: cfg.generatorTier,
    ...(job.step.model ? { model: job.step.model } : {}),
    ...(job.step.thinking ? { thinking: job.step.thinking } : {}),
  });
}));
const generationOk = generationJobs.map((job, i) =>
  typeof generationResults[i] === 'string' && generationResults[i].includes('WROTE ' + job.file)
);
const mergeJobs = [];
const directOk = new Set();
for (let i = 0; i < mapping.length; i++) {
  const jobs = generationJobs.map((job, j) => ({ ...job, ok: generationOk[j] })).filter((job) => job.cellIndex === i);
  if (jobs.some((job) => !job.ok)) continue;
  const pipeline = cells[i].variant.pipeline;
  if (!Array.isArray(pipeline)) { directOk.add(i); continue; }
  mergeJobs.push({ cellIndex: i, passes: jobs, step: pipeline.find((entry) => entry.merge) });
}
const mergeResults = await parallel(mergeJobs.map((job) => () => {
  const m = mapping[job.cellIndex];
  return agent([
    'You are the merge stage for one blinded review candidate.',
    'Read only these pass files:',
    ...job.passes.map((pass) => '- ' + pass.file),
    'Write the merged candidate to ' + m.file + ' and its timing sidecar.',
    'Do not read any other candidate, task, key, fixture, or result.',
    'Reply with exactly: WROTE ' + m.file,
  ].join('\n'), {
    label: 'merge ' + m.candidate,
    tier: cfg.generatorTier,
    ...(job.step.model ? { model: job.step.model } : {}),
    ...(job.step.thinking ? { thinking: job.step.thinking } : {}),
  });
}));
const mergedOk = new Set(mergeJobs
  .filter((job, i) => typeof mergeResults[i] === 'string' && mergeResults[i].includes('WROTE ' + mapping[job.cellIndex].file))
  .map((job) => job.cellIndex));
const written = mapping.filter((_, i) => directOk.has(i) || mergedOk.has(i));
if (written.length !== mapping.length && cfg.requireAllCandidates) {
  throw new Error((mapping.length - written.length) + ' generation pipeline(s) failed; requireAllCandidates is set');
}
if (written.length === 0) throw new Error('all generations failed');
if (written.length < mapping.length) log('WARN: judging must exclude ' + (mapping.length - written.length) + ' failed candidates');
return { ok: written.length === mapping.length, name: cfg.name, generated: written.length, candidates: written.map((m) => m.candidate) };
