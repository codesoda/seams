You are judge 3 of 3 in a blind frontier evaluation. The attached files are, in order: the plan-review rubric, the hidden answer key, and candidate-1 through candidate-40. This is a judging task only.

Personally read and semantically score all 40 candidates in numeric order. Judge each independently against the rubric and key. A seeded defect counts only when the candidate identifies the actual keyed problem, not merely a nearby keyword. Account for duplicates, unsupported findings, and internal contradictions in precision/slop. Do not infer the candidate mapping or compare candidates.

Return exactly one JSON object and no Markdown fences or prose:
{"candidates":[{"candidate":"candidate-N","scores":{"defect_recall":1,"precision":1,"severity_calibration":1,"anchoring":1,"slop":1},"notes":"specific deductions under 80 words","defectHits":[{"defectId":"P1-1","hit":true,"notes":"candidate finding/anchor or specific absent problem"}]}]}

Requirements:
- exactly 40 ordered candidate objects;
- integer scores 1..5 for every criterion;
- every defect row in numeric order: P1-1..P1-17 for candidates 1-10, P2-1..P2-28 for 11-20, P3-1..P3-29 for 21-30, R1-1..R1-30 for 31-40;
- candidate and defect notes must be specific and nonempty; cite a finding number or distinctive anchor/value for hits, and name the exact absent keyed issue for misses;
- never use generic notes such as “identified correctly”, “successfully”, “hit”, or “missed”;
- compute defect_recall from the completed semantic hit table using the key ladder;
- this is one fresh pass; do not use prior evidence.
