{#- query (a comp query macro taking subset) once per preset in
    var('comp_presets'), over that preset's preset_<name> model, with the
    preset's name as the first column. -#}
{% macro comp_presets_union(query) %}
{% for preset in var('comp_presets') %}
SELECT '{{ preset }}' AS preset, *
FROM ({{ query(subset=ref('preset_' ~ preset)) }})
{{ 'UNION ALL' if not loop.last }}
{% endfor %}
{% endmacro %}
