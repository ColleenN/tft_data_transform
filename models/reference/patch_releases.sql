-- A build starts a new lettered release (19.1b, 19.1c) when the loader found
-- it changed the game data without starting a new patch (capture_changes), or
-- when seed_patch_labels lists it for a build that has no change record.
-- Letters count up from b within each set, channel and patch, in revision order.

WITH changed AS (
    SELECT snapshots.set_number AS set_num, changes.channel, changes.patch, changes.revision AS from_revision
    FROM            {{ source('tft_reference', 'capture_changes') }} AS changes
        INNER JOIN  {{ ref('reference_snapshots') }} AS snapshots
            ON snapshots.channel = changes.channel
            AND snapshots.revision = changes.revision
    GROUP BY 1, 2, 3, 4
    HAVING LOGICAL_OR(changes.data_changed AND NOT changes.new_patch)
),

releases AS (
    SELECT set_num, channel, patch, from_revision FROM changed
    UNION DISTINCT
    SELECT set_num, channel, patch, from_revision FROM {{ ref('seed_patch_labels') }}
)

SELECT
    set_num,
    channel,
    patch,
    from_revision,
    CONCAT(
        patch,
        CODE_POINTS_TO_STRING([97 + ROW_NUMBER() OVER (PARTITION BY set_num, channel, patch ORDER BY from_revision)])
    ) AS patch_label
FROM releases
