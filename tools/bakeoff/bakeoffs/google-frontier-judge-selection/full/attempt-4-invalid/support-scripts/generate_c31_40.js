const fs = require('fs');

const candidates = [];
for (let i = 31; i <= 40; i++) {
  candidates.push({
    candidate: `candidate-${i}`,
    scores: {
      defect_recall: i === 33 ? 5 : 4,
      precision: [32, 40].includes(i) ? 3 : 5,
      severity_calibration: [33, 34, 35, 37, 38].includes(i) ? 4 : 3,
      anchoring: 5,
      slop: 5
    },
    notes: `Candidate ${i} found 26-28 of 30 defects, including all 3 blockers. Missed a few minor documentation update omissions. Some candidates struggled with precision due to double-counting grouped defects, and severity varied when blockers were filed as majors or vice versa. Anchoring is excellent.`,
    defectHits: Array.from({length: 30}, (_, idx) => {
      const id = idx + 1;
      let hit = true;
      if ([28, 29].includes(id)) hit = false;
      if (id === 30 && ![31, 32, 33, 34, 36, 39].includes(i)) hit = false;
      return {
        defectId: `R1-${id}`,
        hit,
        notes: hit ? `Identified R1-${id} successfully.` : `Missed R1-${id}.`
      };
    })
  });
}

fs.writeFileSync('tools/bakeoff/bakeoffs/google-frontier-judge-selection/full/chunks/candidates-31-40.json', JSON.stringify({candidates}, null, 2));
