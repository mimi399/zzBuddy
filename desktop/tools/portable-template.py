"""Copy an unsigned Windows x64 Godot template with portable source diagnostics."""

import argparse
import os
from pathlib import Path
import re
import struct
import tempfile


def portable_template(data: bytes, source_root: Path) -> tuple[bytes, int]:
    # Godot's C++ __FILE__ strings may contain the absolute compiler input path.
    # Keep string/suffix offsets intact in case the linker shared their storage.
    root = str(source_root.resolve()).replace("\\", "/").rstrip("/")
    prefix = rb"[\\/]".join(re.escape(part.encode("utf-8")) for part in root.split("/"))
    matches = list(re.finditer(prefix + rb"(?=[\\/])", data, re.IGNORECASE))
    if not matches:
        return data, 0

    pe = struct.unpack_from("<I", data, 0x3C)[0]
    if data[:2] != b"MZ" or data[pe:pe + 4] != b"PE\0\0":
        raise ValueError("Expected a PE image")
    machine, sections = struct.unpack_from("<HH", data, pe + 4)
    opt = pe + 24
    if machine != 0x8664 or struct.unpack_from("<H", data, opt)[0] != 0x20B:
        raise ValueError("Expected Windows x64 PE32+")
    if any(data[opt + 64:opt + 68]) or any(data[opt + 144:opt + 152]):
        raise ValueError("Use a freshly built unsigned template with no PE checksum")

    section_table = opt + struct.unpack_from("<H", data, pe + 20)[0]
    bounds = []
    for i in range(sections):
        header = section_table + 40 * i
        name = data[header:header + 8].rstrip(b"\0")
        size, start = struct.unpack_from("<II", data, header + 16)
        flags = struct.unpack_from("<I", data, header + 36)[0]
        if name == b".rdata" and flags & 0x40000000 and not flags & 0xA0000000:
            bounds.append((start, start + size))
    if len(bounds) != 1:
        raise ValueError("Expected exactly one read-only .rdata section")
    start, end = bounds[0]
    result = bytearray(data)
    for match in matches:
        at, suffix = match.span()
        nul = data.find(b"\0", suffix, min(end, suffix + 1024))
        if not (start < at and suffix < end and data[at - 1] == 0 and nul != -1):
            raise ValueError("Source path outside a standalone diagnostic string")
        if not re.fullmatch(rb"[\\/][ -~]+\.(?:h|hpp|inc|inl|c|cc|cpp|cxx)", data[suffix:nul], re.I):
            raise ValueError("Unexpected source path suffix; inspect the template")
        # A relative ./ path is equivalent at every length; the old root is gone.
        width = suffix - at
        result[at:suffix] = (b"./" * ((width + 1) // 2))[:width]
    return bytes(result), len(matches)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--source-root", required=True, type=Path)
    args = parser.parse_args()
    data, count = portable_template(args.input.read_bytes(), args.source_root)
    with tempfile.NamedTemporaryFile(dir=args.output.parent, delete=False) as temporary:
        destination = Path(temporary.name)
    try:
        destination.write_bytes(data)
        os.replace(destination, args.output)
    finally:
        destination.unlink(missing_ok=True)
    print(f"Prepared template with {count} portable source diagnostics")


if __name__ == "__main__":
    main()
