-- Each board's leveling schedule: its pattern's, or var('natural_shops_default_pattern')'s
-- for patterns with no schedule (recorded before stage 4, no carry,
-- unclassified), and that schedule's target level, where the board does its
-- main rolling until it hits its main units.

WITH targets AS (
    SELECT set_num, leveling_pattern, MAX(level) AS target_level
    FROM {{ ref('seed_leveling_schedules') }}
    GROUP BY set_num, leveling_pattern
)

SELECT
    boards.match_id, boards.puuid, boards.tft_set_number AS set_num, boards.level, boards.last_round,
    COALESCE(scheduled.leveling_pattern, default_pattern.leveling_pattern) AS schedule_pattern,
    COALESCE(scheduled.target_level, default_pattern.target_level) AS target_level
FROM            {{ ref('seed_annotated_boards') }} AS boards
    LEFT JOIN   {{ ref('board_cores') }} AS cores USING (match_id, puuid)
    LEFT JOIN   targets AS scheduled
        ON scheduled.set_num = boards.tft_set_number AND scheduled.leveling_pattern = cores.leveling_pattern
    LEFT JOIN   targets AS default_pattern
        ON default_pattern.set_num = boards.tft_set_number
        AND default_pattern.leveling_pattern = '{{ var("natural_shops_default_pattern", "fast_8") }}'
