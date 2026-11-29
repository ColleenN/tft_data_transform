-- Each leveling pattern's schedule variants must cover every board on it exactly once.
SELECT set_num, leveling_pattern, SUM(share) AS total_share
FROM (
    SELECT DISTINCT set_num, leveling_pattern, variant, share
    FROM {{ ref('seed_leveling_schedules') }}
)
GROUP BY set_num, leveling_pattern
HAVING ABS(SUM(share) - 1) > 1e-9
