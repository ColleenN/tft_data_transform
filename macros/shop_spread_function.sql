{#
  shop_spread(need, odds, min_level, max_level, budget, cap_below): the fewest
  shops, split across levels min_level to max_level, whose slots cover each
  odds tier's requirement. need[t] is the slots tier t still needs; odds lists
  each level's odds per tier, level by level from level 1. Below cap_below,
  gold caps the shops: 2 * (shops at levels up to L) can't exceed budget[L],
  the gold earned before passive XP pushes a player past L (negative for no
  cap). A small linear program, solved with the simplex method. Returns the
  total and the shops at each level 1 to 10; NULL when the tiers can't be
  covered at the allowed levels within the caps (a 5-cost needed by a board
  that never got past level 6).
#}

{% macro shop_spread_function() -%}
`{{ target.database }}.{{ target.schema }}.shop_spread`
{%- endmacro %}

{% macro create_shop_spread_function() %}
CREATE OR REPLACE FUNCTION {{ shop_spread_function() }}(need ARRAY<FLOAT64>, odds ARRAY<FLOAT64>, min_level FLOAT64, max_level FLOAT64, budget ARRAY<FLOAT64>, cap_below FLOAT64)
RETURNS STRUCT<shops FLOAT64, shops_by_level ARRAY<FLOAT64>>
LANGUAGE js AS r"""
// Fewest shops, split across levels min_level..max_level, whose slots cover each odds
// tier's requirement: minimize sum(s) subject to sum_L s_L * 5 * odds[L][t] >= need[t].
// Below cap_below, gold caps the shops: for each level L there, 2 * (shops at levels
// <= L) <= budget[L], the gold a board has earned before it's pushed past L
// (negative: no cap).
// Solved through its dual, max need.y - budget.z subject to
// sum_t 5 * odds[L][t] * y_t - 2 * sum_{caps c >= L} z_c <= 1, whose slack basis is
// feasible from the start; the primal shops are the dual constraint prices. NULL
// when some tier can't be covered at the allowed levels within the caps.
const tiers = need.length, perLevel = tiers, LEVELS = 10, ROLL_COST = 2;
const levels = [];
for (let L = Math.round(min_level); L <= Math.min(Math.round(max_level), LEVELS); L++) levels.push(L);
const byLevel = values => {
  const out = new Array(LEVELS).fill(0);
  levels.forEach((L, i) => { out[L - 1] = values[i]; });
  return out;
};
const active = [];
for (let t = 0; t < tiers; t++) if (need[t] > 1e-9) active.push(t);
if (active.length === 0) return {shops: 0, shops_by_level: new Array(LEVELS).fill(0)};
if (levels.length === 0) return null;
const caps = levels.filter(L => L < cap_below && budget[L - 1] >= 0);
const m = levels.length, n = active.length, k = caps.length, width = n + k + m;
// Tableau rows: one per level; columns: tier duals, cap duals, level slacks, then rhs.
const T = levels.map((L, i) => {
  const row = new Array(width + 1).fill(0);
  active.forEach((t, j) => { row[j] = 5 * odds[(L - 1) * perLevel + t]; });
  caps.forEach((c, j) => { if (L <= c) row[n + j] = -ROLL_COST; });
  row[n + k + i] = 1;
  row[width] = 1;
  return row;
});
const z = new Array(width + 1).fill(0);
active.forEach((t, j) => { z[j] = -need[t]; });
caps.forEach((c, j) => { z[n + j] = budget[c - 1]; });
const basis = levels.map((_, i) => n + k + i);
for (let iter = 0; iter < 1000; iter++) {
  let enter = -1;
  for (let j = 0; j < width; j++) if (z[j] < -1e-12) { enter = j; break; }
  if (enter < 0) break;
  let leave = -1, best = Infinity;
  for (let i = 0; i < m; i++) {
    const a = T[i][enter];
    if (a > 1e-12) {
      const ratio = T[i][width] / a;
      if (ratio < best - 1e-12 || (Math.abs(ratio - best) <= 1e-12 && basis[i] < basis[leave])) { best = ratio; leave = i; }
    }
  }
  if (leave < 0) return null;
  const p = T[leave][enter];
  for (let j = 0; j <= width; j++) T[leave][j] /= p;
  for (let i = 0; i < m; i++) {
    if (i === leave) continue;
    const f = T[i][enter];
    if (f !== 0) for (let j = 0; j <= width; j++) T[i][j] -= f * T[leave][j];
  }
  const f = z[enter];
  for (let j = 0; j <= width; j++) z[j] -= f * T[leave][j];
  basis[leave] = enter;
}
return {shops: z[width], shops_by_level: byLevel(levels.map((_, i) => Math.max(0, z[n + k + i])))};
"""
{% endmacro %}
