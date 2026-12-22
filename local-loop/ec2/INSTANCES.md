# Our OBA instances

What runs, from which code, and why. This is the only list; other documents link here. Update it in the same change
that launches, redeploys or retires an instance. Releases of `ds/main`: [`RELEASES.md`](RELEASES.md).

## Running (checked on the hosts 2026-12-22)

| Instance (AWS `Name` tag) | Purpose | Input, deadband | Code: Inference Repo / predictions repo | Compare with |
|---|---|---|---|---|
| `ds-oba` (v1) | BusTech's 5 s feed, stock code | `nyct.bustech.gps`, 10 m / 7 s / 30 s | `557c3c4d1` / `6cb3f978` | prod |
| `ds-oba-filtered` (v3) | Baseline: BusTech's 28 s feed, prod's cadence | `nyct.bustech.gps-filtered`, off | `557c3c4d1` / `6cb3f978` | prod |
| `ds-oba-fused-gps` (v4) | Fused GPS alone | `nyct.bus.fused-gps`, 10 m / 7 s / 30 s | `557c3c4d1` / `6cb3f978` | v1 (same deadband) |
| `ds-oba-dispatcher` (v7) | Dispatcher actions alone | `nyct.bustech.gps-filtered`, off | `cc5cb7ce8` / `8d33b99d` | `v6-cancel` to 2026-12-22, then v3 |
| `ds-oba-main` | Our best current combination, long-running: fused GPS plus dispatcher actions. Launched 2026-12-22 as a clone of dispatcher | `nyct.bus.fused-gps`, 10 m / 7 s / 30 s | `main-2026-12-22` of `ds/main` | dispatcher (adds fused), v4 (adds dispatcher actions), v3 (both) |

`557c3c4d1` / `6cb3f978` is the baseline code, tagged `baseline-2026-10-20` in both repos.

The `ds-oba-*` names replaced `oba-nyc-*` on 2026-12-22 (`oba-nyc-filtered` is now `ds-oba-filtered`, and so on). Only the
`Name` tag changed; archive prefixes and older S3 paths keep their names. v1 is `oba-nyc-prod` in older documents.

**The publisher and v1's Elastic IP moved to `ds-oba-main` on 2026-12-22 at 21:08:45 UTC** (about 11 s without filtered
GPS). data-pusher and data-archiver followed by 21:10:51, so `nyct.bus.gtfs-rt.ds-oba` and the `obaEc2*` archives are v1's
feed before that and main's after it, with `SKIPPED` and `CANCELED` in them.

**Prediction weights** are one shared setting (SSM `/oba/predictions/weights`): 20/65/15 (schedule/historical/recent) on
every instance since 2026-12-22 21:04 UTC, 20/40/40 before. Do not compare accuracy across that time. `ds-oba-main`
predicted from the schedule alone until 20:59 UTC that day, so its first usable day is 2026-12-23.

## Archives and extra jobs

Predictions go to `s3://oba-ec2-predictions/<prefix>/`, inference to `s3://mtalirr/oba-ec2-inference/<prefix>/`.

| Instance | Predictions | Inference | Also runs |
|---|---|---|---|
| `ds-oba` | `v1/` | bare prefix | |
| `ds-oba-filtered` | `v3-filtered/` | `v3-filtered/` | Bus Trek and Yard Trek snapshot archivers; the old shadow engine |
| `ds-oba-fused-gps` | `v4-fused-gps/` | `v4-fused-gps/` | |
| `ds-oba-dispatcher` | `v7-dispatcher-actions/` | none; use v3's (same input, same inference code) | hourly sync of the engine's decision logs |
| `ds-oba-main` | `main/`, GTFS-RT in `main/gtfsrt/` | `main/` | hourly sync of decision logs; the filtered-GPS publisher that feeds v3 and dispatcher; its GTFS-RT feed is polled by data-pusher and data-archiver |

## Before retiring one

- **`ds-oba` (v1):** nothing runs through it any more. What stops is new data: its predictions (`v1/`), its inference
  archive (used for replays), and the same-deadband comparison for `ds-oba-fused-gps`.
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
| `oba-nyc-bias-correction` (the layovers host before that) | 2026-10-21 to 2026-12-08 | `v6-bias-correction/` | `marcos/bias-correction` |
| `oba-nyc-traffic` (the same host before that) | 2026-09-22 to 2026-10-18 | `v5-traffic-weights/` | `ds/ec2-live-traffic` |
| `oba-nyc-cadence30` (now `ds-oba-fused-gps`) | 2026-08-18 to 2026-09-01 | `v2-26s-deadband/` | `timothy/ec2-30s` |
