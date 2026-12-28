# Dispatcher actions on an instance

The predictions engine's dispatcher adjustments publish `SKIPPED` stop-time updates and `CANCELED` trip updates. They
run on `ds-oba-dispatcher` (BusTech's 28 s feed) and `ds-oba-main` (fused GPS). An instance turns them
on with `OBA_PREDICTIONS_EXTRA_OPTS` in its [`../env-local/`](../env-local/) file. Rules, settings, feed checks and
results: onebusaway-nyc-predictions `replay/docs/DISPATCHER-ACTIONS-STATUS.md`.

| file here | what |
|---|---|
| `log4j2-predictions-dispatcher.xml` | `log4j2-predictions.xml` plus a daily file of the engine's decision lines, `/data/adjustments/logs/adj-<date>.log` |
| `adjustments-sync.sh`, `oba-adjustments-sync.service`, `.timer` | hourly: decision logs to `s3://ds-oba/replay/prediction/dispatcher-actions/live/<predictions prefix>/`. Until 2026-12-22 23:29 UTC, `spans/skip-spans.csv` there holds what was hidden; since then the `adj hide` log lines do |

Launching an instance: [`../clone/README.md`](../clone/README.md).

## `ds-oba-dispatcher`

- **Built** 2026-11-18 as a clone of `oba-nyc-cancel`, for production's link-time history (to 2026-10-31). Engine on
  since 01:28 UTC that day.
- **Control.** Until 2026-12-22 16:00 UTC, `v6-cancel`: same input, same history, engine off. That instance is retired
  and its archive kept, so the five weeks they share can still be scored. Since then the reference is `v3-filtered`,
  whose shallower weekend history makes weekend comparisons less reliable.
- **Runs** the engine of `main-2026-12-22b`, with v3's inference code ([`../INSTANCES.md`](../INSTANCES.md)).
- **Redeploys:** 2026-11-18 23:28 UTC, 2026-11-19, 2026-11-20 (twice), the 2026-12-03 code, and 2026-12-22 23:29 UTC. What each changed: the
  predictions repo's `DISPATCHER-ACTIONS-CHANGES.md`.

**Engine off, instance kept:** remove `OBA_PREDICTIONS_EXTRA_OPTS` from `/opt/oba/env-local.sh` and restart the chain.
