-- A board's units split into its core and its cap, counting full items only
-- (everything but loose components and Thief's Gloves; emblems count).
-- A unit holding var('utility_holder_min_items') or more utility items
-- (seed_utility_items) is an item holder when another unit on its side
-- holds var('core_min_full_items') or more other full items: a carry would
-- take three stat items over those if it could, so the utility went to
-- whoever was left. Item holders sit in the shell, neither core nor cap.
-- A main unit holding utility items because nobody else has better ones
-- stays as it is. Units are identified by
-- unit_id, API name and role together, so a hero augment's unit in its hero
-- form (seed_annotated_units) is a different unit from its base form. A unit
-- is a tank when its unit_role is a tank role, and a carry otherwise,
-- fighters and hero forms included.
--
-- Comps have a core, plus carries they cap with when they have the resources
-- to spare. Caps cost more than the core, so the cheapest carry with at least
-- var('core_min_full_items') full items sets the core's cost, and any carry
-- with that many items costing more (and at least var('cap_min_cost')) is a
-- cap. Pricier units holding a single item are usually item holders or
-- utility, not caps. When the core's cheapest carry costs up to
-- var('reroll_max_cost') but the board isn't a reroll, its pattern comes from
-- the cheapest itemized unit costing more at its target star level, and no
-- unit costing up to that is a cap or tank cap: a 3-cost holding utility
-- items doesn't make the 4-cost carry beside it a cap on a fast 8 board.
-- The cost floor keeps reroll boards that also reroll a slightly pricier
-- carry (a 1-cost with a 2-cost, say) in one core. Costs a tier apart can be
-- rerolled together (1 and 2, or 2 and 3), but no level has good odds for
-- costs further apart, so on a reroll board a 3-star unit with that many items
-- costing at least var('reroll_cap_min_cost_gap') more than the reroll carry
-- is a cap too (a 3-star 3-cost on a 1-cost reroll), or a tank cap if it's a
-- tank. Late boards cap with tanks
-- too (a 5-cost tank on a 4-cost carry board), so a tank with that many items
-- costing more than the core and at least var('tank_cap_min_cost') is a tank
-- cap; other tanks are core. When the tank cap took every tank item, the main
-- tank is the board's best other tank costing under var('tank_cap_min_cost')
-- (highest star, then cost), even though it holds none, so the board stays in
-- its core's family.
-- A unit costing var('always_cap_min_cost') or more (Set 19's 7-costs, which
-- only show up once a board reaches level 10) is always a cap or tank cap,
-- whatever it holds, and never sets the core's cost or the pattern: it sits on
-- top of whatever board got that far. A board at that level has room for more
-- than one cap, so it fills the cap slot only when the board has no cheaper
-- cap, and cap_unit_ids lists every cap and tank cap.
-- A 3-star unit costing var('three_star_cap_min_cost') or more with that many
-- items is a cap too, usually on fast 8 and 9 boards, where it's most often
-- the core's own main carry or tank. It stays in the core and also fills the
-- cap (or tank cap) slot, ahead of any other cap there.
--
-- Within the core, the main unit on each side holds the most full items, and
-- a second unit on that side with var('core_min_full_items') or more is its
-- secondary. The main core carry's cost sets the leveling pattern
-- (seed_leveling_patterns), so a capped board stays in its core's pattern.
-- Reroll boards are the exception. Their carries all aim for 3 stars, and
-- whichever gets there first takes the items, so a 1-cost reroll can end with
-- a 2-cost carry holding the most. When a cheaper core carry also reached 3
-- stars (costs up to var('reroll_max_cost')), its cost sets the pattern.
-- On a board with such a reroll carry, a cheaper carry at 3 stars counts
-- even holding fewer items, or none: it can end up unitemized when another
-- carry got there first. Only costs under var('reroll_cap_min_cost_gap')
-- below the reroll carry count, since costs further apart aren't rerolled
-- together. A cheap unit already on the board can also reach 3 stars along
-- the way, so these units are listed (reroll_support_unit_ids) with
-- the pattern the itemized carries alone give (itemized_leveling_pattern),
-- and board_cores decides which pattern the board keeps.
-- A main carry costing up to var('reroll_max_cost') that isn't at 3 stars
-- doesn't make a reroll on its own: when the board has a pricier itemized
-- unit at its target star level (a 2-star 4-cost tank behind a 2-star 3-cost
-- carry, say), the board leveled past its carry, and the cheapest such
-- unit's cost sets the pattern, the way the cheapest carry sets the core's.
-- Before var('leveling_pattern_from_stage'), nearly every board itemizes
-- cheap units, so the pattern is undetermined.
--
-- Which carry holds the most items depends on which reached its target star
-- level first, so the target-star set (core units at their target star level
-- holding any full item) describes the comp better than the itemized core:
-- 3 stars for costs up to var('reroll_max_cost'), 2 up to
-- var('two_star_target_max_cost'), 1 above that.

{% set core_min_full_items = var('core_min_full_items', 2) %}
{% set always_cap_min_cost = var('always_cap_min_cost', 7) %}

WITH unit_items AS (
    SELECT
        items.match_id, items.puuid, items.character_id, items.tier, items.unit_instance_index,
        COUNTIF(IFNULL(items.num_components, 0) = 0 AND IFNULL(items.num_tg_items, 0) = 0) AS full_items,
        COUNTIF(IFNULL(items.num_components, 0) = 0 AND utility.item_api_name IS NOT NULL) AS utility_items
    FROM            {{ ref('seed_annotated_unit_items') }} AS items
        LEFT JOIN   {{ ref('seed_annotated_boards') }} AS boards USING (match_id, puuid)
        LEFT JOIN   {{ ref('seed_utility_items') }} AS utility
            ON utility.set_num = boards.tft_set_number
            AND utility.item_api_name = items.item_api_name
    GROUP BY items.match_id, items.puuid, items.character_id, items.tier, items.unit_instance_index
),

itemized_candidates AS (
    SELECT
        units.match_id, units.puuid, units.character_id, units.unit_id, units.tier, units.rarity AS cost,
        unit_items.full_items,
        unit_items.utility_items,
        IF(IFNULL(units.unit_role, '') LIKE '%Tank%', 'tank', 'carry') AS side
    FROM            {{ ref('seed_annotated_units') }} AS units
        INNER JOIN  unit_items USING (match_id, puuid, character_id, tier, unit_instance_index)
    WHERE units.shop_unit AND unit_items.full_items > 0
),

itemized_units AS (
    SELECT * EXCEPT (utility_items, has_stat_items, side_stat_holders)
    FROM (
        SELECT
            *,
            full_items - utility_items >= {{ core_min_full_items }} AS has_stat_items,
            COUNTIF(full_items - utility_items >= {{ core_min_full_items }})
                OVER (PARTITION BY match_id, puuid, side) AS side_stat_holders
        FROM itemized_candidates
    )
    WHERE utility_items < {{ var('utility_holder_min_items', 2) }}
        OR side_stat_holders - IF(has_stat_items, 1, 0) = 0
),

itemized_core_costs AS (
    SELECT
        match_id, puuid,
        MIN(cost) AS core_cost,
        MIN(IF(cost <= {{ var('reroll_max_cost', 3) }} AND tier >= 3, cost, NULL)) AS reroll_cost
    FROM itemized_units
    WHERE side = 'carry' AND full_items >= {{ core_min_full_items }} AND cost < {{ always_cap_min_cost }}
    GROUP BY match_id, puuid
),

core_costs AS (
    SELECT
        itemized_core_costs.match_id, itemized_core_costs.puuid, itemized_core_costs.core_cost,
        itemized_core_costs.reroll_cost AS itemized_reroll_cost,
        LEAST(itemized_core_costs.reroll_cost, IFNULL(MIN(units.rarity), itemized_core_costs.reroll_cost))
            AS reroll_cost,
        ARRAY_AGG(
            DISTINCT IF(units.rarity < itemized_core_costs.reroll_cost, units.unit_id, NULL) IGNORE NULLS
        ) AS reroll_support_unit_ids
    FROM            itemized_core_costs
        LEFT JOIN   {{ ref('seed_annotated_units') }} AS units
            ON units.match_id = itemized_core_costs.match_id
            AND units.puuid = itemized_core_costs.puuid
            AND units.shop_unit
            AND units.tier >= 3
            AND IFNULL(units.unit_role, '') NOT LIKE '%Tank%'
            AND units.rarity > itemized_core_costs.reroll_cost - {{ var('reroll_cap_min_cost_gap', 2) }}
    GROUP BY
        itemized_core_costs.match_id, itemized_core_costs.puuid,
        itemized_core_costs.core_cost, itemized_core_costs.reroll_cost
),

target_star_costs AS (
    SELECT match_id, puuid, MIN(cost) AS target_star_cost
    FROM itemized_units
    WHERE cost > {{ var('reroll_max_cost', 3) }}
        AND cost < {{ always_cap_min_cost }}
        AND tier >= IF(cost <= {{ var('two_star_target_max_cost', 5) }}, 2, 1)
    GROUP BY match_id, puuid
),

pattern_costs AS (
    SELECT core_costs.match_id, core_costs.puuid, target_star_costs.target_star_cost AS pattern_cost
    FROM            core_costs
        INNER JOIN  target_star_costs USING (match_id, puuid)
    WHERE core_costs.reroll_cost IS NULL AND core_costs.core_cost <= {{ var('reroll_max_cost', 3) }}
),

slotted_units AS (
    SELECT
        itemized_units.*,
        CASE
            WHEN itemized_units.cost >= {{ always_cap_min_cost }}
            THEN IF(itemized_units.side = 'tank', 'tank_cap', 'cap')
            WHEN itemized_units.side = 'carry'
                AND itemized_units.full_items >= {{ core_min_full_items }}
                AND itemized_units.cost > core_costs.core_cost
                AND itemized_units.cost >= {{ var('cap_min_cost', 4) }}
                AND itemized_units.cost > IFNULL(pattern_costs.pattern_cost, 0)
            THEN 'cap'
            WHEN itemized_units.full_items >= {{ core_min_full_items }}
                AND itemized_units.tier >= 3
                AND itemized_units.cost >= core_costs.reroll_cost + {{ var('reroll_cap_min_cost_gap', 2) }}
            THEN IF(itemized_units.side = 'tank', 'tank_cap', 'cap')
            WHEN itemized_units.side = 'tank'
                AND itemized_units.full_items >= {{ core_min_full_items }}
                AND itemized_units.cost > core_costs.core_cost
                AND itemized_units.cost >= {{ var('tank_cap_min_cost', 5) }}
                AND itemized_units.cost > IFNULL(pattern_costs.pattern_cost, 0)
            THEN 'tank_cap'
            ELSE itemized_units.side
        END AS slot,
        itemized_units.tier >= 3
            AND itemized_units.cost >= {{ var('three_star_cap_min_cost', 4) }}
            AND itemized_units.full_items >= {{ core_min_full_items }} AS three_star_cap,
        IF(
            itemized_units.tier >= CASE
                WHEN itemized_units.cost <= {{ var('reroll_max_cost', 3) }} THEN 3
                WHEN itemized_units.cost <= {{ var('two_star_target_max_cost', 5) }} THEN 2
                ELSE 1
            END,
            itemized_units.unit_id, NULL
        ) AS target_star_unit_id
    FROM            itemized_units
        LEFT JOIN   core_costs USING (match_id, puuid)
        LEFT JOIN   pattern_costs USING (match_id, puuid)
),

ranked AS (
    SELECT
        match_id, puuid, slot,
        ARRAY_AGG(
            STRUCT(character_id, unit_id, cost, tier, full_items)
            ORDER BY full_items DESC, tier DESC, cost DESC, unit_id
            LIMIT 2
        ) AS top_units
    FROM slotted_units
    GROUP BY match_id, puuid, slot
),

core_units AS (
    SELECT
        match_id, puuid,
        ARRAY_AGG(
            IF(full_items >= {{ core_min_full_items }}, unit_id, NULL) IGNORE NULLS
            ORDER BY unit_id
        ) AS core_unit_ids,
        ARRAY_AGG(DISTINCT target_star_unit_id IGNORE NULLS ORDER BY target_star_unit_id)
            AS target_star_unit_ids
    FROM slotted_units
    WHERE slot IN ('carry', 'tank')
    GROUP BY match_id, puuid
),

unitemized_tanks AS (
    SELECT
        units.match_id, units.puuid,
        ARRAY_AGG(
            STRUCT(units.character_id, units.unit_id, units.rarity AS cost, units.tier, 0 AS full_items)
            ORDER BY units.tier DESC, units.rarity DESC, units.unit_id
            LIMIT 1
        ) AS top_units
    FROM            {{ ref('seed_annotated_units') }} AS units
        LEFT JOIN   itemized_units USING (match_id, puuid, character_id, tier)
    WHERE units.shop_unit AND IFNULL(units.unit_role, '') LIKE '%Tank%' AND itemized_units.match_id IS NULL
        AND units.rarity < {{ var('tank_cap_min_cost', 5) }}
    GROUP BY units.match_id, units.puuid
),

carries AS (SELECT match_id, puuid, top_units FROM ranked WHERE slot = 'carry'),
tanks AS (
    SELECT match_id, puuid, top_units FROM ranked WHERE slot = 'tank'
    UNION ALL
    SELECT unitemized_tanks.match_id, unitemized_tanks.puuid, unitemized_tanks.top_units
    FROM            unitemized_tanks
        INNER JOIN  ranked AS tank_caps
            ON tank_caps.match_id = unitemized_tanks.match_id
            AND tank_caps.puuid = unitemized_tanks.puuid
            AND tank_caps.slot = 'tank_cap'
        LEFT JOIN   ranked AS core_tanks
            ON core_tanks.match_id = unitemized_tanks.match_id
            AND core_tanks.puuid = unitemized_tanks.puuid
            AND core_tanks.slot = 'tank'
    WHERE core_tanks.match_id IS NULL
),
cap_slots AS (
    SELECT
        match_id, puuid,
        CASE
            WHEN slot IN ('cap', 'tank_cap') THEN slot
            WHEN three_star_cap THEN IF(side = 'tank', 'tank_cap', 'cap')
        END AS cap_slot,
        ARRAY_AGG(
            STRUCT(character_id, unit_id, cost, tier, full_items)
            ORDER BY three_star_cap DESC, cost >= {{ always_cap_min_cost }}, full_items DESC, tier DESC, cost DESC, unit_id
            LIMIT 1
        ) AS top_units
    FROM slotted_units
    WHERE slot IN ('cap', 'tank_cap') OR three_star_cap
    GROUP BY match_id, puuid, cap_slot
),

all_caps AS (
    SELECT match_id, puuid, ARRAY_AGG(DISTINCT unit_id ORDER BY unit_id) AS cap_unit_ids
    FROM slotted_units
    WHERE slot IN ('cap', 'tank_cap') OR three_star_cap
    GROUP BY match_id, puuid
),

caps AS (SELECT match_id, puuid, top_units FROM cap_slots WHERE cap_slot = 'cap'),
tank_caps AS (SELECT match_id, puuid, top_units FROM cap_slots WHERE cap_slot = 'tank_cap')

SELECT
    boards.match_id,
    boards.puuid,
    boards.tft_set_number,
    {% for side in ['carry', 'tank'] %}
    {{ side }}_units.top_units[SAFE_OFFSET(0)].character_id AS main_{{ side }}_character_id,
    {{ side }}_units.top_units[SAFE_OFFSET(0)].unit_id AS main_{{ side }}_unit_id,
    {{ side }}_units.top_units[SAFE_OFFSET(0)].cost AS main_{{ side }}_cost,
    {{ side }}_units.top_units[SAFE_OFFSET(0)].tier AS main_{{ side }}_tier,
    {{ side }}_units.top_units[SAFE_OFFSET(0)].full_items AS main_{{ side }}_full_items,
    IF({{ side }}_units.top_units[SAFE_OFFSET(1)].full_items >= {{ core_min_full_items }},
        {{ side }}_units.top_units[SAFE_OFFSET(1)].character_id, NULL) AS secondary_{{ side }}_character_id,
    IF({{ side }}_units.top_units[SAFE_OFFSET(1)].full_items >= {{ core_min_full_items }},
        {{ side }}_units.top_units[SAFE_OFFSET(1)].unit_id, NULL) AS secondary_{{ side }}_unit_id,
    IF({{ side }}_units.top_units[SAFE_OFFSET(1)].full_items >= {{ core_min_full_items }},
        {{ side }}_units.top_units[SAFE_OFFSET(1)].full_items, NULL) AS secondary_{{ side }}_full_items,
    {% endfor %}
    IFNULL(core_units.core_unit_ids, []) AS core_unit_ids,
    ARRAY_TO_STRING(IFNULL(core_units.core_unit_ids, []), ' + ') AS core_set,
    IFNULL(core_units.target_star_unit_ids, []) AS target_star_unit_ids,
    ARRAY_TO_STRING(IFNULL(core_units.target_star_unit_ids, []), ' + ') AS target_star_set,
    cap_units.top_units[SAFE_OFFSET(0)].character_id AS cap_character_id,
    cap_units.top_units[SAFE_OFFSET(0)].unit_id AS cap_unit_id,
    cap_units.top_units[SAFE_OFFSET(0)].cost AS cap_cost,
    cap_units.top_units[SAFE_OFFSET(0)].tier AS cap_tier,
    cap_units.top_units[SAFE_OFFSET(0)].full_items AS cap_full_items,
    tank_cap_units.top_units[SAFE_OFFSET(0)].character_id AS tank_cap_character_id,
    tank_cap_units.top_units[SAFE_OFFSET(0)].unit_id AS tank_cap_unit_id,
    tank_cap_units.top_units[SAFE_OFFSET(0)].cost AS tank_cap_cost,
    tank_cap_units.top_units[SAFE_OFFSET(0)].tier AS tank_cap_tier,
    tank_cap_units.top_units[SAFE_OFFSET(0)].full_items AS tank_cap_full_items,
    IFNULL(all_caps.cap_unit_ids, []) AS cap_unit_ids,
    ARRAY_TO_STRING(IFNULL(all_caps.cap_unit_ids, []), ' + ') AS cap_set,
    IFNULL(core_costs.reroll_support_unit_ids, []) AS reroll_support_unit_ids,
    {% for prefix in ['itemized_', ''] %}
    CASE
        WHEN schedule.stage < {{ var('leveling_pattern_from_stage', 4) }} THEN 'undetermined'
        WHEN carry_units.top_units IS NULL THEN 'no_carry'
        ELSE IFNULL({{ prefix }}patterns.leveling_pattern, 'unclassified')
    END AS {{ prefix }}leveling_pattern{{ ',' if not loop.last }}
    {% endfor %}
FROM            {{ ref('seed_annotated_boards') }} AS boards
    LEFT JOIN   carries AS carry_units USING (match_id, puuid)
    LEFT JOIN   tanks AS tank_units USING (match_id, puuid)
    LEFT JOIN   caps AS cap_units USING (match_id, puuid)
    LEFT JOIN   tank_caps AS tank_cap_units USING (match_id, puuid)
    LEFT JOIN   all_caps USING (match_id, puuid)
    LEFT JOIN   core_units USING (match_id, puuid)
    LEFT JOIN   core_costs USING (match_id, puuid)
    LEFT JOIN   target_star_costs USING (match_id, puuid)
    LEFT JOIN   {{ ref('seed_round_schedule') }} AS schedule
        ON schedule.set_num = boards.tft_set_number
        AND schedule.round_num = boards.last_round
    {% for prefix in ['itemized_', ''] %}
    LEFT JOIN   {{ ref('seed_leveling_patterns') }} AS {{ prefix }}patterns
        ON {{ prefix }}patterns.set_num = boards.tft_set_number
        AND {{ prefix }}patterns.carry_cost = CASE
            WHEN core_costs.{{ prefix }}reroll_cost IS NOT NULL
                THEN LEAST(carry_units.top_units[SAFE_OFFSET(0)].cost, core_costs.{{ prefix }}reroll_cost)
            WHEN carry_units.top_units[SAFE_OFFSET(0)].cost <= {{ var('reroll_max_cost', 3) }}
                THEN IFNULL(target_star_costs.target_star_cost, carry_units.top_units[SAFE_OFFSET(0)].cost)
            ELSE carry_units.top_units[SAFE_OFFSET(0)].cost
        END
    {% endfor %}
