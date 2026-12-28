# /opt/oba/env-local.sh  --  ds-oba-fused-gps  (i-0a45277b7b11ea8be)
#
# The fused-GPS instance. Was oba-nyc-cadence30 (26 s deadband on nyct.bustech.gps, prefix
# v2-26s-deadband) until the 2026-09-01 cutover; v2-26s-deadband keeps its history but takes
# no new uploads.

# Deadband pinned to v1's values so the ONLY variable against it is the input feed.
# Set explicitly rather than inherited from the branch defaults, so a later change to those
# defaults cannot move two variables at once mid-experiment.
export OBA_DEADBAND_MIN_METERS=10
export OBA_DEADBAND_MIN_INTERVAL_SEC=7
export OBA_DEADBAND_MAX_AGE_SEC=30

# Input feed: fused GPS. A stream at ~747 msg/s, full rate -- NOT pre-decimated, so the deadband
# above does not double-filter (unlike ds-oba-filtered). Requires the parametrized
# run-inference.sh from ds/ec2-deploy; on the retired timothy/ec2-30s script this line was inert.
export OBA_RMQ_STREAM_NAME=nyct.bus.fused-gps

# 82 inference threads instead of 20 per core: sizes the pool as if for 4 cores, and keeps garbage collection and
# compilation at the full machine's size.
export OBA_INFERENCE_JVM_OPTS="-XX:ActiveProcessorCount=4 -XX:ParallelGCThreads=33 -XX:ConcGCThreads=8 -XX:CICompilerCount=15 -Djava.util.concurrent.ForkJoinPool.common.parallelism=47"

export OBA_ARCHIVER_S3_PREFIX=v4-fused-gps
# Inference archive, under its own prefix: hour keys carry no host name.
export OBA_INF_ARCHIVER_ENABLED=1
export OBA_INF_ARCHIVER_S3_PREFIX=oba-ec2-inference/v4-fused-gps

# Exactly one instance runs the filtered-GPS publisher; two would publish every message twice (../INSTANCES.md).
export OBA_CSPUB_ENABLED=0
