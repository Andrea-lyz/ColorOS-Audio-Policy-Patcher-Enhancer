"""Run the machine code that common/direct.sh adds for direct output (needs the unicorn package)."""
import os
import struct
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
sys.dont_write_bytecode = True
import build_direct as tool  # noqa: E402

try:
    from unicorn import Uc, UC_ARCH_ARM64, UC_HOOK_CODE, UC_MODE_ARM
    from unicorn import arm64_const as r
except ImportError:
    Uc = None

PROPERTY_GET_INT32 = 0xD60D8
DATA, STACK = 0x200000, 0x300000
CLIENTS, ORIGINAL = 0xDB200, 0x100
SPEAKER_ONLY, DIRECT, DEEP = (2,), 1, 8
# Speaker curve of the supported build: step -> dB
CURVE = [(1, -70), (10, -52), (20, -45), (30, -39), (40, -34), (50, -30), (60, -27), (70, -24.5), (80, -21.5),
         (90, -18.5), (100, -16.5), (110, -13.5), (120, -11), (130, -8), (140, -6.5), (150, -4), (160, 0)]


def curve(step):
    for (a, x), (b, y) in zip(CURVE, CURVE[1:]):
        if a <= step <= b:
            return x + (y - x) * (step - a) / (b - a)


def f32(value):
    return struct.unpack("<f", struct.pack("<f", value))[0]


def expected(db, offset=0):
    return min(db + min(max((-11 - db) * 4 / 12.3, 0), 4) + offset, 0)


def app(direct=False, gain=None):
    """The value of debug.cme.app.<app id>."""
    return direct | (0 if gain is None else 2 | (gain + 64) << 8)


@unittest.skipIf(Uc is None, "unicorn is not installed")
class Emulated(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        written = dict(tool.shell_patches())
        cls.uc = uc = Uc(UC_ARCH_ARM64, UC_MODE_ARM)
        uc.mem_map(0, 0x100000)
        uc.mem_map(DATA, 0x10000)
        uc.mem_map(STACK, 0x10000)
        for offset in (tool.HOOK, tool.ROUTE, tool.CAVE):
            uc.mem_write(offset, written[offset])
        uc.mem_write(PROPERTY_GET_INT32, bytes.fromhex("c0035fd6"))  # ret
        uc.reg_write(r.UC_ARM64_REG_CPACR_EL1, 3 << 20)              # floating point on
        uc.hook_add(UC_HOOK_CODE, cls.on_property, begin=PROPERTY_GET_INT32, end=PROPERTY_GET_INT32)
        uc.mem_write(ORIGINAL, bytes.fromhex("c0035fd6"))
        uc.hook_add(UC_HOOK_CODE, cls.on_original, begin=ORIGINAL, end=ORIGINAL)

    def setUp(self):
        type(self).apps, type(self).asked, type(self).answer = {}, [], 0
        self.uc.mem_write(CLIENTS, bytes(0x100))

    @classmethod
    def clobber(cls, uc):
        for reg in range(r.UC_ARM64_REG_X0, r.UC_ARM64_REG_X0 + 18):     # a call may clobber these
            uc.reg_write(reg, 0xDEADBEEFDEADBEEF)
        for reg in range(r.UC_ARM64_REG_S0, r.UC_ARM64_REG_S0 + 8):
            uc.reg_write(reg, 0x7FC00000)

    @classmethod
    def on_property(cls, uc, *_):
        name = bytes(uc.mem_read(uc.reg_read(r.UC_ARM64_REG_X0), 40)).split(b"\0")[0].decode()
        cls.asked.append((name, uc.reg_read(r.UC_ARM64_REG_W1), uc.reg_read(r.UC_ARM64_REG_SP) % 16))
        cls.clobber(uc)
        answer = cls.answer if name == "debug.cme.direct_volume" else cls.apps.get(name, 0)
        uc.reg_write(r.UC_ARM64_REG_X0, answer & 0xFFFFFFFF)

    @classmethod
    def on_original(cls, uc, *_):
        """getOutputForDevices: opens direct output if it can, else falls back to a mixer like the system does."""
        x = [uc.reg_read(r.UC_ARM64_REG_X0 + i) for i in range(8)]
        sp = uc.reg_read(r.UC_ARM64_REG_SP)
        flags = struct.unpack("<I", uc.mem_read(x[5], 4))[0]
        cls.calls.append((x, uc.mem_read(sp, 1)[0], flags, sp % 16))
        cls.clobber(uc)
        if flags & 1 and not cls.direct_free:
            flags = flags & ~1 or 2
            uc.mem_write(x[5], struct.pack("<I", flags))
        elif not flags:
            uc.mem_write(x[5], struct.pack("<I", 8))
        uc.reg_write(r.UC_ARM64_REG_X0, 13 if flags & 1 else 21 if flags == 2 else 29)


class VolumeTest(Emulated):
    def run_code(self, db, flags=1, devices=(2,), offset=0, session=5):
        uc, cls = self.uc, type(self)
        cls.asked, cls.answer = [], offset
        output, devset, node, value = DATA + 0x1000, DATA + 0x2000, DATA + 0x3000, DATA + 0x4000
        uc.mem_write(output + 0x178, struct.pack("<Q", value))
        uc.mem_write(value, struct.pack("<I", flags))
        uc.mem_write(output + 0x1EC, struct.pack("<I", session))
        uc.mem_write(node + 0x1C, struct.pack("<I", devices[0] if devices else 2))
        uc.mem_write(devset, struct.pack("<QQQ", node if devices else devset + 8, node, len(devices)))
        keep = {r.UC_ARM64_REG_X19 + i: 0x1900 + i for i in range(10)}
        keep.update({r.UC_ARM64_REG_X21: output, r.UC_ARM64_REG_X28: devset, r.UC_ARM64_REG_X29: STACK + 0x9000,
                     r.UC_ARM64_REG_SP: STACK + 0x8000})
        for reg, v in keep.items():
            uc.reg_write(reg, v)
        bits = struct.unpack("<I", struct.pack("<f", db))[0]
        uc.reg_write(r.UC_ARM64_REG_S8, bits)
        uc.emu_start(tool.HOOK, tool.HOOK + 4, count=1000)
        self.assertEqual(uc.reg_read(r.UC_ARM64_REG_PC), tool.HOOK + 4)
        for reg, v in keep.items():
            self.assertEqual(uc.reg_read(reg), v)
        self.assertEqual(uc.reg_read(r.UC_ARM64_REG_S8), bits)
        return struct.unpack("<f", struct.pack("<I", uc.reg_read(r.UC_ARM64_REG_S0) & 0xFFFFFFFF))[0]

    def test_automatic_gain(self):
        for step, gain in ((45, 4), (74, 4), (100, 1.79), (120, 0), (130, 0), (160, 0)):
            with self.subTest(step=step):
                self.assertAlmostEqual(self.run_code(curve(step)) - curve(step), gain, delta=0.01)
        self.assertEqual(self.asked, [("debug.cme.direct_volume", 0, 0)])

    def test_every_step_and_offset(self):
        for offset in (-12, -3, 0, 3, 12):
            last = -1000
            for step in range(1, 161):
                got = self.run_code(curve(step), offset=offset)
                self.assertAlmostEqual(got, expected(curve(step), offset), delta=0.001)
                self.assertLessEqual(got, 0)
                self.assertTrue(got > last or got == last == 0, (offset, step))
                last = got

    def test_off_leaves_the_volume_alone(self):
        for offset in (-100, -13, 13, 2**31 - 1, -2**31):
            self.assertEqual(self.run_code(-23.3, offset=offset), f32(-23.3))

    def test_mute_and_invalid_values_are_untouched(self):
        for db in (-100.0, -758.0, float("-inf")):
            self.assertEqual(self.run_code(db), db)
            self.assertEqual(self.asked, [])
        self.assertNotEqual(*[self.run_code(float("nan"))] * 2)
        self.assertEqual(self.asked, [])

    def test_only_plain_direct_output_on_the_speaker(self):
        # mixer, deep buffer, offload, VoIP, A/V sync, MMAP
        for flags in (0x0, 0x2, 0x8, 0x20031, 0x8001, 0x41, 0x4001):
            self.assertEqual(self.run_code(-23.3, flags=flags), f32(-23.3), hex(flags))
        # earpiece, wired, Bluetooth, USB, speaker together with Bluetooth, none
        for devices in ((1,), (4,), (0x80,), (0x4000000,), (2, 0x80), ()):
            self.assertEqual(self.run_code(-23.3, devices=devices), f32(-23.3), devices)
        self.assertEqual(self.asked, [])


    def test_own_gain_of_the_app_that_plays(self):
        clients = [(0x1000 + i, 10400 + i) for i in range(6)] + [(0x7FFFFFFF, 99999), (0x1234, 99910483)]
        self.uc.mem_write(CLIENTS, b"".join(struct.pack("<iI", *c) for c in clients))
        cls = type(self)
        for session, uid in clients:
            name = f"debug.cme.app.{uid % 100000}"
            for gain in (-12, -3, 0, 4, 12):
                cls.apps = {name: app(gain=gain)}
                self.assertAlmostEqual(self.run_code(-23.3, offset=7, session=session), expected(-23.3, gain), delta=0.001)
                self.assertEqual(self.asked, [(name, 0, 0)])
            for off in (-64, -13, 13):
                cls.apps = {name: app(gain=off)}
                self.assertEqual(self.run_code(-23.3, offset=7, session=session), f32(-23.3))
            cls.apps = {name: app(direct=True)}            # no gain of its own: the common setting
            self.assertAlmostEqual(self.run_code(-23.3, offset=2, session=session), expected(-23.3, 2), delta=0.001)
            self.assertEqual(self.asked, [(name, 0, 0), ("debug.cme.direct_volume", 0, 0)])
        cls.apps = {f"debug.cme.app.{u % 100000}": app(gain=9) for _, u in clients}
        self.assertAlmostEqual(self.run_code(-23.3, offset=1, session=99), expected(-23.3, 1), delta=0.001)


class RouteTest(Emulated):
    def route(self, uid=10483, session=2001, flags=0, devices=(2,), usage=1, rate=96000, channels=3, fmt=5, extra=1, free=True):
        uc, cls = self.uc, type(self)
        cls.asked, cls.calls, cls.direct_free = [], [], free
        this, vector, node, attr, config, pflags, spatial = [DATA + 0x1000 * i for i in range(1, 8)]
        uc.mem_write(vector + 0x28, struct.pack("<QQQ", node, 0, len(devices)))      # std::set of device types
        uc.mem_write(node + 0x1C, struct.pack("<I", devices[0]))
        uc.mem_write(attr, struct.pack("<IIII", 2, usage, 0, 0))
        uc.mem_write(config, struct.pack("<III", rate, channels, fmt))
        uc.mem_write(pflags, struct.pack("<I", flags))
        sp = STACK + 0x8000
        frame = bytearray(os.urandom(0x80))
        frame[0], frame[0x5C:0x60] = extra, struct.pack("<I", uid)
        uc.mem_write(sp, bytes(frame))
        args = [this, vector, session, attr, config, pflags, spatial, DATA + 0x9000]
        for i, value in enumerate(args):
            uc.reg_write(r.UC_ARM64_REG_X0 + i, value)
        uc.reg_write(r.UC_ARM64_REG_X9, ORIGINAL)
        keep = {r.UC_ARM64_REG_X19 + i: 0x1900 + i for i in range(10)}
        keep.update({r.UC_ARM64_REG_X29: STACK + 0x9000, r.UC_ARM64_REG_SP: sp})
        for reg, value in keep.items():
            uc.reg_write(reg, value)
        uc.emu_start(tool.ROUTE, tool.ROUTE + 4, count=1000)
        self.assertEqual(uc.reg_read(r.UC_ARM64_REG_PC), tool.ROUTE + 4)
        for reg, value in keep.items():
            self.assertEqual(uc.reg_read(reg), value)
        self.assertEqual(bytes(uc.mem_read(sp, 0x80)), bytes(frame))
        for call in cls.calls:
            self.assertEqual((call[0], call[1], call[3]), (args, extra, 0))
        return ([c[2] for c in cls.calls], uc.reg_read(r.UC_ARM64_REG_X0) & 0xFFFFFFFF,
                struct.unpack("<I", uc.mem_read(pflags, 4))[0])

    def clients(self):
        data = bytes(self.uc.mem_read(CLIENTS, 64))
        return {s: u for s, u in struct.iter_unpack("<iI", data) if s}

    def test_listed_app_gets_direct_output(self):
        type(self).apps = {"debug.cme.app.10483": app(direct=True)}
        for flags in (0, DEEP):
            for rate in (88200, 96000, 176400, 192000):
                for fmt in (1, 3, 4, 5, 6):
                    for extra in (0, 1):
                        self.assertEqual(self.route(flags=flags, rate=rate, fmt=fmt, extra=extra), ([DIRECT], 13, DIRECT))
        self.assertEqual(self.asked, [("debug.cme.app.10483", 0, 0)])
        self.assertEqual(self.clients(), {2001: 10483})
        self.assertEqual(self.route(uid=99910483), ([DIRECT], 13, DIRECT))       # cloned app

    def test_same_result_as_before_when_direct_is_not_available(self):
        type(self).apps = {"debug.cme.app.10483": app(direct=True, gain=3)}
        for flags in (0, DEEP):
            before = self.route(uid=10001, flags=flags, free=False)
            self.assertEqual(before, ([flags], 29, DEEP))
            self.assertEqual(self.route(flags=flags, free=False), ([DIRECT, flags], 29, DEEP))

    def test_everything_else_is_passed_on_unchanged(self):
        type(self).apps = {"debug.cme.app.10483": app(direct=True), "debug.cme.app.10001": app(gain=5)}
        for change in (dict(uid=10001), dict(uid=1048), dict(uid=10483 // 10), dict(uid=99999)):
            self.assertEqual(self.route(**change), ([0], 29, DEEP), change)
            self.assertEqual(self.asked, [(f"debug.cme.app.{change['uid']}", 0, 0)])
        for change in (dict(devices=(4,)), dict(devices=(0x80,)), dict(devices=(0x4000000,)), dict(devices=(2, 0x80)),
                       dict(usage=2), dict(usage=14), dict(rate=48000), dict(rate=44100), dict(rate=88199),
                       dict(channels=1), dict(channels=0x3F), dict(channels=0x63F),
                       dict(fmt=0x0A000000), dict(fmt=0x24000000), dict(fmt=0xFFFFFFFF)):
            self.assertEqual(self.route(**change), ([0], 29, DEEP), change)
            self.assertEqual(self.asked, [], change)
        for flags in (0x4, 0x2, 0x11, 0x31, 0x40, 0x8000, 0x8001, 0x10000, 0x80000):
            self.assertEqual(self.route(flags=flags)[0], [flags])
            self.assertEqual(self.asked, [])
        self.assertEqual(self.clients(), {})

    def test_player_that_asks_for_direct_itself_is_only_remembered(self):
        for flags in (DIRECT, DIRECT | DEEP):
            for rate in (44100, 96000):
                self.assertEqual(self.route(uid=10345, session=77, flags=flags, rate=rate)[0], [flags])
                self.assertEqual(self.asked, [])
                self.assertEqual(self.clients(), {77: 10345})

    def test_sessions_are_reused_and_the_oldest_is_replaced(self):
        for i in range(8):
            self.route(session=100 + i, uid=10100 + i, flags=DIRECT)
        self.route(session=103, uid=10999, flags=DIRECT)
        self.assertEqual(self.clients(), {**{100 + i: 10100 + i for i in range(8)}, 103: 10999})
        for i in range(8, 11):
            self.route(session=100 + i, uid=10100 + i, flags=DIRECT)
        self.assertEqual(set(self.clients()), {*range(103, 111)})
        self.assertEqual(bytes(self.uc.mem_read(CLIENTS + 68, 60)), bytes(60))


class SourceTest(unittest.TestCase):
    @unittest.skipUnless(os.environ.get("NDK_BIN"), "NDK_BIN is not set")
    def test_shell_script_contains_the_assembled_source(self):
        written = dict(tool.shell_patches())
        for offset, _, new in tool.patches(tool.assemble()):
            self.assertEqual(written[offset], new, hex(offset))


if __name__ == "__main__":
    unittest.main()
