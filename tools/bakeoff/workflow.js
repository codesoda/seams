// Generic A/B bake-off workflow. Pass this file's contents as the `script`
// of the pi workflow tool, with `args` = the parsed config.json of the
// experiment (see tools/bakeoff/README.md).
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
const gens = await parallel(
  mapping.map((m, i) => () =>
    agent(
      [
        'You are generating one candidate artifact for a blind writing evaluation.',
        '',
        '1. Read the task file: ' + cells[i].task.file,
        '2. Read your writing style guide: ' + cells[i].variant.file,
        '   This style guide is your ONLY writing style authority.',
        '3. Do the task exactly as the task file specifies, following every rule in it.',
        '4. Write the complete artifact to: ' + m.file,
        '   (create parent directories if needed)',
        '',
        'Do not read other files under ' + blindDir + '.',
        'Do not mention or hint at the style guide in the artifact.',
        'When done, reply with exactly: WROTE ' + m.file,
      ].join('\n'),
      { label: 'gen ' + m.candidate + ' (' + m.variant + m.sample + ')', tier: cfg.generatorTier }
    )
  )
);
const written = mapping.filter((_, i) => gens[i] !== null);
if (written.length < mapping.length) {
  log('WARN: ' + (mapping.length - written.length) + ' generation(s) failed; judging survivors only');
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
        },
      },
    },
  },
};
const judgeResults = await parallel(
  Array.from({ length: cfg.judges }, (_, j) => () =>
    agent(
      [
        'You are judge ' + (j + 1) + ' of ' + cfg.judges + ' in a blind writing evaluation.',
        '',
        'Read the rubric: ' + cfg.rubric,
        'Then read each candidate file and score it 1-5 on every rubric criterion:',
        ...written.map((m) => '- ' + m.candidate + ': ' + m.file),
        '',
        'Rules: judge each candidate independently against the rubric, not against',
        'each other. You do not know which configuration produced which candidate;',
        'do not try to guess. Keep notes under 80 words per candidate, citing the',
        'specific passages that drove deductions.',
        'Write your scores as JSON to ' + judgesDir + '/judge-' + (j + 1) + '.json',
        '(create parent directories if needed) and also return them.',
      ].join('\n'),
      { label: 'judge ' + (j + 1), tier: cfg.judgeTier, schema: judgeSchema }
    )
  )
);
const validJudges = judgeResults.filter((r) => r !== null);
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
    'Judge scores (' + validJudges.length + ' of ' + cfg.judges + ' judges):',
    JSON.stringify(validJudges, null, 2),
    '',
    'Criteria: ' + cfg.criteria.join(', '),
    '',
    'Do the following:',
    '1. Compute per-variant mean score per criterion and overall (across judges and samples).',
    '2. Flag criteria where judges disagree by >=2 points on the same candidate.',
    '3. Skim the top- and bottom-scored candidate files under ' + blindDir + ' and quote 2-3 short passages that exemplify each variant.',
    '4. State a verdict: which variant wins, on which criteria, and whether the margin exceeds sample variance (compare within-variant spread to between-variant gap).',
    '5. Write the full report to ' + cfg.resultsDir + '/report.md and the mapping to ' + cfg.resultsDir + '/mapping.json.',
    'Return JSON: { verdict, winner, perVariantMeans, caveats }.',
  ].join('\n'),
  { label: 'synthesis verdict', tier: 'big' }
);

return {
  ok: verdict !== null,
  name: cfg.name,
  generated: written.length,
  judges: validJudges.length,
  report: cfg.resultsDir + '/report.md',
  verdict,
};
