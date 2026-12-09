# /opt/oba/env-local.sh  --  oba-nyc-layovers  (i-0a0d51b7c668935d1)
#
# The terminal-zone layover instance (was oba-nyc-bias-correction). Input and deadband match
# oba-nyc-filtered, so the layover rule is the only difference from that box. Needs inference ref
# ds/no-deadhead-on-layover.
export OBA_DEADBAND_ENABLED=false
export OBA_RMQ_STREAM_NAME=nyct.bustech.gps-filtered
export OBA_ARCHIVER_S3_PREFIX=v7-no-deadhead-on-layover
# Inference archive prefix; without it this host's hours land in oba-nyc-prod's bare prefix.
export OBA_INF_ARCHIVER_S3_PREFIX=oba-ec2-inference/v7-no-deadhead-on-layover

# Terminal-zone layover rule; zone radius and stopped time use the defaults (250 m, 60 s).
export OBA_TERMINAL_ZONE_LAYOVER=true

# The publisher belongs to oba-nyc-prod alone (it holds the allowlisted Elastic IP).
export OBA_CSPUB_ENABLED=0
