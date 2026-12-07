-- Each board's family: the root of its core's tree. Per set, channel, patch
-- and leveling pattern, a common core (core_parents) follows its parents
-- var('family_merge_hops') times; each step moves to a more common core, and
-- live Set 19 chains reach a core that is its own parent within 7. A less
-- common core joins the family of the most common core in core_parents that
-- differs from it by at most one unit each way (a swap, an extra or a missing
-- unit) and shares one with it; with none, its boards have no family.
-- A board counts toward its family whether or not it got there: hit_family
-- says whether every unit of its core reached its target star level
-- (board_fragments). Boards still undetermined, with no carry or with no core
-- are left out.

{% set key_columns = ['tft_set_number', 'channel', 'patch', 'leveling_pattern'] %}
{% set keys = key_columns | join(', ') %}

WITH boards AS (
    SELECT
        match_id, puuid, {{ keys }}, ANY_VALUE(core_set) AS core_set,
        LOGICAL_AND(fragment != 'core' OR tier >= target_tier) AS hit_family
    FROM {{ ref('board_fragments') }}
    WHERE leveling_pattern NOT IN ('undetermined', 'no_carry') AND core_set != ''
    GROUP BY match_id, puuid, {{ keys }}
),

hop_0 AS (
    SELECT {{ keys }}, core_set, parent_core_set AS family
    FROM {{ ref('core_parents') }}
){% for hop in range(1, var('family_merge_hops', 8)) %},

hop_{{ hop }} AS (
    SELECT
        {% for key in key_columns %}previous.{{ key }}, {% endfor %}previous.core_set,
        parents.parent_core_set AS family
    FROM            hop_{{ hop - 1 }} AS previous
        INNER JOIN  {{ ref('core_parents') }} AS parents
            ON {% for key in key_columns %}parents.{{ key }} = previous.{{ key }}
            AND {% endfor %}parents.core_set = previous.family
){% endfor %},

common_units AS (
    SELECT {{ keys }}, core_set, num_boards, SPLIT(core_set, ' + ') AS character_ids, character_id
    FROM {{ ref('core_parents') }}, UNNEST(SPLIT(core_set, ' + ')) AS character_id
),

rare_cores AS (
    SELECT DISTINCT
        {% for key in key_columns %}boards.{{ key }}, {% endfor %}boards.core_set,
        SPLIT(boards.core_set, ' + ') AS character_ids
    FROM            boards
        LEFT JOIN   {{ ref('core_parents') }} AS common USING ({{ keys }}, core_set)
    WHERE common.core_set IS NULL
),

rare_neighbours AS (
    SELECT
        {% for key in key_columns %}rare.{{ key }}, {% endfor %}rare.core_set,
        common.core_set AS common_set,
        ANY_VALUE(common.num_boards) AS common_boards
    FROM            rare_cores AS rare
        CROSS JOIN  UNNEST(rare.character_ids) AS rare_id
        INNER JOIN  common_units AS common
            ON {% for key in key_columns %}common.{{ key }} = rare.{{ key }}
            AND {% endfor %}common.character_id = rare_id
    WHERE (SELECT COUNT(*) FROM UNNEST(rare.character_ids) AS id WHERE id NOT IN UNNEST(common.character_ids)) <= 1
        AND (SELECT COUNT(*) FROM UNNEST(common.character_ids) AS id WHERE id NOT IN UNNEST(rare.character_ids)) <= 1
    GROUP BY {% for key in key_columns %}rare.{{ key }}, {% endfor %}rare.core_set, common.core_set
),

rare_families AS (
    SELECT
        {% for key in key_columns %}rare_neighbours.{{ key }}, {% endfor %}rare_neighbours.core_set,
        ARRAY_AGG(
            families.family ORDER BY rare_neighbours.common_boards DESC, families.family LIMIT 1
        )[OFFSET(0)] AS family
    FROM            rare_neighbours
        INNER JOIN  hop_{{ var('family_merge_hops', 8) - 1 }} AS families
            ON {% for key in key_columns %}families.{{ key }} = rare_neighbours.{{ key }}
            AND {% endfor %}families.core_set = rare_neighbours.common_set
    GROUP BY {% for key in key_columns %}rare_neighbours.{{ key }}, {% endfor %}rare_neighbours.core_set
)

SELECT
    boards.match_id, boards.puuid, boards.tft_set_number, boards.channel, boards.patch,
    boards.leveling_pattern, boards.core_set,
    COALESCE(common_families.family, rare_families.family) AS family,
    boards.hit_family
FROM            boards
    LEFT JOIN   hop_{{ var('family_merge_hops', 8) - 1 }} AS common_families USING ({{ keys }}, core_set)
    LEFT JOIN   rare_families USING ({{ keys }}, core_set)
WHERE COALESCE(common_families.family, rare_families.family) IS NOT NULL
