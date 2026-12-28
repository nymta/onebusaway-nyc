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

# Dispatcher actions: live Bus Trek and Yard Trek snapshots; the rules are the engine's defaults. The engine reads the
# timepoint table from the bundle; without one, Dark To and Short Sign hide nothing.
export OBA_PREDICTIONS_EXTRA_OPTS="-Dadjustments.source=bustrek,yardtrek \
 -Dadjustments.roleArn=arn:aws:iam::032610139471:role/ds-bustrek-yardtrek-s3-read"

# The engine's decision lines ("adj ...") go to /data/adjustments/logs, synced to S3 hourly (dispatcher/README.md).
export OBA_PREDICTIONS_LOG4J=/opt/oba/log4j2-predictions-dispatcher.xml
