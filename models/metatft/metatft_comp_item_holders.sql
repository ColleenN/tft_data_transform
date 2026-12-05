-- How a comp did when an item was on a given unit. Unlike
-- metatft_comp_unit_items, this covers every unit that held the item.

SELECT
    channel, clustering_id, stage, cluster,
    UPPER(item_name) AS item_api_name,
    UPPER(unit_name) AS character_id,
    {{ metatft_stats('items[item_name].units[unit_name]') }}
FROM {{ ref('metatft_latest_details') }},
    UNNEST(JSON_KEYS(items, 1)) AS item_name,
    UNNEST(JSON_KEYS(items[item_name].units, 1)) AS unit_name
