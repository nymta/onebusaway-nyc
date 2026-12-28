# Our OBA instances

What runs, from which code, and why. This is the only list; other documents link here. Update it in the same change
that launches, redeploys or retires an instance. Releases of `ds/main`: [`RELEASES.md`](RELEASES.md).

## Running (checked on the hosts 2026-12-22)

| Instance (AWS `Name` tag) | Purpose | Input, deadband | Code: Inference Repo / predictions repo | Compare with |
|---|---|---|---|---|
| `ds-oba-filtered` (v3) | Baseline: BusTech's 28 s feed, prod's cadence | `nyct.bustech.gps-filtered`, off | `557c3c4d1` / `6cb3f978` | prod |
| `ds-oba-fused-gps` (v4) | Fused GPS alone | `nyct.bus.fused-gps`, 10 m / 7 s / 30 s | `557c3c4d1` / `6cb3f978`, plus the inference fix below | v1 (same deadband), to 2026-12-22 |
| `ds-oba-dispatcher` (v7) | Dispatcher actions alone | `nyct.bustech.gps-filtered`, off | `b1e5af9a2` / `main-2026-12-22b` since 2026-12-22 23:29 UTC (inference code as v3's) | `v6-cancel` to 2026-12-22, then v3 |
| `ds-oba-main` | Our best current combination, long-running: fused GPS plus dispatcher actions. Launched 2026-12-22 as a clone of dispatcher | `nyct.bus.fused-gps`, 10 m / 7 s / 30 s | `main-2026-12-22b` of `ds/main` | dispatcher (adds fused), v4 (adds dispatcher actions), v3 (both) |

`557c3c4d1` / `6cb3f978` is the baseline code, tagged `baseline-2026-10-20` in both repos.

The `ds-oba-*` names replaced `oba-nyc-*` on 2026-12-22 (`oba-nyc-filtered` is now `ds-oba-filtered`, and so on). Only the
`Name` tag changed; archive prefixes and older S3 paths keep their names. v1 is `oba-nyc-prod` in older documents.

**The publisher and v1's Elastic IP moved to `ds-oba-main` on 2026-12-22 at 21:08:45 UTC** (about 11 s without filtered
GPS). data-pusher and data-archiver followed by 21:10:51, so `nyct.bus.gtfs-rt.ds-oba` and the `obaEc2*` archives are v1's
feed before that and main's after it, with `SKIPPED` and `CANCELED` in them.

**Prediction weights** are one shared setting (SSM `/oba/predictions/weights`): 20/65/15 (schedule/historical/recent) on
every instance since 2026-12-22 21:04 UTC, 20/40/40 before. Do not compare accuracy across that time. `ds-oba-main`
predicted from the schedule alone until 20:59 UTC that day, so its first usable day is 2026-12-23.

**Inference fix on `ds-oba-main` (since 2026-12-22 21:59 UTC) and `ds-oba-fused-gps` (23:23 UTC):** one random generator per
inference thread (`ParticleFactoryImpl`), and 82 inference threads instead of 20 per core (`OBA_INFERENCE_JVM_OPTS` in
`env-local.sh`). Main has it from its release. On `ds-oba-fused-gps` it was installed by hand on the baseline code, so
deploying the baseline there undoes it; undo by hand with `/data/hotfix-rng/undo.sh`. Do not run the copy of that script on
`ds-oba-main`: it puts back older files.

**Sizes.** `ds-oba-main` and `ds-oba-fused-gps` are c7i.16xlarge (64 vCPU), resized from c7i.12xlarge on 2026-12-22 at
22:22 and 22:49 UTC to stop the dropped GPS below; the other two are c7i.12xlarge (48). Each resize left a gap of a few
minutes in that instance's feed and archives, and main's left about a minute in the filtered GPS. `ds-oba-fused-gps` has no
Elastic IP, so its public address changes at every stop; nothing reads it.

**Dropped GPS at weekday rush.** On the 5 s feeds, one instance cannot process every fix at rush, so it drops the ones that
waited over 50 s: `ds-oba-fused-gps` since the evening of 2026-10-06, `ds-oba` (v1) since 2026-10-21, `ds-oba-main` since its
launch. Their live rush-hour accuracy is understated from then to the resizes on 2026-12-22. `ds-oba-filtered` and `ds-oba-dispatcher` are not affected.

## Dashboards and alarms

Each running instance has a CloudWatch dashboard with its own name; "Fixes shed / interval" is the dropped GPS. No alarm
notifies anyone. Each instance has these seven, under the prefix `oba-main-`, `oba-fused-gps-`, `oba-filtered-` or
`oba-dispatcher-`.

| Alarm | Metric | Fires when | Missing data |
|---|---|---|---|
| `cpu-high` | `AWS/EC2` `CPUUtilization` | average above 90 for 3 periods | ignored |
| `services-down` | `OBA/Prod` `ServicesDown` | maximum 1 or more | fires |
| `feed-stale` | `OBA/Prod` `FeedStalenessSeconds` | average above 120 | fires |
| `feed-empty` | `OBA/Prod` `TripUpdateEntities` | average below 100 | fires |
| `data-disk-full` | `OBA/Prod` `DataDiskUsedPct` | maximum above 85 | does not fire |
| `inference-backlog` | `OBA/Prod` `InferenceBacklogThreads` | maximum above 25,000 for 2 periods | does not fire |
| `inference-shedding` | `OBA/Prod` `InferenceShedFixes` | maximum above 10,000 for 2 periods | does not fire |

Periods are 5 minutes. The last two are set too high to catch the rush-hour drops, which peak near 5,000 and 17,000. v1's
own seven had the same settings under the bare prefix `oba-`; they were deleted with it, and their definitions and v1's
dashboard are in `s3://ds-oba/deploy/v1-final-2026-12-22/`.

## Archives and extra jobs

Predictions go to `s3://oba-ec2-predictions/<prefix>/`, inference to `s3://mtalirr/oba-ec2-inference/<prefix>/`.

| Instance | Predictions | Inference | Also runs |
|---|---|---|---|
| `ds-oba-filtered` | `v3-filtered/` | `v3-filtered/` | Bus Trek and Yard Trek snapshot archivers; the old shadow engine |
| `ds-oba-fused-gps` | `v4-fused-gps/` | `v4-fused-gps/` | |
| `ds-oba-dispatcher` | `v7-dispatcher-actions/` | none; use v3's (same input, same inference code) | hourly sync of the engine's decision logs |
| `ds-oba-main` | `main/`, GTFS-RT in `main/gtfsrt/` | `main/` | hourly sync of decision logs; the filtered-GPS publisher that feeds v3 and dispatcher; its GTFS-RT feed is polled by data-pusher and data-archiver |

**What is left of v1:** its archives to 2026-12-22 22:00 UTC; the last part-hour, the alarm definitions and the files from its
`ssm-user` home in `s3://ds-oba/deploy/v1-final-2026-12-22/`; and its `/data` drive, with the Mongo link-time history since
July, as snapshot `snap-012bbaa2a970d5e13`.

## Before retiring one

- **`ds-oba-main`:** v3 and dispatcher get their GPS from its publisher, which only works from its Elastic IP.
- **`ds-oba-filtered` (v3):** it is the baseline for everything else. Move the two snapshot archivers first: an outage
  there is a gap that cannot be refilled.
- **Any:** check for missing hours in S3, terminate just after the top of an hour (the current hour is only on disk),
  then delete the `/data` volume, which outlives the instance on purpose.

## Branches and tags

- **`ds/main`** (both repos) is the shared branch. Changes land by pull request, one per release, and its history is
  never rewritten.
- **An experiment** is a branch off `ds/main`, on its own instance. If it wins it merges to `ds/main`; if not, it is
  tagged `archive/<branch>` and deleted.
- **Instances deploy tags or commits, not moving branches.** `main-YYYY-MM-DD` for releases, the same tag in both
  repos; `baseline-YYYY-MM-DD` for the frozen comparison code.
- **Settings are not branches.** What differs per instance is in [`env-local/`](env-local/). A feature that is off by
  default belongs on `ds/main` with a switch.
- **`timothy/*-pr` branches** are cut from CamSys's `develop` for their review, and are never deployed here.

## Find an instance's id

```
aws ec2 describe-instances --filters Name=tag:Name,Values=ds-oba-filtered Name=instance-state-name,Values=running \
  --query 'Reservations[].Instances[].InstanceId' --output text
```

## Retired

| Instance | Ran | Archive (kept) | Branch |
|---|---|---|---|
| `oba-nyc-cancel` | 2026-11-02 to 2026-12-22 | `v6-cancel/`, with `gtfsrt/` | `ds/ec2-cancel-scheduled` |
| `oba-nyc-layovers` | 2026-12-08 to 2026-12-22 | `v7-no-deadhead-on-layover/`, with `gtfsrt/` | `ds/no-deadhead-on-layover` |
| `ds-oba` (v1, `oba-nyc-prod` before that) | 2026-07-21 to 2026-12-22 | `v1/`; inference in the bare prefix | `ds/ec2-deploy` |
| `oba-nyc-bias-correction` (the layovers host before that) | 2026-10-21 to 2026-12-08 | `v6-bias-correction/` | `marcos/bias-correction` |
| `oba-nyc-traffic` (the same host before that) | 2026-09-22 to 2026-10-18 | `v5-traffic-weights/` | `ds/ec2-live-traffic` |
| `oba-nyc-cadence30` (now `ds-oba-fused-gps`) | 2026-08-18 to 2026-09-01 | `v2-26s-deadband/` | `timothy/ec2-30s` |
