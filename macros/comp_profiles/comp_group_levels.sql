{#- Every row of `rows` once per grouping it belongs to (its leveling pattern,
    main carry and family), labelled by group_level and group_key. -#}
{% macro comp_group_levels(rows) %}
    SELECT *, 'leveling_pattern' AS group_level, leveling_pattern AS group_key
    FROM {{ rows }}
    UNION ALL
    SELECT *, 'carry' AS group_level, main_carry_character_id AS group_key
    FROM {{ rows }}
    WHERE main_carry_character_id IS NOT NULL
    UNION ALL
    SELECT *, 'family' AS group_level, family AS group_key
    FROM {{ rows }}
    WHERE family IS NOT NULL
{% endmacro %}
