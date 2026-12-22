# Launch an instance by cloning one

A clone keeps the source's Mongo link-time history, which takes weeks to build and changes accuracy. The clone boots
quarantined, so it cannot upload into the source's archives or run a second GPS publisher.

**Which source.** `ds-oba-dispatcher` for `ds-oba-main`: it has production's link-time history to 2026-10-31 plus its
own since, and the bundle's `TimePoints.obj`. v3's history is shallow on weekends (0.35 to 0.5 points of accuracy). Checked
against `ds-oba-fused-gps`'s own history on 2026-12-22 (24 routes, newest days held out, fused travel times as truth):
error over a whole trip was 290 s against 307 s on weekdays, level on Saturday, 294 s against 301 s on Sunday, and the
fused instance has only 3 to 10 records per link and hour for holidays.

## Before starting

1. The settings file is in [`../env-local/`](../env-local/), with prefixes no other instance uses and
   `OBA_CSPUB_ENABLED=0`.
2. Both repos are tagged and pushed ([`../RELEASES.md`](../RELEASES.md)).
3. D&A knows the new prefix, and how to score `SKIPPED` and `CANCELED` if the dispatcher engine is on.

## Steps

Run from the root of this repo, in bash.

```bash
NAME=ds-oba-main; SRC_NAME=ds-oba-dispatcher; TAG=main-YYYY-MM-DD
P=s3://ds-oba/deploy/$NAME
id_of(){ aws ec2 describe-instances --filters Name=tag:Name,Values=$1 Name=instance-state-name,Values=running \
  --query 'Reservations[].Instances[].InstanceId' --output text; }
SRC=$(id_of $SRC_NAME)

# 1. publish the install files
for f in clone/install.sh env-local/$NAME.sh opt-oba/deploy.sh dispatcher/log4j2-predictions-dispatcher.xml \
         dispatcher/adjustments-sync.sh dispatcher/oba-adjustments-sync.service dispatcher/oba-adjustments-sync.timer; do
  aws s3 cp local-loop/ec2/$f $P/
done

# 2. image the source without rebooting it, and read the launch settings from it
AMI=$(aws ec2 create-image --instance-id $SRC --name $NAME-base-$(date +%F) --no-reboot --query ImageId --output text)
aws ec2 wait image-available --image-ids $AMI
get(){ aws ec2 describe-instances --instance-ids $SRC --query "Reservations[0].Instances[0].$1" --output text; }

# 3. launch the clone, quarantined; /data must outlive the instance (a clone inherits delete-on-termination)
ID=$(aws ec2 run-instances --image-id $AMI --instance-type c7i.12xlarge --subnet-id $(get SubnetId) \
  --security-group-ids $(get 'SecurityGroups[].GroupId') --iam-instance-profile Arn=$(get IamInstanceProfile.Arn) \
  --metadata-options HttpTokens=required \
  --block-device-mappings '[{"DeviceName":"/dev/sdf","Ebs":{"DeleteOnTermination":false}}]' \
  --user-data file://local-loop/ec2/clone/quarantine-userdata.yaml \
  --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$NAME},{Key=project,Value=oba-nyc}]" \
    "ResourceType=volume,Tags=[{Key=Name,Value=$NAME},{Key=project,Value=oba-nyc}]" \
  --query 'Instances[0].InstanceId' --output text)

# 4. on the clone, over SSM: the quarantine held
cat /opt/oba/CLONE-QUARANTINED
systemctl is-active oba-predictions oba-inference oba-gtfsrt oba-predictions-archiver oba-cs-gps-publisher   # all inactive
grep -c quarantine /opt/oba/env-local.sh                                                                    # not 0

# 5. on the clone: install its identity (starts nothing). NAME and P as above
aws s3 cp $P/install.sh /root/install.sh && bash /root/install.sh $NAME $P

# 6. on the clone: build and start (several minutes; Mongo is not touched)
/opt/oba/deploy.sh deploy $TAG $TAG
systemctl start oba-monitor.timer oba-adjustments-sync.timer

# 7. on the clone: check the processes, not the files
ps -ef | grep -oE 'oba\.(rmq\.streamName|deadband[^=]*)=[^ ]*' | sort -u
ps -ef | grep -oE 'adjustments\.[a-zA-Z.]*=[^ ]*' | sort -u
for u in oba-predictions-archiver oba-inference-archiver oba-gtfsrt-archiver; do
  tr '\0' '\n' < /proc/$(systemctl show $u -p MainPID --value)/environ | grep -E 'ARCHIVER_S3_PREFIX'; done
grep -m1 'dispatcher adjustments enabled' /data/adjustments/logs/adj-current.log
for r in onebusaway-nyc onebusaway-nyc-predictions; do sudo -u oba git -C /opt/oba/$r describe --tags; done
systemctl is-active oba-weights; journalctl -u oba-weights -n 2 -o cat   # active, "applied"; until then: schedule only
```

Then: attach an Elastic IP if anything outside will poll the feed; copy a dashboard and the alarms, disk alarm
included; after the next hour turns, check that each archive prefix has a new object; add the instance to
[`../INSTANCES.md`](../INSTANCES.md).

The source's half-written hours and engine logs are moved to `/data/clone-leftovers`; delete them once the instance is
healthy. Roll back by terminating the clone and deleting its `/data` volume: nothing else depends on it until traffic
or the publisher moves.
