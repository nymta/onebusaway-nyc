# EC2 host config (committed snapshot)

On-host configuration for the whole-MTA GTFS-RT deployment (see `../EC2-DEPLOYMENT.md`),
committed for reproducibility. **Which instances exist and what each runs: [`INSTANCES.md`](INSTANCES.md).** Releases:
[`RELEASES.md`](RELEASES.md).

**No secrets in here.** RabbitMQ feed credentials are fetched at runtime from **SSM Parameter
Store** (`/oba/rabbitmq/*`, plus `/rabbitmq/data-pusher/prod/password` for the publisher below) by
`env-common.sh`'s `gp()` helper; the per-repo GitHub **deploy keys**
live only in `~oba/.ssh` on the host and are deliberately excluded.

## File → host path

| repo path | host path | role |
|---|---|---|
| `opt-oba/env-common.sh` | `/opt/oba/env-common.sh` | shared env + `gp()` (SSM param fetch) |
| `opt-oba/run-{broker,inference,predictions,gtfsrt,predictions-archiver}.sh` | `/opt/oba/` | service launchers (invoked by the systemd units) |
| `opt-oba/predictions-archiver.py` | `/opt/oba/predictions-archiver.py` | ZMQ :5568 → hourly `queuePredictions_*.zip` → S3 |
| `opt-oba/{inference,gtfsrt}-archiver.py`, `opt-oba/run-{inference,gtfsrt}-archiver.sh` | `/opt/oba/` | hourly zips of the inference stream (ZMQ :5567) → `mtalirr`, and of the published GTFS-RT feed (:8083) → `<predictions prefix>/gtfsrt/`. Installed everywhere, on where `services` in `instances.yml` includes them |
| `opt-oba/run-snapshot-archiver.sh` | `/opt/oba/run-snapshot-archiver.sh` | Bus Trek / Yard Trek live snapshot → `ds-oba …/dispatcher-actions/<name>-live/` (units `oba-{bustrek,yardtrek}-live-archiver`, optional overrides in `/etc/default/<unit>`; see `../DISPATCHER-ACTIONS-CHANGES.md`) |
| `opt-oba/cs-gps-publisher.py` | `/opt/oba/cs-gps-publisher.py` | ZMQ :5564 → RabbitMQ `nyct.bustech.gps-filtered` (opt-in; see below) |
| `opt-oba/run-cs-gps-publisher.sh` | `/opt/oba/run-cs-gps-publisher.sh` | launcher for the above |
| `opt-oba/set-weights.sh` | `/opt/oba/set-weights.sh` | reads SSM `/oba/predictions/weights`, POSTs `/api/weight` |
| `instances.yml` | `/opt/oba/env-local.sh` | settings for each instance; `deploy.py` generates the host file |
| `deploy/` | run from the checkout | `send.py` starts a deploy; `deploy.py` runs on the instance ([Deploying](#deploying)) |
| `iam/oba-nyc-gha-deploy*.json` | IAM role `oba-nyc-gha-deploy` | what the GitHub Action can do |
| `opt-oba/monitor.sh` | `/opt/oba/monitor.sh` | emits `OBA/Prod` CloudWatch metrics (run by the timer) |
| `systemd/oba-*.service`, `oba-monitor.timer` | `/etc/systemd/system/` | units (Restart=always; ordered broker→inference→predictions→gtfsrt→archiver; the two `*-live-archiver` units are independent) |
| `nginx/nginx.conf` | `/etc/nginx/nginx.conf` | minimal http config (no stock server) |
| `nginx/conf.d/oba-gtfsrt.conf` | `/etc/nginx/conf.d/oba-gtfsrt.conf` | GET-only allowlist reverse proxy (:80 → :8083) |
| `bundle/bundle-wholeMTA.xml` | `/data/bundle-src/wholeMTA/bundle-wholeMTA.xml` | whole-MTA bundle-builder config (6 GTFS + NYCT STIF) |

**Not captured** (host-only / external): the two git clones under `/opt/oba`, the bundles that the apps
download to `/data/oba/bundles`, Mongo data at `/data/mongo`, deploy keys, and SSM params.

## Deploying

The general idea behind deployment is that our `ds-baseline` EC2 instance gets deployed from the `ds/baseline` branch,
which is essentially the prod OBA code with the bare minimum needed to run it in our environment (e.g. TDM, queue name
overrides, etc.). All other instances will be deployed from `ds/main` with different settings (in `instances.yml`) to
enable/disable various features for comparison.

1. Create the same tag in both repos ([`RELEASES.md`](RELEASES.md)).
2. Run the **Deploy OBA** GitHub Action with an instance and the tag

The instance checks out the tag, builds both repos, installs the scripts, units and settings, and restarts the units
listed under `services` in [`instances.yml`](instances.yml). If the build fails, nothing is installed or restarted. The health
check ensures that the services are running and that there's a reasonable number of buses in the feed. It fails if that
takes more than 15 minutes, but it leaves the new release installed (i.e. doesn't auto-rollback).

How to:
- **Change a setting:** edit `instances.yml`, tag and deploy. A deploy overwrites `/opt/oba/env-local.sh` on the instance.
- **Remove a service:** a deploy does not stop units that are no longer listed, so you also need to `systemctl disable --now <unit>`.
- **Roll back:** deploy the previous tag (tags from before `instances.yml` existed can't be deployed this way).
- **Tests:** `cd local-loop/ec2/deploy && uv run --no-project --with pyyaml python -m unittest`

## Rebuild a host
1. Provision per `../EC2-DEPLOYMENT.md` §5 (EC2 + EIP + `/data` volume + SG :80 + IAM instance profile + SSM params).
2. Install toolchain (Corretto 11, Maven, git, Docker, nginx); clone the two repos into `/opt/oba` via read-only deploy keys; start `mongo:4.4`.
3. Drop these files into place, `chmod +x /opt/oba/*.sh`.
4. `systemctl daemon-reload && systemctl enable --now oba-broker oba-inference oba-predictions oba-gtfsrt oba-predictions-archiver oba-monitor.timer nginx`. Add `oba-cs-gps-publisher` only on a host with an allowlisted Elastic IP (see below).

### Predictions S3 archiver (`predictions-archiver.py`)

Reproduces prod's `queuePredictions` historical archive from our own instance, so the two can be
compared offline hour-for-hour.

- **Source:** the internal ZMQ predictions stream (`127.0.0.1:5568`, topic `time`), **not** the public
  `/tripUpdates` feed. A passive `zmq.SUB`, so it cannot slow or drop anything upstream.
- **Per message:** parse the last frame as a GTFS-RT `FeedMessage`, normalise stop ids, append one JSON
  line to `/data/predictions-archive/queuePredictions_<UTC hour>.json`. Records are
  `incrementality=DIFFERENTIAL`, so a consumer must replay and merge them to get a snapshot.
- **Hourly rotation:** on the first message of a new UTC hour, zip to
  `queuePredictions_YYYY-MM-DD_HH-00-00.zip` (prod's layout) and upload to
  `s3://oba-ec2-predictions/$OBA_ARCHIVER_S3_PREFIX/` — the dedicated bucket shared with D&A.
  One prefix per instance, listed in [`INSTANCES.md`](INSTANCES.md).
  The hour key carries no host token, so **every instance must have its own
  `OBA_ARCHIVER_S3_PREFIX` in `instances.yml`** — two instances sharing a prefix silently
  overwrite each other's zips. Nothing writes to the bucket root as of 2026-08-21.
- **stopId normalisation:** the stream emits per-agency stop ids (`MTA NYCT_401964`, `MTABC_501531`)
  where prod's archive uses one `MTA_<id>` namespace — the only format difference between the two.
  `normalize_stop_ids()` re-prefixes to `OBA_ARCHIVER_STOP_ID_AGENCY` (default `MTA`; empty = verbatim).
  Lossless, since the numeric ids are one global namespace, and it also stops the 581 stops served by
  both an NYCT and an MTA Bus route being published under two different ids.
- **Restart safety:** on `SIGTERM` it skips the zip/upload and leaves the partial hour on disk; the next
  start re-opens it in append mode. That hour mixes conventions if the stop-id setting changed —
  restart early in an hour and treat it as suspect.
- **Credentials:** optional SSM params `/oba/predictions/s3-archive/{access_key_id,secret_access_key}`;
  otherwise the instance profile (`oba-nyc-ec2-role`, inline policy `oba-s3-predictions-archive-write`).
- **Health:** `journalctl -u oba-predictions-archiver` logs a stats line every
  `OBA_ARCHIVER_LOG_STATS_SEC` (60 s). **Local-only test:** `OBA_ARCHIVER_UPLOAD=false`.

### CS filtered-AVL publisher (`cs-gps-publisher.py`)

Republishes the **~28 s upstream-filtered** AVL feed onto RabbitMQ so hosts without an allowlisted
Elastic IP can consume it. Runs on `ds-oba-main` since 2026-12-22, on `ds-oba` (v1) before.

- **Why it exists:** `queue.staging.obanyc.com:5564` is source-IP allowlisted to **Elastic IPs only**
  — prod and `runner-al23` connect instantly, every ephemeral-IP host times out. Rather than move an
  EIP (prod's is load-bearing: data-archiver polls its hostname for the `obaEc2*` feeds), prod
  subscribes and fans out over the broker. The publisher only dials **out**, so no inbound SG rule.
- **Path:** ZMQ SUB (topic `bhs_queue`) → exchange **and** stream queue `nyct.bustech.gps-filtered`
  (`x-max-age=5m`, matching `nyct.bustech.gps`) → data-archiver feed `bustechGpsFiltered` →
  `s3://mtalirr/data-archiver/bustechGpsFiltered/` → `run-replay.sh --prefix`.
- **Fidelity:** bodies are republished **verbatim**; the envelope is parsed only to carry
  `timeReceived` into the AMQP timestamp, which is what the archiver buckets its 5-minute slots on.
- **Identity:** publishes as `data-pusher` (the cluster's write-side user). `data-archiver` is
  read-only (`write=''`) and *cannot* publish.
- **Enabled by hand on one host.** A deploy does not enable, restart or stop it.
- **Health:** `journalctl -u oba-cs-gps-publisher` logs a stats line every 60 s; expect
  `received==published`, `dropped=0`, `failures=0` at ~160 msg/s. ~16 MB RSS, unit capped at
  `MemoryMax=2G` / `CPUQuota=200%` so it cannot threaten the reference deployment on the same host.
- **Caveat:** `x-max-age=5m` means an archiver outage over 5 minutes is a permanent hole — the source
  is a PUB socket with no offset to rewind.

### Moving the publisher

It runs on `ds-oba-main` since 2026-12-22 (before: `ds-oba`). The source only answers allowlisted addresses, so the
publisher moves together with the Elastic IP; the spare one is not on the list. Never run two at once: every message
would be published twice, into the live instances and the replay archive. The order that worked, with no app restarts:

1. On the old host: `systemctl disable --now oba-cs-gps-publisher`.
2. `aws ec2 associate-address --allocation-id <eip> --instance-id <new host> --allow-reassociation`. The old host gets an
   ordinary public address by itself within seconds.
3. On both hosts, drop the connections the address change broke, so that GPS reconnects at once:
   `ss -K dst ::ffff:0:0/96 dport = :5671`.
4. On the new host: check `timeout 5 bash -c '</dev/tcp/queue.staging.obanyc.com/5564'`, then
   `systemctl enable --now oba-cs-gps-publisher`. If the source does not answer, move the address back.
5. data-pusher and data-archiver poll the address's hostname and hold open connections. Inside AWS that name kept
   resolving to the old host for over a minute, so wait until `getent hosts <name>` shows the new one, then
   `systemctl restart nginx` on the old host.

## Check the settings an app is using

The running process shows the settings it started with, which `/opt/oba/env-local.sh` does not:

```
ps -ef | grep -oE 'oba\.(rmq\.streamName|deadband[^=]*)=[^ ]*' | sort -u
P=$(systemctl show oba-predictions-archiver -p MainPID --value)
sudo tr '\0' '\n' < /proc/$P/environ | grep OBA_ARCHIVER_S3_PREFIX
```

## Current tuning captured (this commit)
- inference `-Xmx30g` + ingestion deadband `minMeters=10 / minIntervalSec=7 / maxAgeSec=30` ("7 s-while-moving"; widened from 5 s on 2026-07-22) + stale-fix load-shedding `oba.shed.maxAgeSec=50` — `run-inference.sh`
- predictions `-Xmx10g`, gtfsrt `-Xmx6g`, Mongo WT cache 6 GB
- prediction weights `20/65/15`, from the TDM (`20/40/40` until 2026-12-22)
- **Caveat:** at AM/PM rush (~4,800+ vehicles) 32 vCPU can't hold true 5 s — hence the 7 s deadband + `oba.shed.maxAgeSec=50` load-shedding backstop (bounds lag, no OOM). To tune, set `OBA_DEADBAND_MIN_INTERVAL_SEC` in `instances.yml` or `oba.shed.maxAgeSec` in `run-inference.sh` and deploy, or resize up. Tracked by the `oba-nyc-prod` CloudWatch dashboard.
