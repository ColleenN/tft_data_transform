{#
  solve_ols(xx, xy, yy, dof): least squares from summed products. xx is the
  upper triangle of X'X row by row, xy is X'y. Returns each coefficient's
  standard error and, for every term after the first, its ratio to the first
  term's coefficient with a delta-method standard error.
#}

{% macro solve_ols_function() -%}
`{{ target.database }}.{{ target.schema }}.solve_ols`
{%- endmacro %}

{% macro create_solve_ols_function() %}
CREATE OR REPLACE FUNCTION {{ solve_ols_function() }}(xx ARRAY<FLOAT64>, xy ARRAY<FLOAT64>, yy FLOAT64, dof FLOAT64)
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
"""
{% endmacro %}
