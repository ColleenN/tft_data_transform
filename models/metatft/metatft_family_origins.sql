-- Which MetaTFT comps a comp family's boards were on at each stage. A family
-- starts from the stage 5 comps it matches (metatft_family_matches), each
-- weighted by its share of their boards, and is followed back through
-- metatft_comp_lineage. A family matching no stage 5 comp starts from its
-- best-ranked one instead, with via_match false, so its origins are a guess.
-- share is the family's share of boards on the comp; per family and stage the
-- shares add to 1.

{% set family_keys = 'channel, clustering_id, tft_set_number, patch, leveling_pattern, family' %}

WITH candidates AS (
    SELECT
        matches.channel, matches.clustering_id, matches.tft_set_number, matches.patch,
        matches.leveling_pattern, matches.family, matches.cluster, matches.is_match,
        comps.matchup_count
    FROM            {{ ref('metatft_family_matches') }} AS matches
        INNER JOIN  {{ ref('metatft_comps') }} AS comps USING (channel, clustering_id, stage, cluster)
    WHERE matches.stage = 5
    QUALIFY matches.is_match
        OR (matches.match_rank = 1 AND NOT LOGICAL_OR(matches.is_match) OVER (PARTITION BY {{ family_keys }}))
),

starts AS (
    SELECT
        {{ family_keys }}, cluster, is_match AS via_match,
        matchup_count / SUM(matchup_count) OVER (PARTITION BY {{ family_keys }}) AS share
    FROM candidates
)

SELECT {{ family_keys }}, 5 AS stage, cluster, share, via_match
FROM starts

UNION ALL

SELECT
    {% for key in family_keys.split(', ') %}starts.{{ key }}, {% endfor %}
    lineage.to_stage AS stage,
    lineage.to_cluster AS cluster,
    SUM(starts.share * lineage.probability) AS share,
    LOGICAL_AND(starts.via_match) AS via_match
FROM            starts
    INNER JOIN  {{ ref('metatft_comp_lineage') }} AS lineage
        ON lineage.channel = starts.channel
        AND lineage.clustering_id = starts.clustering_id
        AND lineage.direction = 'from'
        AND lineage.from_stage = 5
        AND lineage.from_cluster = starts.cluster
GROUP BY {% for key in family_keys.split(', ') %}starts.{{ key }}, {% endfor %}lineage.to_stage, lineage.to_cluster
