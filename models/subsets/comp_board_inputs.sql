SELECT
    boards.match_id,
    boards.puuid,
    boards.tft_set_number,
    builds.channel,
    builds.patch,
    builds.base_patch,
    SPLIT(boards.match_id, '_')[0] AS server,
    boards.placement,
    boards.level,
    boards.gold_left,
    boards.last_round,
    schedule.stage AS last_stage,
    schedule.round_label AS last_round_label,
    boards.players_eliminated,
    afk.afk_suspected,
    families.family,
    attempts.attempted_family,
    attempts.hit_family,
    cores.* EXCEPT (match_id, puuid, tft_set_number),
    items.* EXCEPT (match_id, puuid, tft_set_number)
FROM            {{ ref('seed_annotated_boards') }} AS boards
    INNER JOIN  {{ ref('match_reference_snapshots') }} AS builds USING (match_id)
    LEFT JOIN   {{ ref('board_cores') }} AS cores USING (match_id, puuid)
    LEFT JOIN   {{ ref('board_families') }} AS families USING (match_id, puuid)
    LEFT JOIN   {{ ref('board_family_attempts') }} AS attempts USING (match_id, puuid)
    LEFT JOIN   {{ ref('board_item_categories') }} AS items USING (match_id, puuid)
    LEFT JOIN   (
        SELECT match_id, puuid, afk_suspected
        FROM {{ ref('board_resources') }}
        WHERE resource = 'level'
    ) AS afk USING (match_id, puuid)
    LEFT JOIN   {{ ref('seed_round_schedule') }} AS schedule
        ON schedule.set_num = boards.tft_set_number
        AND schedule.round_num = boards.last_round
