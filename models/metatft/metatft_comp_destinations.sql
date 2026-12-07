-- Where the boards on a stage 2-4 comp ended up: the stage 5 comps they
-- reached, or the stage they dropped out before (to_cluster -1), from
-- metatft_comp_lineage. Each stage 5 comp gets one row per family it matches
-- (metatft_family_matches), so a comp shared by the reroll and fast_8
-- versions of a board shows both. Rows without a family have none. Since a
-- destination repeats for each of its families, sum probability over
-- destinations (or divide by num_matched_families), not over rows.

WITH families AS (
    SELECT
        channel, clustering_id, cluster, tft_set_number, patch, leveling_pattern, family,
        similarity, core_min_share,
        COUNT(*) OVER (PARTITION BY channel, clustering_id, cluster) AS num_matched_families
    FROM {{ ref('metatft_family_matches') }}
    WHERE stage = 5 AND is_match
)

SELECT
    lineage.channel, lineage.clustering_id,
    lineage.from_stage, lineage.from_cluster, lineage.to_stage, lineage.to_cluster,
    lineage.probability, lineage.final_place_avg,
    families.tft_set_number, families.patch, families.leveling_pattern, families.family,
    families.similarity, families.core_min_share,
    COALESCE(families.num_matched_families, 0) AS num_matched_families
FROM            {{ ref('metatft_comp_lineage') }} AS lineage
    LEFT JOIN   families
        ON lineage.to_stage = 5
        AND families.channel = lineage.channel
        AND families.clustering_id = lineage.clustering_id
        AND families.cluster = lineage.to_cluster
WHERE lineage.direction = 'to'
    AND (lineage.to_stage = 5 OR lineage.to_cluster = '-1')
