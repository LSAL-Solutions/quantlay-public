"""The browser and home-screen icons, from the wordmark's Q (owner 2026-09-29: the one-tail mark read as a magnifier,
"cheesy, cliche"): the bone ring, the copper origin and the three teal paths that fan out of it and sweep past the
frame, on the carbon tile. One geometry for every file; `lib/widgets/brand_mark.dart` draws the same mark in the app.

  web/favicon.svg, web/app-icon.svg            vector, the rounded carbon tile
  web/icons/favicon-16.png, favicon-32.png     the small cut: the ring, the one full path, a smaller origin
  web/icons/icon-192.png, icon-512.png         the rounded tile (manifest, "any")
  web/icons/apple-touch-icon.png               full bleed: iOS rounds its own corners
  ios/Runner/AppIcon.icon                      the phone app's Icon Composer document: the carbon fill under three
                                               glass groups (the tails, the ring, the origin), which iOS renders as
                                               Liquid Glass in every appearance and Xcode flattens for older iOS

  python3 scripts/export_app_icons.py          (Pillow draws the PNGs; scripts/export_brand.py calls this too)
"""
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CARBON, BONE, TEAL, COPPER = '#242524', '#eee8de', '#9bd4cf', '#f5b59f'
NODE, RING = (37.0, 43.0), 24.0
# The wordmark's lean on the ring (scripts/export_brand.py, SHEAR and DROP / its ring of 54): the downstream side tilts
# with the flow, the upstream side holds.
SHEAR, DROP_PER_RADIUS = .26, 5 / 54


def ring_points(cx, cy, r, n=120):
    out = []
    for i in range(n):
        a = 2 * math.pi * i / n
        g = max(0.0, math.cos(a)) ** 1.5
        out.append((cx + r * math.cos(a) + r * SHEAR * (.5 - math.sin(a)) * g, cy + r * math.sin(a) + r * DROP_PER_RADIUS * g))
    return out
# each path: a short step down-right from the origin, then a long sweep out past the frame (the wordmark's tail, squared)
STEP = (44.0, 50.0)
PATHS = [  # (control 1, control 2, end), stroke width, opacity
    (((56, 62), (76, 61), (112, 57)), 4.6, .55),
    (((57, 67), (79, 71), (112, 70)), 7.0, 1.0),
    (((56, 72), (78, 82), (112, 84)), 4.6, .55),
]


def svg():
    tails = ''.join(
        f'<path d="M{NODE[0]:g} {NODE[1]:g} L{STEP[0]:g} {STEP[1]:g} C{c1[0]} {c1[1]} {c2[0]} {c2[1]} {e[0]} {e[1]}" '
        f'stroke-width="{w}"{"" if a == 1 else f" opacity={chr(34)}{a}{chr(34)}"}/>\n'
        for (c1, c2, e), w, a in PATHS)
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" fill="none">
<title>Quantlay</title>
<defs><clipPath id="tile"><rect width="100" height="100" rx="22"/></clipPath></defs>
<rect width="100" height="100" rx="22" fill="{CARBON}"/>
<g clip-path="url(#tile)" stroke-linecap="round" stroke-linejoin="round">
<path d="M{' L'.join(f'{x:.2f} {y:.2f}' for x, y in ring_points(*NODE, RING))} Z" stroke="{BONE}" stroke-width="7.5"/>
<g stroke="{TEAL}">
{tails}</g>
<circle cx="{NODE[0]:g}" cy="{NODE[1]:g}" r="6.5" fill="{COPPER}"/>
</g>
</svg>
'''


ICON = ROOT / 'ios/Runner/AppIcon.icon'
CANVAS = 1024  # Icon Composer's canvas, in points


def _composer_colour(h):
    r, g, b = _rgb(h)
    return f'srgb:{r / 255:.5f},{g / 255:.5f},{b / 255:.5f},1.00000'


def icon_composer():
    """The Icon Composer document: each part of the mark on its own full-canvas layer, so the system's glass lights
    and separates them; the carbon is the document's fill, not a layer."""
    k = CANVAS / 100

    def layer(body):
        return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {CANVAS} {CANVAS}" fill="none">\n'
                f'<g fill="none" stroke-linecap="round" stroke-linejoin="round">\n{body}</g>\n</svg>\n')

    tails = ''.join(
        f'<path d="M{NODE[0] * k:g} {NODE[1] * k:g} L{STEP[0] * k:g} {STEP[1] * k:g} '
        f'C{c1[0] * k:g} {c1[1] * k:g} {c2[0] * k:g} {c2[1] * k:g} {e[0] * k:g} {e[1] * k:g}" '
        f'fill="none" stroke="{TEAL}" stroke-width="{w * k:g}"{"" if a == 1 else f" stroke-opacity={chr(34)}{a}{chr(34)}"}/>\n'
        for (c1, c2, e), w, a in PATHS)
    ring = (f'<path d="M{" L".join(f"{x * k:.2f} {y * k:.2f}" for x, y in ring_points(*NODE, RING))} Z" '
            f'fill="none" stroke="{BONE}" stroke-width="{7.5 * k:g}"/>\n')
    origin = f'<circle cx="{NODE[0] * k:g}" cy="{NODE[1] * k:g}" r="{6.5 * k:g}" fill="{COPPER}"/>\n'
    assets = ICON / 'Assets'
    assets.mkdir(parents=True, exist_ok=True)
    parts = [('origin', origin), ('ring', ring), ('tails', tails)]  # front first, as Icon Composer lists them
    for name, body in parts:
        (assets / f'{name}.svg').write_text(layer(body))
    document = {
        'fill': {'solid': _composer_colour(CARBON)},
        'groups': [
            {
                'layers': [{'glass': True, 'image-name': f'{name}.svg', 'name': name}],
                'shadow': {'kind': 'neutral', 'opacity': .5},
                # The origin is solid copper; the ring and the tails let what lies under them through.
                'translucency': {'enabled': name != 'origin', 'value': .4},
            }
            for name, _ in parts
        ],
        'supported-platforms': {'squares': ['iOS']},
    }
    import json
    (ICON / 'icon.json').write_text(json.dumps(document, indent=2) + '\n')


def _rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


def _cubic(p0, p1, p2, p3, n=160):
    for i in range(n + 1):
        t = i / n
        u = 1 - t
        yield (u ** 3 * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t ** 3 * p3[0],
               u ** 3 * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t ** 3 * p3[1])


def _outline(pts, w):
    """A polyline's stroke as one polygon, so a wide path keeps clean edges."""
    left, right = [], []
    for i, (x, y) in enumerate(pts):
        a, b = pts[max(0, i - 1)], pts[min(len(pts) - 1, i + 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        n = math.hypot(dx, dy) or 1
        nx, ny = -dy / n, dx / n
        left.append((x + nx * w / 2, y + ny * w / 2))
        right.append((x - nx * w / 2, y - ny * w / 2))
    return left + right[::-1]


def png(px, *, bleed=False, small=False):
    from PIL import Image, ImageDraw
    s = 8
    W = px * s
    k = W / 100.0
    art = Image.new('RGBA', (W, W), _rgb(CARBON) + (255,))
    ring = Image.new('L', (W, W), 0)
    rd = ImageDraw.Draw(ring)
    rw, (cx, cy) = (10.5 if small else 7.5) * k, (NODE[0] * k, NODE[1] * k)
    loop = [(x * k, y * k) for x, y in ring_points(*NODE, RING)]
    rd.line(loop + loop[:2], fill=255, width=max(1, round(rw)), joint='curve')
    art.paste(Image.new('RGBA', (W, W), _rgb(BONE) + (255,)), (0, 0), ring)
    for (c1, c2, e), w, a in PATHS:
        if small and a < 1:
            continue
        ww = w * (1.5 if small else 1.0) * k
        pts = [(NODE[0] * k, NODE[1] * k)] + [(x * k, y * k) for x, y in _cubic(STEP, c1, c2, e)]
        m = Image.new('L', (W, W), 0)
        md = ImageDraw.Draw(m)
        md.polygon(_outline(pts, ww), fill=int(255 * a))
        md.ellipse([pts[0][0] - ww / 2, pts[0][1] - ww / 2, pts[0][0] + ww / 2, pts[0][1] + ww / 2], fill=int(255 * a))
        tail = Image.new('RGBA', (W, W), _rgb(TEAL) + (255,))
        tail.putalpha(m)
        art = Image.alpha_composite(art, tail)
    nr = (5.5 if small else 6.5) * k
    ImageDraw.Draw(art).ellipse([cx - nr, cy - nr, cx + nr, cy + nr], fill=_rgb(COPPER) + (255,))
    mask = Image.new('L', (W, W), 0)
    md = ImageDraw.Draw(mask)
    if bleed:
        md.rectangle([0, 0, W - 1, W - 1], fill=255)
    else:
        md.rounded_rectangle([0, 0, W - 1, W - 1], radius=int(22 * k), fill=255)
    out = Image.new('RGBA', (W, W), (0, 0, 0, 0))
    out.paste(art, (0, 0), mask)
    return out.resize((px, px), Image.LANCZOS)


def main():
    v = svg()
    (ROOT / 'web/favicon.svg').write_text(v)
    (ROOT / 'web/app-icon.svg').write_text(v)
    icon_composer()
    try:
        import PIL  # noqa: F401
    except ImportError:
        print('Pillow is missing: wrote the vector icons only.')
        return
    icons = ROOT / 'web/icons'
    png(16, small=True).save(icons / 'favicon-16.png')
    png(32, small=True).save(icons / 'favicon-32.png')
    png(192).save(icons / 'icon-192.png')
    png(512).save(icons / 'icon-512.png')
    png(180, bleed=True).convert('RGB').save(icons / 'apple-touch-icon.png')
    print('Exported the app icons: favicon.svg, app-icon.svg, AppIcon.icon and five PNGs.')


if __name__ == '__main__':
    main()
