const fs = require('fs');
const outFile = 'tools/bakeoff/bakeoffs/judge-panel-calibration-p0/results/judges/judge-6.json';
const out = JSON.parse(fs.readFileSync(outFile));
out.candidates.forEach(c => {
  c.notes = "";
  c.defectHits.forEach(h => {
    h.notes = "";
  });
});
fs.writeFileSync(outFile, JSON.stringify(out));
