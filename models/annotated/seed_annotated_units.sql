-- Each fielded unit with its reference data. A unit is identified by its API
-- name and its role together (unit_id), since a hero augment's unit plays a
-- different role from the unit's base form. Match data doesn't record
-- augments, so a hero augment's unit (set_hero_augment_units) holding
-- var('core_min_full_items') or more carry items (crafted from no vest, belt
-- or cloak) is taken to be its hero form, with the hero form's role.

WITH unit_items AS (
    SELECT
        match_id, puuid, character_id, tier, unit_instance_index,
        COUNTIF(
            IFNULL(num_craftables, 0) = 1
            AND IFNULL(num_components, 0) = 0
            AND IFNULL(num_vests, 0) + IFNULL(num_belts, 0) + IFNULL(num_cloaks, 0) = 0
            AND IFNULL(num_pans, 0) + IFNULL(num_spats, 0) = 0
        ) AS carry_items
    FROM {{ ref('seed_annotated_unit_items') }}
    GROUP BY match_id, puuid, character_id, tier, unit_instance_index
),

hero_units AS (
    SELECT set_num, api_name, MAX(hero_role) AS hero_role
    FROM {{ ref('set_hero_augment_units') }}
    GROUP BY set_num, api_name
),

annotated AS (
    SELECT DISTINCT
        unpacked.match_id, unpacked.puuid, unpacked.character_id, unpacked.tier, unpacked.unit_instance_index,
        units.cost AS rarity,
        units.shop_gold_cost,
        units.role,
        CASE
            WHEN character_id IS NULL THEN NULL
            ELSE IFNULL(units.shop_unit, FALSE)
        END AS shop_unit,
        units.unlockable,
        CASE
            WHEN character_id IS NULL THEN NULL
            ELSE IFNULL(units.num_board_slots, 1)
        END AS num_board_slots,
        CASE
            WHEN character_id IS NULL THEN NULL
            ELSE CAST(IFNULL(units.one_star_gold_value, 0) * POWER(3, tier - 1) AS INT64)
        END AS total_unit_cost,
        unpacked.tft_set_number

    FROM
                    {{ ref('unpacked_unified') }} AS unpacked
        LEFT JOIN   {{ ref('match_reference_snapshots') }} AS builds USING (match_id)
        LEFT JOIN   {{ ref('set_units') }} AS units
            ON units.source_object = builds.reference_source_object
            AND units.set_num = unpacked.tft_set_number
            AND units.api_name = unpacked.character_id
),

roles AS (
    SELECT
        annotated.* EXCEPT (tft_set_number),
        IF(
            hero_units.api_name IS NOT NULL
                AND IFNULL(unit_items.carry_items, 0) >= {{ var('core_min_full_items', 2) }},
            hero_units.hero_role,
            annotated.role
        ) AS unit_role,
        hero_units.api_name IS NOT NULL
            AND IFNULL(unit_items.carry_items, 0) >= {{ var('core_min_full_items', 2) }} AS hero_form
    FROM            annotated
        LEFT JOIN   unit_items USING (match_id, puuid, character_id, tier, unit_instance_index)
        LEFT JOIN   hero_units
            ON hero_units.set_num = annotated.tft_set_number
            AND hero_units.api_name = annotated.character_id
)

SELECT
    *,
    IF(character_id IS NULL, NULL, CONCAT(character_id, '|', IFNULL(unit_role, ''))) AS unit_id
FROM roles
