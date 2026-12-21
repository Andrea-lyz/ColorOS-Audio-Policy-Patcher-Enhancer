#!/usr/bin/env python3
"""88.2 kHz direct output and installation/migration, with a fake NoMount API and fake libraries.

The stock libraries are not redistributable, so the host libraries only carry the original
bytes at the patched offsets. Set DIRECT_STOCK_DIR to a directory holding the two real files
to check the published hashes as well.
"""
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
sys.dont_write_bytecode = True
import build_direct  # noqa: E402

EXT = "/system_ext/lib64/libaudiopolicyextimpl.so"
APM = "/system/lib64/libaudiopolicymanagerdefault.so"
XML = "/system_ext/etc/Multimedia_Daemon_List.xml"
# file offset -> (original, patched)
PATCHES = {
    EXT: {0x4c9a4: ("1fd90571", "1f5d0571")},
    APM: {0x4f310: ("1fdd0571", "1f610571"),
          0x4f2b0: ("410b0054", "5a000014"),
          0x4f538: ("00" * 20, "e8ee41b9e94740b93f01086b01f8ff5412000014")},
}
# The volume part, which Dolby module 1.5.6 does not have; test_direct_volume.py runs its code.
WRITTEN = dict(build_direct.shell_patches())
VOLUME = {0xb553c: "0041201e", 0xd7380: "00" * 192, 0xd0: "80930a0000000000" * 2}
PATCHES[APM].update({offset: (old, WRITTEN[offset].hex()) for offset, old in VOLUME.items()})
FAKE_NM = r'''#!/usr/bin/env python3
import os, pathlib, sys
base = pathlib.Path(os.environ["TEST_API"])
rules = base / "rules"
lines = rules.read_text().splitlines() if rules.exists() else []
args = sys.argv[1:]
if args == ["version"]: sys.exit(1 if (base / "unavailable").exists() else 0)
if args == ["rule", "list"]:
    print("\n".join(lines))
elif args[:2] == ["rule", "add"]:
    with (base / "calls").open("a") as f: f.write("add " + args[2] + "\n")
    if args[2] in ((base / "refuse").read_text().split() if (base / "refuse").exists() else []): sys.exit(1)
    rules.write_text("\n".join([l for l in lines if not l.startswith(args[2] + " ")] + [args[2] + " -> " + args[3]]) + "\n")
elif args[:2] == ["rule", "del"]:
    with (base / "calls").open("a") as f: f.write("del " + args[2] + "\n")
    rules.write_text("".join(l + "\n" for l in lines if not l.startswith(args[2] + " ")))
else:
    sys.exit(2)
'''
# Android paths resolve through the fake rules, then to the fake system root.
HOST_POLICY = r'''
policy_is_mounted() { return "${TEST_MOUNT_STATUS:-1}"; }
policy_hash() (
    path=${1#/proc/999/root}
    case "$path" in "$TEST_ROOT"/*|"$MODDIR"/*) ;; /system/*|/system_ext/*|/data/oplus/*)
        real=$(awk -v key="$path" '$1==key && $2=="->" {print $3; exit}' "$TEST_API/rules" 2>/dev/null)
        path=${real:-$TEST_ROOT$path}
    ;; esac
    [ -f "$path" ] && sha256sum "$path" | awk '{print $1}'
)
policy_targets() {
    [ "$1" = multimedia ] && [ -f "$TEST_ROOT/system_ext/etc/Multimedia_Daemon_List.xml" ] || return 0
    printf '%s\n' 'multimedia_system_ext|/system_ext/etc/Multimedia_Daemon_List.xml'
}
'''
HOST_PREPARE = r'''
policy_prepare() (
    record="$MODDIR/.policy_state/host-record.$2"
    policy_prepare_host "$1" "$2" "$TEST_ROOT$3" "$4" > "$record"
    code=$?
    sed "s|$TEST_ROOT||g" "$record"
    return "$code"
)
'''
HOST_DIRECT = r'''
DIRECT_ROOT=$TEST_ROOT
direct_set_label() { :; }
direct_label_ok() { :; }
direct_audio_pid() { head -n 1 "$TEST_API/audio" 2>/dev/null; }
direct_resetprop() { printf '%s=%s\n' "$1" "$2" >> "$TEST_API/props"; }
getprop() {
    if [ "$1" = sys.boot_completed ]; then printf '1\n'
    else sed -n "s/^$1=//p" "$TEST_API/props" 2>/dev/null | tail -n 1
    fi
}
# every sleep moves on to the next recorded audioserver pid
sleep() { [ "$(wc -l < "$TEST_API/audio")" -lt 2 ] || sed -i 1d "$TEST_API/audio"; }
'''


def sha(data):
    return hashlib.sha256(data).hexdigest()


class Base(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="direct-test-")
        self.addCleanup(temp.cleanup)
        self.work = Path(temp.name)
        self.root = self.work / "root"
        self.api = self.work / "api"
        (self.api / "bin").mkdir(parents=True)
        (self.api / "bin/nm").write_text(FAKE_NM)
        (self.api / "bin/nm").chmod(0o755)
        self.stock, self.patched = {}, {}
        for target, changes in PATCHES.items():
            data = bytearray(os.urandom(64) * (0xd8000 // 64))
            for offset, (old, _) in changes.items():
                data[offset:offset + len(old) // 2] = bytes.fromhex(old)
            self.stock[target] = bytes(data)
            for offset, (_, new) in changes.items():
                data[offset:offset + len(new) // 2] = bytes.fromhex(new)
            self.patched[target] = bytes(data)
            self.system(target, self.stock[target])
        old = bytearray(self.patched[APM])
        for offset, before in VOLUME.items():
            old[offset:offset + len(before) // 2] = bytes.fromhex(before)
        self.dolby_files = {EXT: self.patched[EXT], APM: bytes(old)}
        self.system(XML, (ROOT / "tests/fixtures/multimedia_stock_20260805.xml").read_bytes())
        self.boot = Path("/proc/sys/kernel/random/boot_id").read_text().strip()
        self.env = dict(os.environ, POLICY_NOMOUNT_MODULE=str(self.api),
                        POLICY_NOMOUNT_DATA=str(self.work / "api-data"),
                        POLICY_MODULES=str(self.work / "modules"),
                        TEST_API=str(self.api), TEST_ROOT=str(self.root))

    def system(self, target, data):
        file = self.root / target.lstrip("/")
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_bytes(data)

    def module(self, where):
        """A copy of the source tree whose Android boundaries point at the host."""
        shutil.copytree(ROOT / "common", where / "common")
        for name in ("module.prop", "packages.txt", "config.conf", "post-fs-data.sh", "post-mount.sh", "service.sh"):
            shutil.copy(ROOT / name, where)
        library = where / "common/policy.sh"
        library.write_text(library.read_text().replace("policy_prepare() (", "policy_prepare_host() (") + HOST_POLICY + HOST_PREPARE)
        hashes = "".join(f"DIRECT_{key}_{kind}={sha(files[target])}\n" for key, target in (("EXT", EXT), ("APM", APM))
                         for kind, files in (("STOCK", self.stock), ("OUT", self.patched), ("V156", self.dolby_files)))
        with (where / "common/direct.sh").open("a") as f:
            f.write(HOST_DIRECT + hashes)
        (where / "common/watch_atlas.sh").write_text("#!/bin/sh\nexit 0\n")
        return where

    def rules(self):
        file = self.api / "rules"
        return dict(line.split(" -> ") for line in file.read_text().splitlines()) if file.exists() else {}

    def calls(self):
        file = self.api / "calls"
        return file.read_text().splitlines() if file.exists() else []

    def run_sh(self, *args, **kw):
        return subprocess.run(["sh", *map(str, args)], env=self.env, capture_output=True, timeout=30, **kw)


class DirectTests(Base):
    def setUp(self):
        super().setUp()
        self.mod = self.work / "modules/coloros_music_enhance"
        self.mod.mkdir(parents=True)
        self.module(self.mod)
        self.state = self.mod / ".policy_state"

    def start(self):
        """The boot stages before audioserver exists."""
        (self.api / "audio").write_text("")
        for lock in ("boot_id", "complete"):
            (self.state / lock).unlink(missing_ok=True)
        for script in ("post-fs-data.sh", "post-mount.sh"):
            result = self.run_sh(self.mod / script)
            self.assertEqual((result.returncode, result.stderr), (0, b""))

    def shell(self, body):
        text = f'MODDIR="{self.mod}"\nLOG="$MODDIR/enhance.log"\n. "$MODDIR/common/policy.sh"\n. "$MODDIR/common/direct.sh"\n' + body
        return self.run_sh("-s", input=text.encode())

    def confirm(self, *pids):
        (self.api / "audio").write_text("".join(f"{p}\n" for p in pids))
        self.shell(f"direct_confirm {self.boot}")

    def status(self):
        if not (self.api / "audio").read_text().strip():
            (self.api / "audio").write_text("999\n")
        return self.shell(f"direct_status {self.boot}").stdout.decode().strip()

    def record(self):
        return (self.state / "direct").read_text().strip().split("|")

    def setting(self, value):
        file = self.mod / "config.conf"
        file.write_text(file.read_text().replace("DIRECT_88K=1", f"DIRECT_88K={value}"))

    def test_boot_delivers_both_patched_copies_and_the_policy(self):
        self.start()
        self.assertEqual(self.record(), [self.boot, "active"])
        for target in (EXT, APM):
            copy = self.rules()[target]
            self.assertEqual(copy, f"{self.mod}/direct/{target.rsplit('/', 1)[1]}")
            self.assertEqual(Path(copy).read_bytes(), self.patched[target])
            self.assertEqual((self.root / target.lstrip("/")).read_bytes(), self.stock[target])
        self.assertIn(XML, self.rules())
        self.assertTrue((self.state / "complete").exists())
        self.assertEqual(self.status(), "88.2k直通已生效，音量自动补偿")
        # a damaged copy is rebuilt from the stock file on the next boot
        (self.api / "rules").unlink()
        (self.mod / "direct" / EXT.rsplit("/", 1)[1]).write_bytes(b"damaged")
        self.start()
        self.assertEqual(self.record()[1], "active")

    def test_setting_off_changes_nothing(self):
        self.setting(0)
        self.start()
        self.assertEqual(self.record()[1], "off")
        self.assertNotIn(EXT, self.rules())
        self.assertIn(XML, self.rules())
        self.assertEqual(self.status(), "88.2k直通已关")

    def test_old_dolby_module_keeps_providing_the_same_files(self):
        lines = []
        for target in (EXT, APM):
            file = self.work / "dolby" / target.rsplit("/", 1)[1]
            file.parent.mkdir(exist_ok=True)
            file.write_bytes(self.dolby_files[target])
            lines.append(f"{target} -> {file}\n")
        (self.api / "rules").write_text("".join(lines))
        self.start()
        self.assertEqual(self.record()[1], "external")
        self.assertFalse([c for c in self.calls() if "lib64" in c])
        self.assertEqual(self.status(), "88.2k直通由旧版杜比模块提供")
        # turning it off here cannot turn it off there, so the status must not claim so
        self.setting(0)
        self.start()
        self.assertEqual(self.status(), "88.2k直通由旧版杜比模块提供")
        self.assertEqual(len([t for t in self.rules() if "lib64" in t]), 2)

    def props(self):
        file = self.api / "props"
        return file.read_text().splitlines() if file.exists() else []

    def volume(self, value):
        file = self.mod / "config.conf"
        file.write_text(re.sub(r"(?m)^DIRECT_VOLUME=.*$", f"DIRECT_VOLUME={value}", file.read_text()))
        (self.api / "rules").unlink(missing_ok=True)
        (self.api / "props").unlink(missing_ok=True)
        (self.state / "direct.try").unlink(missing_ok=True)
        self.start()
        self.assertEqual(self.record()[1], "active")
        return self.props(), self.status().removeprefix("88.2k直通已生效")

    def test_volume_setting(self):
        auto = "，音量自动补偿"
        for value, prop, text in (("0", 0, auto), ("3", 3, auto + "+3dB"), ("+12", 12, auto + "+12dB"),
                                  ("-4", -4, auto + "-4dB"), ("-12  # louder", -12, auto + "-12dB"), ("off", -100, "")):
            with self.subTest(value=value):
                self.assertEqual(self.volume(value), ([f"debug.cme.direct_volume={prop}"], text))
        self.assertNotIn("DIRECT_VOLUME", (self.mod / "enhance.log").read_text())

    def test_invalid_volume_setting_falls_back_to_automatic(self):
        for value in ("13", "-13", "100", "1.5", "on", "$(reboot)", "--3"):
            with self.subTest(value=value):
                (self.mod / "enhance.log").unlink(missing_ok=True)
                self.assertEqual(self.volume(value), (["debug.cme.direct_volume=0"], "，音量自动补偿"))
                self.assertIn("DIRECT_VOLUME is not off or -12..12", (self.mod / "enhance.log").read_text())
        self.assertEqual(self.volume("")[0], ["debug.cme.direct_volume=0"])

    def test_direct_still_works_when_the_property_cannot_be_set(self):
        with (self.mod / "common/direct.sh").open("a") as f:
            f.write("\ndirect_resetprop() { return 1; }\n")
        self.assertEqual(self.volume("off"), ([], "，音量自动补偿"))
        self.assertIn("stays automatic", (self.mod / "enhance.log").read_text())

    def test_no_volume_property_without_our_own_delivery(self):
        self.setting(0)
        self.start()
        self.assertEqual(self.props(), [])

    def test_other_system_build_only_skips_direct(self):
        self.system(APM, self.stock[APM] + b"newer build")
        self.start()
        self.assertEqual(self.record()[1], "unsupported")
        self.assertEqual(list(self.rules()), [XML])
        self.assertEqual(self.status(), "88.2k直通不支持此系统版本")

    def test_foreign_rule_or_mount_is_left_alone(self):
        (self.work / "foreign").write_bytes(b"foreign")
        (self.api / "rules").write_text(f"{APM} -> {self.work}/foreign\n")
        self.start()
        self.assertEqual(self.record()[1], "conflict")
        self.assertEqual(self.rules()[APM], f"{self.work}/foreign")
        self.assertNotIn(EXT, self.rules())
        self.assertFalse([c for c in self.calls() if "lib64" in c])

    def test_never_applies_under_a_running_audioserver(self):
        (self.state).mkdir(exist_ok=True)
        (self.api / "audio").write_text("999\n")
        self.shell(f"direct_apply {self.boot}")
        self.assertEqual(self.record()[1], "late")
        self.assertEqual(self.rules(), {})
        self.assertEqual(self.status(), "88.2k直通重启后生效")

    def test_partial_delivery_is_withdrawn(self):
        (self.api / "refuse").write_text(APM)
        self.start()
        self.assertEqual(self.record()[1], "failed")
        self.assertEqual(list(self.rules()), [XML])
        self.assertFalse((self.state / "direct.try").exists())
        self.assertEqual(self.status(), "88.2k直通未生效，请检查模块日志")

    def test_policy_failure_does_not_stop_direct(self):
        self.system(XML, b"<broken")
        self.start()
        self.assertEqual(self.record()[1], "active")
        self.assertNotIn(XML, self.rules())

    def test_two_unfinished_boots_disable_direct_until_reinstalled(self):
        for expected in ("active", "active", "blocked", "blocked"):
            (self.api / "rules").unlink(missing_ok=True)
            self.start()
            self.assertEqual(self.record()[1], expected)
        self.assertEqual(list(self.rules()), [XML])
        self.assertIn("已停用", self.status())
        # switching it off for one boot also clears the block
        self.setting(0)
        self.start()
        self.assertFalse((self.state / "direct.try").exists())

    def test_finished_boot_clears_the_counter(self):
        self.start()
        self.assertEqual((self.state / "direct.try").read_text(), "1\n")
        self.confirm(999)
        self.assertFalse((self.state / "direct.try").exists())
        self.assertEqual(self.status(), "88.2k直通已生效，音量自动补偿")

    def test_one_audioserver_restart_is_tolerated(self):
        self.start()
        self.confirm(999, 1000)
        self.assertFalse((self.state / "direct.try").exists())
        self.assertEqual(self.record()[1], "active")

    def test_crashing_audioserver_gets_the_stock_files_back(self):
        self.start()
        self.confirm(*range(900, 940))
        self.assertEqual(self.record()[1], "blocked")
        self.assertEqual(list(self.rules()), [XML])
        (self.api / "rules").unlink()
        self.start()
        self.assertEqual(self.record()[1], "blocked")

    def test_record_from_another_boot_is_not_reported(self):
        self.start()
        self.assertEqual(self.shell("direct_status other-boot").stdout.decode().strip(), "88.2k直通重启后生效")

    def test_service_writes_both_states_and_warns_about_the_old_module(self):
        self.start()
        (self.api / "audio").write_text("999\n")
        (self.state / "errors").write_text("")      # the host system has no MetaAudio policy
        with (self.mod / "common/policy.sh").open("a") as f:
            f.write('\npidof() { printf "999\\n"; }\n')
        with (self.mod / "common/atlas.sh").open("a") as f:
            f.write('\natlas_find_pid() { printf "999\\n"; }\natlas_readiness() { printf "visible\\n"; }\n')
        def prop():
            result = self.run_sh(self.mod / "service.sh", "--check-only")
            self.assertEqual(result.returncode, 0, result.stderr)
            return (self.mod / "module.prop").read_text()
        text = prop()
        self.assertIn("状态: 策略已就绪；88.2k直通已生效，音量自动补偿\n", text)
        self.assertIn("\nupdateJson=https://", text)
        legacy = self.work / "modules/SaltMusicEnhance"
        legacy.mkdir()
        self.assertIn("请先卸载旧版Salt Music音频增强", prop())
        (legacy / "remove").touch()
        self.assertNotIn("请先卸载", prop())

    def test_service_updates_the_status_after_a_withdrawal(self):
        self.start()
        (self.api / "audio").write_text("".join(f"{p}\n" for p in range(900, 960)))
        with (self.mod / "common/policy.sh").open("a") as f:
            f.write('\npidof() { printf "999\\n"; }\n')
        self.assertEqual(self.run_sh(self.mod / "service.sh").returncode, 0)
        for _ in range(100):
            if "已停用" in (self.mod / "module.prop").read_text(): break
            time.sleep(0.1)
        self.assertIn("88.2k直通因开机异常已停用", (self.mod / "module.prop").read_text())
        self.assertNotIn(EXT, self.rules())

    @unittest.skipUnless(os.environ.get("DIRECT_STOCK_DIR"), "real stock libraries not available")
    def test_published_hashes_match_the_real_libraries(self):
        source = (ROOT / "common/direct.sh").read_text()
        for key, target in (("EXT", EXT), ("APM", APM)):
            data = bytearray((Path(os.environ["DIRECT_STOCK_DIR"]) / target.rsplit("/", 1)[1]).read_bytes())
            self.assertIn(f"DIRECT_{key}_STOCK={sha(data)}\n", source)
            for offset, (old, new) in PATCHES[target].items():
                if offset != 0x4f538:
                    self.assertEqual(data[offset:offset + len(old) // 2].hex(), old)
                data[offset:offset + len(new) // 2] = bytes.fromhex(new)
            self.assertIn(f"DIRECT_{key}_OUT={sha(data)}\n", source)
        for offset, before in VOLUME.items():
            data[offset:offset + len(before) // 2] = bytes.fromhex(before)
        self.assertIn(f"DIRECT_APM_V156={sha(data)}\n", source)


class InstallTests(Base):
    def setUp(self):
        super().setUp()
        self.modules = self.work / "modules"
        self.modules.mkdir()
        self.legacy = self.modules / "SaltMusicEnhance"
        self.new = self.work / "update"
        self.new.mkdir()
        self.module(self.new)
        self.env["MODPATH"] = str(self.new)

    def install(self, expect=0):
        prefix = ('ui_print() { printf "%s\\n" "$*"; }\nabort() { printf "%s\\n" "$*"; exit 42; }\n'
                  'set_perm() { :; }\nset_perm_recursive() { :; }\n')
        result = self.run_sh("-s", input=(prefix + f'. "{ROOT}/customize.sh"\n').encode())
        self.assertEqual(result.returncode, expect, result.stdout.decode() + result.stderr.decode())
        return result.stdout.decode()

    def old_module(self):
        (self.legacy / ".policy_state").mkdir(parents=True)
        (self.legacy / "packages.txt").write_text("com.salt.music\ncom.example.player\n")
        (self.legacy / ".policy_state/multimedia_online.source.xml").write_text("original")

    def dolby(self, value):
        (self.modules / "dolby_pjz110_fix").mkdir()
        (self.modules / "dolby_pjz110_fix/config.conf").write_text(f"AC4_MC=1\nDIRECT_88K={value}\n")

    def direct(self):
        return self.option("DIRECT_88K")

    def option(self, name):
        lines = [x for x in (self.new / "config.conf").read_text().splitlines() if x.startswith(name + "=")]
        self.assertEqual(len(lines), 1)
        return lines[0]

    def test_clean_install(self):
        text = self.install()
        self.assertEqual(self.direct(), "DIRECT_88K=1")
        self.assertEqual(self.option("DIRECT_VOLUME"), "DIRECT_VOLUME=0")
        self.assertIn("88.2kHz 起直通", text)
        self.assertIn("自动补偿音量", text)
        self.assertNotIn("旧版 Salt Music", text)
        self.assertIn(f"{self.modules}/coloros_music_enhance/packages.txt", text)

    def test_moves_settings_from_the_old_id_and_retires_it(self):
        self.old_module()
        text = self.install()
        self.assertIn("com.example.player", (self.new / "packages.txt").read_text())
        self.assertEqual((self.new / ".policy_state/multimedia_online.source.xml").read_text(), "original")
        self.assertTrue((self.legacy / "remove").exists())
        self.assertIn("重启时自动卸载", text)
        self.assertIn("com.example.player", (self.legacy / "packages.txt").read_text())

    def test_failed_install_keeps_the_old_module(self):
        self.old_module()
        (self.legacy / "packages.txt").write_text("not a package\n")
        self.install(expect=42)
        self.assertFalse((self.legacy / "remove").exists())

    def test_second_install_before_reboot_still_finds_the_old_settings(self):
        self.old_module()
        pending = self.modules / "coloros_music_enhance"      # KernelSU leaves only this until the reboot
        pending.mkdir()
        (pending / "module.prop").write_text("id=coloros_music_enhance\n")
        (self.legacy / "remove").touch()
        self.install()
        self.assertIn("com.example.player", (self.new / "packages.txt").read_text())

    def test_own_settings_win_over_old_ones(self):
        self.old_module()
        self.dolby(1)
        own = self.modules / "coloros_music_enhance"
        own.mkdir()
        (own / "packages.txt").write_text("com.own.player\n")
        (own / "config.conf").write_text("DIRECT_88K=0\n")
        text = self.install()
        self.assertIn("com.own.player", (self.new / "packages.txt").read_text())
        self.assertEqual(self.direct(), "DIRECT_88K=0")
        self.assertIn("设置为关闭", text)

    def test_volume_setting_survives_an_upgrade(self):
        own = self.modules / "coloros_music_enhance"
        own.mkdir()
        (own / "packages.txt").write_text("com.own.player\n")
        for value, kept in (("off", "off"), ("-3", "-3"), ("+12", "+12"), ("7", "7"), ("a/b&c", "0")):
            with self.subTest(value=value):
                shutil.copy(ROOT / "config.conf", self.new)
                (own / "config.conf").write_text(f"DIRECT_88K=1\nDIRECT_VOLUME={value}\n")
                text = self.install()
                self.assertEqual(self.option("DIRECT_VOLUME"), f"DIRECT_VOLUME={kept}")
                self.assertEqual("音量补偿：设置为关闭" in text, value == "off")

    def test_first_install_keeps_the_choice_made_in_the_dolby_module(self):
        self.dolby(0)
        self.install()
        self.assertEqual(self.direct(), "DIRECT_88K=0")

    def test_unsupported_system_is_announced(self):
        self.system(EXT, b"other build")
        self.assertIn("88.2kHz 直通不改，其他功能照常", self.install())


if __name__ == "__main__":
    unittest.main()
