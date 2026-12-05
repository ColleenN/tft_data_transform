SELECT match_id, puuid
FROM (
    SELECT match_id, puuid, MIN(emblems) OVER (PARTITION BY match_id) AS lobby_min_emblems
    FROM {{ ref('comp_board_inputs') }}
)
WHERE lobby_min_emblems >= 3
