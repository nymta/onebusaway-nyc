#!/usr/bin/env bash
# Invoked by the GitHub Action via SSM (runs as root). Modes: deploy | set-weights.
set -uo pipefail
export AWS_DEFAULT_REGION=us-east-1
JH=/usr/lib/jvm/java-11-amazon-corretto
ACTION="${1:-deploy}"
run_oba(){ runuser -u oba -- bash -lc "$1"; }

case "$ACTION" in
  set-weights)
    S="${2:?}"; H="${3:?}"; R="${4:?}"
    if [ "$((S+H+R))" -ne 100 ]; then echo "ERROR weights must sum to 100 (got $S/$H/$R)"; exit 1; fi
    aws ssm put-parameter --name /oba/predictions/weights --type String --overwrite --value "$S/$H/$R" >/dev/null
    code=$(curl -s -o /tmp/wt.out -w '%{http_code}' -X POST "http://localhost:8082/api/weight?SCHEDULE=$S&HISTORICAL=$H&RECENT=$R" || echo 000)
    echo "set-weights $S/$H/$R -> http $code: $(cat /tmp/wt.out 2>/dev/null)"
    [ "$code" = "200" ]
    ;;
  deploy)
    # Both refs are required: instances run different refs, so any default would switch some of them.
    # A ref is a tag, a branch on origin, or a commit. INSTANCES.md says which each instance runs.
    REF="${2:?usage: deploy.sh deploy <main-ref> <predictions-ref>}"
    PRED_REF="${3:?usage: deploy.sh deploy <main-ref> <predictions-ref>}"
    # Per-host switches and prefixes, read in a subshell so nothing leaks into this script.
    host_var(){ [ -f /opt/oba/env-local.sh ] && ( set +u; . /opt/oba/env-local.sh >/dev/null 2>&1; eval "printf %s \"\${$1:-}\"" ) || true; }
    CSPUB=$(host_var OBA_CSPUB_ENABLED); CSPUB=${CSPUB:-0}
    # These two: 1 = enable, 0 = disable, unset = leave the unit as it is. Units enabled by hand before the
    # switches existed must not be turned off by a deploy.
    INFARCH=$(host_var OBA_INF_ARCHIVER_ENABLED)
    RTARCH=$(host_var OBA_GTFSRT_ARCHIVER_ENABLED)
    if [ -z "$INFARCH" ] && systemctl is-enabled -q oba-inference-archiver.service 2>/dev/null; then INFARCH=1; fi
    if [ -z "$RTARCH" ] && systemctl is-enabled -q oba-gtfsrt-archiver.service 2>/dev/null; then RTARCH=1; fi
    # Hour keys carry no host name, so an archiver without its own prefix overwrites another instance's hours.
    if [ "$INFARCH" = "1" ] && [ -z "$(host_var OBA_INF_ARCHIVER_S3_PREFIX)" ]; then
      echo "ERROR: the inference archiver is on but OBA_INF_ARCHIVER_S3_PREFIX is not set in /opt/oba/env-local.sh -- nothing deployed"; exit 1
    fi
    echo "== check out (main ref=$REF, predictions ref=$PRED_REF) =="
    # Resolve to a commit and check that out detached: works for tags, and for a branch whose history was
    # rewritten. Abort on any failure -- carrying on would rebuild whatever tree the host happened to have.
    checkout_ref(){
      run_oba "cd '$1' && export GIT_SSH_COMMAND='ssh -F ~/.ssh/config' && git fetch -q --all --tags --force || exit 1
        for r in 'refs/tags/$2' 'refs/remotes/origin/$2' '$2'; do c=\$(git rev-parse -q --verify \"\$r^{commit}\") && break; done
        [ -n \"\$c\" ] && git checkout -q --detach \"\$c\" && echo '$3' @ \$(git rev-parse --short HEAD) '($2)'"
    }
    checkout_ref /opt/oba/onebusaway-nyc "$REF" main \
      || { echo "ERROR: main repo could not check out '$REF' -- aborting before rebuild"; exit 1; }
    checkout_ref /opt/oba/onebusaway-nyc-predictions "$PRED_REF" pred \
      || { echo "ERROR: predictions repo could not check out '$PRED_REF' -- aborting before rebuild"; exit 1; }
    echo "== rebuild (broker + 2 webapps) =="
    # -am: build the broker + both webapps plus whatever each actually depends on
    run_oba "export JAVA_HOME=$JH PATH=$JH/bin:\$PATH MAVEN_OPTS=-Xmx4g; cd /opt/oba/onebusaway-nyc && mvn -B -q -pl onebusaway-nyc-queue-broker,onebusaway-nyc-vehicle-tracking-webapp,onebusaway-nyc-gtfsrt-webapp -am -DskipTests -Dlicense.skip=true install" \
      || { echo "ERROR: main repo build failed -- nothing installed or restarted"; exit 1; }
    # -am: build the webapp plus whatever it actually depends on
    run_oba "export JAVA_HOME=$JH PATH=$JH/bin:\$PATH MAVEN_OPTS=-Xmx4g; cd /opt/oba/onebusaway-nyc-predictions && mvn -B -q -pl onebusaway-nyc-predictions-webapp -am -DskipTests -Dlicense.skip=true install" \
      || { echo "ERROR: predictions repo build failed -- nothing installed or restarted"; exit 1; }
    echo "== install host scripts =="
    SRC=/opt/oba/onebusaway-nyc/local-loop/ec2
    for f in env-common.sh run-broker.sh run-inference.sh run-predictions.sh run-gtfsrt.sh deploy.sh monitor.sh set-weights.sh; do
      install -m 755 "$SRC/opt-oba/$f" "/opt/oba/$f"
    done
    install -m 644 "$SRC/opt-oba/log4j2-predictions.xml" /opt/oba/log4j2-predictions.xml
    echo "== install predictions archiver =="
    install -m 755 "$SRC/opt-oba/predictions-archiver.py" /opt/oba/predictions-archiver.py
    install -m 755 "$SRC/opt-oba/run-predictions-archiver.sh" /opt/oba/run-predictions-archiver.sh
    install -m 644 "$SRC/systemd/oba-predictions-archiver.service" /etc/systemd/system/oba-predictions-archiver.service
    echo "== predictions archiver host prereqs =="
    mkdir -p /data/predictions-archive
    chown oba:oba /data/predictions-archive
    if ! runuser -u oba -- python3 -m pip --version >/dev/null 2>&1; then
      dnf install -y python3-pip
    fi
    runuser -u oba -- python3 -m pip install --user -q pyzmq gtfs-realtime-bindings protobuf 2>/dev/null || \
      python3 -m pip install -q pyzmq gtfs-realtime-bindings protobuf
    echo "== install inference and GTFS-RT archivers =="
    for a in inference gtfsrt; do
      install -m 755 "$SRC/opt-oba/$a-archiver.py" "/opt/oba/$a-archiver.py"
      install -m 755 "$SRC/opt-oba/run-$a-archiver.sh" "/opt/oba/run-$a-archiver.sh"
      install -m 644 "$SRC/systemd/oba-$a-archiver.service" "/etc/systemd/system/oba-$a-archiver.service"
      mkdir -p "/data/$a-archive"; chown oba:oba "/data/$a-archive"
    done
    echo "== install CS filtered-AVL publisher =="
    install -m 755 "$SRC/opt-oba/cs-gps-publisher.py" /opt/oba/cs-gps-publisher.py
    install -m 755 "$SRC/opt-oba/run-cs-gps-publisher.sh" /opt/oba/run-cs-gps-publisher.sh
    install -m 644 "$SRC/systemd/oba-cs-gps-publisher.service" /etc/systemd/system/oba-cs-gps-publisher.service
    runuser -u oba -- python3 -m pip install --user -q pyzmq pika 2>/dev/null || python3 -m pip install -q pyzmq pika
    systemctl daemon-reload
    systemctl enable oba-predictions-archiver.service
    # The source ZMQ queue only answers allowlisted Elastic IPs, and two publishers would publish every
    # message twice, so exactly one instance sets OBA_CSPUB_ENABLED=1.
    EXTRA=""
    toggle(){ # <switch value> <unit>
      if [ "$1" = "1" ]; then systemctl enable "$2.service"; EXTRA="$EXTRA $2"
      elif [ "$1" = "0" ]; then systemctl disable --now "$2.service" 2>/dev/null || true; fi
    }
    toggle "$CSPUB" oba-cs-gps-publisher
    toggle "$INFARCH" oba-inference-archiver
    toggle "$RTARCH" oba-gtfsrt-archiver
    echo "== restart services =="
    systemctl restart oba-broker oba-inference oba-predictions oba-gtfsrt oba-predictions-archiver $EXTRA
    sleep 20
    echo "== status =="; systemctl is-active oba-broker oba-inference oba-predictions oba-gtfsrt oba-predictions-archiver $EXTRA || true
    echo "== smoke (best-effort; apps may still be warming) =="
    curl -s -o /dev/null -w 'gtfsrt /tripUpdates http=%{http_code}\n' 'http://localhost:8083/tripUpdates?debug=true' || true
    ;;
  *) echo "usage: deploy.sh deploy <main-ref> <predictions-ref> | set-weights S H R"; exit 2;;
esac
