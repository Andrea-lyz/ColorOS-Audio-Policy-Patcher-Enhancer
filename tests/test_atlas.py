#!/usr/bin/env python3
"""Host-only Atlas view/identity checks; no mounting or ADB."""
import os
import pathlib
import shlex
import shutil
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]

class AtlasTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="atlas-test-")
        self.addCleanup(self.temp.cleanup)
        self.work = pathlib.Path(self.temp.name)
        self.shell = shutil.which("bash")
        if not self.shell:
            self.skipTest("Bash is required")

    def run_shell(self, body):
        prefix = (
            "MODDIR=" + shlex.quote(str(ROOT)) + "\n"
            "LOG=" + shlex.quote(str(self.work / "log")) + "\n"
            '. "$MODDIR/common/policy.sh"\n'
            '. "$MODDIR/common/atlas.sh"\n'
            'mount() { echo FORBIDDEN >&2; return 99; }\n'
            'nsenter() { echo FORBIDDEN >&2; return 99; }\n'
        )
        result = subprocess.run([self.shell, "-s"], input=(prefix + body).encode(),
                                capture_output=True, timeout=10)
        self.assertNotIn(b"FORBIDDEN", result.stderr)
        return result

    def test_status_keeps_waiting_mismatch_and_ready(self):
        for state, expected in {
            "waiting": "策略已交付，等待Atlas启动",
            "identity": "策略已交付，Atlas身份待核验",
            "mismatch": "策略已交付，Atlas策略不可见",
            "checking": "策略已交付，Atlas文件复核中",
            "visible": "策略已就绪",
        }.items():
            with self.subTest(state=state):
                result = self.run_shell("policy_status_select 3 0 0 " + state + " 0\n")
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(result.stdout.decode().strip(), expected)

    def test_status_keeps_delivery_core_and_preparation_failures(self):
        for args, expected in [
            ("0 3 0 visible 0", "未就绪，请检查模块日志"),
            ("2 1 0 visible 0", "部分策略就绪，请检查模块日志"),
            ("3 0 1 visible 0", "策略已交付，系统进程视图异常"),
            ("3 0 0 visible 1", "部分策略就绪，请检查模块日志"),
        ]:
            with self.subTest(args=args):
                result = self.run_shell("policy_status_select " + args + "\n")
                self.assertEqual(result.stdout.decode().strip(), expected)

    def test_readiness_rejects_stale_boot_pid_starttime_and_namespace(self):
        module = self.work / "module"
        state = module / ".policy_state"
        state.mkdir(parents=True)
        for key, expected in [
            ("", "checking"),
            ("boot-1|999|100|mnt:[2]", "visible"),
            ("old-boot|999|100|mnt:[2]", "checking"),
            ("boot-1|998|100|mnt:[2]", "checking"),
            ("boot-1|999|101|mnt:[2]", "checking"),
            ("boot-1|999|100|mnt:[3]", "checking"),
        ]:
            with self.subTest(key=key):
                (state / "atlas_verified").write_text(key + "\n")
                result = self.run_shell(
                    "MODDIR=" + shlex.quote(str(module)) + "\n"
                    "atlas_identity() { printf '100|mnt:[2]\\n'; }\n"
                    "atlas_view_ready() { return 0; }\n"
                    "atlas_readiness 999 boot-1\n"
                )
                self.assertEqual(result.stdout.decode().strip(), expected)

    def test_missing_view_does_not_report_ready(self):
        result = self.run_shell(
            "atlas_identity() { printf '100|mnt:[2]\\n'; }\n"
            "atlas_view_ready() { return 1; }\n"
            "atlas_readiness 999 boot-1\n"
        )
        self.assertEqual(result.stdout.strip(), b"mismatch")

    def test_verify_is_read_only_and_requires_identity_and_content(self):
        for identity, view, expected in [(0, 0, 0), (0, 1, 1), (1, 0, 2)]:
            with self.subTest(identity=identity, view=view):
                result = self.run_shell(
                    "atlas_identity() { printf '100|mnt:[2]\\n'; return %d; }\n"
                    "atlas_view_ready() { return %d; }\natlas_verify 999\n" % (identity, view)
                )
                self.assertEqual(result.returncode, expected, result.stderr)

    def test_verify_rejects_process_rotation_during_read(self):
        marker = shlex.quote(str(self.work / "called"))
        result = self.run_shell(
            "atlas_identity() { if [ -f " + marker + " ]; then printf '101|mnt:[3]\\n'; "
            "else touch " + marker + "; printf '100|mnt:[2]\\n'; fi; }\n"
            "atlas_view_ready() { return 0; }\natlas_verify 999\n"
        )
        self.assertNotEqual(result.returncode, 0)

    def test_real_unrelated_process_cannot_be_an_atlas_target(self):
        result = self.run_shell("atlas_identity " + str(os.getpid()))
        self.assertNotEqual(result.returncode, 0)

if __name__ == "__main__":
    unittest.main()
