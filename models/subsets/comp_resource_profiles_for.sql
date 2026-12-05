{{ config(materialized='table_function', arguments='subset TABLE<match_id STRING, puuid STRING>') }}

{{ comp_resource_profiles_query(subset='subset') }}
