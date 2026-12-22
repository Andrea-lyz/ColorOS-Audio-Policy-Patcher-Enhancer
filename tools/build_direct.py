"""Assemble tools/direct.S and put the bytes into common/direct.sh.

    python tools/build_direct.py [--write] [<directory with the stock libaudiopolicymanagerdefault.so> [<output>]]

Needs the NDK (NDK_BIN = its bin directory). With the stock library, which is not part of this
repository, it also prints the SHA-256 for DIRECT_APM_OUT.
"""
import hashlib, os, pathlib, re, shutil, struct, subprocess, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
CAVE, HOOK, ROUTE = 0xd7380, 0xb553c, 0x4b048
EFFECTS, OPEN, TAKEOVER = 0x815c4, 0x4f308, 0x4f538
SEGMENT = 0x40 + 2 * 56          # program header of the executable segment


def tool(name):
    base = os.environ.get("NDK_BIN", "")
    path = shutil.which(name, path=base or None)
    if not path:
        sys.exit(f"{name} not found; set NDK_BIN")
    return path


def assemble():
    with tempfile.TemporaryDirectory() as tmp:
        obj, raw = os.path.join(tmp, "a.o"), os.path.join(tmp, "a.bin")
        subprocess.run([tool("clang"), "--target=aarch64-linux-android35", "-march=armv8.3-a", "-c",
                        str(ROOT / "tools/direct.S"), "-o", obj], check=True)
        subprocess.run([tool("llvm-objcopy"), "-O", "binary", "-j", ".text", obj, raw], check=True)
        return pathlib.Path(raw).read_bytes()


def patches(code):
    """(file offset, stock bytes, new bytes) of the added code."""
    return [
        (ROUTE, bytes.fromhex("20013fd6"), struct.pack("<I", 0x94000000 | (CAVE + 4 - ROUTE) // 4)),
        (EFFECTS, bytes.fromhex("00013fd6"), struct.pack("<I", 0x94000000 | (CAVE + 8 - EFFECTS) // 4)),
        (OPEN, bytes.fromhex("c80240b9"), struct.pack("<I", 0x94000000 | (CAVE + 12 - OPEN) // 4)),
        # ldr w0,[sp,#0x44]; bl takeover; tbz w0,#0,0x4f444; b 0x4f590; nop
        (TAKEOVER, bytes.fromhex("40fe82d2010340f9f7d241b92081b2f28047cff2"),
         struct.pack("<5I", 0xb94047e0, 0x94000000 | (CAVE + 16 - TAKEOVER - 4) // 4,
                     0x36000000 | ((0x4f444 - TAKEOVER - 8) // 4 & 0x3fff) << 5, 0x14000000 | (0x4f590 - TAKEOVER - 12) // 4, 0xd503201f)),
        (HOOK, bytes.fromhex("0041201e"), struct.pack("<I", 0x94000000 | (CAVE - HOOK) // 4)),
        (CAVE, bytes(len(code)), code),
        # Extend the executable segment to the end of its page, so that it covers the added code.
        (SEGMENT + 0x20, struct.pack("<QQ", 0xa9380, 0xa9380), struct.pack("<QQ", 0xaa000, 0xaa000)),
    ]


def shell_patches():
    """The writes common/direct.sh makes to libaudiopolicymanagerdefault.so."""
    text = (ROOT / "common/direct.sh").read_text(encoding="utf-8")
    body = text[text.index("direct_patch_apm() {"):]
    body = body[:body.index("\n}")]
    out = []
    for offset, count, data in re.findall(r"direct_put \"\$1\" (\d+) (\d+) '([^']*)'", body.replace("'\\\n        '", "")):
        value = bytes(int(x, 8) for x in re.findall(r"\\(\d{3})", data))
        assert len(value) == int(count), offset
        out.append((int(offset), value))
    return out


def octal(data):
    return "".join("\\%03o" % b for b in data)


COMMENTS = {
    ROUTE: "0x4b048: blr x9 -> bl 0xd7384 (asking for an output once the device is known)",
    EFFECTS: "0x815c4: blr x8 -> bl 0xd7388 (the effects code looks at the request)",
    OPEN: "0x4f308: ldr w8,[x22] -> bl 0xd738c (the rate check while effects are on)",
    TAKEOVER: "0x4f538: close the open direct output if it holds the player's previous song or is silent (bl 0xd7390)",
    HOOK: "0xb553c: fmov s0,s8 -> bl 0xd7380 (the volume in dB on its way to the output)",
    CAVE: "0xd7380: the added code, see tools/direct.S",
    SEGMENT + 0x20: "Executable segment up to the end of its page, to cover the added code",
}
START, END = "    # added code: written by tools/build_direct.py --write\n", "    # added code end\n"


def shell_text(code):
    rows = []
    for offset, _, new in patches(code):
        text = octal(new)                      # 24 bytes a line
        lines = [text[i:i + 96] for i in range(0, len(text), 96)]
        rows.append(f"    # {COMMENTS[offset]}\n    direct_put \"$1\" {offset} {len(new)} '"
                    + "'\\\n        '".join(lines) + "'")
    return START + " &&\n".join(rows) + "\n" + END


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "--write"]
    code = assemble()
    script = ROOT / "common/direct.sh"
    text = script.read_bytes().decode()
    begin, end = text.index(START), text.index(END) + len(END)
    if "--write" in sys.argv:
        script.write_bytes((text[:begin] + shell_text(code) + text[end:]).encode())
    print(len(code), "bytes,", "same as" if shell_text(code) == text[begin:end] else "different from", "the old script")
    if args:
        lib = bytearray((pathlib.Path(args[0]) / "libaudiopolicymanagerdefault.so").read_bytes())
        for offset, old, _ in patches(code):
            assert lib[offset:offset + len(old)] == old, hex(offset)
        for offset, new in shell_patches():
            lib[offset:offset + len(new)] = new
        print("sha256", hashlib.sha256(lib).hexdigest())
        if len(args) > 1:
            pathlib.Path(args[1]).write_bytes(lib)
