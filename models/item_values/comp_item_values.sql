{#- What receiving each item of a category is worth to a family, against
    the family's boards holding none, for every item in the patch's pool.
    Family-item cells are thin, so each family's raw estimate is pulled
    toward the item's effect across its leveling pattern (empirical Bayes):
    by tau_squared / (tau_squared + raw_variance), tau_squared being how much
    families really differ around their pattern. It's estimated per category
    by method of moments, comparing each family with its pattern without that
    family and weighting by precision, since most cells hold a handful of
    boards. Sampling variances use each family's own residual variance in the
    category. Items a family never holds take the pattern's value,
    and items the pattern never holds the pattern's average item. Families
    (within a pattern) with fewer than var('item_value_min_none_boards')
    boards holding none of the category are left out. -#}
{% set keys = 'tft_set_number, channel, patch, leveling_pattern, category' %}

WITH partials AS (
    SELECT *
    FROM {{ ref('board_item_partials') }}
    WHERE family IS NOT NULL
),

pattern_gold AS (
    SELECT {{ keys }}, AVG(coefficient_board_gold) AS coefficient_board_gold
    FROM partials
    GROUP BY {{ keys }}
),

family_variance AS (
    SELECT {{ keys }}, family, VAR_SAMP(partial_placement) AS residual_variance
    FROM partials
    GROUP BY {{ keys }}, family
),

family_none AS (
    SELECT {{ keys }}, family, COUNT(*) AS none_boards, AVG(partial_placement) AS none_mean
    FROM partials
    WHERE item_api_name IS NULL
    GROUP BY {{ keys }}, family
    HAVING none_boards >= {{ var('item_value_min_none_boards', 30) }}
),

family_items AS (
    SELECT {{ keys }}, family, item_api_name, COUNT(*) AS item_boards, AVG(partial_placement) AS item_mean
    FROM partials
    WHERE item_api_name IS NOT NULL
    GROUP BY {{ keys }}, family, item_api_name
),

raw AS (
    SELECT
        {{ keys }}, family, item_api_name, items.item_boards,
        items.item_mean - none.none_mean AS raw_effect,
        variance.residual_variance / items.item_boards AS item_sampling_variance,
        variance.residual_variance / none.none_boards AS none_sampling_variance
    FROM            family_items AS items
        INNER JOIN  family_none AS none USING ({{ keys }}, family)
        INNER JOIN  family_variance AS variance USING ({{ keys }}, family)
),

pattern_items AS (
    SELECT
        {{ keys }}, item_api_name,
        SUM(item_boards * raw_effect) / SUM(item_boards) AS pattern_effect,
        SUM(POW(item_boards, 2) * (item_sampling_variance + none_sampling_variance)) / POW(SUM(item_boards), 2) AS pattern_variance,
        SUM(item_boards * raw_effect) AS effect_total,
        SUM(item_boards) AS boards_total,
        SUM(POW(item_boards, 2) * (item_sampling_variance + none_sampling_variance)) AS variance_total
    FROM raw
    GROUP BY {{ keys }}, item_api_name
),

pattern_average AS (
    SELECT {{ keys }}, AVG(pattern_effect) AS average_effect, VAR_SAMP(pattern_effect) AS average_variance
    FROM pattern_items
    GROUP BY {{ keys }}
),

leave_one_out AS (
    SELECT
        raw.tft_set_number, raw.channel, raw.patch, raw.category,
        POW(
            raw.raw_effect
            - (pattern_items.effect_total - raw.item_boards * raw.raw_effect) / (pattern_items.boards_total - raw.item_boards),
            2
        ) AS squared_deviation,
        raw.item_sampling_variance + raw.none_sampling_variance
            + (pattern_items.variance_total - POW(raw.item_boards, 2) * (raw.item_sampling_variance + raw.none_sampling_variance))
            / POW(pattern_items.boards_total - raw.item_boards, 2) AS sampling_variance
    FROM            raw
        INNER JOIN  pattern_items USING ({{ keys }}, item_api_name)
    WHERE pattern_items.boards_total > raw.item_boards
),

between_families AS (
    SELECT
        tft_set_number, channel, patch, category,
        GREATEST(0,
            SUM((squared_deviation - sampling_variance) / POW(sampling_variance, 2))
            / SUM(1 / POW(sampling_variance, 2))
        ) AS tau_squared
    FROM leave_one_out
    WHERE sampling_variance > 0
    GROUP BY tft_set_number, channel, patch, category
),

grid AS (
    SELECT
        none.*, pools.item_api_name, pools.item_name,
        IFNULL(raw.item_boards, 0) AS item_boards,
        raw.raw_effect, raw.item_sampling_variance,
        variance.residual_variance / none.none_boards AS none_sampling_variance,
        pattern_items.item_api_name IS NULL AS prior_from_average,
        COALESCE(pattern_items.pattern_effect, pattern_average.average_effect) AS prior_effect,
        COALESCE(pattern_items.pattern_variance, pattern_average.average_variance) AS prior_variance,
        IFNULL(between_families.tau_squared, 0) AS tau_squared,
        gold.coefficient_board_gold
    FROM            family_none AS none
        INNER JOIN  {{ ref('item_pools') }} AS pools USING (tft_set_number, channel, patch, category)
        INNER JOIN  family_variance AS variance USING ({{ keys }}, family)
        INNER JOIN  pattern_gold AS gold USING ({{ keys }})
        LEFT JOIN   between_families USING (tft_set_number, channel, patch, category)
        LEFT JOIN   raw USING ({{ keys }}, family, item_api_name)
        LEFT JOIN   pattern_items USING ({{ keys }}, item_api_name)
        LEFT JOIN   pattern_average USING ({{ keys }})
),

weighted AS (
    SELECT
        *,
        IF(raw_effect IS NULL OR tau_squared = 0, 0,
            tau_squared / (tau_squared + item_sampling_variance + none_sampling_variance)) AS family_weight
    FROM grid
)

SELECT
    * EXCEPT (none_mean),
    family_weight * IFNULL(raw_effect, 0) + (1 - family_weight) * prior_effect AS effect,
    IF(raw_effect IS NULL,
        tau_squared + prior_variance,
        family_weight * (item_sampling_variance + none_sampling_variance) + POW(1 - family_weight, 2) * prior_variance
    ) AS effect_variance,
    SAFE_DIVIDE(family_weight * IFNULL(raw_effect, 0) + (1 - family_weight) * prior_effect, coefficient_board_gold) AS gold_equivalent
FROM weighted
