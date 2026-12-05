-- The unit sets MetaTFT groups under a comp as its variations, with how each
-- did. variation_index keeps MetaTFT's order.

SELECT
    channel, clustering_id, stage, cluster,
    variation_index,
    JSON_VALUE(variation, '$.units') AS units,
    ARRAY(SELECT UPPER(unit) FROM UNNEST(SPLIT(JSON_VALUE(variation, '$.units'), ',')) AS unit) AS character_ids,
    {{ metatft_stats('variation') }}
FROM {{ ref('metatft_latest_details') }},
    UNNEST(JSON_QUERY_ARRAY(variations)) AS variation WITH OFFSET AS variation_index
