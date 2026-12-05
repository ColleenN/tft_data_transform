{{ config(materialized='table_function', arguments='subset TABLE<match_id STRING, puuid STRING>') }}

{{ comp_resource_sensitivity_query(subset='subset') }}
