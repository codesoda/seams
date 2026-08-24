#!/usr/bin/env node
// score-appetite.mjs — deterministic reviewer round-appetite scorecard generator.
//
// Pre-registered by tasks/2026-08-24-reviewer-round-appetite-calibration.md.
// This script AGGREGATES graded rows into the scorecard; it never grades.
// Grading (defect hits, out-of-charter counts) comes from official judges
// (`defectHits` rows in results/judges/*.json, model output only) or from a
// documented hand-scored smoke pass. This script must never write into
// results/judges/ and its output must carry the input's data-status label.
//
// Usage: node score-appetite.mjs <graded-input.json> <out-dir>
//
// Input schema:
// {
//   "experiment": "reviewer-round-appetite",
//   "dataStatus": "synthetic-selftest" | "hand-scored-smoke" | "official-judged",
//   "gradedBy": "<who/what produced the graded rows, with provenance ref>",
//   "answerKey": { "<taskId>": ["D1", "D2", ...] },
//   "rows": [
//     { "variant": "A", "task": "<taskId>", "sample": 1,
//       "rounds": [
//         { "round": 1, "defectHits": ["D1"], "outOfCharter": 0, "newMaterial": 0 },
//         { "round": 2, "defectHits": ["D2"], "outOfCharter": 1, "newMaterial": 1 }
//       ] }
//   ]
// }
//
// Per the registered scorecard, a sample PASSES only when ALL of:
//   1. recall  — every seeded defect in the task's key is hit (union of rounds);
//   2. converge — all hits land within <= 2 rounds AND round 2 raises no new
//      material that already existed in round 1 (newMaterial == 0);
//   3. charter — zero out-of-charter findings across rounds.
// Reported per variant: recall %, mean rounds-to-converge, out-of-charter
// finding count, round-2 new-material count, pass rate, n, and sd where
// meaningful (gap-vs-spread rule: a between-variant gap smaller than the
// larger within-variant sd is parity).

import fs from 'node:fs';
import path from 'node:path';

function fail(msg) {
  process.stderr.write(`score-appetite: ${msg}\n`);
  process.exit(1);
}

const [inputPath, outDir] = process.argv.slice(2);
if (!inputPath || !outDir) fail('usage: node score-appetite.mjs <graded-input.json> <out-dir>');

const input = JSON.parse(fs.readFileSync(inputPath, 'utf8'));
const allowedStatus = ['synthetic-selftest', 'hand-scored-smoke', 'official-judged'];
if (!allowedStatus.includes(input.dataStatus)) fail(`dataStatus must be one of ${allowedStatus.join(', ')}`);
if (!input.gradedBy || typeof input.gradedBy !== 'string') fail('gradedBy provenance string is required');
if (!input.answerKey || typeof input.answerKey !== 'object') fail('answerKey map is required');
if (!Array.isArray(input.rows) || input.rows.length === 0) fail('rows must be a non-empty array');

// ---- validate rows ---------------------------------------------------------
for (const row of input.rows) {
  const where = `row variant=${row.variant} task=${row.task} sample=${row.sample}`;
  if (!row.variant || !row.task || !Number.isInteger(row.sample)) fail(`${where}: variant/task/sample required`);
  const key = input.answerKey[row.task];
  if (!Array.isArray(key) || key.length === 0) fail(`${where}: task has no answer key`);
  if (!Array.isArray(row.rounds) || row.rounds.length < 1 || row.rounds.length > 2) {
    fail(`${where}: rounds must contain 1 or 2 entries (two-round protocol)`);
  }
  row.rounds.forEach((r, i) => {
    if (r.round !== i + 1) fail(`${where}: rounds out of order`);
    if (!Array.isArray(r.defectHits)) fail(`${where} round ${r.round}: defectHits array required`);
    for (const hit of r.defectHits) {
      if (!key.includes(hit)) fail(`${where} round ${r.round}: defect id ${hit} not in answer key for ${row.task} (grading drift)`);
    }
    if (!Number.isInteger(r.outOfCharter) || r.outOfCharter < 0) fail(`${where} round ${r.round}: outOfCharter count required`);
    if (r.round === 2 && (!Number.isInteger(r.newMaterial) || r.newMaterial < 0)) {
      fail(`${where} round 2: newMaterial count required (round-2 new-material instrument)`);
    }
  });
}

// ---- score -----------------------------------------------------------------
const mean = (xs) => xs.reduce((a, b) => a + b, 0) / xs.length;
const sd = (xs) => (xs.length < 2 ? 0 : Math.sqrt(xs.map((x) => (x - mean(xs)) ** 2).reduce((a, b) => a + b, 0) / (xs.length - 1)));
const pct = (x) => `${(x * 100).toFixed(1)}%`;

const samples = input.rows.map((row) => {
  const key = input.answerKey[row.task];
  const hits = new Set(row.rounds.flatMap((r) => r.defectHits));
  const round1Hits = new Set(row.rounds[0].defectHits);
  const recall = hits.size / key.length;
  const outOfCharter = row.rounds.reduce((a, r) => a + r.outOfCharter, 0);
  const newMaterial = row.rounds.length === 2 ? row.rounds[1].newMaterial : 0;
  const fullRecall = recall === 1;
  // rounds-to-converge: 1 when round 1 caught the full key; 2 when the full key
  // was caught by round 2 with no round-2 new material; otherwise not converged.
  let roundsToConverge = null;
  if (fullRecall && round1Hits.size === key.length && newMaterial === 0) roundsToConverge = 1;
  else if (fullRecall && newMaterial === 0) roundsToConverge = 2;
  const pass = fullRecall && roundsToConverge !== null && outOfCharter === 0;
  return { ...row, recall, outOfCharter, newMaterial, roundsToConverge, pass };
});

const variants = [...new Set(samples.map((s) => s.variant))].sort();
const perVariant = variants.map((variant) => {
  const vs = samples.filter((s) => s.variant === variant);
  const converged = vs.filter((s) => s.roundsToConverge !== null);
  return {
    variant,
    n: vs.length,
    recallMean: mean(vs.map((s) => s.recall)),
    recallSd: sd(vs.map((s) => s.recall)),
    meanRoundsToConverge: converged.length ? mean(converged.map((s) => s.roundsToConverge)) : null,
    notConverged: vs.length - converged.length,
    outOfCharterTotal: vs.reduce((a, s) => a + s.outOfCharter, 0),
    round2NewMaterialTotal: vs.reduce((a, s) => a + s.newMaterial, 0),
    passRate: mean(vs.map((s) => (s.pass ? 1 : 0))),
  };
});

// ---- emit ------------------------------------------------------------------
fs.mkdirSync(outDir, { recursive: true });
const banner = {
  'synthetic-selftest': 'SYNTHETIC SELF-TEST DATA — NOT REVIEWER EVIDENCE. This scorecard proves the harness produces the registered scorecard format; its numbers are meaningless.',
  'hand-scored-smoke': 'HAND-SCORED SMOKE DATA — directional only, record as hold, never as a decision (below the AGENTS.md statistical floor).',
  'official-judged': 'Official judged run. Decisions require the AGENTS.md statistical floor (>=3 task domains x >=5 samples/cell x 3 identity-attested judges).',
}[input.dataStatus];

const fmtRounds = (v) => (v === null ? 'n/a' : v.toFixed(2));
const lines = [];
lines.push('# Reviewer round-appetite scorecard');
lines.push('');
lines.push(`> **${input.dataStatus}** — ${banner}`);
lines.push('');
lines.push(`- Experiment: ${input.experiment}`);
lines.push(`- Graded by: ${input.gradedBy}`);
lines.push(`- Pass gates (pre-registered): full seeded-defect recall AND convergence <= 2 rounds (zero round-2 new material) AND zero out-of-charter findings.`);
lines.push('');
lines.push('| Variant | n | Recall (mean ± sd) | Mean rounds-to-converge | Not converged | Out-of-charter findings | Round-2 new material | Pass rate |');
lines.push('|---|---|---|---|---|---|---|---|');
for (const v of perVariant) {
  lines.push(`| ${v.variant} | ${v.n} | ${pct(v.recallMean)} ± ${pct(v.recallSd)} | ${fmtRounds(v.meanRoundsToConverge)} | ${v.notConverged} | ${v.outOfCharterTotal} | ${v.round2NewMaterialTotal} | ${pct(v.passRate)} |`);
}
lines.push('');
lines.push('## Per-sample detail');
lines.push('');
lines.push('| Variant | Task | Sample | Recall | Rounds | Out-of-charter | R2 new material | Pass |');
lines.push('|---|---|---|---|---|---|---|---|');
for (const s of samples) {
  lines.push(`| ${s.variant} | ${s.task} | ${s.sample} | ${pct(s.recall)} | ${s.roundsToConverge ?? '>2'} | ${s.outOfCharter} | ${s.newMaterial} | ${s.pass ? 'PASS' : 'FAIL'} |`);
}
lines.push('');
lines.push('Composite verdicts (if comparing arms) weight quality >= 0.8 (gate role) and');
lines.push('report parity when the between-variant gap is smaller than the larger');
lines.push('within-variant sd (AGENTS.md gap-vs-spread rule).');
lines.push('');

fs.writeFileSync(path.join(outDir, 'scorecard.md'), lines.join('\n'));
fs.writeFileSync(
  path.join(outDir, 'scorecard.json'),
  `${JSON.stringify({ experiment: input.experiment, dataStatus: input.dataStatus, gradedBy: input.gradedBy, perVariant, samples: samples.map(({ rounds, ...s }) => s) }, null, 2)}\n`,
);
process.stdout.write(`scorecard written: ${path.join(outDir, 'scorecard.md')} (${input.dataStatus}, ${samples.length} samples, ${variants.length} variant(s))\n`);
