-- Each board's core and cap (board_core_slots) with its final leveling
-- pattern. board_core_slots lowers a reroll board's pattern for a cheaper
-- carry at 3 stars that holds too few items to be core: it may have been
-- rerolled and lost the items to a carry that got there first, or it may be
-- a cheap unit the comp fields anyway that reached 3 stars while the board
-- rolled for its pricier carries. The comp tells them apart: a rerolled unit
-- is at 3 stars on most of the comp's boards. Its peers are the boards with
-- the same itemized pattern and the same target-star set once that unit is
-- left out (an itemized 3-star unit joins the set). The board keeps the lower
-- pattern when the unit is at 3 stars on at least
-- var('reroll_support_min_share') of them, and otherwise takes the pattern
-- its itemized carries give.

WITH slots AS (
    SELECT
        slots.*,
        IFNULL(builds.channel, '') AS channel_key,
        IFNULL(builds.patch, '') AS patch_key
    FROM            {{ ref('board_core_slots') }} AS slots
        LEFT JOIN   {{ ref('match_reference_snapshots') }} AS builds USING (match_id)
),

supported AS (
    SELECT
        slots.match_id, slots.puuid, slots.tft_set_number, slots.channel_key, slots.patch_key,
        slots.itemized_leveling_pattern, support_id AS character_id,
        ARRAY_TO_STRING(
            ARRAY(SELECT id FROM UNNEST(slots.target_star_character_ids) AS id WHERE id != support_id ORDER BY id),
            ' + '
        ) AS peer_set
    FROM slots, UNNEST(slots.reroll_support_character_ids) AS support_id
    WHERE slots.leveling_pattern != slots.itemized_leveling_pattern
),

support_units AS (
    SELECT DISTINCT tft_set_number, channel_key, patch_key, itemized_leveling_pattern, character_id
    FROM supported
),

peers AS (
    SELECT
        support_units.tft_set_number, support_units.channel_key, support_units.patch_key,
        support_units.itemized_leveling_pattern, support_units.character_id,
        slots.match_id, slots.puuid,
        ARRAY_TO_STRING(
            ARRAY(
                SELECT id FROM UNNEST(slots.target_star_character_ids) AS id
                WHERE id != support_units.character_id ORDER BY id
            ),
            ' + '
        ) AS peer_set
    FROM            support_units
        INNER JOIN  slots USING (tft_set_number, channel_key, patch_key, itemized_leveling_pattern)
),

three_stars AS (
    SELECT DISTINCT match_id, puuid, character_id
    FROM {{ ref('seed_annotated_units') }}
    WHERE shop_unit AND tier >= 3
),

peer_shares AS (
    SELECT
        peers.tft_set_number, peers.channel_key, peers.patch_key, peers.itemized_leveling_pattern,
        peers.character_id, peers.peer_set,
        COUNTIF(three_stars.match_id IS NOT NULL) / COUNT(*) AS three_star_share
    FROM            peers
        LEFT JOIN   three_stars USING (match_id, puuid, character_id)
    GROUP BY
        peers.tft_set_number, peers.channel_key, peers.patch_key, peers.itemized_leveling_pattern,
        peers.character_id, peers.peer_set
),

kept AS (
    SELECT
        supported.match_id, supported.puuid,
        LOGICAL_OR(peer_shares.three_star_share >= {{ var('reroll_support_min_share', 0.5) }}) AS keeps_reroll
    FROM            supported
        INNER JOIN  peer_shares
            USING (tft_set_number, channel_key, patch_key, itemized_leveling_pattern, character_id, peer_set)
    GROUP BY supported.match_id, supported.puuid
)

SELECT
    slots.* EXCEPT (
        channel_key, patch_key, reroll_support_character_ids, itemized_leveling_pattern, leveling_pattern
    ),
    IF(kept.keeps_reroll = FALSE, slots.itemized_leveling_pattern, slots.leveling_pattern) AS leveling_pattern
FROM            slots
    LEFT JOIN   kept USING (match_id, puuid)
