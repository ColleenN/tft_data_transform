{#- The sums placement_regression needs to fit placement on a board's gold and
    items with elimination-round fixed effects: every variable is demeaned
    within its group and baseline round, so the fit only orders boards that
    were knocked out together. A group is a set, channel, patch, leveling
    pattern and has_emblem_granter. Boards in a pattern's baseline round with
    fewer than min_round_boards boards (var('regression_min_cell_boards') by
    default) are left out, as are AFK-suspected boards and boards still
    undetermined or with no carry.
    One row per pair of terms (placement included), term_index ordering them.
    With a subset (see comp_subset), the subset and the rest are demeaned and
    summed separately, each against its own round cells. -#}
{% macro placement_regression_sums_query(subset=none, min_round_boards=var('regression_min_cell_boards', 30)) %}
{% set terms = [
    'board_gold', 'craftables', 'emblems_vs_lobby', 'radiants_vs_lobby',
    'artifacts_vs_lobby', 'tactician_items_vs_lobby', 'support_items_vs_lobby',
] %}

WITH boards AS (
    SELECT
        z.tft_set_number, z.channel, z.patch, cores.leveling_pattern,
        items.has_emblem_granter, z.baseline_round,
        CAST(annotated.placement AS FLOAT64) AS placement,
        z.value AS board_gold,
        CAST(items.craftables AS FLOAT64) AS craftables,
        items.emblems_vs_lobby, items.radiants_vs_lobby, items.artifacts_vs_lobby,
        items.tactician_items_vs_lobby, items.support_items_vs_lobby,
        COUNT(*) OVER (
            PARTITION BY z.tft_set_number, z.channel, z.patch{{ comp_subset_key(subset, 'subset_boards.') }}, cores.leveling_pattern, z.baseline_round
        ) AS cell_boards{{ comp_subset_flag(subset) }}
    FROM            {{ ref('board_resource_z_scores') }} AS z
        INNER JOIN  {{ ref('board_cores') }} AS cores USING (match_id, puuid)
        INNER JOIN  {{ ref('seed_annotated_boards') }} AS annotated USING (match_id, puuid)
        INNER JOIN  {{ ref('board_item_categories') }} AS items USING (match_id, puuid){{ comp_subset_join(subset) }}
    WHERE z.resource = 'board_gold_mean'
        AND NOT z.afk_suspected
        AND z.value IS NOT NULL
        AND cores.leveling_pattern NOT IN ('undetermined', 'no_carry')
),

demeaned AS (
    SELECT
        tft_set_number, channel, patch{{ comp_subset_key(subset) }}, leveling_pattern, has_emblem_granter, baseline_round,
        {% for term in ['placement'] + terms %}
        {{ term }} - AVG({{ term }}) OVER cell AS {{ term }}{{ ',' if not loop.last }}
        {% endfor %}
    FROM boards
    WHERE cell_boards >= {{ min_round_boards }}
    WINDOW cell AS (PARTITION BY tft_set_number, channel, patch{{ comp_subset_key(subset) }}, leveling_pattern, has_emblem_granter, baseline_round)
),

grouped AS (
    SELECT
        tft_set_number, channel, patch{{ comp_subset_key(subset) }}, leveling_pattern, has_emblem_granter,
        COUNT(*) AS num_boards,
        COUNT(DISTINCT baseline_round) AS num_rounds,
        [
            {% for i in range(terms | length + 1) %}
            {% set term = (terms + ['placement'])[i] %}
            {% for j in range(i, terms | length + 1) %}
            {% set other = (terms + ['placement'])[j] %}
            STRUCT('{{ term }}' AS term, {{ i }} AS term_index, '{{ other }}' AS other_term, {{ j }} AS other_index, SUM({{ term }} * {{ other }}) AS total){{ ',' if not (i == terms | length and j == terms | length) }}
            {% endfor %}
            {% endfor %}
        ] AS sums
    FROM demeaned
    GROUP BY tft_set_number, channel, patch{{ comp_subset_key(subset) }}, leveling_pattern, has_emblem_granter
)

SELECT
    tft_set_number, channel, patch{{ comp_subset_key(subset) }}, leveling_pattern, has_emblem_granter, num_boards, num_rounds,
    sums.term, sums.term_index, sums.other_term, sums.other_index, sums.total
FROM grouped, UNNEST(grouped.sums) AS sums
{% endmacro %}
