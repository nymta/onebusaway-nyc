#!/usr/bin/env bash
# The shadow predictions webapp: the arm's run-predictions.sh with its own ports, Mongo database, Maven repository,
# log config and bundle copy, plus the dispatcher-actions flags. Why each is separate: README.md.
# The read role goes in under two names: adjustments.roleArn is the one the engine reads now; adjustments.yardtrek.roleArn
# and corroboratedWaitMinutes are for engine builds from before the settings were consolidated, which also needed
# dwellClear=true (now the default). A current build logs those two as unknown at start and ignores them; drop all
# three once the shadow runs a current build.
set -euo pipefail
source /opt/oba/env-common.sh
S=/data/shadow
export MAVEN_OPTS="-Xmx8g"
# the bundle's timepoint table (the newest, if the copy holds several bundles)
TP=$(find "$S/bundle" -maxdepth 3 -name TimePoints.obj -exec ls -t {} + 2>/dev/null | head -1 || true)
[ -n "$TP" ] || { echo "no TimePoints.obj in $S/bundle" >&2; exit 1; }
cd "$S/onebusaway-nyc-predictions/onebusaway-nyc-predictions-webapp"
exec mvn -B -o -Dmaven.repo.local="$S/m2" -DskipTests -Dlicense.skip=true \
  -Dbundle.location="$S/bundle" -Dbundle.mode.standalone=true -Dtdm.host= \
  -Dmongohost=localhost -Dmongoport=27017 -Dmongouser= -Dmongopwd= \
  -Dmongodbname=onebusaway-nyc-predictions-shadow \
  -DCloudWatchKey=- -DCloudWatchSecret=- \
  -Dlog4j.configurationFile="$S/log4j2-shadow.xml" \
  -Dorg.onebusaway.nyc.tdm.bundle.batchmode=true \
  -Doba.config.predictions.PredictionLevel=NEXT_TRIP \
  -Djetty.http.port=8092 \
  -Dpredictions.gtfsQueuePort=5578 -Dpredictions.latticeQueuePort=5579 -Dpredictions.debugQueuePort=5580 \
  -Dadjustments.source=bustrek,yardtrek \
  -Dadjustments.roleArn=arn:aws:iam::032610139471:role/ds-bustrek-yardtrek-s3-read \
  -Dadjustments.yardtrek.roleArn=arn:aws:iam::032610139471:role/ds-bustrek-yardtrek-s3-read \
  -Dadjustments.timepointsFile="$TP" \
  -Dadjustments.skipSpansFile="$S/spans/skip-spans.csv" \
  -Dadjustments.dwellClear=true \
  -Dadjustments.cancel.corroboratedWaitMinutes=0 \
  "$JETTY"
