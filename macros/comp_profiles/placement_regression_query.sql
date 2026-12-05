{#- How a board's gold and items order the boards knocked out in the same
    round, per set, channel, patch, leveling pattern and has_emblem_granter:
    placement on board_gold and item counts (placement_regression_sums) with
    baseline-round fixed effects. Coefficients are placements per gold or per
    item (negative is better); gold_equivalent is an item's coefficient over
    board_gold's, the board gold worth the same placement. Groups with fewer
    than min_group_boards boards (var('regression_min_boards') by default)
    are left out. With by_subset, the sums carry in_subset and the subset and
    the rest are fit separately. -#}
{% macro placement_regression_query(sums, min_group_boards=var('regression_min_boards', 1000), by_subset=false) %}
{%- set subset_key = ', in_subset' if by_subset else '' %}
WITH fit_inputs AS (
    SELECT
        tft_set_number, channel, patch{{ subset_key }}, leveling_pattern, has_emblem_granter,
        ANY_VALUE(num_boards) AS num_boards,
        ANY_VALUE(num_rounds) AS num_rounds,
        ARRAY_AGG(IF(other_term != 'placement', total, NULL) IGNORE NULLS ORDER BY term_index, other_index) AS xx,
        ARRAY_AGG(IF(other_term = 'placement' AND term != 'placement', total, NULL) IGNORE NULLS ORDER BY term_index) AS xy,
        ARRAY_AGG(IF(other_term = 'placement' AND term != 'placement', term, NULL) IGNORE NULLS ORDER BY term_index) AS terms,
        SUM(IF(term = 'placement' AND other_term = 'placement', total, 0)) AS yy
    FROM {{ sums }}
    GROUP BY tft_set_number, channel, patch{{ subset_key }}, leveling_pattern, has_emblem_granter
    HAVING num_boards >= {{ min_group_boards }}
),

fits AS (
    SELECT
        * EXCEPT (xx, xy, yy),
        {{ solve_ols_function() }}(xx, xy, yy, num_boards - num_rounds - ARRAY_LENGTH(terms)) AS fit
    FROM fit_inputs
)

SELECT
    tft_set_number, channel, patch{{ subset_key }}, leveling_pattern, has_emblem_granter, num_boards,
    fit.r_squared,
    term,
    fit.coefficients[OFFSET(term_offset)] AS coefficient,
    fit.standard_errors[OFFSET(term_offset)] AS standard_error,
    SAFE_DIVIDE(fit.coefficients[OFFSET(term_offset)], fit.standard_errors[OFFSET(term_offset)]) AS t_stat,
    IF(term_offset = 0, NULL, fit.ratios[OFFSET(term_offset - 1)]) AS gold_equivalent,
    IF(term_offset = 0, NULL, fit.ratio_standard_errors[OFFSET(term_offset - 1)]) AS gold_equivalent_standard_error
FROM fits, UNNEST(fits.terms) AS term WITH OFFSET AS term_offset
{% endmacro %}
