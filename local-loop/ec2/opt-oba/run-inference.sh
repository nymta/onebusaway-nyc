#!/usr/bin/env bash
set -euo pipefail
source /opt/oba/env-common.sh
export MAVEN_OPTS="-Xmx30g ${OBA_INFERENCE_JVM_OPTS:-}"
cd "$MAIN/onebusaway-nyc-vehicle-tracking-webapp"
# If OBA_TDM_HOST is set, crew assignments and configuration are read from the TDM. Values set with setLocalOverride in
# data-sources.xml override the TDM configuration.
# Pull-outs also require the TDM, because it provides their enabled flag (tdm.vehiclePipoServiceEnabled).
if [ -n "${OBA_TDM_HOST:-}" ]; then
  CREW_CLASS=org.onebusaway.nyc.transit_data_federation.impl.tdm.OperatorAssignmentServiceImpl
  PIPO_CLASS=VehiclePulloutServiceImpl
else
  CREW_CLASS=org.onebusaway.nyc.vehicle_tracking.impl.crew.S3UtsOperatorAssignmentServiceImpl
  PIPO_CLASS=DummyVehiclePulloutService
fi
BUNDLE_OPTS=$(bundle_opts inference)
exec mvn -B -P local-ie-testing -DskipTests -Dlicense.skip=true \
  -Die.listener=RabbitMqInputQueueListenerTask \
  -Die.output.queue=OutputQueueSenderServiceImpl \
  -DtimePredictions.status=ENABLED \
  $BUNDLE_OPTS -Dtdm.port=80 -Dtdm.url=/api/ \
  -Djetty.http.port=8081 \
  -Doba.deadband.enabled="${OBA_DEADBAND_ENABLED:-true}" -Doba.deadband.minMeters="${OBA_DEADBAND_MIN_METERS:-10}" -Doba.deadband.minIntervalSec="${OBA_DEADBAND_MIN_INTERVAL_SEC:-7}" -Doba.deadband.maxAgeSec="${OBA_DEADBAND_MAX_AGE_SEC:-30}" \
  -Doba.shed.maxAgeSec=50 \
  -Doba.rmq.addresses="$(gp /oba/rabbitmq/addresses)" \
  -Doba.rmq.username="$(gp /oba/rabbitmq/username)" \
  -Doba.rmq.password="$(gp /oba/rabbitmq/password)" \
  -Doba.rmq.streamName="${OBA_RMQ_STREAM_NAME:-$(gp /oba/rabbitmq/streamName)}" \
  -Doba.rmq.virtualHost="$(gp /oba/rabbitmq/virtualHost)" \
  -Doba.rmq.ssl="$(gp /oba/rabbitmq/ssl)" \
  -Doba.rmq.offset="$(gp /oba/rabbitmq/offset)" \
  -Doba.rmq.prefetch="$(gp /oba/rabbitmq/prefetch)" \
  -Doba.crew.service.class="$CREW_CLASS" \
  -Doba.crew.s3.accessKey="$(gp /oba/uts/s3/accessKey)" \
  -Doba.crew.s3.secretKey="$(gp /oba/uts/s3/secretKey)" \
  -Dvehicle.pipo.service="$PIPO_CLASS" \
  -DYardTrek.pipoAccessKey="$(gp /oba/uts/s3/accessKey)" \
  -DYardTrek.pipoSecretKey="$(gp /oba/uts/s3/secretKey)" \
  "$JETTY"
