"""Builds and restarts OBA on this instance. Runs as root, from a checkout of the release being deployed.

Usage: deploy.py <instance> <tag>
"""

import shlex
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

import yaml

OBA = Path("/opt/oba")
UNIT_DIR = Path("/etc/systemd/system")
EC2_DIR = Path(__file__).resolve().parent.parent
MAIN_REPO = OBA / "onebusaway-nyc"
PREDICTIONS_REPO = OBA / "onebusaway-nyc-predictions"
JAVA_HOME = "/usr/lib/jvm/java-11-amazon-corretto"
FEED_URL = "http://localhost:8083"
HEALTH_TIMEOUT_SEC = 15 * 60
HEALTHY_FOR_SEC = 2 * 60
HEALTH_POLL_SEC = 15
MIN_FEED_COUNT = 100


def run(*args):
    subprocess.run([str(arg) for arg in args], check=True)


def run_as_oba(command):
    run("runuser", "-l", "-s", "/bin/bash", "oba", "-c", command)


def build(repo, *modules):
    run_as_oba(
        f"export JAVA_HOME={JAVA_HOME} MAVEN_OPTS=-Xmx4g && cd {repo}"
        f" && mvn -B -q -pl {','.join(modules)} -am -DskipTests -Dlicense.skip=true install"
    )


def install_scripts():
    for directory in ("opt-oba", "dispatcher"):
        for source in sorted((EC2_DIR / directory).iterdir()):
            if source.suffix in (".sh", ".py"):
                run("install", "-m", "755", source, OBA)
            elif source.suffix == ".xml":
                run("install", "-m", "644", source, OBA)


def unit_files(services):
    """Finds the files for each unit. A timer also needs the service that it starts."""
    files = []
    for service in services:
        name = Path(service).stem
        files += [*EC2_DIR.glob(f"systemd/{name}.*"), *EC2_DIR.glob(f"dispatcher/{name}.*")]
    return files


def render_env(env):
    lines = ["# AUTO-GENERATED: Written by deploy.py from instances.yml"]
    lines += [f"export {name}={shlex.quote(value)}" for name, value in env.items()]
    return "\n".join(lines) + "\n"


def inactive(services):
    return [s for s in services if subprocess.run(["systemctl", "is-active", "-q", s]).returncode != 0]


def process_ids(services):
    """Returns the process ID of each service. Timers do not have one."""
    result = subprocess.run(["systemctl", "show", "-p", "MainPID", "--value", *services], check=True, stdout=subprocess.PIPE)
    return result.stdout.split()


def feed_counts():
    """Returns the number of entities in each feed, or 0 if a feed is not available."""
    counts = {}
    for feed in ("tripUpdates", "vehiclePositions"):
        try:
            with urllib.request.urlopen(f"{FEED_URL}/{feed}?debug=true", timeout=30) as response:
                counts[feed] = response.read().count(b"entity {")
        except OSError:
            counts[feed] = 0
    return counts


def required_counts(before):
    return {feed: max(MIN_FEED_COUNT, count // 2) for feed, count in before.items()}


def wait_until_healthy(services, required):
    """Waits until, for HEALTHY_FOR_SEC, every service is active without restarting and both feeds have enough entities."""
    deadline = time.monotonic() + HEALTH_TIMEOUT_SEC
    healthy_since = None
    previous_pids = None
    while time.monotonic() < deadline:
        pids, stopped, counts = process_ids(services), inactive(services), feed_counts()
        now = time.monotonic()
        if stopped or any(counts[feed] < required[feed] for feed in required):
            healthy_since = None
        elif healthy_since is None or pids != previous_pids:
            healthy_since = now
        elif now - healthy_since >= HEALTHY_FOR_SEC:
            return
        previous_pids = pids
        print(f"Feed counts {counts}, required {required}, inactive services {stopped}", flush=True)
        time.sleep(HEALTH_POLL_SEC)
    sys.exit(f"ERROR: not healthy after {HEALTH_TIMEOUT_SEC // 60} minutes. The new release is still installed.")


def main():
    name, tag = sys.argv[1:]
    instance = yaml.safe_load((EC2_DIR / "instances.yml").read_text())[name]
    services = instance["services"]

    print(f"Building {tag}", flush=True)
    run_as_oba(f"cd {PREDICTIONS_REPO} && git fetch -q origin --tags && git checkout -q --detach {shlex.quote(tag)}")
    build(
        MAIN_REPO,
        "onebusaway-nyc-queue-broker",
        "onebusaway-nyc-vehicle-tracking-webapp",
        "onebusaway-nyc-gtfsrt-webapp",
    )
    build(PREDICTIONS_REPO, "onebusaway-nyc-predictions-webapp")

    print("Installing", flush=True)
    install_scripts()
    run("install", "-m", "644", *unit_files(services), UNIT_DIR)
    (OBA / "env-local.sh").write_text(render_env(instance["env"]))

    required = required_counts(feed_counts())
    print("Restarting", flush=True)
    run("systemctl", "daemon-reload")
    run("systemctl", "enable", "-q", *services)
    run("systemctl", "restart", *services)
    wait_until_healthy(services, required)
    print(f"Deployed {tag} to {name}", flush=True)


if __name__ == "__main__":
    main()
