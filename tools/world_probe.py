"""Explore the world (DAT) layout inside a user-supplied REZ archive.

Purpose: Read-only, black-box analysis of the object list and geometry blocks.
Dependencies: Python 3 standard library and rez_list.py in this folder.
Author: AI (Claude)
"""
import collections
import importlib.util
import pathlib
import struct
import sys

SPEC = importlib.util.spec_from_file_location(
    "rez_list", pathlib.Path(__file__).resolve().with_name("rez_list.py"))
rez = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(rez)


def hexdump(data, base=0):
    """Print bytes as offset, hex and printable text."""
    for i in range(0, len(data), 16):
        row = data[i:i + 16]
        text = "".join(chr(b) if 32 <= b < 127 else "." for b in row)
        print(f"  {base + i:06x} {row.hex(' '):47} {text}")


def worlds(path):
    """Yield (name, bytes) for each world in the archive."""
    buf = pathlib.Path(path).read_bytes()
    _version, root, size = struct.unpack_from("<3I", buf, rez.HEADER_TEXT)
    for name, ext, start, length in rez.walk(buf, root, size):
        if ext.upper() == "DAT":
            yield name, buf[start:start + length]


def text(d, p):
    """Read a string with a 16-bit length prefix."""
    n, = struct.unpack_from("<H", d, p)
    return d[p + 2:p + 2 + n].decode("cp1252"), p + 2 + n


def main():
    """Dump the regions around each header offset for one world."""
    data = dict(worlds(sys.argv[1]))
    d = data[sys.argv[2]]
    _v, first, second, n = struct.unpack_from("<4I", d, 0)
    print("size", hex(len(d)), "first", hex(first), "second", hex(second), "info end", hex(16 + n))
    print("first offset:")
    hexdump(d[first:first + 400], first)
    print("before second offset:")
    hexdump(d[second - 64:second], second - 64)
    print("second offset:")
    hexdump(d[second:second + 256], second)
    print("file tail:")
    hexdump(d[-96:], len(d) - 96)
    print("texture-like strings:")
    pos, hits = 0, []
    while (pos := d.lower().find(b".dtx", pos + 1)) > 0:
        hits.append(pos)
    print("  count", len(hits), [hex(h) for h in hits[:6]], [hex(h) for h in hits[-6:]])
    for name, w in list(data.items())[:61:6]:
        _v, a, b, n = struct.unpack_from("<4I", w, 0)
        print(f"  {name:28} size={len(w):8} first-infoend={a - 16 - n} second={b:7} objects={struct.unpack_from('<I', w, a)[0]}")


if __name__ == "__main__":
    main()
