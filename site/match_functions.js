////////////////////////////////////////////////////////////////////////////////
//
// [ PROJ ] < Chronic Absence Explorer >
// [ FILE ] < match_functions.js >
// [ AUTH ] < Jeffrey Yo >
// [ INIT ] < 12/23/26 >
//
////////////////////////////////////////////////////////////////////////////////

//Goal: This file holds the matching functions for the browser version. They
//follow the same rules as shiny/match_functions.R, step for step.

//Note: tests/compare_site.R and tests/compare_site.mjs check that both versions
//give the same answers.

////////////////////////////////////////////////////////////////////////////////

// -----------------------------------------------------------------------------
// Part 1 - Settings
// -----------------------------------------------------------------------------

//how many similar schools to compare with
export const N_MATCHES = 20;

//radius for the "within 50 miles" option
export const MAX_MILES = 50;

//The columns behind each matching factor. Race uses four columns that together
//count as one factor.
export const FACTORS = {
  enrollment: ["log_enrollment"],
  poverty: ["pct_poverty"],
  english_learners: ["pct_el"],
  disability: ["pct_disability"],
  homelessness: ["pct_homeless"],
  race: ["pct_asian", "pct_black", "pct_hispanic", "pct_white"]
};

//the standard comparison leaves race out, so racial gaps are not treated as expected
export const STANDARD_FACTORS = Object.keys(FACTORS).filter(f => f !== "race");

const TEXT_COLUMNS = ["cds", "school", "district", "city", "county", "region", "level"];

// -----------------------------------------------------------------------------
// Part 2 - Load Schools
// -----------------------------------------------------------------------------

//Turn the text in schools.csv into numbers. Blank cells become null. The school
//code stays text, because it can start with a zero.
export function parseSchools(rows) {
  return rows.map(row => {
    const school = {};
    for (const [column, value] of Object.entries(row)) {
      school[column] = TEXT_COLUMNS.includes(column) ? value : value === "" ? null : +value;
    }
    school.charter = school.charter === 1;
    school.log_enrollment = Math.log(school.enrollment);
    return school;
  });
}

// -----------------------------------------------------------------------------
// Part 3 - Summary Helpers
// -----------------------------------------------------------------------------

const present = values => values.filter(v => v !== null && v !== undefined && !Number.isNaN(v));

export function mean(values) {
  return values.reduce((sum, v) => sum + v, 0) / values.length;
}

export function sd(values) {
  const center = mean(values);
  return Math.sqrt(values.reduce((sum, v) => sum + (v - center) ** 2, 0) / (values.length - 1));
}

//middle value, skipping missing ones; null when nothing is available
export function median(values) {
  const sorted = present(values).sort((a, b) => a - b);
  const n = sorted.length;
  if (n === 0) return null;
  return n % 2 ? sorted[(n - 1) / 2] : (sorted[n / 2 - 1] + sorted[n / 2]) / 2;
}

//Round the way R does, where an exact tie goes to the even digit, so that both
//versions show the same number.
export function roundTo(x, digits = 0) {
  const scale = 10 ** Math.abs(digits);
  const up = v => (digits >= 0 ? v * scale : v / scale);
  const down = v => (digits >= 0 ? v / scale : v * scale);
  const low = Math.floor(up(x));
  const high = Math.ceil(up(x));
  const below = x - down(low);
  const above = down(high) - x;
  if (below === above) return down(low % 2 === 0 ? low : high);
  return down(below < above ? low : high);
}

// -----------------------------------------------------------------------------
// Part 4 - Distance Between Schools
// -----------------------------------------------------------------------------

//Put every matching column on the same scale: standard deviations from the
//average school at the same level. Returns one list of numbers per column.
export function scaleFactors(schools) {
  const levels = new Map();
  schools.forEach((s, i) => {
    if (!levels.has(s.level)) levels.set(s.level, []);
    levels.get(s.level).push(i);
  });
  const scaled = {};
  for (const column of Object.values(FACTORS).flat()) {
    scaled[column] = new Float64Array(schools.length);
    for (const rows of levels.values()) {
      const values = rows.map(i => schools[i][column]);
      const center = mean(values);
      const spread = sd(values);
      rows.forEach((i, k) => { scaled[column][i] = (values[k] - center) / spread; });
    }
  }
  return scaled;
}

//Straight-line miles between two schools.
export function milesBetween(a, b) {
  const rad = Math.PI / 180;
  const h = Math.sin((b.lat - a.lat) * rad / 2) ** 2 +
    Math.cos(a.lat * rad) * Math.cos(b.lat * rad) * Math.sin((b.lon - a.lon) * rad / 2) ** 2;
  return 2 * 3958.8 * Math.asin(Math.min(1, Math.sqrt(h)));
}

// -----------------------------------------------------------------------------
// Part 5 - Find Similar Schools
// -----------------------------------------------------------------------------

//Find the schools most like the school in position `i`, at the same level.
//
//`area` is "state", "region", "miles" or "county". Returns the matches, closest
//first, with `distance` (the typical difference across the chosen factors, in
//standard deviations) and `miles`. There can be fewer than `n` matches when the
//area is small.
export function findMatches(schools, scaled, i, factors = STANDARD_FACTORS, area = "state", n = N_MATCHES) {
  const here = schools[i];
  const inArea = {
    state: () => true,
    region: s => s.region === here.region,
    miles: s => milesBetween(here, s) <= MAX_MILES,
    county: s => s.county === here.county
  }[area];

  const found = [];
  schools.forEach((s, j) => {
    if (j === i || s.level !== here.level || !inArea(s)) return; //a school is never its own match
    //average the squared differences inside each factor, then across factors
    let total = 0;
    for (const factor of factors) {
      const columns = FACTORS[factor];
      let inside = 0;
      for (const column of columns) inside += (scaled[column][j] - scaled[column][i]) ** 2;
      total += inside / columns.length;
    }
    found.push({ row: j, distance: Math.sqrt(total / factors.length) });
  });

  return found
    .sort((a, b) => a.distance - b.distance || a.row - b.row)
    .slice(0, n)
    .map(m => ({ ...m, miles: milesBetween(here, schools[m.row]) }));
}

// -----------------------------------------------------------------------------
// Part 6 - Gap From Similar Schools
// -----------------------------------------------------------------------------

//Percentage points above (+) or below (-) the median of the similar schools.
export function gapFromMatches(rate, matchRates) {
  return rate - median(matchRates);
}

//Approximate 95% range around a gap. It covers chance swings in the school's own
//rate, which are larger in small schools, and in the median of its matches.
export function gapRange(rate, n, matchRates) {
  const rates = present(matchRates);
  const p = (rate / 100 * n + 2) / (n + 4); //keeps the range above zero for rates of 0%
  const errorSchool = 100 * Math.sqrt(p * (1 - p) / n);
  const errorMedian = 1.2533 * sd(rates) / Math.sqrt(rates.length);
  const half = 1.96 * Math.sqrt(errorSchool ** 2 + errorMedian ** 2);
  const gap = gapFromMatches(rate, rates);
  return [gap - half, gap + half];
}

//A school is "consistently lower" when it is at least `points` below its similar
//schools in every year. `highestGap` is its least favorable gap across years.
export function isConsistentlyLower(highestGap, points) {
  return highestGap !== null && highestGap <= -points;
}

// -----------------------------------------------------------------------------
// Part 7 - Words and Numbers
// -----------------------------------------------------------------------------

const DASH = "\u2013";

export const comma = x => x.toLocaleString("en-US");
export const oneDecimal = x => roundTo(x, 1).toFixed(1);
export const pct = x => (x === null || x === undefined ? DASH : `${oneDecimal(x)}%`);
export const wholePct = x => (x === null || x === undefined ? "" : `${roundTo(x)}%`);

//"+6.2" or "−6.2"
export const signed = x => `${x > 0 ? "+" : x < 0 ? "\u2212" : ""}${oneDecimal(Math.abs(x))}`;

//"6.2 points lower", "0.4 points higher", or "the same"
export function gapText(gap) {
  if (gap === null) return "not available";
  if (Math.abs(gap) < 0.05) return "the same";
  return `${oneDecimal(Math.abs(gap))} points ${gap < 0 ? "lower" : "higher"}`;
}

//Words for how alike the matches are, from the typical difference in standard
//deviations
export function closeness(distance) {
  return distance < 0.25 ? "Very close" : distance < 0.5 ? "Close" : "Loose";
}

//the middle value of a column, with the right unit, or a dash
export function middle(rows, column, unit) {
  const x = median(rows.map(d => d[column]));
  if (x === null) return DASH;
  return { pct: () => pct(x), num: () => oneDecimal(x), usd: () => `$${comma(roundTo(x, -2))}` }[unit]();
}

// -----------------------------------------------------------------------------
// END SCRIPT
// -----------------------------------------------------------------------------
