{{ config(materialized='view') }}

-- The newest overview copy of each clustering. Within a clustering MetaTFT
-- keeps adding games to the same comps, so the newest copy has the most.

SELECT *
FROM {{ source('tft_reference', 'metatft_comps') }}
QUALIFY RANK() OVER (PARTITION BY channel, clustering_id ORDER BY captured_at DESC) = 1
