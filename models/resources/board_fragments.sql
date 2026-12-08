-- Each board's fielded shop units split into fragments: its core (the units
-- in board_cores' core_set), its caps (cap_set, every cap and tank cap) and
-- its shell, the rest of what it fields. Units are identified by unit_id (API
-- name and role), so a hero form is a unit of its own. A unit fielded more
-- than once counts once, at its highest star level. target_tier is the star level the unit
-- aims for on the board's leveling pattern: 3 on a reroll pattern for units
-- costing no more than its reroll carry, 2 up to
-- var('two_star_target_max_cost'), 1 above that.

WITH boards AS (
    SELECT
        cores.match_id, cores.puuid, cores.tft_set_number, builds.channel, builds.patch,
        cores.leveling_pattern, cores.core_set,
        SPLIT(cores.core_set, ' + ') AS core_unit_ids,
        SPLIT(cores.cap_set, ' + ') AS cap_unit_ids,
        IF(patterns.carry_cost <= {{ var('reroll_max_cost', 3) }}, patterns.carry_cost, NULL) AS reroll_cost
    FROM            {{ ref('board_cores') }} AS cores
        INNER JOIN  {{ ref('match_reference_snapshots') }} AS builds USING (match_id)
        LEFT JOIN   {{ ref('seed_leveling_patterns') }} AS patterns
            ON patterns.set_num = cores.tft_set_number
            AND patterns.leveling_pattern = cores.leveling_pattern
),

units AS (
    SELECT match_id, puuid, unit_id, ANY_VALUE(character_id) AS character_id, MAX(tier) AS tier, ANY_VALUE(rarity) AS cost
    FROM {{ ref('seed_annotated_units') }}
    WHERE shop_unit
    GROUP BY match_id, puuid, unit_id
)

SELECT
    boards.match_id, boards.puuid, boards.tft_set_number, boards.channel, boards.patch,
    boards.leveling_pattern, boards.core_set,
    units.unit_id, units.character_id, units.cost, units.tier,
    CASE
        WHEN units.unit_id IN UNNEST(boards.core_unit_ids) THEN 'core'
        WHEN units.unit_id IN UNNEST(boards.cap_unit_ids) THEN 'cap'
        ELSE 'shell'
    END AS fragment,
    CASE
        WHEN units.cost <= boards.reroll_cost THEN 3
        WHEN units.cost <= {{ var('two_star_target_max_cost', 5) }} THEN 2
        ELSE 1
    END AS target_tier
FROM            boards
    INNER JOIN  units USING (match_id, puuid)
