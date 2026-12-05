-- The copies of each unit a board needs from the shop, per odds tier. A unit
-- at s stars is 3^(s-1) copies, and a locked unit's first copy is free: it
-- shows up in the next shop once unlocked. Every slot of a tier shows a copy
-- from that tier's pool, which holds pool_size copies of each of tier_units
-- units: the tier's open units plus the locked units this board unlocked
-- (its locked units on the board, the only ones match data shows). A unit
-- held at 3 stars stops showing up in the player's shop once bought (capped).
-- Units given straight to the player (board_shop_units) need nothing from the
-- shop.

WITH boards AS (
    SELECT match_id, tft_set_number AS set_num, reference_source_object
    FROM {{ ref('match_reference_snapshots') }}
),

board_units AS (
    SELECT
        units.match_id, units.puuid, units.character_id, units.rarity AS cost,
        IFNULL(units.unlockable, FALSE) AS locked,
        SUM(CAST(POWER(3, units.tier - 1) AS INT64)) AS copies,
        SUM(CAST(POWER(3, units.tier - 1) AS INT64)) - IF(LOGICAL_OR(IFNULL(units.unlockable, FALSE)), 1, 0) AS shop_copies,
        LOGICAL_OR(units.tier >= {{ var('shop_max_star', 3) }}) AS capped
    FROM {{ ref('board_shop_units') }} AS units
    WHERE NOT units.granted
    GROUP BY units.match_id, units.puuid, units.character_id, units.rarity, locked
),

open_tier_units AS (
    SELECT units.source_object, units.set_num, pools.shop_tier, COUNT(*) AS open_units
    FROM            {{ ref('set_units') }} AS units
        INNER JOIN  {{ ref('seed_shop_pools') }} AS pools
            ON pools.set_num = units.set_num AND pools.cost = units.cost
    WHERE units.shop_unit AND NOT IFNULL(units.unlockable, FALSE)
    GROUP BY units.source_object, units.set_num, pools.shop_tier
)
,

board_tiers AS (
    SELECT
        board_units.match_id, board_units.puuid, pools.shop_tier,
        ANY_VALUE(pools.pool_size) AS pool_size,
        ANY_VALUE(open_tier_units.open_units) + COUNTIF(board_units.locked) AS tier_units,
        COUNT(*) AS units,
        COUNTIF(board_units.locked) AS locked_units,
        SUM(board_units.copies) AS copies_total,
        ARRAY_AGG(NULLIF(board_units.shop_copies, 0) IGNORE NULLS ORDER BY board_units.shop_copies DESC, board_units.capped DESC) AS shop_copies,
        ARRAY_AGG(IF(board_units.shop_copies > 0, board_units.capped, NULL) IGNORE NULLS ORDER BY board_units.shop_copies DESC, board_units.capped DESC) AS shop_capped
    FROM            board_units
        INNER JOIN  boards USING (match_id)
        INNER JOIN  {{ ref('seed_shop_pools') }} AS pools
            ON pools.set_num = boards.set_num AND pools.cost = board_units.cost
        LEFT JOIN   open_tier_units
            ON open_tier_units.source_object = boards.reference_source_object
            AND open_tier_units.set_num = boards.set_num
            AND open_tier_units.shop_tier = pools.shop_tier
    GROUP BY board_units.match_id, board_units.puuid, pools.shop_tier
)

SELECT
    * REPLACE (
        COALESCE(shop_copies, ARRAY<INT64>[]) AS shop_copies,
        COALESCE(shop_capped, ARRAY<BOOL>[]) AS shop_capped
    ),
    -- Arrays can't be grouped or joined on, so downstream models key on these.
    TO_JSON_STRING(COALESCE(shop_copies, ARRAY<INT64>[])) AS shop_copies_key,
    TO_JSON_STRING(COALESCE(shop_capped, ARRAY<BOOL>[])) AS shop_capped_key
FROM board_tiers
