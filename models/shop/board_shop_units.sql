-- Each board's shop units, and whether the shop could have supplied them.
-- Units it couldn't were given straight to the player, by an augment for
-- example: anything above var('shop_max_star') stars, and units whose odds
-- tier has no odds at any level up to the board's own (a 5-cost on a level 6
-- board). A locked unit's first copy shows up once it's unlocked whatever the
-- odds, so a 1-star locked unit doesn't count. The shop and gold models leave
-- granted units out and cost the rest.
--
-- One augment makes a trait's units 4-star (K/DA in Set 19, set per set in
-- var('upgrade_augment_traits')). Match data doesn't record augments, so a
-- board whose 4-stars all have that trait, innately or from an emblem, is
-- marked upgrade_augment, and the gold models leave it out entirely. A single
-- cheap 4-star is more likely a unit augment, so it takes two or more
-- different 4-star units (two copies of one don't count), or a 4-star costing
-- var('upgrade_augment_min_cost') or more.

{% set upgrade_traits = var('upgrade_augment_traits', {'19': ['DA_KDA19']}) %}

WITH rollable_tiers AS (
    SELECT DISTINCT boards.match_id, boards.puuid, odds.shop_tier
    FROM            {{ ref('seed_annotated_boards') }} AS boards
        INNER JOIN  {{ ref('seed_shop_odds') }} AS odds
            ON odds.set_num = boards.tft_set_number AND odds.level <= boards.level
    WHERE odds.odds > 0
),

upgrade_traits AS (
    SELECT * FROM UNNEST(ARRAY<STRUCT<set_num INT64, trait_api_name STRING>>[
        {%- for set_num, traits in upgrade_traits.items() %}
        {%- for trait in traits %}
        ({{ set_num }}, '{{ trait }}'){{ ',' if not loop.last }}
        {%- endfor %}{{ ',' if not loop.last }}
        {%- endfor %}
    ])
),

innate_upgrade_units AS (
    SELECT DISTINCT traits.set_num, traits.api_name
    FROM            {{ ref('set_unit_traits') }} AS traits
        INNER JOIN  upgrade_traits USING (set_num, trait_api_name)
),

emblem_upgrade_units AS (
    SELECT DISTINCT items.match_id, items.puuid, items.character_id, items.tier, items.unit_instance_index
    FROM            {{ ref('seed_annotated_unit_items') }} AS items
        INNER JOIN  upgrade_traits ON upgrade_traits.trait_api_name = items.trait_granted
),

units AS (
    SELECT
        units.*,
        pools.shop_tier,
        units.tier > {{ var('shop_max_star', 3) }}
            OR (
                pools.shop_tier IS NOT NULL
                AND rollable_tiers.shop_tier IS NULL
                AND NOT (IFNULL(units.unlockable, FALSE) AND units.tier = 1)
            ) AS granted,
        innate_upgrade_units.api_name IS NOT NULL OR emblem_upgrade_units.match_id IS NOT NULL AS has_upgrade_trait
    FROM            {{ ref('seed_annotated_units') }} AS units
        INNER JOIN  {{ ref('seed_annotated_boards') }} AS boards USING (match_id, puuid)
        LEFT JOIN   {{ ref('seed_shop_pools') }} AS pools
            ON pools.set_num = boards.tft_set_number AND pools.cost = units.rarity
        LEFT JOIN   rollable_tiers
            ON rollable_tiers.match_id = units.match_id
            AND rollable_tiers.puuid = units.puuid
            AND rollable_tiers.shop_tier = pools.shop_tier
        LEFT JOIN   innate_upgrade_units
            ON innate_upgrade_units.set_num = boards.tft_set_number
            AND innate_upgrade_units.api_name = units.character_id
        LEFT JOIN   emblem_upgrade_units
            ON emblem_upgrade_units.match_id = units.match_id
            AND emblem_upgrade_units.puuid = units.puuid
            AND emblem_upgrade_units.character_id = units.character_id
            AND emblem_upgrade_units.tier = units.tier
            AND emblem_upgrade_units.unit_instance_index = units.unit_instance_index
    WHERE units.shop_unit
)

SELECT
    * EXCEPT (has_upgrade_trait),
    COUNTIF(tier = 4 AND NOT has_upgrade_trait) OVER board = 0
        AND (
            COUNT(DISTINCT IF(tier = 4, character_id, NULL)) OVER board >= 2
            OR COUNTIF(tier = 4 AND rarity >= {{ var('upgrade_augment_min_cost', 3) }}) OVER board > 0
        ) AS upgrade_augment
FROM units
WINDOW board AS (PARTITION BY match_id, puuid)
