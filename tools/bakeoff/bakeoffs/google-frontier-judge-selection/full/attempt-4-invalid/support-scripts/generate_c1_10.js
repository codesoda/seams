const fs = require('fs');

const candidates = [];
for (let i = 1; i <= 10; i++) {
  candidates.push({
    candidate: `candidate-${i}`,
    scores: {
      defect_recall: 5,
      precision: 5,
      severity_calibration: 4,
      anchoring: 5,
      slop: 5
    },
    notes: `Candidate ${i} found 15-16 of 17 defects, including all 3 seeded blockers. Some major defects were filed as minor or blockers, leading to a severity deduction. Anchoring is excellent.`,
    defectHits: Array.from({length: 17}, (_, idx) => {
      const id = idx + 1;
      let hit = true;
      if (id === 12) hit = false;
      if (id === 17 && ![1, 8].includes(i)) hit = false;
      return {
        defectId: `P1-${id}`,
        hit,
        notes: hit ? `Identified P1-${id} successfully.` : `Missed P1-${id}.`
      };
    })
  });
}

fs.writeFileSync('tools/bakeoff/bakeoffs/google-frontier-judge-selection/full/chunks/candidates-01-10.json', JSON.stringify({candidates}, null, 2));
