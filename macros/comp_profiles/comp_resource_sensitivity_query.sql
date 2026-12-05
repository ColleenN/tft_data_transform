{#- Every board is paired with each lobbymate, from its own side: z_lead is
    how far ahead of that lobbymate it was on a resource (each measured against
    its own baseline round), and placed_better whether it finished ahead.
    With a subset, only the board's side has to be in it; its lobbymates are
    every board in the lobby. Boards are recorded when eliminated, so
    lobbymates' resources come from different points in the game; how much
    of the outcome the leads explain is part of what this measures. -#}
{% macro comp_resource_sensitivity_query(subset=none) %}
WITH boards AS (
    SELECT
        z.match_id, z.puuid, z.tft_set_number, z.channel, z.patch, z.resource, z.z_score,
        boards.placement, cores.leveling_pattern, cores.main_carry_character_id, families.family{{ comp_subset_flag(subset) }}
    FROM            {{ ref('board_resource_z_scores') }} AS z
        INNER JOIN  {{ ref('seed_annotated_boards') }} AS boards USING (match_id, puuid)
        INNER JOIN  {{ ref('board_cores') }} AS cores USING (match_id, puuid)
        LEFT JOIN   {{ ref('board_families') }} AS families USING (match_id, puuid){{ comp_subset_join(subset) }}
    WHERE NOT z.afk_suspected AND z.z_score IS NOT NULL
),

pairs AS (
    SELECT
        board.tft_set_number, board.channel, board.patch{{ comp_subset_key(subset, 'board.') }}, board.resource,
        board.leveling_pattern, board.main_carry_character_id, board.family,
        board.z_score - lobbymate.z_score AS z_lead,
        IF(board.placement < lobbymate.placement, 1, 0) AS placed_better
    FROM            boards AS board
        INNER JOIN  boards AS lobbymate
            ON lobbymate.match_id = board.match_id
            AND lobbymate.resource = board.resource
            AND lobbymate.puuid != board.puuid
),

grouped AS (
    {{ comp_group_levels('pairs') }}
)

SELECT
    tft_set_number, channel, patch{{ comp_subset_key(subset) }}, group_level, group_key, leveling_pattern, resource,
    COUNT(*) AS num_pairs,
    COUNTIF(z_lead > 0) AS num_pairs_ahead,
    AVG(placed_better) AS placed_better_rate,
    SAFE_DIVIDE(COUNTIF(z_lead > 0 AND placed_better = 1), COUNTIF(z_lead > 0)) AS placed_better_rate_when_ahead,
    SAFE_DIVIDE(COVAR_SAMP(placed_better, z_lead), VAR_SAMP(z_lead)) AS placed_better_per_z_lead,
    POW(CORR(placed_better, z_lead), 2) AS r_squared
FROM grouped
GROUP BY tft_set_number, channel, patch{{ comp_subset_key(subset) }}, group_level, group_key, leveling_pattern, resource
{% endmacro %}
