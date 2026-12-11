{{ config(materialized='incremental', full_refresh=var('rebuild_unpacked', false)) }}

-- Every current-set match on the configured channel, across all patches, once
-- its build maps to a patch. Choosing patches is left to the models that
-- analyze them.
WITH matches AS (
    SELECT matches.*
    FROM            {{ ref('unique_matches') }} AS matches
        INNER JOIN  {{ ref('match_reference_snapshots') }} AS builds USING (match_id)
    WHERE matches.tft_set_number = {{ var('current_set') }}
        AND builds.channel = '{{ 'pbe' if var('use_pbe_data') else 'live' }}'
        AND builds.base_patch IS NOT NULL
    {%- if is_incremental() %}
        AND matches.match_id NOT IN (SELECT match_id FROM {{ this }})
    {%- endif %}
)

SELECT
    match_id,
    tft_set_number,
    JSON_VALUE(players, '$.puuid') AS puuid,
    CAST(JSON_VALUE(players, '$.placement') AS INT64) AS placement,
    CAST(JSON_VALUE(players, '$.level') AS INT64) AS level,
    CAST(JSON_VALUE(players, '$.gold_left') AS INT64) AS gold_left,
    CAST(JSON_VALUE(players, '$.last_round') AS INT64) AS last_round,
    CAST(JSON_VALUE(players, '$.players_eliminated') AS INT64) AS players_eliminated,
    JSON_QUERY(players, '$.units') AS unit_list,
    JSON_QUERY(players, '$.traits') AS trait_list
FROM matches,
    UNNEST(JSON_EXTRACT_ARRAY(matches.info, "$.participants")) AS players
