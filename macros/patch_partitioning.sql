{#- The current set's matches on one channel and patch: the newest patch, or
    the one var('patch') names (e.g. --vars '{patch: "19.1"}'), for when the
    newest patch has too few matches yet. Mid-patch releases (19.1b) count as
    part of their patch, and keep their own label in the patch column; a
    label can also be pinned on its own. -#}
{% macro latest_raw_match_detail(set_num=var('current_set'), env=none, patch=var('patch', none)) %}
    {% set is_pbe = (env | upper == 'PBE') if env is not none else var('use_pbe_data') %}

    SELECT matches.*
    FROM            {{ ref('unique_matches') }} AS matches
        INNER JOIN  {{ ref('match_reference_snapshots') }} AS builds USING (match_id)
    WHERE matches.tft_set_number = {{ set_num }}
        AND builds.channel = '{{ 'pbe' if is_pbe else 'live' }}'
    {%- if patch is not none %}
        AND '{{ patch }}' IN (builds.patch, builds.base_patch)
    {%- else %}
        AND builds.base_patch IS NOT NULL
    QUALIFY RANK() OVER (
        ORDER BY
            SAFE_CAST(SPLIT(builds.base_patch, '.')[SAFE_OFFSET(0)] AS INT64) DESC,
            SAFE_CAST(SPLIT(builds.base_patch, '.')[SAFE_OFFSET(1)] AS INT64) DESC
    ) = 1
    {%- endif %}
{% endmacro %}
