{# Exists only so unit tests can exercise the macro's subset argument; enable with --vars '{macro_harnesses: true}'. #}
{{ config(enabled=var('macro_harnesses', false), materialized='view') }}

SELECT *
FROM ({{ placement_regression_sums_query(subset=ref('comp_board_inputs'), min_round_boards=2) }})
WHERE term IN ('board_gold', 'placement') AND other_term IN ('board_gold', 'placement')
