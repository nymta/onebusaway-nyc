"""Deploys a release to one instance over SSM and waits for the result.

Usage: send.py <instance> <tag>

The tag must exist in both repos.
"""

import json
import shlex
import subprocess
import sys
import time
from pathlib import Path

import yaml

INSTANCES_FILE = Path(__file__).resolve().parent.parent / "instances.yml"
REPO = "/opt/oba/onebusaway-nyc"
TIMEOUT_SEC = 60 * 60


def aws(*args):
    result = subprocess.run(
        ["aws", *args, "--region", "us-east-1", "--output", "json"], check=True, stdout=subprocess.PIPE
    )
    return json.loads(result.stdout)


def find_instance_id(name):
    reservations = aws(
        "ec2", "describe-instances",
        "--filters", f"Name=tag:Name,Values={name}", "Name=instance-state-name,Values=running",
    )["Reservations"]
    ids = [instance["InstanceId"] for reservation in reservations for instance in reservation["Instances"]]
    if len(ids) != 1:
        sys.exit(f"ERROR: expected one running instance named {name}, found {len(ids)}")
    return ids[0]


def remote_commands(name, tag):
    checkout = f"cd {REPO} && git fetch -q origin --tags && git checkout -q --detach {shlex.quote(tag)}"
    return [
        "set -e",
        f"runuser -l -s /bin/bash oba -c {shlex.quote(checkout)}",
        f"python3 -B {REPO}/local-loop/ec2/deploy/deploy.py {name} {shlex.quote(tag)}",
    ]


def main():
    name, tag = sys.argv[1:]
    tag_prefix = yaml.safe_load(INSTANCES_FILE.read_text())[name]["tag_prefix"]
    if not tag.startswith(tag_prefix):
        sys.exit(f"ERROR: {name} only accepts tags that start with {tag_prefix}")

    instance_id = find_instance_id(name)
    parameters = {"commands": remote_commands(name, tag), "executionTimeout": [str(TIMEOUT_SEC)]}
    command_id = aws(
        "ssm", "send-command",
        "--instance-ids", instance_id,
        "--document-name", "AWS-RunShellScript",
        "--parameters", json.dumps(parameters),
    )["Command"]["CommandId"]
    print(f"Deploying {tag} to {name} ({instance_id}), SSM command {command_id}", flush=True)

    status = "Pending"
    while status in ("Pending", "InProgress", "Delayed"):
        time.sleep(15)
        result = aws("ssm", "get-command-invocation", "--command-id", command_id, "--instance-id", instance_id)
        status = result["Status"]
    print(result["StandardOutputContent"], result["StandardErrorContent"], sep="\n")
    if status != "Success":
        sys.exit(f"ERROR: the deploy ended with status {status}")


if __name__ == "__main__":
    main()
