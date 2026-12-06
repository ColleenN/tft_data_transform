{#- What a completely random artifact, emblem or radiant is worth to a
    family: comp_item_values averaged with every pool item weighted equally,
    next to the same average weighted by how often the family actually holds
    each item. The standard error treats items as independent apart from
    the family's no-item baseline, which every item's estimate shares. -#}
SELECT
    tft_set_number, channel, patch, leveling_pattern, category, family,
    ANY_VALUE(none_boards) AS none_boards,
    SUM(item_boards) AS holder_boards,
    COUNT(*) AS pool_items,
    COUNTIF(item_boards > 0) AS items_held,
    AVG(effect) AS random_effect,
    SQRT(
        SUM(effect_variance - POW(family_weight, 2) * none_sampling_variance) / POW(COUNT(*), 2)
        + POW(AVG(family_weight), 2) * MAX(none_sampling_variance)
    ) AS random_effect_standard_error,
    SAFE_DIVIDE(AVG(effect), ANY_VALUE(coefficient_board_gold)) AS random_gold_equivalent,
    SAFE_DIVIDE(SUM(item_boards * effect), SUM(item_boards)) AS held_mix_effect,
    SAFE_DIVIDE(SUM(item_boards * effect), SUM(item_boards)) - AVG(effect) AS choice_effect,
    1 - AVG(family_weight) AS prior_share
FROM {{ ref('comp_item_values') }}
GROUP BY tft_set_number, channel, patch, leveling_pattern, category, family
