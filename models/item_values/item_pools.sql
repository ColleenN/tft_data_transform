WITH patch_captures AS (
    SELECT DISTINCT tft_set_number, channel, patch, reference_source_object AS source_object
    FROM {{ ref('match_reference_snapshots') }}
),

pool_items AS (
    SELECT
        captures.tft_set_number, captures.channel, captures.patch,
        {{ item_value_category_case('items') }} AS category,
        items.item_api_name, items.item_name
    FROM            patch_captures AS captures
        INNER JOIN  {{ ref('reference_items') }} AS items
            ON items.source_object = captures.source_object
            AND items.set_number = captures.tft_set_number
)

SELECT tft_set_number, channel, patch, category, item_api_name, ANY_VALUE(item_name) AS item_name
FROM pool_items
WHERE category IS NOT NULL
GROUP BY tft_set_number, channel, patch, category, item_api_name
