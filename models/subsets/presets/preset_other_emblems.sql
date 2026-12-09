SELECT match_id, puuid
FROM {{ ref('comp_board_inputs') }}
WHERE emblems > IF(has_emblem_granter, 2, 1)
