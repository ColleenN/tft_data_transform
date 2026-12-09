{{ config(materialized='incremental', full_refresh=var('rebuild_unpacked', false)) }}

SELECT match_id, puuid,
    UPPER(JSON_VALUE(traits, '$.name')) AS name,
    CAST(JSON_VALUE(traits, '$.num_units') AS INT64) AS num_units,
    CAST(JSON_VALUE(traits, '$.tier_current') AS INT64) AS tier_current
FROM    {{ ref('unpacked_boards') }} AS boards, 
        UNNEST(JSON_EXTRACT_ARRAY(trait_list, "$.")) AS traits
{% if is_incremental() %}
WHERE boards.match_id NOT IN (SELECT match_id FROM {{ this }})
{% endif %}
