#!/usr/bin/env python3
"""
Contribrick pixel font generator.

Builds two WOFF fonts from one 5x7 (+1 descender row) bitmap glyph set:
  * "Contrib"      - solid pixels, traced into clean outlines (UI / body text)
  * "Contrib Dots" - every pixel is a rounded square cell, spaced like the
                     GitHub contribution graph (display text)

Grid: 8 rows per glyph. Rows 0-6 sit above the baseline (cap height = 7),
row 7 is the descender. One pixel = 125 font units, so 1em = 8 pixels.
At CSS font sizes that are multiples of 8px, pixels land on whole CSS pixels.
"""
import base64
import json
import sys
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

P = 125            # font units per pixel
UPM = 8 * P        # 1000
ASC = 7 * P        # 875
DESC = -1 * P      # -125

# ---------------------------------------------------------------------------
# Glyphs. '#' = lit pixel. Up to 8 rows; missing rows are blank.
# ---------------------------------------------------------------------------
G = {}

def g(ch, *rows):
    G[ch] = list(rows)

# Uppercase -----------------------------------------------------------------
g('A', ".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#")
g('B', "####.", "#...#", "#...#", "####.", "#...#", "#...#", "####.")
g('C', ".###.", "#...#", "#....", "#....", "#....", "#...#", ".###.")
g('D', "####.", "#...#", "#...#", "#...#", "#...#", "#...#", "####.")
g('E', "#####", "#....", "#....", "####.", "#....", "#....", "#####")
g('F', "#####", "#....", "#....", "####.", "#....", "#....", "#....")
g('G', ".###.", "#...#", "#....", "#.###", "#...#", "#...#", ".####")
g('H', "#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#")
g('I', ".###.", "..#..", "..#..", "..#..", "..#..", "..#..", ".###.")
g('J', "..###", "...#.", "...#.", "...#.", "...#.", "#..#.", ".##..")
g('K', "#...#", "#..#.", "#.#..", "##...", "#.#..", "#..#.", "#...#")
g('L', "#....", "#....", "#....", "#....", "#....", "#....", "#####")
g('M', "#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#")
g('N', "#...#", "#...#", "##..#", "#.#.#", "#..##", "#...#", "#...#")
g('O', ".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###.")
g('P', "####.", "#...#", "#...#", "####.", "#....", "#....", "#....")
g('Q', ".###.", "#...#", "#...#", "#...#", "#.#.#", "#..#.", ".##.#")
g('R', "####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#")
g('S', ".####", "#....", "#....", ".###.", "....#", "....#", "####.")
g('T', "#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#..")
g('U', "#...#", "#...#", "#...#", "#...#", "#...#", "#...#", ".###.")
g('V', "#...#", "#...#", "#...#", "#...#", "#...#", ".#.#.", "..#..")
g('W', "#...#", "#...#", "#...#", "#.#.#", "#.#.#", "#.#.#", ".#.#.")
g('X', "#...#", "#...#", ".#.#.", "..#..", ".#.#.", "#...#", "#...#")
g('Y', "#...#", "#...#", "#...#", ".#.#.", "..#..", "..#..", "..#..")
g('Z', "#####", "....#", "...#.", "..#..", ".#...", "#....", "#####")

# Lowercase (x-height = 5 rows, one descender row) ----------------------------
g('a', ".....", ".....", ".###.", "....#", ".####", "#...#", ".####")
g('b', "#....", "#....", "####.", "#...#", "#...#", "#...#", "####.")
g('c', ".....", ".....", ".###.", "#....", "#....", "#....", ".###.")
g('d', "....#", "....#", ".####", "#...#", "#...#", "#...#", ".####")
g('e', ".....", ".....", ".###.", "#...#", "#####", "#....", ".###.")
g('f', "..##.", ".#...", "####.", ".#...", ".#...", ".#...", ".#...")
g('g', ".....", ".....", ".####", "#...#", "#...#", ".####", "....#", ".###.")
g('h', "#....", "#....", "####.", "#...#", "#...#", "#...#", "#...#")
g('i', "..#..", ".....", ".##..", "..#..", "..#..", "..#..", ".###.")
g('j', "...#.", ".....", "..##.", "...#.", "...#.", "...#.", "#..#.", ".##..")
g('k', "#....", "#....", "#..#.", "#.#..", "##...", "#.#..", "#..#.")
g('l', ".##..", "..#..", "..#..", "..#..", "..#..", "..#..", ".###.")
g('m', ".....", ".....", "##.#.", "#.#.#", "#.#.#", "#.#.#", "#.#.#")
g('n', ".....", ".....", "####.", "#...#", "#...#", "#...#", "#...#")
g('o', ".....", ".....", ".###.", "#...#", "#...#", "#...#", ".###.")
g('p', ".....", ".....", "####.", "#...#", "#...#", "####.", "#....", "#....")
g('q', ".....", ".....", ".####", "#...#", "#...#", ".####", "....#", "....#")
g('r', ".....", ".....", "#.##.", "##..#", "#....", "#....", "#....")
g('s', ".....", ".....", ".####", "#....", ".###.", "....#", "####.")
g('t', ".#...", ".#...", "####.", ".#...", ".#...", ".#..#", "..##.")
g('u', ".....", ".....", "#...#", "#...#", "#...#", "#..##", ".##.#")
g('v', ".....", ".....", "#...#", "#...#", "#...#", ".#.#.", "..#..")
g('w', ".....", ".....", "#...#", "#...#", "#.#.#", "#.#.#", ".#.#.")
g('x', ".....", ".....", "#...#", ".#.#.", "..#..", ".#.#.", "#...#")
g('y', ".....", ".....", "#...#", "#...#", "#...#", ".####", "....#", ".###.")
g('z', ".....", ".....", "#####", "...#.", "..#..", ".#...", "#####")

# Digits ----------------------------------------------------------------------
g('0', ".###.", "#...#", "#..##", "#.#.#", "##..#", "#...#", ".###.")
g('1', "..#..", ".##..", "..#..", "..#..", "..#..", "..#..", ".###.")
g('2', ".###.", "#...#", "....#", "...#.", "..#..", ".#...", "#####")
g('3', "#####", "...#.", "..#..", "...#.", "....#", "#...#", ".###.")
g('4', "...#.", "..##.", ".#.#.", "#..#.", "#####", "...#.", "...#.")
g('5', "#####", "#....", "####.", "....#", "....#", "#...#", ".###.")
g('6', "..##.", ".#...", "#....", "####.", "#...#", "#...#", ".###.")
g('7', "#####", "....#", "...#.", "..#..", ".#...", ".#...", ".#...")
g('8', ".###.", "#...#", "#...#", ".###.", "#...#", "#...#", ".###.")
g('9', ".###.", "#...#", "#...#", ".####", "....#", "...#.", ".##..")

# Punctuation -------------------------------------------------------------------
g(' ', "...", "...", "...", "...", "...", "...", "...")
g('.', ".", ".", ".", ".", ".", ".", "#")
g(',', "..", "..", "..", "..", "..", ".#", ".#", "#.")
g(':', ".", ".", "#", ".", ".", "#", ".")
g(';', "..", "..", ".#", "..", "..", ".#", ".#", "#.")
g('!', "#", "#", "#", "#", "#", ".", "#")
g('?', ".###.", "#...#", "....#", "...#.", "..#..", ".....", "..#..")
g("'", "#", "#", ".", ".", ".", ".", ".")
g('"', "#.#", "#.#", "...", "...", "...", "...", "...")
g('-', "....", "....", "....", "####", "....", "....", "....")
g('+', ".....", "..#..", "..#..", "#####", "..#..", "..#..", ".....")
g('=', "....", "....", "####", "....", "####", "....", "....")
g('/', "....#", "....#", "...#.", "..#..", ".#...", "#....", "#....")
g('\\', "#....", "#....", ".#...", "..#..", "...#.", "....#", "....#")
g('(', "..#", ".#.", "#..", "#..", "#..", ".#.", "..#")
g(')', "#..", ".#.", "..#", "..#", "..#", ".#.", "#..")
g('[', "###", "#..", "#..", "#..", "#..", "#..", "###")
g(']', "###", "..#", "..#", "..#", "..#", "..#", "###")
g('{', "..##", ".#..", ".#..", "#...", ".#..", ".#..", "..##")
g('}', "##..", "..#.", "..#.", "...#", "..#.", "..#.", "##..")
g('<', "...#", "..#.", ".#..", "#...", ".#..", "..#.", "...#")
g('>', "#...", ".#..", "..#.", "...#", "..#.", ".#..", "#...")
g('_', ".....", ".....", ".....", ".....", ".....", ".....", ".....", "#####")
g('#', ".#.#.", ".#.#.", "#####", ".#.#.", "#####", ".#.#.", ".#.#.")
g('%', "##..#", "##..#", "...#.", "..#..", ".#...", "#..##", "#..##")
g('&', ".##..", "#..#.", "#.#..", ".#...", "#.#.#", "#..#.", ".##.#")
g('*', ".....", "#.#.#", ".###.", "#####", ".###.", "#.#.#", ".....")
g('@', ".###.", "#...#", "#.###", "#.#.#", "#.###", "#....", ".###.")
g('$', "..#..", ".####", "#.#..", ".###.", "..#.#", "####.", "..#..")
g('^', "..#..", ".#.#.", "#...#", ".....", ".....", ".....", ".....")
g('`', "#.", ".#", "..", "..", "..", "..", "..")
g('|', "#", "#", "#", "#", "#", "#", "#", "#")
g('~', ".....", ".....", ".##.#", "#..#.", ".....", ".....", ".....")

# Typographic extras --------------------------------------------------------------
g('·', ".", ".", ".", "#", ".", ".", ".")                 # middle dot
g('–', "....", "....", "....", "####", "....", "....", "....")  # en dash
g('—', "......", "......", "......", "######", "......", "......", "......")  # em dash
g('×', ".....", "#...#", ".#.#.", "..#..", ".#.#.", "#...#", ".....")  # times
g('…', ".....", ".....", ".....", ".....", ".....", ".....", "#.#.#")  # ellipsis
g('•', "...", "...", ".#.", "###", ".#.", "...", "...")   # bullet
g('’', "#", "#", ".", ".", ".", ".", ".")                 # right single quote
g('‘', "#", "#", ".", ".", ".", ".", ".")
g('“', "#.#", "#.#", "...", "...", "...", "...", "...")
g('”', "#.#", "#.#", "...", "...", "...", "...", "...")

# Arrows & icons ----------------------------------------------------------------------
g('←', ".....", "..#..", ".#...", "#####", ".#...", "..#..", ".....")  # ←
g('→', ".....", "..#..", "...#.", "#####", "...#.", "..#..", ".....")  # →
g('↑', "..#..", ".###.", "#.#.#", "..#..", "..#..", "..#..", "..#..")  # ↑
g('↓', "..#..", "..#..", "..#..", "..#..", "#.#.#", ".###.", "..#..")  # ↓
g('▶', "#...", "##..", "###.", "####", "###.", "##..", "#...")   # ▶
g('◀', "...#", "..##", ".###", "####", ".###", "..##", "...#")   # ◀
g('▲', ".....", ".....", "..#..", ".###.", "#####", ".....", ".....")  # ▲
g('▼', ".....", ".....", "#####", ".###.", "..#..", ".....", ".....")  # ▼
g('■', ".....", "#####", "#####", "#####", "#####", "#####", ".....")  # ■
g('★', "...#...", "..###..", "#######", ".#####.", "..###..", ".##.##.", "##...##")  # ★
g('♥', ".##.##.", "#######", "#######", ".#####.", "..###..", "...#...", ".......")  # ♥
g('✓', ".......", "......#", ".....#.", "#...#..", ".#.#...", "..#....", ".......")  # ✓
# Private-use icons
g('\ue000', ".###.", "#...#", "#...#", "#####", "##.##", "##.##", "#####")  # lock
g('\ue001', ".....", ".###.", "#####", "#####", "#####", ".###.", ".....")  # ball
g('\ue002', "..#..", "..##.", ".####", "##.##", "#..##", "#...#", ".###.")  # flame
g('\ue003', ".......", ".......", ".......", ".#####.", "#######", ".......", ".......")  # paddle
g('\ue004', ".....", ".....", ".....", ".....", ".....", ".....", "#####")  # cursor bar

NOTDEF = ["#####", "#...#", "#...#", "#...#", "#...#", "#...#", "#####"]


def norm(rows):
    rows = list(rows) + [""] * (8 - len(rows))
    w = max(len(r) for r in rows) if rows else 0
    return [r.ljust(w, ".") for r in rows], w


def pixels_of(rows):
    out = set()
    for r, line in enumerate(rows):
        for x, c in enumerate(line):
            if c == "#":
                out.add((x, r))
    return out


# ---------------------------------------------------------------------------
# Outline tracing for the solid face: union of pixel squares -> clean contours
# ---------------------------------------------------------------------------
def trace(pix):
    cells = {(x, 6 - r) for (x, r) in pix}   # y-up, cell occupies [x,x+1]x[y,y+1]
    edges = {}

    def add(a, b):
        edges.setdefault(a, []).append(b)

    for (x, y) in cells:
        if (x - 1, y) not in cells:
            add((x, y), (x, y + 1))              # left side, upward
        if (x, y + 1) not in cells:
            add((x, y + 1), (x + 1, y + 1))      # top, rightward
        if (x + 1, y) not in cells:
            add((x + 1, y + 1), (x + 1, y))      # right side, downward
        if (x, y - 1) not in cells:
            add((x + 1, y), (x, y))              # bottom, leftward

    def pick(outs, d):
        if len(outs) == 1 or d is None:
            return outs[0]
        right = (d[1], -d[0])
        straight = d
        left = (-d[1], d[0])
        for want in (right, straight, left):
            for o in outs:
                if o == want:
                    return o
        return outs[0]

    loops = []
    while edges:
        start = None
        for k, v in edges.items():
            if len(v) == 1:
                start = k
                break
        if start is None:
            start = next(iter(edges))
        loop = [start]
        cur = start
        d = None
        guard = 0
        while True:
            guard += 1
            if guard > 10000:
                raise RuntimeError("trace runaway")
            outs = edges[cur]
            dirs = [(o[0] - cur[0], o[1] - cur[1]) for o in outs]
            dsel = pick(dirs, d)
            nxt = outs[dirs.index(dsel)]
            outs.remove(nxt)
            if not outs:
                del edges[cur]
            d = dsel
            cur = nxt
            if cur == start:
                break
            loop.append(cur)
        loops.append(simplify(loop))
    return loops


def simplify(loop):
    n = len(loop)
    out = []
    for i in range(n):
        a = loop[i - 1]
        b = loop[i]
        c = loop[(i + 1) % n]
        d1 = (b[0] - a[0], b[1] - a[1])
        d2 = (c[0] - b[0], c[1] - b[1])
        # keep b only if direction changes
        if d1[0] * d2[1] - d1[1] * d2[0] != 0:
            out.append(b)
    return out


def draw_solid(pen, pix):
    for loop in trace(pix):
        pts = [(x * P, y * P) for (x, y) in loop]
        pen.moveTo(pts[0])
        for p in pts[1:]:
            pen.lineTo(p)
        pen.closePath()


def draw_dots(pen, pix):
    inset = round(P * 0.115)          # gap between cells = 23% of pitch (GitHub-like)
    side = P - 2 * inset
    rr = round(side * 0.2)            # corner radius like GitHub cells
    for (x, r) in sorted(pix):
        y = 6 - r
        x0 = x * P + inset
        y0 = y * P + inset
        x1 = x0 + side
        y1 = y0 + side
        pen.moveTo((x0, y0 + rr))
        pen.lineTo((x0, y1 - rr))
        pen.qCurveTo((x0, y1), (x0 + rr, y1))
        pen.lineTo((x1 - rr, y1))
        pen.qCurveTo((x1, y1), (x1, y1 - rr))
        pen.lineTo((x1, y0 + rr))
        pen.qCurveTo((x1, y0), (x1 - rr, y0))
        pen.lineTo((x0 + rr, y0))
        pen.qCurveTo((x0, y0), (x0, y0 + rr))
        pen.closePath()


def build(family, dotted, out_path):
    chars = sorted(G.keys(), key=lambda c: ord(c))
    names = {c: "uni%04X" % ord(c) for c in chars}
    order = [".notdef"] + [names[c] for c in chars]

    fb = FontBuilder(UPM, isTTF=True)
    fb.setupGlyphOrder(order)
    cmap = {ord(c): names[c] for c in chars}
    # map NBSP to space
    cmap[0x00A0] = names[' ']
    fb.setupCharacterMap(cmap)

    glyphs = {}
    metrics = {}

    def make(rows):
        rows, w = norm(rows)
        pix = pixels_of(rows)
        pen = TTGlyphPen(None)
        if pix:
            (draw_dots if dotted else draw_solid)(pen, pix)
        glyph = pen.glyph()
        adv = (w + 1) * P
        if pix:
            minx = min(x for x, _ in pix) * P + (round(P * 0.115) if dotted else 0)
        else:
            minx = 0
        return glyph, adv, minx

    glyph, adv, lsb = make(NOTDEF)
    glyphs[".notdef"] = glyph
    metrics[".notdef"] = (adv, lsb)
    for c in chars:
        glyph, adv, lsb = make(G[c])
        glyphs[names[c]] = glyph
        metrics[names[c]] = (adv, lsb)

    fb.setupGlyf(glyphs)
    fb.setupHorizontalMetrics(metrics)
    fb.setupHorizontalHeader(ascent=ASC, descent=DESC, lineGap=0)
    fb.setupNameTable({
        "familyName": family,
        "styleName": "Regular",
        "uniqueFontIdentifier": family.replace(" ", "") + "-Regular",
        "fullName": family + " Regular",
        "psName": family.replace(" ", "") + "-Regular",
        "version": "Version 1.000",
    })
    fb.setupOS2(
        sTypoAscender=ASC, sTypoDescender=DESC, sTypoLineGap=0,
        usWinAscent=ASC, usWinDescent=-DESC,
        sxHeight=5 * P, sCapHeight=7 * P,
        usWeightClass=400, fsSelection=0x40 | 0x80, version=4,
        achVendID="GBKO",
    )
    fb.setupPost()
    fb.font.flavor = "woff"
    fb.save(out_path)
    return out_path


def export_ttf(woff_path, ttf_path):
    """iOS loads .ttf and .otf only, so unpack the same glyphs for the app."""
    from fontTools.ttLib import TTFont
    font = TTFont(woff_path)
    font.flavor = None
    font.save(ttf_path)


if __name__ == "__main__":
    out_dir = Path(sys.argv[1] if len(sys.argv) > 1 else ".")
    out_dir.mkdir(parents=True, exist_ok=True)
    solid = build("Contrib", False, out_dir / "contrib.woff")
    dots = build("Contrib Dots", True, out_dir / "contrib-dots.woff")
    data = {
        "solid": base64.b64encode(Path(solid).read_bytes()).decode(),
        "dots": base64.b64encode(Path(dots).read_bytes()).decode(),
    }
    (out_dir / "fonts.json").write_text(json.dumps(data))
    print("glyphs:", len(G), "solid bytes:", Path(solid).stat().st_size,
          "dots bytes:", Path(dots).stat().st_size)
    if len(sys.argv) > 2:  # python3 build_font.py fonts ios/App/Fonts
        ttf_dir = Path(sys.argv[2])
        ttf_dir.mkdir(parents=True, exist_ok=True)
        export_ttf(solid, ttf_dir / "Contrib.ttf")
        export_ttf(dots, ttf_dir / "ContribDots.ttf")
