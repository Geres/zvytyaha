#!/usr/bin/env python3
"""Генератор власних текстур «Звитяги» в теплому фентезійному стилі.
Усе малюється з нуля (шум, фігури), без сторонніх зображень.
Запуск: python3 tools/gen_textures.py  ->  godot/data/tex/*.png
"""
import os, numpy as np, cv2

OUT = os.path.join(os.path.dirname(__file__), '..', 'godot', 'data', 'tex')
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)


def tnoise(size, cells, seed):
    """Безшовний шум: випадкова сітка cells×cells, плавно збільшена до size."""
    r = np.random.default_rng(seed)
    g = r.random((cells, cells)).astype(np.float32)
    big = np.tile(g, (3, 3))
    up = cv2.resize(big, (size * 3, size * 3), interpolation=cv2.INTER_CUBIC)
    return up[size:2 * size, size:2 * size]


def fbm(size, base, octaves, seed):
    acc = np.zeros((size, size), np.float32); amp = 1.0; tot = 0
    for o in range(octaves):
        acc += amp * tnoise(size, base * 2 ** o, seed + o); tot += amp; amp *= 0.5
    acc /= tot
    return (acc - acc.min()) / (acc.max() - acc.min() + 1e-6)


def mix(c1, c2, t):
    c1 = np.array(c1, np.float32); c2 = np.array(c2, np.float32)
    return c1 * (1 - t[..., None]) + c2 * t[..., None]


def save(name, img):
    cv2.imwrite(os.path.join(OUT, name), img)


def bgr(c):
    return (int(c[2]), int(c[1]), int(c[0]))


def wrap_line(img, p1, p2, col, th):
    s = img.shape[0]
    for dx in (-s, 0, s):
        for dy in (-s, 0, s):
            cv2.line(img, (p1[0] + dx, p1[1] + dy), (p2[0] + dx, p2[1] + dy), col, th, cv2.LINE_AA)


# ---------- трава ----------
def grass(size=512):
    n = fbm(size, 4, 5, 1); m = fbm(size, 3, 3, 11)
    col = mix((52, 80, 34), (118, 134, 54), n)
    col = col * (1 - 0.35 * m[..., None]) + np.array((128, 112, 62), np.float32) * 0.35 * m[..., None]
    img = np.clip(col[..., ::-1], 0, 255).astype(np.uint8).copy()
    for _ in range(9000):
        x, y = rng.integers(0, size, 2)
        ln = rng.integers(5, 13); ang = rng.normal(-np.pi / 2, 0.45)
        x2 = int(x + np.cos(ang) * ln); y2 = int(y + np.sin(ang) * ln)
        t = rng.random()
        c = mix((30, 52, 22), (150, 160, 72), np.array(t))
        wrap_line(img, (int(x), int(y)), (x2, y2), bgr(c), 1)
    for _ in range(140):  # дрібні квіточки
        x, y = rng.integers(0, size, 2)
        c = [(214, 196, 96), (226, 226, 210), (180, 120, 160)][rng.integers(0, 3)]
        cv2.circle(img, (int(x), int(y)), 1, bgr(c), -1, cv2.LINE_AA)
    img = cv2.GaussianBlur(img, (0, 0), 0.6)
    save('grass.png', img)


# ---------- земля ----------
def dirt(size=512):
    n = fbm(size, 5, 5, 21)
    col = mix((84, 50, 32), (150, 98, 62), n)
    img = np.clip(col[..., ::-1], 0, 255).astype(np.uint8).copy()
    for _ in range(320):
        x, y = rng.integers(0, size, 2); r = int(rng.integers(1, 3))
        v = int(rng.integers(70, 120))
        cv2.ellipse(img, (int(x), int(y)), (r + 1, r), float(rng.random() * 180), 0, 360, (v - 30, v - 10, v), -1, cv2.LINE_AA)
    save('dirt.png', cv2.GaussianBlur(img, (0, 0), 0.7))


# ---------- пергамент ----------
def parchment(size=512):
    n = fbm(size, 4, 6, 31); f = fbm(size, 24, 2, 35)
    col = mix((206, 182, 132), (240, 226, 188), n)
    col -= 14 * f[..., None]
    img = np.clip(col[..., ::-1], 0, 255).astype(np.uint8)
    save('parchment.png', img)
    return img


def wood(w, h, seed=41):
    yy = np.linspace(0, 1, h, dtype=np.float32)[:, None]
    n = cv2.resize(np.random.default_rng(seed).random((h // 8 + 2, 6)).astype(np.float32), (w, h), interpolation=cv2.INTER_CUBIC)
    rings = 0.5 + 0.5 * np.sin((yy * 18 + n * 5) * np.pi)
    col = mix((34, 22, 14), (78, 52, 30), rings * 0.6 + n * 0.4)
    return np.clip(col[..., ::-1], 0, 255).astype(np.uint8).copy()


def gold_frame(img, m, th=3):
    h, w = img.shape[:2]
    band = [(20, 40, 70), (40, 100, 160), (70, 160, 220), (130, 215, 250), (90, 180, 235), (50, 120, 185), (30, 70, 110)][:max(4, th * 2 + 1)]
    for i, c in enumerate(band):
        cc = tuple(c) + ((255,) if img.shape[2] == 4 else ())
        cv2.rectangle(img, (m + i, m + i), (w - 1 - m - i, h - 1 - m - i), cc, 1, cv2.LINE_AA)
    return img


def panel(par):
    s = 192; img = par[:s, :s].copy()
    # потемнілі краї пергаменту
    yy, xx = np.mgrid[0:s, 0:s].astype(np.float32)
    d = np.minimum(np.minimum(xx, s - 1 - xx), np.minimum(yy, s - 1 - yy))
    dark = np.clip(1 - d / 34, 0, 1) ** 1.6
    img = (img.astype(np.float32) * (1 - 0.45 * dark[..., None])).astype(np.uint8)
    rgba = cv2.cvtColor(img, cv2.COLOR_BGR2BGRA)
    gold_frame(rgba, 4, th=3)
    for (cx, cy) in [(14, 14), (s - 15, 14), (14, s - 15), (s - 15, s - 15)]:  # кутові ромби
        pts = np.array([[cx, cy - 9], [cx + 9, cy], [cx, cy + 9], [cx - 9, cy]], np.int32)
        cv2.fillPoly(rgba, [pts], (60, 160, 215, 255), cv2.LINE_AA)
        cv2.polylines(rgba, [pts], True, (30, 80, 120, 255), 1, cv2.LINE_AA)
    rgba[:3, :, 3] = 0; rgba[-3:, :, 3] = 0; rgba[:, :3, 3] = 0; rgba[:, -3:, 3] = 0
    cv2.imwrite(os.path.join(OUT, 'panel.png'), rgba)


def buttons():
    w, h = 160, 56
    base = wood(w, h)
    def make(name, k, sat=1.0, tint=None):
        im = (base.astype(np.float32) * k)
        if tint is not None:
            im = im * 0.55 + np.array(tint, np.float32) * 0.45
        if sat < 1:
            g = im.mean(axis=2, keepdims=True); im = g + (im - g) * sat
        im = np.clip(im, 0, 255).astype(np.uint8)
        grad = np.linspace(1.25, 0.8, h, dtype=np.float32)[:, None, None]
        im = np.clip(im * grad, 0, 255).astype(np.uint8)
        rgba = cv2.cvtColor(im, cv2.COLOR_BGR2BGRA)
        gold_frame(rgba, 0, th=2)
        if sat < 1:
            g = rgba[..., :3].mean(axis=2, keepdims=True); rgba[..., :3] = (g * 0.8 + 40).astype(np.uint8)
        mask = np.zeros((h, w), np.uint8)
        cv2.rectangle(mask, (0, 0), (w - 1, h - 1), 255, -1)
        for (cx, cy) in [(6, 6), (w - 7, 6), (6, h - 7), (w - 7, h - 7)]:
            cv2.rectangle(mask, (cx - 6 if cx < w // 2 else cx + 1, cy - 6 if cy < h // 2 else cy + 1), (cx - 1 if cx < w // 2 else cx + 6, cy - 1 if cy < h // 2 else cy + 6), 0, -1)
            cv2.circle(mask, (cx, cy), 6, 255, -1, cv2.LINE_AA)
        rgba[..., 3] = mask
        cv2.imwrite(os.path.join(OUT, name), rgba)
    make('btn.png', 1.0)
    make('btn_hover.png', 1.35)
    make('btn_pressed.png', 0.9, tint=(150, 70, 30))
    make('btn_disabled.png', 0.9, sat=0.2)


# ---------- камінь ----------
def rock():
    w, h = 180, 140
    img = np.zeros((h, w, 4), np.uint8)
    n = fbm(256, 6, 4, 51)[:h, :w]
    body = np.array([[18, 118], [30, 70], [62, 34], [104, 22], [142, 44], [164, 86], [160, 118], [100, 132], [44, 130]], np.int32)
    top = np.array([[30, 70], [62, 34], [104, 22], [142, 44], [120, 66], [70, 74]], np.int32)
    mask = np.zeros((h, w), np.uint8); cv2.fillPoly(mask, [body], 255, cv2.LINE_AA)
    base = mix((70, 66, 58), (138, 130, 116), n)
    img[..., :3] = np.clip(base[..., ::-1], 0, 255).astype(np.uint8)
    tm = np.zeros((h, w), np.uint8); cv2.fillPoly(tm, [top], 255, cv2.LINE_AA)
    lit = img[..., :3].astype(np.float32) * 1.28 + 10
    img[..., :3] = np.where(tm[..., None] > 0, np.clip(lit, 0, 255), img[..., :3]).astype(np.uint8)
    yy = np.linspace(0, 1, h, dtype=np.float32)[:, None, None]
    img[..., :3] = np.clip(img[..., :3] * (1.05 - 0.4 * yy), 0, 255).astype(np.uint8)
    for _ in range(6):  # тріщини
        x, y = int(rng.integers(40, 150)), int(rng.integers(40, 120))
        cv2.line(img, (x, y), (x + int(rng.integers(-18, 18)), y + int(rng.integers(4, 20))), (70, 72, 76, 255), 1, cv2.LINE_AA)
    moss = fbm(256, 8, 3, 57)[:h, :w] > 0.62
    mm = (moss & (tm > 0))
    img[mm, :3] = (img[mm, :3] * 0.5 + np.array((50, 110, 70)) * 0.5).astype(np.uint8)
    cv2.polylines(img, [body], True, (34, 36, 40, 255), 2, cv2.LINE_AA)
    img[..., 3] = mask
    cv2.imwrite(os.path.join(OUT, 'rock.png'), img)


# ---------- пейзажне тло ----------
def ridge(w, base, amp, seed, rough=6):
    r = np.random.default_rng(seed)
    pts = r.random(rough + 2).astype(np.float32)
    line = cv2.resize(pts[None, :], (w, 1), interpolation=cv2.INTER_CUBIC)[0]
    fine = cv2.resize(r.random(rough * 8).astype(np.float32)[None, :], (w, 1), interpolation=cv2.INTER_CUBIC)[0]
    return (base - amp * line - amp * 0.18 * fine).astype(np.int32)


def landscape(w=1280, h=800, name='bg_battle.png', dusk=False):
    yy = np.linspace(0, 1, h, dtype=np.float32)[:, None]
    top = np.array((104, 146, 196) if not dusk else (70, 74, 120), np.float32)
    hor = np.array((252, 226, 172) if not dusk else (232, 160, 100), np.float32)
    sky = top * (1 - yy) ** 1.2 + hor * (1 - (1 - yy) ** 1.2)
    img = np.repeat(sky[:, None, :], w, axis=1)[..., ::-1].copy()
    cl = cv2.resize(fbm(512, 3, 5, 61), (w, h))
    cl = np.clip((cl - 0.55) * 3, 0, 1) * np.clip(1.2 - yy * 2.2, 0, 1)
    img = img * (1 - 0.6 * cl[..., None]) + np.array((236, 246, 252), np.float32) * 0.6 * cl[..., None]
    img = np.clip(img, 0, 255).astype(np.uint8)
    layers = [(0.42, 120, (168, 170, 190), 71, 5), (0.52, 90, (132, 140, 140), 72, 7), (0.62, 70, (96, 116, 84), 73, 9)]
    if dusk:
        layers = [(a, b, tuple(int(x * 0.8) for x in c), s, r) for a, b, c, s, r in layers]
    for base, amp, c, seed, rough in layers:
        y = ridge(w, int(h * base), amp, seed, rough)
        for x in range(w):
            img[y[x]:, x] = img[y[x]:, x] * 0.15 + np.array(c[::-1]) * 0.85
    # лінія лісу
    tr = np.random.default_rng(81); yb = int(h * 0.7)
    for i in range(260):
        x = int(tr.integers(-10, w + 10)); hh = int(tr.integers(30, 80)); ww = hh // 3
        c = (int(tr.integers(28, 46)), int(tr.integers(52, 72)), int(tr.integers(30, 44)))
        pts = np.array([[x, yb - hh + int(tr.integers(-8, 8))], [x + ww, yb], [x - ww, yb]], np.int32)
        cv2.fillPoly(img, [pts], c, cv2.LINE_AA)
    img[yb:] = (img[yb:].astype(np.float32) * 0.0 + np.array((40, 74, 58), np.float32)).astype(np.uint8)
    g = cv2.imread(os.path.join(OUT, 'grass.png'))
    gt = np.tile(g, (h // 512 + 1, w // 512 + 1, 1))[:h, :w]
    fade = np.clip((yy - 0.69) / 0.04, 0, 1)[:, :, None]
    img = (img * (1 - fade) + gt * 0.85 * fade).astype(np.uint8)
    # повітряна перспектива й віньєтка
    hz = cv2.GaussianBlur(img, (0, 0), 1.2)
    xx = np.linspace(-1, 1, w, dtype=np.float32)[None, :]; y2 = np.linspace(-1, 1, h, dtype=np.float32)[:, None]
    v = np.clip(1 - 0.2 * (xx ** 2 + y2 ** 2), 0.7, 1)[..., None]
    save(name, np.clip(hz * v, 0, 255).astype(np.uint8))


if __name__ == '__main__':
    grass(); dirt(); par = parchment(); panel(par); buttons(); rock()
    landscape(); landscape(name='bg_menu.png', dusk=True)
    print('ok', sorted(os.listdir(OUT)))


# ---------- стиль 2: суцільна місцевість і темний інтерфейс ----------
def ground(w=1024, h=640):
    g = cv2.imread(os.path.join(OUT, 'grass.png')); d = cv2.imread(os.path.join(OUT, 'dirt.png'))
    gt = np.tile(g, (h // 512 + 1, w // 512 + 1, 1))[:h, :w].astype(np.float32)
    dt = np.tile(d, (h // 512 + 1, w // 512 + 1, 1))[:h, :w].astype(np.float32)
    # стежка: звивиста смуга + плями
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    n = cv2.resize(fbm(512, 3, 4, 91), (w, h))
    path = np.abs(yy - (h * 0.5 + 120 * np.sin(xx / w * 3.4 + 0.6) + 80 * (n - 0.5))) / (70 + 50 * n)
    blobs = cv2.resize(fbm(512, 4, 4, 93), (w, h))
    m = np.clip(1.4 - path, 0, 1) + np.clip((blobs - 0.66) * 5, 0, 1)
    m = cv2.GaussianBlur(np.clip(m, 0, 1), (0, 0), 6)[..., None]
    dark = cv2.resize(fbm(512, 3, 3, 95), (w, h))[..., None]
    img = gt * (0.82 + 0.3 * dark) * (1 - m) + dt * 1.05 * m
    # кущики трави вздовж краю стежки
    edge = ((m[..., 0] > 0.15) & (m[..., 0] < 0.45))
    ys, xs = np.nonzero(edge)
    for i in rng.choice(len(ys), size=min(1500, len(ys)), replace=False):
        x, y = int(xs[i]), int(ys[i]); c = mix((40, 70, 26), (130, 150, 60), np.array(rng.random()))
        cv2.line(img, (x, y), (x + int(rng.integers(-3, 4)), y - int(rng.integers(5, 12))), bgr(c), 1, cv2.LINE_AA)
    save('ground.png', np.clip(img, 0, 255).astype(np.uint8))


def charcoal(w, h, seed):
    n = cv2.resize(fbm(256, 4, 5, seed), (w, h))
    col = mix((22, 21, 20), (46, 42, 36), n)
    return np.clip(col[..., ::-1], 0, 255).astype(np.uint8).copy()


def thin_gold(img, m):
    h, w = img.shape[:2]
    a = (255,) if img.shape[2] == 4 else ()
    cv2.rectangle(img, (m, m), (w - 1 - m, h - 1 - m), (60, 130, 190) + a, 1, cv2.LINE_AA)
    cv2.rectangle(img, (m + 1, m + 1), (w - 2 - m, h - 2 - m), (110, 190, 232) + a, 1, cv2.LINE_AA)
    cv2.rectangle(img, (m + 4, m + 4), (w - 5 - m, h - 5 - m), (50, 100, 150) + a, 1, cv2.LINE_AA)


def dark_ui():
    s = 192; p = charcoal(s, s, 101)
    yy = np.linspace(0, 1, s, dtype=np.float32)[:, None, None]
    p = np.clip(p * (1.15 - 0.3 * yy), 0, 255).astype(np.uint8)
    rgba = cv2.cvtColor(p, cv2.COLOR_BGR2BGRA); rgba[..., 3] = 236
    thin_gold(rgba, 2)
    for (cx, cy) in [(s // 2, 3), (s // 2, s - 4)]:
        pts = np.array([[cx - 7, cy], [cx, cy - 4], [cx + 7, cy], [cx, cy + 4]], np.int32)
        cv2.fillPoly(rgba, [pts], (110, 190, 232, 255), cv2.LINE_AA)
    cv2.imwrite(os.path.join(OUT, 'panel_dark.png'), rgba)
    # синя підказка
    t = np.zeros((128, 128, 3), np.float32); yy = np.linspace(0, 1, 128, dtype=np.float32)[:, None, None]
    t[:] = np.array((64, 40, 26), np.float32) * (1 - yy) + np.array((40, 26, 18), np.float32) * yy
    t = cv2.cvtColor(t.astype(np.uint8), cv2.COLOR_BGR2BGRA); t[..., 3] = 240; thin_gold(t, 1)
    cv2.imwrite(os.path.join(OUT, 'tip.png'), t)
    # темні кнопки
    w, h = 160, 52
    def mk(name, top, bot, rim=True, k=1.0):
        yy = np.linspace(0, 1, h, dtype=np.float32)[:, None, None]
        im = (np.array(top, np.float32) * (1 - yy) + np.array(bot, np.float32) * yy) * k
        im = im + (charcoal(w, h, 111).astype(np.float32) - 32) * 0.6
        im = cv2.cvtColor(np.clip(im, 0, 255).astype(np.uint8), cv2.COLOR_BGR2BGRA)
        if rim: thin_gold(im, 0)
        else: cv2.rectangle(im, (0, 0), (w - 1, h - 1), (90, 90, 90, 255), 1, cv2.LINE_AA)
        cv2.imwrite(os.path.join(OUT, name), im)
    mk('dbtn.png', (52, 48, 44), (26, 24, 22))
    mk('dbtn_hover.png', (72, 66, 56), (36, 32, 28))
    mk('dbtn_pressed.png', (120, 70, 36), (70, 40, 20))
    mk('dbtn_disabled.png', (40, 40, 40), (30, 30, 30), rim=False)


if __name__ == '__main__':
    ground(); dark_ui(); print('style2 ok')



# ---------- стиль 3: справжні текстури Poly Haven (CC0) ----------
CC0 = os.path.join(os.path.dirname(__file__), 'cc0')


def ld(n, size=None):
    im = cv2.imread(os.path.join(CC0, n + '_diff_1k.jpg'))
    return cv2.resize(im, (size, size), interpolation=cv2.INTER_AREA) if size else im


def grade(im, sat=1.0, val=1.0, hue=0, warm=0):
    h = cv2.cvtColor(im, cv2.COLOR_BGR2HSV).astype(np.float32)
    h[..., 0] = (h[..., 0] + hue) % 180; h[..., 1] = np.clip(h[..., 1] * sat, 0, 255); h[..., 2] = np.clip(h[..., 2] * val, 0, 255)
    out = cv2.cvtColor(h.astype(np.uint8), cv2.COLOR_HSV2BGR).astype(np.float32)
    out[..., 2] += warm; out[..., 0] -= warm * 0.6
    return np.clip(out, 0, 255).astype(np.uint8)


def tile_to(im, w, h):
    return np.tile(im, (h // im.shape[0] + 1, w // im.shape[1] + 1, 1))[:h, :w]


def cc0_ground(w=1024, h=640):
    # трава: лісова земля (соковита) + трав'яний ґрунт, змішані шумом
    g1 = grade(ld('forrest_ground_01', 512), sat=2.0, val=1.02, hue=5)
    g2 = grade(ld('grass_ground', 512), sat=1.8, val=1.05, hue=7, warm=6)
    mud = grade(ld('brown_mud_leaves_01', 512), sat=1.2, val=0.85)
    path = grade(ld('red_laterite_soil_stones', 512), sat=0.85, val=0.82, warm=4)
    G1, G2, MU, PA = (tile_to(x, w, h).astype(np.float32) for x in (g1, g2, mud, path))
    n = cv2.resize(fbm(512, 3, 4, 201), (w, h))[..., None]
    grass = G1 * n + G2 * (1 - n)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    nn = cv2.resize(fbm(512, 3, 4, 91), (w, h))
    pathd = np.abs(yy - (h * 0.52 + 120 * np.sin(xx / w * 3.4 + 0.6) + 80 * (nn - 0.5))) / (50 + 34 * nn)
    blobs = cv2.resize(fbm(512, 4, 4, 93), (w, h))
    m = np.clip(1.35 - pathd, 0, 1) + np.clip((blobs - 0.76) * 5, 0, 1)
    m = cv2.GaussianBlur(np.clip(m, 0, 1), (0, 0), 5)
    edge = np.clip(1 - np.abs(m - 0.45) / 0.3, 0, 1)[..., None] * 0.7
    m = m[..., None]
    img = grass * (1 - m) + PA * m
    img = img * (1 - edge) + MU * edge
    shade = cv2.resize(fbm(512, 2, 3, 205), (w, h))[..., None]
    img = img * (0.92 + 0.22 * shade)
    save('ground.png', np.clip(img, 0, 255).astype(np.uint8))
    save('dirt.png', grade(ld('rock_face_03', 512), sat=0.8, val=0.7))
    save('grass.png', np.clip(grass[:512, :512], 0, 255).astype(np.uint8))


def cc0_rock():
    w, h = 180, 140
    tex = grade(ld('rock_face_03', 512), sat=0.6, val=0.95)[100:100 + h, 60:60 + w].astype(np.float32)
    body = np.array([[18, 118], [30, 70], [62, 34], [104, 22], [142, 44], [164, 86], [160, 118], [100, 132], [44, 130]], np.int32)
    top = np.array([[30, 70], [62, 34], [104, 22], [142, 44], [120, 66], [70, 74]], np.int32)
    mask = np.zeros((h, w), np.uint8); cv2.fillPoly(mask, [body], 255, cv2.LINE_AA)
    tm = np.zeros((h, w), np.uint8); cv2.fillPoly(tm, [top], 255, cv2.LINE_AA)
    tm = cv2.GaussianBlur(tm, (0, 0), 3).astype(np.float32)[..., None] / 255
    yy = np.linspace(0, 1, h, dtype=np.float32)[:, None, None]
    img = tex * (1.0 - 0.45 * yy) * (1 + 0.35 * tm)
    moss = (fbm(256, 8, 3, 57)[:h, :w] > 0.6)[..., None] * tm
    img = img * (1 - 0.5 * moss) + np.array((40, 100, 60), np.float32) * 0.5 * moss
    out = np.zeros((h, w, 4), np.uint8); out[..., :3] = np.clip(img, 0, 255).astype(np.uint8)
    cv2.polylines(out, [body], True, (30, 32, 34, 255), 2, cv2.LINE_AA)
    out[..., 3] = mask
    cv2.imwrite(os.path.join(OUT, 'rock.png'), out)


def cc0_buttons():
    pl = grade(ld('weathered_brown_planks', 512), sat=0.9, val=0.5)
    w, h = 160, 52
    def mk(name, k, tint=None, gray=False):
        im = cv2.resize(pl[40:40 + 104, 20:20 + 320], (w, h)).astype(np.float32) * k
        if tint is not None:
            im = im * 0.45 + np.array(tint, np.float32) * 0.55
        if gray:
            g = im.mean(axis=2, keepdims=True); im = g * 0.7 + 10
        im = np.clip(im * np.linspace(1.2, 0.75, h, dtype=np.float32)[:, None, None], 0, 255)
        rgba = cv2.cvtColor(np.clip(im, 0, 255).astype(np.uint8), cv2.COLOR_BGR2BGRA)
        if gray:
            cv2.rectangle(rgba, (0, 0), (w - 1, h - 1), (90, 90, 90, 255), 1, cv2.LINE_AA)
        else:
            thin_gold(rgba, 0)
        cv2.imwrite(os.path.join(OUT, name), rgba)
    mk('dbtn.png', 1.0); mk('dbtn_hover.png', 1.4); mk('dbtn_pressed.png', 0.9, tint=(110, 50, 20)); mk('dbtn_disabled.png', 0.7, gray=True)


if __name__ == '__main__' and os.path.isdir(CC0):
    cc0_ground(); cc0_rock(); cc0_buttons(); print('cc0 ok')
