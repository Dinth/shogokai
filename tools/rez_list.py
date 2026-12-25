"""List the contents of a REZ archive without extracting or modifying it.

Purpose: Read-only inspection of user-supplied REZ archives, used to verify
         our understanding of the container layout against real data.
Dependencies: Python 3 standard library only.
Author: AI (Claude)
"""
import collections
import mmap
import struct
import sys

HEADER_TEXT = 127  # length of the human-readable banner


def cstr(buf, pos, end):
    """Return (text, next position) for a NUL-terminated string."""
    stop = buf.find(b"\0", pos, end)
    if stop < 0:
        raise ValueError(f"unterminated string at {pos:#x}")
    return buf[pos:stop].decode("cp1252"), stop + 1


def walk(buf, pos, size, prefix="", depth=0):
    """Yield (path, extension, offset, size) for each file in a directory."""
    if depth > 32 or pos + size > len(buf):
        raise ValueError(f"bad directory block at {pos:#x}")
    end = pos + size
    while pos < end:
        kind, start, length, _time = struct.unpack_from("<4I", buf, pos)
        pos += 16
        if kind == 1:
            name, pos = cstr(buf, pos, end)
            if length:
                yield from walk(buf, start, length, f"{prefix}{name}/", depth + 1)
        elif kind == 0:
            _id, ext, keys = struct.unpack_from("<I4sI", buf, pos)
            pos += 12
            name, pos = cstr(buf, pos, end)
            _comment, pos = cstr(buf, pos, end)
            pos += keys * 4
            if start + length > len(buf):
                raise ValueError(f"{prefix}{name} points outside the archive")
            yield prefix + name, ext[::-1].strip(b"\0").decode("cp1252"), start, length
        else:
            raise ValueError(f"unknown entry type {kind} at {pos - 16:#x}")


def main():
    """Print a summary of every archive named on the command line."""
    for path in sys.argv[1:]:
        with open(path, "rb") as f, mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ) as buf:
            version, root, size = struct.unpack_from("<3I", buf, HEADER_TEXT)
            print(f"\n== {path}\nbytes={len(buf)} version={version} root={root:#x} rootsize={size}")
            files = list(walk(buf, root, size))
            count, total, magic = collections.Counter(), collections.Counter(), {}
            for _name, ext, start, length in files:
                count[ext] += 1
                total[ext] += length
                magic.setdefault(ext, collections.Counter())[buf[start:start + 4].hex()] += 1
            for ext, n in count.most_common():
                print(f"  {ext:5} {n:5} files {total[ext]:>11} bytes  first4={magic[ext].most_common(3)}")
            print("  dirs:", sorted({"/".join(p.split("/")[:2]) for p, *_ in files if "/" in p})[:60])
            print("  worlds:", [(p, n) for p, e, _s, n in files if e.upper() == "DAT"][:60])


if __name__ == "__main__":
    main()
