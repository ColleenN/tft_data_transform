-- The core sets each family plays, per set, channel and patch. A board's core
-- set and family come from board_families; the family's most common set is
-- its standard core, and every other set is described by how it differs
-- from it, unit by unit (unit_id: API name and role). is_preliminary marks
-- patches still short of the full bar for a common core
-- (family_core_thresholds), whose families can still change as boards come in.

WITH boards AS (
    SELECT
        families.tft_set_number, families.channel, families.patch, families.leveling_pattern,
        families.family,
        families.core_set,
        SPLIT(families.core_set, ' + ') AS core_unit_ids,
        cores.cap_unit_id,
        boards.placement
    FROM            {{ ref('board_families') }} AS families
        INNER JOIN  {{ ref('board_cores') }} AS cores USING (match_id, puuid)
        INNER JOIN  {{ ref('seed_annotated_boards') }} AS boards USING (match_id, puuid)
),

core_sets AS (
    SELECT
        tft_set_number, channel, patch, leveling_pattern, family, core_set,
        ANY_VALUE(core_unit_ids) AS core_unit_ids,
        COUNT(*) AS num_boards,
        AVG(placement) AS avg_placement,
        AVG(IF(placement <= 4, 1, 0)) AS top_4_rate,
        AVG(IF(cap_unit_id IS NOT NULL, 1, 0)) AS cap_rate
    FROM boards
    GROUP BY tft_set_number, channel, patch, leveling_pattern, family, core_set
),

ranked AS (
    SELECT
        *,
        num_boards / SUM(num_boards) OVER family_sets AS family_share,
        ROW_NUMBER() OVER (family_sets ORDER BY num_boards DESC, core_set) AS core_set_rank
    FROM core_sets
    WINDOW family_sets AS (PARTITION BY tft_set_number, channel, patch, leveling_pattern, family)
),

standard AS (
    SELECT tft_set_number, channel, patch, leveling_pattern, family, core_unit_ids AS standard_unit_ids
    FROM ranked
    WHERE core_set_rank = 1
),

compared AS (
    SELECT
        ranked.*,
        ARRAY(
            SELECT unit_id FROM UNNEST(ranked.core_unit_ids) AS unit_id
            WHERE unit_id NOT IN UNNEST(standard.standard_unit_ids)
            ORDER BY unit_id
        ) AS added_ids,
        ARRAY(
            SELECT unit_id FROM UNNEST(standard.standard_unit_ids) AS unit_id
            WHERE unit_id NOT IN UNNEST(ranked.core_unit_ids)
            ORDER BY unit_id
        ) AS dropped_ids
    FROM            ranked
        INNER JOIN  standard USING (tft_set_number, channel, patch, leveling_pattern, family)
)

SELECT
    tft_set_number, channel, patch, leveling_pattern, family, core_set, core_set_rank,
    CASE
        WHEN core_set_rank = 1 THEN 'standard'
        WHEN ARRAY_LENGTH(added_ids) = 1 AND ARRAY_LENGTH(dropped_ids) = 1 THEN 'swap'
        WHEN ARRAY_LENGTH(added_ids) = 1 AND ARRAY_LENGTH(dropped_ids) = 0 THEN 'extra'
        WHEN ARRAY_LENGTH(added_ids) = 0 AND ARRAY_LENGTH(dropped_ids) = 1 THEN 'missing'
        ELSE 'other'
    END AS variant_type,
    ARRAY_TO_STRING(added_ids, ' + ') AS units_added,
    ARRAY_TO_STRING(dropped_ids, ' + ') AS units_dropped,
    num_boards,
    family_share,
    avg_placement,
    top_4_rate,
    cap_rate,
    bars.min_core_boards,
    bars.is_preliminary
FROM            compared
    INNER JOIN  {{ ref('family_core_thresholds') }} AS bars USING (tft_set_number, channel, patch)
