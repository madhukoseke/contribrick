#!/usr/bin/env python3
"""Bundle GitBreakout into one self-contained HTML file.

Inlines the pixel fonts (fonts/fonts.json, base64 WOFF), styles.css and every
js/*.js file (concatenated in filename order inside one 'use strict' IIFE).

    python3 build_font.py fonts   # only needed when the font bitmaps change
    python3 build.py              # -> GitBreakout.html
"""
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent


def main(out_name="GitBreakout.html"):
    fonts = json.loads((ROOT / "fonts" / "fonts.json").read_text())
    font_css = "\n".join(
        "@font-face{font-family:'%s';src:url(data:font/woff;base64,%s) format('woff');"
        "font-display:block;font-weight:normal;font-style:normal;}" % (family, fonts[key])
        for family, key in (("Contrib", "solid"), ("Contrib Dots", "dots"))
    )
    css = (ROOT / "styles.css").read_text()
    parts = []
    for path in sorted((ROOT / "js").glob("*.js")):
        parts.append("/* ---- %s ---- */\n%s" % (path.name, path.read_text()))
    js = "(function () {\n'use strict';\n%s\n})();" % "\n".join(parts)
    if "</script" in js.lower():
        sys.exit("error: a JS file contains '</script', which would break inlining")

    html = (ROOT / "index.template.html").read_text()
    for marker, value in (("/*FONTS*/", font_css), ("/*CSS*/", css), ("/*JS*/", js)):
        if marker not in html:
            sys.exit("error: template is missing " + marker)
        html = html.replace(marker, value, 1)

    out = ROOT / out_name
    out.write_text(html)
    print("wrote %s (%.1f KB, %d JS files)" % (out.name, out.stat().st_size / 1024, len(parts)))


if __name__ == "__main__":
    main(*sys.argv[1:])
