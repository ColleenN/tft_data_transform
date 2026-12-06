{#- The item categories random-item values are computed for: each one's flag
    column on the reference items and its count column on
    board_item_categories. -#}
{% macro item_value_categories() %}
{{ return({
    'artifact': {'flag': 'num_artifacts', 'count': 'artifacts'},
    'emblem': {'flag': 'num_emblems', 'count': 'emblems'},
    'radiant': {'flag': 'num_radiants', 'count': 'radiants'},
}) }}
{% endmacro %}

{% macro item_value_category_case(relation='') -%}
CASE
    {%- for category, columns in item_value_categories().items() %}
    WHEN {{ relation ~ '.' if relation }}{{ columns.flag }} = 1 THEN '{{ category }}'
    {%- endfor %}
END
{%- endmacro %}
