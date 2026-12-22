# /opt/oba/env-local.sh  --  ds-oba-filtered  (i-0d78f39b83d961f5c)
#
# The 28 s input-parity instance. It consumes BusTech's already-filtered queue, so any ingestion
# deadband here would double-filter a stream that is filtered upstream -- hence OFF, unlike
# ds-oba (v1) and ds-oba-fused-gps which keep theirs.
export OBA_DEADBAND_ENABLED=false
export OBA_RMQ_STREAM_NAME=nyct.bustech.gps-filtered
export OBA_ARCHIVER_S3_PREFIX=v3-filtered
# Inference archive, under its own prefix: hour keys carry no host name.
export OBA_INF_ARCHIVER_ENABLED=1
export OBA_INF_ARCHIVER_S3_PREFIX=oba-ec2-inference/v3-filtered

# Exactly one instance runs the filtered-GPS publisher; two would publish every message twice (../INSTANCES.md).
export OBA_CSPUB_ENABLED=0
