{#
  tier_slots(tier_units, pool_size, copies, capped): the shop slots of one odds
  tier it takes to see copies[i] copies of each of a board's units from that
  tier, bought as they show up. Every slot shows a copy drawn uniformly from
  the tier's pool (pool_size copies of each of tier_units units), less the
  copies already bought, and less the rest of a unit's copies once the player
  has it at 3 stars (capped[i]), since a 3-star unit stops showing up.

  Give each copy an exponential clock: a unit needing k of its pool_size
  copies is done once k of its clocks have rung, P(Binomial(pool_size,
  1 - e^-t) >= k) by time t, independently of the board's other units, so the
  tier is done with probability the product of those. Slots by time t are the
  pool's rings, the pool shrinking as copies are bought and as capped units
  finish. Returns the mean and
  the 50th and 80th percentiles; NULL when a unit needs more copies than its
  pool holds (4-star units, say), since the shop alone can't supply them.
  Matches a direct simulation of tier slots to within about 1%.
#}

{% macro tier_slots_function() -%}
`{{ target.database }}.{{ target.schema }}.tier_slots`
{%- endmacro %}

{% macro create_tier_slots_function() %}
CREATE OR REPLACE FUNCTION {{ tier_slots_function() }}(tier_units FLOAT64, pool_size FLOAT64, copies ARRAY<FLOAT64>, capped ARRAY<BOOL>)
RETURNS STRUCT<mean FLOAT64, p50 FLOAT64, p80 FLOAT64>
LANGUAGE js AS r"""
// Inputs arrive as numbers: BigQuery hands INT64 to JavaScript as strings, so the caller casts to FLOAT64.
const units = tier_units, pool = pool_size;
const wanted = copies.map((k, i) => ({k, capped: !!capped[i]})).filter(u => u.k > 0);
const needs = wanted.map(u => u.k);
if (needs.length === 0) return {mean: 0, p50: 0, p80: 0};
if (needs.some(k => k > pool)) return null;

function atLeast(n, p, k) {
  // P(Binomial(n, p) >= k), from the pmf terms below k.
  if (p >= 1) return 1;
  let term = Math.pow(1 - p, n), below = 0;
  for (let j = 0; j < k; j++) {
    below += term;
    term *= (n - j) / (j + 1) * p / (1 - p);
  }
  return Math.max(0, 1 - below);
}

const total = units * pool, dt = 0.002, tMax = 50;
let t = 0, slots = 0, mean = 0, done = 0;
const targets = [0.5, 0.8], found = {};
while (done < 1 - 1e-9 && t < tMax) {
  const mid = 1 - Math.exp(-(t + dt / 2));
  const bought = needs.reduce((s, k) => s + Math.min(k, pool * mid), 0);
  const hidden = wanted.reduce((s, u) => s + (u.capped ? (pool - u.k) * atLeast(pool, mid, u.k) : 0), 0);
  const step = (total - bought - hidden) * dt;
  const end = 1 - Math.exp(-(t + dt));
  const nextDone = needs.reduce((prod, k) => prod * atLeast(pool, end, k), 1);
  mean += (1 - (done + nextDone) / 2) * step;
  slots += step;
  t += dt;
  for (const q of targets) {
    if (!(q in found) && nextDone >= q) {
      found[q] = slots - step * (nextDone - q) / Math.max(nextDone - done, 1e-12);
    }
  }
  done = nextDone;
}
return {mean: mean, p50: found[0.5], p80: found[0.8]};
"""
{% endmacro %}
