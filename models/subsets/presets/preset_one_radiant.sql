SELECT match_id, puuid
FROM {{ ref('comp_board_inputs') }}
WHERE radiants = 1
