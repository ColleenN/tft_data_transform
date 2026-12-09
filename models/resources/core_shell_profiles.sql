-- How each common core's boards fill their shell. Per set, channel, patch and
-- leveling pattern, for every core set (board_fragments) with at least its
-- patch's min_core_boards (family_core_thresholds) boards and every unit
-- (unit_id) in their shells: the share of the core's boards fielding the
-- unit in their shell (rate), and its lift, that share minus the share of the
-- pattern's other boards that do.
-- Boards still undetermined or with no carry are left out.

{% set keys = 'tft_set_number, channel, patch, leveling_pattern' %}

WITH fragments AS (
    SELECT *
    FROM {{ ref('board_fragments') }}
    WHERE leveling_pattern NOT IN ('undetermined', 'no_carry')
),

boards AS (
    SELECT match_id, puuid, {{ keys }}, ANY_VALUE(core_set) AS core_set
    FROM fragments
    GROUP BY match_id, puuid, {{ keys }}
),

pattern_boards AS (
    SELECT {{ keys }}, COUNT(*) AS num_boards
    FROM boards
    GROUP BY {{ keys }}
),

cores AS (
    SELECT counts.*
    FROM (
        SELECT {{ keys }}, core_set, COUNT(*) AS num_boards
        FROM boards
        WHERE core_set != ''
        GROUP BY {{ keys }}, core_set
    ) AS counts
        INNER JOIN  {{ ref('family_core_thresholds') }} AS bars USING (tft_set_number, channel, patch)
    WHERE counts.num_boards >= bars.min_core_boards
),

pattern_shells AS (
    SELECT {{ keys }}, unit_id, COUNT(*) AS shell_boards
    FROM fragments
    WHERE fragment = 'shell'
    GROUP BY {{ keys }}, unit_id
),

core_shells AS (
    SELECT {{ keys }}, core_set, unit_id, ANY_VALUE(character_id) AS character_id, COUNT(*) AS shell_boards
    FROM fragments
    WHERE fragment = 'shell'
    GROUP BY {{ keys }}, core_set, unit_id
)

SELECT
    cores.tft_set_number, cores.channel, cores.patch, cores.leveling_pattern, cores.core_set,
    cores.num_boards, core_shells.unit_id, core_shells.character_id, core_shells.shell_boards,
    core_shells.shell_boards / cores.num_boards AS rate,
    core_shells.shell_boards / cores.num_boards - SAFE_DIVIDE(
        pattern_shells.shell_boards - core_shells.shell_boards,
        pattern_boards.num_boards - cores.num_boards
    ) AS lift
FROM            cores
    INNER JOIN  core_shells USING ({{ keys }}, core_set)
    INNER JOIN  pattern_shells USING ({{ keys }}, unit_id)
    INNER JOIN  pattern_boards USING ({{ keys }})
