"""Run the machine code that common/direct.sh writes for the direct volume (needs the unicorn package)."""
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


@unittest.skipIf(Uc is None, "unicorn is not installed")
class DirectVolumeCodeTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        written = dict(tool.shell_patches())
        cls.uc = uc = Uc(UC_ARCH_ARM64, UC_MODE_ARM)
        uc.mem_map(0, 0x100000)
        uc.mem_map(DATA, 0x10000)
        uc.mem_map(STACK, 0x10000)
        for offset in (tool.HOOK, tool.CAVE):
            uc.mem_write(offset, written[offset])
        uc.mem_write(PROPERTY_GET_INT32, bytes.fromhex("c0035fd6"))  # ret
        uc.reg_write(r.UC_ARM64_REG_CPACR_EL1, 3 << 20)              # floating point on
        uc.hook_add(UC_HOOK_CODE, cls.on_property, begin=PROPERTY_GET_INT32, end=PROPERTY_GET_INT32)

    @classmethod
    def on_property(cls, uc, *_):
        name = bytes(uc.mem_read(uc.reg_read(r.UC_ARM64_REG_X0), 40)).split(b"\0")[0].decode()
        cls.asked.append((name, uc.reg_read(r.UC_ARM64_REG_W1), uc.reg_read(r.UC_ARM64_REG_SP) % 16))
        for reg in range(r.UC_ARM64_REG_X1, r.UC_ARM64_REG_X1 + 17):     # a call may clobber these
            uc.reg_write(reg, 0xDEADBEEFDEADBEEF)
        for reg in range(r.UC_ARM64_REG_S0, r.UC_ARM64_REG_S0 + 8):
            uc.reg_write(reg, 0x7FC00000)
        uc.reg_write(r.UC_ARM64_REG_X0, cls.answer & 0xFFFFFFFF)

    def run_code(self, db, flags=1, devices=(2,), offset=0):
        uc, cls = self.uc, type(self)
        cls.asked, cls.answer = [], offset
        output, devset, node, value = DATA + 0x1000, DATA + 0x2000, DATA + 0x3000, DATA + 0x4000
        uc.mem_write(output + 0x178, struct.pack("<Q", value))
        uc.mem_write(value, struct.pack("<I", flags))
        uc.mem_write(node + 0x1C, struct.pack("<I", devices[0] if devices else 2))
        uc.mem_write(devset, struct.pack("<QQQ", node if devices else devset + 8, node, len(devices)))
        keep = {r.UC_ARM64_REG_X19 + i: 0x1900 + i for i in range(10)}
        keep.update({r.UC_ARM64_REG_X21: output, r.UC_ARM64_REG_X28: devset, r.UC_ARM64_REG_X29: STACK + 0x9000,
                     r.UC_ARM64_REG_SP: STACK + 0x8000})
        for reg, v in keep.items():
            uc.reg_write(reg, v)
        bits = struct.unpack("<I", struct.pack("<f", db))[0]
        uc.reg_write(r.UC_ARM64_REG_S8, bits)
        uc.emu_start(tool.HOOK, tool.HOOK + 4, count=200)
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


class DirectVolumeSourceTest(unittest.TestCase):
    @unittest.skipUnless(os.environ.get("NDK_BIN"), "NDK_BIN is not set")
    def test_shell_script_contains_the_assembled_source(self):
        written = dict(tool.shell_patches())
        for offset, _, new in tool.patches(tool.assemble()):
            self.assertEqual(written[offset], new, hex(offset))


if __name__ == "__main__":
    unittest.main()
