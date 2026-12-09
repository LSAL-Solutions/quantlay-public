"""Build the aperture-Q identity from vectors and the bundled OFL Newsreader.

Run from the repository root with Python's fontTools installed. Letter outlines
are fixed at weight 600 / optical size 72, so the logo never waits for a font.
"""
from pathlib import Path
import re
import math
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen

ROOT = Path(__file__).resolve().parents[1]
INK, ACCENT, CORE = '#eee8de', '#9bd4cf', '#f5b59f'
asset = ROOT / 'assets/brand'
asset.mkdir(exist_ok=True)
font = instantiateVariableFont(
    TTFont(ROOT / 'assets/fonts/Newsreader.ttf'), {'wght': 600, 'opsz': 72}
)
glyphs, cmap = font.getGlyphSet(), font.getBestCmap()
scale = 104 / font['head'].unitsPerEm
BASELINE = 93

# One field from the core, for everything the mark draws (owner 2026-09-29, "lean", from the wordmark study): the
# letters, the ring and the tails move by the same amount at the same place, so the core reads as the cause. The weight
# holds out to the ring's outer edge and falls steeply past it, so the lean is mostly spent by the third letter and the
# word stays crisp; only what lies downstream of the core (the side the paths run) moves at all. A point leans with
# the flow by SHEAR per unit of its height above the baseline, and drops by DROP, both times the weight: the u leans,
# the y stands. Units are the logo's 560-wide space.
NODE = (62, 66)
PLATEAU, DECAY, SHEAR, DROP = 58, 150, .26, 5


def weight(distance):
    return math.exp(-max(0.0, distance - PLATEAU) / DECAY)


def downstream(x, y):
    return max(0.0, math.cos(math.atan2(y - NODE[1], x - NODE[0]))) ** 1.5


def lean(x, y, cut):
    k = cut * weight(math.hypot(x - NODE[0], y - NODE[1])) * downstream(x, y)
    return SHEAR * (BASELINE - y) * k, DROP * k


# Optical cuts: the full falloff where the mark is the subject, half for page
# headers and cards, none at app-bar size, where the warp is invisible and only
# makes the letters look slightly off. Three baked versions, chosen by size.
CUTS = {'': 1.0, '-medium': .5, '-app-bar': 0.0}


RING, RING_STROKE = 54, 8


class FieldPen(TransformPen):
    """The affine placement, then the field: every outline point leans by the
    field at its own position, so the lean flows across the letters as one
    gradient rather than stepping from letter to letter."""

    def __init__(self, out, transformation, cut):
        super().__init__(out, transformation)
        # TransformPen binds the affine as an instance attribute, so the
        # field is wrapped around it here rather than by overriding.
        affine = self._transformPoint

        def field(pt):
            x, y = affine(pt)
            dx, dy = lean(x, y, cut)
            return (x + dx, y + dy)

        self._transformPoint = field


def ring_path(cut):
    """The Q leans with the same field as the letters: its downstream side tilts with the flow and its upstream side
    holds, so the ring is the first thing the core moves. At the zero cut it is the plain circle."""
    if cut == 0:
        return f'<circle cx="{NODE[0]}" cy="{NODE[1]}" r="{RING}" stroke="{INK}" stroke-width="{RING_STROKE}"/>'
    points = []
    for i in range(180):
        angle = 2 * math.pi * i / 180
        x, y = NODE[0] + RING * math.cos(angle), NODE[1] + RING * math.sin(angle)
        dx, dy = lean(x, y, cut)
        points.append(f'{x + dx:.2f} {y + dy:.2f}')
    return f'<path d="M{" L".join(points)} Z" stroke="{INK}" stroke-width="{RING_STROKE}"/>'


def lettering(cut, table=None):
    """The letters ride the field as one line: every point of every outline
    leans by the field where it stands, so the lean runs continuously across
    the word, the u most and the y barely."""
    x, letters = 124.0, []
    for i, char in enumerate('uantlay'):
        glyph = glyphs[cmap[ord(char)]]
        advance = glyph.width * scale
        matrix = (scale, 0, 0, -scale, x, BASELINE)
        pen = SVGPathPen(glyphs)
        glyph.draw(FieldPen(pen, matrix, cut))
        path = re.sub(r'-?\d+\.\d+', lambda m: f'{float(m[0]):.3f}'.rstrip('0').rstrip('.'), pen.getCommands())
        letters.append(f'<path id="letter-{i}" d="{path}"/>')
        if table is not None:
            ax = x + advance / 2
            distance = math.hypot(ax - NODE[0], BASELINE - NODE[1])
            k = cut * weight(distance) * downstream(ax, BASELINE)
            table.append((char, distance, weight(distance), DROP * k, math.degrees(math.atan(SHEAR * k))))
        x += advance - 1.2
    return ''.join(letters)


# The three tails leave the node and ride the same field as the letters,
# anchored at the node: the lean ramps in over the first units out from the
# origin, so a tail still starts at the core and the letters stay above it.
TAILS = (
    ((153, 127), (342, 126), (542, 110), 6, '.55'),
    ((159, 135), (340, 140), (542, 134), 8, None),
    ((157, 145), (353, 154), (542, 158), 6, '.55'),
)


def tail_path(c1, c2, c3, cut):
    if cut == 0:
        return f'M62 66 L74 77 C{c1[0]} {c1[1]} {c2[0]} {c2[1]} {c3[0]} {c3[1]}'
    points = []
    for i in range(1, 121):
        t = i / 120
        w = ((1-t)**3, 3*(1-t)**2*t, 3*(1-t)*t*t, t**3)
        x = w[0]*74 + w[1]*c1[0] + w[2]*c2[0] + w[3]*c3[0]
        y = w[0]*77 + w[1]*c1[1] + w[2]*c2[1] + w[3]*c3[1]
        ramp = min(1.0, max(0.0, (math.hypot(x - NODE[0], y - NODE[1]) - 20) / 40))
        dx, dy = lean(x, y, cut)
        points.append(f'L{x + dx * ramp:.2f} {y + dy * ramp:.2f}')
    return 'M62 66 L74 77 ' + ' '.join(points)


def tails(cut):
    return ''.join(
        f'<path d="{tail_path(c1, c2, c3, cut)}" stroke-width="{width}"'
        + ('' if opacity is None else f' opacity="{opacity}"') + '/>\n'
        for c1, c2, c3, width, opacity in TAILS
    )


# The lattice is navigation decoration, never part of the identity asset.
def wordmark_svg(letters, tails, ring):
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 560 170" fill="none">
<title>Quantlay</title>
{ring}
<g stroke="{ACCENT}" stroke-linecap="round">
{tails}</g>
<circle cx="62" cy="66" r="10" fill="{CORE}"/>
<g fill="{INK}">{letters}</g>
</svg>
'''


table = []
for suffix, cut in CUTS.items():
    letters = lettering(cut, table if cut == 1 else None)
    wordmark = wordmark_svg(letters, tails(cut), ring_path(cut))
    (asset / f'quantlay-wordmark{suffix}.svg').write_text(wordmark)
    # The browser boot page is the splash: the hero cut.
    if cut == 1:
        (ROOT / 'web/wordmark.svg').write_text(wordmark)
print('letter  distance  weight  drop   lean')
for char, distance, w, drop, tip in table:
    print(f'{char:>6}  {distance:8.1f}  {w:6.2f}  {drop:5.1f}  {tip:5.2f}°')

# A separate hover layer. It never appears in the static logo or browser boot.
def field_point(t, spread, cut):
    shift = (70, 82, 128, 124) if spread < 0 else (70, 12, 21, 32)
    controls = [(-2, 66), (159, 135), (340, 140), (542, 134)]
    weights = ((1-t)**3, 3*(1-t)**2*t, 3*(1-t)*t*t, t**3)
    x = sum(w*p[0] for w, p in zip(weights, controls))
    y = sum(w*(p[1]+spread*d) for w, p, d in zip(weights, controls, shift))
    x -= 18 * (1-spread*spread) * math.sin(math.pi*t)
    # The same lean the letters ride, then the aperture's clearing around the Q.
    lx, ly = lean(x, y, cut)
    x, y = x + lx, y + ly
    dx, dy = x-62, y-66
    distance = math.hypot(dx, dy)
    if distance > .001:
        displaced = math.sqrt(distance*distance + 64**2 * math.exp(-(distance/115)**2))
        x, y = 62 + dx*displaced/distance, 66 + dy*displaced/distance
    return x, y


def field_path(points):
    return 'M' + ' L'.join(f'{x:.2f} {y:.2f}' for x, y in points)


def lattice(cut):
    field = []
    for spread in (-1, -.67, -.34, 0, .33, .66, 1):
        d = field_path(field_point(i/120, spread, cut) for i in range(121))
        field.append(f'<path d="{d}"/>')
    for t in (.04, .14, .25, .39, .54, .70, .86, .98):
        d = field_path(field_point(t, -1+i/60, cut) for i in range(121))
        field.append(f'<path d="{d}"/>')
    return field


def hover_field(field):
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 560 170" fill="none" overflow="visible">
<defs>
  <linearGradient id="lattice-pigment" gradientUnits="userSpaceOnUse" x1="-30" y1="0" x2="550" y2="0">
    <stop offset="0" stop-color="{CORE}" stop-opacity="0"/>
    <stop offset=".07" stop-color="{CORE}" stop-opacity=".8"/>
    <stop offset=".72" stop-color="{CORE}"/>
    <stop offset=".9" stop-color="{CORE}" stop-opacity=".8"/>
    <stop offset="1" stop-color="{CORE}" stop-opacity="0"/>
  </linearGradient>
  <radialGradient id="letter-clearing" gradientUnits="userSpaceOnUse"
      cx="0" cy="0" r="1" gradientTransform="translate(314 61) scale(244 80)">
    <stop offset=".76" stop-color="#000000"/>
    <stop offset="1" stop-color="#ffffff"/>
  </radialGradient>
  <radialGradient id="aperture-clearing" gradientUnits="userSpaceOnUse" cx="62" cy="66" r="68">
    <stop offset=".9" stop-color="#000000"/>
    <stop offset="1" stop-color="#000000" stop-opacity="0"/>
  </radialGradient>
  <mask id="lattice-clearing" x="-32" y="-30" width="592" height="210" maskUnits="userSpaceOnUse">
    <rect x="-32" y="-30" width="592" height="210" fill="url(#letter-clearing)"/>
    <circle cx="62" cy="66" r="68" fill="url(#aperture-clearing)"/>
  </mask>
</defs>
<g stroke="url(#lattice-pigment)" stroke-width="1.8" opacity=".58"
    stroke-linecap="round" stroke-linejoin="round" mask="url(#lattice-clearing)">
{''.join(field)}
</g>
</svg>
'''


for suffix, cut in CUTS.items():
    field = hover_field(lattice(cut))
    (asset / f'quantlay-wordmark-field{suffix}.svg').write_text(field)
    # The boot page draws the mark in its field from the first paint: the
    # lattice arrives once beneath the letters, then holds still.
    if cut == 1:
        (ROOT / 'web/wordmark-field.svg').write_text(field)

# The standalone mark: the wordmark's Q as it stands alone (brand_mark.dart
# QuantlayApertureMark draws the same): the ring, leaned by the wordmark's own
# field, the copper origin and the three paths fanning out of it. One straight
# tail read as a magnifier (owner 2026-09-29: "cheesy, cliche"), so the paths
# keep their curve.
def leaned_ring(cx, cy, r, n=120):
    """The Q's ring at radius r about (cx, cy), leaned by the wordmark's field at the full cut: on the ring the weight is
    1, so a point at angle a moves r * SHEAR * (1/2 - sin a) * g with the flow and r * DROP / RING * g down, g being the
    downstream factor max(0, cos a)^1.5. The same formula draws the mark in brand_mark.dart and the icons."""
    points = []
    for i in range(n):
        a = 2 * math.pi * i / n
        g = max(0.0, math.cos(a)) ** 1.5
        points.append((cx + r * math.cos(a) + r * SHEAR * (.5 - math.sin(a)) * g, cy + r * math.sin(a) + r * DROP / RING * g))
    return 'M' + ' L'.join(f'{x:.2f} {y:.2f}' for x, y in points) + ' Z'


mark = f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" fill="none">
<title>Quantlay</title>
<path d="{leaned_ring(37, 43, 24)}" stroke="{INK}" stroke-width="7.5"/>
<g stroke="{ACCENT}" stroke-linecap="round" stroke-linejoin="round">
<path d="M37 43 L44 50 C56 62 74 61 96 58" stroke-width="4.6" opacity=".55"/>
<path d="M37 43 L44 50 C57 67 76 71 96 70" stroke-width="7"/>
<path d="M37 43 L44 50 C56 72 75 81 96 83" stroke-width="4.6" opacity=".55"/>
</g>
<circle cx="37" cy="43" r="6.5" fill="{CORE}"/>
</svg>
'''
(asset / 'quantlay-mark.svg').write_text(mark)

# The browser and home-screen icons: the same mark on the carbon tile, its
# paths sweeping past the frame (scripts/export_app_icons.py, which also
# draws the PNGs).
import runpy
runpy.run_path(str(ROOT / 'scripts/export_app_icons.py'), run_name='__main__')
# The boot page names its images by content, so a changed mark is a new URL
# and no browser keeps drawing an old one (Safari reuses images on a reload
# without asking). The same rule the site's data files are moving to.
import hashlib
index = ROOT / 'web/index.html'
html = index.read_text()
for name in ('wordmark.svg', 'wordmark-field.svg'):
    stamp = hashlib.sha256((ROOT / 'web' / name).read_bytes()).hexdigest()[:12]
    html, n = re.subn(rf'src="{re.escape(name)}(\?v=[0-9a-f]+)?"', f'src="{name}?v={stamp}"', html)
    assert n == 1, (name, n)
index.write_text(html)
# The app's wordmark assets are stamped in their file names: Flutter sends
# an asset key to the engine as a URL path, so a query would be encoded and
# miss the file. A regenerated mark is a new file; the widget reads the
# generated table for the current names, and stale stamped files go.
stamped = {}
for name in ('quantlay-wordmark', 'quantlay-wordmark-field'):
    for suffix in CUTS:
        plain = asset / f'{name}{suffix}.svg'
        stamp = hashlib.sha256(plain.read_bytes()).hexdigest()[:12]
        target = asset / f'{name}{suffix}.{stamp}.svg'
        target.write_bytes(plain.read_bytes())
        stamped[f'{name}{suffix}.svg'] = target.name
for old in asset.glob('quantlay-wordmark*.*.svg'):
    if old.name not in stamped.values():
        old.unlink()
(ROOT / 'lib/widgets/brand_stamps.dart').write_text(
    '// Generated by scripts/export_brand.py: the wordmark assets by their\n'
    '// content-stamped file names, so a changed mark is a new file and no\n'
    '// browser keeps an old one.\n'
    'const brandAssets = <String, String>{\n'
    + ''.join(f"  '{name}': 'assets/brand/{file}',\n" for name, file in sorted(stamped.items()))
    + '};\n'
)
print('Exported the wordmark, aperture mark and browser icon vectors; boot images and brand assets stamped.')
