{# Exists only so unit tests can exercise the macro's subset argument; enable with --vars '{macro_harnesses: true}'. #}
{{ config(enabled=var('macro_harnesses', false), materialized='view') }}

{{ comp_placement_profiles_query(subset=ref('comp_board_inputs')) }}
