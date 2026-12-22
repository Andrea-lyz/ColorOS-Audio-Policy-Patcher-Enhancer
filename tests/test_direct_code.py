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
ANY_RATE, PHONE_STATE, IS_ACTIVE = CLIENTS + 68, 0x7D2F8, 0xD5D78
SPEAKER_ONLY, DIRECT, DEEP = (2,), 1, 8
USB = ((0x4000000,), (0x4000,))              # headset, device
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


def app(direct=False, gain=None, every=False):
    """The value of debug.cme.app.<app id>."""
    return direct | every << 2 | (0 if gain is None else 2 | (gain + 64) << 8)


@unittest.skipIf(Uc is None, "unicorn is not installed")
class Emulated(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        written = dict(tool.shell_patches())
        cls.uc = uc = Uc(UC_ARCH_ARM64, UC_MODE_ARM)
        uc.mem_map(0, 0x100000)
        uc.mem_map(DATA, 0x10000)
        uc.mem_map(STACK, 0x10000)
        for offset in (tool.HOOK, tool.ROUTE, tool.EFFECTS, tool.OPEN, tool.TAKEOVER, tool.CAVE):
            uc.mem_write(offset, written[offset])
        uc.mem_write(PROPERTY_GET_INT32, bytes.fromhex("c0035fd6"))  # ret
        uc.reg_write(r.UC_ARM64_REG_CPACR_EL1, 3 << 20)              # floating point on
        uc.hook_add(UC_HOOK_CODE, cls.on_property, begin=PROPERTY_GET_INT32, end=PROPERTY_GET_INT32)
        uc.mem_write(ORIGINAL, bytes.fromhex("c0035fd6"))
        uc.hook_add(UC_HOOK_CODE, cls.on_original, begin=ORIGINAL, end=ORIGINAL)
        uc.mem_write(PHONE_STATE, bytes.fromhex("c0035fd6"))
        uc.hook_add(UC_HOOK_CODE, cls.on_phone_state, begin=PHONE_STATE, end=PHONE_STATE)

    def setUp(self):
        type(self).apps, type(self).asked, type(self).answer, type(self).phone = {}, [], 0, 0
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
    def on_phone_state(cls, uc, *_):
        assert uc.reg_read(r.UC_ARM64_REG_X0) == DATA + 0x1000 and uc.reg_read(r.UC_ARM64_REG_SP) % 16 == 0
        cls.clobber(uc)
        uc.reg_write(r.UC_ARM64_REG_X0, cls.phone)

    def marked(self):
        return struct.unpack("<I", self.uc.mem_read(ANY_RATE, 4))[0]

    @classmethod
    def on_original(cls, uc, *_):
        """getOutputForDevices: opens direct output if it can, else falls back to a mixer like the system does."""
        x = [uc.reg_read(r.UC_ARM64_REG_X0 + i) for i in range(8)]
        sp = uc.reg_read(r.UC_ARM64_REG_SP)
        flags = struct.unpack("<I", uc.mem_read(x[5], 4))[0]
        cls.calls.append((x, uc.mem_read(sp, 1)[0], flags, sp % 16))
        cls.marks.append(struct.unpack("<I", uc.mem_read(ANY_RATE, 4))[0])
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
        cls.asked, cls.calls, cls.marks, cls.direct_free = [], [], [], free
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
        self.assertEqual(self.marked(), 0)                       # never left behind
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
        for change in (dict(devices=(4,)), dict(devices=(8,)), dict(devices=(0x80,)), dict(devices=(0x100,)), dict(devices=(0x400,)),
                       dict(devices=(0x2000,)), dict(devices=(0x20000000,)), dict(devices=(2, 0x80)), dict(devices=(0x4000000, 2)),
                       dict(usage=2), dict(usage=14), dict(rate=8000), dict(rate=32000), dict(rate=44099),
                       dict(channels=1), dict(channels=0x3F), dict(channels=0x63F),
                       dict(fmt=0x0A000000), dict(fmt=0x24000000), dict(fmt=0xFFFFFFFF)):
            self.assertEqual(self.route(**change), ([0], 29, DEEP), change)
            self.assertEqual(self.asked, [], change)
        for rate in (44100, 48000, 64000, 88199):               # not set to every rate
            self.assertEqual(self.route(rate=rate), ([0], 29, DEEP), rate)
        for flags in (0x4, 0x2, 0x11, 0x31, 0x40, 0x8000, 0x8001, 0x10000, 0x80000):
            self.assertEqual(self.route(flags=flags)[0], [flags])
            self.assertEqual(self.asked, [])
        self.assertEqual(self.clients(), {})

    def test_player_that_asks_for_direct_itself_is_only_remembered(self):
        for flags in (DIRECT, DIRECT | DEEP):
            for rate in (44100, 96000):
                self.assertEqual(self.route(uid=10345, session=77, flags=flags, rate=rate)[0], [flags])
                self.assertEqual((self.asked, self.marks), ([("debug.cme.app.10345", 0, 0)] if rate == 44100 else [], [0]))
                self.assertEqual(self.clients(), {77: 10345})

    def test_every_rate(self):
        type(self).apps = {"debug.cme.app.10483": app(direct=True, every=True, gain=4)}
        for rate, mark in ((44100, 1), (48000, 1), (64000, 1), (88199, 1), (88200, 0), (96000, 0), (192000, 0)):
            for flags in (0, DEEP):
                self.assertEqual(self.route(flags=flags, rate=rate), ([DIRECT], 13, DIRECT))
                self.assertEqual(self.marks, [mark], rate)
                self.assertEqual(self.route(flags=flags, rate=rate, free=False), ([DIRECT, flags], 29, DEEP))
                self.assertEqual(self.marks, [mark, 0], rate)              # the second try is the untouched one
            self.assertEqual(self.route(flags=DIRECT, rate=rate), ([DIRECT], 13, DIRECT))
            self.assertEqual(self.marks, [mark])
            self.assertEqual(self.route(flags=DIRECT, rate=rate, free=False)[0], [DIRECT])     # falls back by itself
        self.assertEqual(self.clients(), {2001: 10483})

    def test_usb_dac_takes_every_rate_without_the_experimental_setting(self):
        type(self).apps = {"debug.cme.app.10483": app(direct=True, gain=4)}
        for devices in USB:
            for rate, mark in ((44100, 1), (48000, 1), (88199, 1), (88200, 0), (96000, 0), (384000, 0)):
                for flags in (0, DEEP):
                    self.assertEqual(self.route(devices=devices, flags=flags, rate=rate), ([DIRECT], 13, DIRECT))
                    self.assertEqual(self.marks, [mark], rate)
                    self.assertEqual(self.route(devices=devices, flags=flags, rate=rate, free=False), ([DIRECT, flags], 29, DEEP))
                    self.assertEqual(self.marks, [mark, 0], rate)
                self.assertEqual(self.route(devices=devices, flags=DIRECT, rate=rate), ([DIRECT], 13, DIRECT))
                self.assertEqual(self.marks, [mark], rate)

    def test_usb_dac_leaves_everything_else_alone(self):
        type(self).apps = {"debug.cme.app.10483": app(direct=True), "debug.cme.app.10001": app(every=True, gain=3)}
        for devices in USB:
            for change in (dict(uid=10001), dict(uid=10002), dict(usage=2), dict(usage=5), dict(usage=14), dict(rate=32000),
                           dict(channels=1), dict(channels=0x3F), dict(fmt=0x0A000000)):
                self.assertEqual(self.route(devices=devices, **{"rate": 48000, **change}), ([0], 29, DEEP), change)
                self.assertEqual(self.marks, [0], change)
            type(self).phone = 2
            self.assertEqual(self.route(devices=devices), ([0], 29, DEEP))
            type(self).phone = 0

    def test_every_rate_leaves_everything_else_alone(self):
        type(self).apps = {"debug.cme.app.10483": app(direct=True, every=True), "debug.cme.app.10001": app(every=True)}
        for rate in (44100, 48000):
            for flags in (0, DIRECT):
                for change in (dict(uid=10001), dict(uid=10002), dict(devices=(1,)), dict(devices=(4,)), dict(devices=(0x80,)),
                               dict(devices=(0x4000000, 2)), dict(devices=(2, 0x80)), dict(usage=2), dict(usage=3), dict(usage=4),
                               dict(usage=5), dict(usage=6), dict(usage=12), dict(usage=14), dict(channels=1), dict(channels=0x3F),
                               dict(fmt=0x0A000000)):
                    self.assertEqual(self.route(flags=flags, rate=rate, **change)[0], [flags], (rate, flags, change))
                    self.assertEqual(self.marks, [0], (rate, flags, change))
            for flags in (0x4, 0x2, 0x11, 0x31, 0x40, 0x8000, 0x8001, 0x10000, 0x80000):
                self.assertEqual((self.route(flags=flags, rate=rate)[0], self.marks, self.asked), ([flags], [0], []))

    def test_nothing_new_while_ringing_or_in_a_call(self):
        type(self).apps = {"debug.cme.app.10483": app(direct=True, every=True)}
        for phone in (1, 2, 3, 4, 5, 6):
            type(self).phone = phone
            for rate in (44100, 48000, 96000):
                for flags in (0, DEEP):
                    self.assertEqual(self.route(rate=rate, flags=flags), ([flags], 29, DEEP))
                    self.assertEqual(self.marks, [0])
            self.assertEqual((self.route(rate=48000, flags=DIRECT)[0], self.marks), ([DIRECT], [0]))
        type(self).phone = 0
        self.assertEqual(self.route(rate=44100), ([DIRECT], 13, DIRECT))

    def test_sessions_are_reused_and_the_oldest_is_replaced(self):
        for i in range(8):
            self.route(session=100 + i, uid=10100 + i, flags=DIRECT)
        self.route(session=103, uid=10999, flags=DIRECT)
        self.assertEqual(self.clients(), {**{100 + i: 10100 + i for i in range(8)}, 103: 10999})
        for i in range(8, 11):
            self.route(session=100 + i, uid=10100 + i, flags=DIRECT)
        self.assertEqual(set(self.clients()), {*range(103, 111)})
        self.assertEqual(bytes(self.uc.mem_read(CLIENTS + 68, 60)), bytes(60))


class GateTest(Emulated):
    """The two places where the system refuses direct output below 88.2 kHz."""
    config = struct.pack("<III", 44100, 3, 5) + bytes(range(1, 0x4D))          # audio_config_t, 0x58 bytes

    def mark(self, on):
        self.uc.mem_write(ANY_RATE, struct.pack("<I", on))

    def effects(self):
        """Returns the config the effects code of the system gets to see."""
        uc, seen = self.uc, []
        sp, args = STACK + 0x8000, [DATA + 0x1000 * i for i in range(1, 9)]
        uc.mem_write(args[6], self.config)

        def callee(uc, *_):
            got = [uc.reg_read(r.UC_ARM64_REG_X0 + i) for i in range(8)]
            self.assertEqual(got[:6] + got[7:], args[:6] + args[7:])
            self.assertEqual(uc.reg_read(r.UC_ARM64_REG_SP) % 16, 0)
            seen.append(bytes(uc.mem_read(got[6], 0x58)))
            self.clobber(uc)

        keep = {r.UC_ARM64_REG_X19 + i: 0x1900 + i for i in range(10)}
        keep.update({r.UC_ARM64_REG_X29: STACK + 0x9000, r.UC_ARM64_REG_SP: sp})
        for reg, value in [*keep.items(), *((r.UC_ARM64_REG_X0 + i, v) for i, v in enumerate(args))]:
            uc.reg_write(reg, value)
        uc.mem_write(0x200, bytes.fromhex("c0035fd6"))
        uc.reg_write(r.UC_ARM64_REG_X8, 0x200)
        hook = uc.hook_add(UC_HOOK_CODE, callee, begin=0x200, end=0x200)
        uc.emu_start(tool.EFFECTS, tool.EFFECTS + 4, count=200)
        uc.hook_del(hook)
        self.assertEqual(uc.reg_read(r.UC_ARM64_REG_PC), tool.EFFECTS + 4)
        for reg, value in keep.items():
            self.assertEqual(uc.reg_read(reg), value)
        self.assertEqual(bytes(uc.mem_read(args[6], 0x58)), self.config)       # the real one is never changed
        return seen

    def test_effects_code_sees_a_marked_request_as_88200(self):
        self.mark(0)
        self.assertEqual(self.effects(), [self.config])
        self.mark(1)
        self.assertEqual(self.effects(), [struct.pack("<I", 88200) + self.config[4:]])

    def test_rate_check_of_open_direct_output(self):
        uc = self.uc
        uc.mem_write(DATA + 0x100, self.config)
        for on, rate in ((0, 44100), (1, 88200)):
            self.mark(on)
            keep = {r.UC_ARM64_REG_X0 + i: 0x1000 + i for i in range(29) if i not in (8, 16, 17)}
            keep[r.UC_ARM64_REG_X22] = DATA + 0x100
            for reg, value in keep.items():
                uc.reg_write(reg, value)
            uc.emu_start(tool.OPEN, tool.OPEN + 4, count=20)
            self.assertEqual(uc.reg_read(r.UC_ARM64_REG_X8), rate)
            for reg, value in keep.items():
                self.assertEqual(uc.reg_read(reg), value)


    def test_who_may_take_over_the_direct_output(self):
        uc, output, keep_open, close = self.uc, DATA + 0x100, 0x4F444, 0x4F590
        qq, tidal, clone = 10619, 10483, 99910619
        for uids, owner, asking, active, end, asked in (
                ({}, 5, 5, 1, close, 0), ({}, 5, 5, 0, close, 0),                       # the next song in the same session
                ({}, 5, 6, 1, keep_open, 1), ({}, 5, 6, 0, close, 1), ({}, 0, 6, 0, close, 1),
                ({225: qq, 233: qq}, 225, 233, 1, close, 0),                            # the next song in a new session
                ({233: qq, 225: qq}, 225, 233, 0, close, 0),
                ({225: qq, 233: qq}, 233, 225, 1, keep_open, 0),                        # the old song may not take it back,
                ({225: qq, 233: qq}, 233, 225, 0, keep_open, 0),                        # even before the new one has started
                ({225: qq, 233: tidal}, 225, 233, 1, keep_open, 1),                     # another app, or its clone
                ({225: qq, 233: tidal}, 233, 225, 0, close, 1), ({225: qq, 233: clone}, 233, 225, 0, close, 1),
                ({225: qq, 233: clone}, 225, 233, 1, keep_open, 1),
                ({225: qq}, 225, 233, 1, keep_open, 1), ({233: qq}, 225, 233, 1, keep_open, 1),   # one of them unknown
                ({}, 0, 233, 1, keep_open, 1),
                ({i: tidal for i in range(1, 7)} | {225: qq, 233: qq}, 225, 233, 1, close, 0)):
            calls = []
            uc.mem_write(CLIENTS, b"".join(struct.pack("<II", *item) for item in uids.items()).ljust(64, b"\0"))

            def is_active(uc, *_):
                calls.append((uc.reg_read(r.UC_ARM64_REG_X0), uc.reg_read(r.UC_ARM64_REG_W1), uc.reg_read(r.UC_ARM64_REG_SP) % 16))
                self.clobber(uc)
                uc.reg_write(r.UC_ARM64_REG_X0, 0xABCD00 | active)                               # a bool: only one byte counts

            uc.mem_write(IS_ACTIVE, bytes.fromhex("c0035fd6"))
            hook = uc.hook_add(UC_HOOK_CODE, is_active, begin=IS_ACTIVE, end=IS_ACTIVE)
            stop = uc.hook_add(UC_HOOK_CODE, lambda u, a, *_: a in (keep_open, close) and u.emu_stop(), begin=0x4F400, end=0x4F600)
            uc.mem_write(output + 0x1EC, struct.pack("<I", owner))
            uc.mem_write(STACK + 0x8044, struct.pack("<I", asking))
            keep = {r.UC_ARM64_REG_X19 + i: 0x1900 + i for i in range(10)}
            keep.update({r.UC_ARM64_REG_X23: output, r.UC_ARM64_REG_X29: STACK + 0x9000, r.UC_ARM64_REG_SP: STACK + 0x8000})
            for reg, value in keep.items():
                uc.reg_write(reg, value)
            uc.emu_start(tool.TAKEOVER, 0, count=150)
            uc.hook_del(hook)
            uc.hook_del(stop)
            self.assertEqual((uc.reg_read(r.UC_ARM64_REG_PC), calls), (end, [(output, 0, 0)] * asked), (uids, owner, asking, active))
            for reg, value in keep.items():
                self.assertEqual(uc.reg_read(reg), value)


@unittest.skipIf(Uc is None, "unicorn is not installed")
@unittest.skipUnless(os.environ.get("DIRECT_STOCK_DIR"), "DIRECT_STOCK_DIR is not set")
class SystemGateTest(unittest.TestCase):
    """The real instructions of the system at both places, stock and patched, for music and for calls."""
    EXT, STUBS = 0x400000, 0x500000
    EFFECTS_CODE, EFFECTS_END = 0x4C978, 0x4CA98                    # handlePcmDirectOutputEffects
    VOIP = 0x8001                                                   # what the system asks for in a network call

    def setUp(self):
        stock = Path(os.environ["DIRECT_STOCK_DIR"])
        self.apm = (stock / "libaudiopolicymanagerdefault.so").read_bytes()
        self.ext = (stock / "libaudiopolicyextimpl.so").read_bytes()

    def machine(self, patched, marked):
        uc = Uc(UC_ARCH_ARM64, UC_MODE_ARM)
        apm, ext = bytearray(self.apm), bytearray(self.ext)
        if patched:
            for offset, new in tool.shell_patches():
                apm[offset:offset + len(new)] = new
            ext[0x4C9A4:0x4C9A8] = bytes.fromhex("1f5d0571")        # cmp w8, #0x157
        uc.mem_map(0, 0x100000)
        uc.mem_write(0x2E000, bytes(apm[0x2E000:0xD8000]))
        uc.mem_map(self.EXT, 0x100000)
        uc.mem_write(self.EXT, bytes(ext[:0xB0000]))
        uc.mem_map(DATA, 0x10000)
        uc.mem_map(STACK, 0x10000)
        uc.reg_write(r.UC_ARM64_REG_CPACR_EL1, 3 << 20)
        uc.mem_write(ANY_RATE, struct.pack("<I", marked))
        # strncmp: Qualcomm; properties: on; app lists: not listed
        for plt, value in ((0xAD840, 0), (0xAD7F8, 1), (0xAD8B8, 1), (0xADA68, 0), (0xACFD0, 0)):
            uc.mem_write(self.EXT + plt, struct.pack("<II", 0x52800000 | value << 5, 0xD65F03C0))
        return uc

    def effects(self, patched, marked, flags, rate):
        """The flags left after the effects code."""
        uc = self.machine(patched, marked)
        uc.mem_write(DATA, struct.pack("<I", flags))
        uc.mem_write(DATA + 0x100, struct.pack("<III", rate, 3, 5))
        uc.mem_write(DATA + 0x300, b"qcom\0")
        # called like this by forceOutputForMusicEffects, which has the config from the gate in x6
        for reg, value in ((r.UC_ARM64_REG_X1, DATA + 0x200), (r.UC_ARM64_REG_X2, DATA), (r.UC_ARM64_REG_X3, DATA + 0x300),
                           (r.UC_ARM64_REG_X4, 10483), (r.UC_ARM64_REG_X5, 9), (r.UC_ARM64_REG_X6, DATA + 0x100),
                           (r.UC_ARM64_REG_X8, self.EXT + self.EFFECTS_CODE), (r.UC_ARM64_REG_SP, STACK + 0x8000)):
            uc.reg_write(reg, value)
        uc.emu_start(tool.EFFECTS, tool.EFFECTS + 4, count=500)
        self.assertEqual(uc.reg_read(r.UC_ARM64_REG_PC), tool.EFFECTS + 4)
        return struct.unpack("<I", uc.mem_read(DATA, 4))[0]

    def opens(self, patched, marked, flags, rate):
        """Whether openDirectOutput goes on while an effect is on that cannot be offloaded."""
        uc, passed, refused = self.machine(patched, marked), 0x4ECD8, 0x4F3F0
        uc.mem_write(DATA + 0x100, struct.pack("<III", rate, 3, 5))
        uc.reg_write(r.UC_ARM64_REG_X22, DATA + 0x100)
        uc.reg_write(r.UC_ARM64_REG_W4, flags)
        end = []
        uc.hook_add(UC_HOOK_CODE, lambda u, a, *_: a in (passed, refused) and (end.append(a), u.emu_stop()))
        uc.emu_start(0x4F304, 0, count=50)
        return end == [passed]

    def test_music(self):
        for rate, stock, patched, marked in ((44100, 0, 0, 1), (48000, 0, 0, 1), (88200, 0, 1, 1), (96000, 1, 1, 1)):
            for run in (self.opens, lambda *a: self.effects(*a) & 1):
                self.assertEqual((run(False, 0, DIRECT, rate), run(True, 0, DIRECT, rate), run(True, 1, DIRECT, rate)),
                                 (stock, patched, marked), rate)

    def test_calls_get_the_same_answer_as_from_the_stock_system(self):
        for flags in (self.VOIP, 0x8000):
            for rate in (8000, 16000, 32000, 44100, 48000, 96000):
                for patched, marked in ((False, 0), (True, 0), (True, 1)):
                    self.assertEqual(self.effects(patched, marked, flags, rate), flags)
                    self.assertTrue(self.opens(patched, marked, flags, rate))


class SourceTest(unittest.TestCase):
    @unittest.skipUnless(os.environ.get("NDK_BIN"), "NDK_BIN is not set")
    def test_shell_script_contains_the_assembled_source(self):
        written = dict(tool.shell_patches())
        for offset, _, new in tool.patches(tool.assemble()):
            self.assertEqual(written[offset], new, hex(offset))


if __name__ == "__main__":
    unittest.main()
