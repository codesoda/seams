const fs = require('fs');
const judge = JSON.parse(fs.readFileSync('tools/bakeoff/bakeoffs/judge-panel-calibration-p0/results/judges/judge-6.json'));
console.log(JSON.stringify(judge.candidates[0], null, 2));
