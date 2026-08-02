// Shadow-judge workflow. It scores fixed blinded artifacts without changing
// official judge outputs, reports, mappings, or decisions.
export const meta = {
  name: 'shadow_judge',
  description: 'Run one perspective judge against fixed blinded bake-off artifacts',
  phases: [{ title: 'Shadow judge' }],
};

const cfg = args;
if (!cfg || !Array.isArray(cfg.candidates) || !cfg.rubric || !cfg.answerKey || !cfg.outputFile) {
  throw new Error('shadow judge config requires candidates, rubric, answerKey, and outputFile');
}
if (!cfg.model || !cfg.thinking) throw new Error('shadow judge requires exact model and thinking');

phase('Shadow judge');
const schema = {
  type: 'object',
  required: ['candidates'],
  properties: {
    candidates: {
      type: 'array',
      items: {
        type: 'object',
        required: ['candidate', 'scores', 'notes', 'defectHits'],
        properties: {
          candidate: { type: 'string' },
          scores: { type: 'object' },
          notes: { type: 'string' },
          defectHits: { type: 'array' },
        },
      },
    },
  },
};
const listed = cfg.candidates.map((candidate) => '- ' + candidate.id + ': ' + candidate.file).join('\n');
const result = await agent(
  [
    'You are a shadow judge evaluating fixed blinded bake-off artifacts.',
    'Your output is calibration evidence only. Do not alter official judge files, reports, mappings, or decisions.',
    '',
    'Read the rubric: ' + cfg.rubric,
    'Read the hidden answer key: ' + cfg.answerKey,
    'Read only these listed candidate artifacts:',
    listed,
    '',
    'Score every candidate independently against the rubric and answer key.',
    'Return one result for every listed candidate with candidate, scores, notes, and defectHits.',
    'defectHits must contain one row for every seeded defect in that candidate task; hit=true only when the artifact identifies the keyed problem.',
    'Do not read timing sidecars, official judge outputs, prior reports, or any other repository files.',
    'Write the JSON result to: ' + cfg.outputFile,
    'Return the same JSON after writing it.',
  ].join('\n'),
  {
    label: 'shadow judge',
    tier: cfg.tier || 'big',
    model: cfg.model,
    thinking: cfg.thinking,
    schema,
  }
);

return {
  ok: result !== null,
  outputFile: cfg.outputFile,
  candidateCount: cfg.candidates.length,
  model: cfg.model,
  thinking: cfg.thinking,
  result,
};
