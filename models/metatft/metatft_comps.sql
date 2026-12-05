-- One row per comp per clustering. MetaTFT renumbers clusters when it
-- re-clusters, so (clustering_id, stage, cluster) names a comp only within its
-- clustering; character_ids, its units, carries across clusterings and is
-- uppercased like the match records' character_id.

SELECT
    channel,
    tft_set,
    SAFE_CAST(REGEXP_EXTRACT(tft_set, r'(\d+)$') AS INT64) AS set_number,
    clustering_id,
    clustering_created_at,
    last_updated,
    sample_size,
    latest_patch_sample_size,
    stage,
    cluster,
    name,
    ARRAY(SELECT UPPER(unit) FROM UNNEST(SPLIT(name, ',')) AS unit) AS character_ids,
    {{ metatft_stats('stats') }},
    {{ metatft_stats('latest_stats', 'latest_') }},
    forwards_link_void,
    {{ metatft_stats('stage_stats', 'stage_') }},
    {{ metatft_stats('stage_latest_stats', 'stage_latest_') }},
    captured_at,
    source_object
FROM {{ ref('metatft_latest_overview') }}
