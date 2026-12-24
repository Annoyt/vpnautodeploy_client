"""NekoVPN icon: a ginger cat head cut into four diagonal bars, after FlClash's
mark, which has three. Drawn once as geometry and emitted as an Android
VectorDrawable (adaptive foreground) and as rasters (legacy mipmaps, TV,
banner, in-app icon, the Windows executable and tray). Geometry lives in a
240x240 viewport; the adaptive safe zone is the circle r=73 around (120,120).

Needs Pillow and shapely. Run from the repository root."""
import io
import struct
from PIL import Image, ImageDraw, ImageFont
from shapely import affinity
from shapely.geometry import Point, Polygon, box
from shapely.ops import unary_union

ORANGE, DARK, LIGHT = '#F57C1F', '#C95408', '#FFB266'
BARS = (ORANGE, DARK, ORANGE, LIGHT)          # from the left ear down to the chin
BG = '#FAFAFA'
HEAD = (120, 132, 56, 46)                     # cx, cy, rx, ry
EARS = [[(70, 118), (80, 62), (110, 92)], [(170, 118), (160, 62), (130, 92)]]
EYES = [(100, 134, 7, 10), (140, 134, 7, 10)]
NOSE = [(113, 149), (127, 149), (120, 157)]
ANGLE, PITCH, FIRST = -30, 33.5, -51          # degrees, bar to bar, the first bar's middle
GAP, SMALL_GAP = 5.0, 8.0                     # between bars; small sizes need a wider one


def ellipse(cx, cy, rx, ry):
    return affinity.scale(Point(cx, cy).buffer(1, 48), rx, ry)


CAT = unary_union([ellipse(*HEAD)] + [Polygon(e) for e in EARS])
FACE = unary_union([ellipse(*e) for e in EYES] + [Polygon(NOSE)])


def bars(gap=GAP):
    """The cat's four pieces, top left to bottom right, eyes and nose cut out.
    The first and the last reach past the head: no ear tip is cut off."""
    out = []
    for i in range(len(BARS)):
        middle = 120 + FIRST + i * PITCH
        top = middle - (PITCH - gap) / 2 if i else -200
        bottom = middle + (PITCH - gap) / 2 if i < len(BARS) - 1 else 440
        bar = affinity.rotate(box(-200, top, 440, bottom), ANGLE, origin=(120, 120))
        out.append(bar.intersection(CAT).difference(FACE))
    return out


def path_data(shape):
    rings = []
    for poly in getattr(shape, 'geoms', [shape]):
        for ring in (poly.exterior, *poly.interiors):
            points = ring.simplify(0.05).coords[:-1]
            rings.append('M' + ' L'.join(f'{x:.1f},{y:.1f}' for x, y in points) + ' z')
    return ' '.join(rings)


def path_xml(indent, colors, gap=GAP):
    pad = ' ' * indent
    return ''.join(
        f'{pad}<path\n'
        f'{pad}    android:fillColor="{color}"\n'
        f'{pad}    android:fillType="evenOdd"\n'
        f'{pad}    android:pathData="{path_data(bar)}" />\n'
        for bar, color in zip(bars(gap), colors))


def status_xml(fill):
    """Status bar and Quick Settings tile icon: Android keeps only its alpha."""
    return f'''<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="240"
    android:viewportHeight="240">
    <group
        android:pivotX="120"
        android:pivotY="120"
        android:scaleX="1.6"
        android:scaleY="1.6">
{path_xml(8, [fill] * len(BARS), SMALL_GAP)}    </group>
</vector>
'''


def vector_xml(tv=False):
    # The TV foreground keeps upstream's <group> transform, which
    # test/android_tv_launcher_icon_test.dart reads; identity here.
    if tv:
        body = ('    <group\n        android:scaleX="1"\n        android:scaleY="1"\n'
                '        android:translateX="0"\n        android:translateY="0">\n'
                f'{path_xml(8, BARS)}    </group>\n')
    else:
        body = path_xml(4, BARS)
    return f'''<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="240"
    android:viewportHeight="240">
{body}</vector>
'''


def draw_cat(size, scale=1.0, offset=(0, 0), ss=4, colors=BARS, centre=(120, 120)):
    """RGBA layer with the cat; the 240-unit geometry scaled to `size`."""
    S = size * ss
    k = S / 240 * scale
    ox, oy = offset[0] * ss, offset[1] * ss
    c = lambda x, y: (ox + (x - centre[0]) * k + S / 2, oy + (y - centre[1]) * k + S / 2)
    layer = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for bar, color in zip(bars(SMALL_GAP if size * scale < 60 else GAP), colors):
        for poly in getattr(bar, 'geoms', [bar]):
            d.polygon([c(*p) for p in poly.exterior.coords], fill=color)
            for hole in poly.interiors:
                d.polygon([c(*p) for p in hole.coords], fill=(0, 0, 0, 0))
    return layer.resize((size, size), Image.LANCZOS)


# The tray tells the state by colour (lib/common/tray.dart, getTrayIcon):
# 1 off, 2 on, 3 on through TUN, 4 safe mode.
TRAY = {
    1: ('#969BA4', '#686D76', '#969BA4', '#C4C8CF'),
    2: BARS,
    3: ('#2EA061', '#187442', '#2EA061', '#80D0A0'),
    4: ('#D64541', '#A02624', '#D64541', '#F29490'),
}
ICO_SIZES = (16, 20, 24, 32, 40, 48, 64, 96, 128, 256)


def ico(path, colors, sizes):
    """A Windows icon of PNG entries, each size drawn on its own; the cat
    fills the square (its bounds are 112 x 116 around 120, 120)."""
    entries = []
    for size in sizes:
        png = io.BytesIO()
        draw_cat(size, scale=240 / 122, ss=8, colors=colors).save(png, 'PNG', optimize=True)
        entries.append((size, png.getvalue()))
    out, at = struct.pack('<HHH', 0, 1, len(entries)), 6 + 16 * len(entries)
    for size, data in entries:
        out += struct.pack('<BBBBHHII', size % 256, size % 256, 0, 0, 1, 32, len(data), at)
        at += len(data)
    with open(path, 'wb') as f:
        f.write(out + b''.join(data for _, data in entries))


def legacy(size, round_):
    ss = 4
    S = size * ss
    base = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(base)
    m = S * 0.04
    if round_:
        d.ellipse([m, m, S - m, S - m], fill=BG)
    else:
        d.rounded_rectangle([m, m, S - m, S - m], radius=S * 0.2, fill=BG)
    base = base.resize((size, size), Image.LANCZOS)
    cat = draw_cat(size, scale=1.25)
    return Image.alpha_composite(base, cat)

def tv(size):
    im = Image.new('RGBA', (size, size), BG)
    return Image.alpha_composite(im, draw_cat(size, scale=1.25)).convert('RGB')

def banner(w=320, h=180):
    im = Image.new('RGBA', (w, h), BG)
    im.alpha_composite(draw_cat(150, scale=1.3), (0, 15))
    d = ImageDraw.Draw(im)
    path = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
    x0, right, size = 132, 12, 40
    while size > 10:
        font = ImageFont.truetype(path, size)
        if font.getlength('NekoVPN') <= w - x0 - right:
            break
        size -= 1
    d.text((x0, h / 2), 'NekoVPN', fill='#3A2A1E', font=font, anchor='lm')
    return im

if __name__ == '__main__':
    res = 'android/app/src/main/res'
    service = 'android/service/src/main/res/drawable'
    open(f'{service}/ic_service.xml', 'w').write(status_xml(ORANGE))
    open(f'{service}/ic.xml', 'w').write(status_xml('#FFFFFF'))
    open(f'{res}/drawable/ic_launcher_foreground.xml', 'w').write(vector_xml())
    open(f'{res}/drawable/ic_launcher_foreground_tv.xml', 'w').write(vector_xml(tv=True))
    for dpi, px in (('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192)):
        legacy(px, False).save(f'{res}/mipmap-{dpi}/ic_launcher.webp', 'WEBP', lossless=True)
        legacy(px, True).save(f'{res}/mipmap-{dpi}/ic_launcher_round.webp', 'WEBP', lossless=True)
    for dpi, px in (('mdpi', 80), ('hdpi', 120), ('xhdpi', 160), ('xxhdpi', 240), ('xxxhdpi', 320)):
        tv(px).save(f'{res}/mipmap-television-{dpi}/ic_launcher.webp', 'WEBP', lossless=True)
    banner().save(f'{res}/mipmap-xhdpi/ic_banner.png')
    draw_cat(550, scale=1.3).save('assets/images/icon.png')
    ico('windows/runner/resources/app_icon.ico', BARS, ICO_SIZES)
    ico('assets/images/icon.ico', BARS, (256,))
    for status, colors in TRAY.items():
        ico(f'assets/images/tray/windows/status_{status}.ico', colors, ICO_SIZES[:7])
    print('generated')
