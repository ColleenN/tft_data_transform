-- How a comp did by the hex one of its units stood on, for the units MetaTFT
-- lists positions for. board_position is MetaTFT's label, a row letter and a
-- column number (A4, D1).

SELECT
    channel, clustering_id, stage, cluster,
    UPPER(unit_name) AS character_id,
    JSON_VALUE(position, '$.loc') AS board_position,
    {{ metatft_stats('position') }}
FROM {{ ref('metatft_latest_details') }},
    UNNEST(JSON_KEYS(units, 1)) AS unit_name,
    UNNEST(JSON_QUERY_ARRAY(units[unit_name], '$.loc')) AS position
