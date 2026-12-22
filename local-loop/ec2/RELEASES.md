# Releases of `ds/main`

One row per deploy to `ds-oba-main`, newest first. The same tag goes on both repos. One change per release, so a move
in the numbers has one cause.

| Tag | Deployed (UTC) | Inference Repo | Predictions repo | Change |
|---|---|---|---|---|
| `main-2026-12-22b` | 2026-12-22 23:32 | `7ae383720` | `1a29a07bd` | Dispatcher actions log which stops are hidden, and the skip-span file is gone; the inference hotfix, on the host by hand since 21:59, is now in the code. No decision changes |
| `main-2026-12-22` | 2026-12-22 18:29 | `f4bbe1962` | `25a3279a` | First release: fused GPS input plus dispatcher actions |

## Making a release

1. Merge the change to `ds/main`. If only one repo changed, tag the other at its current head anyway.
2. Tag both repos and push: `git tag -a main-YYYY-MM-DD -m "<change>" && git push origin main-YYYY-MM-DD`.
3. Deploy: `/opt/oba/deploy.sh deploy main-YYYY-MM-DD main-YYYY-MM-DD` over SSM.
4. Check the running processes (`../EC2-DEPLOYMENT.md` §6b), then add the row here and update `INSTANCES.md`.

Roll back by deploying the previous tag.
