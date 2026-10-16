#!/usr/bin/env python3
"""Run the actual observer script with fake process/mount boundaries, never ADB."""
import os
import pathlib
import shutil
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
FAKES = r"""
atlas_candidates() {
    n=0
    [ ! -f "$MODDIR/scans" ] || n=$(cat "$MODDIR/scans")
    n=$((n + 1))
    printf '%s\n' "$n" > "$MODDIR/scans"
    if [ "$SCENARIO" = discovery_error ]; then return 126; fi
    if [ "$SCENARIO" = late ] && [ "$n" -lt 2 ]; then return 1; fi
    printf '%s\n' 4242
}
atlas_identity() {
    n=$(cat "$MODDIR/scans")
    if [ "$SCENARIO" = denied ]; then return 15; fi
    if [ "$SCENARIO" = transient ] && [ "$n" -lt 2 ]; then return 15; fi
    count=0
    [ ! -f "$MODDIR/repairs" ] || count=$(wc -l < "$MODDIR/repairs")
    if [ "$SCENARIO" = rotation ] && [ "$count" -gt 0 ]; then
        printf '%s\n' '101|mnt:[3]'
    else
        printf '%s\n' '100|mnt:[2]'
    fi
}
atlas_verify() {
    printf '%s\n' repair >> "$MODDIR/repairs"
    [ "$SCENARIO" != repair_error ]
}
"""

class ObserverTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="atlas-observer-")
        self.addCleanup(self.temp.cleanup)
        self.module = pathlib.Path(self.temp.name) / "module"
        self.module.mkdir()
        shutil.copytree(ROOT / "common", self.module / "common")
        library = self.module / "common/atlas.sh"
        library.write_text(library.read_text(encoding="utf-8") + FAKES, encoding="utf-8")
        state = self.module / ".policy_state"
        state.mkdir()
        self.boot = pathlib.Path("/proc/sys/kernel/random/boot_id").read_text().strip()
        (state / "complete").write_text(self.boot + "\n")
        (self.module / "service.sh").write_text(
            '#!/bin/sh\nprintf "%s\\n" "$*" >> "$(dirname "$0")/status_calls"\n'
        )
        self.bin = self.module / "bin"
        self.bin.mkdir()
        for name, body in [
            ("sleep", "exit 0"),
            ("nsenter", "echo REAL_NSENTER_MUST_NOT_RUN >&2; exit 99"),
            ("mount", "echo REAL_MOUNT_MUST_NOT_RUN >&2; exit 99"),
        ]:
            file = self.bin / name
            file.write_text("#!/bin/sh\n" + body + "\n")
            file.chmod(0o755)

    def run_observer(self, scenario):
        env = os.environ.copy()
        env["SCENARIO"] = scenario
        env["PATH"] = str(self.bin) + os.pathsep + env["PATH"]
        shell = shutil.which("bash")
        if not shell:
            self.skipTest("Bash is required")
        result = subprocess.run(
            [shell, str(self.module / "common/watch_atlas.sh"), str(self.module)],
            env=env, capture_output=True, timeout=20,
        )
        self.assertNotIn(b"REAL_NSENTER_MUST_NOT_RUN", result.stderr)
        self.assertNotIn(b"REAL_MOUNT_MUST_NOT_RUN", result.stderr)
        return result

    def read(self, name):
        file = self.module / name
        return file.read_text(encoding="utf-8") if file.exists() else ""

    def assert_verified(self, identity="100|mnt:[2]"):
        self.assertEqual(
            self.read(".policy_state/atlas_verified").strip(),
            self.boot + "|4242|" + identity,
        )
        self.assertEqual(self.read("status_calls").strip(), "--check-only")
        self.assertFalse(list((self.module / ".policy_state").glob("*.lock")))

    def test_late_process_is_retried_and_verified_twice(self):
        result = self.run_observer("late")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.read("scans").strip(), "3")
        self.assertEqual(len(self.read("repairs").splitlines()), 2)
        self.assert_verified()

    def test_transient_identity_failure_is_logged_and_retried(self):
        result = self.run_observer("transient")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("rc=15 reason=namespace_unavailable", self.read("saltmusic.log"))
        self.assertEqual(self.read("scans").strip(), "3")
        self.assert_verified()

    def test_permanent_identity_failure_keeps_precise_timeout_phase(self):
        result = self.run_observer("denied")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.read("scans").strip(), "120")
        self.assertEqual(self.read("repairs"), "")
        self.assertEqual(self.read(".policy_state/atlas_verified"), "")
        log = self.read("saltmusic.log")
        self.assertEqual(log.count("identity rejected:"), 1)
        self.assertIn("phase=identity:4242:namespace_unavailable", log)

    def test_discovery_execution_failure_is_not_silent_process_absence(self):
        result = self.run_observer("discovery_error")
        self.assertEqual(result.returncode, 0, result.stderr)
        log = self.read("saltmusic.log")
        self.assertEqual(log.count("discovery failed:"), 1)
        self.assertIn("phase=discovery:rc=126", log)
        self.assertEqual(self.read("repairs"), "")

    def test_identity_change_resets_double_sampling(self):
        result = self.run_observer("rotation")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(self.read("repairs").splitlines()), 3)
        self.assert_verified("101|mnt:[3]")

    def test_view_failure_stops_without_verified_marker(self):
        result = self.run_observer("repair_error")
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(len(self.read("repairs").splitlines()), 1)
        self.assertEqual(self.read(".policy_state/atlas_verified"), "")
        self.assertIn("guard/verification failed", self.read("saltmusic.log"))

    def test_disabled_module_never_discovers_or_verifies(self):
        (self.module / "disable").touch()
        result = self.run_observer("late")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.read("scans"), "")
        self.assertEqual(self.read("repairs"), "")
        self.assertEqual(self.read("status_calls"), "")

    def test_stale_completion_refuses_to_start(self):
        (self.module / ".policy_state/complete").write_text("previous-boot\n")
        result = self.run_observer("late")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.read("scans"), "")
        self.assertEqual(self.read("repairs"), "")

if __name__ == "__main__":
    unittest.main()
