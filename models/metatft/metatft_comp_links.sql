-- forwards_links[i] and backwards_links[i] are MetaTFT's weights for a comp
-- leading to, or coming from, cluster i of the next or previous stage (a
-- cluster is its comp's position in its stage). They aren't shares: a comp's
-- weights add up to neither 1 nor its count. Zero weights are left out.

WITH links AS (
    SELECT
        channel, clustering_id, stage, cluster,
        'forwards' AS direction,
        stage + 1 AS linked_stage,
        CAST(link_index AS STRING) AS linked_cluster,
        SAFE_CAST(JSON_VALUE(weight) AS FLOAT64) AS weight
    FROM {{ ref('metatft_latest_overview') }},
        UNNEST(JSON_QUERY_ARRAY(forwards_links)) AS weight WITH OFFSET AS link_index

    UNION ALL

    SELECT
        channel, clustering_id, stage, cluster,
        'backwards',
        stage - 1,
        CAST(link_index AS STRING),
        SAFE_CAST(JSON_VALUE(weight) AS FLOAT64)
    FROM {{ ref('metatft_latest_overview') }},
        UNNEST(JSON_QUERY_ARRAY(backwards_links)) AS weight WITH OFFSET AS link_index
)

SELECT *
FROM links
WHERE weight > 0
