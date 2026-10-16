#!/usr/bin/env python3
"""Exercise real delivery/boot code with a fake NoMount API, never root or ADB."""
import os
from pathlib import Path
import shlex
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SYSTEM = "/system_ext/etc/Multimedia_Daemon_List.xml"
ONLINE = "/data/oplus/multimedia/Multimedia_Daemon_Online_List.xml"
FAKE_NM = r'''#!/usr/bin/env python3
import os, pathlib, sys
base = pathlib.Path(os.environ["TEST_API"])
rules = base / "rules"
args = sys.argv[1:]
if args == ["version"]:
    sys.exit(1 if (base / "unavailable").exists() else 0)
if args == ["rule", "list"]:
    if (base / "list_error").exists(): sys.exit(1)
    print(rules.read_text() if rules.exists() else "", end="")
elif args[:2] == ["rule", "add"]:
    with (base / "calls").open("a") as f: f.write("|".join(args[2:]) + "\n")
    if (base / "add_error").exists(): sys.exit(1)
    if not (base / "drop_rule").exists():
        with rules.open("a") as f: f.write(args[2] + " -> " + args[3] + "\n")
else:
    sys.exit(2)
'''
BOUNDARIES = r'''
policy_is_mounted() { return "${TEST_MOUNT_STATUS:-1}"; }
policy_hash() (
    path=$1
    case "$path" in /proc/999/root/*) path=${path#/proc/999/root} ;; esac
    case "$path" in /system_ext/*|/data/oplus/*)
        real=''
        if [ ! -f "$TEST_API/no_content_redirect" ]; then
            real=$(awk -v key="$path" '$1==key && $2=="->" {print $3; exit}' "$TEST_API/rules" 2>/dev/null)
        fi
        if [ -n "$real" ]; then path=$real; else path="$TEST_ROOT$path"; fi
    ;; esac
    sha256sum "$path" 2>/dev/null | awk '{print $1}'
)
policy_targets() {
    [ "$1" = multimedia ] || return 0
    printf '%s\n' 'system|/system_ext/etc/Multimedia_Daemon_List.xml' 'online|/data/oplus/multimedia/Multimedia_Daemon_Online_List.xml'
}
'''

class NoMountTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="nomount-test-")
        self.addCleanup(self.temp.cleanup)
        self.work = Path(self.temp.name)
        self.mod = self.work / "module"
        shutil.copytree(ROOT / "common", self.mod / "common")
        self.api = self.work / "api"
        (self.api / "bin").mkdir(parents=True)
        binary = self.api / "bin/nm"
        binary.write_text(FAKE_NM)
        binary.chmod(0o755)
        (self.mod / ".policy_state").mkdir()
        (self.mod / "policy").mkdir()
        self.env = os.environ.copy()
        self.env.update(POLICY_NOMOUNT_MODULE=str(self.api),
                        POLICY_NOMOUNT_DATA=str(self.work / "api-data"),
                        TEST_API=str(self.api), TEST_ROOT=str(self.work / "stock"))
        self.bash = shutil.which("bash")
        if not self.bash: self.skipTest("Bash required")
        for target in (SYSTEM, ONLINE):
            file = self.work / "stock" / target.lstrip("/")
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_bytes(b"stock\n")

    def shell(self, body, boundaries=""):
        prefix = 'MODDIR=' + shlex.quote(str(self.mod)) + '\nLOG="$MODDIR/test.log"\n'
        prefix += '. "$MODDIR/common/policy.sh"\n' + boundaries
        prefix += '\nmount() { echo FORBIDDEN >&2; return 99; }\nnsenter() { echo FORBIDDEN >&2; return 99; }\n'
        result = subprocess.run([self.bash, "-s"], input=(prefix+body).encode(),
                                env=self.env, capture_output=True, timeout=15)
        self.assertNotIn(b"FORBIDDEN", result.stderr)
        return result

    def rules(self, text):
        (self.api / "rules").write_text(text)

    def manifest(self):
        for id in ("system", "online"):
            (self.mod / "policy" / (id + ".xml")).write_bytes(b"patched\n")
        body = 'stock=$(printf "stock\\n" | sha256sum | cut -d " " -f1)\n'
        body += 'patched=$(printf "patched\\n" | sha256sum | cut -d " " -f1)\n'
        body += ': > "$MODDIR/.policy_state/errors"\n'
        for id, target in (("system", SYSTEM), ("online", ONLINE)):
            body += 'printf "%s\\n" "' + id + '|multimedia|' + target + '|$MODDIR/policy/' + id + '.xml|$stock|$patched|1" >> "$MODDIR/.policy_state/manifest"\n'
        result = self.shell(body)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_backend_requires_enabled_module_and_responsive_api(self):
        self.assertEqual(self.shell("policy_nomount_ready").returncode, 0)
        for marker in ("disable", "remove", "unavailable"):
            with self.subTest(marker=marker):
                file = self.api / marker
                file.touch()
                self.assertNotEqual(self.shell("policy_nomount_ready").returncode, 0)
                file.unlink()
        data = Path(self.env["POLICY_NOMOUNT_DATA"])
        data.mkdir()
        (data / "disable").touch()
        self.assertNotEqual(self.shell("policy_nomount_ready").returncode, 0)

    def test_rule_checks_require_exact_default_uid_pair(self):
        for text, expected in [
            (SYSTEM + " -> /real\n", 0),
            (SYSTEM + " -> /real [UID: 1000]\n", 1),
            (SYSTEM + ".extra -> /real\n", 1),
            (SYSTEM + " (whiteout)\n", 1),
            (SYSTEM + " -> /foreign\n", 1),
        ]:
            with self.subTest(text=text):
                self.rules(text)
                self.assertEqual(self.shell('policy_nomount_matches ' + SYSTEM + ' /real').returncode, expected)

    def test_source_guard_detects_parent_whiteout_uid_and_list_failure(self):
        for text, expected in [("/system_ext -> /real\n", 0),
                               (SYSTEM + " (whiteout)\n", 0),
                               (SYSTEM + " -> /real [UID: 1000]\n", 0),
                               ("/system_ext_extra -> /real\n", 1)]:
            self.rules(text)
            self.assertEqual(self.shell("policy_nomount_active " + SYSTEM).returncode, expected)
        (self.api / "list_error").touch()
        self.assertEqual(self.shell("policy_nomount_active " + SYSTEM).returncode, 2)

    def test_redirected_source_is_never_saved_even_on_reinstall(self):
        source = self.work / "source.xml"
        source.write_text("not a pristine XML")
        self.rules(str(source) + " -> /some-patched-file\n")
        for phase in ("install", "boot"):
            result = self.shell('policy_prepare multimedia protected ' + shlex.quote(str(source)) + ' ' + phase)
            self.assertEqual(result.returncode, 2, result.stderr)
            self.assertFalse((self.mod / ".policy_state/protected.source.xml").exists())

    def test_system_and_online_rules_use_correct_sources_without_mounting(self):
        self.manifest()
        result = self.shell("policy_nomount_apply", BOUNDARIES)
        self.assertEqual(result.returncode, 0, result.stderr)
        system_source = self.mod / "system/system_ext/etc/Multimedia_Daemon_List.xml"
        self.assertEqual(system_source.read_bytes(), b"patched\n")
        self.assertFalse((self.mod / "data").exists())
        self.assertEqual((self.api / "rules").read_text(),
                         SYSTEM + " -> " + str(system_source) + "\n" +
                         ONLINE + " -> " + str(self.mod / "policy/online.xml") + "\n")
        self.assertEqual((self.mod / ".policy_state/errors").read_text(), "")

    def test_unavailable_backend_never_registers_or_falls_back(self):
        self.manifest()
        (self.api / "unavailable").touch()
        self.assertNotEqual(self.shell("policy_nomount_apply", BOUNDARIES).returncode, 0)
        self.assertFalse((self.api / "calls").exists())

    def test_foreign_rule_or_existing_mount_is_not_replaced(self):
        self.manifest()
        self.rules(SYSTEM + " -> /foreign\n" + ONLINE + " -> /foreign2\n")
        self.shell("policy_nomount_apply", BOUNDARIES)
        self.assertFalse((self.api / "calls").exists())
        self.rules("")
        self.env["TEST_MOUNT_STATUS"] = "0"
        self.shell("policy_nomount_apply", BOUNDARIES)
        self.assertFalse((self.api / "calls").exists())

    def test_changed_output_never_publishes_a_system_tree(self):
        self.manifest()
        (self.mod / "policy/system.xml").write_text("tampered")
        self.shell("policy_nomount_apply", BOUNDARIES)
        self.assertFalse((self.mod / "system/system_ext/etc/Multimedia_Daemon_List.xml").exists())
        self.assertIn("system|changed", (self.mod / ".policy_state/errors").read_text())

    def test_successful_cli_exit_without_rule_or_content_is_not_success(self):
        for marker in ("add_error", "drop_rule", "no_content_redirect"):
            with self.subTest(marker=marker):
                (self.mod / ".policy_state/manifest").unlink(missing_ok=True)
                self.manifest()
                self.rules("")
                (self.api / marker).touch()
                self.shell("policy_nomount_apply", BOUNDARIES)
                self.assertIn("system|redirect_failed", (self.mod / ".policy_state/errors").read_text())
                (self.api / marker).unlink()

    def test_boot_clears_only_generated_tree_before_backend_failure(self):
        shutil.copy(ROOT / "post-fs-data.sh", self.mod)
        with (self.mod / "common/policy.sh").open("a") as f: f.write(BOUNDARIES)
        tree = self.mod / "system/system_ext/etc"
        tree.mkdir(parents=True)
        generated = tree / "Multimedia_Daemon_List.xml"
        generated.write_text("stale")
        unrelated = tree / "other.xml"
        unrelated.write_text("keep")
        (self.api / "unavailable").touch()
        result = subprocess.run([self.bash, str(self.mod / "post-fs-data.sh")],
                                env=self.env, capture_output=True, timeout=15)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse(generated.exists())
        self.assertEqual(unrelated.read_text(), "keep")
        self.assertFalse((self.mod / ".policy_state/complete").exists())
        self.assertFalse((self.api / "calls").exists())

    def test_real_boot_prepares_pristine_xml_and_delivers_both_targets(self):
        shutil.copy(ROOT / "post-fs-data.sh", self.mod)
        shutil.copy(ROOT / "post-mount.sh", self.mod)
        library = self.mod / "common/policy.sh"
        # Translate absolute Android paths only at the host filesystem boundary;
        # the actual preparation/cache/XML implementation remains unchanged.
        library.write_text(library.read_text().replace("policy_prepare() (", "policy_prepare_host() (") + BOUNDARIES + r'''
policy_prepare() (
    record="$MODDIR/.policy_state/host-record.$2"
    policy_prepare_host "$1" "$2" "$TEST_ROOT$3" "$4" > "$record"
    code=$?
    sed "s|$TEST_ROOT||g" "$record"
    return "$code"
)
''')
        (self.mod / "common/watch_atlas.sh").write_text("#!/bin/sh\nexit 0\n")
        fixture = (ROOT / "tests/fixtures/multimedia_stock_20260805.xml").read_bytes()
        for target in (SYSTEM, ONLINE):
            (self.work / "stock" / target.lstrip("/")).write_bytes(fixture)
        (self.mod / "packages.txt").write_text("com.salt.music\n")
        # Reproduce the actual device order: Salt early stage runs before
        # NoMount initializes; it must not permanently abandon this boot.
        (self.api / "unavailable").touch()
        result = subprocess.run([self.bash, str(self.mod / "post-fs-data.sh")],
                                env=self.env, capture_output=True, timeout=15)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse((self.mod / ".policy_state/manifest").exists())
        self.assertFalse((self.api / "calls").exists())
        (self.api / "unavailable").unlink()
        result = subprocess.run([self.bash, str(self.mod / "post-mount.sh")],
                                env=self.env, capture_output=True, timeout=15)
        self.assertEqual(result.returncode, 0, result.stderr)
        complete = self.mod / ".policy_state/complete"
        self.assertTrue(complete.exists(), (self.mod / "saltmusic.log").read_text())
        self.assertEqual(complete.read_text().strip(), Path("/proc/sys/kernel/random/boot_id").read_text().strip())
        for id in ("system", "online"):
            self.assertEqual((self.mod / ".policy_state" / (id + ".source.xml")).read_bytes(), fixture)
        self.assertIn("com.salt.music", (self.mod / "system/system_ext/etc/Multimedia_Daemon_List.xml").read_text())
        calls = (self.api / "calls").read_text()
        subprocess.run([self.bash, str(self.mod / "post-fs-data.sh")],
                       env=self.env, capture_output=True, check=True, timeout=15)
        subprocess.run([self.bash, str(self.mod / "post-mount.sh")],
                       env=self.env, capture_output=True, check=True, timeout=15)
        self.assertEqual((self.api / "calls").read_text(), calls)

    def test_install_rejects_missing_backend_before_preparation(self):
        (self.api / "unavailable").touch()
        self.env["MODPATH"] = str(self.mod)
        prefix = "ui_print() { :; }\nabort() { printf '%s\\n' \"$*\"; exit 42; }\n"
        result = subprocess.run([self.bash, "-s"], env=self.env, capture_output=True,
                                input=(prefix + ". " + shlex.quote(str(ROOT / "customize.sh"))).encode(), timeout=15)
        self.assertEqual(result.returncode, 42, result.stderr)
        self.assertIn("NoMount", result.stdout.decode())
        self.assertFalse((self.mod / ".policy_state/manifest").exists())

    def test_service_requires_exact_rule_no_mount_and_correct_content(self):
        self.manifest()
        self.assertEqual(self.shell("policy_nomount_apply", BOUNDARIES).returncode, 0)
        shutil.copy(ROOT / "service.sh", self.mod)
        shutil.copy(ROOT / "module.prop", self.mod)
        with (self.mod / "common/policy.sh").open("a") as f:
            f.write(BOUNDARIES + '\npidof() { printf "999\\n"; }\n')
        with (self.mod / "common/atlas.sh").open("a") as f:
            f.write('\natlas_find_pid() { printf "999\\n"; }\natlas_readiness() { printf "visible\\n"; }\n')
        boot = Path("/proc/sys/kernel/random/boot_id").read_text()
        for name in ("boot_id", "complete"):
            (self.mod / ".policy_state" / name).write_text(boot)
        def status():
            result = subprocess.run([self.bash, str(self.mod / "service.sh"), "--check-only"],
                                    env=self.env, capture_output=True, timeout=15)
            self.assertEqual(result.returncode, 0, result.stderr)
            return (self.mod / "module.prop").read_text()
        self.assertIn("状态: 策略已就绪", status())
        (self.api / "no_content_redirect").touch()
        self.assertNotIn("状态: 策略已就绪", status())
        (self.api / "no_content_redirect").unlink()
        self.env["TEST_MOUNT_STATUS"] = "0"
        self.assertNotIn("状态: 策略已就绪", status())
        self.env["TEST_MOUNT_STATUS"] = "1"
        rules = (self.api / "rules").read_text()
        self.rules(rules.replace(" -> ", " -> /foreign"))
        self.assertNotIn("状态: 策略已就绪", status())
        (self.api / "unavailable").touch()
        self.assertIn("状态: NoMount不可用", status())

    def test_late_service_recovers_once_but_check_only_never_starts_delivery(self):
        self.manifest()
        self.shell("policy_nomount_apply", BOUNDARIES)
        shutil.copy(ROOT / "service.sh", self.mod)
        shutil.copy(ROOT / "module.prop", self.mod)
        with (self.mod / "common/policy.sh").open("a") as f:
            f.write(BOUNDARIES + '\npidof() { printf "999\\n"; }\n')
        with (self.mod / "common/atlas.sh").open("a") as f:
            f.write('\natlas_find_pid() { printf "999\\n"; }\natlas_readiness() { printf "visible\\n"; }\n')
        (self.mod / "common/watch_atlas.sh").write_text("#!/bin/sh\nexit 0\n")
        (self.mod / "post-mount.sh").write_text(r'''#!/bin/sh
mod=$(dirname "$0")
printf 'called\n' >> "$mod/delivery-calls"
cat /proc/sys/kernel/random/boot_id > "$mod/.policy_state/complete"
''')
        (self.mod / ".policy_state/boot_id").write_text(Path("/proc/sys/kernel/random/boot_id").read_text())
        def run(args):
            return subprocess.run([self.bash, str(self.mod / "service.sh"), *args],
                                  env=self.env, capture_output=True, check=True, timeout=15)
        run(["--check-only"])
        self.assertFalse((self.mod / "delivery-calls").exists())
        run([])
        self.assertEqual((self.mod / "delivery-calls").read_text(), "called\n")
        self.assertIn("状态: 策略已就绪", (self.mod / "module.prop").read_text())
        run([])
        self.assertEqual((self.mod / "delivery-calls").read_text(), "called\n")

    def test_arbitrary_delivery_target_is_refused(self):
        self.assertNotEqual(self.shell("policy_delivery_path /system/bin/su /somewhere").returncode, 0)

if __name__ == "__main__":
    unittest.main()
