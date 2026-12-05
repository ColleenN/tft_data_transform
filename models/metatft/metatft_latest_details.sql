{{ config(materialized='view') }}

-- The newest copy of each comp's details per clustering.

SELECT *
FROM {{ source('tft_reference', 'metatft_comp_details') }}
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY channel, clustering_id, stage, cluster
    ORDER BY captured_at DESC
) = 1
