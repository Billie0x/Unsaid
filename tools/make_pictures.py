#!/usr/bin/env python3
"""Draws the moving pictures in the README: docs/hero.svg, docs/animations.svg and docs/themes.svg."""
import math
import pathlib
import random

DOCS = pathlib.Path(__file__).resolve().parent.parent / "docs"
FONT = "font-family=\"-apple-system,BlinkMacSystemFont,'Segoe UI',Helvetica,Arial,sans-serif\""
RED = "#ff453a"
KEY = "M0 -11 L12 -11 M-15 0 L-6 -11 L14 -11 Q17 -11 17 -8 L17 8 Q17 11 14 11 L-6 11 Z M0 -5 L9 5 M9 -5 L0 5"
rnd = random.Random(7)


def num(v):
    return f"{v:.2f}".rstrip("0").rstrip(".") if isinstance(v, float) else str(v)


def anim(attr, frames, dur, kind=None, jump=False):
    """frames: (second, value) pairs. The first and last values are held to the ends of the loop."""
    frames = sorted(frames, key=lambda f: f[0])
    if frames[0][0] > 0:
        frames = [(0, frames[0][1])] + frames
    if frames[-1][0] < dur:
        frames = frames + [(dur, frames[-1][1])]
    show = lambda v: " ".join(num(float(x)) for x in v) if isinstance(v, tuple) else num(v)
    tag = f'animateTransform attributeName="transform" type="{kind}"' if kind else f'animate attributeName="{attr}"'
    return (f'<{tag} values="{";".join(show(v) for _, v in frames)}" keyTimes="{";".join(f"{t / dur:.4f}" for t, _ in frames)}" '
            f'dur="{dur}s" repeatCount="indefinite"{" calcMode=" + chr(34) + "discrete" + chr(34) if jump else ""}/>')


def svg(w, h, label, defs, body):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" role="img" aria-label="{label}">\n'
            f"<defs>{defs}</defs>\n{body}\n</svg>\n")


def key_icon(x, y, scale=1.0, color="#fff"):
    path = KEY.split(" M", 1)[1]
    return (f'<path transform="translate({num(x)} {num(y)}) scale({scale})" d="M{path}" fill="none" stroke="{color}" '
            f'stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/>')


# ---------------------------------------------------------------- hero

def hero():
    T = 9.0
    WIDE = {"m": .85, "w": .75, "W": .96, " ": .28, "i": .24, "'": .22, "t": .33, "r": .36, "z": .5, "k": .52, "y": .51, "g": .57, "s": .52}
    size, left = 41, 656
    drag, let_go, back = 1.2, 3.5, 6.3
    out = []

    def letters(line, y):
        x, spots = left, []
        for c in line:
            w = WIDE.get(c, .57) * size
            spots.append((c, x, w, y))
            x += w
        return spots

    first, second = letters("Wow that's an", 112), letters("amazing keyboard", 166)
    for c, x, w, y in first:
        if c != " ":
            out.append(f'<text x="{num(x + w / 2)}" y="{y}" text-anchor="middle" fill="#fff">{c}</text>')

    # The words that go: marked from the end, blown away, and back again.
    count = len(second)
    for i, (c, x, w, y) in enumerate(second):
        mark = drag + 0.15 + (count - 1 - i) / count * 1.7
        out.append(f'<rect x="{num(x)}" y="{y - 38}" width="{num(w + .6)}" height="50" fill="{RED}" opacity="0">'
                   + anim("opacity", [(mark, 0), (mark + .06, .55), (let_go, .55), (let_go + .08, 0), (back, 0), (back + .12, .6), (back + .8, 0)], T) + "</rect>")
        if c == " ":
            continue
        out.append(f'<text x="{num(x + w / 2)}" y="{y}" text-anchor="middle" fill="#fff">{c}'
                   + anim("opacity", [(let_go, 1), (let_go + .1, 0), (back, 0), (back + .12, 1)], T) + "</text>")
        for _ in range(9):
            bx, by = x + rnd.uniform(0, w), y - rnd.uniform(0, 28)
            s, end = rnd.uniform(3, 6.5), let_go + rnd.uniform(.7, 1.5)
            dx, dy = rnd.uniform(20, 120), rnd.uniform(-60, 50)
            color = rnd.choice([RED, "#ff8a80", "#fff", "#ffd2cd"])
            out.append(f'<rect x="{num(bx)}" y="{num(by)}" width="{num(s)}" height="{num(s)}" rx="1" fill="{color}" opacity="0">'
                       + anim("opacity", [(let_go, 0), (let_go + .04, 1), (end - .3, .9), (end, 0)], T)
                       + anim("", [(let_go, (0, 0)), (let_go + (end - let_go) * .45, (dx * .62, dy * .8 - 14)), (end, (dx, dy))], T, "translate") + "</rect>")
    end_x = second[-1][1] + second[-1][2] + 3
    out.append(f'<rect x="{num(end_x)}" y="130" width="3" height="44" rx="1.5" fill="#fff">'
               + anim("x", [(let_go, num(end_x)), (let_go + .1, num(left)), (back, num(left)), (back + .12, num(end_x))], T) + "</rect>")

    # The keyboard. Its third row turns into the ruler.
    keys = []
    def key(x, y, w, label="", dim=False):
        text = f'<text x="{num(x + w / 2)}" y="{y + 33}" text-anchor="middle" font-size="24" font-weight="400" fill="#fff">{label}</text>' if label else ""
        return f'<rect x="{num(x)}" y="{y}" width="{num(w)}" height="48" rx="8" fill="#fff" fill-opacity="{.1 if dim else .2}"/>' + text
    for i, c in enumerate("QWERTYUIOP"):
        keys.append(key(638 + i * 50.6, 218, 44.6, c))
    for i, c in enumerate("ASDFGHJKL"):
        keys.append(key(663 + i * 50.6, 276, 44.6, c))
    row = "".join(key(714 + i * 50.6, 334, 44.6, c) for i, c in enumerate("ZXCVBNM")) + key(638, 334, 62, "", True)
    keys.append(f"<g>{row}" + anim("opacity", [(drag, 1), (drag + .2, 0), (let_go, 0), (let_go + .45, 1)], T) + "</g>")
    keys += [key(638, 392, 120, "", True), key(764, 392, 254), key(1024, 392, 120, "", True)]
    ticks = "".join(f"M{x} {352 if i % 5 == 0 else 355}V{364 if i % 5 == 0 else 361}" for i, x in enumerate(range(1064, 650, -13)))
    home, far = 1082, 700
    keys.append(f'<g opacity="0"><rect x="638" y="334" width="506" height="48" rx="10" fill="#2a1216"/>'
                f'<path d="{ticks}" stroke="#fff" stroke-opacity=".45" stroke-width="2" stroke-linecap="round"/>'
                f'<g clip-path="url(#row)"><rect x="{home}" y="334" width="520" height="48" fill="{RED}" fill-opacity=".38">'
                + anim("x", [(drag, home + 20), (drag + 2, far + 20), (let_go, far + 20), (let_go + .4, home + 20)], T) + "</rect></g>"
                + anim("opacity", [(drag, 0), (drag + .15, 1), (let_go + .3, 1), (let_go + .5, 0)], T) + "</g>")
    keys.append(f'<g><rect x="{home}" y="334" width="62" height="48" rx="10" fill="{RED}"/>{key_icon(home + 30, 358)}'
                + anim("", [(drag, (0, 0)), (drag + 2, (far - home, 0)), (let_go, (far - home, 0)), (let_go + .4, (12, 0)), (let_go + .55, (0, 0))], T, "translate") + "</g>")
    # A finger: drags, lets go, later swipes up.
    finger = [(.7, (1113, 372)), (drag, (1113, 362)), (drag + 2, (far + 31, 362)), (let_go, (far + 31, 362)), (let_go + .3, (far + 31, 382)),
              (4.4, (1113, 382)), (5.6, (1113, 366)), (back - .1, (1113, 286))]
    keys.append('<circle r="25" fill="#fff" fill-opacity=".32" stroke="#fff" stroke-opacity=".75" stroke-width="2.5" opacity="0">'
                + anim("opacity", [(.7, 0), (drag - .1, 1), (let_go, 1), (let_go + .3, 0), (5.3, 0), (5.6, 1), (back - .1, 1), (back + .2, 0)], T)
                + anim("", finger, T, "translate") + "</circle>")

    says = []
    for start, end, text in ((.7, let_go - .05, "Drag left from backspace…"), (let_go + .05, 5.2, "…let go, and it’s dust."), (5.4, 8.7, "Changed your mind? Swipe up.")):
        says.append(f'<text x="74" y="322" opacity="0">{text}' + anim("opacity", [(start, 0), (start + .25, 1), (end - .25, 1), (end, 0)], T) + "</text>")

    defs = ('<linearGradient id="bg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#f2483f"/><stop offset=".5" stop-color="#8c1424"/><stop offset="1" stop-color="#14040a"/></linearGradient>'
            '<linearGradient id="glass" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#1c0a0e" stop-opacity=".72"/><stop offset="1" stop-color="#0c0406" stop-opacity=".9"/></linearGradient>'
            '<clipPath id="all"><rect width="1200" height="440" rx="28"/></clipPath><clipPath id="row"><rect x="638" y="334" width="506" height="48" rx="10"/></clipPath>')
    body = (f'<g clip-path="url(#all)" {FONT}><rect width="1200" height="440" fill="url(#bg)"/>'
            '<circle cx="180" cy="-60" r="300" fill="#fff" opacity=".06"/><circle cx="520" cy="470" r="220" fill="#ff7a6e" opacity=".08"/>'
            '<text x="68" y="212" font-size="100" font-weight="800" fill="#fff" letter-spacing="-3">Unsaid</text>'
            '<text x="74" y="264" font-size="28" fill="#fff" opacity=".85">Slide to take it back.</text>'
            f'<g font-size="21" font-weight="600" fill="#fff">{"".join(says)}</g>'
            '<rect x="622" y="34" width="538" height="620" rx="56" fill="url(#glass)" stroke="#fff" stroke-opacity=".18" stroke-width="2"/>'
            f'<g font-size="{size}" font-weight="600">{"".join(out)}</g>{"".join(keys)}</g>')
    return svg(1200, 440, "Unsaid: the backspace key slides left, words are marked and turn to dust, and a swipe up brings them back", defs, body)


# ---------------------------------------------------------------- the ten animations

T2, GO, BACK = 4.0, 1.0, 3.3
TILE, HIGH = 224, 158
WORD_W, WORD_X, WORD_Y = 132, 46, 48  # the word's box inside a tile
WORD_H = 46


def word(extra=""):
    return f'<g><use href="#w"/>{extra}</g>'


def gone(hide=.02):
    return anim("opacity", [(GO, 1), (GO + hide, 0), (BACK, 0), (BACK + .3, 1)], T2)


def piece(clip, x, y, w, h, moves):
    """One cut-out part of the word. moves: kind -> frames, applied around the middle of the part."""
    cx, cy = x + w / 2, y + h / 2
    inside = f'<g transform="translate({num(-cx)} {num(-cy)})"><use href="#w" clip-path="url(#{clip})"/></g>'
    for kind in ("scale", "rotate"):
        if kind in moves:
            inside = f"<g>{inside}{anim('', moves[kind], T2, kind)}</g>"
    shift = [(t, (cx + dx, cy + dy)) for t, (dx, dy) in moves.get("translate", [(0, (0, 0))])]
    fade = moves["opacity"]
    return (f'<g opacity="0">{inside}{anim("", shift, T2, "translate", moves.get("jump", False))}'
            f'{anim("opacity", fade, T2, None, moves.get("jump", False))}</g>')


def grid(name, across, down, defs, move):
    w, h, out = WORD_W / across, WORD_H / down, []
    for i in range(across):
        for j in range(down):
            x, y = WORD_X + i * w, WORD_Y + j * h
            defs.append(f'<clipPath id="{name}{i}_{j}"><rect x="{num(x)}" y="{num(y)}" width="{num(w + .3)}" height="{num(h + .3)}"/></clipPath>')
            out.append(piece(f"{name}{i}_{j}", x, y, w, h, move(i, j, x + w / 2, y + h / 2)))
    return word(gone()) + "".join(out)


def bits(count, colors, path, size=(2.5, 5), round_=False, life=(.7, 1.3)):
    out = []
    for _ in range(count):
        x, y = WORD_X + rnd.uniform(2, WORD_W - 2), WORD_Y + rnd.uniform(12, 40)
        s, end = rnd.uniform(*size), GO + rnd.uniform(*life)
        mid, far = path()
        out.append(f'<rect x="{num(x)}" y="{num(y)}" width="{num(s)}" height="{num(s)}" rx="{num(s / 2 if round_ else .8)}" fill="{rnd.choice(colors)}" opacity="0">'
                   + anim("opacity", [(GO, 0), (GO + .04, 1), (end - .3, .9), (end, 0)], T2)
                   + anim("", [(GO, (0, 0)), (GO + (end - GO) * .45, mid), (end, far)], T2, "translate") + "</rect>")
    return "".join(out)


def fades(end, start=GO):
    return [(start - .001, 0), (start, 1), (end - .15, 1), (end, 0)]


def animations():
    defs = [f'<text id="w" x="{WORD_X + WORD_W / 2}" y="{WORD_Y + 36}" text-anchor="middle" font-size="42" font-weight="800" fill="#fff" textLength="{WORD_W - 6}" lengthAdjust="spacingAndGlyphs">words</text>',
            '<linearGradient id="t" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#34141a"/><stop offset="1" stop-color="#190a0e"/></linearGradient>']
    cx, cy = WORD_X + WORD_W / 2, WORD_Y + WORD_H / 2

    def vacuum(i, j, x, y):
        s = GO + (11 - i) * .04
        dx, dy = 196 - x, 118 - y
        return {"translate": [(s, (0, 0)), (s + .25, (dx * .35, dy * .1 - 14)), (s + .5, (dx, dy))], "scale": [(s, 1), (s + .5, .08)], "opacity": fades(s + .55)
                if s <= GO else [(GO - .001, 0), (GO, 1), (s + .4, 1), (s + .55, 0)]}

    def shatter(i, j, x, y):
        dx, e = rnd.uniform(-36, 36), GO + rnd.uniform(.8, 1.2)
        return {"translate": [(GO, (0, 0)), (GO + .22, (dx * .4, rnd.uniform(-16, -4))), (e, (dx, rnd.uniform(60, 95)))], "rotate": [(GO, 0), (e, rnd.uniform(-160, 160))], "opacity": fades(e)}

    def hole(i, j, x, y):
        dx, dy = cx - x, cy - y
        s = GO + .25 + math.hypot(dx, dy) / 260
        return {"translate": [(s, (0, 0)), (s + .3, (dx * .5 - dy * .9, dy * .5 + dx * .45)), (s + .6, (dx, dy))], "rotate": [(s, 0), (s + .6, 240)], "scale": [(s, 1), (s + .6, .05)],
                "opacity": [(GO - .001, 0), (GO, 1), (s + .5, 1), (s + .6, 0)]}

    def glitch(i, j, x, y):
        steps = [(GO + k * .09, (rnd.choice([0, 1, 1]) * rnd.uniform(-22, 22), 0)) for k in range(10)]
        on = [(0, 0)] + [(GO + k * .09, 1 if k < 5 else rnd.randint(0, 1)) for k in range(10)] + [(GO + .9, 0)]
        return {"translate": [(0, (0, 0))] + steps, "opacity": on, "jump": True}

    def melt(i, j, x, y):
        s, e, d = GO + rnd.uniform(0, .25), GO + rnd.uniform(1.1, 1.5), rnd.uniform(20, 62)
        return {"translate": [(s, (0, 0)), (s + .4, (0, d * .25)), (e, (0, d))], "scale": [(s, (1, 1)), (e, (.55, rnd.uniform(1.6, 2.6)))], "opacity": [(GO - .001, 0), (GO, 1), (e - .4, 1), (e, 0)]}

    def dust():
        dx, dy = rnd.uniform(14, 62), rnd.uniform(-28, 34)
        return (dx * .6, dy * .7 - 10), (dx, dy)

    def ember():
        dx, up = rnd.uniform(-18, 18), rnd.uniform(24, 62)
        return (dx * -.6, -up * .5), (dx, -up)

    def party():
        side = rnd.uniform(-58, 58)
        return (side * .6, -rnd.uniform(24, 58)), (side, rnd.uniform(24, 66))

    def splash():
        a, far = rnd.uniform(0, 2 * math.pi), rnd.uniform(14, 44)
        return (math.cos(a) * far * .7, math.sin(a) * far * .5), (math.cos(a) * far, math.sin(a) * far * .8 + 6)

    ring = (f'<g opacity="0"><circle cx="{cx}" cy="{cy}" r="17" fill="{RED}" opacity=".25"/><circle cx="{cx}" cy="{cy}" r="13" fill="#000" stroke="{RED}" stroke-width="2.5"/>'
            + anim("opacity", [(GO, 0), (GO + .2, 1), (GO + 1.2, 1), (GO + 1.35, 0)], T2) + "</g>")
    tears = "".join(f'<rect x="{num(WORD_X + rnd.uniform(-8, 80))}" y="{num(WORD_Y + rnd.uniform(4, 42))}" width="{num(rnd.uniform(18, 60))}" height="3" fill="{c}" opacity="0">'
                    + anim("opacity", [(0, 0)] + [(GO + k * .09, rnd.randint(0, 1)) for k in range(10)] + [(GO + .9, 0)], T2, None, True) + "</rect>" for c in ["#0ff", "#f0f", "#fff"] * 3)
    blots = "".join(f'<g transform="translate({num(WORD_X + 10 + k * 14)} {num(cy + rnd.uniform(-7, 7))})"><circle r="{num(rnd.uniform(11, 18))}" fill="{RED}" opacity="0">'
                    + anim("opacity", [(GO + k % 3 * .04, 0), (GO + .05 + k % 3 * .04, 1), (GO + .9, 1), (GO + 1.4, 0)], T2)
                    + anim("", [(GO, .1), (GO + .25, 1.12), (GO + .4, 1), (GO + 1.4, 1.1)], T2, "scale") + "</circle></g>" for k in range(9))
    blocks = ""
    for i in range(15):
        for j in range(4):
            e, shade = GO + rnd.uniform(.6, 1.3), rnd.choice([.95, .7, .45, .2, .1])
            blocks += (f'<rect x="{num(WORD_X + 3 + i * 8.4)}" y="{num(WORD_Y + 8 + j * 8.4)}" width="8.4" height="8.4" fill="#fff" opacity="0">'
                       + anim("opacity", [(GO, 0), (GO + .02, shade), (e, shade), (e + .3, 0)], T2)
                       + anim("", [(e - .15, (0, 0)), (e, (0, 8)), (e + .15, (0, 25)), (e + .3, (0, 42))], T2, "translate", True) + "</rect>")

    burnt = f'<g><use href="#w"/>{anim("opacity", [(GO, 1), (GO + .5, 0), (BACK, 0), (BACK + .3, 1)], T2)}</g>'
    corner = f'<rect x="176" y="104" width="38" height="28" rx="7" fill="{RED}"/>' + key_icon(194, 118, .62)
    tiles = [
        ("Dust", word(gone(.1)) + bits(70, [RED, "#ff8a80", "#fff"], dust)),
        ("Vacuum", grid("v", 12, 1, defs, vacuum) + corner),
        ("Shatter", grid("s", 8, 3, defs, shatter)),
        ("Burn", burnt + bits(70, ["#ff9f0a", "#ffd60a", "#ff453a", "#ff9f0a"], ember, round_=True, life=(.6, 1.5))),
        ("Confetti", word(gone(.1)) + bits(46, ["#ff453a", "#0a84ff", "#30d158", "#ffd60a", "#ff375f", "#bf5af2"], party, size=(4, 7), life=(.9, 1.5))),
        ("Black Hole", ring + grid("h", 9, 2, defs, hole)),
        ("Glitch", grid("g", 1, 6, defs, glitch) + tears),
        ("Melt", grid("m", 16, 1, defs, melt)),
        ("Ink", word(gone(.25)) + blots + bits(26, [RED], splash, size=(3, 6), round_=True, life=(.6, 1.1))),
        ("Pixelate", word(gone()) + blocks),
    ]
    body = ""
    for n, (name, art) in enumerate(tiles):
        x, y = 8 + n % 5 * (TILE + 16), 8 + n // 5 * (HIGH + 16)
        body += (f'<g transform="translate({x} {y})"><g clip-path="url(#tile)"><rect width="{TILE}" height="{HIGH}" fill="url(#t)"/>{art}</g>'
                 f'<rect x=".75" y=".75" width="{TILE - 1.5}" height="{HIGH - 1.5}" rx="21.5" fill="none" stroke="#fff" stroke-opacity=".12" stroke-width="1.5"/>'
                 f'<text x="18" y="{HIGH - 16}" font-size="16" font-weight="600" fill="#ffb3ad">{name}</text></g>\n')
    defs.append(f'<clipPath id="tile"><rect width="{TILE}" height="{HIGH}" rx="22"/></clipPath>')
    return svg(1200, 2 * HIGH + 32, "The ten animations: " + ", ".join(t[0] for t in tiles), "".join(defs), f"<g {FONT}>{body}</g>")


# ---------------------------------------------------------------- the ruler themes

RULERS = "Classic Glass Neon Minimal Wave Dots Rainbow Candy Tape Wood Katana Pixel Galaxy Lava Ice Piano Circuit Bamboo Sunset Film".split()


def ruler_marks(name, left, wide, top, tall, filled):
    """The marks of one ruler as (path, solid, stroke width). They match RulerView.m."""
    mid, right = top + tall / 2, left + wide
    if name == "Minimal":
        return f"M{left + 24} {mid}H{right - 24}", False, 4
    if name == "Wave":
        half = lambda i: 3 + 17 * abs(math.sin(i * .62) * math.cos(i * .23))
        return "".join(f"M{x} {num(mid - half(i))}V{num(mid + half(i))}" for i, x in enumerate(range(right - 18, left + 12, -8))), False, 3.5
    if name == "Dots":
        dot = lambda x, r: f"M{x - r} {mid}a{r} {r} 0 1 0 {2 * r} 0a{r} {r} 0 1 0 {-2 * r} 0z"
        return "".join(dot(x, 4.5 if i % 5 == 0 else 2.5) for i, x in enumerate(range(right - 24, left + 14, -15))), True, 0
    if name == "Pixel":
        return "".join(f"M{x} {mid - 5}h10v10h-10z" for x in range(right - 24, left + 10, -16)), True, 0
    if name == "Candy" and filled:
        return "".join(f"M{x} {top + tall}h15l{num(tall * .6)} {-tall}h-15z" for x in range(left - tall, right, 30)), True, 0
    if name == "Katana":
        y = top + tall * .68
        return f"M{left} {num(y)}" + "".join(f"c12 {-9 if i % 3 else -14} 23 9 34 0" for i in range(wide // 34 + 1)), False, 2
    k, spots = 1.25, lambda first, step, stop: enumerate(range(right - first, left - stop, -step))  # k: picture size against the real ruler
    if name == "Galaxy":
        d = ""
        for i, x in spots(20, 11, -10):
            y, s = mid + math.sin(i * 2.4) * (mid - top - 10), (6.2 if i % 4 == 0 else 1.2 if i % 2 else 2)
            d += (f"M{x} {num(y - s)}Q{x} {num(y)} {num(x + s)} {num(y)}Q{x} {num(y)} {x} {num(y + s)}Q{x} {num(y)} {num(x - s)} {num(y)}Q{x} {num(y)} {x} {num(y - s)}z"
                  if i % 4 == 0 else f"M{num(x - s)} {num(y)}a{s} {s} 0 1 0 {2 * s} 0a{s} {s} 0 1 0 {-2 * s} 0z")
        return d, True, 0
    if name == "Lava":
        d = ""
        for i, x in spots(8, 33, 12):
            lean = 9 if i % 2 else -7.5
            d += (f"M{x} {top}L{num(x + lean)} {num(top + tall * .3)}L{num(x - lean * .6)} {num(top + tall * .62)}L{num(x + lean * .7)} {top + tall}"
                  f"M{num(x + lean)} {num(top + tall * .3)}L{num(x + lean + 14)} {num(top + tall * (.45 if i % 2 else .2))}")
        return d, False, 2
    if name == "Ice":
        return "".join(f"M{x - 5.6} {top}h11.2L{x} {num(top + tall * (.62 if i % 5 == 0 else .26 if i % 2 else .4))}z" for i, x in spots(12, 14, -5)), True, 0
    if name == "Piano":
        return "".join(f"M{x - .6} {top}h1.2v{tall}h-1.2z" + ("" if i % 7 in (2, 6) else f"M{x - 5.6} {top}h11.2v{num(tall * .6)}h-11.2z") for i, x in spots(0, 19, 0)), True, 0
    if name == "Circuit":
        d = ""
        for i, x in spots(18, 48, 25):
            a = top + tall * (.25 if i % 2 else .75)
            b = 2 * mid - a
            d += f"M{x} {num(a)}h-15L{num(x - 15 - tall * .5)} {num(b)}H{x - 58}M{x} {num(a)}a3.8 3.8 0 1 0 7.6 0a3.8 3.8 0 1 0 -7.6 0"
        return d, False, 2
    if name == "Bamboo":
        return "".join(f"M{num(x + s * k)} {top}Q{num(x + s * 2.5 * k)} {mid} {num(x + s * k)} {top + tall}" for _, x in spots(32, 55, 0) for s in (-2, 2)), False, 2
    if name == "Sunset" and not filled:
        return "".join(f"M{left} {num(top + tall * (.3 + band * .12))}h{wide}v{num(band * 1.1)}h{-wide}z" for band in range(1, 6)), True, 0
    if name == "Film":
        return "".join(f"M{num(x - 4.4)} {y}h8.8v6.2h-8.8z" for _, x in spots(15, 15, 0) for y in (top + 5, top + tall - 11.2)), True, 0
    if name in ("Tape", "Wood"):
        return "".join(f"M{x} {top}v{num(tall * (.4 if i % 5 == 0 else .2))}" for i, x in enumerate(range(right - 24, left + 14, -11))), False, 2
    return "".join(f"M{x} {mid - (9 if i % 5 == 0 else 5)}V{mid + (9 if i % 5 == 0 else 5)}" for i, x in enumerate(range(right - 24, left + 16, -15))), False, 2


def themes():
    T, w, h = 5.0, 592, 122
    left, wide, top, tall = 30, 532, 20, 54
    # track, its marks, fill, marks on the fill
    looks = {"Classic": ("#3f3f44", "#fff6", RED + "42", RED), "Glass": ("#ffffff2e", "#fff6", RED + "66", RED),
             "Neon": ("#0a0814", RED + "73", RED + "42", RED), "Minimal": ("#3f3f44", "#fff5", "none", RED),
             "Wave": ("#15151b", "#ffffff4d", RED + "24", RED), "Dots": ("#3f3f44", "#fff6", RED + "42", RED),
             "Rainbow": ("#3f3f44", "#fff6", "url(#rainbow)", "#ffffffd9"), "Candy": ("#3f3f44", "#fff6", RED, "#ffffff61"),
             "Tape": ("url(#tape)", "#1c1600cc", RED + "73", "#1c1600cc"), "Wood": ("url(#wood)", "#4a2a10e6", RED + "6b", "#4a2a10e6"),
             "Katana": ("url(#blade)", "#fffffff2", RED + "99", "#ffffffcc"), "Pixel": ("#11111a", "#fff3", "none", RED),
             "Galaxy": ("url(#galaxy)", "#ffffffcc", RED + "66", "#fff"), "Lava": ("url(#rock)", "#ff6a1fb3", "url(#lava)", "#fff1b8d9"),
             "Ice": ("url(#ice)", "#4fa6d6a6", RED + "6b", "#ffffffe6"), "Piano": ("#f8f7f2", "#17171b", RED + "73", "#17171be6"),
             "Circuit": ("url(#board)", "#3be08f99", RED + "66", "#ffffffd9"), "Bamboo": ("url(#bamboo)", "#3f5e17bf", RED + "73", "#3f5e17bf"),
             "Sunset": ("url(#sunset)", "#3a125880", RED + "80", "#ffffffd9"), "Film": ("#17171b", "#f4f1e8e6", RED + "80", "#f4f1e8e6")}
    rims = {"Glass": ("#ffffff66", 1.5), "Neon": (RED, 2.5), "Pixel": (RED, 3)}
    body = ""
    for n, name in enumerate(RULERS):
        track, mark, fill, over = looks[name]
        neon, minimal, r = name == "Neon", name == "Minimal", 4 if name == "Pixel" else 13
        start = .5 + n % 4 * .15
        home, far, size = left + wide - 76, left + 170, 76
        slide = lambda off=0: [(start, home + off), (start + 1.3, far + off), (start + 2.1, far + off), (start + 2.9, home + off)]
        box = f'x="{left}" y="{top}" width="{wide}" height="{tall}" rx="{r}"'

        def marks(color, filled, more=""):
            d, solid, line = ruler_marks(name, left, wide, top, tall, filled)
            return f'<path d="{d}" {more} ' + (f'fill="{color}"/>' if solid else f'fill="none" stroke="{color}" stroke-width="{line}" stroke-linecap="round"/>')

        rim, line = rims.get(name, ("none", 0))
        glow = f'<rect {box} fill="none" stroke="{RED}" stroke-width="12" opacity=".22"/>' if neon else ""
        if minimal:
            knob = f'<circle cx="{size - tall / 2}" cy="{tall / 2}" r="22" fill="{RED}"/>' + key_icon(size - tall / 2 - 1, tall / 2, .9)
        else:
            face, edge, wire = {"Neon": ("#1b1228", RED, 3), "Glass": ("url(#shine)", "#ffffff8c", 1.5), "Rainbow": (RED, "#fff", 3), "Candy": (RED, "#fff", 3),
                                "Pixel": (RED, "#fff", 3), "Katana": ("#16161b", "#d9b24c", 3),
                                **{lit: (RED, "#fff", 3) for lit in ("Galaxy", "Lava", "Circuit", "Sunset", "Film")}}.get(name, (RED, "none", 0))
            knob = (f'<rect width="{size}" height="{tall}" rx="{r}" fill="{face}" stroke="{edge}" stroke-width="{wire}"/>'
                    + key_icon(size / 2 - 1, tall / 2, 1.15, RED if name in ("Neon", "Katana") else "#fff"))
        if neon:
            knob = f'<rect x="-3" y="-3" width="{size + 6}" height="{tall + 6}" rx="{r + 3}" fill="none" stroke="{RED}" stroke-width="7" opacity=".3"/>' + knob
        body += (f'<g transform="translate({4 + n % 2 * (w + 8)} {4 + n // 2 * (h + 10)})"><rect width="{w}" height="{h}" rx="24" fill="{"url(#g)" if name == "Glass" else "#1f0c11"}"/>{glow}'
                 f'<clipPath id="k{n}"><rect {box}/></clipPath><rect {box} fill="{track}"/><g clip-path="url(#k{n})">{marks(mark, False)}'
                 f'<clipPath id="f{n}"><rect y="{top}" x="{home + 38}" width="{wide}" height="{tall}">{anim("x", slide(38), T)}</rect></clipPath>'
                 f'<g clip-path="url(#f{n})"><rect x="{left}" y="{top}" width="{wide}" height="{tall}" fill="{fill}"/>{marks(over, True)}</g></g>'
                 f'<rect {box} fill="none" stroke="{rim}" stroke-width="{line}"/>'
                 f'<g>{knob}{anim("", [(t, (x, top)) for t, x in slide()], T, "translate")}</g>'
                 f'<text x="{left + 2}" y="{h - 17}" font-size="18" font-weight="600" fill="#ffb3ad">{name}</text></g>\n')

    def shade(name, *colors, across=False):
        stops = "".join(f'<stop offset="{num(i / (len(colors) - 1))}" stop-color="{c}"/>' for i, c in enumerate(colors))
        return f'<linearGradient id="{name}" x1="0" y1="0" x2="{int(across)}" y2="{int(not across)}">{stops}</linearGradient>'

    defs = ('<linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#c13a4e"/><stop offset=".5" stop-color="#5b2a86"/><stop offset="1" stop-color="#1d4e89"/></linearGradient>'
            + shade("shine", "#ff8d86", "#ff4b40") + shade("tape", "#ffe45c", "#ffc60a") + shade("wood", "#e6bc82", "#c8904f")
            + shade("blade", "#6f7884", "#aeb6c1", "#f1f4f8", "#c3cad3")
            + shade("galaxy", "#120a2e", "#3b1a6b", "#0b1740") + shade("rock", "#1e0c08", "#3d120a") + shade("lava", "#ffc93a", "#ff7a1a", "#d9260c")
            + shade("ice", "#f1fbff", "#9ad5f2") + shade("board", "#0a3b2a", "#05261b") + shade("bamboo", "#c6dd7e", "#9cbf52", "#7a9e3a")
            + shade("sunset", "#ffb259", "#f4517f", "#6a2c91")
            + shade("rainbow", "#f23d3d", "#f2b63d", "#b6f23d", "#3df25b", "#3df2f2", "#3d7af2", "#793df2", "#f23dd4", across=True))
    return svg(1200, len(RULERS) // 2 * (h + 10), "The rulers: " + ", ".join(RULERS), defs, f"<g {FONT}>{body}</g>")


if __name__ == "__main__":
    DOCS.mkdir(exist_ok=True)
    for name, draw in (("hero", hero), ("animations", animations), ("themes", themes)):
        text = draw()
        (DOCS / f"{name}.svg").write_text(text, encoding="utf-8", newline="\n")
        print(name, len(text) // 1024, "KB")
