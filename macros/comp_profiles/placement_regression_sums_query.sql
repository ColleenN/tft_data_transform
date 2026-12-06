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
{% set terms = placement_regression_terms() %}

WITH demeaned AS (
    {{ placement_regression_demeaned_query(subset=subset, min_round_boards=min_round_boards) }}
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
