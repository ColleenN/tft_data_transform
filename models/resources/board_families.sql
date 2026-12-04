-- Each board's family: its target-star set (see board_cores), or the more
-- common set it varies from. Within a set, channel, patch and leveling
-- pattern, a set's parent is the most common set with more boards that
-- differs from it by one unit (a swap, an extra or a missing unit) and shares
-- at least var('family_min_shared_units') units with it, so boards that only
-- hit one unit don't chain unrelated comps together. Sets with no such
-- neighbour are their own parent. The family follows parents
-- var('family_merge_hops') times; each step moves to a more common set, and
-- live Set 19 chains reach a set that is its own parent within 7.

WITH boards AS (
    SELECT
        cores.match_id, cores.puuid, cores.tft_set_number, builds.channel, builds.patch,
        cores.leveling_pattern, cores.target_star_set
    FROM            {{ ref('board_cores') }} AS cores
        INNER JOIN  {{ ref('match_reference_snapshots') }} AS builds USING (match_id)
    WHERE cores.leveling_pattern != 'undetermined'
        AND cores.target_star_set != ''
),

sets AS (
    SELECT
        tft_set_number, channel, patch, leveling_pattern, target_star_set,
        SPLIT(target_star_set, ' + ') AS character_ids,
        COUNT(*) AS num_boards
    FROM boards
    GROUP BY tft_set_number, channel, patch, leveling_pattern, target_star_set
),

neighbours AS (
    SELECT
        child.tft_set_number, child.channel, child.patch, child.leveling_pattern,
        child.target_star_set,
        parent.target_star_set AS parent_set,
        parent.num_boards AS parent_boards
    FROM            sets AS child
        INNER JOIN  sets AS parent USING (tft_set_number, channel, patch, leveling_pattern)
    WHERE parent.num_boards > child.num_boards
        AND (SELECT COUNT(*) FROM UNNEST(child.character_ids) AS id WHERE id NOT IN UNNEST(parent.character_ids)) <= 1
        AND (SELECT COUNT(*) FROM UNNEST(parent.character_ids) AS id WHERE id NOT IN UNNEST(child.character_ids)) <= 1
        AND (SELECT COUNT(*) FROM UNNEST(child.character_ids) AS id WHERE id IN UNNEST(parent.character_ids))
            >= {{ var('family_min_shared_units', 2) }}
),

parents AS (
    SELECT
        sets.tft_set_number, sets.channel, sets.patch, sets.leveling_pattern, sets.target_star_set,
        IFNULL(
            ARRAY_AGG(neighbours.parent_set IGNORE NULLS ORDER BY neighbours.parent_boards DESC, neighbours.parent_set LIMIT 1)[SAFE_OFFSET(0)],
            sets.target_star_set
        ) AS parent_set
    FROM            sets
        LEFT JOIN   neighbours USING (tft_set_number, channel, patch, leveling_pattern, target_star_set)
    GROUP BY sets.tft_set_number, sets.channel, sets.patch, sets.leveling_pattern, sets.target_star_set
),

hop_0 AS (
    SELECT tft_set_number, channel, patch, leveling_pattern, target_star_set, parent_set AS family
    FROM parents
){% for hop in range(1, var('family_merge_hops', 8)) %},

hop_{{ hop }} AS (
    SELECT
        previous.tft_set_number, previous.channel, previous.patch, previous.leveling_pattern,
        previous.target_star_set,
        parents.parent_set AS family
    FROM            hop_{{ hop - 1 }} AS previous
        INNER JOIN  parents
            ON parents.tft_set_number = previous.tft_set_number
            AND parents.channel = previous.channel
            AND parents.patch = previous.patch
            AND parents.leveling_pattern = previous.leveling_pattern
            AND parents.target_star_set = previous.family
){% endfor %}

SELECT
    boards.match_id, boards.puuid, boards.tft_set_number, boards.channel, boards.patch,
    boards.leveling_pattern, boards.target_star_set,
    families.family
FROM            boards
    INNER JOIN  hop_{{ var('family_merge_hops', 8) - 1 }} AS families
        USING (tft_set_number, channel, patch, leveling_pattern, target_star_set)
