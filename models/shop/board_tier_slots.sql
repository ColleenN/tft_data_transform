{{ config(pre_hook="{{ create_tier_slots_function() }}") }}

-- The shop slots of each odds tier a board has to roll through to see the
-- copies it needs from that tier. Boards share a small number of
-- (tier_units, pool_size, shop_copies) combinations, so each is computed once.

WITH combinations AS (
    SELECT DISTINCT tier_units, pool_size, shop_copies_key
    FROM {{ ref('board_tier_copies') }}
),

computed AS (
    SELECT
        tier_units, pool_size, shop_copies_key,
        {{ tier_slots_function() }}(
            CAST(tier_units AS FLOAT64),
            CAST(pool_size AS FLOAT64),
            ARRAY(SELECT CAST(copies AS FLOAT64) FROM UNNEST(JSON_VALUE_ARRAY(shop_copies_key)) AS copies)
        ) AS slots
    FROM combinations
)

SELECT
    copies.match_id, copies.puuid, copies.shop_tier,
    copies.tier_units, copies.pool_size, copies.shop_copies_key,
    computed.slots.mean AS slots_mean,
    computed.slots.p50 AS slots_p50,
    computed.slots.p80 AS slots_p80
FROM            {{ ref('board_tier_copies') }} AS copies
    INNER JOIN  computed USING (tier_units, pool_size, shop_copies_key)
