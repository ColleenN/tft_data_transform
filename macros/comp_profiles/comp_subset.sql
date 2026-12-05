{#- A subset is any relation with match_id and puuid. Given one, the comp
    queries flag each board with in_subset and report the subset and the rest
    of the boards side by side; without one they're unchanged. Baselines and
    z-scores always come from every board, so a subset is measured against
    the whole field rather than against itself. -#}

{% macro comp_subset_join(subset) -%}
{%- if subset is not none %}
        LEFT JOIN   (SELECT DISTINCT match_id, puuid, TRUE AS in_subset FROM {{ subset }}) AS subset_boards
            USING (match_id, puuid)
{%- endif %}
{%- endmacro %}

{% macro comp_subset_flag(subset) -%}
{%- if subset is not none %}, IFNULL(subset_boards.in_subset, FALSE) AS in_subset{% endif -%}
{%- endmacro %}

{% macro comp_subset_key(subset, prefix='') -%}
{%- if subset is not none %}, {{ prefix }}in_subset{% endif -%}
{%- endmacro %}
