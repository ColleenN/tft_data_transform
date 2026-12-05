{#
    MetaTFT's stat block ({matchup_count, matchup_winrate, ...}) as columns,
    each name prefixed with prefix. Transition counts are fractional, so they
    take count_type FLOAT64.
#}

{% macro metatft_stats(json_expr, prefix='', count_type='INT64') -%}
    SAFE_CAST(JSON_VALUE({{ json_expr }}, '$.matchup_count') AS {{ count_type }}) AS {{ prefix }}matchup_count,
    SAFE_CAST(JSON_VALUE({{ json_expr }}, '$.matchup_winrate') AS FLOAT64) AS {{ prefix }}matchup_winrate,
    SAFE_CAST(JSON_VALUE({{ json_expr }}, '$.matchup_avg_hp_delta') AS FLOAT64) AS {{ prefix }}matchup_avg_hp_delta,
    SAFE_CAST(JSON_VALUE({{ json_expr }}, '$.final_place_count') AS {{ count_type }}) AS {{ prefix }}final_place_count,
    SAFE_CAST(JSON_VALUE({{ json_expr }}, '$.final_place_avg') AS FLOAT64) AS {{ prefix }}final_place_avg,
    SAFE_CAST(JSON_VALUE({{ json_expr }}, '$.final_place_winrate') AS FLOAT64) AS {{ prefix }}final_place_winrate,
    SAFE_CAST(JSON_VALUE({{ json_expr }}, '$.avg_hp') AS FLOAT64) AS {{ prefix }}avg_hp
{%- endmacro %}
