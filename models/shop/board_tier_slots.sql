-- The shop slots of each odds tier a board has to roll through to see the
-- copies it needs from that tier, alone and when a second player wants the
-- same board (contested_*). Boards share a small number of
-- (tier_units, pool_size, shop_copies, shop_capped) combinations, so each is
-- computed once.

WITH combinations AS (
    SELECT DISTINCT tier_units, pool_size, shop_copies_key, shop_capped_key
    FROM {{ ref('board_tier_copies') }}
),

computed AS (
    SELECT
        tier_units, pool_size, shop_copies_key, shop_capped_key,
        {{ tier_slots_function() }}(
            CAST(tier_units AS FLOAT64),
            CAST(pool_size AS FLOAT64),
            ARRAY(SELECT CAST(copies AS FLOAT64) FROM UNNEST(JSON_VALUE_ARRAY(shop_copies_key)) AS copies WITH OFFSET ORDER BY OFFSET),
            ARRAY(SELECT CAST(capped AS BOOL) FROM UNNEST(JSON_VALUE_ARRAY(shop_capped_key)) AS capped WITH OFFSET ORDER BY OFFSET)
        ) AS slots,
        {{ contested_tier_slots_function() }}(
            CAST(tier_units AS FLOAT64),
            CAST(pool_size AS FLOAT64),
            ARRAY(SELECT CAST(copies AS FLOAT64) FROM UNNEST(JSON_VALUE_ARRAY(shop_copies_key)) AS copies WITH OFFSET ORDER BY OFFSET),
            ARRAY(SELECT CAST(capped AS BOOL) FROM UNNEST(JSON_VALUE_ARRAY(shop_capped_key)) AS capped WITH OFFSET ORDER BY OFFSET)
        ) AS contested
    FROM combinations
)

SELECT
    copies.match_id, copies.puuid, copies.shop_tier,
    copies.tier_units, copies.pool_size, copies.shop_copies_key, copies.shop_capped_key,
    computed.slots.mean AS slots_mean,
    computed.slots.p50 AS slots_p50,
    computed.slots.p80 AS slots_p80,
    computed.contested.mean AS slots_contested_mean,
    computed.contested.p50 AS slots_contested_p50,
    computed.contested.p80 AS slots_contested_p80,
    computed.contested.hit_chance AS contested_hit_chance
FROM            {{ ref('board_tier_copies') }} AS copies
    INNER JOIN  computed USING (tier_units, pool_size, shop_copies_key, shop_capped_key)
