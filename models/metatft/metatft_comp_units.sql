-- How a comp did when a unit was on it at each star level. Every unit seen on
-- the comp's boards is here, not just its core units.

SELECT
    channel, clustering_id, stage, cluster,
    UPPER(unit_name) AS character_id,
    CAST(REGEXP_EXTRACT(star_key, r'^(\d+)-star$') AS INT64) AS star_level,
    {{ metatft_stats('units[unit_name][star_key]') }}
FROM {{ ref('metatft_latest_details') }},
    UNNEST(JSON_KEYS(units, 1)) AS unit_name,
    UNNEST(JSON_KEYS(units[unit_name], 1)) AS star_key
WHERE REGEXP_CONTAINS(star_key, r'^\d+-star$')
