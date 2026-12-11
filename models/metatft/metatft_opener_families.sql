-- Groups MetaTFT's early comps (by default the stage 2 openers) into families
-- named after the carry that holds their items. Most openers are a carry, a
-- tank, and units that turn on their traits, and the carry is what matters,
-- so a comp's family is its top item-holding carry, however many items its
-- tanks hold. Items per board counts every item MetaTFT lists on the unit
-- (components included) over the comp's matchups.
--
-- Tanks and hero-augment units, which are the tank forms of their champions,
-- only name the family when no carry holds at least
-- var('metatft_opener_min_carry_items') items per board. Close calls, carries
-- within var('metatft_opener_carry_tie') of the top carry, are settled by the
-- comp's other holders: the candidate whose clear-cut comps in the same
-- clustering and stage share the most of them wins, and with none shared, the
-- top carry. Comps with no item data are left out.

{% set comp_keys = ['channel', 'clustering_id', 'stage', 'cluster'] %}
{% set keys = comp_keys | join(', ') %}
{% set stages = var('metatft_opener_stages', [2]) %}
{% set min_carry_items = var('metatft_opener_min_carry_items', 0.05) %}

WITH unit_roles AS (
    SELECT
        set_num,
        UPPER(api_name) AS character_id,
        APPROX_TOP_COUNT(role, 1)[OFFSET(0)].value LIKE '%Tank%' AS is_tank_role
    FROM {{ ref('set_units') }}
    WHERE role IS NOT NULL
    GROUP BY set_num, UPPER(api_name)
),

hero_units AS (
    SELECT DISTINCT set_num, UPPER(api_name) AS character_id
    FROM {{ ref('set_hero_augment_units') }}
),

unit_items AS (
    SELECT
        {% for key in comp_keys %}items.{{ key }}, {% endfor %}
        comps.set_number,
        COALESCE(aliases.character_id, items.character_id) AS character_id,
        SUM(items.matchup_count) / ANY_VALUE(comps.matchup_count) AS items_per_board
    FROM            {{ ref('metatft_comp_unit_items') }} AS items
        INNER JOIN  {{ ref('metatft_comps') }} AS comps USING ({{ keys }})
        LEFT JOIN   {{ ref('seed_unit_aliases') }} AS aliases
            ON aliases.set_num = comps.set_number
            AND aliases.match_character_id = items.character_id
    WHERE comps.matchup_count > 0
        AND items.stage IN ({{ stages | join(', ') }})
    GROUP BY {% for key in comp_keys %}items.{{ key }}, {% endfor %}
        comps.set_number, COALESCE(aliases.character_id, items.character_id)
),

acting AS (
    SELECT
        unit_items.*,
        IFNULL(unit_roles.is_tank_role, FALSE) OR hero_units.character_id IS NOT NULL AS acts_as_tank
    FROM            unit_items
        LEFT JOIN   unit_roles
            ON unit_roles.set_num = unit_items.set_number
            AND unit_roles.character_id = unit_items.character_id
        LEFT JOIN   hero_units
            ON hero_units.set_num = unit_items.set_number
            AND hero_units.character_id = unit_items.character_id
    WHERE unit_items.items_per_board >= {{ min_carry_items }}
),

leads AS (
    SELECT
        {{ keys }},
        ARRAY_AGG(IF(acts_as_tank, NULL, character_id) IGNORE NULLS ORDER BY items_per_board DESC, character_id LIMIT 1)[SAFE_OFFSET(0)] AS carry_character_id,
        MAX(IF(acts_as_tank, NULL, items_per_board)) AS carry_items_per_board,
        ARRAY_AGG(IF(acts_as_tank, character_id, NULL) IGNORE NULLS ORDER BY items_per_board DESC, character_id LIMIT 1)[SAFE_OFFSET(0)] AS tank_character_id,
        MAX(IF(acts_as_tank, items_per_board, NULL)) AS tank_items_per_board
    FROM acting
    GROUP BY {{ keys }}
),

candidates AS (
    SELECT acting.*
    FROM            acting
        INNER JOIN  leads USING ({{ keys }})
    WHERE IF(
        leads.carry_character_id IS NULL,
        acting.character_id = leads.tank_character_id,
        NOT acting.acts_as_tank
            AND acting.items_per_board >= {{ var('metatft_opener_carry_tie', 0.8) }} * leads.carry_items_per_board
    )
),

candidate_counts AS (
    SELECT {{ keys }}, COUNT(*) AS num_candidates
    FROM candidates
    GROUP BY {{ keys }}
),

clear_pairs AS (
    SELECT
        candidates.channel, candidates.clustering_id, candidates.stage,
        candidates.character_id AS family_character_id,
        others.character_id AS partner_character_id,
        COUNT(*) AS num_comps
    FROM            candidates
        INNER JOIN  candidate_counts USING ({{ keys }})
        INNER JOIN  acting AS others USING ({{ keys }})
    WHERE candidate_counts.num_candidates = 1
        AND others.character_id != candidates.character_id
    GROUP BY candidates.channel, candidates.clustering_id, candidates.stage,
        candidates.character_id, others.character_id
),

scored AS (
    SELECT
        {% for key in comp_keys %}candidates.{{ key }}, {% endfor %}
        candidates.set_number,
        candidates.character_id,
        candidates.acts_as_tank,
        candidates.items_per_board,
        ANY_VALUE(candidate_counts.num_candidates) AS num_candidates,
        IFNULL(SUM(clear_pairs.num_comps), 0) AS shared_partners
    FROM            candidates
        INNER JOIN  candidate_counts USING ({{ keys }})
        LEFT JOIN   acting AS others
            ON {% for key in comp_keys %}others.{{ key }} = candidates.{{ key }} AND {% endfor %}
            others.character_id != candidates.character_id
        LEFT JOIN   clear_pairs
            ON clear_pairs.channel = candidates.channel
            AND clear_pairs.clustering_id = candidates.clustering_id
            AND clear_pairs.stage = candidates.stage
            AND clear_pairs.family_character_id = candidates.character_id
            AND clear_pairs.partner_character_id = others.character_id
    GROUP BY {% for key in comp_keys %}candidates.{{ key }}, {% endfor %}
        candidates.set_number, candidates.character_id, candidates.acts_as_tank, candidates.items_per_board
),

picked AS (
    SELECT
        scored.*,
        ARRAY_AGG(character_id) OVER (
            PARTITION BY {{ keys }}
            ORDER BY acts_as_tank, items_per_board DESC, character_id
            ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
        ) AS candidate_character_ids
    FROM scored
    QUALIFY ROW_NUMBER() OVER (
        PARTITION BY {{ keys }}
        ORDER BY shared_partners DESC, acts_as_tank, items_per_board DESC, character_id
    ) = 1
)

SELECT
    {% for key in comp_keys %}picked.{{ key }}, {% endfor %}
    picked.set_number,
    picked.character_id AS family_character_id,
    IF(picked.acts_as_tank, 'tank', 'carry') AS family_role,
    CASE
        WHEN picked.num_candidates = 1 THEN 'clear'
        WHEN picked.shared_partners > 0 THEN 'tiebreak'
        ELSE 'top_holder'
    END AS assignment,
    picked.candidate_character_ids,
    leads.carry_character_id,
    leads.carry_items_per_board,
    leads.tank_character_id,
    leads.tank_items_per_board
FROM            picked
    INNER JOIN  leads USING ({{ keys }})
