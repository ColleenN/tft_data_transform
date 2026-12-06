{#- The item categories random-item values are computed for: each one's flag
    column on the reference items and its count column on
    board_item_categories. lobby_gift_after, where set, is a round label: a
    lobby where every player still alive after that round holds one of the
    category was handed it lobby-wide (an encounter), so its boards are left
    out of that category's values. -#}
{% macro item_value_categories() %}
{{ return({
    'artifact': {'flag': 'num_artifacts', 'count': 'artifacts'},
    'emblem': {'flag': 'num_emblems', 'count': 'emblems'},
    'radiant': {
        'flag': 'num_radiants', 'count': 'radiants',
        'lobby_gift_after': var('radiant_lobby_gift_after', '3-5'),
    },
}) }}
{% endmacro %}

{% macro item_value_category_case(relation='') -%}
CASE
    {%- for category, columns in item_value_categories().items() %}
    WHEN {{ relation ~ '.' if relation }}{{ columns.flag }} = 1 THEN '{{ category }}'
    {%- endfor %}
END
{%- endmacro %}
