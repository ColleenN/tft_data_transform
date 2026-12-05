{{ config(materialized='table_function', arguments='subset TABLE<match_id STRING, puuid STRING>') }}

{{ comp_placement_profiles_query(subset='subset') }}
