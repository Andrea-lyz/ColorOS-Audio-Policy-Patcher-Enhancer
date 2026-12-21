#!/usr/bin/env python3
"""Write update.json for KernelSU online updates next to a built module ZIP.

module.prop carries
    updateJson=https://github.com/<repo>/releases/latest/download/update.json
so managers read this file from the latest release and offer an update when its versionCode is
higher than the installed one. Version and code are read from the ZIP itself, because
scripts/build.sh may override those in the source tree.

Usage: python3 tools/update_json.py <owner/repo> <module.zip> <output directory>
The release must also carry the notes as changelog.md.
"""
import json
from pathlib import Path
import sys
import zipfile


def read_prop(archive):
    with zipfile.ZipFile(archive) as z:
        lines = z.read("module.prop").decode("utf-8").splitlines()
    return dict(line.split("=", 1) for line in lines if "=" in line and not line.startswith("#"))


def main():
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    repo, archive, out = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
    prop = read_prop(archive)
    expect = f"https://github.com/{repo}/releases/latest/download/update.json"
    if prop.get("updateJson") != expect:
        sys.exit(f"module.prop updateJson is {prop.get('updateJson')!r}, expected {expect}")
    base = f"https://github.com/{repo}/releases/download/v{prop['version']}"
    data = {
        "version": prop["version"],
        "versionCode": int(prop["versionCode"]),
        "zipUrl": f"{base}/{archive.name}",
        "changelog": f"{base}/changelog.md",
    }
    out.mkdir(parents=True, exist_ok=True)
    text = json.dumps(data, ensure_ascii=False, indent=2) + "\n"
    (out / "update.json").write_text(text, encoding="utf-8", newline="\n")
    print(text, end="")


if __name__ == "__main__":
    main()
