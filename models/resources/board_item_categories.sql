-- Each board's completed items by category. Craftable emblems count as
-- emblems and Tactician's items as tactician items, not as craftables; set
-- mechanic items fit no category and are left out.
--
-- Emblems, radiants, artifacts, tactician items and support items mostly come
-- from one-time effects (augments, encounters) rather than accumulating round
-- by round, so each also gets a *_vs_lobby column: the board's count minus
-- its lobby's average. has_emblem_granter marks boards fielding a unit that
-- hands out emblems over time (var('emblem_granter_character_ids')), since
-- those boards' emblems partly reflect how long that unit has been out.

WITH item_counts AS (
    SELECT
        match_id, puuid,
        COUNTIF(
            IFNULL(num_craftables, 0) = 1 AND IFNULL(num_emblems, 0) = 0 AND IFNULL(num_tac_items, 0) = 0
        ) AS craftables,
        COUNTIF(IFNULL(num_emblems, 0) = 1) AS emblems,
        COUNTIF(IFNULL(num_radiants, 0) = 1) AS radiants,
        COUNTIF(IFNULL(num_artifacts, 0) = 1) AS artifacts,
        COUNTIF(IFNULL(num_tac_items, 0) = 1) AS tactician_items,
        COUNTIF(IFNULL(num_supports, 0) = 1) AS support_items
    FROM {{ ref('seed_annotated_unit_items') }}
    GROUP BY match_id, puuid
),

emblem_granters AS (
    SELECT DISTINCT match_id, puuid
    FROM {{ ref('seed_annotated_units') }}
    WHERE character_id IN UNNEST({{ var('emblem_granter_character_ids', ['DA_SMEECH19']) }})
),

boards AS (
    SELECT
        boards.match_id, boards.puuid, boards.tft_set_number,
        IFNULL(item_counts.craftables, 0) AS craftables,
        IFNULL(item_counts.emblems, 0) AS emblems,
        IFNULL(item_counts.radiants, 0) AS radiants,
        IFNULL(item_counts.artifacts, 0) AS artifacts,
        IFNULL(item_counts.tactician_items, 0) AS tactician_items,
        IFNULL(item_counts.support_items, 0) AS support_items,
        emblem_granters.match_id IS NOT NULL AS has_emblem_granter
    FROM            {{ ref('seed_annotated_boards') }} AS boards
        LEFT JOIN   item_counts USING (match_id, puuid)
        LEFT JOIN   emblem_granters USING (match_id, puuid)
)

SELECT
    *,
    {% for category in ['emblems', 'radiants', 'artifacts', 'tactician_items', 'support_items'] %}
    {{ category }} - AVG({{ category }}) OVER lobby AS {{ category }}_vs_lobby{{ ',' if not loop.last }}
    {% endfor %}
FROM boards
WINDOW lobby AS (PARTITION BY match_id)
