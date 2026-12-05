{#
  contested_tier_slots(tier_units, pool_size, copies, capped): tier_slots for a
  player when a second player wants the same board. The two alternate shops, each
  buying every copy it still needs, so the slots counted are the player's own.

  In each player's own time every copy left in the pool rings at rate 1 for
  that player. A unit needing k copies is then a race, a Markov chain on
  (copies the rival holds, copies the player holds): from (i, j) the rival
  buys at rate pool_size - i - j while i < k, the player at the same rate
  while j < k. The player's chance of holding k by time t comes from that
  chain, and units race independently, so the tier is done with the product.
  Its slots are its own rings of the pool, which both players shrink, less a
  capped unit's copies once the player has it at 3 stars, which stop showing
  up for that player. The rival hides the same units once it finishes them,
  and since both want the same board their visible pools stay alike, so their
  own times are still taken to run together.

  When two players together need more copies than the pool holds, the player
  may never finish: hit_chance is its chance of finishing at all, and a
  percentile it doesn't reach is NULL, as is the mean unless it always
  finishes. NULL when a unit needs more copies than its pool holds even
  uncontested. Matches a simulation of two players alternating shops to
  within about 2%.
#}

{% macro contested_tier_slots_function() -%}
`{{ target.database }}.{{ target.schema }}.contested_tier_slots`
{%- endmacro %}

{% macro create_contested_tier_slots_function() %}
CREATE OR REPLACE FUNCTION {{ contested_tier_slots_function() }}(tier_units FLOAT64, pool_size FLOAT64, copies ARRAY<FLOAT64>, capped ARRAY<BOOL>)
RETURNS STRUCT<mean FLOAT64, p50 FLOAT64, p80 FLOAT64, hit_chance FLOAT64>
LANGUAGE js AS r"""
const units = tier_units, pool = pool_size;
const wanted = copies.map((k, i) => ({k, capped: !!capped[i]})).filter(u => u.k > 0);
const needs = wanted.map(u => u.k);
if (needs.length === 0) return {mean: 0, p50: 0, p80: 0, hit_chance: 1};
if (needs.some(k => k > pool)) return null;

// One chain per distinct need, its states (i, j) with i, j <= k and i + j <= pool
// and its moves as flat arrays, integrated with fourth-order Runge-Kutta.
function race(k) {
  const states = [], index = {};
  for (let i = 0; i <= k; i++) {
    for (let j = 0; j <= k; j++) {
      if (i + j <= pool) {
        index[i + ',' + j] = states.length;
        states.push([i, j]);
      }
    }
  }
  const from = [], to = [], rate = [], live = new Uint8Array(states.length);
  states.forEach(([i, j], n) => {
    const left = pool - i - j;
    if (left <= 0) return;
    if (i < k) { from.push(n); to.push(index[(i + 1) + ',' + j]); rate.push(left); live[n] = 1; }
    if (j < k) { from.push(n); to.push(index[i + ',' + (j + 1)]); rate.push(left); live[n] = 1; }
  });
  const n = states.length, p = new Float64Array(n);
  p[0] = 1;
  return {
    k, states, live, from, to, rate, p,
    work: [0, 1, 2, 3, 4].map(() => new Float64Array(n))
  };
}

function derivative(chain, p, d) {
  d.fill(0);
  for (let e = 0; e < chain.from.length; e++) {
    const flow = chain.rate[e] * p[chain.from[e]];
    d[chain.from[e]] -= flow;
    d[chain.to[e]] += flow;
  }
}

function advance(chain, dt) {
  const p = chain.p, n = p.length, [k1, k2, k3, k4, tmp] = chain.work;
  derivative(chain, p, k1);
  for (let x = 0; x < n; x++) tmp[x] = p[x] + dt / 2 * k1[x];
  derivative(chain, tmp, k2);
  for (let x = 0; x < n; x++) tmp[x] = p[x] + dt / 2 * k2[x];
  derivative(chain, tmp, k3);
  for (let x = 0; x < n; x++) tmp[x] = p[x] + dt * k3[x];
  derivative(chain, tmp, k4);
  for (let x = 0; x < n; x++) p[x] += dt / 6 * (k1[x] + 2 * k2[x] + 2 * k3[x] + k4[x]);
}

function measure(chain) {
  let done = 0, bought = 0, live = 0, hidden = 0;
  chain.states.forEach(([i, j], n) => {
    const q = chain.p[n];
    if (j === chain.k) {
      done += q;
      hidden += q * (pool - i - j);
    }
    bought += q * (i + j);
    if (chain.live[n]) live += q;
  });
  return {done, bought, live, hidden};
}

const chains = {};
for (const k of needs) if (!(k in chains)) chains[k] = race(k);

const total = units * pool, dt = 0.004, tMax = 30;
let t = 0, slots = 0, mean = 0, done = 0;
const targets = [0.5, 0.8], found = {};
while (t < tMax) {
  const now = {};
  let live = 0;
  for (const k in chains) {
    advance(chains[k], dt);
    now[k] = measure(chains[k]);
    live = Math.max(live, now[k].live);
  }
  const bought = needs.reduce((s, k) => s + now[k].bought, 0);
  const hidden = wanted.reduce((s, u) => s + (u.capped ? now[u.k].hidden : 0), 0);
  const step = (total - bought - hidden) * dt;
  const nextDone = needs.reduce((prod, k) => prod * now[k].done, 1);
  mean += (1 - (done + nextDone) / 2) * step;
  slots += step;
  t += dt;
  for (const q of targets) {
    if (!(q in found) && nextDone >= q) {
      found[q] = slots - step * (nextDone - q) / Math.max(nextDone - done, 1e-12);
    }
  }
  done = nextDone;
  if (done > 1 - 1e-9 || live < 1e-9) break;
}
const always = done > 1 - 1e-6;
return {
  mean: always ? mean : null,
  p50: 0.5 in found ? found[0.5] : null,
  p80: 0.8 in found ? found[0.8] : null,
  hit_chance: Math.min(1, done)
};
"""
{% endmacro %}
