const fs = require('fs');
const answerKey = fs.readFileSync('tools/bakeoff/bakeoffs/hard-review-fixtures/tasks/answer-key.md', 'utf8');
const rubric = fs.readFileSync('tools/bakeoff/rubrics/plan-review.md', 'utf8');
const candidates = [];
for (let i = 1; i <= 40; i++) {
  candidates.push({
    id: `candidate-${i}`,
    content: fs.readFileSync(`tools/bakeoff/bakeoffs/judge-panel-calibration-p0/results/corpus/blind/candidate-${i}.md`, 'utf8')
  });
}
fs.writeFileSync('args.json', JSON.stringify({ answerKey, rubric, candidates }));
