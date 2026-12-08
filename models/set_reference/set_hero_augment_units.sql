-- Units a hero augment turns into a carry, per reference capture. The client
-- marks them two ways, and each can be missing where the other isn't: the
-- augment, named after its unit (DA_SETT19_HEROAUGMENT for DA_SETT19), and
-- the unit's hero form (DA_SETT19_HEROAUGMENT_OVERRIDE, sometimes without the
-- last underscore). Only names that match a unit in the same capture are
-- kept. A capture loaded under more than one channel is taken once.
--
-- hero_role is the hero form's role, or seed_hero_role_overrides' where the
-- capture has no hero form.

WITH units AS (
    SELECT DISTINCT source_object, set_number, api_name, role
    FROM {{ source('tft_reference', 'units') }}
),

from_augments AS (
    SELECT DISTINCT
        augments.source_object,
        augments.set_number,
        units.api_name,
        augments.item_api_name AS augment_api_name
    FROM            {{ source('tft_reference', 'augments') }} AS augments
        INNER JOIN  units
            ON units.source_object = augments.source_object
            AND units.set_number = augments.set_number
            AND UPPER(units.api_name) = REGEXP_EXTRACT(UPPER(augments.item_api_name), r'^(.+)_HEROAUGMENT$')
),

from_hero_forms AS (
    SELECT DISTINCT
        hero_forms.source_object,
        hero_forms.set_number,
        units.api_name,
        hero_forms.api_name AS hero_form_api_name,
        hero_forms.role AS hero_form_role
    FROM            units AS hero_forms
        INNER JOIN  units
            ON units.source_object = hero_forms.source_object
            AND units.set_number = hero_forms.set_number
            AND UPPER(units.api_name) = REGEXP_EXTRACT(UPPER(hero_forms.api_name), r'^(.+?)_HEROAUGMENT_?OVERRIDE$')
),

hero_units AS (
    SELECT
        source_object,
        set_number AS set_num,
        api_name,
        from_augments.augment_api_name,
        from_hero_forms.hero_form_api_name,
        from_hero_forms.hero_form_role
    FROM from_augments
        FULL OUTER JOIN from_hero_forms USING (source_object, set_number, api_name)
)

SELECT
    hero_units.* EXCEPT (hero_form_role),
    COALESCE(hero_units.hero_form_role, overrides.hero_role) AS hero_role
FROM            hero_units
    LEFT JOIN   {{ ref('seed_hero_role_overrides') }} AS overrides USING (set_num, api_name)
