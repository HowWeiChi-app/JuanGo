#!/usr/bin/env python3
"""成就徽章的圖：在 100×100 的格子裡畫，輸出 iOS 的 badges.json 和 Android 的 badge_art.dart（內容相同）。

用法：python3 tools/badges/build.py [預覽.svg]
每一層是 [填色, 線色, 線寬, 路徑]，路徑只有絕對座標的 M L C Z，兩邊的解析器才能很小。
顏色是色碼，或 m／l／d（外框的金屬色：本色、亮面、暗面）。空字串＝不畫。
"""
import json, math, sys, pathlib
ROOT = pathlib.Path(__file__).resolve().parents[2]
INK, CREAM = '#2B2024', '#FFF6E6'
CX, CY, R = 50, 45, 29          # 徽章正面的圓
METAL = [('#D58B55', '#F0B587', '#A9632F'), ('#B9C4CE', '#E6EDF3', '#8896A4'), ('#F0BC3C', '#FFE08A', '#C48A16'),
         ('#86CFD8', '#C6F0F2', '#4E9DAA'), ('#B79BF0', '#E1D3FF', '#8566CC')]

n = lambda v: f'{v:.2f}'.rstrip('0').rstrip('.')
def poly(pts, close=True): return 'M' + 'L'.join(f'{n(x)} {n(y)}' for x, y in pts) + ('Z' if close else '')
def ell(cx, cy, rx, ry=None):
    ry = rx if ry is None else ry; k = .5523
    c = [(cx+rx, cy)]
    out = f'M{n(cx+rx)} {n(cy)}'
    for a in (((cx+rx, cy+k*ry), (cx+k*rx, cy+ry), (cx, cy+ry)), ((cx-k*rx, cy+ry), (cx-rx, cy+k*ry), (cx-rx, cy)),
              ((cx-rx, cy-k*ry), (cx-k*rx, cy-ry), (cx, cy-ry)), ((cx+k*rx, cy-ry), (cx+rx, cy-k*ry), (cx+rx, cy))):
        out += 'C' + ' '.join(f'{n(x)} {n(y)}' for x, y in a)
    return out + 'Z'
def rnd(pts, r):
    """圓角多邊形；r 可以每個角不同"""
    m = len(pts); rs = r if isinstance(r, (list, tuple)) else [r]*m; out = ''
    for i, (x, y) in enumerate(pts):
        (px, py), (qx, qy) = pts[i-1], pts[(i+1) % m]
        a, b = math.hypot(px-x, py-y), math.hypot(qx-x, qy-y); d = min(rs[i], a/2, b/2)
        s = (x+(px-x)/a*d, y+(py-y)/a*d); e = (x+(qx-x)/b*d, y+(qy-y)/b*d); t = .55
        out += ('L' if out else 'M') + f'{n(s[0])} {n(s[1])}'
        out += f'C{n(s[0]+(x-s[0])*t)} {n(s[1]+(y-s[1])*t)} {n(e[0]+(x-e[0])*t)} {n(e[1]+(y-e[1])*t)} {n(e[0])} {n(e[1])}'
    return out + 'Z'
def box(x, y, w, h, r): return rnd([(x, y), (x+w, y), (x+w, y+h), (x, y+h)], r)
def polar(r, deg, cx=CX, cy=CY): a = math.radians(deg-90); return cx+r*math.cos(a), cy+r*math.sin(a)
def star(k, r1, r2, rr, cx=CX, cy=CY, rot=0): return rnd([polar(r1 if i % 2 == 0 else r2, rot+i*180/k, cx, cy) for i in range(2*k)], rr)
def scallop(k, r, bulge):
    out = ''
    for i in range(k):
        a, b = polar(r, (i-.5)*360/k), polar(r, (i+.5)*360/k)
        c, d = polar(r+bulge, (i-.36)*360/k), polar(r+bulge, (i+.36)*360/k)
        out += (f'M{n(a[0])} {n(a[1])}' if not out else '') + f'C{n(c[0])} {n(c[1])} {n(d[0])} {n(d[1])} {n(b[0])} {n(b[1])}'
    return out + 'Z'
def L(f, d, s=INK, w=3): return [f, s, w if s else 0, d]
def flat(f, d): return [f, '', 0, d]
def line(d, s=INK, w=3): return ['', s, w, d]
def crescent(r, col):   # 正面下緣的平塗暗面，讓圓面有厚度
    a, b = polar(r, 105), polar(r, 255)
    k = r*1.18
    return flat(col, f'M{n(a[0])} {n(a[1])}C{n(a[0]-2)} {n(CY+k)} {n(b[0]+2)} {n(CY+k)} {n(b[0])} {n(b[1])}C{n(b[0]+6)} {n(CY+r*.78)} {n(a[0]-6)} {n(CY+r*.78)} {n(a[0])} {n(a[1])}Z')

# ---- 外框：等級 1～5
def ribbon(c1, c2):
    out = []
    for s in (-1, 1):
        X = lambda v: 50+s*v
        out.append(L(c1, rnd([(X(4), 62), (X(24), 58), (X(31), 93), (X(20.5), 88.5), (X(13), 97)], 1.6)))
        out.append(flat(c2, rnd([(X(19), 70), (X(24.6), 69), (X(28.6), 89.6), (X(23.6), 87.4)], .6)))
    return out
def ticks(k, r1, r2): return [line(poly([polar(r1, i*360/k), polar(r2, i*360/k)], False), 'd', 2.2) for i in range(k)]
def rim(shape): return [L('m', shape, w=3.4)]
crown = [L('#FFD257', rnd([(38.4, 19), (35.6, 4.6), (43.6, 10), (50, 0.8), (56.4, 10), (64.4, 4.6), (61.6, 19)], [2, 1.6, 1.2, 1.6, 1.2, 1.6, 2])),
         flat('#E2574C', ell(50, 13.4, 2.2)), flat(CREAM, ell(43.2, 14.6, 1.5)), flat(CREAM, ell(56.8, 14.6, 1.5))]
def arc(r, a, b):   # 圓弧（角度從正上方起算）
    k = 4/3*math.tan(math.radians(b-a)/4)*r; (x0, y0), (x1, y1) = polar(r, a), polar(r, b)
    t = lambda d: (math.cos(math.radians(d)), math.sin(math.radians(d)))
    (ax, ay), (bx, by) = t(a), t(b)
    return f'M{n(x0)} {n(y0)}C{n(x0+ax*k)} {n(y0+ay*k)} {n(x1-bx*k)} {n(y1-by*k)} {n(x1)} {n(y1)}'
# 亮光要夾在正面的圓和外框內凹處中間，不能壓到墨線：r 和寬度照每一種外框最窄的地方取
def shine(r, w): return [line(arc(r, -66, -32), 'l', w), line(arc(r, -23, -21), 'l', w)]
# 第 5 級：上面戴皇冠的地方不要鋸齒，不然鋸齒的墨線會和皇冠的尖角糊在一起
CROWNED = rnd([polar(43.5 if i % 2 and min(i, 28-i) > 1 else 36.6, i*180/14) for i in range(28)], 2.8)
FRAMES = [
    [*rim(ell(CX, CY, 39)), *shine(34, 2.8)],
    [*rim(scallop(10, 37.5, 6.5)), *shine(33.2, 2.4)],
    [*ribbon('#E2574C', '#B93B38'), *rim(scallop(12, 37.5, 6)), *shine(33.2, 2.4)],
    [*ribbon('#3E7FC1', '#2B5F98'), *rim(star(12, 43.5, 36, 3.2)), *shine(32.7, 2.1)],
    [*ribbon('#8A5BD6', '#6740AC'), *rim(CROWNED), *shine(32.8, 2.1)],
]
TOPS = [[], [], [], [], crown]   # 畫在正面圓框上面的東西：皇冠要戴在上面，不能被圓框切掉

# ---- 正面插畫：(底色, 暗面, 圖層)
Y, O, RD = '#FFD257', '#F58A3C', '#E2574C'
def sparkle(x, y, r, c=CREAM): return flat(c, star(4, r, r*.36, .5, x, y))
flame = lambda k, dy: (f'M{n(50+1*k)} {n(45+dy-21*k)}C{n(50+3*k)} {n(45+dy-12*k)} {n(50+15*k)} {n(45+dy-7*k)} {n(50+15*k)} {n(45+dy+5*k)}'
    f'C{n(50+15*k)} {n(45+dy+14*k)} {n(50+8*k)} {n(45+dy+19*k)} {n(50)} {n(45+dy+19*k)}C{n(50-8*k)} {n(45+dy+19*k)} {n(50-15*k)} {n(45+dy+14*k)} {n(50-15*k)} {n(45+dy+5*k)}'
    f'C{n(50-15*k)} {n(45+dy-1*k)} {n(50-12*k)} {n(45+dy-5*k)} {n(50-9*k)} {n(45+dy-8*k)}C{n(50-8*k)} {n(45+dy-4*k)} {n(50-6*k)} {n(45+dy-2*k)} {n(50-4*k)} {n(45+dy-2*k)}C{n(50-6*k)} {n(45+dy-10*k)} {n(50-3*k)} {n(45+dy-17*k)} {n(50+1*k)} {n(45+dy-21*k)}Z')
def heart(cx, cy, k): return (f'M{n(cx)} {n(cy+16*k)}C{n(cx-7*k)} {n(cy+11*k)} {n(cx-19*k)} {n(cy+3*k)} {n(cx-19*k)} {n(cy-6*k)}C{n(cx-19*k)} {n(cy-18*k)} {n(cx-4*k)} {n(cy-18*k)} {n(cx)} {n(cy-9*k)}'
    f'C{n(cx+4*k)} {n(cy-18*k)} {n(cx+19*k)} {n(cy-18*k)} {n(cx+19*k)} {n(cy-6*k)}C{n(cx+19*k)} {n(cy+3*k)} {n(cx+7*k)} {n(cy+11*k)} {n(cx)} {n(cy+16*k)}Z')
KINDS = {
 'streak': ('#7A2E3A', '#5C1F2B', [L(O, flame(1, 1)), flat(Y, flame(.55, 8))]),
 'imported': ('#4C9BD0', '#357CAE', [
     L(CREAM, rnd([(29, 49), (37, 49), (41, 55), (59, 55), (63, 49), (71, 49), (71, 64), (29, 64)], [2, 1, 1, 1, 1, 2, 4, 4])),
     L(Y, rnd([(44.5, 23), (55.5, 23), (55.5, 35), (63, 35), (50, 49), (37, 35), (44.5, 35)], 1.4))]),
 'learned': ('#3FA287', '#2B806A', [
     L(RD, box(28, 33, 44, 30, 3)),
     L(CREAM, 'M50 34C44 29 36 28 31 29.5L31 57C37 55.5 44 56.5 50 61Z'), L(CREAM, 'M50 34C56 29 64 28 69 29.5L69 57C63 55.5 56 56.5 50 61Z'),
     line('M36 37C39 36.6 42 37.6 45 39.4', '#C9A98A', 2.4), line('M36 44C39 43.6 42 44.6 45 46.4', '#C9A98A', 2.4), line('M64 37C61 36.6 58 37.6 55 39.4', '#C9A98A', 2.4), line('M64 44C61 43.6 58 44.6 55 46.4', '#C9A98A', 2.4)]),
 'mastered': ('#F2B63A', '#D29218', [
     L('#4A5AA8', 'M37 45L37 57C41 62.5 59 62.5 63 57L63 45Z'), L('#5E70C6', rnd([(50, 27), (75, 39), (50, 51), (25, 39)], 1.6)),
     line('M50 39L68.5 43L68.5 54', RD, 3), L(RD, box(65.6, 53, 5.8, 9, 1.6), w=2.4)]),
 'days': ('#EE8FA6', '#D46C87', [
     L(CREAM, box(30, 28, 40, 36, 5)), L(RD, rnd([(30, 28), (70, 28), (70, 39), (30, 39)], [5, 5, 0, 0])),
     line('M40 24L40 32'), line('M60 24L60 32'), line('M41 51L48 57.5L60 45.5', '#3FA287', 5)]),
 'best': ('#6A5CC4', '#4F42A2', [L(Y, rnd([(55, 20), (32, 48), (47, 48), (43, 70), (68, 39), (53, 39)], 1.8)), sparkle(31, 33, 5), sparkle(68, 58, 5)]),
 'reviews': ('#F08B4B', '#D06C2D', [
     L(CREAM, box(31, 32, 27, 33, 4)), line('M37 41L49 41', '#C9A98A', 2.6), line('M37 48L46 48', '#C9A98A', 2.6), line('M37 55L43 55', '#C9A98A', 2.6),
     L('#4C9BD0', rnd([(65, 23), (72, 29), (53, 54), (46, 48)], 1.6)), L(Y, rnd([(46, 48), (53, 54), (44, 58.5)], .8)), L(RD, rnd([(65, 23), (72, 29), (69, 33), (62, 27)], 1.4))]),
 'favorites': ('#FAD0D6', '#EBAAB5', [L('#E5485D', heart(50, 45, 1.08)), line('M37 40C37 36 39 33.6 42.5 33.4', '#FFC2C9', 3.4)]),
 'night': ('#33427A', '#232F5C', [
     L(Y, 'M55 24C45 27 39 35 40 45C41 56 50 64 62 63C54 69 41 68 34 58C26 46 32 28 46 24.4C49 23.6 52 23.5 55 24Z'), sparkle(61, 37, 7), sparkle(67, 52, 4), sparkle(53, 47, 3.4)]),
 'early': ('#8CCDEB', '#67B1D3', [
     *[L(O, rnd([polar(17.5, a-9, 50, 54), polar(25.5, a, 50, 54), polar(17.5, a+9, 50, 54)], .8), w=2.4) for a in (-76, -38, 0, 38, 76)],
     L(Y, 'M35.5 55C35.5 35.5 64.5 35.5 64.5 55Z'), L('#6FB667', 'M25 55L75 55C73 66 64 71.5 50 71.5C36 71.5 27 66 25 55Z'), line('M39 62.5L47 62.5', '#4E9348', 2.6), line('M54 65.5L60 65.5', '#4E9348', 2.6)]),
 'perfect': ('#2E8C98', '#1F6C77', [
     L(CREAM, ell(48, 47, 20)), flat(RD, ell(48, 47, 14.2)), flat(CREAM, ell(48, 47, 8.4)), flat(RD, ell(48, 47, 3.8)),
     line('M48 47L67 28', INK, 3.2), L(Y, rnd([(63, 32), (63.5, 25), (70.5, 18.5), (71.5, 24), (77, 25), (70, 32)], .8), w=2.6)]),
 'weekend': ('#A8744B', '#875833', [
     line('M44 30C41 27 47 25 44 21.5', CREAM, 3), line('M54 30C51 27 57 25 54 21.5', CREAM, 3),
     line('M63 41C73 39 74 54 61 54', INK, 8.6), line('M63 41C73 39 74 54 61 54', CREAM, 3.2),
     L(CREAM, rnd([(33, 36), (65, 36), (62.5, 62), (35.5, 62)], [2, 2, 8, 8])), flat('#7A4A2C', box(36.4, 37.6, 25.2, 4.6, 1.4)), flat('#E5485D', heart(49.2, 52, .32))]),
 # ---- 以下不是學習成就：火星贊助者（買了才出現）和付費完成畫面的三枚
 'mars': ('#3A3670', '#28254F', [
     sparkle(30, 33, 4.4), sparkle(72, 52, 3.4),
     line('M54 35L54 21', INK, 3), L('#E5485D', rnd([(55, 20), (69, 24.5), (55, 30)], 1.2), w=2.6),
     L('#E0693F', ell(50, 52, 17)), flat('#C24F2A', 'M66 57C62 70 46 74 37.5 63.5C46 68 58 66 66 57Z'),
     flat('#F3E2D0', 'M41 38.6C46 35 54 35 59 38.6C54 42.4 46 42.4 41 38.6Z'),
     flat('#C24F2A', ell(43, 50, 3.4, 2.8)), flat('#C24F2A', ell(56, 48, 2.2, 1.8)), flat('#C24F2A', ell(53, 58, 4, 3)), line(ell(50, 52, 17))]),
 'pro': ('#D4506A', '#B23650', [
     L(CREAM, box(33, 28, 34, 35, 2)),
     L('#F0D9B5', box(28, 23, 44, 9, 4.5)), L('#F0D9B5', box(28, 59, 44, 9, 4.5)),
     L(Y, star(5, 11.5, 5.2, 1.2, 50, 46.5), w=2.6)]),
 'gos': ('#5A48B8', '#42339A', [
     L('#8FE3EC', rnd([(36, 27), (64, 27), (74, 41), (50, 68), (26, 41)], 1.8)),
     flat('#C9F5F8', 'M37 29L46 29L40 40L29.5 40Z'), flat('#5FC3D2', 'M60 42.5L71 42.5L51.5 64.5Z'),
     line('M27 41L73 41', INK, 2.4), line('M43 28L39 41L50 66L61 41L57 28', INK, 2.4),
     sparkle(29, 58, 3.6), sparkle(70, 59, 2.8)]),
 'pass180': ('#3E8FC4', '#2A6F9F', [
     L(O, 'M44 60C42 65.5 45 69 50 72.4C55 69 58 65.5 56 60Z', w=2.6), flat(Y, 'M47 60C46.4 63.4 48 65.4 50 67.4C52 65.4 53.6 63.4 53 60Z'),
     L(RD, rnd([(40, 45), (32, 57), (34, 62), (43, 58)], 1.4)), L(RD, rnd([(60, 45), (68, 57), (66, 62), (57, 58)], 1.4)),
     L(CREAM, 'M50 17C60 25 62 40 57.5 60L42.5 60C38 40 40 25 50 17Z'),
     flat(RD, 'M50 17.8C53.8 21 56.4 25 57.8 29.6L42.2 29.6C43.6 25 46.2 21 50 17.8Z'), line('M42 30L58 30', INK, 2.4),
     L('#7FD0EA', ell(50, 40, 5.4), w=2.6), line('M50 17C60 25 62 40 57.5 60L42.5 60C38 40 40 25 50 17Z')]),
}

def main():
    data = {'size': 100, 'face': [CX, CY, R], 'metal': METAL, 'frames': FRAMES, 'tops': TOPS,
            'faces': {k: {'color': c, 'art': [crescent(R-1.2, d), *a]} for k, (c, d, a) in KINDS.items()}}
    text = json.dumps(data, ensure_ascii=False, separators=(',', ':'))
    (ROOT/'ios/JuanGo/badges.json').write_text(text)
    # Android 直接放進程式：不用等資源載入，徽章一畫就有
    (ROOT/'android/lib/badge_art.dart').write_text("// tools/badges/build.py 產生，不要手改。和 iOS 的 badges.json 相同\nconst badgeArtJson =\n    r'''" + text + "''';\n")
    print(len(text), 'bytes', len(KINDS), '種')
    if len(sys.argv) > 1: preview(sys.argv[1])

def preview(out):
    def g(kind, tier, x, y, s, mode):
        m = METAL[tier-1]; col = lambda c: {'m': m[0], 'l': m[1], 'd': m[2]}.get(c, c) or 'none'
        P = lambda q: f'<path d="{q[3]}" fill="{col(q[0])}" stroke="{col(q[1])}" stroke-width="{q[2]}" stroke-linecap="round" stroke-linejoin="round"/>'
        sh = ''.join(f'<path d="{q[3]}" fill="{"#2B2024" if mode else "#000"}" stroke="{"#2B2024" if mode else "#000"}" stroke-width="{q[2]}" stroke-linejoin="round"/>' for q in FRAMES[tier-1] if q[0] and q[1])
        c, d, a = KINDS[kind]
        return (f'<g transform="translate({x} {y}) scale({s/100})"><g transform="translate(2.6 3.4)">{sh}</g>' + ''.join(map(P, FRAMES[tier-1]))
                + P(L(c, ell(CX, CY, R))) + ''.join(map(P, [crescent(R-1.2, d), *a])) + P(line(ell(CX, CY, R))) + ''.join(map(P, TOPS[tier-1])) + '</g>')
    ks = list(KINDS); W, H = 1240, 1130; o = f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}"><rect width="{W}" height="{H/2}" fill="#EBCBD0"/><rect y="{H/2}" width="{W}" height="{H/2}" fill="#231819"/>'
    for m in (1, 0):
        y0 = 15 if m else H/2+15
        for i, k in enumerate(ks): o += g(k, i % 5+1, 20+(i % 6)*200, y0+(i//6)*190, 170, m)
        for i in range(5): o += g('streak', i+1, 20+i*110, y0+395, 90, m)
        for i, k in enumerate(ks[:10]): o += g(k, (i*2) % 5+1, 590+(i % 10)*63, y0+415, 56, m)
    pathlib.Path(out).write_text(o + '</svg>')
if __name__ == '__main__': main()
