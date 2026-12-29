#!/usr/bin/env bash
# Read the prediction weights from SSM (S/H/R) and POST them to /api/weight, retrying until predictions is up.
# Until this succeeds the engine predicts from the schedule alone (100/0/0), so it waits long enough for the first
# start of a new instance, whose disks are slow, and fails (the unit shows as failed and monitor.sh counts it as a
# service down) instead of reporting success.
source /opt/oba/env-common.sh
if [ -n "${OBA_TDM_HOST:-}" ]; then echo "skipped: weights are read from the TDM at $OBA_TDM_HOST"; exit 0; fi
W=$(gp /oba/predictions/weights)
if ! [[ "$W" =~ ^[0-9]+/[0-9]+/[0-9]+$ ]]; then echo "ERROR: no usable /oba/predictions/weights in SSM (got '$W')"; exit 1; fi
IFS=/ read -r S H R <<< "$W"
echo "target weights SCHEDULE=$S HISTORICAL=$H RECENT=$R"
for i in $(seq 1 "${WEIGHTS_TRIES:-720}"); do
  out=$(curl -s -m 20 -w ' http=%{http_code}' -X POST "http://localhost:8082/api/weight?SCHEDULE=$S&HISTORICAL=$H&RECENT=$R")
  case "$out" in
    *'"success":true'*http=200) echo "applied: $out"; exit 0 ;;
    *'"success":false'*) echo "ERROR: weights rejected: $out"; exit 1 ;;
  esac
  sleep "${WEIGHTS_SLEEP:-5}"
done
echo "ERROR: weights not applied, predictions are schedule only (last reply: $out)"; exit 1
