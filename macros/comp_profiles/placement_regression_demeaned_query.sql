{#- Every board the placement regression uses, with placement and each term
    demeaned within its group and baseline round (see
    placement_regression_sums_query). extra_terms are board_item_categories
    columns demeaned alongside the regression's own terms. -#}
{% macro placement_regression_demeaned_query(
    subset=none,
    min_round_boards=var('regression_min_cell_boards', 30),
    extra_terms=[]
) %}
{% set terms = placement_regression_terms() %}

WITH boards AS (
    SELECT
        z.match_id, z.puuid, z.tft_set_number, z.channel, z.patch, cores.leveling_pattern,
        items.has_emblem_granter, z.baseline_round,
        CAST(annotated.placement AS FLOAT64) AS placement,
        z.value AS board_gold,
        CAST(items.craftables AS FLOAT64) AS craftables,
        items.emblems_vs_lobby, items.radiants_vs_lobby, items.artifacts_vs_lobby,
        items.tactician_items_vs_lobby, items.support_items_vs_lobby,
        {% for column in extra_terms %}
        CAST(items.{{ column }} AS FLOAT64) AS {{ column }},
        {% endfor %}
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
        match_id, puuid, tft_set_number, channel, patch{{ comp_subset_key(subset) }}, leveling_pattern, has_emblem_granter, baseline_round,
        {% for term in ['placement'] + terms + extra_terms %}
        {{ term }} - AVG({{ term }}) OVER cell AS {{ term }}{{ ',' if not loop.last }}
        {% endfor %}
    FROM boards
    WHERE cell_boards >= {{ min_round_boards }}
    WINDOW cell AS (PARTITION BY tft_set_number, channel, patch{{ comp_subset_key(subset) }}, leveling_pattern, has_emblem_granter, baseline_round)
)

SELECT * FROM demeaned
{% endmacro %}

{% macro placement_regression_terms() %}
{{ return([
    'board_gold', 'craftables', 'emblems_vs_lobby', 'radiants_vs_lobby',
    'artifacts_vs_lobby', 'tactician_items_vs_lobby', 'support_items_vs_lobby',
]) }}
{% endmacro %}
