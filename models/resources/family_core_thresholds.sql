-- How many boards a core set needs to count as common in core_shell_profiles
-- and core_parents, per set, channel and patch. A fixed bar leaves most of a
-- new patch's boards without a family, so the bar slides with the patch's
-- boards: var('family_core_min_share') of them, no lower than
-- var('family_core_floor_boards') and no higher than
-- var('family_core_min_boards'). Until a patch reaches the full bar its
-- families are preliminary: cores near the bar can still split off or merge
-- as boards come in. Boards still undetermined or with no carry don't count,
-- as in the models that use the bar.

WITH boards AS (
    SELECT DISTINCT match_id, puuid, tft_set_number, channel, patch
    FROM {{ ref('board_fragments') }}
    WHERE leveling_pattern NOT IN ('undetermined', 'no_carry')
),

patches AS (
    SELECT tft_set_number, channel, patch, COUNT(*) AS patch_boards
    FROM boards
    GROUP BY tft_set_number, channel, patch
),

bars AS (
    SELECT
        *,
        CAST(LEAST(
            {{ var('family_core_min_boards', 50) }},
            GREATEST(
                {{ var('family_core_floor_boards', 10) }},
                CEIL(patch_boards * {{ var('family_core_min_share', 0.0005) }})
            )
        ) AS INT64) AS min_core_boards
    FROM patches
)

SELECT
    *,
    min_core_boards < {{ var('family_core_min_boards', 50) }} AS is_preliminary
FROM bars
