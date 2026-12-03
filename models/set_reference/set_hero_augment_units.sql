-- Units each hero augment turns into a carry, per reference capture. Hero
-- augments are named after their unit (DA_SETT19_HEROAUGMENT for DA_SETT19),
-- and only names that match a unit in the same capture are kept. A capture
-- loaded under more than one channel is taken once.

SELECT DISTINCT
    augments.source_object,
    augments.set_number AS set_num,
    augments.item_api_name AS augment_api_name,
    units.api_name
FROM            {{ source('tft_reference', 'augments') }} AS augments
    INNER JOIN  {{ source('tft_reference', 'units') }} AS units
        ON units.source_object = augments.source_object
        AND units.set_number = augments.set_number
        AND UPPER(units.api_name) = REGEXP_EXTRACT(UPPER(augments.item_api_name), r'^(.+)_HEROAUGMENT$')
