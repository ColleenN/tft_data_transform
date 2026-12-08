-- Which MetaTFT comps a comp family (board_families) looks like. Each
-- clustering is compared with the families of the patch that was live when it
-- was made: the newest patch with a match played before clustering_created_at.
--
-- A family's board is its family_unit_shares (how often each unit is fielded
-- on boards that hit it); a comp's is metatft_comp_unit_shares. MetaTFT names
-- units by API name alone, so a family's units are compared by API name: a
-- hero form and its base form count as one unit here. similarity is
-- the cosine of the two. Since boards are compared at different points
-- (the end of the game vs stage N), a comp can look like a family while
-- missing a unit the family is built around, so core_min_share and
-- core_avg_share say how often the family's core units are on the comp's
-- boards. is_match needs both a close board and every core unit common
-- enough. A comp can match several families, such as the reroll and fast_8
-- versions of one board.
--
-- Kept: every match, plus each family's best var('metatft_match_keep_ranks')
-- comps per stage (by similarity times core_avg_share) so near misses show.

{% set stages = var('metatft_match_stages', [4, 5]) %}
{% set family_keys = ['tft_set_number', 'channel', 'patch', 'leveling_pattern', 'family'] %}
{% set comp_keys = ['clustering_id', 'stage', 'cluster'] %}
{% set pair_keys = family_keys + comp_keys %}

WITH clusterings AS (
    SELECT DISTINCT channel, clustering_id, set_number AS tft_set_number, clustering_created_at
    FROM {{ ref('metatft_comps') }}
),

patch_starts AS (
    SELECT tft_set_number, channel, patch, MIN(game_start) AS started_at
    FROM {{ ref('match_reference_snapshots') }}
    GROUP BY tft_set_number, channel, patch
),

clustering_patches AS (
    SELECT clusterings.channel, clusterings.clustering_id, clusterings.tft_set_number, patch_starts.patch
    FROM            clusterings
        INNER JOIN  patch_starts
            ON patch_starts.tft_set_number = clusterings.tft_set_number
            AND patch_starts.channel = clusterings.channel
            AND patch_starts.started_at <= clusterings.clustering_created_at
    QUALIFY ROW_NUMBER() OVER (
        PARTITION BY clusterings.channel, clusterings.clustering_id ORDER BY patch_starts.started_at DESC
    ) = 1
),

character_shares AS (
    SELECT
        {{ family_keys | join(', ') }}, character_id,
        ANY_VALUE(num_family_boards) AS num_family_boards,
        LEAST(SUM(board_share), 1) AS board_share
    FROM {{ ref('family_unit_shares') }}
    GROUP BY {{ family_keys | join(', ') }}, character_id
),

families AS (
    SELECT
        {{ family_keys | join(', ') }},
        ANY_VALUE(num_family_boards) AS num_family_boards,
        SQRT(SUM(board_share * board_share)) AS family_norm
    FROM character_shares AS shares
    GROUP BY {{ family_keys | join(', ') }}
    HAVING ANY_VALUE(shares.num_family_boards) >= {{ var('metatft_match_min_family_boards', 500) }}
),

family_units AS (
    SELECT shares.*
    FROM            character_shares AS shares
        INNER JOIN  families USING ({{ family_keys | join(', ') }})
),

unit_characters AS (
    SELECT DISTINCT unit_id, character_id
    FROM {{ ref('family_unit_shares') }}
),

comp_units AS (
    SELECT units.*, clustering_patches.tft_set_number, clustering_patches.patch
    FROM            {{ ref('metatft_comp_unit_shares') }} AS units
        INNER JOIN  clustering_patches USING (channel, clustering_id)
    WHERE units.stage IN UNNEST({{ stages }})
),

comps AS (
    SELECT tft_set_number, channel, patch, {{ comp_keys | join(', ') }}, SQRT(SUM(board_share * board_share)) AS comp_norm
    FROM comp_units
    GROUP BY tft_set_number, channel, patch, {{ comp_keys | join(', ') }}
),

pairs AS (
    SELECT families.*, {% for key in comp_keys %}comps.{{ key }}, {% endfor %}comps.comp_norm
    FROM            families
        INNER JOIN  comps USING (tft_set_number, channel, patch)
),

dots AS (
    SELECT
        {% for key in family_keys %}family_units.{{ key }}, {% endfor %}
        {% for key in comp_keys %}comp_units.{{ key }}, {% endfor %}
        SUM(family_units.board_share * comp_units.board_share) AS dot
    FROM            family_units
        INNER JOIN  comp_units USING (tft_set_number, channel, patch, character_id)
    GROUP BY {% for key in family_keys %}family_units.{{ key }}, {% endfor %}{% for key in comp_keys %}comp_units.{{ key }}{{ ', ' if not loop.last }}{% endfor %}
),

core_shares AS (
    SELECT
        {% for key in pair_keys %}pairs.{{ key }}, {% endfor %}
        MIN(COALESCE(comp_units.board_share, 0)) AS core_min_share,
        AVG(COALESCE(comp_units.board_share, 0)) AS core_avg_share
    FROM            pairs
        CROSS JOIN  UNNEST(SPLIT(pairs.family, ' + ')) AS core_unit_id
        LEFT JOIN   unit_characters ON unit_characters.unit_id = core_unit_id
        LEFT JOIN   comp_units
            ON {% for key in ['channel'] + comp_keys %}comp_units.{{ key }} = pairs.{{ key }}
            AND {% endfor %}comp_units.character_id = unit_characters.character_id
    GROUP BY {% for key in pair_keys %}pairs.{{ key }}{{ ', ' if not loop.last }}{% endfor %}
),

scored AS (
    SELECT
        {{ pair_keys | join(', ') }},
        pairs.num_family_boards,
        COALESCE(dots.dot, 0) / (pairs.family_norm * pairs.comp_norm) AS similarity,
        core_shares.core_min_share,
        core_shares.core_avg_share
    FROM            pairs
        LEFT JOIN   dots USING ({{ pair_keys | join(', ') }})
        INNER JOIN  core_shares USING ({{ pair_keys | join(', ') }})
)

SELECT
    *,
    ROW_NUMBER() OVER (
        PARTITION BY channel, clustering_id, tft_set_number, patch, leveling_pattern, family, stage
        ORDER BY similarity * core_avg_share DESC, cluster
    ) AS match_rank,
    similarity >= {{ var('metatft_match_min_similarity', 0.85) }}
        AND core_min_share >= {{ var('metatft_match_min_core_share', 0.6) }} AS is_match
FROM scored
QUALIFY match_rank <= {{ var('metatft_match_keep_ranks', 3) }} OR is_match
