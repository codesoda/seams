// Shadow-judge workflow. It scores fixed blinded artifacts without changing
// official judge outputs, reports, mappings, or decisions.
//
// `args`, `agent`, and `phase` are injected by the pi workflow runtime that
// executes this file as a `script`; they are not imports.
/* global args, agent, phase */
export const meta = {
  name: 'shadow_judge',
  description: 'Run one perspective judge against fixed blinded bake-off artifacts',
  phases: [{ title: 'Shadow judge' }],
};

const cfg = args;
if (!cfg || !Array.isArray(cfg.candidates) || !cfg.rubric || !cfg.answerKey || !cfg.outputFile) {
  throw new Error('shadow judge config requires candidates, rubric, answerKey, and outputFile');
}
if (/\/(judges|report\.md|mapping\.json)(\/|$)/.test(cfg.outputFile)) {
  throw new Error('shadow output must not target official judges, report, or mapping paths');
}
if (cfg.candidates.some((candidate) => !candidate || !candidate.id || !candidate.file)) {
  throw new Error('shadow judge candidates require explicit id and file');
}
if (!cfg.model || !cfg.thinking) throw new Error('shadow judge requires exact model and thinking');
if (!/^[^/\s]+\/.+/.test(cfg.model) || cfg.model.includes('*') || cfg.model.includes(':')) {
  throw new Error('shadow judge requires a provider-qualified model ID, not an alias or pattern: ' + cfg.model);
}
const efforts = ['low', 'medium', 'high', 'xhigh', 'max'];
if (!efforts.includes(cfg.thinking)) throw new Error('unsupported shadow-judge thinking level: ' + cfg.thinking);
if (cfg.model === 'kimi-r3' || /(^|\/)kimi-r3$/.test(cfg.model)) {
  throw new Error('Kimi R3 alias is forbidden; provide a confirmed exact provider/model ID');
}
if (new Set(cfg.candidates.map((candidate) => candidate.id)).size !== cfg.candidates.length) {
  throw new Error('shadow judge candidates must have unique IDs');
}

phase('Shadow judge');
const criteria = Array.isArray(cfg.criteria) ? cfg.criteria : [];
const scoreProperties = Object.fromEntries(
  criteria.map((criterion) => [criterion, { type: 'integer', minimum: 1, maximum: 5 }])
);
const defectProperties = {
  type: 'object',
  required: ['defectId', 'hit', 'notes'],
  properties: {
    defectId: { type: 'string' },
    hit: { type: 'boolean' },
    notes: { type: 'string' },
  },
  additionalProperties: false,
};
const schema = {
  type: 'object',
  required: ['model', 'thinking', 'candidates'],
  properties: {
    model: { type: 'string', const: cfg.model },
    thinking: { type: 'string', const: cfg.thinking },
    candidates: {
      type: 'array',
      minItems: cfg.candidates.length,
      maxItems: cfg.candidates.length,
      items: {
        type: 'object',
        required: ['candidate', 'scores', 'notes', 'defectHits'],
        properties: {
          candidate: { type: 'string', enum: cfg.candidates.map((candidate) => candidate.id) },
          scores: { type: 'object', properties: scoreProperties, additionalProperties: false },
          notes: { type: 'string' },
          defectHits: { type: 'array', items: defectProperties },
        },
        additionalProperties: false,
      },
    },
  },
  additionalProperties: false,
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
    'Return a JSON object with exactly these top-level fields: model=' + cfg.model + ', thinking=' + cfg.thinking + ', and candidates.',
    'The model and thinking fields are required passthrough evidence and must exactly match the requested values.',
    'Return one result for every listed candidate with candidate, scores, notes, and defectHits.',
    ...(criteria.length ? ['scores must contain exactly these rubric criteria: ' + criteria.join(', ') + '.'] : []),
    'Every defectHits item MUST use exactly this shape: {"defectId":"1","hit":true,"notes":"brief evidence note"}.',
    'defectId MUST be a STRING, hit MUST be a BOOLEAN, and notes MUST be a STRING.',
    'NEVER use a key named defect. NEVER emit a numeric defect ID. NEVER omit notes.',
    'defectHits must contain one row for every seeded defect in that candidate task; hit=true only when the artifact identifies the keyed problem.',
    'Before responding, self-check every defectHits item against that exact shape.',
    'Do not read timing sidecars, official judge outputs, prior reports, or any other repository files.',
    'Write the JSON result to: ' + cfg.outputFile,
    'Return the same JSON after writing it.',
    ...(cfg.structuredOutput === false
      ? ['The caller cannot provide structured-output mode for this model; return only the raw JSON object with no markdown fences or extra text.']
      : []),
  ].join('\n'),
  {
    label: 'shadow judge',
    tier: cfg.tier || 'big',
    model: cfg.model,
    thinking: cfg.thinking,
    ...(cfg.structuredOutput === false ? {} : { schema }),
  }
);

let parsed = result;
if (typeof parsed === 'string') {
  try {
    parsed = JSON.parse(parsed);
  } catch (error) {
    throw new Error('shadow judge returned non-JSON output: ' + error.message);
  }
}
if (!parsed || parsed.model !== cfg.model || parsed.thinking !== cfg.thinking || !Array.isArray(parsed.candidates)) {
  throw new Error('shadow judge output failed model/thinking/candidates validation');
}
if (parsed.candidates.length !== cfg.candidates.length) {
  throw new Error('shadow judge output candidate count mismatch');
}
const expectedIds = new Set(cfg.candidates.map((candidate) => candidate.id));
const seenIds = new Set();
for (const candidate of parsed.candidates) {
  if (!expectedIds.has(candidate.candidate) || seenIds.has(candidate.candidate)) {
    throw new Error('shadow judge output has missing, unknown, or duplicate candidate IDs');
  }
  seenIds.add(candidate.candidate);
  if (!candidate.scores || typeof candidate.notes !== 'string' || !Array.isArray(candidate.defectHits)) {
    throw new Error('shadow judge output candidate is incomplete: ' + candidate.candidate);
  }
  for (const hit of candidate.defectHits) {
    if (!hit || typeof hit.defectId !== 'string' || typeof hit.hit !== 'boolean' || typeof hit.notes !== 'string') {
      throw new Error('shadow judge output defect hit is invalid: ' + candidate.candidate);
    }
  }
  for (const criterion of criteria) {
    if (!Number.isInteger(candidate.scores[criterion]) || candidate.scores[criterion] < 1 || candidate.scores[criterion] > 5) {
      throw new Error('shadow judge output has invalid score for ' + criterion + ': ' + candidate.candidate);
    }
  }
}

return {
  ok: true,
  outputFile: cfg.outputFile,
  candidateCount: cfg.candidates.length,
  model: cfg.model,
  thinking: cfg.thinking,
  result: parsed,
};
