# Per-instance settings (`/opt/oba/env-local.sh`)

One file per instance, named after its AWS `Name` tag, holding everything that differs between hosts running the same
code. What each instance is for: [`../INSTANCES.md`](../INSTANCES.md).

**These are tracked copies, not installed by a deploy.** `deploy.sh` leaves `/opt/oba/env-local.sh` alone so that a host
keeps its identity. Change both together. No secrets here: credentials come from SSM Parameter Store at runtime.

As of 2026-12-22 `ds-oba-filtered` and `ds-oba-fused-gps` do not have the archiver switches (`OBA_INF_ARCHIVER_ENABLED`,
`OBA_GTFSRT_ARCHIVER_ENABLED`). Add them before each one's next deploy; `deploy.sh` stops if the inference archiver is on
without a prefix.

| Switch | Effect at deploy |
|---|---|
| `OBA_INF_ARCHIVER_ENABLED`, `OBA_GTFSRT_ARCHIVER_ENABLED` | `1` turns the archiver on, `0` off, unset leaves it as it is |
| `OBA_INFERENCE_JVM_OPTS` | extra JVM options for inference; sets the thread count on `ds-oba-main` and `ds-oba-fused-gps`. Unset, inference uses 20 threads per core |
| `OBA_CSPUB_ENABLED` | `1` runs the filtered-GPS publisher; anything else stops it. Exactly one instance has `1` |
| `OBA_TDM_HOST` | Hostname of the TDM. All three apps read their configuration and bundles from it, and inference also reads crew assignments. Bundles are downloaded to `/data/oba/bundles/<app>`. Prediction weights are read from the TDM instead of SSM. If unset: the bundle in `/data/oba-bundle`, crew assignments from S3, weights from SSM |

## Check a host against its file

```
NAME=ds-oba-fused-gps
ID=$(aws ec2 describe-instances --filters Name=tag:Name,Values=$NAME Name=instance-state-name,Values=running \
  --query 'Reservations[].Instances[].InstanceId' --output text)
CID=$(aws ssm send-command --instance-ids $ID --document-name AWS-RunShellScript \
  --parameters 'commands=["grep -E \"^export\" /opt/oba/env-local.sh | sort"]' --query Command.CommandId --output text)
sleep 5
diff <(aws ssm get-command-invocation --command-id $CID --instance-id $ID --query StandardOutputContent \
        --output text | grep '^export' | sort) <(grep -E '^export' $NAME.sh | sort) && echo matches
```

## Two traps

**The file does nothing unless `env-common.sh` sources it.** The run scripts fall back to defaults rather than fail, so a
host with an old `env-common.sh` ignores this file and looks healthy. Found on v1 on 2026-08-21. Check the
process, not the file:

```
grep -c env-local /opt/oba/env-common.sh        # 0 = old, this file is ignored
ps -ef | grep -o 'oba.rmq.streamName=[^ ]*'
ps -ef | grep -o 'oba.deadband[^ ]*'
```

**A variable only works if the deployed script reads it.** Check with
`grep -c OBA_RMQ_STREAM_NAME /opt/oba/run-inference.sh` before trusting a change.
