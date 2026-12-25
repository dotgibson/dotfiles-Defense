#!/usr/bin/env python3
# linux-desktop/polybar/fonts/gen-caps.py — regenerate dotgibson-caps.otf, the four glyphs that
# round off the left bar island (polybar/config.ini, "the left island's pieces").
#
#   a  left end fill     b  left end rim       (a draws with zero advance, b on top)
#   c  right end fill    d  right end rim
#
# One em is the bar's height: a half-circle of radius em/2, its rim RIM units thick
# (2 px of a 28 px bar). The flat side runs EXT units into the island so no seam shows.
# Needs python3-fonttools; the generated file is committed, so a box never runs this.
#   python3 linux-desktop/polybar/fonts/gen-caps.py linux-desktop/polybar/fonts/dotgibson-caps.otf
import sys
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.t2CharStringPen import T2CharStringPen

UPM, ASC, DESC = 1000, 800, 200
R, CY = 500, 300   # radius, and the vertical centre of the em box
RIM = 72           # 2/28 of the em, as POLYBAR_RIM is of POLYBAR_HEIGHT
EXT = 40
K = 0.5523         # cubic-Bezier quarter-circle constant


def arc(pen, cx, r, side, downward):
    s = side
    if downward:
        segs = [((cx + s * K * r, CY + r), (cx + s * r, CY + K * r), (cx + s * r, CY)),
                ((cx + s * r, CY - K * r), (cx + s * K * r, CY - r), (cx, CY - r))]
    else:
        segs = [((cx + s * K * r, CY - r), (cx + s * r, CY - K * r), (cx + s * r, CY)),
                ((cx + s * r, CY + K * r), (cx + s * K * r, CY + r), (cx, CY + r))]
    for a, b, c in segs:
        pen.curveTo(a, b, c)


def glyph(kind, side, adv):
    pen = T2CharStringPen(adv, None)
    cx = R if side < 0 else 0      # the flat side, where the island continues
    e = cx - side * EXT
    if kind == "fill":
        r = R - RIM + 12           # tuck under the rim: no hairline between them
        pen.moveTo((e, CY + r))
        pen.lineTo((cx, CY + r))
        arc(pen, cx, r, side, True)
        pen.lineTo((e, CY - r))
    else:
        ri = R - RIM
        pen.moveTo((e, CY + R))
        pen.lineTo((cx, CY + R))
        arc(pen, cx, R, side, True)
        pen.lineTo((e, CY - R))
        pen.lineTo((e, CY - ri))
        pen.lineTo((cx, CY - ri))
        arc(pen, cx, ri, side, False)
        pen.lineTo((e, CY + ri))
    pen.closePath()
    return pen.getCharString()


def main(out):
    names = [".notdef", "space", "a", "b", "c", "d"]
    adv = {".notdef": R, "space": R, "a": 0, "b": R, "c": 0, "d": R}
    fb = FontBuilder(UPM, isTTF=False)
    fb.setupGlyphOrder(names)
    fb.setupCharacterMap({0x20: "space", 0x61: "a", 0x62: "b", 0x63: "c", 0x64: "d"})
    blank = T2CharStringPen(R, None).getCharString()
    fb.setupCFF("dotgibsonCaps", {"FullName": "dotgibson caps"}, {
        ".notdef": blank, "space": T2CharStringPen(R, None).getCharString(),
        "a": glyph("fill", -1, 0), "b": glyph("rim", -1, R),
        "c": glyph("fill", +1, 0), "d": glyph("rim", +1, R)}, {})
    fb.setupHorizontalMetrics({n: (adv[n], 0) for n in names})
    fb.setupHorizontalHeader(ascent=ASC, descent=-DESC)
    fb.setupNameTable({"familyName": "dotgibson caps", "styleName": "Regular"})
    fb.setupOS2(sTypoAscender=ASC, sTypoDescender=-DESC, sTypoLineGap=0,
                usWinAscent=ASC, usWinDescent=DESC)
    fb.setupPost()
    fb.save(out)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "dotgibson-caps.otf")
