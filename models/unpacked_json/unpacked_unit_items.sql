{{ config(materialized='incremental', full_refresh=var('rebuild_unpacked', false)) }}

WITH initial AS (
    SELECT
	    match_id,
        puuid,
        character_id,
        tier,
        unit_instance_index,
        UPPER(JSON_EXTRACT_SCALAR(items, "$")) AS item_api_name
    FROM {{ ref('unpacked_units') }} AS units,
    UNNEST(JSON_EXTRACT_ARRAY(item_list, "$.")) AS items
    {% if is_incremental() %}
    WHERE units.match_id NOT IN (SELECT match_id FROM {{ this }})
    {% endif %}
)
SELECT *,
    row_number() OVER (
        PARTITION BY
            match_id,
            puuid,
            character_id,
            tier,
            unit_instance_index,
            item_api_name
    )
    AS item_instance_index
FROM initial