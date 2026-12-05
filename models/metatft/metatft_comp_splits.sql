-- How a comp did by players' rank tier (split_type rank, e.g. DIAMOND) and by
-- server (split_type server, e.g. NA1).

SELECT
    channel, clustering_id, stage, cluster,
    'rank' AS split_type,
    split_value,
    {{ metatft_stats('ranks[split_value]') }}
FROM {{ ref('metatft_latest_details') }},
    UNNEST(JSON_KEYS(ranks, 1)) AS split_value

UNION ALL

SELECT
    channel, clustering_id, stage, cluster,
    'server',
    split_value,
    {{ metatft_stats('servers[split_value]') }}
FROM {{ ref('metatft_latest_details') }},
    UNNEST(JSON_KEYS(servers, 1)) AS split_value
