{#- Emblem granters. Units hand out emblems over time; a unit's
    max_trait_units, when set, limits it to emblems of traits the board has
    at most that many units of (Smeech only gives emblems of traits not yet
    active). Traits give one emblem as a late reward to boards with at least
    min_units of them eliminated at or after from_round; emblem_traits, when
    set, lists the only traits that emblem can be for. -#}
{% macro emblem_granter_units() %}
{{ return(var('emblem_granter_units', [
    {'character_id': 'DA_SMEECH19', 'max_trait_units': 2},
])) }}
{% endmacro %}

{% macro emblem_granter_traits() %}
{{ return(var('emblem_granter_traits', [
    {
        'name': 'DA_GLITTERBOMB19', 'min_units': 4, 'from_round': 35,
        'emblem_traits': ['DA_Choreographer19', 'DA_Swiftstriker19', 'DA_Arcanist19', 'DA_Frontman19', 'DA_Hitmaker19'],
    },
])) }}
{% endmacro %}

{#- One row per board and granter it has: granter_kind (unit or trait), the
    granter's id, max_trait_units and emblem_traits (upper-cased; null means
    any trait). -#}
{% macro emblem_granter_boards_query() %}
SELECT
    CAST(NULL AS STRING) AS match_id, CAST(NULL AS STRING) AS puuid,
    CAST(NULL AS STRING) AS granter_kind, CAST(NULL AS STRING) AS granter,
    CAST(NULL AS INT64) AS max_trait_units, CAST(NULL AS ARRAY<STRING>) AS emblem_traits
FROM UNNEST(ARRAY<INT64>[])
{%- for unit in emblem_granter_units() %}

UNION ALL

SELECT DISTINCT
    match_id, puuid, 'unit', '{{ unit.character_id }}',
    {{ unit.max_trait_units if unit.max_trait_units is not none else 'NULL' }},
    CAST(NULL AS ARRAY<STRING>)
FROM {{ ref('seed_annotated_units') }}
WHERE character_id = '{{ unit.character_id }}'
{%- endfor %}
{%- for trait in emblem_granter_traits() %}

UNION ALL

SELECT DISTINCT
    traits.match_id, traits.puuid, 'trait', '{{ trait.name }}', NULL,
    {% if trait.emblem_traits is defined and trait.emblem_traits is not none -%}
    [{% for emblem_trait in trait.emblem_traits %}'{{ emblem_trait | upper }}'{{ ', ' if not loop.last }}{% endfor %}]
    {%- else -%}
    CAST(NULL AS ARRAY<STRING>)
    {%- endif %}
FROM            {{ ref('unpacked_traits') }} AS traits
    INNER JOIN  {{ ref('seed_annotated_boards') }} AS boards USING (match_id, puuid)
WHERE traits.name = '{{ trait.name }}'
    AND traits.num_units >= {{ trait.min_units }}
    AND boards.last_round >= {{ trait.from_round }}
{%- endfor %}
{% endmacro %}
