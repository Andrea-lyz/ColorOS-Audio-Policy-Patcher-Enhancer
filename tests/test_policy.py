#!/usr/bin/env python3
"""Host-only contract tests for the real policy shell functions and generators.

    python3 tests/test_policy.py -v
    python3 tests/test_policy.py --device-fixtures /path/to/artifacts -v
    py -3 tests/test_policy.py --bash "C:/Program Files/Git/bin/bash.exe" -v

Alternatively run the whole command under WSL Python. Windows Python also
supports --wsl. Only Python's standard library, bash and the generators' normal
POSIX utilities are required. Every test copies common/ to a temporary module;
no installed module, device, repository runtime file or real fixture is changed.
The shell program always travels over stdin (bash -s), never through bash -c.
"""

import argparse
import copy
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from collections import namedtuple


ROOT = Path(__file__).resolve().parents[1]
FIXTURES = Path(__file__).resolve().parent / "fixtures"
QQ = "com.tencent.qqmusic"
HEYTAP = "com.heytap.music"
NETEASE = "com.netease.cloudmusic"
SALT = "com.salt.music"
EXTRA = "org.example.player"
NEW = "com.example.newplayer"
GENERATORS = {
    "multimedia": "patch_multimedia.sh",
    "meta_audio": "patch_meta_audio.sh",
}
SOURCE_FIXTURES = {
    "multimedia": "multimedia_stock_20260805.xml",
    "meta_audio": "meta_audio.xml",
}
TARGET_PATHS = {
    "multimedia": (
        "system_ext/etc/Multimedia_Daemon_List.xml",
        "system/system_ext/etc/Multimedia_Daemon_List.xml",
        "data/oplus/multimedia/Multimedia_Daemon_Online_List.xml",
    ),
    "meta_audio": (
        "system_ext/etc/Meta_Audio_Policy.xml",
        "system/system_ext/etc/Meta_Audio_Policy.xml",
        "data/oplus/multimedia/Meta_Audio_Policy_Online.xml",
    ),
}
Prepared = namedtuple(
    "Prepared", "id kind target output source_hash output_hash version"
)
BASH_PATH = None
USE_WSL = False
DEVICE_FIXTURES = None


def semantic(node):
    """Compare all XML content while ignoring indentation and attribute order."""
    text = node.text or ""
    tail = node.tail or ""
    return (
        node.tag,
        tuple(sorted(node.attrib.items())),
        "" if not text.strip() else text,
        tuple(semantic(child) for child in node),
        "" if not tail.strip() else tail,
    )


def xml_bytes(root):
    return ET.tostring(root, encoding="utf-8", xml_declaration=True)


def mount_escape(path):
    # Escape the backslash first, as specified by proc_pid_mountinfo(5).
    return (path.replace("\\", r"\134").replace(" ", r"\040")
            .replace("\t", r"\011").replace("\n", r"\012"))


def mount_line(target, root="/", source="/dev/test", number=41):
    return "{} 1 0:42 {} {} rw,relatime - ext4 {} rw\n".format(
        number, mount_escape(root), mount_escape(target), mount_escape(source)
    )


def invalid_xml_cases(fixture):
    """Common malformed/unsupported policy structures, not an XML 1.0 suite."""
    text = fixture.read_text(encoding="utf-8")
    version = re.search(r"<version>[^<]+</version>", text).group(0)
    cases = {
        "missing-version": text.replace(version, "", 1),
        "duplicate-version": text.replace(version, version + version, 1),
        "zero-version": text.replace(version, "<version>0</version>", 1),
        "negative-version": text.replace(version, "<version>-1</version>", 1),
        "text-version": text.replace(version, "<version>today</version>", 1),
        "fraction-version": text.replace(version, "<version>1.5</version>", 1),
        "nested-version": text.replace(version, "<wrapper>" + version + "</wrapper>", 1),
        "wrong-root": text.replace("filter-conf", "wrong-root"),
        "unclosed-root": text.replace("</filter-conf>", ""),
        "mismatched-child": text.replace("</name>", "</attribute>", 1),
        "second-root": text + "<filter-conf><version>1</version></filter-conf>",
        "doctype": text.replace("<filter-conf>", "<!DOCTYPE filter-conf>\n<filter-conf>", 1),
    }
    return cases


class HostShell:
    def __init__(self, executable=None, wsl=False):
        self.wsl = wsl
        if wsl:
            executable = shutil.which("wsl.exe")
            if not executable:
                raise RuntimeError("--wsl requires wsl.exe; WSL Python can run this suite directly")
            self.command = [executable, "--exec", "bash"]
        else:
            candidates = [executable] if executable else []
            if not executable and os.name == "nt":
                for env in ("ProgramFiles", "ProgramW6432", "LOCALAPPDATA"):
                    base = os.environ.get(env)
                    if base:
                        candidates.extend([
                            str(Path(base) / "Git/bin/bash.exe"),
                            str(Path(base) / "Programs/Git/bin/bash.exe"),
                        ])
            if not executable:
                candidates.append(shutil.which("bash"))
            bash = next((str(p) for p in candidates if p and Path(p).is_file()), None)
            if bash is None:
                raise RuntimeError("bash is required; use --bash /path/to/bash or WSL Python")
            self.command = [bash]
        self.command += ["--noprofile", "--norc", "-s", "--"]

    def path(self, path):
        # Do not resolve symlinks here: policy_targets/prepare must do that work.
        absolute = Path(path).absolute().as_posix()
        if os.name != "nt":
            return absolute
        match = re.fullmatch(r"([A-Za-z]):/(.*)", absolute)
        if not match:
            raise ValueError("Use a local drive path for host tests: " + absolute)
        prefix = "/mnt/" if self.wsl else "/"
        return prefix + match.group(1).lower() + "/" + match.group(2)

    def run(self, program, *args, cwd=None):
        argv = [self.path(arg) if isinstance(arg, Path) else str(arg) for arg in args]
        env = os.environ.copy()
        env.pop("BASH_ENV", None)
        env.pop("ENV", None)
        env["LC_ALL"] = "C"
        env["MSYS2_ARG_CONV_EXCL"] = "*"
        result = subprocess.run(
            self.command + argv,
            # Binary stdin also prevents Windows text mode from adding CRLF.
            input=program.replace("\r\n", "\n").encode("utf-8"),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            cwd=str(cwd) if cwd is not None else None,
            env=env,
            timeout=30,
            check=False,
        )
        result.stdout = result.stdout.decode("utf-8", "replace")
        result.stderr = result.stderr.decode("utf-8", "replace")
        return result


class PolicyTestCase(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.shell = HostShell(BASH_PATH, USE_WSL)
        required = ["policy.sh", "policy_xml.awk"] + list(GENERATORS.values())
        missing = [str(ROOT / "common" / name) for name in required
                   if not (ROOT / "common" / name).is_file()]
        if missing:
            raise RuntimeError("Required implementation files are missing: " + ", ".join(missing))

    def setUp(self):
        scratch = tempfile.TemporaryDirectory(prefix="policy-tests-")
        self.addCleanup(scratch.cleanup)
        self.work = Path(scratch.name)
        self.mod = self.work / "module with space"
        self.mod.mkdir()
        shutil.copytree(ROOT / "common", self.mod / "common")
        self.write_config(SALT + "\n")

    def write(self, path, content):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(content.encode("utf-8") if isinstance(content, str) else content)
        return path

    def write_config(self, content):
        return self.write(self.mod / "packages.txt", content)

    def source(self, kind="multimedia", name=None, fixture=None):
        name = name or kind + ".xml"
        fixture = fixture or SOURCE_FIXTURES[kind]
        return self.write(self.work / "sources with space" / name,
                          (FIXTURES / fixture).read_bytes())

    def policy(self, function, *args, mounted=None):
        program = '''MODDIR=$1
LOG="$MODDIR/test.log"
export MODDIR LOG
shift
. "$MODDIR/common/policy.sh" || exit $?
'''
        if mounted is not None:
            program += "policy_is_mounted() { return %d; }\n" % (0 if mounted else 1)
        program += '"$@"\n'
        return self.shell.run(program, self.mod, function, *args, cwd=self.work)

    def generate(self, kind, source, packages=(SALT,), output=None):
        output = output or self.work / ("generated-" + kind + ".xml")
        result = self.shell.run('''MODDIR=$1
LOG="$MODDIR/test.log"
export MODDIR LOG
exec bash "$2" "$MODDIR" "$3" "$4" "$5"
''', self.mod, self.mod / "common" / GENERATORS[kind], source, output,
                               " ".join(packages), cwd=self.work)
        return result, output

    def assert_status(self, result, status=0):
        self.assertEqual(result.returncode, status,
                         "stdout={!r}\nstderr={!r}".format(result.stdout, result.stderr))

    def assert_no_usable_output(self, output):
        if not output.exists() or not output.stat().st_size:
            return
        try:
            root = ET.parse(output).getroot()
        except ET.ParseError:
            return
        self.fail("Failed generation published a parseable policy: {} ({})".format(output, root.tag))

    def assert_hash(self, digest, path):
        self.assertEqual(digest, hashlib.sha256(path.read_bytes()).hexdigest(), str(path))

    def prepare(self, kind, id, source, phase="boot", status=0, mounted=None):
        args = [kind, id, source]
        if phase is not None:
            args.append(phase)
        result = self.policy("policy_prepare", *args, mounted=mounted)
        self.assert_status(result, status)
        if status:
            self.assertEqual(result.stdout, "", "Failure/defer must not emit a manifest record")
            return result
        lines = result.stdout.splitlines()
        self.assertEqual(len(lines), 1, "stdout must contain just one manifest record")
        fields = lines[0].split("|")
        self.assertEqual(len(fields), 7, result.stdout)
        record = Prepared(*fields)
        output = self.mod / "policy" / (id + ".xml")
        self.assertEqual((record.id, record.kind), (id, kind))
        self.assertEqual(record.target, self.shell.path(source.resolve()))
        self.assertEqual(record.output, self.shell.path(output.resolve()))
        self.assert_hash(record.source_hash, source)
        self.assert_hash(record.output_hash, output)
        self.assertEqual(record.version, ET.parse(source).getroot().findtext("version").strip())
        return record

    def fingerprint(self, id):
        return (self.mod / ".policy_state" / (id + ".fingerprint")).read_bytes()

    def assert_snapshot(self, id, source):
        snapshot = self.mod / ".policy_state" / (id + ".source.xml")
        self.assertEqual(snapshot.read_bytes(), source.read_bytes(), str(snapshot))

    def instrument_generators(self):
        """Count real generator executions; change only the disposable copies."""
        for kind, name in GENERATORS.items():
            script = self.mod / "common" / name
            delegate = ".test-real-" + name
            script.rename(script.with_name(delegate))
            wrapper = ('#!/bin/sh\nprintf \'%s\\n\' "' + kind + '" >> "$1/generator.calls"\n'
                       'exec sh "$1/common/' + delegate + '" "$@"\n')
            script.write_bytes(wrapper.encode("utf-8"))
            script.chmod(0o755)

    def call_count(self):
        calls = self.mod / "generator.calls"
        return len(calls.read_text(encoding="utf-8").splitlines()) if calls.exists() else 0

    def state_snapshot(self):
        result = {}
        for folder in (self.mod / ".policy_state", self.mod / "policy"):
            if folder.exists():
                for path in folder.rglob("*"):
                    if path.is_file():
                        result[str(path.relative_to(self.mod))] = (
                            path.read_bytes(), path.stat().st_mtime_ns
                        )
        return result

    def assert_multimedia(self, source, output, packages=(SALT,)):
        """Remove only expected new pairs; all original XML must then match."""
        original = ET.parse(source).getroot()
        actual = ET.parse(output).getroot()
        self.assertEqual(original.tag, "filter-conf")
        self.assertEqual([n.tag for n in actual], [n.tag for n in original])
        self.assertEqual(actual.attrib, original.attrib)
        added = 0
        for before, after in zip(original, actual):
            names = [n.text.strip() for n in before.findall("name")]
            # the generator leaves the choice about stereo songs to policy_stereo_build
            if QQ not in names or before.tag == "spatializer-whitelist":
                self.assertEqual(semantic(after), semantic(before), before.tag)
                continue
            children = list(before)
            qq_index = next(i for i, n in enumerate(children)
                            if n.tag == "name" and n.text.strip() == QQ)
            self.assertLess(qq_index + 1, len(children), before.tag)
            template = children[qq_index + 1]
            self.assertEqual(template.tag, "attribute", before.tag)
            additions = set(packages) - set(names)
            cleaned = copy.deepcopy(after)
            for package in set(packages):
                indices = [i for i, n in enumerate(list(after))
                           if n.tag == "name" and n.text.strip() == package]
                self.assertEqual(len(indices), names.count(package) or 1,
                                 before.tag + ": " + package)
                if package in additions:
                    idx = indices[0]
                    self.assertLess(idx + 1, len(after), before.tag)
                    self.assertEqual(semantic(after[idx + 1]), semantic(template),
                                     before.tag + ": " + package)
                    pair = list(cleaned)
                    remove = next(i for i, n in enumerate(pair)
                                  if n.tag == "name" and n.text.strip() == package)
                    cleaned.remove(pair[remove + 1])
                    cleaned.remove(pair[remove])
                    added += 1
            self.assertEqual(semantic(cleaned), semantic(before), before.tag)
        return added

    def assert_meta_audio(self, source, output, packages=(SALT,)):
        original = ET.parse(source).getroot()
        actual = ET.parse(output).getroot()
        items = original.findall("MetaAudioItem")
        names = [n.findtext("name").strip() for n in items]
        template = next((n for n in items if n.findtext("name").strip() == QQ), None)
        if template is None:
            template = next(n for n in items if n.findtext("name").strip() == HEYTAP)
        cleaned = copy.deepcopy(actual)
        added = 0
        for package in set(packages):
            matches = [n for n in actual.findall("MetaAudioItem")
                       if n.findtext("name").strip() == package]
            self.assertEqual(len(matches), names.count(package) or 1, package)
            if package not in names:
                expected = copy.deepcopy(template)
                expected.find("name").text = package
                self.assertEqual(semantic(matches[0]), semantic(expected), package)
                generated = next(n for n in cleaned.findall("MetaAudioItem")
                                 if n.findtext("name").strip() == package)
                cleaned.remove(generated)
                added += 1
        self.assertEqual(semantic(cleaned), semantic(original))
        return added

    def assert_policy(self, kind, source, output, packages=(SALT,)):
        if kind == "multimedia":
            return self.assert_multimedia(source, output, packages)
        # without a choice about stereo songs the apps are only in the base
        self.assert_meta_audio(source, output, ())
        return self.assert_meta_audio(source, self.mod / ".policy_state" / (output.stem + ".base.xml"), packages)


class PackageTests(PolicyTestCase):
    def test_bom_crlf_comments_whitespace_duplicates_and_no_final_newline(self):
        config = self.write_config(
            b"\xef\xbb\xbf  # packages\r\n\t\r\n  # primary\r\n  com.salt.music \t\r\n"
            b" org.example.player\r\ncom.salt.music\r\n\tcom.example.player_2\t"
        )
        result = self.policy("policy_packages", config)
        self.assert_status(result)
        lines = result.stdout.splitlines()
        self.assertEqual(set(lines), {SALT, EXTRA, "com.example.player_2"})
        self.assertEqual(len(lines), 3)
        self.assertTrue(all(line == line.strip() and line for line in lines))

    def test_inline_comments_are_rejected(self):
        config = self.write_config(b"com.salt.music \t# primary\r\n")
        result = self.policy("policy_packages", config)
        self.assertNotEqual(result.returncode, 0, "Package lines must not accept inline comments")

    def test_empty_configuration_defaults_to_salt(self):
        for text in (b"", b"\xef\xbb\xbf\r\n # comment\r\n \t\r\n"):
            with self.subTest(config=text):
                result = self.policy("policy_packages", self.write_config(text))
                self.assert_status(result)
                self.assertEqual(result.stdout.splitlines(), [SALT])

    def test_any_invalid_entry_rejects_the_configuration(self):
        invalid = (
            "not_a_package", "9com.example", "com..example", "com.example.",
            ".com.example", "com.bad-name", "com/example", "com.good org.bad",
            "com.bad;echo", "com.bad<xml>", "com.播放器",
        )
        for entry in invalid:
            with self.subTest(entry=entry):
                result = self.policy("policy_packages", self.write_config(SALT + "\n" + entry))
                self.assertNotEqual(result.returncode, 0, entry)


class XmlValidationTests(PolicyTestCase):
    def test_original_versions_are_returned_without_incrementing(self):
        for fixture, version in (("multimedia_stock_20260805.xml", "20260805"),
                                 ("multimedia_cloud_20260225.xml", "20260225"),
                                 ("meta_audio.xml", "20240812")):
            with self.subTest(fixture=fixture):
                source = self.source(fixture=fixture)
                result = self.policy("policy_version", source)
                self.assert_status(result)
                self.assertEqual(result.stdout.splitlines(), [version])

    def test_bad_structure_version_and_dtd_are_rejected(self):
        for kind, fixture in SOURCE_FIXTURES.items():
            for name, text in invalid_xml_cases(FIXTURES / fixture).items():
                with self.subTest(kind=kind, case=name):
                    source = self.write(self.work / "invalid.xml", text)
                    result = self.policy("policy_version", source)
                    self.assertNotEqual(result.returncode, 0, result.stdout)
                    self.assertEqual(result.stdout, "")
                    result, output = self.generate(
                        kind, source, output=self.work / (kind + "-" + name + ".xml")
                    )
                    self.assertNotEqual(result.returncode, 0, result.stderr)
                    self.assert_no_usable_output(output)

    def test_prepare_rejects_bad_xml_and_invalid_packages_without_manifest(self):
        for kind in GENERATORS:
            with self.subTest(kind=kind, failure="xml"):
                source = self.source(kind)
                self.write(source, source.read_bytes().replace(b"</filter-conf>", b""))
                self.prepare(kind, "bad_xml_" + kind, source, status=1)
                self.assert_no_usable_output(self.mod / "policy" / ("bad_xml_" + kind + ".xml"))
            with self.subTest(kind=kind, failure="packages"):
                source = self.source(kind)
                self.write_config(SALT + "\ncom.bad-name\n")
                self.prepare(kind, "bad_pkg_" + kind, source, status=1)
                self.assert_no_usable_output(self.mod / "policy" / ("bad_pkg_" + kind + ".xml"))
                self.write_config(SALT + "\n")


class GeneratorTests(PolicyTestCase):
    def test_stock_and_cloud_keep_versions_and_every_original_section(self):
        for fixture, version in (("multimedia_stock_20260805.xml", "20260805"),
                                 ("multimedia_cloud_20260225.xml", "20260225")):
            with self.subTest(fixture=fixture):
                source = self.source(fixture=fixture)
                before = source.read_bytes()
                result, output = self.generate("multimedia", source, (SALT, EXTRA, QQ))
                self.assert_status(result)
                self.assert_multimedia(source, output, (SALT, EXTRA, QQ))
                self.assertEqual(ET.parse(output).getroot().findtext("version"), version)
                self.assertEqual(source.read_bytes(), before)

    def test_multimedia_existing_packages_are_checked_separately_per_section(self):
        source = self.source()
        result, output = self.generate("multimedia", source, (SALT, EXTRA, QQ))
        self.assert_status(result)
        self.assert_multimedia(source, output, (SALT, EXTRA, QQ))
        root = ET.parse(output).getroot()
        self.assertEqual(root.find("adaptation-app-hires").findall("name")[1].text, SALT)
        spatial = [n.text for n in root.find("spatializer-whitelist").findall("name")]
        self.assertEqual(spatial.count(SALT), 0)
        result, second = self.generate("multimedia", output, (SALT, EXTRA, QQ),
                                       self.work / "second-pass.xml")
        self.assert_status(result)
        self.assert_multimedia(output, second, (SALT, EXTRA, QQ))
        self.assertEqual(semantic(ET.parse(second).getroot()), semantic(root))

    def test_stereo_choice_only_adds_the_chosen_apps_to_the_spatializer_list(self):
        source = self.source()
        result, base = self.generate("multimedia", source, (SALT, EXTRA, QQ))
        self.assert_status(result)
        self.write_config("\n".join((SALT, EXTRA, QQ)))
        output = self.work / "stereo.xml"
        section = "spatializer-whitelist"
        text = base.read_bytes()
        for name, text in (("lines", text), ("crlf", text.replace(b"\n", b"\r\n")),
                           ("one line", re.sub(rb"\s*\n\s*", b"", text) + b"\n")):
            for chosen, added in (("", []), (SALT, [SALT]), (EXTRA + " " + SALT, [SALT, EXTRA]),
                                  (QQ, []), ("com.salt com.salt.musicx com.not.listed", [])):
                with self.subTest(text=name, chosen=chosen):
                    self.write(base, text)
                    self.write(self.mod / "config.conf", "POLICY_TEMPLATE=netease\nSTEREO_SPATIAL=" + chosen + "\n")
                    self.assert_status(self.policy("policy_stereo_build", "multimedia", base, source, output))
                    before, after = ET.parse(base).getroot(), ET.parse(output).getroot()
                    stock = [n.text for n in before.find(section)]
                    expected = stock + [x for app in added for x in (app, "stock-spatial")]
                    self.assertEqual([n.text for n in after.find(section)], expected)
                    before.remove(before.find(section))
                    after.remove(after.find(section))
                    self.assertEqual(semantic(after), semantic(before))
                    if not added:
                        self.assertEqual(output.read_bytes(), text)
        self.write(base, b"<filter-conf><spatializer-whitelist></filter-conf>\n")
        self.assertNotEqual(self.policy("policy_stereo_build", "multimedia", base, source, output).returncode, 0)
        self.write(base, b"<filter-conf><other/></filter-conf>\n")             # a policy without the list
        self.assert_status(self.policy("policy_stereo_build", "multimedia", base, source, output))
        self.assertEqual(output.read_bytes(), base.read_bytes())

    def test_stereo_choice_takes_an_app_of_the_system_out_of_its_lists(self):
        source, meta = self.source(), self.source("meta_audio")
        self.write_config("\n".join((SALT, QQ, "com.vendor.player")))
        text = source.read_bytes().replace(                                   # the system has some apps twice
            b"  </spatializer-whitelist>", b"    <name>" + QQ.encode() + b"</name>\n    <attribute>again</attribute>\n  </spatializer-whitelist>")
        base = self.write(self.mod / ".policy_state/multimedia_system_ext.base.xml", text)
        output = self.work / "off.xml"
        def build(off, on=""):
            self.write(self.mod / "config.conf", f"STEREO_SPATIAL={on}\nSTEREO_SPATIAL_OFF={off}\n")
            self.assert_status(self.policy("policy_stereo_build", "multimedia", base, source, output))
            root = ET.parse(output).getroot()
            pairs = [n.text for n in root.find("spatializer-whitelist")]
            names = self.policy("policy_stereo").stdout.split()
            root.remove(root.find("spatializer-whitelist"))
            self.assertEqual(semantic(root), rest)
            return pairs, names
        rest = ET.fromstring(text)
        rest.remove(rest.find("spatializer-whitelist"))
        rest = semantic(rest)
        vendor, qq = ["com.vendor.player", "vendor-spatial"], [QQ, "stock-spatial", QQ, "again"]
        for name, text in (("lines", text), ("crlf", text.replace(b"\n", b"\r\n")),
                           ("one line", re.sub(rb"\s*\n\s*", b"", text) + b"\n")):
            with self.subTest(text=name):
                self.write(base, text)
                self.assertEqual(build("")[0], vendor + qq)
                self.assertEqual(output.read_bytes(), text)                   # nothing chosen, nothing changed
                self.assertEqual(build(QQ)[0], vendor)
                self.assertEqual(build(QQ + " com.vendor.player")[0], [])
                self.assertEqual(build(QQ, SALT)[0], vendor + [SALT, "stock-spatial"])      # still the entry to copy
                self.assertEqual(build("com.not.listed com.tencent.qq")[0], vendor + qq)
        self.write(base, text.replace(b"</name>", b"</name>\n"))
        self.assertEqual(build(""), (vendor + qq, [QQ, "com.vendor.player"]))
        self.assertEqual(build(QQ, SALT)[1], [SALT, "com.vendor.player"])

        # Holographic audio: without the app that was switched off, with the others of the system
        result, generated = self.generate("meta_audio", meta, (SALT, QQ, "com.vendor.player"))
        self.assert_status(result)
        for off, gone in (("", ()), (QQ, (QQ,))):
            build(off)
            self.assert_status(self.policy("policy_stereo_build", "meta_audio", generated, meta, output))
            before, after = ([n.text for n in ET.parse(p).getroot().iterfind("MetaAudioItem/name")] for p in (meta, output))
            self.assertEqual(after, [n for n in before if n not in gone] + ["com.vendor.player"])

    def test_stereo_choice_keeps_the_other_apps_out_of_holographic_audio(self):
        source = self.source("meta_audio")
        result, base = self.generate("meta_audio", source, (SALT, EXTRA, QQ))
        self.assert_status(result)
        self.write_config("\n".join((SALT, EXTRA, QQ)))
        output = self.work / "meta.xml"
        text = base.read_bytes()
        stock_names = {n.text.strip() for n in ET.parse(source).getroot().iterfind("MetaAudioItem/name")}
        self.assertTrue({SALT, EXTRA} - stock_names)
        for name, text in (("lines", text), ("one line", re.sub(rb"\s*\n\s*", b"", text) + b"\n")):
            for chosen, stock, kept in (("", "", ()), (SALT, "", (SALT,)), (EXTRA + " " + SALT, "", (SALT, EXTRA)),
                                        ("", EXTRA, (EXTRA,))):
                with self.subTest(text=name, chosen=chosen, stock=stock):
                    self.write(base, text)
                    self.write(self.mod / "config.conf", "STEREO_SPATIAL=" + chosen + "\n")
                    self.write(self.mod / ".policy_state/multimedia_system_ext.base.xml",
                               f"<spatializer-whitelist>\n<name>{stock}</name>\n</spatializer-whitelist>\n")
                    self.assert_status(self.policy("policy_stereo_build", "meta_audio", base, source, output))
                    self.assertEqual(self.assert_meta_audio(source, output, (*kept, QQ)), len(set(kept) - stock_names))
                    if len(kept) == 2:
                        self.assertEqual(output.read_bytes(), text)
        self.write(base, b"<filter-conf><MetaAudioItem></filter-conf>\n")
        self.assertNotEqual(self.policy("policy_stereo_build", "meta_audio", base, source, output).returncode, 0)

    def test_meta_copies_first_qq_with_all_fields_and_preserves_existing_items(self):
        source = self.source("meta_audio")
        before = source.read_bytes()
        result, output = self.generate("meta_audio", source, (SALT, EXTRA, NEW, QQ))
        self.assert_status(result)
        self.assertEqual(self.assert_meta_audio(source, output, (SALT, EXTRA, NEW, QQ)), 2)
        self.assertEqual(source.read_bytes(), before)
        result, second = self.generate("meta_audio", output, (SALT, EXTRA, NEW, QQ),
                                       self.work / "meta-second-pass.xml")
        self.assert_status(result)
        self.assertEqual(semantic(ET.parse(output).getroot()), semantic(ET.parse(second).getroot()))

    def test_meta_falls_back_to_first_heytap_with_all_fields(self):
        source = self.source("meta_audio")
        root = ET.parse(source).getroot()
        for node in list(root.findall("MetaAudioItem")):
            if node.findtext("name") == QQ:
                root.remove(node)
        second = copy.deepcopy(root.find("MetaAudioItem"))
        second.find("newVendorField").text = "second-heytap-must-not-be-template"
        root.append(second)
        self.write(source, xml_bytes(root))
        result, output = self.generate("meta_audio", source, (NEW,))
        self.assert_status(result)
        self.assertEqual(self.assert_meta_audio(source, output, (NEW,)), 1)

    def template(self, value):
        self.write(self.mod / "config.conf", f"POLICY_TEMPLATE={value}\n".encode())

    def multimedia_with_all_models(self):
        source = self.source()
        self.write(source, f"""<filter-conf>
  <version>1</version>
  <fade><name>{HEYTAP}</name><attribute>5</attribute><name>{QQ}</name><attribute>7</attribute>
    <name>{NETEASE}</name><attribute>8</attribute></fade>
  <only-heytap><name>{HEYTAP}</name><attribute>x</attribute></only-heytap>
  <only-qq><name>{QQ}</name><attribute>x</attribute></only-qq>
  <cross><name>{NETEASE}</name><attribute>{{"{NETEASE}:play":{{}}}}</attribute></cross>
</filter-conf>
""".encode())
        return source

    def test_chosen_template_decides_the_entries(self):
        source = self.multimedia_with_all_models()
        for value, expected in (("heytap", {"fade": "5", "only-heytap": "x"}), ("qqmusic", {"fade": "7", "only-qq": "x"}),
                                ("netease", {"fade": "8"}), ("other", {"fade": "7", "only-qq": "x"})):
            with self.subTest(value=value):
                self.template(value)
                result, output = self.generate("multimedia", source, (NEW,))
                self.assert_status(result)
                found = {}
                for section in ET.parse(output).getroot():
                    children = list(section)
                    for i, node in enumerate(children):
                        if node.text == NEW:
                            found[section.tag] = children[i + 1].text
                self.assertEqual(found, expected)

    def test_the_mixing_exception_for_netease_is_not_copied(self):
        source = self.multimedia_with_all_models()
        section = f"<force-mix-whitelist><name>{NETEASE}</name><attribute>null</attribute></force-mix-whitelist>"
        self.write(source, source.read_text(encoding="utf-8").replace("</filter-conf>", section + "</filter-conf>"))
        self.template("netease")
        result, output = self.generate("multimedia", source, (NEW, QQ))
        self.assert_status(result)
        root = ET.parse(output).getroot()
        self.assertEqual([n.text for n in root.find("force-mix-whitelist")], [NETEASE, "null"])
        self.assertIn(NEW, [n.text for n in root.find("fade")])

    def test_apps_the_system_supports_by_itself(self):
        entry = "<name>{}</name><attribute>x</attribute>".format
        def policy(**sections):
            return "<?xml version='1.0'?>\n<filter-conf><version>1</version>" + "".join(
                f"\n<{tag}>" + "\n".join(entry(n) for n in names) + f"</{tag}>" for tag, names in sections.items()) + "</filter-conf>"
        models = [HEYTAP, QQ, NETEASE]
        texts = (policy(fade=[*models, "com.all.app", "com.some.app"], hires=[*models, "com.all.app", "com.all.app"],
                        only=[QQ, "com.other.app"], unrelated=["com.other.app"]),
                 policy(fade=[HEYTAP, QQ, "com.all.app"]),                   # one that does not know every template app
                 "<filter-conf><!-- <MetaAudioItem><name>com.comment.app</name>\n</MetaAudioItem> --><empty/>" + "".join(
                     f"<MetaAudioItem>\n<name> {n}\n</name><scene>2</scene></MetaAudioItem>" for n in (*models, "com.all.app", "com.meta.app", "not a package")) + "</filter-conf>\n")
        for i, text in enumerate(texts):
            self.write(self.mod / f".policy_state/{i}.source.xml", text)
        script = '. "$1/common/policy.sh"; cat "$1/.policy_state/"*.source.xml | awk -f "$1/common/stock_apps.awk" | sort'
        result = self.shell.run('MODDIR=$1\nexport MODDIR\n' + script, self.mod, cwd=self.work)
        self.assert_status(result)
        # NetEase is not in the second policy at all, so it lacks something there
        found = {kind: sorted(names.split(" ")) for _, kind, names in (x.split("|") for x in result.stdout.splitlines())}
        self.assertEqual(found, {"full": sorted((HEYTAP, QQ, "com.all.app")),
                                 "part": sorted((NETEASE, "com.some.app", "com.meta.app"))})

    def test_chosen_template_for_meta_audio_and_its_fallback(self):
        source = self.source("meta_audio")
        for value, field in (("heytap", "heytap-fallback"), ("qqmusic", "first QQ & future field"), ("netease", "heytap-fallback")):
            with self.subTest(value=value):
                self.template(value)
                result, output = self.generate("meta_audio", source, (NEW,))
                self.assert_status(result)
                item = next(n for n in ET.parse(output).getroot().findall("MetaAudioItem") if n.findtext("name") == NEW)
                self.assertEqual(item.findtext("newVendorField"), field)

    def test_no_template_fails_without_publishing_usable_xml(self):
        for kind in GENERATORS:
            with self.subTest(kind=kind):
                source = self.source(kind)
                # Keep a well-formed, versioned policy but remove both templates.
                content = source.read_bytes().replace(QQ.encode(), b"com.vendor.notqq")
                content = content.replace(HEYTAP.encode(), b"com.vendor.notheytap")
                self.write(source, content)
                result, output = self.generate(kind, source, (NEW,))
                self.assertNotEqual(result.returncode, 0)
                self.assert_no_usable_output(output)
                self.write_config(NEW + "\n")
                self.prepare(kind, "no_template_" + kind, source, status=1)
                self.assert_no_usable_output(self.mod / "policy" / ("no_template_" + kind + ".xml"))


class PrepareTests(PolicyTestCase):
    def test_prepare_default_phase_and_install_manifest_and_clean_snapshots(self):
        for kind, phase in (("multimedia", None), ("meta_audio", "install")):
            with self.subTest(kind=kind):
                source = self.source(kind)
                id = "first_" + kind
                self.prepare(kind, id, source, phase=phase)
                self.assert_snapshot(id, source)
                self.assertTrue(self.fingerprint(id))
                self.assert_policy(kind, source, self.mod / "policy" / (id + ".xml"))

    def test_cache_hit_skips_real_generators_for_each_kind(self):
        self.instrument_generators()
        for kind in GENERATORS:
            with self.subTest(kind=kind):
                source = self.source(kind)
                id = "cache_" + kind
                calls = self.call_count()
                first = self.prepare(kind, id, source)
                self.assertEqual(self.call_count(), calls + 1)
                state = self.state_snapshot()
                second = self.prepare(kind, id, source)
                self.assertEqual(first, second)
                self.assertEqual(self.call_count(), calls + 1)
                self.assertEqual(self.state_snapshot(), state)

    def test_equivalent_normalized_packages_hit_the_same_cache(self):
        self.instrument_generators()
        source = self.source()
        self.write_config(SALT + "\n" + EXTRA + "\n")
        self.prepare("multimedia", "normalized", source)
        fingerprint = self.fingerprint("normalized")
        self.write_config(b"\xef\xbb\xbf# comment\r\n  com.salt.music \r\n"
                          b"org.example.player\r\ncom.salt.music\r\norg.example.player")
        self.prepare("multimedia", "normalized", source)
        self.assertEqual(self.call_count(), 1)
        self.assertEqual(self.fingerprint("normalized"), fingerprint)

    def test_changed_source_content_with_same_version_invalidates_cache(self):
        self.instrument_generators()
        for kind, old, new in (("multimedia", b"stock-spatial", b"ota-spatial"),
                               ("meta_audio", b"first QQ &amp; future field", b"OTA QQ &amp; future field")):
            with self.subTest(kind=kind):
                self.write_config(NEW + "\n")
                source = self.source(kind)
                id = "content_" + kind
                first = self.prepare(kind, id, source)
                fingerprint = self.fingerprint(id)
                calls = self.call_count()
                self.assertIn(old, source.read_bytes())
                self.write(source, source.read_bytes().replace(old, new))
                second = self.prepare(kind, id, source)
                self.assertEqual(second.version, first.version)
                self.assertNotEqual(second.source_hash, first.source_hash)
                self.assertNotEqual(self.fingerprint(id), fingerprint)
                self.assertEqual(self.call_count(), calls + 1)
                self.assert_snapshot(id, source)
                self.assert_policy(kind, source, self.mod / "policy" / (id + ".xml"), (NEW,))

    def test_ota_updates_only_stock_and_retains_independent_cloud_cache(self):
        self.instrument_generators()
        stock = self.source(name="stock.xml")
        cloud = self.source(name="cloud.xml", fixture="multimedia_cloud_20260225.xml")
        self.prepare("multimedia", "stock", stock)
        self.prepare("multimedia", "cloud", cloud)
        cloud_fp = self.fingerprint("cloud")
        cloud_output = (self.mod / "policy/cloud.xml").read_bytes()
        cloud_original = (self.mod / ".policy_state/cloud.source.xml").read_bytes()
        root = ET.parse(stock).getroot()
        root.find("version").text = "20261015"
        root.append(ET.fromstring('''<ota-new-section>
    <name>com.tencent.qqmusic</name>
    <attribute>ota-only-template</attribute>
  </ota-new-section>'''))
        self.write(stock, xml_bytes(root))
        updated = self.prepare("multimedia", "stock", stock)
        self.assertEqual(updated.version, "20261015")
        self.assert_multimedia(stock, self.mod / "policy/stock.xml")
        self.assert_snapshot("stock", stock)
        self.assertEqual(self.call_count(), 3)
        unchanged = self.prepare("multimedia", "cloud", cloud)
        self.assertEqual(unchanged.version, "20260225")
        self.assertEqual(self.call_count(), 3)
        self.assertEqual(self.fingerprint("cloud"), cloud_fp)
        self.assertEqual((self.mod / "policy/cloud.xml").read_bytes(), cloud_output)
        self.assertEqual((self.mod / ".policy_state/cloud.source.xml").read_bytes(), cloud_original)

    def test_removing_configured_package_rebuilds_from_clean_source_for_both_kinds(self):
        for kind in GENERATORS:
            with self.subTest(kind=kind):
                source = self.source(kind)
                original = source.read_bytes()
                id = "remove_" + kind
                self.write_config(SALT + "\n" + NEW + "\n")
                self.prepare(kind, id, source)
                output = self.mod / "policy" / (id + ".xml")
                self.assert_policy(kind, source, output, (SALT, NEW))
                self.assertIn(NEW.encode(), (self.mod / ".policy_state" / (output.stem + ".base.xml")).read_bytes())
                fingerprint = self.fingerprint(id)
                self.write_config(SALT + "\n")
                self.prepare(kind, id, source)
                self.assertNotIn(NEW.encode(), output.read_bytes())
                self.assertNotEqual(self.fingerprint(id), fingerprint)
                self.assert_policy(kind, source, output)
                self.assert_snapshot(id, source)
                self.assertEqual(source.read_bytes(), original)

    def test_output_hash_detects_valid_xml_tampering_and_regenerates(self):
        self.instrument_generators()
        for kind in GENERATORS:
            with self.subTest(kind=kind):
                source = self.source(kind)
                id = "tamper_" + kind
                self.prepare(kind, id, source)
                calls = self.call_count()
                output = self.mod / "policy" / (id + ".xml")
                expected = semantic(ET.parse(output).getroot())
                root = ET.parse(output).getroot()
                root.find("version").text = "77777777"
                self.write(output, xml_bytes(root))
                self.prepare(kind, id, source)
                # the output is always put together again from the cached base
                self.assertEqual(self.call_count(), calls)
                self.assertEqual(semantic(ET.parse(output).getroot()), expected)
                self.assert_snapshot(id, source)
                self.write(self.mod / ".policy_state" / (id + ".base.xml"), xml_bytes(root))
                self.prepare(kind, id, source)
                self.assertEqual(self.call_count(), calls + 1)
                self.assertEqual(semantic(ET.parse(output).getroot()), expected)

    def test_engine_change_invalidates_cache_even_when_output_still_exists(self):
        self.instrument_generators()
        sources = {kind: self.source(kind) for kind in GENERATORS}
        for kind, source in sources.items():
            self.prepare(kind, "engine_" + kind, source)
        fingerprints = {kind: self.fingerprint("engine_" + kind) for kind in GENERATORS}
        # The engine revision includes the actual common/policy_xml.awk bytes.
        # A harmless change keeps the real engine runnable while changing its hash.
        engine = self.mod / "common/policy_xml.awk"
        self.write(engine, engine.read_bytes() + b"\n# host-test engine revision\n")
        for kind, source in sources.items():
            self.prepare(kind, "engine_" + kind, source)
            self.assertNotEqual(self.fingerprint("engine_" + kind), fingerprints[kind])
            self.assert_policy(kind, source, self.mod / "policy" / ("engine_" + kind + ".xml"))
        self.assertEqual(self.call_count(), 4)

    def test_legacy_cloud_original_and_config_hash_never_influence_new_stock(self):
        self.instrument_generators()
        source = self.source()
        self.write(self.mod / ".original_multimedia.xml",
                   (FIXTURES / "multimedia_cloud_20260225.xml").read_bytes())
        self.write(self.mod / ".config_hash", "legacy-hash\n")
        self.prepare("multimedia", "stock", source)
        self.assert_snapshot("stock", source)
        self.assert_multimedia(source, self.mod / "policy/stock.xml")
        self.assertNotIn(b"legacy-cloud-only", (self.mod / "policy/stock.xml").read_bytes())
        fingerprint = self.fingerprint("stock")
        self.write(self.mod / ".original_multimedia.xml", "not even XML anymore\n")
        self.write(self.mod / ".config_hash", "another-obsolete-hash\n")
        self.prepare("multimedia", "stock", source)
        self.assertEqual(self.fingerprint("stock"), fingerprint)
        self.assertEqual(self.call_count(), 1)

    def test_fingerprint_includes_target_identity_with_identical_source_bytes(self):
        self.instrument_generators()
        first_source = self.source(name="first.xml")
        second_source = self.source(name="second.xml")
        self.prepare("multimedia", "first", first_source)
        self.prepare("multimedia", "second", second_source)
        self.assertNotEqual(self.fingerprint("first"), self.fingerprint("second"))
        first_fingerprint = self.fingerprint("first")
        self.prepare("multimedia", "first", second_source)
        self.assertNotEqual(self.fingerprint("first"), first_fingerprint)
        self.assertEqual(self.call_count(), 3)

    def test_mounted_target_without_cache_defers_without_snapshot_or_output(self):
        for phase in ("boot", "install"):
            for kind in GENERATORS:
                with self.subTest(kind=kind, phase=phase):
                    source = self.source(kind)
                    before = self.state_snapshot()
                    source_bytes = source.read_bytes()
                    self.prepare(kind, "mounted_" + kind, source,
                                 phase=phase, status=2, mounted=True)
                    self.assertEqual(self.state_snapshot(), before)
                    self.assertEqual(source.read_bytes(), source_bytes)

    def test_mounted_target_with_cache_defers_without_overwriting_pristine_source(self):
        for kind in GENERATORS:
            source = self.source(kind)
            id = "mounted_cache_" + kind
            self.prepare(kind, id, source)
            pristine = source.read_bytes()
            mounted_bytes = (self.mod / "policy" / (id + ".xml")).read_bytes()
            for phase in ("boot", "install"):
                # Check mount status before either cache-hit or changed-source logic.
                for content in (pristine, mounted_bytes):
                    with self.subTest(kind=kind, phase=phase, changed=content != pristine):
                        self.write(source, content)
                        before = self.state_snapshot()
                        self.prepare(kind, id, source, phase=phase, status=2, mounted=True)
                        self.assertEqual(self.state_snapshot(), before)
                        self.assertEqual((self.mod / ".policy_state" / (id + ".source.xml")).read_bytes(),
                                         pristine)


class TargetAndMountTests(PolicyTestCase):
    def targets(self, kind, prefix):
        result = self.policy("policy_targets", kind, prefix)
        self.assert_status(result)
        records = []
        for line in result.stdout.splitlines():
            fields = line.split("|")
            self.assertEqual(len(fields), 2, line)
            self.assertTrue(fields[0], line)
            self.assertTrue(fields[1].startswith("/"), line)
            self.assertNotIn("/../", fields[1])
            self.assertNotIn("/./", fields[1])
            records.append(tuple(fields))
        self.assertEqual(len({id for id, _ in records}), len(records))
        return records

    def test_all_three_distinct_targets_with_identical_content_are_enumerated(self):
        prefix = self.work / "fake root with space"
        for kind, paths in TARGET_PATHS.items():
            for relative in paths:
                self.write(prefix / relative, (FIXTURES / SOURCE_FIXTURES[kind]).read_bytes())
            records = self.targets(kind, prefix)
            self.assertEqual(len(records), 3)
            self.assertEqual({p for _, p in records},
                             {self.shell.path((prefix / p).resolve()) for p in paths})
            self.assertEqual(records, self.targets(kind, prefix), "target IDs must be stable")

    def test_system_alias_is_deduplicated_by_real_path_but_online_is_kept(self):
        prefix = self.work / "aliased root"
        target = prefix / "system_ext"
        alias = prefix / "system/system_ext"
        alias.parent.mkdir(parents=True)
        target.mkdir(parents=True)
        try:
            alias.symlink_to(target, target_is_directory=True)
        except OSError as error:
            if os.name != "nt":
                raise
            # Directory junctions do not require Windows Developer Mode.
            result = subprocess.run(["cmd.exe", "/d", "/c", "mklink", "/J",
                                     str(alias), str(target)], stdout=subprocess.PIPE,
                                    stderr=subprocess.PIPE, check=False)
            if result.returncode:
                self.skipTest("Host cannot create a directory alias: " + str(error))
        for kind, paths in TARGET_PATHS.items():
            self.write(prefix / paths[0], (FIXTURES / SOURCE_FIXTURES[kind]).read_bytes())
            self.write(prefix / paths[2], (FIXTURES / SOURCE_FIXTURES[kind]).read_bytes())
            records = self.targets(kind, prefix)
            self.assertEqual(len(records), 2)
            self.assertEqual({p for _, p in records},
                             {self.shell.path((prefix / p).resolve()) for p in (paths[0], paths[2])})

    def test_missing_targets_are_not_reported(self):
        prefix = self.work / "empty root"
        prefix.mkdir()
        for kind in GENERATORS:
            self.assertEqual(self.targets(kind, prefix), [])

    def test_mountinfo_matches_only_the_entire_fifth_field(self):
        target = "/system_ext/etc/Multimedia_Daemon_List.xml"
        decoys = (
            mount_line(target + ".backup"),
            mount_line(target + "/child"),
            mount_line("/other" + target),
            mount_line("/other", root=target),
            mount_line("/other", source=target),
            mount_line("/system_ext/etc"),
        )
        for line in decoys:
            with self.subTest(mountinfo=line):
                path = self.write(self.work / "mountinfo", line)
                self.assert_status(self.policy("policy_is_mounted", target, path), 1)
        path = self.write(self.work / "mountinfo", "".join(decoys) + mount_line(target))
        self.assert_status(self.policy("policy_is_mounted", target, path))

    def test_mountinfo_decodes_space_tab_newline_and_literal_backslash(self):
        for target in ("/fake/with space/policy.xml", "/fake/with\ttab/policy.xml",
                       "/fake/with\nnewline/policy.xml", "/fake/with\\backslash/policy.xml",
                       "/fake/literal\\040sequence/policy.xml"):
            with self.subTest(target=target):
                path = self.write(self.work / "mountinfo", mount_line(target))
                self.assert_status(self.policy("policy_is_mounted", target, path))
                self.assert_status(self.policy("policy_is_mounted", target + ".other", path), 1)


class DeviceFixtureTests(PolicyTestCase):
    """Optional, read-only regression tests against previously pulled XML."""
    @classmethod
    def setUpClass(cls):
        if DEVICE_FIXTURES is None:
            raise unittest.SkipTest("Pass --device-fixtures PATH to test the three existing device XML files")
        super().setUpClass()
        cls.device = DEVICE_FIXTURES
        if (cls.device / "artifacts").is_dir():
            cls.device = cls.device / "artifacts"
        for name in ("stock-Multimedia_Daemon_List.xml",
                     "cloud-Multimedia_Daemon_Online_List.xml", "stock-Meta_Audio_Policy.xml"):
            if not (cls.device / name).is_file():
                raise FileNotFoundError(cls.device / name)

    def test_real_stock_221_cloud_229_and_21_new_stock_sections_are_retained(self):
        stock = self.device / "stock-Multimedia_Daemon_List.xml"
        cloud = self.device / "cloud-Multimedia_Daemon_Online_List.xml"
        metadata = {"version", "isOpen", "filter-name"}
        roots = [ET.parse(path).getroot() for path in (stock, cloud)]
        sections = [{node.tag for node in root if node.tag not in metadata} for root in roots]
        self.assertEqual([len(tags) for tags in sections], [221, 229])
        self.assertEqual(len(sections[0] - sections[1]), 21)
        for source, version in ((stock, "20260805"), (cloud, "20260225")):
            with self.subTest(source=source.name):
                original_bytes = source.read_bytes()
                staged = self.write(self.work / "device-copies" / source.name, original_bytes)
                result, output = self.generate("multimedia", staged)
                self.assert_status(result)
                self.assert_multimedia(staged, output)
                root = ET.parse(output).getroot()
                self.assertEqual(root.findtext("version"), version)
                qq_sections = [n for n in root if any(c.text == QQ for c in n.findall("name"))]
                salt_sections = [n for n in root if any(c.text == SALT for c in n.findall("name"))]
                self.assertEqual(len(qq_sections), 9)
                self.assertEqual(len(salt_sections), 9)
                self.assertEqual(staged.read_bytes(), original_bytes)
                self.assertEqual(source.read_bytes(), original_bytes)

    def test_real_meta_has_one_salt_item_and_preserves_all_other_fields(self):
        source = self.device / "stock-Meta_Audio_Policy.xml"
        original_bytes = source.read_bytes()
        staged = self.write(self.work / "device-copies" / source.name, original_bytes)
        result, output = self.generate("meta_audio", staged)
        self.assert_status(result)
        self.assert_meta_audio(staged, output)
        items = ET.parse(output).getroot().findall("MetaAudioItem")
        self.assertEqual(sum(n.findtext("name") == SALT for n in items), 1)
        self.assertEqual(staged.read_bytes(), original_bytes)
        self.assertEqual(source.read_bytes(), original_bytes)


def main():
    global BASH_PATH, USE_WSL, DEVICE_FIXTURES
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    shell_options = parser.add_mutually_exclusive_group()
    shell_options.add_argument("--bash", default=os.environ.get("POLICY_TEST_BASH"),
                               help="host bash executable (Windows: prefer Git Bash)")
    shell_options.add_argument("--wsl", action="store_true",
                               help="use wsl.exe --exec bash from Windows Python")
    parser.add_argument("--device-fixtures", type=Path, metavar="PATH",
                        help="existing artifacts directory, or its parent; no device access")
    options, remaining = parser.parse_known_args()
    BASH_PATH = options.bash
    USE_WSL = options.wsl
    DEVICE_FIXTURES = options.device_fixtures.resolve() if options.device_fixtures else None
    unittest.main(argv=[sys.argv[0]] + remaining)


if __name__ == "__main__":
    main()
