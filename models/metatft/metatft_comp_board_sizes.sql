-- How a comp did by how many units its boards fielded.

SELECT
    channel, clustering_id, stage, cluster,
    CAST(board_size AS INT64) AS board_size,
    {{ metatft_stats('num_units[board_size]') }}
FROM {{ ref('metatft_latest_details') }},
    UNNEST(JSON_KEYS(num_units, 1)) AS board_size
