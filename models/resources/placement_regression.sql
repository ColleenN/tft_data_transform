{% set solve_ols %}
-- Least squares from summed products: xx is the upper triangle of X'X row by
-- row, xy is X'y. Returns each coefficient's standard error and, for every
-- term after the first, its ratio to the first term's coefficient with a
-- delta-method standard error.
CREATE TEMP FUNCTION solve_ols(xx ARRAY<FLOAT64>, xy ARRAY<FLOAT64>, yy FLOAT64, dof FLOAT64)
RETURNS STRUCT<
    coefficients ARRAY<FLOAT64>, standard_errors ARRAY<FLOAT64>, r_squared FLOAT64,
    ratios ARRAY<FLOAT64>, ratio_standard_errors ARRAY<FLOAT64>
>
LANGUAGE js AS r"""
  const k = xy.length;
  const a = [];
  let n = 0;
  for (let i = 0; i < k; i++) a.push(new Array(2 * k).fill(0));
  for (let i = 0; i < k; i++) {
    for (let j = i; j < k; j++) { a[i][j] = xx[n]; a[j][i] = xx[n]; n++; }
    a[i][k + i] = 1;
  }
  for (let c = 0; c < k; c++) {
    let pivot = c;
    for (let r = c + 1; r < k; r++) if (Math.abs(a[r][c]) > Math.abs(a[pivot][c])) pivot = r;
    [a[c], a[pivot]] = [a[pivot], a[c]];
    if (a[c][c] === 0) return null;
    const d = a[c][c];
    for (let j = 0; j < 2 * k; j++) a[c][j] /= d;
    for (let r = 0; r < k; r++) {
      if (r === c) continue;
      const f = a[r][c];
      for (let j = 0; j < 2 * k; j++) a[r][j] -= f * a[c][j];
    }
  }
  const inv = a.map(row => row.slice(k));
  const beta = inv.map(row => row.reduce((s, v, j) => s + v * xy[j], 0));
  const sse = yy - beta.reduce((s, b, i) => s + b * xy[i], 0);
  const s2 = sse / dof;
  const se = inv.map((row, i) => Math.sqrt(row[i] * s2));
  const ratios = [], ratioSe = [];
  for (let i = 1; i < k; i++) {
    const g0 = -beta[i] / (beta[0] * beta[0]), gi = 1 / beta[0];
    const v = s2 * (g0 * g0 * inv[0][0] + 2 * g0 * gi * inv[0][i] + gi * gi * inv[i][i]);
    ratios.push(beta[i] / beta[0]);
    ratioSe.push(Math.sqrt(v));
  }
  return {
    coefficients: beta, standard_errors: se, r_squared: 1 - sse / yy,
    ratios: ratios, ratio_standard_errors: ratioSe
  };
""";
{% endset %}

{{ config(sql_header=solve_ols) }}

-- How a board's gold and items order the boards knocked out in the same
-- round, per set, channel, patch, leveling pattern and has_emblem_granter:
-- placement on board_gold and item counts (placement_regression_sums) with
-- baseline-round fixed effects. Coefficients are placements per gold or per
-- item (negative is better); gold_equivalent is an item's coefficient over
-- board_gold's, the board gold worth the same placement. Groups with fewer
-- than var('regression_min_boards') boards are left out.

WITH fit_inputs AS (
    SELECT
        tft_set_number, channel, patch, leveling_pattern, has_emblem_granter,
        ANY_VALUE(num_boards) AS num_boards,
        ANY_VALUE(num_rounds) AS num_rounds,
        ARRAY_AGG(IF(other_term != 'placement', total, NULL) IGNORE NULLS ORDER BY term_index, other_index) AS xx,
        ARRAY_AGG(IF(other_term = 'placement' AND term != 'placement', total, NULL) IGNORE NULLS ORDER BY term_index) AS xy,
        ARRAY_AGG(IF(other_term = 'placement' AND term != 'placement', term, NULL) IGNORE NULLS ORDER BY term_index) AS terms,
        SUM(IF(term = 'placement' AND other_term = 'placement', total, 0)) AS yy
    FROM {{ ref('placement_regression_sums') }}
    GROUP BY tft_set_number, channel, patch, leveling_pattern, has_emblem_granter
    HAVING num_boards >= {{ var('regression_min_boards', 1000) }}
),

fits AS (
    SELECT
        * EXCEPT (xx, xy, yy),
        solve_ols(xx, xy, yy, num_boards - num_rounds - ARRAY_LENGTH(terms)) AS fit
    FROM fit_inputs
)

SELECT
    tft_set_number, channel, patch, leveling_pattern, has_emblem_granter, num_boards,
    fit.r_squared,
    term,
    fit.coefficients[OFFSET(term_offset)] AS coefficient,
    fit.standard_errors[OFFSET(term_offset)] AS standard_error,
    SAFE_DIVIDE(fit.coefficients[OFFSET(term_offset)], fit.standard_errors[OFFSET(term_offset)]) AS t_stat,
    IF(term_offset = 0, NULL, fit.ratios[OFFSET(term_offset - 1)]) AS gold_equivalent,
    IF(term_offset = 0, NULL, fit.ratio_standard_errors[OFFSET(term_offset - 1)]) AS gold_equivalent_standard_error
FROM fits, UNNEST(fits.terms) AS term WITH OFFSET AS term_offset
