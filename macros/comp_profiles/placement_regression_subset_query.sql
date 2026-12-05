{#- placement_regression fit separately for a subset and the rest of the
    boards (see placement_regression_sums_query). -#}
{% macro placement_regression_subset_query(
    subset,
    min_group_boards=var('regression_min_boards', 1000),
    min_round_boards=var('regression_min_cell_boards', 30)
) %}
WITH sums AS (
    {{ placement_regression_sums_query(subset=subset, min_round_boards=min_round_boards) }}
)

SELECT * FROM (
    {{ placement_regression_query('sums', min_group_boards=min_group_boards, by_subset=true) }}
)
{% endmacro %}
