-- How often each unit is on a comp's boards: its matchups at every star level
-- over the comp's matchups. MetaTFT counts a unit once per copy fielded, so a
-- unit some boards field twice can pass 1; it's capped there. character_id is
-- resolved through seed_unit_aliases, like unpacked_units', so it joins
-- against the match records' units.

SELECT
    units.channel, units.clustering_id, units.stage, units.cluster,
    COALESCE(aliases.character_id, units.character_id) AS character_id,
    LEAST(1, SUM(units.matchup_count) / ANY_VALUE(comps.matchup_count)) AS board_share
FROM            {{ ref('metatft_comp_units') }} AS units
    INNER JOIN  {{ ref('metatft_comps') }} AS comps USING (channel, clustering_id, stage, cluster)
    LEFT JOIN   {{ ref('seed_unit_aliases') }} AS aliases
        ON aliases.set_num = comps.set_number
        AND aliases.match_character_id = units.character_id
WHERE comps.matchup_count > 0
GROUP BY units.channel, units.clustering_id, units.stage, units.cluster,
    COALESCE(aliases.character_id, units.character_id)
