-- Each common core's parent in its family tree; board_families walks the
-- parents up to a family. Per set, channel, patch and leveling pattern, a core
-- set (board_fragments) with at least its patch's min_core_boards
-- (family_core_thresholds) boards can take as parent a more common such core that it appears with, meaning
-- both are subsets of one such core: Vayne + Zac and Graves + Yorick appear
-- together inside Graves + Vayne + Yorick + Zac, while two comps nobody plays
-- on one board never do. A candidate qualifies either way:
--   superset: it holds every unit of the core plus extra ones, and at least
--     var('family_parent_min_extra_rate') of the core's boards field all of
--     those extras. The core is then the candidate missing a unit.
--   shell: the two cores' shells match. Each core's shell profile is its
--     units in core_shell_profiles fielded on at least
--     var('family_shell_min_rate') of its boards with a lift of at least
--     var('family_shell_min_lift'); leaving out both cores' own units, the
--     cosine between the two profiles' lifts is at least
--     var('family_parent_min_cosine').
-- Superset matches win, highest rate first; among shell matches, the
-- candidate sharing the most units with the core wins, then the most common.
-- A core with no candidate is its own parent.

{% set keys = 'tft_set_number, channel, patch, leveling_pattern' %}

WITH boards AS (
    SELECT match_id, puuid, {{ keys }}, ANY_VALUE(core_set) AS core_set, ARRAY_AGG(unit_id) AS unit_ids
    FROM {{ ref('board_fragments') }}
    WHERE leveling_pattern NOT IN ('undetermined', 'no_carry')
    GROUP BY match_id, puuid, {{ keys }}
),

cores AS (
    SELECT counts.*
    FROM (
        SELECT {{ keys }}, core_set, SPLIT(core_set, ' + ') AS unit_ids, COUNT(*) AS num_boards
        FROM boards
        WHERE core_set != ''
        GROUP BY {{ keys }}, core_set
    ) AS counts
        INNER JOIN  {{ ref('family_core_thresholds') }} AS bars USING (tft_set_number, channel, patch)
    WHERE counts.num_boards >= bars.min_core_boards
),

core_units AS (
    SELECT {{ keys }}, core_set, ARRAY_LENGTH(unit_ids) AS num_units, unit_id
    FROM cores, UNNEST(unit_ids) AS unit_id
),

contained AS (
    SELECT
        inner_units.tft_set_number, inner_units.channel, inner_units.patch, inner_units.leveling_pattern,
        inner_units.core_set, outer_units.core_set AS outer_set
    FROM            core_units AS inner_units
        INNER JOIN  core_units AS outer_units USING ({{ keys }}, unit_id)
    WHERE outer_units.num_units >= inner_units.num_units
    GROUP BY
        inner_units.tft_set_number, inner_units.channel, inner_units.patch, inner_units.leveling_pattern,
        inner_units.core_set, outer_units.core_set, inner_units.num_units
    HAVING COUNT(*) = inner_units.num_units
),

together AS (
    SELECT DISTINCT
        core.tft_set_number, core.channel, core.patch, core.leveling_pattern, core.core_set,
        candidate.core_set AS candidate_set
    FROM            contained AS core
        INNER JOIN  contained AS candidate USING ({{ keys }}, outer_set)
    WHERE core.core_set != candidate.core_set
),

candidates AS (
    SELECT
        together.tft_set_number, together.channel, together.patch, together.leveling_pattern,
        together.core_set, together.candidate_set,
        candidate.num_boards AS candidate_boards,
        ARRAY_CONCAT(core.unit_ids, candidate.unit_ids) AS own_units,
        ARRAY(SELECT id FROM UNNEST(candidate.unit_ids) AS id WHERE id NOT IN UNNEST(core.unit_ids))
            AS extra_units,
        (SELECT COUNT(*) FROM UNNEST(core.unit_ids) AS id WHERE id NOT IN UNNEST(candidate.unit_ids)) = 0
            AS is_superset,
        (SELECT COUNT(*) FROM UNNEST(core.unit_ids) AS id WHERE id IN UNNEST(candidate.unit_ids))
            AS shared_units
    FROM            together
        INNER JOIN  cores AS core USING ({{ keys }}, core_set)
        INNER JOIN  cores AS candidate
            ON candidate.tft_set_number = together.tft_set_number
            AND candidate.channel = together.channel
            AND candidate.patch = together.patch
            AND candidate.leveling_pattern = together.leveling_pattern
            AND candidate.core_set = together.candidate_set
    WHERE candidate.num_boards > core.num_boards
),

profiles AS (
    SELECT {{ keys }}, core_set, unit_id, lift
    FROM {{ ref('core_shell_profiles') }}
    WHERE rate >= {{ var('family_shell_min_rate', 0.25) }}
        AND lift >= {{ var('family_shell_min_lift', 0.15) }}
),

core_sides AS (
    SELECT candidates.tft_set_number, candidates.channel, candidates.patch, candidates.leveling_pattern,
        candidates.core_set, candidates.candidate_set, profiles.unit_id, profiles.lift
    FROM            candidates
        INNER JOIN  profiles USING ({{ keys }}, core_set)
    WHERE profiles.unit_id NOT IN UNNEST(candidates.own_units)
),

candidate_sides AS (
    SELECT candidates.tft_set_number, candidates.channel, candidates.patch, candidates.leveling_pattern,
        candidates.core_set, candidates.candidate_set, profiles.unit_id, profiles.lift
    FROM            candidates
        INNER JOIN  profiles
            ON profiles.tft_set_number = candidates.tft_set_number
            AND profiles.channel = candidates.channel
            AND profiles.patch = candidates.patch
            AND profiles.leveling_pattern = candidates.leveling_pattern
            AND profiles.core_set = candidates.candidate_set
    WHERE profiles.unit_id NOT IN UNNEST(candidates.own_units)
),

cosines AS (
    SELECT
        {{ keys }}, core_set, candidate_set,
        SAFE_DIVIDE(
            SUM(IFNULL(core_sides.lift, 0) * IFNULL(candidate_sides.lift, 0)),
            SQRT(SUM(POW(IFNULL(core_sides.lift, 0), 2))) * SQRT(SUM(POW(IFNULL(candidate_sides.lift, 0), 2)))
        ) AS shell_cosine
    FROM            core_sides
        FULL JOIN   candidate_sides USING ({{ keys }}, core_set, candidate_set, unit_id)
    GROUP BY {{ keys }}, core_set, candidate_set
),

extra_rates AS (
    SELECT
        candidates.tft_set_number, candidates.channel, candidates.patch, candidates.leveling_pattern,
        candidates.core_set, candidates.candidate_set,
        AVG(IF(
            (SELECT COUNTIF(id NOT IN UNNEST(boards.unit_ids)) FROM UNNEST(candidates.extra_units) AS id) = 0,
            1, 0
        )) AS extra_rate
    FROM            candidates
        INNER JOIN  boards USING ({{ keys }}, core_set)
    WHERE candidates.is_superset
    GROUP BY
        candidates.tft_set_number, candidates.channel, candidates.patch, candidates.leveling_pattern,
        candidates.core_set, candidates.candidate_set
),

scored AS (
    SELECT
        candidates.*,
        IFNULL(cosines.shell_cosine, 0) AS shell_cosine,
        extra_rates.extra_rate,
        IFNULL(extra_rates.extra_rate, 0) >= {{ var('family_parent_min_extra_rate', 0.4) }} AS superset_match,
        IFNULL(cosines.shell_cosine, 0) >= {{ var('family_parent_min_cosine', 0.5) }} AS shell_match
    FROM            candidates
        LEFT JOIN   cosines USING ({{ keys }}, core_set, candidate_set)
        LEFT JOIN   extra_rates USING ({{ keys }}, core_set, candidate_set)
),

chosen AS (
    SELECT
        {{ keys }}, core_set,
        ARRAY_AGG(
            STRUCT(
                candidate_set, IF(superset_match, 'superset', 'shell') AS parent_rule, shell_cosine, extra_rate
            )
            ORDER BY IF(superset_match, extra_rate, -1) DESC, shared_units DESC, candidate_boards DESC, candidate_set
            LIMIT 1
        )[OFFSET(0)] AS parent
    FROM scored
    WHERE superset_match OR shell_match
    GROUP BY {{ keys }}, core_set
)

SELECT
    cores.tft_set_number, cores.channel, cores.patch, cores.leveling_pattern, cores.core_set,
    cores.num_boards,
    IFNULL(chosen.parent.candidate_set, cores.core_set) AS parent_core_set,
    chosen.parent.parent_rule,
    chosen.parent.shell_cosine,
    chosen.parent.extra_rate
FROM            cores
    LEFT JOIN   chosen USING ({{ keys }}, core_set)
