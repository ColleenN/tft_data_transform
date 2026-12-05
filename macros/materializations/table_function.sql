{#- Builds the model as a BigQuery table function whose body is the model's
    query; config(arguments=...) is its parameter list, e.g.
    'subset TABLE<match_id STRING, puuid STRING>'. A table function is a
    routine rather than a relation, so dbt keeps none for it. -#}
{% materialization table_function, adapter='bigquery' %}
    {{ run_hooks(pre_hooks) }}
    {% call statement('main') -%}
        CREATE OR REPLACE TABLE FUNCTION {{ this }}({{ config.require('arguments') }}) AS (
            {{ sql }}
        )
    {%- endcall %}
    {{ run_hooks(post_hooks) }}
    {{ return({'relations': []}) }}
{% endmaterialization %}
