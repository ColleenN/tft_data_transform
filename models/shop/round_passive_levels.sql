-- The level and gold a player has from passive income alone at the start of
-- each round: XP and gold from the rounds before it, plus the round's own
-- gold. Passive XP keeps coming whether or not a player buys any, so a board
-- is never below this level.

WITH income AS (
    SELECT
        set_num, round_num, round_label,
        IFNULL(SUM(passive_xp) OVER (
            PARTITION BY set_num ORDER BY round_num ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
        ), 0) AS passive_xp,
        SUM(passive_gold) OVER (PARTITION BY set_num ORDER BY round_num) AS passive_gold
    FROM {{ ref('seed_round_schedule') }}
)

SELECT
    income.set_num, income.round_num, income.round_label, income.passive_xp, income.passive_gold,
    MAX(costs.level) AS level
FROM            income
    INNER JOIN  {{ ref('seed_level_costs') }} AS costs
        ON costs.set_num = income.set_num AND costs.cumulative_level_cost <= income.passive_xp
GROUP BY income.set_num, income.round_num, income.round_label, income.passive_xp, income.passive_gold
