# /opt/oba/env-local.sh  --  ds-oba  (v1; called oba-nyc-prod in older docs and on its dashboard)
#
# BusTech's 5 s feed with the stock configuration, so this sets only what is specific to the host:
# everything else falls through to the ${VAR:-default} values in run-inference.sh (deadband
# 10 m / 7 s / 30 s on nyct.bustech.gps).

# This instance runs the filtered-GPS publisher until it moves to ds-oba-main (../README.md, "Moving the
# publisher"). Exactly one instance may: two would publish every message twice.
export OBA_CSPUB_ENABLED=1

export OBA_ARCHIVER_S3_PREFIX=v1
# v1's inference archive is the bare prefix, from before the others had their own. The launcher no longer
# defaults to it, so put this line on the host before the next deploy.
export OBA_INF_ARCHIVER_S3_PREFIX=oba-ec2-inference
export OBA_INF_ARCHIVER_ENABLED=1
