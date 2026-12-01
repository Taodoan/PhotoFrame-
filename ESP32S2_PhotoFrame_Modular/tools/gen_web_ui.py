#!/usr/bin/env python3
"""Generate gzip-compressed PROGMEM header include/web_ui.h from web_src/index.html."""
import gzip
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC_HTML = ROOT / "web_src" / "index.html"
OUT_HEADER = ROOT / "include" / "web_ui.h"


def main() -> None:
    raw = SRC_HTML.read_bytes()
    gz = gzip.compress(raw, compresslevel=9, mtime=0)

    lines = [
        "#pragma once",
        "#include <Arduino.h>",
        "#include <pgmspace.h>",
        "",
        "// Auto-generated from web_src/index.html via tools/gen_web_ui.py",
        f"// Raw HTML: {len(raw)} bytes -> Gzip: {len(gz)} bytes ({len(gz) * 100.0 / len(raw):.1f}%)",
        f"const size_t index_html_gz_len = {len(gz)};",
        "const uint8_t index_html_gz[] PROGMEM = {",
    ]

    row_size = 16
    for i in range(0, len(gz), row_size):
        chunk = gz[i : i + row_size]
        hex_str = ", ".join(f"0x{b:02x}" for b in chunk)
        comma = "," if (i + row_size) < len(gz) else ""
        lines.append(f"  {hex_str}{comma}")

    lines.append("};")
    lines.append("")
    OUT_HEADER.write_text("\n".join(lines), encoding="utf-8")
    print(f"Generated {OUT_HEADER}: {len(raw)} B -> {len(gz)} B")


if __name__ == "__main__":
    main()
