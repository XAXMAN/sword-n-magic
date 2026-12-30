"""Sword n Magic — генерация фоновых картинок для меню (1280x720).

Запуск:  python tools/gen_menu_art.py
Результат: assets/menu/menu_girl.png, menu_boss.png, menu_domain.png, menu_stands.png

Все иллюстрации рисуются кодом (PIL + numpy): градиенты, свечения, силуэты,
аниме-портрет, битва с боссом, домен Годжо и противостояние стендов.
"""
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

W, H = 1280, 720
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
OUT = os.path.join(ROOT, "assets", "menu")


def mixc(c1, c2, t):
    return (int(c1[0] + (c2[0] - c1[0]) * t),
            int(c1[1] + (c2[1] - c1[1]) * t),
            int(c1[2] + (c2[2] - c1[2]) * t))


def gradient(top, bottom, mid=None, gamma=1.0):
    """Вертикальный градиент (при желании трёхцветный)."""
    ys = np.linspace(0.0, 1.0, H) ** gamma
    arr = np.zeros((H, W, 3), dtype=np.float32)
    for i, t in enumerate(ys):
        if mid is not None:
            c = mixc(top, mid, t * 2.0) if t < 0.5 else mixc(mid, bottom, (t - 0.5) * 2.0)
        else:
            c = mixc(top, bottom, t)
        arr[i, :, :] = c
    return Image.fromarray(arr.astype(np.uint8), "RGB").convert("RGBA")


def glow_layer(base, cx, cy, r, color, strength=0.7, blur=None):
    """Радиальное свечение поверх base."""
    lay = Image.new("RGBA", base.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(color[0], color[1], color[2], int(255 * strength)))
    b = blur if blur is not None else r * 0.55
    lay = lay.filter(ImageFilter.GaussianBlur(max(1.0, b)))
    base.alpha_composite(lay)


def blurred_layer(base, draw_fn, blur=14.0):
    """Слой, нарисованный функцией draw_fn(draw), с размытием (дым, боке)."""
    lay = Image.new("RGBA", base.size, (0, 0, 0, 0))
    draw_fn(ImageDraw.Draw(lay))
    lay = lay.filter(ImageFilter.GaussianBlur(blur))
    base.alpha_composite(lay)


def stars(im, n, seed, y_max=None, big=3):
    rnd = random.Random(seed)
    d = ImageDraw.Draw(im)
    ymax = H if y_max is None else y_max
    for _ in range(n):
        x = rnd.uniform(0, W)
        y = rnd.uniform(0, ymax)
        s = rnd.choice((1, 1, 1, 2, 2, big))
        a = rnd.randint(110, 255)
        c = rnd.choice(((255, 255, 255), (210, 230, 255), (255, 240, 210), (200, 190, 255)))
        d.ellipse([x - s, y - s, x + s, y + s], fill=c + (a,))
    return im


def vignette(im, strength=0.78):
    yy, xx = np.mgrid[0:H, 0:W]
    dx = (xx - W / 2.0) / (W / 2.0)
    dy = (yy - H / 2.0) / (H / 2.0)
    r = np.sqrt(dx * dx + dy * dy)
    a = np.clip((r - 0.60) / 0.78, 0.0, 1.0) ** 1.4 * strength * 255.0
    lay = np.zeros((H, W, 4), dtype=np.uint8)
    lay[:, :, 3] = a.astype(np.uint8)
    im.alpha_composite(Image.fromarray(lay, "RGBA"))
    return im


def save(im, name):
    os.makedirs(OUT, exist_ok=True)
    p = os.path.join(OUT, name + ".png")
    im.convert("RGB").save(p)
    return p


# ============================================================ 1. АНИМЕ-ТЯНКА

def anime_eye(d, ex, ey, w, h, side=1):
    """Большой аниме-глаз: белок, радужка с градиентом, блики, ресницы."""
    d.ellipse([ex - w * 0.5, ey - h * 0.5, ex + w * 0.5, ey + h * 0.55], fill=(252, 252, 255, 255))
    ix = ex + side * 1.5
    for i in range(12):
        t = i / 11.0
        c = mixc((28, 66, 132), (112, 226, 240), t)
        y0 = ey - h * 0.47 + i * (h * 0.84 / 11.0)
        ww = w * 0.34 * (1.0 - t * 0.30)
        d.ellipse([ix - ww, y0, ix + ww, y0 + h * 0.22], fill=c + (255,))
    d.ellipse([ix - w * 0.13, ey - h * 0.20, ix + w * 0.13, ey + h * 0.24], fill=(16, 24, 50, 255))
    d.ellipse([ix - w * 0.30, ey - h * 0.40, ix - w * 0.06, ey - h * 0.12], fill=(255, 255, 255, 255))
    d.ellipse([ix + w * 0.08, ey + h * 0.12, ix + w * 0.21, ey + h * 0.27], fill=(232, 250, 255, 235))
    d.line([(ex - w * 0.58, ey - h * 0.32), (ex - w * 0.30, ey - h * 0.58),
            (ex + w * 0.12, ey - h * 0.63), (ex + w * 0.52, ey - h * 0.40)],
           fill=(30, 20, 44, 255), width=9, joint="curve")
    d.line([(ex + side * w * 0.40, ey - h * 0.46), (ex + side * w * 0.66, ey - h * 0.64)],
           fill=(30, 20, 44, 255), width=6)
    d.arc([ex - w * 0.44, ey - h * 0.32, ex + w * 0.46, ey + h * 0.62], 20, 160,
          fill=(126, 84, 104, 220), width=3)


def girl_bg(rnd):
    """Ночное небо с луной — фон для портрета."""
    im = gradient((10, 9, 28), (44, 24, 62), mid=(28, 16, 50))
    glow_layer(im, 980, 190, 230, (255, 246, 206), 0.5, blur=95)
    d = ImageDraw.Draw(im)
    d.ellipse([872, 82, 1088, 298], fill=(250, 244, 210, 255))
    d.ellipse([884, 94, 1076, 286], fill=(255, 252, 230, 255))
    for (mx, my, mr) in [(948, 158, 17), (1012, 212, 23), (966, 234, 12), (1022, 148, 13)]:
        d.ellipse([mx - mr, my - mr, mx + mr, my + mr], fill=(238, 230, 196, 150))
    stars(im, 460, 11, y_max=540)
    blurred_layer(im, lambda dd: [dd.ellipse([x - 190, y - 26, x + 190, y + 26], fill=(90, 70, 140, 60))
                                  for (x, y) in [(260, 470), (1020, 420), (700, 520)]], blur=26)
    return im


def girl_body(im):
    """Портрет аниме-тянки: объёмные волосы, лицо, глаза, матроска, бант."""
    d = ImageDraw.Draw(im)
    cx, cy = 520, 330
    skin = (255, 228, 210, 255)
    skin_sh = (228, 180, 166, 255)
    hair_d = (38, 22, 60, 255)
    hair_m = (66, 40, 100, 255)
    hair_l = (136, 94, 186, 255)
    hair_s = (52, 31, 82, 255)

    # --- задняя масса волос (мягкие эллипсы → «тяжёлые» длинные волосы)
    d.ellipse([cx - 224, cy - 214, cx + 224, cy + 136], fill=hair_d)
    d.ellipse([cx - 244, cy - 50, cx + 244, 940], fill=hair_d)
    d.ellipse([cx - 182, cy - 182, cx + 182, cy + 118], fill=hair_m)
    d.ellipse([cx - 198, cy - 16, cx + 198, 900], fill=hair_m)
    for i in range(-6, 7):
        x0 = cx + i * 30
        col = (104, 70, 152, 255) if i % 2 == 0 else hair_s
        d.line([(x0, cy + 60), (x0 + i * 5.0, 715)], fill=col, width=5)

    # --- плечи и блузка (скруглённые, подняты к подбородку)
    d.ellipse([cx - 232, 566, cx - 118, 720], fill=(238, 230, 248, 255))
    d.ellipse([cx + 118, 566, cx + 232, 720], fill=(238, 230, 248, 255))
    d.polygon([(cx - 176, 580), (cx - 70, 524), (cx + 70, 524), (cx + 176, 580),
               (cx + 186, 720), (cx - 186, 720)], fill=(248, 243, 253, 255))
    d.polygon([(cx - 186, 720), (cx - 120, 580), (cx - 62, 720)], fill=(214, 206, 236, 255))
    # шея (короткая) и тень под подбородком
    d.polygon([(cx - 25, 446), (cx + 25, 446), (cx + 32, 560), (cx - 32, 560)], fill=skin_sh)
    # матроска
    d.polygon([(cx - 122, 564), (cx - 42, 528), (cx, 598), (cx + 42, 528), (cx + 126, 564),
               (cx + 82, 624), (cx - 78, 624)], fill=(72, 102, 186, 255))
    d.polygon([(cx - 100, 568), (cx - 42, 542), (cx, 592), (cx + 42, 542), (cx + 104, 568),
               (cx + 70, 602), (cx - 66, 602)], fill=(122, 152, 230, 255))
    d.line([(cx - 100, 568), (cx - 42, 542), (cx, 592), (cx + 42, 542), (cx + 104, 568)],
           fill=(236, 242, 255, 255), width=4, joint="curve")
    d.polygon([(cx - 50, 590), (cx, 612), (cx - 8, 688), (cx - 66, 660)], fill=(228, 60, 98, 255))
    d.polygon([(cx + 50, 590), (cx, 612), (cx + 8, 688), (cx + 66, 660)], fill=(198, 42, 80, 255))
    d.ellipse([cx - 18, 596, cx + 18, 628], fill=(255, 104, 136, 255))
    d.ellipse([cx - 9, 604, cx - 1, 616], fill=(255, 190, 206, 255))

    # --- лицо
    d.polygon([(cx - 96, cy - 44), (cx - 90, cy + 30), (cx - 52, cy + 96), (cx, cy + 122),
               (cx + 52, cy + 96), (cx + 90, cy + 30), (cx + 96, cy - 44), (cx + 74, cy - 124),
               (cx, cy - 152), (cx - 74, cy - 124)], fill=skin)
    d.ellipse([cx - 66, cy - 122, cx + 66, cy - 56], fill=(255, 238, 224, 255))
    # тень от чёлки на лбу
    d.polygon([(cx - 88, cy - 96), (cx - 62, cy - 34), (cx - 30, cy - 76), (cx, cy - 30),
               (cx + 34, cy - 78), (cx + 66, cy - 32), (cx + 88, cy - 98), (cx, cy - 128)],
              fill=(240, 200, 192, 255))
    anime_eye(d, cx - 46, cy + 10, 66, 64, -1)
    anime_eye(d, cx + 46, cy + 10, 66, 64, 1)
    d.line([(cx - 82, cy - 40), (cx - 54, cy - 50), (cx - 24, cy - 42)], fill=(58, 34, 84, 255),
           width=6, joint="curve")
    d.line([(cx + 82, cy - 40), (cx + 54, cy - 50), (cx + 24, cy - 42)], fill=(58, 34, 84, 255),
           width=6, joint="curve")
    blurred_layer(im, lambda dd: [dd.ellipse([x - 28, cy + 44, x + 28, cy + 66],
                                             fill=(255, 128, 138, 130)) for x in (cx - 64, cx + 64)],
                  blur=10)
    d = ImageDraw.Draw(im)
    d.line([(cx - 1, cy + 50), (cx + 3, cy + 60)], fill=(214, 150, 130, 255), width=3)
    d.arc([cx - 20, cy + 68, cx + 20, cy + 98], 20, 160, fill=(196, 86, 104, 255), width=5)
    d.ellipse([cx - 12, cy + 82, cx + 12, cy + 94], fill=(226, 120, 130, 255))
    return im


def girl_front(im):
    """Чёлка, боковые пряди, блики, заколка-полумесяц и лепестки поверх портрета."""
    d = ImageDraw.Draw(im)
    cx, cy = 520, 330
    hair_d = (38, 22, 60, 255)
    hair_m = (66, 40, 100, 255)
    hair_l = (136, 94, 186, 255)
    hair_s = (52, 31, 82, 255)

    # --- боковые пряди, обрамляющие лицо
    d.ellipse([cx - 148, cy - 110, cx - 82, cy + 230], fill=hair_m)
    d.ellipse([cx + 82, cy - 110, cx + 148, cy + 230], fill=hair_d)
    d.ellipse([cx - 136, cy - 10, cx - 104, cy + 180], fill=(112, 78, 162, 255))
    # --- чёлка: мягкая «шапка» + острые пряди (без жёсткой горизонтальной кромки)
    d.ellipse([cx - 124, cy - 196, cx + 124, cy - 78], fill=hair_m)
    for (x0, x1, tipx, tipy) in [(-124, -86, -118, -44), (-98, -56, -74, -24),
                                 (-64, -26, -46, -52), (-24, 24, 0, -20),
                                 (26, 64, 46, -50), (56, 98, 74, -22),
                                 (86, 124, 118, -44)]:
        d.polygon([(cx + x0, cy - 118), (cx + x1, cy - 118), (cx + tipx, cy + tipy)], fill=hair_m)
    d.polygon([(cx - 62, cy - 150), (cx - 36, cy - 66), (cx - 22, cy - 132)], fill=hair_s)
    d.polygon([(cx + 24, cy - 148), (cx + 54, cy - 64), (cx + 64, cy - 134)], fill=hair_s)
    # --- мягкие блики на волосах (внутри силуэта, через размытый слой)
    blurred_layer(im, lambda dd: [dd.ellipse([cx - 104, cy - 178, cx - 36, cy - 142], fill=(120, 84, 172)),
                                  dd.ellipse([cx + 22, cy - 182, cx + 92, cy - 148], fill=(120, 84, 172))],
                  blur=7)
    d = ImageDraw.Draw(im)
    d.arc([cx - 140, cy + 30, cx - 96, cy + 240], 255, 15, fill=hair_l, width=7)
    d.arc([cx + 96, cy + 40, cx + 140, cy + 250], 190, 290, fill=(98, 68, 140, 255), width=7)
    # --- лунный контровой свет справа
    glow_layer(im, cx + 190, cy - 30, 160, (150, 214, 255), 0.28, blur=70)
    d = ImageDraw.Draw(im)
    # --- заколка-полумесяц
    d.ellipse([cx - 176, cy - 190, cx - 108, cy - 122], fill=(255, 214, 96, 255))
    d.ellipse([cx - 166, cy - 184, cx - 108, cy - 126], fill=(48, 30, 76, 255))
    d.ellipse([cx - 162, cy - 190, cx - 150, cy - 178], fill=(255, 248, 208, 255))
    # --- лепестки сакуры
    rnd = random.Random(21)
    for _ in range(40):
        px = rnd.uniform(0, W)
        py = rnd.uniform(60, H - 20)
        s = rnd.uniform(4, 11)
        c = rnd.choice(((255, 176, 208), (255, 150, 190), (255, 208, 224), (246, 168, 214)))
        d.ellipse([px - s, py - s * 0.62, px + s, py + s * 0.62], fill=c + (rnd.randint(120, 210),))
    blurred_layer(im, lambda dd: [dd.ellipse([x - rr, y - rr, x + rr, y + rr], fill=c + (70,))
                                  for (x, y, rr, c) in [(900, 560, 46, (255, 190, 220)),
                                                        (1090, 430, 30, (150, 220, 255)),
                                                        (150, 590, 40, (255, 200, 150)),
                                                        (700, 640, 34, (190, 160, 255))]], blur=10)
    return im


def menu_girl():
    im = girl_bg(random.Random(7))
    im = girl_body(im)
    im = girl_front(im)
    vignette(im, 0.62)
    return save(im, "menu_girl")


# ============================================================ 2. БИТВА С БОССОМ

def boss_background():
    """Огненный закат, скалы и дракон-босс."""
    im = gradient((14, 8, 22), (86, 28, 18), mid=(40, 14, 30))
    glow_layer(im, 900, 330, 320, (255, 120, 40), 0.34, blur=150)
    glow_layer(im, 430, 380, 260, (90, 150, 255), 0.20, blur=140)
    stars(im, 130, 5, y_max=330)
    d = ImageDraw.Draw(im)
    d.polygon([(0, 560), (180, 470), (330, 540), (520, 450), (700, 550), (900, 480),
               (1080, 560), (1280, 500), (1280, 720), (0, 720)], fill=(26, 14, 26, 255))
    d.polygon([(0, 620), (260, 540), (470, 610), (760, 530), (1000, 620), (1280, 580),
               (1280, 720), (0, 720)], fill=(18, 9, 18, 255))
    dk = (24, 10, 20, 255)
    d.polygon([(1040, 200), (880, 120), (760, 60), (860, 170), (960, 250)], fill=(32, 12, 22, 255))
    d.polygon([(1100, 250), (1280, 120), (1280, 250), (1180, 320)], fill=(30, 12, 22, 255))
    d.polygon([(880, 330), (1010, 250), (1120, 300), (1128, 380), (1020, 330), (930, 430),
               (900, 560), (1010, 640), (1120, 700), (1280, 700), (1280, 520), (1150, 470),
               (1000, 480), (930, 420)], fill=dk)
    d.polygon([(1000, 250), (1060, 180), (1090, 250)], fill=(40, 14, 24, 255))
    d.polygon([(1112, 330), (1136, 250), (1150, 336)], fill=(40, 14, 24, 255))
    d.polygon([(940, 330), (900, 270), (966, 312)], fill=(40, 14, 24, 255))
    d.polygon([(900, 350), (1000, 330), (990, 362), (906, 372)], fill=(255, 150, 60, 255))
    for i in range(7):
        d.polygon([(906 + i * 13, 336), (912 + i * 13, 326), (918 + i * 13, 336)], fill=(250, 236, 200, 255))
    # контровый свет по морде и шее + большой рог
    d.polygon([(1012, 252), (1100, 148), (1064, 246)], fill=(48, 16, 26, 255))
    d.line([(884, 330), (1006, 258), (1122, 302)], fill=(255, 150, 60, 130), width=5)
    d.line([(898, 356), (884, 424), (914, 520), (1012, 622)], fill=(255, 120, 50, 90), width=6)
    glow_layer(im, 950, 350, 70, (255, 160, 50), 0.55, blur=34)
    glow_layer(im, 1020, 306, 26, (255, 220, 90), 0.95, blur=12)
    d = ImageDraw.Draw(im)
    d.ellipse([1010, 298, 1030, 314], fill=(255, 244, 170, 255))
    d.ellipse([1016, 302, 1026, 311], fill=(180, 40, 10, 255))
    d.polygon([(760, 60), (860, 170), (800, 210), (700, 150)], fill=(28, 11, 20, 255))
    d.line([(760, 60), (800, 210)], fill=(60, 18, 26, 255), width=6)
    d.line([(860, 170), (800, 210)], fill=(60, 18, 26, 255), width=6)
    return im


def boss_heroes(im):
    """Силуэты героев с оружием, энергетические разрезы, взрыв и искры."""
    d = ImageDraw.Draw(im)
    sil = (10, 8, 16, 255)

    def hero_sil(x, base, h, weapon=None, glow=None, coat=False):
        hd = h * 0.125
        head_cy = base - h + hd
        d.polygon([(x - h * 0.12, base), (x - h * 0.02, base), (x - h * 0.03, base - h * 0.46),
                   (x - h * 0.16, base - h * 0.46)], fill=sil)
        d.polygon([(x + h * 0.02, base), (x + h * 0.13, base), (x + h * 0.16, base - h * 0.46),
                   (x + h * 0.03, base - h * 0.46)], fill=sil)
        d.polygon([(x - h * 0.17, base - h * 0.44), (x + h * 0.17, base - h * 0.44),
                   (x + h * 0.20, base - h * 0.74), (x + h * 0.11, base - h * 0.87),
                   (x - h * 0.11, base - h * 0.87), (x - h * 0.20, base - h * 0.74)], fill=sil)
        if coat:
            d.polygon([(x - h * 0.21, base - h * 0.74), (x - h * 0.37, base - h * 0.24),
                       (x - h * 0.14, base - h * 0.40)], fill=sil)
        d.polygon([(x - h * 0.20, base - h * 0.80), (x - h * 0.30, base - h * 0.58),
                   (x - h * 0.22, base - h * 0.46), (x - h * 0.13, base - h * 0.66)], fill=sil)
        d.polygon([(x + h * 0.20, base - h * 0.80), (x + h * 0.30, base - h * 0.92),
                   (x + h * 0.34, base - h * 0.82), (x + h * 0.22, base - h * 0.68)], fill=sil)
        d.ellipse([x - hd, head_cy - hd, x + hd, head_cy + hd], fill=sil)
        if weapon is not None:
            weapon(x, base, h)
        if glow is not None:
            glow_layer(im, x + h * 0.30, base - h * 0.84, h * 0.30, glow, 0.5, blur=h * 0.15)

    def w_warrior(x, base, h):
        d.line([(x + h * 0.30, base - h * 0.90), (x + h * 0.58, base - h * 1.34)],
               fill=(232, 238, 250, 255), width=12)
        d.line([(x + h * 0.30, base - h * 0.90), (x + h * 0.36, base - h * 0.80)],
               fill=(120, 90, 60, 255), width=14)
        d.line([(x + h * 0.24, base - h * 0.86), (x + h * 0.37, base - h * 0.95)],
               fill=(232, 190, 80, 255), width=8)

    def w_escanor(x, base, h):
        d.line([(x + h * 0.26, base - h * 0.70), (x + h * 0.54, base - h * 1.42)],
               fill=(112, 82, 38, 255), width=12)
        d.polygon([(x + h * 0.46, base - h * 1.56), (x + h * 0.90, base - h * 1.34),
                   (x + h * 0.82, base - h * 0.96), (x + h * 0.50, base - h * 1.10)],
                  fill=(255, 200, 70, 255))
        d.polygon([(x + h * 0.52, base - h * 1.48), (x + h * 0.84, base - h * 1.32),
                   (x + h * 0.78, base - h * 1.04), (x + h * 0.55, base - h * 1.15)],
                  fill=(255, 240, 170, 255))
        glow_layer(im, x + h * 0.66, base - h * 1.28, h * 0.34, (255, 210, 90), 0.65, blur=h * 0.16)

    hero_sil(170, 620, 260, w_warrior, coat=True)
    hero_sil(345, 632, 240, w_escanor, coat=True)
    hero_sil(500, 620, 252, None, glow=(110, 220, 255))
    d = ImageDraw.Draw(im)

    # --- энергетические разрезы: плавные дуги от героев к дракону
    for (bx, by, bw, bh, a0, a1, col, wdt) in [
        (120, 300, 940, 620, -104, -34, (140, 226, 255), 15),
        (220, 360, 900, 560, -96, -26, (255, 214, 96), 13),
        (330, 430, 820, 500, -84, -16, (255, 120, 190), 11),
    ]:
        glow_layer(im, bx + bw * 0.62, by + bh * 0.42, 300, col, 0.22, blur=110)
        d = ImageDraw.Draw(im)
        d.arc([bx, by, bx + bw, by + bh], a0, a1, fill=col + (235,), width=wdt)
        d.arc([bx, by, bx + bw, by + bh], a0, a1, fill=(255, 255, 255, 240), width=max(3, wdt // 3))

    # --- взрыв у груди дракона: мягкие лучи + яркое ядро
    def rays(dd):
        for i in range(11):
            a = math.tau * i / 11.0 + 0.33
            r0 = 46 + 12 * (i % 3)
            r1 = r0 + 150 + 40 * (i % 2)
            dd.line([(940 + math.cos(a) * r0, 360 + math.sin(a) * r0),
                     (940 + math.cos(a) * r1, 360 + math.sin(a) * r1)],
                    fill=(255, 214, 130, 150), width=16)
    blurred_layer(im, rays, blur=10)
    glow_layer(im, 940, 360, 120, (255, 214, 130), 0.85, blur=46)
    glow_layer(im, 940, 360, 46, (255, 250, 220), 0.95, blur=18)
    d = ImageDraw.Draw(im)

    rnd = random.Random(33)
    for _ in range(230):
        x = rnd.uniform(0, W)
        y = rnd.uniform(80, H)
        s = rnd.uniform(1.5, 5.0)
        c = rnd.choice(((255, 190, 90), (255, 130, 60), (255, 230, 160)))
        d.ellipse([x - s, y - s, x + s, y + s], fill=c + (rnd.randint(90, 230),))
    blurred_layer(im, lambda dd: [dd.ellipse([x - rr, y - rr * 0.55, x + rr, y + rr * 0.55],
                                             fill=(40, 20, 26, 120))
                                  for (x, y, rr) in [(240, 660, 150), (640, 700, 190),
                                                     (1040, 660, 170)]], blur=30)
    return im


def menu_boss():
    im = boss_background()
    im = boss_heroes(im)
    vignette(im, 0.72)
    return save(im, "menu_boss")


# ============================================================ 3. ДОМЕН ГОДЖО

def menu_domain():
    im = gradient((4, 6, 22), (16, 24, 64), mid=(8, 12, 44))
    glow_layer(im, 640, 330, 360, (70, 120, 255), 0.34, blur=170)
    glow_layer(im, 640, 330, 210, (160, 220, 255), 0.30, blur=110)
    stars(im, 520, 77)
    d = ImageDraw.Draw(im)
    cxm, cym = 640, 330
    for i, rr in enumerate((520, 450, 380, 310, 250, 190, 130)):
        d.ellipse([cxm - rr, cym - rr * 0.62, cxm + rr, cym + rr * 0.62],
                  outline=(150, 200, 255, 110 - i * 12), width=3)
    rnd = random.Random(5)
    for _ in range(90):
        a = rnd.uniform(0, math.tau)
        rr = rnd.uniform(120, 520)
        x = cxm + math.cos(a) * rr
        y = cym + math.sin(a) * rr * 0.62
        s = rnd.uniform(1.0, 3.4)
        d.ellipse([x - s, y - s, x + s, y + s], fill=(210, 235, 255, rnd.randint(100, 220)))
    pts = []
    for i in range(0, 361, 2):
        t = math.radians(i)
        den = 1.0 + math.sin(t) ** 2
        pts.append((cxm + 250 * math.cos(t) / den, cym + 250 * math.sin(t) * math.cos(t) / den))
    for wdt, col in ((46, (80, 140, 255, 90)), (26, (170, 212, 255, 170)), (11, (255, 255, 255, 240))):
        d.line(pts, fill=col, width=wdt, joint="curve")
    for i in range(36):
        a = math.tau * i / 36.0
        r0 = 210 + 26 * math.sin(i * 1.3)
        d.line([(cxm + math.cos(a) * r0, cym + math.sin(a) * r0 * 0.86),
                (cxm + math.cos(a) * 700, cym + math.sin(a) * 700 * 0.86)],
               fill=(180, 220, 255, 45), width=4)
    for col_x in range(120, 1180, 86):
        for row in range(6):
            gx = col_x + rnd.uniform(-10, 10)
            gy = 60 + row * 26 + rnd.uniform(-6, 6)
            if rnd.random() < 0.55:
                d.rectangle([gx, gy, gx + rnd.randint(14, 30), gy + 6],
                            fill=(150, 200, 255, rnd.randint(40, 110)))
    dk = (8, 10, 26, 255)
    bx, by = 640, 720
    d.polygon([(bx - 150, by), (bx - 104, by - 170), (bx - 46, by - 232), (bx + 46, by - 232),
               (bx + 108, by - 170), (bx + 156, by)], fill=dk)
    d.polygon([(bx - 34, by - 232), (bx + 34, by - 232), (bx + 28, by - 300), (bx - 28, by - 300)], fill=dk)
    d.ellipse([bx - 52, by - 380, bx + 52, by - 276], fill=(12, 12, 30, 255))
    hair = (236, 242, 255, 255)
    d.polygon([(bx - 54, by - 352), (bx - 30, by - 412), (bx - 6, by - 366), (bx + 16, by - 420),
               (bx + 40, by - 362), (bx + 58, by - 398), (bx + 56, by - 336), (bx + 30, by - 316),
               (bx - 30, by - 316), (bx - 56, by - 336)], fill=hair)
    d.polygon([(bx - 52, by - 330), (bx + 52, by - 330), (bx + 50, by - 300), (bx - 50, by - 300)],
              fill=(10, 12, 22, 255))
    glow_layer(im, bx, by - 316, 60, (120, 190, 255), 0.34, blur=34)
    glow_layer(im, bx, by - 150, 190, (90, 150, 255), 0.26, blur=90)
    vignette(im, 0.66)
    return save(im, "menu_domain")


# ============================================================ 4. СТЕНДЫ

def stand_figure(im, x, base, h, col, trim, glow_col):
    """Гигантский силуэт стенда: плечи, торс, голова с рогами, горящие глаза."""
    d = ImageDraw.Draw(im)
    w = h * 0.62
    d.polygon([(x - w * 0.52, base), (x - w * 0.46, base - h * 0.34), (x - w * 0.34, base - h * 0.58),
               (x - w * 0.30, base - h * 0.80), (x - w * 0.14, base - h * 0.94), (x, base - h),
               (x + w * 0.14, base - h * 0.94), (x + w * 0.30, base - h * 0.80),
               (x + w * 0.34, base - h * 0.58), (x + w * 0.46, base - h * 0.34),
               (x + w * 0.52, base)], fill=col)
    d.ellipse([x - h * 0.10, base - h * 1.08, x + h * 0.10, base - h * 0.88], fill=col)
    d.polygon([(x - h * 0.10, base - h * 1.04), (x - h * 0.20, base - h * 1.26),
               (x - h * 0.04, base - h * 1.08)], fill=col)
    d.polygon([(x + h * 0.10, base - h * 1.04), (x + h * 0.20, base - h * 1.26),
               (x + h * 0.04, base - h * 1.08)], fill=col)
    for sx in (-1, 1):
        d.ellipse([x + sx * h * 0.045 - 7, base - h * 1.0 - 5, x + sx * h * 0.045 + 7, base - h * 1.0 + 5],
                  fill=trim)
    for sx in (-1, 1):
        glow_layer(im, x + sx * h * 0.045, base - h * 1.0, 26, glow_col, 0.8, blur=14)
    d = ImageDraw.Draw(im)
    for i in range(5):
        d.line([(x - w * 0.26 + i * w * 0.10, base - h * 0.78),
                (x - w * 0.10 + i * w * 0.10, base - h * 0.36)], fill=trim, width=5)
        d.line([(x + w * 0.10 - i * w * 0.10, base - h * 0.78),
                (x - w * 0.06 - i * w * 0.10, base - h * 0.36)], fill=trim, width=2)
    d.polygon([(x - h * 0.055, base - h * 0.80), (x + h * 0.055, base - h * 0.80),
               (x, base - h * 0.60)], fill=trim)
    return im


def stands_background():
    """Диагональный раскол фона: золото слева, багрец справа."""
    yy, xx = np.mgrid[0:H, 0:W]
    split = (xx + (H - yy) * 0.45) / (W + H * 0.45)
    arr = np.zeros((H, W, 3), dtype=np.float32)
    ys = np.linspace(0.0, 1.0, H)[:, None]
    k = np.clip((xx / float(W) - split) * 22.0 + 0.5, 0.0, 1.0)
    cg = np.stack([96 + 80 * (1 - ys), 70 + 50 * (1 - ys), 10 + 20 * (1 - ys)], axis=-1)
    cr = np.stack([120 + 60 * (1 - ys), 10 + 14 * (1 - ys), 30 + 26 * (1 - ys)], axis=-1)
    kk = k[:, :, None]
    arr = cg * (1.0 - kk) + cr * kk
    im = Image.fromarray(arr.astype(np.uint8), "RGB").convert("RGBA")
    glow_layer(im, 240, 520, 340, (255, 220, 110), 0.45, blur=170)
    glow_layer(im, 1040, 520, 340, (255, 60, 100), 0.45, blur=170)
    stars(im, 160, 13, y_max=380, big=2)
    return im


def menu_stands():
    im = stands_background()
    d = ImageDraw.Draw(im)
    # --- часы «ЗА ВАРУДО» слева вверху
    clx, cly = 250, 170
    d.ellipse([clx - 120, cly - 120, clx + 120, cly + 120], fill=(26, 22, 10, 255),
              outline=(255, 214, 96, 255), width=9)
    d.ellipse([clx - 98, cly - 98, clx + 98, cly + 98], outline=(255, 230, 150, 200), width=3)
    for i in range(12):
        a = math.tau * i / 12.0
        r0 = 86 if i % 3 else 76
        d.line([(clx + math.cos(a) * r0, cly + math.sin(a) * r0),
                (clx + math.cos(a) * 96, cly + math.sin(a) * 96)],
               fill=(255, 230, 150, 230), width=5 if i % 3 == 0 else 3)
    d.line([(clx, cly), (clx + 46, cly - 62)], fill=(255, 246, 206, 255), width=8)
    d.line([(clx, cly), (clx - 64, cly + 22)], fill=(255, 214, 96, 255), width=6)
    d.ellipse([clx - 9, cly - 9, clx + 9, cly + 9], fill=(255, 246, 206, 255))
    # --- стенд «Мир» и Дио
    im = stand_figure(im, 330, 660, 420, (40, 32, 12, 255), (255, 214, 96, 230), (255, 220, 110))
    d = ImageDraw.Draw(im)
    d.polygon([(190, 700), (206, 520), (250, 470), (300, 476), (336, 520), (350, 700)],
              fill=(20, 16, 8, 255))
    d.ellipse([244, 392, 312, 470], fill=(24, 18, 10, 255))
    d.polygon([(250, 400), (262, 356), (292, 348), (312, 372), (306, 402), (270, 392)],
              fill=(255, 214, 96, 255))
    # --- стенд «Кинг Кримсон» и Диаволо
    im = stand_figure(im, 950, 660, 420, (44, 8, 20, 255), (255, 90, 120, 220), (255, 70, 100))
    d = ImageDraw.Draw(im)
    d.polygon([(930, 700), (946, 520), (990, 470), (1040, 476), (1076, 520), (1090, 700)],
              fill=(24, 6, 14, 255))
    d.ellipse([984, 392, 1052, 470], fill=(28, 8, 16, 255))
    d.polygon([(988, 398), (1004, 360), (1040, 358), (1054, 392), (1040, 414), (996, 410)],
              fill=(255, 70, 100, 255))
    # --- разлом между стендами
    d.line([(700, 720), (1010, 0)], fill=(255, 240, 220, 90), width=26)
    d.line([(700, 720), (1010, 0)], fill=(255, 255, 255, 220), width=6)
    rnd = random.Random(99)
    for _ in range(160):
        x = rnd.uniform(0, W)
        y = rnd.uniform(0, H)
        s = rnd.uniform(1.5, 4.5)
        left = x < 700 + (H - y) * 0.43
        c = (255, 220, 120) if left else (255, 90, 130)
        d.ellipse([x - s, y - s, x + s, y + s], fill=c + (rnd.randint(80, 200),))
    vignette(im, 0.7)
    return save(im, "menu_stands")


def main():
    for fn in (menu_girl, menu_boss, menu_domain, menu_stands):
        p = fn()
        print("menu art:", os.path.basename(p), os.path.getsize(p) // 1024, "KB")


if __name__ == "__main__":
    main()
