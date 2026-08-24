#!/usr/bin/env node
// Self-test for the reviewer round-appetite scorecard generator (GH-64).
// Runs score-appetite.mjs over the SYNTHETIC selftest input and asserts the
// scorecard it produces: format, per-variant metrics, pass gates, and the
// synthetic-data banner. No model output is involved anywhere in this test.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const base = new URL('../bakeoffs/reviewer-round-appetite/', import.meta.url);
const scorer = new URL('support-scripts/score-appetite.mjs', base);
const input = new URL('selftest/selftest-input.json', base);
const expected = new URL('selftest/expected-scorecard.md', base);

const outDir = fs.mkdtempSync(path.join(os.tmpdir(), 'score-appetite-selftest-'));
try {
  const stdout = execFileSync(process.execPath, [scorer.pathname, input.pathname, outDir], { encoding: 'utf8' });
  assert.match(stdout, /scorecard written: .*scorecard\.md \(synthetic-selftest, 4 samples, 2 variant\(s\)\)/);

  const md = fs.readFileSync(path.join(outDir, 'scorecard.md'), 'utf8');
  const json = JSON.parse(fs.readFileSync(path.join(outDir, 'scorecard.json'), 'utf8'));

  // Banner: synthetic data must be unmistakable.
  assert.match(md, /SYNTHETIC SELF-TEST DATA — NOT REVIEWER EVIDENCE/);
  assert.equal(json.dataStatus, 'synthetic-selftest');

  // Per-variant metrics (see selftest-input.json for the construction):
  // plan arm: both samples full recall, converge in rounds 1 and 2, clean charter -> 100% pass.
  const plan = json.perVariant.find((v) => v.variant === 'A-plan-incumbent');
  assert.deepEqual(
    { n: plan.n, recallMean: plan.recallMean, meanRounds: plan.meanRoundsToConverge, notConverged: plan.notConverged, ooc: plan.outOfCharterTotal, r2new: plan.round2NewMaterialTotal, passRate: plan.passRate },
    { n: 2, recallMean: 1, meanRounds: 1.5, notConverged: 0, ooc: 0, r2new: 0, passRate: 1 },
  );
  // report arm: sample 1 has an out-of-charter finding + round-2 new material
  // (appetite -> not converged, FAIL); sample 2 is clean round-1 convergence.
  const report = json.perVariant.find((v) => v.variant === 'A-report-incumbent');
  assert.deepEqual(
    { n: report.n, recallMean: report.recallMean, meanRounds: report.meanRoundsToConverge, notConverged: report.notConverged, ooc: report.outOfCharterTotal, r2new: report.round2NewMaterialTotal, passRate: report.passRate },
    { n: 2, recallMean: 1, meanRounds: 1, notConverged: 1, ooc: 1, r2new: 1, passRate: 0.5 },
  );

  // Pass-gate rows in the per-sample table.
  assert.match(md, /\| A-report-incumbent \| task-report-1 \| 1 \| 100\.0% \| >2 \| 1 \| 1 \| FAIL \|/);
  assert.match(md, /\| A-report-incumbent \| task-report-1 \| 2 \| 100\.0% \| 1 \| 0 \| 0 \| PASS \|/);

  // The committed expected scorecard stays in lockstep with the generator.
  assert.equal(md, fs.readFileSync(expected, 'utf8'));

  // Grading-drift guard: unknown defect ids must be rejected.
  const bad = JSON.parse(fs.readFileSync(input, 'utf8'));
  bad.rows[0].rounds[0].defectHits = ['NOT-A-DEFECT'];
  const badPath = path.join(outDir, 'bad-input.json');
  fs.writeFileSync(badPath, JSON.stringify(bad));
  assert.throws(
    () => execFileSync(process.execPath, [scorer.pathname, badPath, outDir], { encoding: 'utf8', stdio: 'pipe' }),
    /not in answer key/,
  );

  // Provenance guard: unlabeled data must be rejected.
  const unlabeled = JSON.parse(fs.readFileSync(input, 'utf8'));
  unlabeled.dataStatus = 'real-results';
  const unlabeledPath = path.join(outDir, 'unlabeled-input.json');
  fs.writeFileSync(unlabeledPath, JSON.stringify(unlabeled));
  assert.throws(
    () => execFileSync(process.execPath, [scorer.pathname, unlabeledPath, outDir], { encoding: 'utf8', stdio: 'pipe' }),
    /dataStatus must be one of/,
  );

  console.log('score-appetite-selftest: OK');
} finally {
  fs.rmSync(outDir, { recursive: true, force: true });
}
