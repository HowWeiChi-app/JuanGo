"""產生 assets/fonts/JuanIcons.ttf：CupertinoIcons／Material 沒有的幾個圖示（自己畫的幾何形狀，24 格）。
用法：python3 tool/make_icons.py（需要 fonttools）"""
import math
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

W = 1.7  # 線寬
K = 1000 / 24
def pt(x, y): return (round(x * K), round((24 - y) * K))
def poly(pen, pts, hole=False):
    # TrueType：外框順時針、洞逆時針。畫面座標 y 向下，翻轉後方向相反
    a = sum(x0 * y1 - x1 * y0 for (x0, y0), (x1, y1) in zip(pts, pts[1:] + pts[:1]))
    if (a > 0) == hole: pts = pts[::-1]
    pen.moveTo(pt(*pts[0]))
    for q in pts[1:]: pen.lineTo(pt(*q))
    pen.closePath()
def circle(cx, cy, r, n=48): return [(cx + r * math.cos(2 * math.pi * i / n), cy + r * math.sin(2 * math.pi * i / n)) for i in range(n)]
def ring(pen, cx, cy, r): poly(pen, circle(cx, cy, r + W / 2)); poly(pen, circle(cx, cy, r - W / 2), True)
def rrect(x0, y0, x1, y1, r, n=8):
    out = []
    for cx, cy, s in ((x1 - r, y1 - r, 0), (x0 + r, y1 - r, 1), (x0 + r, y0 + r, 2), (x1 - r, y0 + r, 3)):
        out += [(cx + r * math.cos((s + i / n) * math.pi / 2), cy + r * math.sin((s + i / n) * math.pi / 2)) for i in range(n + 1)]
    return out
def line(pen, x0, y0, x1, y1, w=W, hole=False):
    a = math.atan2(y1 - y0, x1 - x0); r = w / 2; n = 8
    p = [(x1 + r * math.cos(a - math.pi / 2 + i * math.pi / n), y1 + r * math.sin(a - math.pi / 2 + i * math.pi / n)) for i in range(n + 1)]
    p += [(x0 + r * math.cos(a + math.pi / 2 + i * math.pi / n), y0 + r * math.sin(a + math.pi / 2 + i * math.pi / n)) for i in range(n + 1)]
    poly(pen, p, hole)

def target(pen): ring(pen, 12, 12, 9.4); ring(pen, 12, 12, 5.4); poly(pen, circle(12, 12, 2))
def checklist(pen):
    ring(pen, 5.6, 7, 3.3); line(pen, 4.2, 7.1, 5.3, 8.2, 1.3); line(pen, 5.3, 8.2, 7.1, 5.8, 1.3)
    ring(pen, 5.6, 17, 3.3)
    line(pen, 12.4, 7, 21.4, 7); line(pen, 12.4, 17, 21.4, 17)
def pages(pen):
    poly(pen, rrect(3.6, 2.4, 16.4, 18.6, 2.6)); poly(pen, rrect(3.6 + W, 2.4 + W, 16.4 - W, 18.6 - W, 1.2), True)
    for y, x in ((7, 13.2), (10.4, 13.2), (13.8, 11)): line(pen, 6.9, y, x, y, 1.4)
    line(pen, 19.4, 6.4, 19.4, 19.4); line(pen, 19.4, 19.4, 17.6, 21.2); line(pen, 17.6, 21.2, 8, 21.2)

def viewfinder(pen):
    for sx, sy in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
        X = lambda v: 12 + sx * v; Y = lambda v: 12 + sy * v
        line(pen, X(9.2), Y(5), X(9.2), Y(7.4)); line(pen, X(9.2), Y(7.4), X(7.4), Y(9.2)); line(pen, X(7.4), Y(9.2), X(5), Y(9.2))
    poly(pen, rrect(6.2, 8.6, 17.8, 16.6, 1.8)); poly(pen, rrect(9.6, 7, 14.4, 10, 1))
    poly(pen, circle(12, 12.5, 2.7), True); poly(pen, circle(12, 12.5, 1.5))
def photos(pen):
    line(pen, 7.4, 3, 16.6, 3, 1.5); line(pen, 5.4, 6, 18.6, 6, 1.5)
    poly(pen, rrect(2.6, 8.6, 21.4, 21.6, 2.8)); poly(pen, rrect(2.6 + W, 8.6 + W, 21.4 - W, 21.6 - W, 1.4), True)
    poly(pen, circle(7.9, 13, 1.5)); poly(pen, [(4.2, 20), (9, 16.2), (11.4, 18), (15.4, 13.6), (19.8, 17.8), (19.8, 20)])
def books(pen):
    for x0, y0, x1 in ((2.2, 5, 7.6), (7.6, 3.4, 13)):
        poly(pen, rrect(x0, y0, x1, 20.8, 1.1)); poly(pen, rrect(x0 + W, y0 + W, x1 - W, 20.8 - W, .3), True)
        line(pen, x0 + .9, 8.6, x1 - .9, 8.6, 1.3); line(pen, x0 + .9, 17, x1 - .9, 17, 1.3)
    a = math.radians(-13); c, n = math.cos(a), math.sin(a)
    rot = lambda pts: [(13.4 + x * c - y * n, 5.6 + x * n + y * c) for x, y in pts]
    poly(pen, rot(rrect(0, 0, 5.2, 15.6, 1.1))); poly(pen, rot(rrect(W, W, 5.2 - W, 15.6 - W, .3)), True)
    (x0, y0), (x1, y1) = rot([(.9, 3.6), (4.3, 3.6)]); line(pen, x0, y0, x1, y1, 1.3)
    (x0, y0), (x1, y1) = rot([(.9, 12), (4.3, 12)]); line(pen, x0, y0, x1, y1, 1.3)
def chevron(pen): line(pen, 8.6, 5.2, 15.4, 12, 2.6); line(pen, 15.4, 12, 8.6, 18.8, 2.6)

def listrect(pen):
    poly(pen, rrect(2.2, 4, 21.8, 20, 2.8)); poly(pen, rrect(2.2 + W, 4 + W, 21.8 - W, 20 - W, 1.3), True)
    for y in (8.4, 12, 15.6): poly(pen, circle(6.7, y, 1)); line(pen, 9.8, y, 17.6, y, 1.4)

def personplus(pen):
    # person.badge.plus：人在左、加號徽章在右下（CupertinoIcons 的是左右相反）
    ring(pen, 9.6, 7.2, 3.5)
    e = [(9.6 + 6.8 * math.cos(math.pi + math.pi * i / 24), 19.8 + 6 * math.sin(math.pi + math.pi * i / 24)) for i in range(25)]
    e = [q for q in e if q[0] < 12.6]
    for a, b in zip(e, e[1:]): line(pen, *a, *b)
    line(pen, 2.8, 19.8, 11.6, 19.8)
    ring(pen, 17.4, 16.8, 3.7); line(pen, 15.6, 16.8, 19.2, 16.8, 1.3); line(pen, 17.4, 15, 17.4, 18.6, 1.3)

def bookclosed(pen):
    # book.closed.fill：實心的闔起來的書，底下一條書頁
    poly(pen, rrect(4.6, 2.2, 19.4, 21.8, 2.8)); poly(pen, rrect(6.5, 17.1, 17.9, 20, 1.4), True)
    line(pen, 8.4, 4.6, 8.4, 14.8, 1.2, True)

# 順序就是字碼（0xE000 起），只能往後加
glyphs = {'.notdef': lambda pen: None, 'target': target, 'checklist': checklist, 'pages': pages,
          'viewfinder': viewfinder, 'photos': photos, 'books': books, 'chevron': chevron, 'listrect': listrect, 'personplus': personplus,
          'bookclosed': bookclosed}
fb = FontBuilder(1000, isTTF=True)
fb.setupGlyphOrder(list(glyphs))
fb.setupCharacterMap({0xE000 + i: n for i, n in enumerate(list(glyphs)[1:])})
out = {}
for n, f in glyphs.items():
    p = TTGlyphPen(None); f(p); out[n] = p.glyph()
fb.setupGlyf(out)
fb.setupHorizontalMetrics({n: (1000, getattr(out[n], 'xMin', 0) or 0) for n in glyphs})
fb.setupHorizontalHeader(ascent=1000, descent=0)
fb.setupNameTable({'familyName': 'JuanIcons', 'styleName': 'Regular'})
fb.setupOS2(sTypoAscender=1000, sTypoDescender=0, usWinAscent=1000, usWinDescent=0)
fb.setupPost()
fb.save('assets/fonts/JuanIcons.ttf')
