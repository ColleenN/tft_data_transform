-- The free shops a board saw at each level: one at the start of every round
-- but carousels, from 1-2 through the round it was recorded (last_round). The
-- level at each round comes from the board's leveling pattern's schedule
-- (seed_leveling_schedules), but never below what passive XP alone reaches
-- by then (XP from the rounds before it), and capped at the board's own
-- level, since match data only records where it ended. Boards with no scheduled pattern
-- (recorded before stage 4, no carry, unclassified) follow
-- var('natural_shops_default_pattern')'s schedule.

WITH schedule AS (
    SELECT schedules.set_num, schedules.leveling_pattern, schedules.level, rounds.round_num AS reached_round
    FROM            {{ ref('seed_leveling_schedules') }} AS schedules
        INNER JOIN  {{ ref('seed_round_schedule') }} AS rounds
            ON rounds.set_num = schedules.set_num AND rounds.round_label = schedules.reached_at
),

passive_levels AS (
    SELECT xp.set_num, xp.round_num, MAX(costs.level) AS level
    FROM (
        SELECT
            set_num, round_num,
            IFNULL(SUM(passive_xp) OVER (
                PARTITION BY set_num ORDER BY round_num ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
            ), 0) AS passive_xp
        FROM {{ ref('seed_round_schedule') }}
    ) AS xp
        INNER JOIN {{ ref('seed_level_costs') }} AS costs
            ON costs.set_num = xp.set_num AND costs.cumulative_level_cost <= xp.passive_xp
    GROUP BY xp.set_num, xp.round_num
),

scheduled_patterns AS (
    SELECT DISTINCT set_num, leveling_pattern FROM schedule
),

boards AS (
    SELECT
        boards.match_id, boards.puuid, boards.tft_set_number AS set_num, boards.level, boards.last_round,
        COALESCE(scheduled_patterns.leveling_pattern, '{{ var("natural_shops_default_pattern", "fast_8") }}') AS schedule_pattern
    FROM            {{ ref('seed_annotated_boards') }} AS boards
        LEFT JOIN   {{ ref('board_cores') }} AS cores USING (match_id, puuid)
        LEFT JOIN   scheduled_patterns
            ON scheduled_patterns.set_num = boards.tft_set_number
            AND scheduled_patterns.leveling_pattern = cores.leveling_pattern
),

board_rounds AS (
    SELECT
        boards.match_id, boards.puuid, rounds.round_num,
        LEAST(boards.level, GREATEST(2, IFNULL(passive_levels.level, 2), IFNULL(MAX(schedule.level), 2))) AS level
    FROM            boards
        INNER JOIN  {{ ref('seed_round_schedule') }} AS rounds
            ON rounds.set_num = boards.set_num
            AND rounds.round_num BETWEEN 2 AND boards.last_round
            AND rounds.round_type != 'carousel'
        LEFT JOIN   passive_levels
            ON passive_levels.set_num = boards.set_num AND passive_levels.round_num = rounds.round_num
        LEFT JOIN   schedule
            ON schedule.set_num = boards.set_num
            AND schedule.leveling_pattern = boards.schedule_pattern
            AND schedule.reached_round <= rounds.round_num
    GROUP BY boards.match_id, boards.puuid, rounds.round_num, boards.level, passive_levels.level
)

SELECT match_id, puuid, level, COUNT(*) AS natural_shops
FROM board_rounds
GROUP BY match_id, puuid, level
