-- How a comp did by the comp its boards came from (direction from, the
-- previous stage) or went on to (to, the next stage). MetaTFT weights these
-- boards, so the counts are fractional. latest_ stats cover the latest patch,
-- whose comps are a subset of the clustering's.

WITH maps AS (
    SELECT
        channel, clustering_id, stage, cluster,
        'from' AS direction,
        stage - 1 AS linked_stage,
        transition_from_stats AS all_stats,
        transition_from_stats_latest AS latest_stats
    FROM {{ ref('metatft_latest_details') }}

    UNION ALL

    SELECT
        channel, clustering_id, stage, cluster,
        'to',
        stage + 1,
        transition_to_stats,
        transition_to_stats_latest
    FROM {{ ref('metatft_latest_details') }}
)

SELECT
    channel, clustering_id, stage, cluster, direction, linked_stage, linked_cluster,
    {{ metatft_stats('all_stats[linked_cluster]', count_type='FLOAT64') }},
    {{ metatft_stats('latest_stats[linked_cluster]', 'latest_', count_type='FLOAT64') }}
FROM maps, UNNEST(JSON_KEYS(all_stats, 1)) AS linked_cluster
