{% set board_columns = [
    'num_unit_slots', 'num_units', 'num_unit_slots_used', 'total_board_unit_cost', 'overall_gold_value',
    'num_items', 'num_craftables', 'num_artifacts', 'num_radiants', 'num_supports', 'num_emblems', 'num_tac_items',
    'num_swords', 'num_rods', 'num_bows', 'num_gloves', 'num_tears',
    'num_vests', 'num_cloaks', 'num_belts', 'num_spats', 'num_pans',
] %}

WITH boards AS (
    SELECT
        annotated.match_id,
        annotated.puuid,
        annotated.tft_set_number,
        builds.channel,
        builds.patch,
        annotated.last_round,
        IFNULL(aggregated.num_items, 0) = 0 AS afk_suspected,
        CAST(annotated.level AS FLOAT64) AS level,
        CAST(annotated.gold_left AS FLOAT64) AS gold_left,
        {% for column in board_columns %}
        CAST(aggregated.{{ column }} AS FLOAT64) AS {{ column }},
        {% endfor %}
        {% for target in ['mean', 'p50', 'p80'] %}
        CAST(shop_gold.gold_{{ target }} AS FLOAT64) AS board_gold_{{ target }},
        {% endfor %}
        CAST(shop_gold.unit_gold AS FLOAT64) AS unit_gold,
        CAST(shop_gold.xp_gold AS FLOAT64) AS xp_gold,
        CAST(2 * shop_gold.paid_shops_mean AS FLOAT64) AS roll_gold_mean,
        CAST(shop_gold.gold_mean + annotated.gold_left AS FLOAT64) AS economy_gold_mean
    FROM            {{ ref('seed_annotated_boards') }} AS annotated
        INNER JOIN  {{ ref('aggregations_boards') }} AS aggregated USING (match_id, puuid)
        INNER JOIN  {{ ref('match_reference_snapshots') }} AS builds USING (match_id)
        LEFT JOIN   {{ ref('board_shop_gold') }} AS shop_gold USING (match_id, puuid)
)

SELECT match_id, puuid, tft_set_number, channel, patch, last_round, afk_suspected, resource, value
FROM boards
UNPIVOT INCLUDE NULLS (value FOR resource IN (
    level, gold_left,
    {% for column in board_columns %}
    {{ column }},
    {% endfor %}
    board_gold_mean, board_gold_p50, board_gold_p80, unit_gold, xp_gold, roll_gold_mean, economy_gold_mean
))
