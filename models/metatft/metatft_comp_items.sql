-- How a comp did when any of its units held an item, over every holder.

SELECT
    channel, clustering_id, stage, cluster,
    UPPER(item_name) AS item_api_name,
    {{ metatft_stats('items[item_name]') }}
FROM {{ ref('metatft_latest_details') }},
    UNNEST(JSON_KEYS(items, 1)) AS item_name
