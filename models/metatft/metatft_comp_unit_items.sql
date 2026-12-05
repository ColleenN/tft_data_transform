-- How a comp did when one of its units held an item. MetaTFT lists items for
-- only some of a comp's units, not just the ones in its name.

SELECT
    channel, clustering_id, stage, cluster,
    UPPER(unit_name) AS character_id,
    UPPER(JSON_VALUE(item, '$.item')) AS item_api_name,
    {{ metatft_stats('item') }}
FROM {{ ref('metatft_latest_details') }},
    UNNEST(JSON_KEYS(units, 1)) AS unit_name,
    UNNEST(JSON_QUERY_ARRAY(units[unit_name], '$.items')) AS item
