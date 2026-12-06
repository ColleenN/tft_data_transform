SELECT match_id, puuid, category, ANY_VALUE(item_api_name) AS item_api_name
FROM (
    SELECT match_id, puuid, item_api_name, {{ item_value_category_case() }} AS category
    FROM {{ ref('seed_annotated_unit_items') }}
)
WHERE category IS NOT NULL
GROUP BY match_id, puuid, category
HAVING COUNT(*) = 1
