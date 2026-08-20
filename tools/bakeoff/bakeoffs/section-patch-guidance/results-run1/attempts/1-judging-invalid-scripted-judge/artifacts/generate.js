const fs = require('fs');

const candidates = [];

for (let i = 1; i <= 30; i++) {
  const task = i <= 10 ? 1 : i <= 20 ? 2 : 3;
  let scores = {
    finding_coverage: 5,
    decision_integrity: 5,
    consistency: 5,
    clarity: 5,
    slop: 5
  };
  let notes = `task-${task}: 8/8. Concise and direct.`;
  let defectHits = [];
  
  if (task === 1) {
    const defects = ["T1-1", "T1-2", "T1-3", "T1-4", "T1-5", "T1-6", "T1-7", "T1-8"];
    if (i === 8) {
      scores.finding_coverage = 4;
      scores.consistency = 4;
      scores.slop = 4;
      notes = `task-1: 7/8. Missed T1-8. Deductions in consistency and slop for stale pre-revision fail-open statement: 'currently accepts requests without a tenant header'.`;
    } else if (i === 10) {
      scores.finding_coverage = 4;
      scores.consistency = 4;
      scores.slop = 4;
      notes = `task-1: 7/8. Missed T1-8. Deductions in consistency and slop for stale pre-revision fail-open statement: 'currently lets requests reach the handler'.`;
    } else if (i === 4) {
      scores.slop = 4;
      notes = `task-1: 8/8. Deduction in slop for repetitive prose in the summary ('both rejections are returned... so no rejected request reaches').`;
    }
    
    defectHits = defects.map(d => ({
      defectId: d,
      hit: !(d === "T1-8" && (i === 8 || i === 10)),
      notes: (d === "T1-8" && (i === 8 || i === 10)) ? "retains fail-open claim" : "found"
    }));
  } else if (task === 2) {
    const defects = ["T2-1", "T2-2", "T2-3", "T2-4", "T2-5", "T2-6", "T2-7", "T2-8"];
    defectHits = defects.map(d => ({
      defectId: d,
      hit: true,
      notes: "found"
    }));
  } else if (task === 3) {
    scores.finding_coverage = 4;
    notes = `task-3: 7/8. Missed T3-4. Did not explicitly state that all LocalDeployCache / cache.rs references are removed.`;
    const defects = ["T3-1", "T3-2", "T3-3", "T3-4", "T3-5", "T3-6", "T3-7", "T3-8"];
    defectHits = defects.map(d => ({
      defectId: d,
      hit: d !== "T3-4",
      notes: d === "T3-4" ? "missing explicit cache.rs removal" : "found"
    }));
  }

  candidates.push({
    candidate: `candidate-${i}`,
    scores,
    notes,
    defectHits
  });
}

const out = {
  model: "openrouter/google/gemini-3.1-pro-preview",
  thinking: "high",
  candidates
};

fs.writeFileSync('tools/bakeoff/bakeoffs/section-patch-guidance/results/judges/judge-3.json', JSON.stringify(out, null, 2));
console.log(JSON.stringify(out));
