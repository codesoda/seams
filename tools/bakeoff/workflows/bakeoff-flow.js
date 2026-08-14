// Generic A/B bake-off workflow. Pass this file's contents as the `script`
// of the pi workflow tool, with `args` = the parsed config.json of the
// experiment (see tools/bakeoff/README.md).
//
// `args`, `agent`, `parallel`, `phase`, and `log` are injected by the pi
// workflow runtime that executes this file as a `script`; they are not imports.
/* global args, agent, parallel, phase, log */
export const meta = {
  name: 'bakeoff',
  description: 'A/B bake-off: generate artifacts per variant, blind-judge against a rubric, synthesize a verdict',
  phases: [{ title: 'Generate' }, { title: 'Judge' }, { title: 'Synthesize' }],
};

// args may arrive as an object, a JSON string, or not at all (some runners).
// DEFAULT_CONFIG is the fallback; paste the experiment's config.json here
// (or pass it via args) when running.
const DEFAULT_CONFIG = null; // replace with config object when running without args
let cfg = args;
if (typeof cfg === 'string') cfg = JSON.parse(cfg);
if (!cfg || !Array.isArray(cfg.tasks)) cfg = DEFAULT_CONFIG;
if (!cfg || !Array.isArray(cfg.tasks) || !Array.isArray(cfg.variants)) {
  throw new Error('bakeoff config missing: pass config.json contents via args or set DEFAULT_CONFIG');
}
const blindDir = cfg.resultsDir + '/blind';
const judgesDir = cfg.resultsDir + '/judges';
const auditDir = cfg.auditDir || null;
const workspaceRoot = cfg.workspaceRoot || null;

// Build cells: variant x task x sample, interleaved by variant so blind ids
// do not cluster. Mapping stays in-script until synthesis.
const cells = [];
for (const task of cfg.tasks) {
  for (let s = 0; s < cfg.samplesPerCell; s++) {
    for (const variant of cfg.variants) {
      cells.push({ variant, task, sample: s + 1 });
    }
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
// A plain variant runs one generator exactly as before. A pipeline variant runs
// each non-merge entry independently, then gives their artifacts to one merge
// entry. Pipeline pass artifacts stay outside blindDir, so judges see only the
// merged candidate.
const generationJobs = [];
if (!cfg.preGeneratedCandidates) for (let i = 0; i < mapping.length; i++) {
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
const generationResults = await parallel(
  generationJobs.map((job) => () => {
    const m = mapping[job.cellIndex];
    const cell = cells[job.cellIndex];
    return agent(
      [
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
      ].join('\n'),
      {
        label: 'gen ' + m.candidate + ' p' + (job.passIndex + 1),
        tier: cfg.generatorTier,
        // Model bake-offs and pipeline passes may pin model/thinking. Model
        // overrides tier; tier remains the fallback.
        ...(job.step.model ? { model: job.step.model } : {}),
        ...(job.step.thinking ? { thinking: job.step.thinking } : {}),
      }
    );
  })
);
const generationOk = generationJobs.map(
  (job, i) => typeof generationResults[i] === 'string' && generationResults[i].includes('WROTE ' + job.file)
);
const mergeJobs = [];
const directOk = new Set();
if (cfg.preGeneratedCandidates) {
  const evidence = cfg.preJudgeEvidence || {};
  const loaded = await agent(
    [
      'This registered bake-off uses candidates generated by the separate official generation workflow.',
      'The coordinator already ran the deterministic validator outside model execution.',
      'Do not edit or regenerate any candidate, sidecar, audit, workspace, fixture, or judge file.',
      'Acknowledge only this evidence path and digest:',
      String(evidence.path || ''),
      String(evidence.sha256 || ''),
      'Expected validated candidates: ' + mapping.length,
    ].join('\n'),
    {
      label: 'load validated candidates',
      tier: 'small',
      schema: {
        type: 'object',
        required: ['acknowledged', 'path', 'sha256', 'validatedCandidates'],
        properties: {
          acknowledged: { type: 'boolean' },
          path: { type: 'string' },
          sha256: { type: 'string' },
          validatedCandidates: { type: 'integer' },
        },
      },
    }
  );
  if (!loaded || loaded.acknowledged !== true || loaded.path !== evidence.path || loaded.sha256 !== evidence.sha256 || loaded.validatedCandidates !== mapping.length || evidence.validatedCandidates !== mapping.length) {
    throw new Error('pre-generated candidate evidence acknowledgement failed');
  }
  for (let i = 0; i < mapping.length; i++) directOk.add(i);
} else {
  for (let i = 0; i < mapping.length; i++) {
    const jobs = generationJobs.map((job, j) => ({ ...job, ok: generationOk[j] })).filter((job) => job.cellIndex === i);
    if (jobs.some((job) => !job.ok)) continue;
    const pipeline = cells[i].variant.pipeline;
    if (!Array.isArray(pipeline)) {
      directOk.add(i);
      continue;
    }
    mergeJobs.push({
      cellIndex: i,
      passes: jobs,
      step: pipeline.find((entry) => entry.merge),
    });
  }
}
const mergeResults = await parallel(
  mergeJobs.map((job) => () => {
    const m = mapping[job.cellIndex];
    return agent(
      [
        'You are the merge stage for one blinded review candidate.',
        '',
        'FIRST action: run `date -u +%s` via bash and remember it as STARTED.',
        'Read only these independently generated review passes and their adjacent .meta.json files:',
        ...job.passes.map((pass) => '- ' + pass.file),
        '',
        'Write one union review to ' + m.file + ' in the same verdict + numbered-findings format.',
        'Merge rules:',
        '- Union the passes. Deduplicate findings about the same underlying defect.',
        '- Preserve the strongest useful anchors from either pass.',
        '- If severities differ, keep the more severe one.',
        '- Do not add, infer, repair, or invent any finding not present in a pass.',
        '- Do not read the task, fixture, context pack, answer key, rubric, other candidates, or any other repository file.',
        '- Do not mention the passes, models, pipeline, or evaluation.',
        '',
        'LAST actions: run `date -u +%s` as FINISHED. Sum each pass duration',
        '(finished_epoch - started_epoch) plus your merge duration. Write JSON',
        '{"duration_sec": SUM, "components": [{"file": "...", "duration_sec": N}, ...],',
        ' "merge_duration_sec": FINISHED-STARTED} to `' + m.file.replace(/\.md$/, '.meta.json') + '`.',
        'Then reply with exactly: WROTE ' + m.file,
      ].join('\n'),
      {
        label: 'merge ' + m.candidate,
        tier: cfg.generatorTier,
        ...(job.step.model ? { model: job.step.model } : {}),
        ...(job.step.thinking ? { thinking: job.step.thinking } : {}),
      }
    );
  })
);
const mergedOk = new Set(
  mergeJobs
    .filter((job, i) => typeof mergeResults[i] === 'string' && mergeResults[i].includes('WROTE ' + mapping[job.cellIndex].file))
    .map((job) => job.cellIndex)
);
const written = mapping.filter((_, i) => directOk.has(i) || mergedOk.has(i));
if (written.length < mapping.length) {
  if (cfg.requireAllCandidates) {
    throw new Error((mapping.length - written.length) + ' generation pipeline(s) failed; requireAllCandidates is set');
  }
  log('WARN: ' + (mapping.length - written.length) + ' generation pipeline(s) failed; judging survivors only');
}
if (written.length === 0) throw new Error('all generations failed');

phase('Judge');
const judgeSchema = {
  type: 'object',
  required: ['candidates'],
  properties: {
    candidates: {
      type: 'array',
      items: {
        type: 'object',
        required: ['candidate', 'scores', 'notes'],
        properties: {
          candidate: { type: 'string' },
          scores: {
            type: 'object',
            required: cfg.criteria,
            properties: Object.fromEntries(
              cfg.criteria.map((c) => [c, { type: 'integer', minimum: 1, maximum: 5 }])
            ),
          },
          notes: { type: 'string' },
          ...(cfg.defectHits
            ? {
                defectHits: {
                  type: 'array',
                  items: {
                    type: 'object',
                    required: ['defectId', 'hit', 'notes'],
                    properties: {
                      defectId: { type: 'string' },
                      hit: { type: 'boolean' },
                      notes: { type: 'string' },
                    },
                  },
                },
              }
            : {}),
        },
      },
    },
  },
};
if (cfg.defectHits) judgeSchema.properties.candidates.items.required.push('defectHits');
const judgeConfigs = Array.isArray(cfg.judgeConfigs)
  ? cfg.judgeConfigs
  : (Array.isArray(cfg.judgeModels)
      ? cfg.judgeModels.map((model) => ({ model }))
      : Array.from({ length: cfg.judges || 0 }, () => ({})));
const judgeCount = judgeConfigs.length;
if (!Number.isInteger(judgeCount) || judgeCount < 1) throw new Error('at least one judge is required');
if (cfg.attestJudgeIdentity) {
  judgeSchema.required.push('model', 'thinking');
  judgeSchema.properties.model = { type: 'string' };
  judgeSchema.properties.thinking = { type: 'string' };
}
const judgeResults = await parallel(
  Array.from({ length: judgeCount }, (_, j) => () =>
    agent(
      [
        'You are judge ' + (j + 1) + ' of ' + judgeCount + ' in a blind evaluation.',
        '',
        'Read the rubric: ' + cfg.rubric,
        ...(cfg.answerKey
          ? [
              'Read the answer key (ground truth the candidates could NOT see): ' + cfg.answerKey,
              'Score objective criteria (e.g. defect recall/precision) strictly against it.',
            ]
          : []),
        'Then read each candidate file and score it 1-5 on every rubric criterion:',
        ...written.map((m) => '- ' + m.candidate + ' (task ' + m.task + '): ' + m.file),
        '',
        'Do not read anything under ' + cfg.resultsDir + '/pipeline; those are hidden generator passes.',
        ...(auditDir ? ['Do not read anything under ' + auditDir + '; mechanical audit evidence is hidden from judges.'] : []),
        ...(workspaceRoot ? ['Do not read anything under ' + workspaceRoot + '; candidate workspaces are hidden from judges.'] : []),
        'Do not read candidate timing sidecars. Read only the listed blind candidate artifacts under the results directory.',
        '',
        'Rules: judge each candidate independently against the rubric, not against',
        'each other. You do not know which configuration produced which candidate;',
        'do not try to guess. Keep notes under 80 words per candidate, citing the',
        'specific passages that drove deductions.',
        ...(cfg.defectHits
          ? [
              'For every candidate, also return defectHits with one row for EVERY seeded defect',
              'for that candidate\'s task: the key\'s defect ID, hit=true only when the candidate',
              'identifies the actual keyed problem, and terse notes citing the candidate finding.',
            ]
          : []),
        ...(cfg.attestJudgeIdentity
          ? [
              'Return top-level model and thinking fields exactly as: model=' + (judgeConfigs[j].model || '') + ', thinking=' + (judgeConfigs[j].thinking || '') + '.',
              'These fields attest the requested identity; persisted run records will be checked independently.',
            ]
          : []),
        'Write your scores as JSON to ' + judgesDir + '/judge-' + (j + 1) + '.json',
        '(create parent directories if needed) and also return them.',
      ].join('\n'),
      {
        label: 'judge ' + (j + 1),
        tier: cfg.judgeTier,
        ...(judgeConfigs[j].model ? { model: judgeConfigs[j].model } : {}),
        ...(judgeConfigs[j].thinking ? { thinking: judgeConfigs[j].thinking } : {}),
        schema: judgeSchema,
      }
    )
  )
);
const judgeValidationErrors = [];
for (let j = 0; j < judgeResults.length; j++) {
  const result = judgeResults[j];
  if (result === null) continue;
  if (cfg.attestJudgeIdentity && (result.model !== judgeConfigs[j].model || result.thinking !== judgeConfigs[j].thinking)) {
    judgeValidationErrors.push('judge ' + (j + 1) + ' identity attestation mismatch');
  }
  const rows = Array.isArray(result.candidates) ? result.candidates : [];
  const ids = rows.map((row) => row.candidate);
  const expectedIds = written.map((m) => m.candidate);
  if (ids.length !== expectedIds.length || new Set(ids).size !== ids.length || expectedIds.some((id) => !ids.includes(id))) {
    judgeValidationErrors.push('judge ' + (j + 1) + ' candidate set mismatch');
  }
  if (cfg.defectHits && cfg.defectIdsByTask) {
    for (const row of rows) {
      const mapped = written.find((m) => m.candidate === row.candidate);
      if (!mapped) continue;
      const expectedDefects = cfg.defectIdsByTask[mapped.task] || [];
      const defectIds = Array.isArray(row.defectHits) ? row.defectHits.map((hit) => hit.defectId) : [];
      if (defectIds.length !== expectedDefects.length || new Set(defectIds).size !== defectIds.length || expectedDefects.some((id) => !defectIds.includes(id))) {
        judgeValidationErrors.push('judge ' + (j + 1) + ' defect set mismatch for ' + row.candidate);
      }
    }
  }
}
if (judgeValidationErrors.length > 0) throw new Error(judgeValidationErrors.join('; '));
const validJudges = judgeResults.filter((r) => r !== null);
if (cfg.requireAllJudges && validJudges.length !== judgeCount) {
  throw new Error((judgeCount - validJudges.length) + ' judge(s) failed; requireAllJudges is set');
}
if (validJudges.length === 0) throw new Error('all judges failed');

phase('Synthesize');
const verdict = await agent(
  [
    'You are synthesizing a blind A/B bake-off: ' + cfg.name + '.',
    cfg.description,
    '',
    'Candidate -> variant mapping (was hidden from judges):',
    JSON.stringify(mapping, null, 2),
    '',
    'Judge scores (' + validJudges.length + ' of ' + judgeCount + ' judges):',
    JSON.stringify(validJudges, null, 2),
    '',
    'Criteria: ' + cfg.criteria.join(', '),
    ...(Array.isArray(cfg.synthesisInstructions) && cfg.synthesisInstructions.length > 0
      ? ['', 'Experiment-specific synthesis requirements:', ...cfg.synthesisInstructions]
      : []),
    '',
    'Do the following:',
    '1. Compute per-variant mean score per criterion and overall (across judges and samples).',
    '2. Flag criteria where judges disagree by >=2 points on the same candidate.',
    '3. Skim the top- and bottom-scored candidate files under ' + blindDir + ' and quote 2-3 short passages that exemplify each variant.',
    ...(cfg.weights
      ? [
          '4. Good/fast/cheap composite. Read each candidate\'s sidecar timing file',
          '   (candidate-N.meta.json next to candidate-N.md; duration = duration_sec when present,',
          '   otherwise finished_epoch - started_epoch; skip candidates with missing/corrupt sidecars and say so).',
          '   Per-variant unit prices ($/artifact):',
          '   ' + JSON.stringify(Object.fromEntries(cfg.variants.map((v) => [v.id, v.unitPrice ?? null]))),
          '   Normalize each facet to 0..1 across variants: quality = (overallMean - 1) / 4;',
          '   speed = fastestMeanDuration / variantMeanDuration; cost = cheapestUnitPrice / variantUnitPrice.',
          '   composite = wq*quality + ws*speed + wc*cost with weights ' + JSON.stringify(cfg.weights) + '.',
          '   Report per-variant mean duration, unit price, all three normalized facets, and the composite.',
        ]
      : []),
    ...(cfg.defectHits
      ? [
          (cfg.weights ? '5' : '4') + '. Aggregate defectHits by variant, task, and defect ID. Report each judge\'s hit count',
          '   and the majority-hit count. Group keyed defects by the answer key\'s defect class and report class coverage.',
        ]
      : []),
    (cfg.weights ? (cfg.defectHits ? '6' : '5') : (cfg.defectHits ? '5' : '4')) + '. State a verdict: which variant wins, on which criteria, and whether the margin exceeds sample variance (compare within-variant spread to between-variant gap).' +
      (cfg.weights ? ' State BOTH the quality-only verdict and the weighted composite verdict; if they disagree, say so explicitly.' : ''),
    (cfg.weights ? (cfg.defectHits ? '7' : '6') : (cfg.defectHits ? '6' : '5')) + '. Write the full report to ' + cfg.resultsDir + '/report.md and the mapping to ' + cfg.resultsDir + '/mapping.json.',
    'Return JSON: { verdict, winner, perVariantMeans' + (cfg.weights ? ', composite: { perVariant: { durationMeanSec, unitPrice, quality, speed, cost, composite } }, compositeWinner' : '') + ', caveats }.',
  ].join('\n'),
  {
    label: 'synthesis verdict',
    tier: 'big',
    ...(cfg.synthesisConfig && cfg.synthesisConfig.model ? { model: cfg.synthesisConfig.model } : {}),
    ...(cfg.synthesisConfig && cfg.synthesisConfig.thinking ? { thinking: cfg.synthesisConfig.thinking } : {}),
  }
);

return {
  ok: verdict !== null,
  name: cfg.name,
  generated: written.length,
  judges: validJudges.length,
  report: cfg.resultsDir + '/report.md',
  verdict,
};
