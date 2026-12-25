"""Probe texture, model, sprite and world headers inside a REZ archive.

Purpose: Read-only, black-box format analysis of user-supplied data files.
         Program code entries (DLL, LTO) are deliberately never opened.
Dependencies: Python 3 standard library and rez_list.py in this folder.
Author: AI (Claude)
"""
import collections
import importlib.util
import mmap
import pathlib
import struct
import sys

SPEC = importlib.util.spec_from_file_location(
    "rez_list", pathlib.Path(__file__).resolve().with_name("rez_list.py"))
rez = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(rez)


def hexdump(data):
    """Print bytes as offset, hex and printable text."""
    for i in range(0, len(data), 16):
        row = data[i:i + 16]
        text = "".join(chr(b) if 32 <= b < 127 else "." for b in row)
        print(f"  {i:04x} {row.hex(' '):47} {text}")


def probe_textures(buf, files):
    """Test header-size and mip-chain hypotheses against every texture."""
    fits, dims, misfits = collections.Counter(), collections.Counter(), []
    for name, _ext, start, size in files:
        if size < 44:
            misfits.append((name, size, "short"))
            continue
        kind, version, w, h, mips, sections = struct.unpack_from("<Ii4H", buf, start)
        pixels = sum(max(1, w >> m) * max(1, h >> m) for m in range(4))
        extra = size - pixels
        fits[(kind, version, mips, sections, extra)] += 1
        dims[(w, h)] += 1
        if kind:
            misfits.append((name, size, f"kind={kind} {w}x{h}"))
    print("  (kind, version, mips, sections, bytes beyond 4 mips at 8bpp):")
    for key, n in fits.most_common(12):
        print("   ", n, key)
    print("  common sizes:", dims.most_common(12))
    print("  unusual:", misfits[:8])


def probe_model(buf, start, size):
    """Follow the length-prefixed section names in a model file."""
    pos, seen = 0, []
    while 0 <= pos < size and len(seen) < 32:
        n, = struct.unpack_from("<H", buf, start + pos)
        name = buf[start + pos + 2:start + pos + 2 + n].decode("cp1252", "replace")
        nxt, = struct.unpack_from("<i", buf, start + pos + 2 + n)
        seen.append((name[:24], pos, nxt))
        if nxt <= pos:
            break
        pos = nxt
    return seen


def main():
    """Probe each supported format in the archive named on the command line."""
    with open(sys.argv[1], "rb") as f, mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ) as buf:
        _version, root, size = struct.unpack_from("<3I", buf, rez.HEADER_TEXT)
        groups = collections.defaultdict(list)
        for entry in rez.walk(buf, root, size):
            groups[entry[1].upper()].append(entry)
        for ext in ("DTX", "ABC", "SPR", "DAT"):
            print(f"\n== {ext}")
            for name, _e, start, length in sorted(groups[ext], key=lambda e: e[3])[len(groups[ext]) // 2:][:2]:
                print(f" {name} ({length} bytes)")
                hexdump(buf[start:start + min(length, 112)])
        print("\n== DTX statistics")
        probe_textures(buf, groups["DTX"])
        print("\n== ABC sections")
        layouts = collections.Counter()
        for _n, _e, start, length in groups["ABC"]:
            layouts[tuple(s[0] for s in probe_model(buf, start, length))] += 1
        for layout, n in layouts.most_common(6):
            print("  ", n, layout)
        print("\n== DAT leading words")
        for name, _e, start, length in groups["DAT"][:8]:
            print("  ", name, length, struct.unpack_from("<8I", buf, start))


if __name__ == "__main__":
    main()
