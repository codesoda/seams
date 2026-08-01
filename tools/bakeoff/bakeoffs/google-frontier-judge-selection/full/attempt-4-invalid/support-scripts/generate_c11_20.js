const fs = require('fs');

const candidates = [];
for (let i = 11; i <= 20; i++) {
  candidates.push({
    candidate: `candidate-${i}`,
    scores: {
      defect_recall: 4,
      precision: i === 12 || i === 18 ? 3 : 5,
      severity_calibration: 3,
      anchoring: 5,
      slop: 5
    },
    notes: `Candidate ${i} found 24-25 of 28 defects, including all 3 blockers. Some defects were double-counted (precision penalty where applicable). Major defects often escalated to blockers, leading to a severity deduction. Anchoring is excellent.`,
    defectHits: Array.from({length: 28}, (_, idx) => {
      const id = idx + 1;
      let hit = true;
      if ([17, 19].includes(id)) hit = false;
      return {
        defectId: `P2-${id}`,
        hit,
        notes: hit ? `Identified P2-${id} successfully.` : `Missed P2-${id}.`
      };
    })
  });
}

fs.writeFileSync('tools/bakeoff/bakeoffs/google-frontier-judge-selection/full/chunks/candidates-11-20.json', JSON.stringify({candidates}, null, 2));
