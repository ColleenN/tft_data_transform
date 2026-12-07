-- Where a comp's boards went (direction to) or came from (from) any number of
-- stages away, by chaining metatft_comp_transitions one stage at a time.
-- MetaTFT only links neighbouring stages, so each step is assumed to depend
-- only on the comp a board is on now, not on how it got there; comps that
-- several paths run through mix those paths' histories.
--
-- to: probability is the share of from_cluster's boards that are on
-- to_cluster at to_stage. Boards that drop out (linked_cluster -1) end there:
-- a -1 row's to_stage is the stage they didn't reach. So for a from comp and
-- a later stage, the probabilities of that stage's comps plus every -1 row up
-- to it add to 1. final_place_avg is the average placement of the boards on
-- the last step (MetaTFT's transition stats), so it doesn't depend on the
-- earlier ones.
--
-- from: probability is the share of from_cluster's boards that were on
-- to_cluster at to_stage. Boards MetaTFT couldn't place in the previous
-- stage (-1) are left out and the rest rescaled. final_place_avg is only
-- kept for one step: further back, the last step's placement belongs to
-- another comp's boards.

{% set comp_keys = 'channel, clustering_id, direction' %}

WITH steps AS (
    SELECT
        channel, clustering_id, direction, stage, cluster, linked_stage, linked_cluster,
        matchup_count / SUM(matchup_count) OVER (
            PARTITION BY channel, clustering_id, direction, stage, cluster
        ) AS share,
        final_place_avg
    FROM {{ ref('metatft_comp_transitions') }}
    WHERE matchup_count > 0
        AND (direction = 'to' OR linked_cluster != '-1')
),

hop_1 AS (
    SELECT
        {{ comp_keys }},
        stage AS from_stage, cluster AS from_cluster,
        linked_stage AS to_stage, linked_cluster AS to_cluster,
        1 AS hops,
        share AS probability,
        final_place_avg
    FROM steps
){% for hop in range(2, var('metatft_lineage_max_hops', 3) + 1) %},

hop_{{ hop }} AS (
    SELECT
        previous.channel, previous.clustering_id, previous.direction,
        previous.from_stage, previous.from_cluster,
        steps.linked_stage AS to_stage, steps.linked_cluster AS to_cluster,
        {{ hop }} AS hops,
        SUM(previous.probability * steps.share) AS probability,
        IF(
            previous.direction = 'to',
            SAFE_DIVIDE(
                SUM(previous.probability * steps.share * steps.final_place_avg),
                SUM(IF(steps.final_place_avg IS NULL, 0, previous.probability * steps.share))
            ),
            NULL
        ) AS final_place_avg
    FROM            hop_{{ hop - 1 }} AS previous
        INNER JOIN  steps
            ON steps.channel = previous.channel
            AND steps.clustering_id = previous.clustering_id
            AND steps.direction = previous.direction
            AND steps.stage = previous.to_stage
            AND steps.cluster = previous.to_cluster
    WHERE previous.to_cluster != '-1'
    GROUP BY previous.channel, previous.clustering_id, previous.direction,
        previous.from_stage, previous.from_cluster, steps.linked_stage, steps.linked_cluster
){% endfor %}

{% for hop in range(1, var('metatft_lineage_max_hops', 3) + 1) %}
SELECT * FROM hop_{{ hop }}
{{ 'UNION ALL' if not loop.last }}
{% endfor %}
