#!/usr/bin/env bash
set -euo pipefail
source /opt/oba/env-common.sh
export MAVEN_OPTS="-Xmx30g"
cd "$MAIN/onebusaway-nyc-vehicle-tracking-webapp"
exec mvn -B -P local-ie-testing -DskipTests -Dlicense.skip=true \
  -Die.listener=RabbitMqInputQueueListenerTask \
  -Die.output.queue=OutputQueueSenderServiceImpl \
  -DtimePredictions.status=ENABLED \
  -Dorg.onebusaway.nyc.tdm.bundle.batchmode=true \
  -Dbundle.location="$BUNDLE" \
  -Djetty.http.port=8081 \
  -Doba.deadband.enabled="${OBA_DEADBAND_ENABLED:-true}" -Doba.deadband.minMeters="${OBA_DEADBAND_MIN_METERS:-10}" -Doba.deadband.minIntervalSec="${OBA_DEADBAND_MIN_INTERVAL_SEC:-7}" -Doba.deadband.maxAgeSec="${OBA_DEADBAND_MAX_AGE_SEC:-30}" \
  -Doba.shed.maxAgeSec=50 \
  -Doba.terminalZoneLayover.enabled="${OBA_TERMINAL_ZONE_LAYOVER:-false}" -Doba.terminalZoneLayover.meters="${OBA_TERMINAL_ZONE_METERS:-250}" -Doba.terminalZoneLayover.stoppedSec="${OBA_TERMINAL_ZONE_STOPPED_SEC:-60}" \
  -Doba.rmq.addresses="$(gp /oba/rabbitmq/addresses)" \
  -Doba.rmq.username="$(gp /oba/rabbitmq/username)" \
  -Doba.rmq.password="$(gp /oba/rabbitmq/password)" \
  -Doba.rmq.streamName="${OBA_RMQ_STREAM_NAME:-$(gp /oba/rabbitmq/streamName)}" \
  -Doba.rmq.virtualHost="$(gp /oba/rabbitmq/virtualHost)" \
  -Doba.rmq.ssl="$(gp /oba/rabbitmq/ssl)" \
  -Doba.rmq.offset="$(gp /oba/rabbitmq/offset)" \
  -Doba.rmq.prefetch="$(gp /oba/rabbitmq/prefetch)" \
  -Doba.crew.service.class=org.onebusaway.nyc.vehicle_tracking.impl.crew.S3UtsOperatorAssignmentServiceImpl \
  -Doba.crew.s3.accessKey="$(gp /oba/uts/s3/accessKey)" \
  -Doba.crew.s3.secretKey="$(gp /oba/uts/s3/secretKey)" \
  "$JETTY"
