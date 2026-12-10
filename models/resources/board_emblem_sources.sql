-- Where each emblem-holding board's emblems could have come from. An emblem
-- is possibly_granted when one of the board's granters could have handed it
-- out: a unit granter whose max_trait_units the board's count of the
-- emblem's trait doesn't exceed, or a trait granter whose emblem_traits
-- include it. Everything else was chosen. Possibly granted emblems are
-- assumed granted. sources_ambiguous marks boards whose only granters are
-- traits (one emblem each) but that hold more possibly granted emblems than
-- that, so which of them were chosen is unknown.

WITH granters AS (
    {{ emblem_granter_boards_query() }}
),

held AS (
    SELECT
        match_id, puuid, item_api_name, UPPER(trait_granted) AS emblem_trait,
        ROW_NUMBER() OVER (
            PARTITION BY match_id, puuid
            ORDER BY character_id, unit_instance_index, item_api_name, item_instance_index
        ) AS emblem_index
    FROM {{ ref('seed_annotated_unit_items') }}
    WHERE IFNULL(num_emblems, 0) = 1
),

classified AS (
    SELECT
        held.match_id, held.puuid, held.emblem_index, ANY_VALUE(held.item_api_name) AS item_api_name,
        IFNULL(LOGICAL_OR(
            granters.granter_kind IS NOT NULL
            AND (granters.max_trait_units IS NULL OR IFNULL(traits.num_units, 0) <= granters.max_trait_units)
            AND (granters.emblem_traits IS NULL OR held.emblem_trait IN UNNEST(granters.emblem_traits))
        ), FALSE) AS possibly_granted
    FROM            held
        LEFT JOIN   granters USING (match_id, puuid)
        LEFT JOIN   {{ ref('unpacked_traits') }} AS traits
            ON traits.match_id = held.match_id
            AND traits.puuid = held.puuid
            AND UPPER(traits.name) = held.emblem_trait
    GROUP BY held.match_id, held.puuid, held.emblem_index
),

granter_counts AS (
    SELECT
        match_id, puuid,
        COUNTIF(granter_kind = 'unit') AS unit_granters,
        COUNTIF(granter_kind = 'trait') AS trait_granters
    FROM granters
    GROUP BY match_id, puuid
)

SELECT
    classified.match_id, classified.puuid,
    COUNT(*) AS emblems,
    COUNTIF(classified.possibly_granted) AS possibly_granted_emblems,
    COUNTIF(NOT classified.possibly_granted) AS chosen_emblems,
    IF(
        COUNTIF(NOT classified.possibly_granted) = 1,
        MAX(IF(NOT classified.possibly_granted, classified.item_api_name, NULL)),
        NULL
    ) AS chosen_emblem_api_name,
    IFNULL(
        ANY_VALUE(granter_counts.unit_granters) = 0
        AND COUNTIF(classified.possibly_granted) > ANY_VALUE(granter_counts.trait_granters),
        FALSE
    ) AS sources_ambiguous
FROM            classified
    LEFT JOIN   granter_counts USING (match_id, puuid)
GROUP BY classified.match_id, classified.puuid
