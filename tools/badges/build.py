#!/usr/bin/env python3
"""成就徽章的圖：在 100×100 的格子裡畫，輸出 iOS 的 badges.json 和 Android 的 badge_art.dart（內容相同）。

用法：python3 tools/badges/build.py [預覽.svg]
另外輸出 library.js：後台「活動」分頁的圖庫，要複製到後台資料夾（和 juango-monitor.html 放一起）。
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
# 用線畫的數字，畫在 1×1 的格子裡；活動徽章的年份牌子用，由後台自己排
DIGITS = {
 '0': [('M', .5,0), ('C', 1.13,0,1.13,1,.5,1), ('C', -.13,1,-.13,0,.5,0), ('Z',)],
 '1': [('M', .2,.2), ('L', .58,0), ('L', .58,1)],
 '2': [('M', .02,.27), ('C', .02,-.09,.98,-.09,.98,.28), ('C', .98,.55,.3,.72,.02,1), ('L', 1,1)],
 '3': [('M', .06,.12), ('C', .3,-.07,.93,-.05,.93,.24), ('C', .93,.44,.65,.47,.42,.47), ('C', .75,.47,1,.55,1,.74), ('C', 1,1.08,.3,1.1,0,.88)],
 '4': [('M', .74,1), ('L', .74,0), ('L', 0,.7), ('L', 1,.7)],
 '5': [('M', .92,0), ('L', .2,0), ('L', .12,.45), ('C', .5,.28,1,.35,1,.67), ('C', 1,1.08,.3,1.1,0,.88)],
 '6': [('M', .82,.03), ('C', .4,.1,0,.42,0,.69), ('C', 0,1.11,1,1.11,1,.69), ('C', 1,.3,.1,.3,.02,.62)],
 '7': [('M', 0,0), ('L', 1,0), ('C', .65,.35,.45,.7,.38,1)],
 '8': [('M', .5,.46), ('C', -.03,.46,-.03,0,.5,0), ('C', 1.03,0,1.03,.46,.5,.46), ('C', 1.17,.46,1.17,1,.5,1), ('C', -.17,1,-.17,.46,.5,.46), ('Z',)],
 '9': [('M', .18,.97), ('C', .6,.9,1,.58,1,.31), ('C', 1,-.11,0,-.11,0,.31), ('C', 0,.7,.9,.7,.98,.38)],
}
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

# ---- 活動徽章的圖庫：只給後台選（library.js），不放進 App。App 拿到的是伺服器傳來的圖層，所以加圖不用上架。
# 名字、預設底色、圖層；正面下緣的暗面由後台照底色算
def petal(cx, cy, r, a, w): return f'M{n(cx)} {n(cy)}' + 'C' + ' '.join(f'{n(x)} {n(y)}' for x, y in (polar(r*.7, a-w, cx, cy), polar(r, a-w*.6, cx, cy), polar(r, a, cx, cy))) + 'C' + ' '.join(f'{n(x)} {n(y)}' for x, y in (polar(r, a+w*.6, cx, cy), polar(r*.7, a+w, cx, cy), (cx, cy))) + 'Z'
SNOW = [((50, 45), polar(21, a)) for a in range(0, 360, 60)] + [(polar(12.5, a), polar(18.5, a+s*19)) for a in range(0, 360, 60) for s in (-1, 1)]
def turn(pts, deg, cx, cy, r):   # 繞 (cx, cy) 轉過的圓角多邊形
    c, d = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return rnd([(cx+(x-cx)*c-(y-cy)*d, cy+(x-cx)*d+(y-cy)*c) for x, y in pts], r)
def petal(cx, cy, r, deg):   # 櫻花瓣，尖端有缺口
    q = lambda rr, a: ' '.join(n(v) for v in polar(rr, deg+a, cx, cy))
    return f'M{q(2, 0)}C{q(r*.5, -50)} {q(r*.95, -38)} {q(r, -10)}L{q(r*.86, 0)}L{q(r, 10)}C{q(r*.95, 38)} {q(r*.5, 50)} {q(2, 0)}Z'
EVENTS = {
 'tree': ('聖誕樹', '#23694C', [
     *[flat(CREAM, ell(x, y, r)) for x, y, r in ((31, 35, 1.7), (69, 34, 1.7), (27.8, 44, 1.3), (72.2, 43.5, 1.3), (38, 25.5, 1.3), (62, 26, 1.4))],
     L('#8A5A3A', box(46.4, 56, 7.2, 9, 1.4), w=2.6),
     L('#3FA36B', rnd([(50, 34), (68, 57.5), (32, 57.5)], 2)), L('#4DB87B', rnd([(50, 24.5), (62, 41), (38, 41)], 2)),
     flat(RD, ell(44, 48, 2.1)), flat(Y, ell(55.6, 47, 2.1)), flat(CREAM, ell(50, 35.6, 1.7)), flat(RD, ell(58, 53.4, 1.7)), flat(Y, ell(47, 53.6, 1.7)),
     L(Y, star(5, 6.2, 2.9, .7, 50, 25.4), w=2.4)]),
 'gift': ('禮物', '#B8434F', [
     L(CREAM, box(32, 43, 36, 23, 2.4)), L(CREAM, box(29, 35, 42, 10, 2.4)),
     flat('#3FA36B', box(46, 36.4, 8, 7.2, 0)), flat('#3FA36B', box(46, 46.4, 8, 18.2, 0)),
     L('#4DB87B', 'M50 35C44 35 34 34 35.5 27.5C37 21.5 47 25 50 35Z'), L('#4DB87B', 'M50 35C56 35 66 34 64.5 27.5C63 21.5 53 25 50 35Z'),
     line('M46 36.6L46 64.6', w=2.2), line('M54 36.6L54 64.6', w=2.2)]),
 'snow': ('雪花', '#4C8FC4', [
     *[line(poly([a, b], False), INK, 6.6) for a, b in SNOW], *[line(poly([a, b], False), CREAM, 3) for a, b in SNOW],
     sparkle(29.5, 31, 3.2), sparkle(70.5, 59, 3.2)]),
 'lantern': ('燈籠', '#7A2A34', [
     line('M50 20L50 27'), line('M50 60L50 66', Y, 3), line('M46.4 62L45.4 69', Y, 2.4), line('M53.6 62L54.6 69', Y, 2.4),
     L('#E5485D', 'M50 28C68 28 72 36 72 43.5C72 51 68 59 50 59C32 59 28 51 28 43.5C28 36 32 28 50 28Z'),
     line('M50 29.6C40 33 40 54 50 57.4', '#B42F36', 2.6), line('M50 29.6C60 33 60 54 50 57.4', '#B42F36', 2.6),
     L(Y, box(42, 24.6, 16, 5.6, 2)), L(Y, box(42, 57, 16, 5.6, 2)), line('M34.5 40C35 37.4 36.4 35.4 38.6 34', '#FFC2C9', 3)]),
 'zongzi': ('粽子', '#C98A3C', [
     line('M57 48C64 40 72 42 69 47C67 50 61 50 57 48', INK, 6.4), line('M57 48C66 52 70 58 66 60', INK, 6.4),
     L('#5FA35A', rnd([(48, 23), (72, 63), (25, 63)], 7)), flat('#4A8747', rnd([(48.6, 26), (66, 61.2), (47, 61.2)], 3)),
     line('M41 38C38 46 34 53 30.6 58', '#2F6636', 2.2), line('M53.4 38C56 46 60 53 64 58', '#2F6636', 2.2),
     line('M34.4 49.4C42 53.4 53 53.4 61.6 49.4', INK, 7), line('M34.4 49.4C42 53.4 53 53.4 61.6 49.4', CREAM, 3),
     line('M57 48C64 40 72 42 69 47C67 50 61 50 57 48', CREAM, 2.6), line('M57 48C66 52 70 58 66 60', CREAM, 2.6)]),
 'moon': ('中秋玉兔', '#2E3E74', [
     L(Y, ell(50, 43, 20.5)), flat('#F0BC3C', ell(58, 34, 3.6, 3)), flat('#F0BC3C', ell(39, 38, 2.6, 2.2)),
     L(CREAM, 'M43 41C38 30 39 24 42.4 24C46 24 47 31 47.4 39Z', w=2.6), L(CREAM, 'M50 39C51 30 54 24.6 57.4 25.8C60.4 27 58 34 54 41Z', w=2.6),
     L(CREAM, 'M36 53C36 43 43 38 49 38C56 38 62.4 43.6 62.4 52C62.4 61 56 64.4 49 64.4C42 64.4 36 61 36 53Z', w=2.8),
     flat(INK, ell(44.4, 50.4, 1.7, 2)), flat(INK, ell(54, 50.4, 1.7, 2)), flat('#EE8FA6', ell(40.6, 55, 2.2, 1.6)), flat('#EE8FA6', ell(57.8, 55, 2.2, 1.6)),
     line('M47.4 55C48.4 56.4 50 56.4 51 55', INK, 2)]),
 'pumpkin': ('南瓜', '#4A3A6E', [
     line('M51 30C50 25 53 22.6 57 23', '#2B2024', 7.4), line('M51 30C50 25 53 22.6 57 23', '#6FB667', 3.4),
     L(O, 'M50 31C62 25.6 75 33 74 47C73.4 59 62 66 50 63.4C38 66 26.6 59 26 47C25 33 38 25.6 50 31Z'),
     line('M41 32.4C36 40 36 54 41 62', '#D06C2D', 2.4), line('M59 32.4C64 40 64 54 59 62', '#D06C2D', 2.4),
     flat(INK, rnd([(41, 39), (46, 47), (36, 47)], 1)), flat(INK, rnd([(59, 39), (64, 47), (54, 47)], 1)),
     flat(INK, 'M36.6 51.4C42 54 58 54 63.4 51.4C61 59 55.6 60.4 50 60.4C44.4 60.4 39 59 36.6 51.4Z'), flat(O, box(45, 51.6, 4, 4, .6)), flat(O, box(52.4, 56.6, 4, 4, .6))]),
 'cake': ('蛋糕', '#E58AA0', [
     line('M50 36L50 30', '#4C9BD0', 4), flat(O, 'M50 20C53.4 24 53.6 28.6 50 28.6C46.4 28.6 46.6 24 50 20Z'),
     L('#F0D9B5', box(31, 45, 38, 20, 3)), line('M32.6 56L67.4 56', '#C9A98A', 2.6),
     L(CREAM, 'M31 40C31 37 33 35.6 36 35.6L64 35.6C67 35.6 69 37 69 40L69 47C69 51 63.4 51 62.6 47.6C62 52.6 55.4 52.6 54.6 48C53.6 54.4 46.4 54.4 45.4 48C44.6 52.6 38 52.6 37.4 47.6C36.6 51 31 51 31 47Z'),
     flat(RD, ell(41, 40.6, 2)), flat('#3FA287', ell(50, 41.4, 2)), flat(Y, ell(59, 40.6, 2))]),
 'trophy': ('獎盃', '#3E5FA8', [
     line('M37 30C27 29 28 43 40 44', INK, 7.2), line('M37 30C27 29 28 43 40 44', Y, 2.8), line('M63 30C73 29 72 43 60 44', INK, 7.2), line('M63 30C73 29 72 43 60 44', Y, 2.8),
     L('#F0BC3C', box(46.6, 50, 6.8, 9, .6)), L('#8A5A3A', box(39, 58, 22, 8, 2)),
     L(Y, 'M36 25L64 25C65 41 60 52 50 52C40 52 35 41 36 25Z'), L(CREAM, star(5, 7, 3.2, .8, 50, 36.6), w=2.4)]),
 'firework': ('煙火', '#2B2F66', [
     *[line(poly([polar(r1, a, x, y), polar(r2, a, x, y)], False), c, w) for x, y, r1, r2, c, w, k in ((43, 40, 5.4, 15.5, Y, 3.2, 10), (62, 53, 3.6, 10, '#EE8FA6', 2.8, 8), (62, 29, 2.8, 7.4, '#86CFD8', 2.6, 8)) for a in range(0, 360, 360//k)],
     flat(CREAM, ell(43, 40, 2.4)), flat(CREAM, ell(62, 53, 1.8)), flat(CREAM, ell(62, 29, 1.5))]),
 'envelope': ('紅包', '#E8B04A', [
     L('#D93A46', box(34, 23, 32, 45, 4)), flat('#B42F36', 'M35.5 26C35.5 25 36 24.5 37 24.5L63 24.5C64 24.5 64.5 25 64.5 26L64.5 33C56 41 44 41 35.5 33Z'),
     line('M35 33.4C44 41.6 56 41.6 65 33.4', INK, 2.6), L(Y, ell(50, 42, 7)), flat('#D93A46', rnd([(50, 38), (54, 42), (50, 46), (46, 42)], .6)),
     line('M41 57L59 57', Y, 2.4), line('M44 62L56 62', Y, 2.4)]),
 'cracker': ('鞭炮', '#3E8E7E', [
     line('M50 34C49 27 53 24 58 24', INK, 5.6), line('M50 34C49 27 53 24 58 24', CREAM, 2.4), flat(Y, star(6, 6.4, 2.8, .4, 60, 24)), flat('#F58A3C', ell(60, 24, 2)),
     *[x for cx, cy, r in ((40, 47, 14), (60, 47, -14), (50, 52, 0)) for x in (
         L('#E5485D', turn([(cx-5.4, cy-11), (cx+5.4, cy-11), (cx+5.4, cy+12), (cx-5.4, cy+12)], r, cx, cy, 1.6)),
         flat(Y, turn([(cx-4, cy-7.6), (cx+4, cy-7.6), (cx+4, cy-4.4), (cx-4, cy-4.4)], r, cx, cy, .3)), flat(Y, turn([(cx-4, cy+5.4), (cx+4, cy+5.4), (cx+4, cy+8.6), (cx-4, cy+8.6)], r, cx, cy, .3)))]]),
 'snowman': ('雪人', '#5B7FB8', [
     line('M36 53L27 46', '#8A5A3A', 3), line('M64 53L73 46', '#8A5A3A', 3), L('#FFFFFF', ell(50, 57, 14.6, 12)), L('#FFFFFF', ell(50, 39.6, 10.6)),
     L('#4A3A6E', box(43, 20, 14, 11, 1.6)), line('M38.6 31L61.4 31', INK, 4), flat('#E5485D', box(44.6, 26, 10.8, 2.8, .2)),
     flat(INK, ell(46, 38, 1.5)), flat(INK, ell(54, 38, 1.5)), flat('#F58A3C', rnd([(49, 40.4), (58, 42.6), (49, 44)], .6)),
     line('M40.6 48C46 51.4 54 51.4 59.4 48', INK, 6.4), line('M40.6 48C46 51.4 54 51.4 59.4 48', '#E5485D', 3.2), flat(INK, ell(50, 56, 1.4)), flat(INK, ell(50, 62, 1.4)),
     flat('#FFFFFF', ell(31, 32, 1.6)), flat('#FFFFFF', ell(68, 34, 1.6)), flat('#FFFFFF', ell(65, 24.6, 1.3))]),
 'bell': ('鈴鐺', '#A83E4B', [
     L('#C48A16', ell(50, 62, 4.6)), L(Y, 'M50 27C61 27 64 36 64.4 45C64.7 51 67 53.4 70 56.4C71 58.4 70 60 68 60L32 60C30 60 29 58.4 30 56.4C33 53.4 35.3 51 35.6 45C36 36 39 27 50 27Z'),
     line('M42.6 36C40.8 39.4 40.6 43 40.4 46', CREAM, 3), line('M34.6 52.6L65.4 52.6', '#C48A16', 2.6),
     L('#3FA36B', 'M50 28C44 20 34 20 35 26C36 31 44 31 50 28Z'), L('#3FA36B', 'M50 28C56 20 66 20 65 26C64 31 56 31 50 28Z'), L('#E5485D', ell(50, 28, 3.6))]),
 'sakura': ('櫻花', '#6FA9A0', [
     *[L('#F7B9C8', petal(50, 45, 23, a)) for a in range(0, 360, 72)], *[line(poly([polar(5, a), polar(12, a)], False), '#E0708F', 2.2) for a in range(0, 360, 72)],
     *[flat('#E0708F', ell(*polar(13.4, a), 1.5)) for a in range(0, 360, 72)], L(Y, ell(50, 45, 4), w=2.4)]),
 'maple': ('楓葉', '#F0D08A', [
     line('M50 52L51.6 67', INK, 5.6), L('#E2622E', rnd([(50, 22), (54.4, 31), (60, 28.6), (58.8, 39), (66, 33.4), (67.4, 38), (73.6, 38), (69.4, 45.4), (72, 48.4), (60.4, 54.4), (61.4, 58.6), (50, 56.6),
                                                                   (38.6, 58.6), (39.6, 54.4), (28, 48.4), (30.6, 45.4), (26.4, 38), (32.6, 38), (34, 33.4), (41.2, 39), (40, 28.6), (45.6, 31)], .9)),
     line('M50 31L50 56', '#A83E1E', 2.4), line('M50 54L64.6 42', '#A83E1E', 2.2), line('M50 54L35.4 42', '#A83E1E', 2.2), line('M50 52L51.6 67', '#A83E1E', 2.6)]),
 'icecream': ('冰淇淋', '#7CC4D8', [
     L('#E0A45C', rnd([(38, 44), (62, 44), (50, 70)], 2)), line('M43 47L54.6 60', '#B57A36', 2), line('M57 47L45.4 60', '#B57A36', 2),
     L('#F7A8BC', 'M34.6 43C32 30 40 21.6 50 21.6C60 21.6 68 30 65.4 43C65.4 47.6 59.6 47.4 58.6 44C57.6 49.4 51.4 49.4 50 44.6C48.6 49.4 42.4 49.4 41.4 44C40.4 47.4 34.6 47.6 34.6 43Z'),
     line('M40.4 34C41.6 30.4 44 28.2 47 27.6', CREAM, 3), line('M55 30L57.4 32', '#4C9BD0', 2.6), line('M51 36L54 35', Y, 2.6), line('M59 38L58.4 41', '#3FA287', 2.6), line('M44 39L46 41', '#E5485D', 2.6)]),
 'balloon': ('氣球', '#F2C14E', [
     line('M41 46C42 56 48 60 50 68'), line('M59 46C58 56 52 60 50 68'), line('M50 52L50 68'),
     *[x for cx, cy, c, d in ((38.6, 38, '#4C9BD0', '#A9D6F2'), (61.4, 38, '#3FA287', '#A6E0CD'), (50, 36, '#E5485D', '#FFC2C9')) for x in (
         L(c, rnd([(cx, cy+11), (cx+3, cy+15.4), (cx-3, cy+15.4)], .6), w=2.4), L(c, ell(cx, cy, 10, 12)), line(f'M{n(cx-5)} {n(cy-2)}C{n(cx-5)} {n(cy-5)} {n(cx-3.6)} {n(cy-7)} {n(cx-1.6)} {n(cy-7.8)}', d, 2.6))]]),
 'rocket': ('火箭', '#4B3F8F', [
     flat(Y, 'M44 58C42 65 47 68 50 72C53 68 58 65 56 58Z'), flat('#F58A3C', 'M46.6 58C45.8 62.4 48.6 64.6 50 67C51.4 64.6 54.2 62.4 53.4 58Z'),
     L('#E5485D', 'M41 44C34 47 32 53 32.6 60L42 56Z'), L('#E5485D', 'M59 44C66 47 68 53 67.4 60L58 56Z'),
     L(CREAM, 'M50 19C58.6 25.6 62 36 60.4 48L58 57.6L42 57.6L39.6 48C38 36 41.4 25.6 50 19Z'), flat('#E5485D', 'M50 21C54 24.2 56.8 28 58.4 32.4L41.6 32.4C43.2 28 46 24.2 50 21Z'),
     line('M41.4 33L58.6 33', INK, 2.4), L('#86CFD8', ell(50, 42, 5)), flat('#F2C14E', ell(30, 33, 1.7)), flat('#F2C14E', ell(70, 29, 1.7)), flat(CREAM, ell(69, 42, 1.4)), flat(CREAM, ell(34, 24.6, 1.3))]),
 'egg': ('彩蛋', '#8FC46B', [
     L('#FFF0B8', 'M50 21C60 21 67 36 67 47C67 59 59.6 66.6 50 66.6C40.4 66.6 33 59 33 47C33 36 40 21 50 21Z'),
     line('M37.4 34L43 38.4L48 33.6L53 38.4L58 33.6L62.6 37', '#E5709A', 3.2), line('M34.8 46C40 49.6 45 42.6 50 46C55 49.6 60 42.6 65.2 46', '#4C9BD0', 3.2),
     *[flat('#F58A3C', ell(x, y, 2.2)) for x, y in ((41, 55), (50, 57.4), (59, 55))], line('M42.4 62C47 64 53 64 57.6 62', '#3FA287', 2.6)]),
}

def main():
    data = {'size': 100, 'face': [CX, CY, R], 'metal': METAL, 'frames': FRAMES, 'tops': TOPS,
            'faces': {k: {'color': c, 'art': [crescent(R-1.2, d), *a]} for k, (c, d, a) in KINDS.items()}}
    text = json.dumps(data, ensure_ascii=False, separators=(',', ':'))
    (ROOT/'ios/JuanGo/badges.json').write_text(text)
    # Android 直接放進程式：不用等資源載入，徽章一畫就有
    (ROOT/'android/lib/badge_art.dart').write_text("// tools/badges/build.py 產生，不要手改。和 iOS 的 badges.json 相同\nconst badgeArtJson =\n    r'''" + text + "''';\n")
    pics = {k: {'name': a, 'color': c, 'art': art} for k, (a, c, art) in EVENTS.items()}   # 不放成就徽章的圖：活動的不能和現有的重複
    lib = {'metal': METAL, 'frames': FRAMES, 'tops': TOPS, 'shade': crescent(R-1.2, '')[3], 'digits': DIGITS, 'pics': pics}
    (ROOT/'tools/badges/library.js').write_text('// tools/badges/build.py 產生，不要手改\nvar BADGE_LIB = ' + json.dumps(lib, ensure_ascii=False, separators=(',', ':')) + ';\n' + (ROOT/'tools/badges/compose.js').read_text())
    print(len(text), 'bytes', len(KINDS), '種', len(pics), '張圖庫')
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
