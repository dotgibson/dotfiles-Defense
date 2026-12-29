#!/usr/bin/env python3
# linux-desktop/polybar/fonts/gen-caps.py — regenerate dotgibson-caps.otf: the four glyphs that
# round off the left bar island (polybar/config.ini, "the left island's pieces"), and the
# dotgibson mark that i3/display-setup can put in place of the distro's logo.
#
#   a  left end fill     b  left end rim       (a draws with zero advance, b on top)
#   c  right end fill    d  right end rim
#
# One em is the bar's height: a half-circle of radius em/2, its rim RIM units thick
# (2 px of a 28 px bar). The flat side runs EXT units into the island so no seam shows.
# The mark is dotfiles-web's public/logo.svg cut into pieces, because a glyph has one colour
# and the ring is a gradient. The spacer comes first and is what polybar paints the island's
# background behind; the pieces have zero advance and reach back over it, so they stack:
#
#   v    the spacer
#   e-l  the ring's top half, left to right     m-t  its bottom half, left to right
#   u    the tilde and the slash                w    the dot
#
# Needs python3-fonttools; the generated file is committed, so a box never runs this.
#   python3 linux-desktop/polybar/fonts/gen-caps.py linux-desktop/polybar/fonts/dotgibson-caps.otf
import math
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


# ── the mark, in logo.svg's own 64-unit coordinates ──────────────────────────
SCALE = 12.6                   # its ring is 55.5 units across: 700 of the em, 20 px of a 28 px bar
MARK_ADV = round(57 * SCALE)
TOP, BOTTOM, STROKES, SPACER, DOT = "efghijkl", "mnopqrst", "u", "v", "w"


def polygon(pen, pts):
    # one winding for every piece, so overlapping ones add up instead of cutting holes
    pts = [((x - 3.5) * SCALE - MARK_ADV, CY + (32 - y) * SCALE) for x, y in pts]
    if sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(pts, pts[1:] + pts[:1])) < 0:
        pts.reverse()
    pen.moveTo(pts[0])
    for q in pts[1:]:
        pen.lineTo(q)
    pen.closePath()


def circle(cx, cy, r, n=32):
    return [(cx + r * math.cos(2 * math.pi * i / n), cy + r * math.sin(2 * math.pi * i / n)) for i in range(n)]


def stroke(pen, pts, width):
    # a round-capped line through pts
    h, left, right = width / 2, [], []
    for i, (x, y) in enumerate(pts):
        (ax, ay), (bx, by) = pts[max(i - 1, 0)], pts[min(i + 1, len(pts) - 1)]
        d = math.hypot(bx - ax, by - ay)
        nx, ny = -(by - ay) / d * h, (bx - ax) / d * h
        left.append((x + nx, y + ny))
        right.append((x - nx, y - ny))
    polygon(pen, left + right[::-1])
    polygon(pen, circle(*pts[0], h))
    polygon(pen, circle(*pts[-1], h))


def bezier(p0, p1, p2, p3, n=12):
    return [tuple((1 - t) ** 3 * a + 3 * (1 - t) ** 2 * t * b + 3 * (1 - t) * t * t * c + t ** 3 * d
                  for a, b, c, d in zip(p0, p1, p2, p3)) for t in (i / n for i in range(n + 1))]


def mark():
    out = {}
    for half, sign in ((TOP, -1), (BOTTOM, 1)):
        for i, name in enumerate(half):
            # a sliver of overlap, so no seam shows between neighbours
            a0, a1 = (math.pi * (1 - (i + k) / len(half)) for k in (-0.04, 1.04))
            arc_pts = [a0 + (a1 - a0) * j / 8 for j in range(9)]
            pen = T2CharStringPen(0, None)
            polygon(pen, [(32 + 27.75 * math.cos(a), 32 + sign * 27.75 * math.sin(a)) for a in arc_pts]
                    + [(32 + 22.25 * math.cos(a), 32 + sign * 22.25 * math.sin(a)) for a in arc_pts[::-1]])
            out[name] = pen.getCharString()
    pen = T2CharStringPen(0, None)
    stroke(pen, bezier((15.5, 30.5), (17.5, 27.5), (20.5, 27.5), (22.5, 30.5))
           + bezier((22.5, 30.5), (24.5, 33.5), (27.5, 33.5), (29.5, 30.5))[1:], 3.4)
    stroke(pen, [(28, 42), (40, 22)], 6)
    out[STROKES] = pen.getCharString()
    out[SPACER] = T2CharStringPen(MARK_ADV, None).getCharString()
    pen = T2CharStringPen(0, None)
    polygon(pen, circle(43, 40, 3.1))
    out[DOT] = pen.getCharString()
    return out


def main(out):
    pieces = mark()
    names = [".notdef", "space", "a", "b", "c", "d", *pieces]
    adv = {".notdef": R, "space": R, "a": 0, "b": R, "c": 0, "d": R,
           **{n: MARK_ADV if n == SPACER else 0 for n in pieces}}
    fb = FontBuilder(UPM, isTTF=False)
    fb.setupGlyphOrder(names)
    fb.setupCharacterMap({0x20: "space", **{ord(n): n for n in names[2:]}})
    blank = T2CharStringPen(R, None).getCharString()
    fb.setupCFF("dotgibsonCaps", {"FullName": "dotgibson caps"}, {
        ".notdef": blank, "space": T2CharStringPen(R, None).getCharString(),
        "a": glyph("fill", -1, 0), "b": glyph("rim", -1, R),
        "c": glyph("fill", +1, 0), "d": glyph("rim", +1, R), **pieces}, {})
    fb.setupHorizontalMetrics({n: (adv[n], 0) for n in names})
    fb.setupHorizontalHeader(ascent=ASC, descent=-DESC)
    fb.setupNameTable({"familyName": "dotgibson caps", "styleName": "Regular"})
    fb.setupOS2(sTypoAscender=ASC, sTypoDescender=-DESC, sTypoLineGap=0,
                usWinAscent=ASC, usWinDescent=DESC)
    fb.setupPost()
    fb.save(out)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "dotgibson-caps.otf")
