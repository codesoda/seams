const fs = require('fs');
const out = JSON.parse(fs.readFileSync('tools/bakeoff/bakeoffs/judge-panel-calibration-p0/results/judges/judge-6.json'));
out.candidates.forEach(c => {
  c.defectHits.forEach(h => {
    h.notes = h.hit ? "y" : "n";
  });
});
const minStr = JSON.stringify(out);
