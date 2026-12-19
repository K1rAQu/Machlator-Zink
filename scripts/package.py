#!/usr/bin/env python3
"""Checks what scripts/build.sh made and packs it for a release.

    python3 scripts/package.py <build output dir> <tag> <NDK name> <output dir>

Makes machlator-zink-<tag>.zip (the two libraries, the licences and zink.json, which says what they are) and
machlator-zink-<tag>-symbols.zip (the unstripped libraries, for the addresses in a crash log).
"""
import hashlib
import json
import os
import re
import struct
import sys
import zipfile
from pathlib import Path

# What an Android app may link to (the NDK's stable libraries) and our own.
SYSTEM = {"libc.so", "libm.so", "libdl.so", "liblog.so", "libsync.so", "libz.so"}


def needed(elf: bytes, name: str) -> list:
    """DT_NEEDED of an arm64 library; refuses any other file."""
    if elf[:6] != b"\x7fELF\x02\x01" or struct.unpack_from("<H", elf, 18)[0] != 183:
        sys.exit(f"{name}: not an arm64 ELF library")
    phoff, = struct.unpack_from("<Q", elf, 32)
    phentsize, phnum = struct.unpack_from("<HH", elf, 54)
    heads = [struct.unpack_from("<IIQQQQQQ", elf, phoff + i * phentsize) for i in range(phnum)]
    file_offset = lambda va: next(h[2] + va - h[3] for h in heads if h[0] == 1 and h[3] <= va < h[3] + h[5])  # noqa: E731
    dynamic = next(h for h in heads if h[0] == 2)
    tags = [struct.unpack_from("<QQ", elf, dynamic[2] + i) for i in range(0, dynamic[5], 16)]
    strings = file_offset(next(v for t, v in tags if t == 5))
    return [elf[strings + v:elf.index(b"\0", strings + v)].decode() for t, v in tags if t == 1]


def pack(path: Path, files: dict) -> None:
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for name in sorted(files):
            info = zipfile.ZipInfo(name, (2000, 1, 1, 0, 0, 0))  # the same input gives the same archive
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            z.writestr(info, files[name])
    print(f"{path}: {path.stat().st_size} bytes, SHA-256 {hashlib.sha256(path.read_bytes()).hexdigest()}")


def main() -> None:
    src, tag, ndk, out = Path(sys.argv[1]), sys.argv[2], sys.argv[3], Path(sys.argv[4])
    libs = {p.name: p.read_bytes() for p in sorted(src.glob("*.so"))}
    gallium = [n for n in libs if re.fullmatch(r"libgallium-[\d.]+\.so", n)]
    if sorted(libs) != sorted(["libEGL_mesa.so", *gallium]) or len(gallium) != 1:
        sys.exit(f"expected libEGL_mesa.so and one libgallium-*.so, found {sorted(libs)}")
    for name, data in libs.items():
        foreign = [n for n in needed(data, name) if n not in SYSTEM and n not in libs]
        if foreign:
            sys.exit(f"{name} needs {foreign}, which Android does not give an app")
    if b"MLR_ZINK_VK_GIPA" not in libs[gallium[0]]:
        sys.exit("the patch that takes the loaded Vulkan driver is not in libgallium")
    texts = {p.name: p.read_bytes() for p in sorted(src.glob("Mesa-*.txt"))}
    if len(texts) != 3:
        sys.exit(f"licence texts missing: {sorted(texts)}")
    about = {
        "tag": tag,
        "mesa": gallium[0][len("libgallium-"):-len(".so")],
        "ndk": ndk,
        "commit": os.environ.get("GITHUB_SHA", ""),
        "files": {n: hashlib.sha256(d).hexdigest() for n, d in {**libs, **texts}.items()},
    }
    out.mkdir(parents=True, exist_ok=True)
    pack(out / f"machlator-zink-{tag}.zip", {**libs, **texts, "zink.json": (json.dumps(about, indent=2) + "\n").encode()})
    pack(out / f"machlator-zink-{tag}-symbols.zip", {p.name: p.read_bytes() for p in sorted((src / "symbols").glob("*.so"))})


if __name__ == "__main__":
    main()
