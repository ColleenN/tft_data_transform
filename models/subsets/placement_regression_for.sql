{{ config(
    materialized='table_function',
    arguments='subset TABLE<match_id STRING, puuid STRING>, min_group_boards INT64, min_round_boards INT64',
) }}

WITH sums AS (
    {{ placement_regression_sums_query(subset='subset', min_round_boards='min_round_boards') }}
)

SELECT * FROM (
    {{ placement_regression_query('sums', min_group_boards='min_group_boards', by_subset=true) }}
)
