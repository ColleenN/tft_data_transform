-- The gold a board spends buying XP, at 1 gold per XP in 4 XP purchases. On
-- each of its leveling pattern's schedule variants, a board is at least as
-- far behind as at its worst point: the XP a level it reached costs, less the
-- passive XP it had by then (round_passive_levels). Those points are the
-- scheduled levels it reached in time (no higher than its own level), and its
-- own level by its last round, the latest it can have got there since
-- schedules stop at the target level. Variants are weighted by their share.

WITH boards AS (
    SELECT match_id, puuid, set_num, level, last_round, schedule_pattern
    FROM {{ ref('board_leveling') }}
),

variants AS (
    SELECT DISTINCT set_num, leveling_pattern, variant, share
    FROM {{ ref('seed_leveling_schedules') }}
),

board_variants AS (
    SELECT boards.*, variants.variant, variants.share
    FROM            boards
        INNER JOIN  variants
            ON variants.set_num = boards.set_num AND variants.leveling_pattern = boards.schedule_pattern
),

milestones AS (
    SELECT board_variants.match_id, board_variants.puuid, board_variants.set_num,
        board_variants.variant, board_variants.share, schedules.level, rounds.round_num
    FROM            board_variants
        INNER JOIN  {{ ref('seed_leveling_schedules') }} AS schedules
            ON schedules.set_num = board_variants.set_num
            AND schedules.leveling_pattern = board_variants.schedule_pattern
            AND schedules.variant = board_variants.variant
        INNER JOIN  {{ ref('seed_round_schedule') }} AS rounds
            ON rounds.set_num = schedules.set_num AND rounds.round_label = schedules.reached_at
    WHERE schedules.level <= board_variants.level AND rounds.round_num <= board_variants.last_round

    UNION ALL

    SELECT match_id, puuid, set_num, variant, share, level, last_round
    FROM board_variants
),

shortfalls AS (
    SELECT
        milestones.match_id, milestones.puuid, milestones.variant, milestones.share,
        MAX(GREATEST(costs.cumulative_level_cost - IFNULL(passive.passive_xp, 0), 0)) AS bought_xp
    FROM            milestones
        INNER JOIN  {{ ref('seed_level_costs') }} AS costs
            ON costs.set_num = milestones.set_num AND costs.level = milestones.level
        LEFT JOIN   {{ ref('round_passive_levels') }} AS passive
            ON passive.set_num = milestones.set_num AND passive.round_num = milestones.round_num
    GROUP BY milestones.match_id, milestones.puuid, milestones.variant, milestones.share
)

SELECT match_id, puuid, SUM(share * 4 * CEIL(bought_xp / 4)) AS xp_gold
FROM shortfalls
GROUP BY match_id, puuid
