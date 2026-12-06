-- The family each board went for, whether or not it got there. A board's
-- family (board_families) comes from the units it ended with at their target
-- star level holding items, so boards that went for a comp and missed (the
-- reroll carry never hit 3 stars, say) have none, and a family's numbers
-- only count the boards that made it. A board with no family of its own is
-- matched to a family in its set, channel, patch and leveling pattern whose
-- units are all on the board at any star level, its main carry among them.
-- Only families with at least var('family_attempt_min_boards') boards are
-- matched; with several, the one with the most units wins, then the one
-- with the most boards.

WITH boards AS (
    SELECT
        cores.match_id, cores.puuid, cores.tft_set_number, builds.channel, builds.patch,
        cores.leveling_pattern, cores.main_carry_character_id,
        families.family
    FROM            {{ ref('board_cores') }} AS cores
        INNER JOIN  {{ ref('match_reference_snapshots') }} AS builds USING (match_id)
        LEFT JOIN   {{ ref('board_families') }} AS families USING (match_id, puuid)
    WHERE cores.leveling_pattern NOT IN ('undetermined', 'no_carry')
),

families AS (
    SELECT
        tft_set_number, channel, patch, leveling_pattern, family,
        SPLIT(family, ' + ') AS character_ids,
        COUNT(*) AS num_boards
    FROM boards
    WHERE family IS NOT NULL
    GROUP BY tft_set_number, channel, patch, leveling_pattern, family
    HAVING COUNT(*) >= {{ var('family_attempt_min_boards', 100) }}
),

board_units AS (
    SELECT match_id, puuid, ARRAY_AGG(DISTINCT character_id) AS character_ids
    FROM {{ ref('seed_annotated_units') }}
    WHERE shop_unit
    GROUP BY match_id, puuid
),

matches AS (
    SELECT
        boards.match_id, boards.puuid,
        ARRAY_AGG(
            families.family
            ORDER BY ARRAY_LENGTH(families.character_ids) DESC, families.num_boards DESC, families.family
            LIMIT 1
        )[OFFSET(0)] AS family
    FROM            boards
        INNER JOIN  board_units USING (match_id, puuid)
        INNER JOIN  families USING (tft_set_number, channel, patch, leveling_pattern)
    WHERE boards.family IS NULL
        AND boards.main_carry_character_id IN UNNEST(families.character_ids)
        AND (
            SELECT COUNT(*) FROM UNNEST(families.character_ids) AS id
            WHERE id NOT IN UNNEST(board_units.character_ids)
        ) = 0
    GROUP BY boards.match_id, boards.puuid
)

SELECT
    boards.match_id, boards.puuid, boards.tft_set_number, boards.channel, boards.patch,
    boards.leveling_pattern,
    COALESCE(boards.family, matches.family) AS attempted_family,
    boards.family IS NOT NULL AS hit_family
FROM            boards
    LEFT JOIN   matches USING (match_id, puuid)
WHERE COALESCE(boards.family, matches.family) IS NOT NULL
