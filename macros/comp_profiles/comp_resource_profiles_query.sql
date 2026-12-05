{% macro comp_resource_profiles_query(subset=none) %}
WITH boards AS (
    SELECT
        z.tft_set_number, z.channel, z.patch, schedule.stage,
        cores.leveling_pattern, cores.main_carry_character_id, families.family,
        z.resource, z.z_score{{ comp_subset_flag(subset) }}
    FROM            {{ ref('board_resource_z_scores') }} AS z
        INNER JOIN  {{ ref('board_cores') }} AS cores USING (match_id, puuid)
        LEFT JOIN   {{ ref('board_families') }} AS families USING (match_id, puuid)
        LEFT JOIN   {{ ref('seed_round_schedule') }} AS schedule
            ON schedule.set_num = z.tft_set_number
            AND schedule.round_num = z.baseline_round{{ comp_subset_join(subset) }}
    WHERE NOT z.afk_suspected AND z.z_score IS NOT NULL
),

grouped AS (
    {{ comp_group_levels('boards') }}
)

SELECT
    tft_set_number, channel, patch{{ comp_subset_key(subset) }}, group_level, group_key, leveling_pattern, stage, resource,
    COUNT(*) AS num_boards,
    AVG(z_score) AS mean_z_score,
    STDDEV_SAMP(z_score) AS stddev_z_score,
    SAFE_DIVIDE(STDDEV_SAMP(z_score), SQRT(COUNT(*))) AS standard_error
FROM grouped
GROUP BY tft_set_number, channel, patch{{ comp_subset_key(subset) }}, group_level, group_key, leveling_pattern, stage, resource
{% endmacro %}
