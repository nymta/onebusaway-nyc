# /opt/oba/env-local.sh  --  ds-oba  (v1; called oba-nyc-prod in older docs and on its dashboard)
#
# BusTech's 5 s feed with the stock configuration, so this sets only what is specific to the host:
# everything else falls through to the ${VAR:-default} values in run-inference.sh (deadband
# 10 m / 7 s / 30 s on nyct.bustech.gps).

# The filtered-GPS publisher runs on ds-oba-main since 2026-12-22. Exactly one instance may.
export OBA_CSPUB_ENABLED=0

export OBA_ARCHIVER_S3_PREFIX=v1
# v1's inference archive is the bare prefix, from before the others had their own. The launcher no longer
# defaults to it, so put this line on the host before the next deploy.
export OBA_INF_ARCHIVER_S3_PREFIX=oba-ec2-inference
export OBA_INF_ARCHIVER_ENABLED=1
