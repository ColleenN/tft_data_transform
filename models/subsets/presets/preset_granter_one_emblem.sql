SELECT match_id, puuid
FROM {{ ref('comp_board_inputs') }}
WHERE has_emblem_granter AND emblems = 1
