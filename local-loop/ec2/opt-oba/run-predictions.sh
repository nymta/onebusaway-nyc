#!/usr/bin/env bash
set -euo pipefail
source /opt/oba/env-common.sh
export MAVEN_OPTS="-Xmx10g"
cd "$PRED/onebusaway-nyc-predictions-webapp"
# OBA_PREDICTIONS_EXTRA_OPTS adds per-instance -D flags, e.g. the dispatcher-actions engine's adjustments.* settings.
BUNDLE_OPTS=$(bundle_opts predictions)
exec mvn -B -DskipTests -Dlicense.skip=true \
  $BUNDLE_OPTS \
  -Dmongohost=localhost -Dmongoport=27017 -Dmongouser= -Dmongopwd= \
  -DCloudWatchKey="$(gp /oba/uts/s3/accessKey)" \
  -DCloudWatchSecret="$(gp /oba/uts/s3/secretKey)" \
  -Dlog4j.configurationFile="${OBA_PREDICTIONS_LOG4J:-/opt/oba/log4j2-predictions.xml}" \
  -Djetty.http.port=8082 \
  ${OBA_PREDICTIONS_EXTRA_OPTS:-} \
  "$JETTY"
