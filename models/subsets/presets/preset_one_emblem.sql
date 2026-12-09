SELECT match_id, puuid
FROM {{ ref('comp_board_inputs') }}
WHERE emblems = 1
    AND NOT has_emblem_granter
