SELECT match_id, puuid
FROM {{ ref('comp_board_inputs') }}
WHERE emblems > IF(has_emblem_granter, 2, 1)
    AND match_id NOT IN (SELECT match_id FROM {{ ref('preset_emblem_encounter_lobbies') }})
