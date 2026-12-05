{% macro comp_placement_profiles_query(subset=none) %}
WITH boards AS (
    SELECT
        boards.tft_set_number, builds.channel, builds.patch,
        cores.leveling_pattern, cores.main_carry_character_id, families.family,
        boards.placement, boards.last_round{{ comp_subset_flag(subset) }}
    FROM            {{ ref('seed_annotated_boards') }} AS boards
        INNER JOIN  {{ ref('board_cores') }} AS cores USING (match_id, puuid)
        LEFT JOIN   {{ ref('board_families') }} AS families USING (match_id, puuid)
        INNER JOIN  {{ ref('match_reference_snapshots') }} AS builds USING (match_id){{ comp_subset_join(subset) }}
),

grouped AS (
    {{ comp_group_levels('boards') }}
)

SELECT
    tft_set_number, channel, patch{{ comp_subset_key(subset) }}, group_level, group_key, leveling_pattern,
    COUNT(*) AS num_boards,
    AVG(placement) AS avg_placement,
    STDDEV_SAMP(placement) AS stddev_placement,
    AVG(IF(placement <= 4, 1, 0)) AS top_4_rate,
    {% for place in range(1, 9) %}
    AVG(IF(placement = {{ place }}, 1, 0)) AS placement_{{ place }}_share,
    {% endfor %}
    AVG(last_round) AS avg_last_round
FROM grouped
GROUP BY tft_set_number, channel, patch{{ comp_subset_key(subset) }}, group_level, group_key, leveling_pattern
{% endmacro %}
