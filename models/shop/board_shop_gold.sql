-- The gold a board takes to reach: buying its units, buying XP
-- (board_xp_gold), plus 2 per paid shop.
-- Each tier needs the slots board_tier_slots gives, less those the board's
-- free shops (board_natural_shops) already showed. The paid shops are the
-- cheapest spread (shop_spread) that covers what's left over levels from the
-- board's target level (board_leveling: where it rolls until it hits its main
-- units) to its own level. Computed for each tier's mean, 50th and 80th
-- percentile slots. The *_free_mean columns drop the target level as a floor
-- (down to var('min_roll_level')), to find boards for which the usual flow
-- isn't the cheapest. Below the target level, gold is short: shops there are
-- capped by the passive gold earned before passive XP pushes a board past
-- each level (round_passive_levels). A percentile
-- applies tier by tier, so the whole board is somewhat less likely than that
-- to be hit. Units given straight to the player (board_shop_units) aren't
-- costed, and boards with the all-4-star augment (upgrade_augment) are left
-- out. NULL when the shop can't supply the board. The *_contested_* columns
-- are the same for one of two players who want the same board and alternate
-- shops (board_tier_slots' slots_contested_*); contested_hit_chance is that
-- player's chance of finishing every tier at all.

{% set targets = ['mean', 'p50', 'p80', 'contested_mean', 'contested_p50', 'contested_p80'] %}
{% set roll_cost = 2 %}

-- shop_spread reads odds by position: levels 1 to 10, tiers 1 to 5 within each.
WITH odds AS (
    SELECT sets.set_num, ARRAY_AGG(CAST(IFNULL(seed.odds, 0) AS FLOAT64) ORDER BY level, shop_tier) AS odds
    FROM            (SELECT DISTINCT set_num FROM {{ ref('seed_shop_odds') }}) AS sets
        CROSS JOIN  UNNEST(GENERATE_ARRAY(1, 10)) AS level
        CROSS JOIN  UNNEST(GENERATE_ARRAY(1, 5)) AS shop_tier
        LEFT JOIN   {{ ref('seed_shop_odds') }} AS seed USING (set_num, level, shop_tier)
    GROUP BY sets.set_num
),

-- Gold earned through the last round passive XP leaves a player at or below each level; -1 where no cap applies.
budgets AS (
    SELECT sets.set_num, ARRAY_AGG(CAST(IFNULL(gold.budget, -1) AS FLOAT64) ORDER BY level) AS budget
    FROM            (SELECT DISTINCT set_num FROM {{ ref('round_passive_levels') }}) AS sets
        CROSS JOIN  UNNEST(GENERATE_ARRAY(1, 10)) AS level
        LEFT JOIN   (
            SELECT rounds.set_num, cap_level AS level, MAX(rounds.passive_gold) AS budget
            FROM            {{ ref('round_passive_levels') }} AS rounds
                CROSS JOIN  UNNEST(GENERATE_ARRAY(1, 10)) AS cap_level
            WHERE rounds.level <= cap_level
            GROUP BY rounds.set_num, cap_level
        ) AS gold USING (set_num, level)
    GROUP BY sets.set_num
),

boards AS (
    SELECT match_id, puuid, set_num, level, target_level
    FROM {{ ref('board_leveling') }}
),

natural_slots AS (
    SELECT shops.match_id, shops.puuid, odds.shop_tier, SUM(shops.natural_shops * 5 * odds.odds) AS slots
    FROM            {{ ref('board_natural_shops') }} AS shops
        INNER JOIN  boards USING (match_id, puuid)
        INNER JOIN  {{ ref('seed_shop_odds') }} AS odds
            ON odds.set_num = boards.set_num AND odds.level = shops.level
    GROUP BY shops.match_id, shops.puuid, odds.shop_tier
),

natural_shops AS (
    SELECT match_id, puuid, SUM(natural_shops) AS natural_shops
    FROM {{ ref('board_natural_shops') }}
    GROUP BY match_id, puuid
),

-- One requirement per tier 1 to 5, as shop_spread takes them.
needs AS (
    SELECT
        slots.match_id, slots.puuid,
        {%- for target in targets %}
        LOGICAL_OR(slots.slots_{{ target }} IS NULL) AS impossible_{{ target }},
        [
            {%- for tier in range(1, 6) %}
            CAST(IFNULL(MAX(IF(slots.shop_tier = {{ tier }}, GREATEST(slots.slots_{{ target }} - IFNULL(natural_slots.slots, 0), 0), NULL)), 0) AS FLOAT64){{ "," if not loop.last }}
            {%- endfor %}
        ] AS need_{{ target }}{{ "," if not loop.last }}
        {%- endfor %},
        IF(LOGICAL_OR(slots.contested_hit_chance = 0), 0, EXP(SUM(SAFE.LN(slots.contested_hit_chance)))) AS contested_hit_chance
    FROM            {{ ref('board_tier_slots') }} AS slots
        LEFT JOIN   natural_slots USING (match_id, puuid, shop_tier)
    GROUP BY slots.match_id, slots.puuid
),

unit_gold AS (
    SELECT
        match_id, puuid,
        SUM(IF(granted, 0, IFNULL(shop_gold_cost, rarity) * CAST(POWER(3, tier - 1) AS INT64))) AS unit_gold,
        COUNTIF(granted) AS granted_units,
        LOGICAL_OR(upgrade_augment) AS upgrade_augment
    FROM {{ ref('board_shop_units') }}
    GROUP BY match_id, puuid
),

spreads AS (
    SELECT
        needs.match_id, needs.puuid, boards.level, boards.target_level, needs.contested_hit_chance,
        {%- for target in targets %}
        IF(needs.impossible_{{ target }}, NULL, {{ shop_spread_function() }}(
            needs.need_{{ target }}, odds.odds,
            CAST(LEAST(boards.target_level, boards.level) AS FLOAT64), CAST(boards.level AS FLOAT64),
            budgets.budget, CAST(0 AS FLOAT64)
        )) AS spread_{{ target }},
        {%- endfor %}
        IF(needs.impossible_mean, NULL, {{ shop_spread_function() }}(
            needs.need_mean, odds.odds,
            CAST(LEAST({{ var('min_roll_level', 4) }}, boards.level) AS FLOAT64), CAST(boards.level AS FLOAT64),
            budgets.budget, CAST(boards.target_level AS FLOAT64)
        )) AS spread_free_mean
    FROM            needs
        INNER JOIN  boards USING (match_id, puuid)
        INNER JOIN  odds USING (set_num)
        INNER JOIN  budgets USING (set_num)
)

SELECT
    spreads.match_id, spreads.puuid, spreads.level, spreads.target_level,
    unit_gold.unit_gold,
    unit_gold.granted_units,
    IFNULL(xp_gold.xp_gold, 0) AS xp_gold,
    IFNULL(natural_shops.natural_shops, 0) AS natural_shops,
    {%- for target in targets %}
    spreads.spread_{{ target }}.shops AS paid_shops_{{ target }},
    spreads.spread_{{ target }}.shops_by_level AS paid_shops_by_level_{{ target }},
    unit_gold.unit_gold + IFNULL(xp_gold.xp_gold, 0) + {{ roll_cost }} * spreads.spread_{{ target }}.shops AS gold_{{ target }},
    {%- endfor %}
    spreads.spread_free_mean.shops AS paid_shops_free_mean,
    spreads.spread_free_mean.shops_by_level AS paid_shops_by_level_free_mean,
    unit_gold.unit_gold + IFNULL(xp_gold.xp_gold, 0) + {{ roll_cost }} * spreads.spread_free_mean.shops AS gold_free_mean,
    {{ roll_cost }} * (spreads.spread_mean.shops - spreads.spread_free_mean.shops) AS gold_saved_free_mean,
    spreads.contested_hit_chance
FROM            spreads
    INNER JOIN  unit_gold USING (match_id, puuid)
    LEFT JOIN   natural_shops USING (match_id, puuid)
    LEFT JOIN   {{ ref('board_xp_gold') }} AS xp_gold USING (match_id, puuid)
WHERE NOT unit_gold.upgrade_augment
