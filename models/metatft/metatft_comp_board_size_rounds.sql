-- How a comp did by board size and round, from MetaTFT's stage-round labels
-- (3-1 is stage 3, round 1).

SELECT
    channel, clustering_id, stage, cluster,
    CAST(board_size AS INT64) AS board_size,
    round_label,
    CAST(SPLIT(round_label, '-')[SAFE_OFFSET(0)] AS INT64) AS round_stage,
    CAST(SPLIT(round_label, '-')[SAFE_OFFSET(1)] AS INT64) AS stage_round,
    {{ metatft_stats('num_units[board_size].rounds[round_label]') }}
FROM {{ ref('metatft_latest_details') }},
    UNNEST(JSON_KEYS(num_units, 1)) AS board_size,
    UNNEST(JSON_KEYS(num_units[board_size].rounds, 1)) AS round_label
