#!/usr/bin/env bash
# install.sh <instance-name> <s3-deploy-prefix>: give a quarantined clone of an OBA instance its own identity (run as
# root on the new instance, once). It starts nothing: the deploy that follows builds both repos and starts the chain.
# README.md has the steps and what the deploy prefix must hold.
set -euo pipefail
NAME="${1:?usage: install.sh <instance-name> <s3-deploy-prefix>}"; P="${2:?usage: install.sh <instance-name> <s3-deploy-prefix>}"
[ -f /opt/oba/CLONE-QUARANTINED ] || { echo "no /opt/oba/CLONE-QUARANTINED: is this the quarantined clone?" >&2; exit 1; }
if systemctl is-active -q oba-predictions || systemctl is-active -q oba-inference; then echo "oba units are running; refusing" >&2; exit 1; fi
D=/opt/oba/clone; mkdir -p $D
aws s3 cp "${P%/}/" $D/ --recursive --no-progress --only-show-errors
[ -s "$D/$NAME.sh" ] || { echo "$NAME.sh missing from the deploy prefix" >&2; exit 1; }
# the clone's own deploy.sh is its source's and may be older than the ref being deployed
[ -s $D/deploy.sh ] || { echo "deploy.sh missing from the deploy prefix" >&2; exit 1; }
grep -q '^export OBA_ARCHIVER_S3_PREFIX=.' "$D/$NAME.sh" || { echo "$NAME.sh sets no OBA_ARCHIVER_S3_PREFIX" >&2; exit 1; }
if grep -q '^export OBA_CSPUB_ENABLED=1' "$D/$NAME.sh"; then
  echo "$NAME.sh turns on the GPS publisher; launch with 0 and move it afterwards (../README.md)" >&2; exit 1
fi
DISPATCHER=0; if grep -q 'adjustments\.source=' "$D/$NAME.sh"; then DISPATCHER=1; fi
if [ $DISPATCHER = 1 ]; then
  # the engine resolves skip ranges with the bundle's TimePoints.obj (the env file finds it)
  [ -n "$(find /data/oba-bundle -maxdepth 3 -name TimePoints.obj -print -quit)" ] || { echo "no TimePoints.obj in /data/oba-bundle; refusing" >&2; exit 1; }
fi
# Leftovers of the source: its half-written hours would be uploaded into this instance's archives, and its decision
# logs and skip spans would be synced as this instance's. Moved aside, not deleted.
OLD=/data/clone-leftovers; mkdir -p $OLD
for d in predictions-archive inference-archive gtfsrt-archive adjustments; do
  if [ -e /data/$d ]; then mv -n /data/$d $OLD/$d; fi
done
for d in predictions-archive inference-archive gtfsrt-archive; do install -d -o oba -g oba /data/$d; done
install -o oba -g oba -m 644 "$D/$NAME.sh" /opt/oba/env-local.sh
install -m 755 $D/deploy.sh /opt/oba/deploy.sh
UNITS="oba-broker oba-inference oba-predictions oba-gtfsrt oba-predictions-archiver oba-weights oba-monitor.timer"
if [ $DISPATCHER = 1 ]; then
  install -d -o oba -g oba /data/adjustments /data/adjustments/logs
  install -m 644 $D/log4j2-predictions-dispatcher.xml /opt/oba/log4j2-predictions-dispatcher.xml
  install -m 755 $D/adjustments-sync.sh /opt/oba/adjustments-sync.sh
  install -m 644 $D/oba-adjustments-sync.service $D/oba-adjustments-sync.timer /etc/systemd/system/
  UNITS="$UNITS oba-adjustments-sync.timer"
fi
# Units a source may have that belong to one instance only. deploy.sh turns on the archivers and the publisher from
# the switches in env-local.sh.
for u in oba-gtfsrt-archiver oba-inference-archiver oba-cs-gps-publisher oba-shadow-predictions oba-shadow-archiver oba-shadow-sync.timer oba-shadow-sync oba-bustrek-live-archiver oba-yardtrek-live-archiver; do
  systemctl disable --now $u 2>/dev/null || true
done
systemctl daemon-reload
for u in $UNITS; do systemctl enable -q $u 2>/dev/null || echo "not installed here, skipped: $u"; done
mv /opt/oba/CLONE-QUARANTINED /opt/oba/CLONE-INSTALLED
echo "$NAME installed: $(grep -c '^export' /opt/oba/env-local.sh) exports. Next: /opt/oba/deploy.sh deploy <main-ref> <predictions-ref>"
