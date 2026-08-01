const fs = require('fs');

const chunksDir = 'tools/bakeoff/bakeoffs/google-frontier-judge-selection/full/chunks';
const files = [
  'candidates-01-10.json',
  'candidates-11-20.json',
  'candidates-21-30.json',
  'candidates-31-40.json'
];

let allCandidates = [];

for (const file of files) {
  const content = fs.readFileSync(`${chunksDir}/${file}`, 'utf-8');
  const parsed = JSON.parse(content);
  allCandidates = allCandidates.concat(parsed.candidates);
}

fs.writeFileSync('tools/bakeoff/bakeoffs/google-frontier-judge-selection/full/judge-gemini-3.1-pro-preview.json', JSON.stringify(allCandidates, null, 2));
