import subprocess
import unittest
from pathlib import Path
from unittest import mock

import yaml

import deploy

EC2_DIR = Path(__file__).resolve().parent.parent
INSTANCES = yaml.safe_load((EC2_DIR / "instances.yml").read_text())
WORKFLOW = EC2_DIR.parent.parent / ".github/workflows/deploy.yml"


class InstancesTest(unittest.TestCase):
    def test_workflow_lists_every_instance(self):
        # PyYAML reads the key "on" as True.
        inputs = yaml.safe_load(WORKFLOW.read_text())[True]["workflow_dispatch"]["inputs"]
        self.assertEqual(inputs["instance"]["options"], list(INSTANCES))

    def test_every_service_has_a_unit_file(self):
        for name, instance in INSTANCES.items():
            files = {path.name for path in deploy.unit_files(instance["services"])}
            self.assertLessEqual(set(instance["services"]), files, name)

    def test_every_variable_is_used_by_a_script(self):
        scripts = "".join(path.read_text() for path in (EC2_DIR / "opt-oba").glob("*.sh"))
        for name, instance in INSTANCES.items():
            for variable in instance["env"]:
                self.assertIn(variable, scripts, name)

    def test_archive_prefixes_are_unique(self):
        for variable in ("OBA_ARCHIVER_S3_PREFIX", "OBA_INF_ARCHIVER_S3_PREFIX"):
            prefixes = [i["env"][variable] for i in INSTANCES.values() if variable in i["env"]]
            self.assertEqual(len(prefixes), len(set(prefixes)), variable)

    def test_bash_reads_the_same_values(self):
        for name, instance in INSTANCES.items():
            for variable, value in instance["env"].items():
                script = deploy.render_env(instance["env"]) + f'printf %s "${variable}"'
                result = subprocess.run(["bash", "-euc", script], check=True, stdout=subprocess.PIPE)
                self.assertEqual(result.stdout.decode(), value, name)


class HealthTest(unittest.TestCase):
    def wait(self, pids=(1,), stopped=((),), counts=(500,)):
        """Runs the health check with one value per poll; the last value repeats. Returns how long it took."""
        clock = [0]

        def poll(values):
            return values[min(clock[0] // deploy.HEALTH_POLL_SEC, len(values) - 1)]

        def sleep(seconds):
            clock[0] += seconds

        with mock.patch.multiple(
            deploy,
            process_ids=lambda _: [poll(pids)],
            inactive=lambda _: list(poll(stopped)),
            feed_counts=lambda: {"tripUpdates": poll(counts)},
            print=mock.DEFAULT,
            create=True,
        ), mock.patch.multiple(deploy.time, monotonic=lambda: clock[0], sleep=sleep):
            deploy.wait_until_healthy(["app"], {"tripUpdates": 100})
        return clock[0]

    def test_waits_until_the_feed_is_stable(self):
        self.assertEqual(self.wait(counts=(0, 99, 500)), 2 * deploy.HEALTH_POLL_SEC + deploy.HEALTHY_FOR_SEC)

    def test_a_restart_starts_the_wait_again(self):
        self.assertEqual(self.wait(pids=(1, 1, 1, 2)), 3 * deploy.HEALTH_POLL_SEC + deploy.HEALTHY_FOR_SEC)

    def test_fails_if_never_healthy(self):
        for problem in ({"counts": (99,)}, {"stopped": (("app",),)}, {"pids": range(1000)}):
            with self.subTest(problem), self.assertRaises(SystemExit):
                self.wait(**problem)

    def test_required_counts(self):
        self.assertEqual(deploy.required_counts({"a": 4000, "b": 0}), {"a": 2000, "b": 100})


if __name__ == "__main__":
    unittest.main()
