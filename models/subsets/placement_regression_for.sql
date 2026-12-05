{{ config(
    materialized='table_function',
    arguments='subset TABLE<match_id STRING, puuid STRING>, min_group_boards INT64, min_round_boards INT64',
) }}

{{ placement_regression_subset_query('subset', min_group_boards='min_group_boards', min_round_boards='min_round_boards') }}
