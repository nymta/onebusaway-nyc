# /opt/oba/env-local.sh  --  ds-oba-dispatcher  (i-0dcf1fc4e88c347ff)
#
# The dispatcher-actions instance (archive prefix v7-dispatcher-actions): ds-oba-filtered's input and settings
# (BusTech's ~28 s filtered queue, no deadband), with the predictions engine's dispatcher adjustments switched on.
# The host was cloned from oba-nyc-cancel (retired 2026-12-22) for its Mongo history, production's link times. The
# control was that instance's archive, v6-cancel, up to 2026-12-22 16:00 UTC; since then it is v3-filtered.
export OBA_DEADBAND_ENABLED=false
export OBA_RMQ_STREAM_NAME=nyct.bustech.gps-filtered
export OBA_ARCHIVER_S3_PREFIX=v7-dispatcher-actions
export OBA_INF_ARCHIVER_S3_PREFIX=oba-ec2-inference/v7-dispatcher-actions
# Off: this is v3's input through the same inference code, and v3 archives it.
export OBA_INF_ARCHIVER_ENABLED=0

# Exactly one instance runs the filtered-GPS publisher; two would publish every message twice (../INSTANCES.md).
export OBA_CSPUB_ENABLED=0

# Dispatcher adjustments: live Bus Trek and Yard Trek snapshots, the dwell clear on, and a pre-start Bus Trek
# Open Trip/Run cancelled at the scheduled start when Yard Trek also shows the block open. Everything else is the
# engine's defaults (Bus Trek Dark To 100 m with a 5 min wait, Dark To from Depot and Yard Trek open blocks muted,
# cancels after 5 min). The timepoint table is the bundle's TimePoints.obj (the newest, if $BUNDLE holds several);
# without one the engine logs that skip ranges will not resolve.
# The read role goes in under two names: adjustments.roleArn is the one the engine reads now, and
# adjustments.yardtrek.roleArn the one engine builds from before the settings were consolidated read. Those older
# builds also need the dwellClear and corroboratedWaitMinutes flags, which are now the engine's behaviour. A current
# build logs yardtrek.roleArn and corroboratedWaitMinutes as unknown at start and ignores them; drop the three once no
# instance runs an older build.
OBA_TIMEPOINTS=$(find "${BUNDLE:-/data/oba-bundle}" -maxdepth 3 -name TimePoints.obj -exec ls -t {} + 2>/dev/null | head -1 || true)
export OBA_PREDICTIONS_EXTRA_OPTS="-Dadjustments.source=bustrek,yardtrek \
 -Dadjustments.roleArn=arn:aws:iam::032610139471:role/ds-bustrek-yardtrek-s3-read \
 -Dadjustments.yardtrek.roleArn=arn:aws:iam::032610139471:role/ds-bustrek-yardtrek-s3-read \
 -Dadjustments.timepointsFile=$OBA_TIMEPOINTS \
 -Dadjustments.skipSpansFile=/data/adjustments/skip-spans.csv \
 -Dadjustments.dwellClear=true \
 -Dadjustments.cancel.corroboratedWaitMinutes=0"

# The engine's decision lines ("adj ...") go to /data/adjustments/logs, synced to S3 hourly (dispatcher/README.md).
export OBA_PREDICTIONS_LOG4J=/opt/oba/log4j2-predictions-dispatcher.xml
