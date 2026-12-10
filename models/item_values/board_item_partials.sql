{#- Placement with everything but one item category taken out, so boards
    holding one item of the category can be compared with boards holding
    none. Starting from placement demeaned within the regression's round
    cells, each other term is removed at its placement_regression
    coefficient. The category's own term is count minus lobby average; only
    the lobby-average part is removed, so what remains reflects the board
    getting the item, not its lobby getting one too. Categories with a
    lobby_gift_after round (see item_value_categories) also leave out lobbies
    where everyone still alive after it holds one of the category. Emblems
    count only the ones the board chose (board_emblem_sources): emblems a
    granter could have handed out are taken out at the emblem coefficient,
    and boards holding more than one chosen emblem, or whose chosen ones
    are unknown, are left out. -#}
{% set categories = item_value_categories() %}
{% set terms = placement_regression_terms() %}
{% set counts = categories.values() | map(attribute='count') | list %}

WITH demeaned AS (
    {{ placement_regression_demeaned_query(extra_terms=counts) }}
),

{% for category, columns in categories.items() if columns.lobby_gift_after is defined %}
{{ category }}_gift_lobbies AS (
    SELECT boards.match_id
    FROM            {{ ref('seed_annotated_boards') }} AS boards
        INNER JOIN  {{ ref('board_item_categories') }} AS items USING (match_id, puuid)
        INNER JOIN  {{ ref('seed_round_schedule') }} AS schedule
            ON schedule.set_num = boards.tft_set_number
            AND schedule.round_label = '{{ columns.lobby_gift_after }}'
    WHERE boards.last_round > schedule.round_num
    GROUP BY boards.match_id
    HAVING LOGICAL_AND(items.{{ columns.count }} >= 1)
),

{% endfor %}
coefficients AS (
    SELECT
        tft_set_number, channel, patch, leveling_pattern, has_emblem_granter,
        {% for term in terms %}
        ANY_VALUE(IF(term = '{{ term }}', coefficient, NULL)) AS coefficient_{{ term }}{{ ',' if not loop.last }}
        {% endfor %}
    FROM {{ ref('placement_regression') }}
    GROUP BY tft_set_number, channel, patch, leveling_pattern, has_emblem_granter
),

boards AS (
    SELECT *
    FROM            demeaned
        INNER JOIN  coefficients USING (tft_set_number, channel, patch, leveling_pattern, has_emblem_granter)
        INNER JOIN  (
            SELECT
                match_id, puuid,
                {% for count in counts %}
                {{ count }} AS {{ count }}_held{{ ',' if not loop.last }}
                {% endfor %}
            FROM {{ ref('board_item_categories') }}
        ) AS held_counts USING (match_id, puuid)
)

{% for category, columns in categories.items() %}
{% set focal = columns.count ~ '_vs_lobby' %}
SELECT
    boards.match_id, boards.puuid, boards.tft_set_number, boards.channel, boards.patch,
    boards.leveling_pattern, boards.has_emblem_granter, boards.baseline_round, families.family,
    '{{ category }}' AS category,
    {{ 'sources.chosen_emblem_api_name' if category == 'emblem' else 'held.item_api_name' }} AS item_api_name,
    boards.placement
    {%- for term in terms if term != focal %}
        - boards.coefficient_{{ term }} * boards.{{ term }}
    {%- endfor %}
        + boards.coefficient_{{ focal }} * (boards.{{ columns.count }} - boards.{{ focal }})
    {%- if category == 'emblem' %}
        - boards.coefficient_{{ focal }} * IFNULL(sources.possibly_granted_emblems, 0)
    {%- endif %} AS partial_placement,
    boards.coefficient_board_gold
FROM            boards
    LEFT JOIN   {{ ref('board_families') }} AS families USING (match_id, puuid)
{%- if category == 'emblem' %}
    LEFT JOIN   {{ ref('board_emblem_sources') }} AS sources
        ON sources.match_id = boards.match_id
        AND sources.puuid = boards.puuid
WHERE IFNULL(sources.chosen_emblems, 0) IN (0, 1)
    AND NOT IFNULL(sources.sources_ambiguous, FALSE)
{%- else %}
    LEFT JOIN   {{ ref('board_category_items') }} AS held
        ON held.match_id = boards.match_id
        AND held.puuid = boards.puuid
        AND held.category = '{{ category }}'
WHERE boards.{{ columns.count }}_held IN (0, 1)
{%- endif %}
    {%- if columns.lobby_gift_after is defined %}
    AND boards.match_id NOT IN (SELECT match_id FROM {{ category }}_gift_lobbies)
    {%- endif %}
{{ 'UNION ALL' if not loop.last }}
{% endfor %}
