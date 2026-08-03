const { execSync } = require('child_process');
const fs = require('fs');
const answerKey = fs.readFileSync('tools/bakeoff/bakeoffs/hard-review-fixtures/tasks/answer-key.md', 'utf8');
const rubric = fs.readFileSync('tools/bakeoff/rubrics/plan-review.md', 'utf8');
const candidate = fs.readFileSync('tools/bakeoff/bakeoffs/judge-panel-calibration-p0/results/corpus/blind/candidate-1.md', 'utf8');

const prompt = `You are the exact Gemini frontier judge in a strict retry of a frozen blinded calibration.
Read only the rubric, hidden answer key, and the candidate artifact.
Figure out which of the 4 fixtures (P1, P2, P3, R1) the candidate is evaluating based on its contents.
Then strictly evaluate the candidate against the answer key for that fixture.
Use the rubric to assign scores (1-5).
For defectHits, list EVERY seeded defect for the matched fixture (using the number from the answer key's table as defectId, e.g., "1", "2"), and whether the candidate hit it.
For falsePositives, list any findings in the artifact that are not in the answer key or are invalid/invented. Leave empty if none.

Rubric:
${rubric}

Answer Key:
${answerKey}

Candidate Artifact:
${candidate}

Return ONLY raw JSON, with no markdown fences, formatted exactly as:
{
  "scores": {
    "defect_recall": number,
    "precision": number,
    "severity_calibration": number,
    "anchoring": number,
    "slop": number
  },
  "defectHits": [
    { "defectId": "string", "hit": boolean, "notes": "string" }
  ],
  "falsePositives": [
    { "id": "string", "valid": boolean, "severity": "string", "notes": "string" }
  ]
}`;

fs.writeFileSync('test_prompt.txt', prompt);
console.log('Running pi -p...');
try {
  const result = execSync('pi -p --model "openrouter/google/gemini-3.1-pro-preview" --thinking high --no-session "@test_prompt.txt"', { encoding: 'utf8', stdio: 'pipe' });
  console.log('Result:', result);
} catch (e) {
  console.error('Error:', e.stderr);
}
