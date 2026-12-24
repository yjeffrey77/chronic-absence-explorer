////////////////////////////////////////////////////////////////////////////////
//
// [ PROJ ] < Chronic Absence Explorer >
// [ FILE ] < compare_site.mjs >
// [ AUTH ] < Jeffrey Yo >
// [ INIT ] < 12/23/26 >
//
////////////////////////////////////////////////////////////////////////////////

//Goal: This file checks that the browser version gives the same answers as R.
//Run tests/compare_site.R first, then from the project folder run:
//node tests/compare_site.mjs

////////////////////////////////////////////////////////////////////////////////

import { readFileSync, writeFileSync, mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

//Node only treats a file as a module when its name ends in .mjs
const copy = join(mkdtempSync(join(tmpdir(), "compare-")), "match_functions.mjs");
writeFileSync(copy, readFileSync("site/match_functions.js"));
const f = await import(pathToFileURL(copy));

//a small reader for the CSV, which only has quotes around some text
const lines = readFileSync("site/data/schools.csv", "utf8").trim().split("\n");
const split = line => [...line.matchAll(/("([^"]*)"|[^,]*)(,|$)/g)].map(m => m[2] ?? m[1]);
const names = split(lines[0]).filter(Boolean);
const schools = f.parseSchools(lines.slice(1).map(line => {
  const cells = split(line);
  return Object.fromEntries(names.map((name, k) => [name, cells[k]]));
}));
const scaled = f.scaleFactors(schools);
const position = new Map(schools.map((s, i) => [s.cds, i]));

const answers = JSON.parse(readFileSync("data/compare/r_answers.json"));
const problems = {};
let compared = 0;
const check = (what, same, detail) => {
  compared++;
  if (!same) (problems[what] ??= []).push(detail);
};
const near = (a, b) => Math.abs(a - b) < 1e-8;
const equal = (a, b) => JSON.stringify(a) === JSON.stringify(b);

for (const r of answers) {
  const i = position.get(r.cds);
  const s = schools[i];
  const found = f.findMatches(schools, scaled, i, r.factors, r.area);
  const m = found.map(d => schools[d.row]);
  const at = `${r.cds} ${r.area} ${r.factors.join("+")}`;
  check("matches", equal(m.map(d => d.cds), r.matches), at);
  check("distance", found.every((d, k) => near(d.distance, r.distance[k])), at);
  check("miles", found.every((d, k) => near(d.miles, r.miles[k])), at);
  if (r.gap === undefined) continue;
  const rates = m.map(d => d.rate_y3);
  const learn = [3, 5, 7, 10].map(points => m
    .filter(d => f.isConsistentlyLower(d.highest_gap, points) && d.rate_y3 < s.rate_y3)
    .sort((a, b) => a.rate_y3 - b.rate_y3));
  const gap = f.gapFromMatches(s.rate_y3, rates);
  const range = f.gapRange(s.rate_y3, s.n_y3, rates);
  check("schools to learn from", equal(learn.map(d => d.map(x => x.cds)), r.learn), at);
  check("gap", near(gap, r.gap), at);
  check("range", near(range[0], r.range[0]) && near(range[1], r.range[1]), at);
  check("gap in words", f.gapText(gap) === r.gap_words, `${at}: ${f.gapText(gap)} / ${r.gap_words}`);
  check("how alike", f.closeness(f.mean(found.map(d => d.distance))) === r.alike, at);
  const poverty = m.map(d => d.pct_poverty);
  check("poverty range", equal([f.roundTo(Math.min(...poverty)), f.roundTo(Math.max(...poverty))], r.poverty), at);
  const trend = ["rate_y1", "rate_y2", "rate_y3"].map(c => f.middle(m, c, "pct"));
  check("trend", equal(trend, r.trend), `${at}: ${trend} / ${r.trend}`);
  const columns = [["days_absent", "num"], ["pct_unexcused", "pct"], ["pct_stable", "pct"],
    ["suspension_rate", "pct"], ["teacher_years", "num"], ["spending", "usd"]];
  const differences = [[s], learn[1], m].map(d => columns.map(([c, unit]) => f.middle(d, c, unit)));
  check("differences", equal(differences, r.differences), `${at}: ${differences} / ${r.differences}`);
}

//state map
const map = JSON.parse(readFileSync("data/compare/r_map.json"));
const onMap = schools.filter(s => s.gap_y3 !== null);
check("map count", onMap.length === map.all, onMap.length);
check("map cutoffs", equal([3, 5, 7, 10].map(p => onMap.filter(s => f.isConsistentlyLower(s.highest_gap, p)).length), map.lower), "");
check("map labels", equal(schools.map(s => f.gapText(s.gap_y3)), map.gap_words), "");
const tops = [-10, -5, 5, 10, Infinity];
const counts = [0, 0, 0, 0, 0];
onMap.forEach(s => counts[tops.findIndex(top => s.gap_y3 < top)]++);
check("map colors", equal(counts, map.colors), `${counts} / ${map.colors}`);

console.log(`${answers.length} comparisons, ${compared} checks`);
for (const [what, list] of Object.entries(problems)) console.log(`DIFFERENT: ${what}, ${list.length} times. First: ${list.slice(0, 3).join(" ; ")}`);
if (Object.keys(problems).length === 0) console.log("Everything matches");
process.exitCode = Object.keys(problems).length ? 1 : 0;
