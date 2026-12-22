# /opt/oba/env-local.sh  --  ds-oba-main
#
# The long-running instance: our best current combination, deployed from ds/main by release tag (../RELEASES.md).
# Today that is fused GPS plus dispatcher actions. The prefixes never change,
# so D&A sees one continuous series.

# Input: fused GPS at full rate, with the deadband of ds-oba-fused-gps. Set explicitly so that a change to the
# defaults in run-inference.sh cannot change this instance.
export OBA_RMQ_STREAM_NAME=nyct.bus.fused-gps
export OBA_DEADBAND_ENABLED=true
export OBA_DEADBAND_MIN_METERS=10
export OBA_DEADBAND_MIN_INTERVAL_SEC=7
export OBA_DEADBAND_MAX_AGE_SEC=30

# Archives: predictions, inference and the published GTFS-RT feed, each under this instance's own prefix.
export OBA_ARCHIVER_S3_PREFIX=main
export OBA_INF_ARCHIVER_S3_PREFIX=oba-ec2-inference/main
export OBA_INF_ARCHIVER_ENABLED=1
export OBA_GTFSRT_ARCHIVER_ENABLED=1

# This instance runs the filtered-GPS publisher that feeds ds-oba-filtered and ds-oba-dispatcher. One instance only:
# two would publish every message twice (../README.md, "Moving the publisher").
export OBA_CSPUB_ENABLED=1

# Dispatcher actions: live Bus Trek and Yard Trek snapshots; the rules are the engine's defaults. The timepoint table
# is the bundle's TimePoints.obj (the newest, if there are several); without one, skip ranges do not resolve.
OBA_TIMEPOINTS=$(find "${BUNDLE:-/data/oba-bundle}" -maxdepth 3 -name TimePoints.obj -exec ls -t {} + 2>/dev/null | head -1 || true)
export OBA_PREDICTIONS_EXTRA_OPTS="-Dadjustments.source=bustrek,yardtrek \
 -Dadjustments.roleArn=arn:aws:iam::032610139471:role/ds-bustrek-yardtrek-s3-read \
 -Dadjustments.timepointsFile=$OBA_TIMEPOINTS \
 -Dadjustments.skipSpansFile=/data/adjustments/skip-spans.csv"

# The engine's decision lines go to /data/adjustments/logs, synced to S3 hourly.
export OBA_PREDICTIONS_LOG4J=/opt/oba/log4j2-predictions-dispatcher.xml
