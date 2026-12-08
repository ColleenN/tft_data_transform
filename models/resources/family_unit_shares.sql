-- How often each unit is fielded on boards that hit their family
-- (board_families), per set, channel, patch and leveling pattern. Every
-- fielded unit counts, not just the family's core, so this is the family's
-- whole board as players actually play it. Units are identified by unit_id
-- (API name and role), so a hero form counts apart from its base form.

{% set keys = 'tft_set_number, channel, patch, leveling_pattern, family' %}

WITH boards AS (
    SELECT match_id, puuid, {{ keys }}
    FROM {{ ref('board_families') }}
    WHERE hit_family
),

family_boards AS (
    SELECT {{ keys }}, COUNT(*) AS num_family_boards
    FROM boards
    GROUP BY {{ keys }}
),

fielded AS (
    SELECT DISTINCT match_id, puuid, unit_id, character_id
    FROM {{ ref('seed_annotated_units') }}
    WHERE unit_id IS NOT NULL
)

SELECT
    boards.tft_set_number, boards.channel, boards.patch, boards.leveling_pattern, boards.family,
    fielded.unit_id, fielded.character_id,
    COUNT(*) AS num_boards,
    ANY_VALUE(family_boards.num_family_boards) AS num_family_boards,
    COUNT(*) / ANY_VALUE(family_boards.num_family_boards) AS board_share
FROM            boards
    INNER JOIN  fielded USING (match_id, puuid)
    INNER JOIN  family_boards USING ({{ keys }})
GROUP BY boards.tft_set_number, boards.channel, boards.patch, boards.leveling_pattern, boards.family,
    fielded.unit_id, fielded.character_id
