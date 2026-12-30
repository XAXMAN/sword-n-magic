"""Sword n Magic — процедурная генерация спрайтов (PIL), стиль PIXEL ART.

Запуск:  python tools/gen_sprites.py
Результат: assets/sprites/*.png, assets/props/*.png, assets/fx/*.png, assets/icons/*.png

Как это работает:
  1. Персонажи рисуются кодом в 4x-суперсэмплинге (векторно, с обводкой).
  2. Готовое изображение уменьшается до низкого разрешения (48x48 и т.п.),
     палитра квантуется (единая на все кадры) и результат увеличивается
     NEAREST-ом в 2 раза — получается чёткий пиксель-арт.
  3. Спрайты героев — полоса из 8 кадров (0-3 ходьба, 4 стойка, 5-6 удар,
     7 подготовка способности), мобы/боссы/призывы — полоса из 4 кадров.
"""
import math
import os
import random

from PIL import Image, ImageChops, ImageDraw, ImageFilter

UP = 2            # увеличение пикселя в файле (low-res * UP)
PIXEL_COLORS = 30  # цветов в палитре одного спрайта
SPR_FRAMES = 4     # кадров анимации у спрайтов из assets/sprites (мобы/боссы/призывы)
HERO_FRAMES = 8    # кадров у героев (см. описание выше)


S = 4  # суперсэмплинг
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
DIR_SPR = os.path.join(ROOT, "assets", "sprites")
DIR_PROP = os.path.join(ROOT, "assets", "props")
DIR_FX = os.path.join(ROOT, "assets", "fx")
DIR_ICON = os.path.join(ROOT, "assets", "icons")

OUTLINE = (18, 14, 24, 255)


def C4(hexstr):
    """#rrggbb -> (r,g,b,255)"""
    h = hexstr.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), 255)


def shade(col, k):
    """k<1 темнее, k>1 светлее."""
    r, g, b = col[0], col[1], col[2]
    if k <= 1.0:
        return (int(r * k), int(g * k), int(b * k), col[3] if len(col) > 3 else 255)
    t = k - 1.0
    return (min(255, int(r + (255 - r) * t)), min(255, int(g + (255 - g) * t)),
            min(255, int(b + (255 - b) * t)), col[3] if len(col) > 3 else 255)


# ================================================================== PIXEL-ART
# --- геометрия кадров анимации -------------------------------------------

def _affine_scale(im, sx, sy, ay=0.9):
    """Масштаб вокруг точки (центр по X, ay по Y) — «приседание/вытягивание»."""
    w, h = im.size
    ax = w * 0.5
    ayy = h * ay
    a = 1.0 / sx
    e = 1.0 / sy
    return im.transform((w, h), Image.AFFINE, (a, 0, ax - ax * a, 0, e, ayy - ayy * e),
                        resample=Image.BICUBIC)


def _shift(im, dx, dy):
    """Сдвиг содержимого без заворачивания краёв."""
    return im.transform(im.size, Image.AFFINE, (1, 0, -dx, 0, 1, -dy), resample=Image.BICUBIC)


def _rot(im, deg, cx, cy):
    if abs(deg) < 0.01:
        return im
    return im.rotate(deg, resample=Image.BICUBIC, center=(cx, cy))


def add_outline_img(im, color=OUTLINE, r=2.0, s=1):
    """Контурная обводка для произвольного RGBA-изображения (как Cv.outline)."""
    a = im.split()[3]
    acc = Image.new("L", im.size, 0)
    steps = 16
    rr = r * s
    for i in range(steps):
        ang = 2 * math.pi * i / steps
        off = Image.new("L", im.size, 0)
        off.paste(a, (int(rr * math.cos(ang)), int(rr * math.sin(ang))))
        acc = ImageChops.lighter(acc, off)
    acc = acc.filter(ImageFilter.GaussianBlur(rr * 0.35))
    acc = acc.point(lambda v: min(255, int(v * 1.9)))
    base = Image.new("RGBA", im.size, color)
    base.putalpha(acc)
    base.alpha_composite(im)
    return base


def _anim_spec(n):
    """Параметры n кадров «бега/полёта»: (dy, tilt, sy, sx)."""
    if n <= 1:
        return [dict()]
    out = []
    for i in range(n):
        ph = 2 * math.pi * i / float(n)
        up = abs(math.sin(ph))
        out.append(dict(dy=-2.4 * up, tilt=2.6 * math.cos(ph),
                        sy=1.0 - 0.035 * abs(math.cos(ph)), sx=1.0 + 0.02 * abs(math.cos(ph))))
    return out


def write_strip(imgs, folder, name, pxw, up=None, colors=None):
    """Собирает кадры в одну горизонтальную полосу пиксель-арта."""
    up = UP if up is None else up
    colors = PIXEL_COLORS if colors is None else colors
    os.makedirs(folder, exist_ok=True)
    w, h = imgs[0].size
    low_h = max(1, int(round(h * pxw / float(w))))
    downs = []
    for im in imgs:
        small = im.resize((pxw, low_h), Image.BOX)
        a = small.split()[3].point(lambda v: 255 if v >= 100 else 0)
        downs.append((small.convert("RGB"), a))
    pal = downs[0][0].quantize(colors=colors, method=Image.MEDIANCUT)
    strip = Image.new("RGBA", (pxw * up * len(downs), low_h * up), (0, 0, 0, 0))
    for i, (rgb, a) in enumerate(downs):
        q = rgb.quantize(palette=pal, dither=Image.NONE).convert("RGB")
        o = q.convert("RGBA")
        o.putalpha(a)
        if up != 1:
            o = o.resize((pxw * up, low_h * up), Image.NEAREST)
        strip.paste(o, (i * pxw * up, 0))
    p = os.path.join(folder, name + ".png")
    strip.save(p)
    return p


class Cv:
    """Холст в координатах конечного спрайта (масштаб S применяется сам)."""

    def __init__(self, w, h):
        self.w = w
        self.h = h
        self.im = Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)

    # --- примитивы
    def ellipse(self, cx, cy, rx, ry, fill=None, outline=None, width=0):
        self.d.ellipse([(cx - rx) * S, (cy - ry) * S, (cx + rx) * S, (cy + ry) * S],
                       fill=fill, outline=outline, width=int(width * S))

    def circle(self, cx, cy, r, fill=None, outline=None, width=0):
        self.ellipse(cx, cy, r, r, fill, outline, width)

    def poly(self, pts, fill=None, outline=None, width=0):
        p = [(x * S, y * S) for x, y in pts]
        self.d.polygon(p, fill=fill)
        if outline is not None:
            self.d.line(p + [p[0]], fill=outline, width=max(1, int(width * S)), joint="curve")

    def rect(self, x0, y0, x1, y1, fill=None, outline=None, width=0, radius=0):
        box = [x0 * S, y0 * S, x1 * S, y1 * S]
        if radius > 0:
            self.d.rounded_rectangle(box, radius=radius * S, fill=fill, outline=outline,
                                     width=max(1, int(width * S)) if outline else 0)
        else:
            self.d.rectangle(box, fill=fill, outline=outline,
                             width=max(1, int(width * S)) if outline else 0)

    def line(self, x0, y0, x1, y1, fill, width=1.0, cap=False):
        self.d.line([x0 * S, y0 * S, x1 * S, y1 * S], fill=fill, width=max(1, int(width * S)))
        if cap:
            self.circle(x0, y0, width * 0.5, fill)
            self.circle(x1, y1, width * 0.5, fill)

    def arc(self, cx, cy, rx, ry, a0, a1, fill, width=1.0):
        self.d.arc([(cx - rx) * S, (cy - ry) * S, (cx + rx) * S, (cy + ry) * S],
                   a0, a1, fill=fill, width=max(1, int(width * S)))

    def bez(self, pts, fill, width=1.0):
        """Ломаная (для простоты) — используется для хвостов, шарфов, ветвей."""
        for i in range(len(pts) - 1):
            self.line(pts[i][0], pts[i][1], pts[i + 1][0], pts[i + 1][1], fill, width)

    # --- эффекты
    def glow(self, cx, cy, r, color, strength=0.55, blur=None):
        layer = Image.new("RGBA", self.im.size, (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        d.ellipse([(cx - r) * S, (cy - r) * S, (cx + r) * S, (cy + r) * S], fill=color)
        b = (blur if blur is not None else r * 0.55)
        layer = layer.filter(ImageFilter.GaussianBlur(b * S * 0.5))
        a = layer.split()[3].point(lambda v: int(v * strength))
        layer.putalpha(a)
        self.im.alpha_composite(layer)

    def outline(self, color=OUTLINE, r=2.0):
        a = self.im.split()[3]
        acc = Image.new("L", self.im.size, 0)
        steps = 16
        for i in range(steps):
            ang = 2 * math.pi * i / steps
            off = Image.new("L", self.im.size, 0)
            off.paste(a, (int(r * S * math.cos(ang)), int(r * S * math.sin(ang))))
            acc = ImageChops.lighter(acc, off)
        acc = acc.filter(ImageFilter.GaussianBlur(r * S * 0.35))
        acc = acc.point(lambda v: min(255, int(v * 1.9)))
        base = Image.new("RGBA", self.im.size, color)
        base.putalpha(acc)
        base.alpha_composite(self.im)
        self.im = base
        self.d = ImageDraw.Draw(self.im)

    def finish(self, outline=True, ow=1.8, glow=None, glow_r=0.0, glow_a=0.5):
        if glow is not None and glow_r > 0:
            layer = Image.new("RGBA", self.im.size, (0, 0, 0, 0))
            d = ImageDraw.Draw(layer)
            d.ellipse([(self.w * 0.5 - glow_r) * S, (self.h * 0.5 - glow_r) * S,
                       (self.w * 0.5 + glow_r) * S, (self.h * 0.5 + glow_r) * S], fill=glow)
            layer = layer.filter(ImageFilter.GaussianBlur(glow_r * S * 0.45))
            layer.putalpha(layer.split()[3].point(lambda v: int(v * glow_a)))
            layer.alpha_composite(self.im)
            self.im = layer
        if outline:
            self.outline(OUTLINE, ow)
        return self.im.resize((self.w, self.h), Image.LANCZOS)

    def save(self, folder, name, frames=None, pxw=None, colors=None, up=None, **kw):
        """Готовит спрайт: обводка → кадры анимации → пиксель-арт → полоса PNG."""
        base = self.finish(**kw)
        if pxw is None:
            pxw = max(14, int(round(self.w / 2.0)))
        if frames is None:
            frames = SPR_FRAMES if folder == DIR_SPR else 1
        specs = _anim_spec(frames)
        imgs = []
        for sp in specs:
            im = base
            if abs(sp.get("sy", 1.0) - 1.0) > 1e-4 or abs(sp.get("sx", 1.0) - 1.0) > 1e-4:
                im = _affine_scale(im, sp.get("sx", 1.0), sp.get("sy", 1.0))
            if sp.get("tilt"):
                im = _rot(im, sp["tilt"], self.w * 0.5, self.h * 0.86)
            if sp.get("dy"):
                im = _shift(im, 0.0, sp["dy"])
            imgs.append(im)
        return write_strip(imgs, folder, name, pxw, up=up, colors=colors)


# ================================================================== ГЕРОИ

SK_W = C4("#f0c9a4")   # светлая кожа
SK_T = C4("#d9a679")   # загорелая
SK_D = C4("#a9734d")   # тёмная
BOOT = C4("#3a2a22")
STEEL = C4("#b9c3d0")
STEEL_D = C4("#6d7a8c")
GOLD = C4("#e8bf4a")


def draw_boot(cv, x, y, col=BOOT):
    cv.rect(x - 5, y - 8, x + 5, y + 1, fill=col, radius=3)
    cv.rect(x - 6, y - 1.5, x + 7, y + 2.5, fill=shade(col, 0.7), radius=2)


def draw_legs(cv, pants, boots=BOOT, dark=True, bare=False, skin=SK_W):
    if bare:
        cv.rect(38, 66, 46.5, 80, fill=skin, radius=3)
        cv.rect(49.5, 66, 58, 80, fill=shade(skin, 0.9), radius=3)
    else:
        cv.rect(38, 66, 46.5, 80, fill=pants, radius=3)
        cv.rect(49.5, 66, 58, 80, fill=pants, radius=3)
        if dark:
            cv.rect(49.5, 66, 58, 80, fill=shade(pants, 0.82), radius=3)
    draw_boot(cv, 42, 84, boots)
    draw_boot(cv, 54, 84, boots)


def draw_torso(cv, top, trim, belt=None, emblem=None):
    cv.poly([(36, 50), (60, 50), (62.5, 70), (33.5, 70)], fill=top)
    cv.poly([(36, 50), (60, 50), (60.8, 55), (35.2, 55)], fill=shade(top, 1.18))
    cv.poly([(33.5, 70), (62.5, 70), (61.5, 74), (34.5, 74)], fill=shade(top, 0.8))
    cv.line(36, 50, 33.5, 70, shade(top, 0.72), 1.0)
    cv.line(60, 50, 62.5, 70, shade(top, 0.72), 1.0)
    if belt is not None:
        cv.rect(34.5, 63, 61.5, 68, fill=belt, radius=2)
        cv.rect(44, 62, 52, 69, fill=shade(belt, 1.5), radius=1.5)
    if trim is not None:
        cv.poly([(44, 50), (52, 50), (50.5, 64), (45.5, 64)], fill=trim)
    if emblem is not None:
        cv.circle(48, 57, 4.2, fill=emblem)
        cv.circle(48, 57, 2.2, fill=shade(emblem, 1.35))


def draw_arms(cv, top, skin, sleeve=True, trim=None):
    for i, x in enumerate((33, 63)):
        cv.rect(x - 6, 51, x + 6, 66, fill=shade(top, 0.92 if i else 1.0), radius=5)
        if trim is not None:
            cv.rect(x - 6, 62, x + 6, 66, fill=trim, radius=3)
        cv.circle(x, 69.5, 4.4, fill=skin)
        cv.circle(x - 1.2, 68.4, 1.6, fill=shade(skin, 1.12))


def draw_head(cv, skin, hair, style="short", eye=C4("#3a5bbf"), brow=None):
    cv.circle(31.5, 40, 3.6, fill=shade(skin, 0.93))
    cv.circle(64.5, 40, 3.6, fill=shade(skin, 0.93))
    if style in ("long", "pony"):
        cv.poly([(29, 32), (67, 32), (70, 66), (26, 66)], fill=hair)
        cv.poly([(29, 40), (34, 40), (33, 68), (27, 64)], fill=shade(hair, 0.85))
    cv.ellipse(48, 39, 18, 17.5, fill=skin)
    cv.ellipse(48, 44, 15, 12, fill=shade(skin, 1.06))
    if style != "bald":
        cv.poly([(29.5, 36), (38, 20), (58, 20), (66.5, 36), (63, 30), (48, 25), (33, 30)], fill=hair)
        if style == "spiky":
            for (x0, y0, x1, y1, x2, y2) in [(31, 30, 26, 12, 40, 22), (40, 23, 42, 8, 50, 22),
                                             (52, 22, 60, 8, 60, 26), (60, 24, 70, 14, 65, 32)]:
                cv.poly([(x0, y0), (x1, y1), (x2, y2)], fill=hair)
        elif style == "bun":
            cv.circle(48, 16, 8, fill=shade(hair, 0.92))
            cv.circle(48, 16, 4.6, fill=shade(hair, 1.12))
        elif style == "pony":
            cv.poly([(60, 24), (76, 34), (78, 60), (68, 56), (66, 36)], fill=shade(hair, 0.92))
        cv.poly([(32, 34), (40, 26), (48, 30), (56, 26), (64, 34), (58, 28), (48, 24), (38, 28)],
                fill=shade(hair, 1.12))
        cv.poly([(31, 34), (37, 30), (36, 40), (32, 38)], fill=shade(hair, 0.95))
        cv.poly([(65, 34), (59, 30), (60, 40), (64, 38)], fill=shade(hair, 0.95))
    for sx in (-1, 1):
        ex = 48 + sx * 7.4
        cv.ellipse(ex, 41, 4.0, 4.6, fill=C4("#fbfbff"))
        cv.circle(ex + sx * 0.6, 41.4, 2.6, fill=eye)
        cv.circle(ex + sx * 0.6, 41.4, 1.2, fill=shade(eye, 0.55))
        cv.circle(ex + sx * 0.6 - 1.1, 40.1, 1.0, fill=C4("#ffffff"))
        cv.line(ex - 3.6, 36.6, ex + 3.6, 36.4, shade(brow if brow else hair, 0.6), 1.2)
    cv.arc(48, 47, 3.6, 2.6, 20, 160, shade(skin, 0.62), 0.9)
    cv.ellipse(38, 46, 2.4, 1.3, fill=(220, 130, 120, 120))
    cv.ellipse(58, 46, 2.4, 1.3, fill=(220, 130, 120, 120))


def acc_hat(cv, col, band):
    cv.poly([(28, 26), (68, 26), (60, 14), (52, 2), (44, 14)], fill=col)
    cv.poly([(44, 14), (52, 2), (56, 12), (48, 18)], fill=shade(col, 1.25))
    cv.rect(27, 23, 69, 28, fill=shade(col, 0.85), radius=3)
    cv.rect(30, 24.5, 66, 27, fill=band, radius=1.5)


def acc_headband(cv, col):
    cv.rect(29, 27, 67, 32, fill=col, radius=2)
    cv.poly([(67, 27), (82, 22), (80, 31), (67, 32)], fill=col)
    cv.line(31, 29.5, 65, 29.5, shade(col, 1.3), 0.9)


def acc_blindfold(cv, col):
    cv.rect(29.5, 34.5, 66.5, 45, fill=col, radius=3)
    cv.line(31, 38, 65, 38, shade(col, 1.25), 0.9)
    cv.line(31, 42, 65, 42, shade(col, 0.8), 0.9)


def acc_glasses(cv, col=C4("#2c2c38")):
    for sx in (-1, 1):
        cv.ellipse(48 + sx * 7.4, 41, 5.0, 4.6, fill=None, outline=col, width=1.4)
    cv.line(44.6, 41, 51.4, 41, col, 1.2)


def acc_eyepatch(cv, col=C4("#1c1c22")):
    cv.ellipse(40.6, 41, 6.0, 5.2, fill=col)
    cv.line(35, 37, 62, 30, col, 1.4)
    cv.line(40, 33, 62, 31, shade(col, 1.6), 0.8)


def w_katana(cv, col=STEEL, hilt=C4("#2b2b3a"), glow=None):
    """Изогнутая катана: рукоять у (62, 68), клинок вверх-вправо."""
    if glow:
        cv.line(64, 66, 88, 18, glow, 5.0, True)
    cv.line(62, 68, 88, 18, shade(col, 0.74), 6.4, True)
    cv.line(62, 68, 88, 18, col, 3.8, True)
    cv.line(63, 66, 86, 24, shade(col, 1.3), 1.4, True)
    cv.line(62, 68, 56, 80, hilt, 4.4, True)
    cv.line(56, 74, 66, 62, shade(hilt, 1.5), 3.0, True)


def w_sword(cv, col=STEEL, hilt=C4("#6b4a2a"), guard=GOLD):
    """Рыцарский меч: широкий клинок, крестовина, навершие."""
    cv.line(62, 68, 86, 22, shade(col, 0.72), 8.0, True)
    cv.line(62, 68, 86, 22, col, 5.2, True)
    cv.line(63, 66, 84, 26, shade(col, 1.28), 1.8, True)
    cv.line(55, 63, 70, 71, guard, 3.8, True)
    cv.line(62, 69, 56, 81, hilt, 4.6, True)
    cv.circle(55, 82, 3.2, fill=guard)


def w_axe(cv, col=STEEL, hilt=C4("#7a5a34"), gold=False):
    cv.line(56, 86, 78, 20, hilt, 5.0, True)
    cv.line(57, 84, 77, 24, shade(hilt, 1.25), 1.6, True)
    cv.poly([(70, 16), (94, 24), (90, 48), (72, 44)], fill=col)
    cv.poly([(72, 18), (92, 25), (89, 44), (74, 40)], fill=shade(col, 1.2))
    cv.poly([(75, 22), (89, 27), (87, 40), (77, 37)], fill=shade(col, 1.4))
    if gold:
        cv.circle(70, 32, 6.4, fill=GOLD)
        cv.circle(70, 32, 3.2, fill=shade(GOLD, 1.5))


def w_staff(cv, orb=C4("#7ad2ff"), shaft=C4("#6b4a2a")):
    cv.line(58, 86, 74, 26, shaft, 4.4, True)
    cv.line(59, 84, 73, 28, shade(shaft, 1.3), 1.2, True)
    cv.line(74, 26, 66, 14, shade(orb, 0.7), 2.6, True)
    cv.line(74, 26, 84, 16, shade(orb, 0.7), 2.6, True)
    cv.glow(75, 18, 11, orb, 0.5)
    cv.circle(75, 18, 6.2, fill=orb)
    cv.circle(75, 18, 3.2, fill=shade(orb, 1.45))


def w_bow(cv, col=C4("#8a5f34"), string=C4("#e6e6e6")):
    """Длинный лук со стрелой."""
    cv.arc(64, 48, 20, 27, -80, 80, shade(col, 0.7), 5.0)
    cv.arc(64, 48, 20, 27, -80, 80, col, 3.0)
    cv.line(73, 21, 73, 75, string, 1.0)
    cv.circle(73, 21, 2.6, fill=shade(col, 1.4))
    cv.circle(73, 75, 2.6, fill=shade(col, 1.4))


def w_rhitta(cv):
    """Божественный топор Эсканора «Рита»: золотое лезвие-солнце на тёмном древке."""
    cv.line(54, 88, 76, 20, C4("#2e2114"), 5.6, True)
    cv.line(55, 86, 75, 23, C4("#6a4c22"), 1.8, True)
    cv.poly([(68, 14), (94, 22), (90, 48), (70, 44)], fill=C4("#e8b23a"))
    cv.poly([(70, 16), (92, 23), (89, 44), (72, 40)], fill=C4("#ffd24a"))
    cv.poly([(73, 20), (89, 25), (87, 40), (75, 37)], fill=C4("#fff2b0"))
    cv.circle(70, 30, 7.0, fill=C4("#c98a1e"))
    cv.circle(70, 30, 4.4, fill=C4("#ffe58a"))
    cv.circle(70, 30, 1.8, fill=C4("#fffbe0"))


def w_inverted_spear(cv):
    """Копьё Небес Тоджи: раздвоенное лезвие на коротком древке."""
    cv.line(56, 84, 74, 36, C4("#262631"), 4.8, True)
    cv.line(57, 82, 73, 39, C4("#4c4c5c"), 1.4, True)
    cv.line(64, 52, 80, 40, C4("#c8a24a"), 3.0, True)
    cv.poly([(70, 32), (94, 14), (86, 36), (76, 42)], fill=C4("#b8b2a0"))
    cv.poly([(72, 34), (90, 20), (84, 36), (77, 40)], fill=C4("#f2ecda"))
    cv.poly([(76, 40), (98, 36), (82, 50)], fill=C4("#cfc9b6"))
    cv.line(74, 37, 90, 22, C4("#ffffff"), 1.0)


def w_dual_daggers(cv, blade=C4("#241d33"), edge=C4("#b48cff")):
    """Два кинжала Сон Джин Ву (фиолетовое свечение)."""
    for (bx, by, tx, ty) in [(62, 68, 80, 40), (34, 68, 16, 42)]:
        cv.line(bx, by, tx, ty, edge, 5.4, True)
        cv.line(bx, by, tx, ty, blade, 3.0, True)
        cv.line(bx - 4, by + 5, bx + 4, by - 3, C4("#5a4a8a"), 3.2, True)


def w_kyoka(cv):
    """Кёка Суйгецу Айзена: длинная катана с фиолетовым бликом."""
    cv.line(60, 70, 90, 16, C4("#8c92ac"), 6.6, True)
    cv.line(60, 70, 90, 16, C4("#e6eaf8"), 4.0, True)
    cv.line(62, 66, 88, 22, C4("#b48cff"), 1.2, True)
    cv.line(60, 70, 54, 82, C4("#33284e"), 4.6, True)
    cv.line(54, 76, 66, 62, C4("#8a6ac8"), 3.2, True)


def w_daisho(cv):
    """Дайсё Кьёраку: катана в правой руке и вакидзаси в левой."""
    cv.line(62, 68, 92, 14, C4("#c8ccd8"), 5.4, True)
    cv.line(62, 68, 92, 14, C4("#f2f4fc"), 2.6, True)
    cv.line(62, 68, 56, 80, C4("#2a2030"), 4.2, True)
    cv.line(56, 76, 66, 62, C4("#e0a8c0"), 2.8, True)
    cv.line(34, 66, 12, 38, C4("#c8ccd8"), 4.4, True)
    cv.line(34, 66, 12, 38, C4("#f2f4fc"), 2.0, True)
    cv.line(34, 66, 40, 78, C4("#2a2030"), 3.8, True)


def w_bat(cv, col=C4("#c8a878")):
    """Бейсбольная бита."""
    cv.line(58, 72, 92, 20, shade(col, 1.15), 8.0, True)
    cv.line(58, 72, 92, 20, col, 5.6, True)
    cv.line(60, 74, 68, 62, shade(col, 0.75), 3.6, True)


def w_knife(cv):
    """Кухонный нож (мейдочка)."""
    cv.line(62, 66, 76, 40, C4("#dfe6f2"), 4.6, True)
    cv.line(62, 66, 76, 40, C4("#ffffff"), 1.6, True)
    cv.line(61, 68, 60, 78, C4("#6a3a2a"), 3.6, True)


def w_broom(cv):
    """Метла ведьмочки."""
    cv.line(14, 82, 86, 40, C4("#8a6a3a"), 4.4, True)
    cv.line(15, 80, 84, 41, C4("#b08a4a"), 1.6, True)
    cv.poly([(4, 86), (20, 78), (18, 92)], fill=C4("#d8b86a"))
    cv.poly([(6, 88), (16, 84), (16, 92)], fill=C4("#f0d68a"))


## Кадры героя: (dy, tilt, sy, поворот оружия в градусах)
#  0-3 ходьба · 4 стойка · 5-6 удар · 7 подготовка способности
HERO_TABLE = [
    (0.0, 0.0, 1.00, 3.0), (-2.4, 2.4, 1.02, -3.0), (0.0, 0.0, 0.98, 3.0), (-2.4, -2.4, 1.02, -3.0),
    (0.0, 0.0, 1.00, 0.0), (1.4, -5.5, 0.97, -30.0), (-1.4, 7.0, 1.03, 44.0), (-2.0, 0.0, 1.04, -18.0),
]


def draw_hero(P, extras=None, weapon=None, size=96, glow_r=0, ow=1.8, pivot=(62, 66)):
    """Герой (или гуманоидный моб) → полоса кадров пиксель-арта.

    Тело и оружие рисуются на разных слоях: оружие в кадрах атаки/подготовки
    поворачивается вокруг кисти (pivot), тело — приседает и наклоняется.
    """
    cv = Cv(size, size)
    if P.get("aura"):
        cv.glow(size / 2, size / 2 + 4, glow_r or 34, P["aura"], 0.42)
    if P.get("cape"):
        cape = P["cape"]
        cv.poly([(33, 50), (63, 50), (72, 78), (56, 84), (48, 80), (38, 84), (24, 78)], fill=cape)
        cv.poly([(24, 78), (38, 84), (48, 80), (44, 60), (30, 58)], fill=shade(cape, 0.82))
    skin = P.get("skin", SK_W)
    draw_legs(cv, P.get("pants", C4("#2f2a3a")), P.get("boots", BOOT), True,
              P.get("bare_legs", False), skin)
    if P.get("robe"):
        rc = P["robe"]
        cv.poly([(35, 56), (61, 56), (67, 87), (29, 87)], fill=rc)
        cv.poly([(29, 87), (67, 87), (64, 79), (32, 79)], fill=shade(rc, 0.76))
        cv.line(48, 58, 48, 87, shade(rc, 0.82), 1.2)
        cv.line(40, 58, 36, 86, shade(rc, 0.86), 1.0)
        cv.line(56, 58, 60, 86, shade(rc, 0.86), 1.0)
    draw_torso(cv, P["top"], P.get("trim"), P.get("belt", C4("#3a2a22")), P.get("emblem"))
    if P.get("arms") == "bare":
        draw_arms(cv, skin, skin, False, None)
    else:
        draw_arms(cv, P["top"], skin, True, P.get("trim"))
    draw_head(cv, skin, P["hair"], P.get("style", "short"), P.get("eye", C4("#3a5bbf")), P.get("brow"))
    if extras:
        extras(cv)
    wf = weapon if weapon is not None else P.get("weapon")
    wcv = None
    if wf:
        wcv = Cv(size, size)
        wf(wcv)
    table = HERO_TABLE if P.get("anim", HERO_FRAMES) != 4 else HERO_TABLE[:4]
    imgs = []
    for (dy, tilt, sy, wrot) in table:
        body = cv.im
        if abs(sy - 1.0) > 1e-4:
            body = _affine_scale(body, 1.0 + (1.0 - sy) * 0.5, sy)
        if tilt:
            body = _rot(body, tilt, size * 0.5 * S, size * 0.9 * S)
        if dy:
            body = _shift(body, 0.0, dy * S)
        if wcv is not None:
            wim = _rot(wcv.im, wrot, pivot[0] * S, pivot[1] * S)
            if dy:
                wim = _shift(wim, 0.0, dy * S)
            body = body.copy()
            body.alpha_composite(wim)
        imgs.append(add_outline_img(body, OUTLINE, ow, S))
    return write_strip(imgs, DIR_SPR, P["file"], P.get("pxw", 48))


# ---------------- 11 героев -------------------------------------------------

def heroes():
    # ---------------- Воин: стальной доспех, рыцарский меч + круглый щит -----------
    def warrior_extra(c):
        c.circle(30, 61, 13.5, fill=C4("#79808f"))
        c.circle(30, 61, 13.5, outline=C4("#363c4a"), width=2.0)
        c.circle(30, 61, 8.6, fill=C4("#a8afbd"))
        c.circle(30, 61, 3.6, fill=GOLD)
        c.circle(30, 61, 1.4, fill=C4("#fff0b0"))
    draw_hero(dict(file="warrior", top=C4("#8b8f9a"), trim=C4("#5a6070"), pants=C4("#4a4a58"),
                   hair=C4("#4a3524"), style="short", eye=C4("#4a6fa5"),
                   belt=C4("#6d4a2a"), emblem=C4("#c9ccd4"),
                   weapon=lambda c: w_sword(c, C4("#d8dee8"), C4("#6b4a2a"), GOLD)),
               extras=warrior_extra)

    # ---------------- Лучник: капюшон, светящиеся глаза, длинный лук и колчан ------
    def archer_extra(c):
        c.poly([(27, 32), (48, 12), (69, 32), (63, 27), (48, 23), (33, 27)], fill=C4("#2e3a2a"))
        c.poly([(29, 30), (67, 30), (67, 45), (57, 47), (39, 47), (29, 45)], fill=C4("#2e3a2a"))
        c.poly([(30, 44), (66, 44), (62, 49), (34, 49)], fill=C4("#3c5233"))
        c.circle(41.4, 40.5, 2.2, fill=C4("#ffe066"))
        c.circle(54.6, 40.5, 2.2, fill=C4("#ffe066"))
        c.line(67, 56, 82, 26, C4("#5a3f26"), 4.4, True)
        c.line(78, 30, 85, 17, C4("#d8c070"), 2.2, True)
        c.line(82, 35, 89, 22, C4("#d8c070"), 2.2, True)
    draw_hero(dict(file="archer", top=C4("#3c5233"), trim=C4("#26331f"), pants=C4("#2f3a2a"),
                   hair=C4("#2f3a2a"), style="short", eye=C4("#ffe066"),
                   belt=C4("#7a5a34"), emblem=C4("#8fbf5a"),
                   weapon=lambda c: w_bow(c, C4("#9a6b3a"))),
               extras=archer_extra)

    # ---------------- Маг: остроконечная шляпа, мантия, посох с кристаллом ---------
    def mage_extra(c):
        acc_hat(c, C4("#3b3f8c"), C4("#e8bf4a"))
        c.poly([(33, 52), (63, 52), (66, 61), (30, 61)], fill=C4("#4a4fa8"))
        c.poly([(30, 61), (66, 61), (64, 66), (32, 66)], fill=C4("#33378a"))
        c.circle(48, 60, 3.2, fill=C4("#9ad8ff"))
    draw_hero(dict(file="mage", top=C4("#3b3f8c"), trim=C4("#7a6bd8"), pants=C4("#2a2c58"),
                   hair=C4("#e8e8f2"), style="long", eye=C4("#7ad2ff"),
                   belt=C4("#e8bf4a"), emblem=C4("#9ad8ff"), aura=C4("#6a8cff"),
                   robe=C4("#33378a"),
                   weapon=lambda c: w_staff(c, C4("#7ad2ff"), C4("#5a3f26"))),
               extras=mage_extra)

    # ---------------- Годжо: белые шипы-волосы, повязка, тёмная форма -------------
    def gojo_extra(c):
        c.rect(30, 19, 66, 30, fill=C4("#f4f6ff"), radius=5)
        for x in (32, 40, 48, 56, 62):
            c.poly([(x, 24), (x + 6, 22), (x + 3, 7), (x - 1, 12)], fill=C4("#eef0f8"))
        acc_blindfold(c, C4("#14161f"))
        c.glow(73, 56, 10, C4("#7fe0ff"), 0.6)
        c.circle(73, 56, 4.6, fill=C4("#9ae8ff"))
        c.circle(73, 56, 2.2, fill=C4("#ffffff"))
        c.poly([(38, 46), (44, 53), (43, 62), (36, 55)], fill=C4("#2a3145"))
        c.poly([(58, 46), (52, 53), (53, 62), (60, 55)], fill=C4("#2a3145"))
    draw_hero(dict(file="gojo", top=C4("#1d2230"), trim=C4("#39415e"), pants=C4("#161b28"),
                   hair=C4("#f4f6ff"), style="spiky", eye=C4("#4fd0ff"),
                   belt=C4("#3a4463"), emblem=C4("#6ad4ff"), aura=C4("#7fe0ff")),
               extras=gojo_extra)

    # ---------------- Сукуна: розовые волосы, татуировки, белое кимоно, без оружия --
    def sukuna_extra(c):
        c.line(40, 34, 45, 37, C4("#231a22"), 1.6)
        c.line(56, 34, 51, 37, C4("#231a22"), 1.6)
        c.line(42, 46, 54, 46, C4("#231a22"), 1.4)
        c.circle(48, 30, 1.3, fill=C4("#e0323c"))
        c.circle(42, 38, 1.1, fill=C4("#ff5a62"))
        c.circle(54, 38, 1.1, fill=C4("#ff5a62"))
        c.line(29, 54, 37, 58, C4("#231a22"), 1.8)
        c.line(60, 56, 68, 52, C4("#231a22"), 1.8)
        c.line(30, 61, 37, 64, C4("#231a22"), 1.6)
        c.line(60, 62, 67, 59, C4("#231a22"), 1.6)
        c.poly([(41, 50), (48, 64), (55, 50), (52, 50), (48, 58), (44, 50)], fill=C4("#231a22"))
    draw_hero(dict(file="sukuna", top=C4("#efe9dd"), trim=C4("#231a22"), pants=C4("#26213a"),
                   hair=C4("#f2a0b4"), style="spiky", eye=C4("#e0424e"), arms="bare",
                   belt=C4("#141420"), emblem=C4("#c0304a"), aura=C4("#ff5a6e")),
               extras=sukuna_extra)

    # ---------------- Тоджи: чёрные волосы, шрам, Копьё Небес ----------------------
    def toji_extra(c):
        c.line(43, 46, 49, 43, C4("#8a3a3a"), 1.6)
        c.line(33, 52, 44, 66, C4("#3a2f22"), 2.4)
    draw_hero(dict(file="toji", top=C4("#23282a"), trim=C4("#3d4a40"), pants=C4("#c8c4b8"),
                   hair=C4("#1a1a20"), style="short", eye=C4("#3f6a3f"), arms="bare",
                   belt=C4("#2a2a30"), emblem=C4("#8a8f9c"), aura=C4("#3f5a45"),
                   weapon=lambda c: w_inverted_spear(c)),
               extras=toji_extra)

    # ---------------- Эсканор: рыжие волосы, усы, топор «Рита», солнце ------------
    def escanor_extra(c):
        c.line(40, 47, 56, 47, C4("#c8722a"), 2.8)
        c.poly([(30, 30), (36, 19), (48, 24), (60, 19), (66, 30), (48, 26)], fill=C4("#e8962a"))
        c.poly([(33, 52), (40, 52), (40, 66), (32, 66)], fill=C4("#d4a12a"))
        c.poly([(56, 52), (63, 52), (64, 66), (56, 66)], fill=C4("#d4a12a"))
        c.glow(20, 30, 7, C4("#ffd24a"), 0.55)
        c.circle(20, 30, 3.4, fill=C4("#ffe98a"))
    draw_hero(dict(file="escanor", top=C4("#f0e6c8"), trim=C4("#d4a12a"), pants=C4("#3a2a18"),
                   hair=C4("#e8962a"), style="short", eye=C4("#f2c94c"),
                   belt=C4("#8a5a1a"), emblem=C4("#f2c94c"), aura=C4("#ffd24a"), glow_r=40,
                   weapon=lambda c: w_rhitta(c)),
               extras=escanor_extra)

    # ---------------- Нетеро: лысый, длинные мочки, борода, сложенные руки --------
    def netero_extra(c):
        c.poly([(27, 38), (21, 60), (29, 57), (31, 41)], fill=shade(SK_W, 0.9))
        c.poly([(69, 38), (75, 60), (67, 57), (65, 41)], fill=shade(SK_W, 0.9))
        c.poly([(37, 46), (59, 46), (55, 64), (48, 71), (41, 64)], fill=C4("#f2f4f8"))
        c.poly([(41, 44), (48, 48), (55, 44), (48, 40)], fill=C4("#e4e6ec"))
        c.rect(41, 58, 55, 70, fill=C4("#e6e8f0"), radius=3)
        c.line(48, 59, 48, 69, C4("#b0b4c0"), 1.4)
        c.rect(34, 64, 62, 70, fill=C4("#d8b84a"), radius=2)
        c.circle(48, 58, 3.0, fill=C4("#ffe38a"))
    draw_hero(dict(file="netero", top=C4("#e2e4ec"), trim=C4("#c8a23a"), pants=C4("#2a2c3a"),
                   hair=C4("#f2f4f8"), style="bald", eye=C4("#6a4a2a"),
                   belt=C4("#c8a23a"), emblem=C4("#c8a23a"), aura=C4("#ffe38a"),
                   robe=C4("#dcdee8")),
               extras=netero_extra)

    # ---------------- Сон Джин Ву: чёрный костюм, два кинжала со свечением --------
    def sung_extra(c):
        c.poly([(29, 31), (48, 15), (67, 31), (60, 24), (48, 21), (36, 24)], fill=C4("#0d1018"))
        c.rect(37, 50, 59, 57, fill=C4("#2a2440"), radius=3)
        c.glow(48, 60, 8, C4("#8a7cff"), 0.55)
        c.circle(48, 60, 3.4, fill=C4("#b0a4ff"))
        c.circle(48, 60, 1.6, fill=C4("#ffffff"))
    draw_hero(dict(file="sung", top=C4("#262b40"), trim=C4("#6a5ab0"), pants=C4("#1a1d2c"),
                   hair=C4("#12141d"), style="spiky", eye=C4("#9a8cff"),
                   belt=C4("#5a4ab0"), emblem=C4("#8a7cff"), aura=C4("#6a5aff"), glow_r=40,
                   weapon=lambda c: w_dual_daggers(c)),
               extras=sung_extra)

    # ---------------- Айзен: очки, белое хаори, чёрная форма, Кёка Суйгецу --------
    def aizen_extra(c):
        acc_glasses(c, C4("#3a3f55"))
        c.poly([(30, 50), (38, 50), (38, 78), (28, 76)], fill=C4("#eeeef6"))
        c.poly([(58, 50), (66, 50), (68, 76), (58, 78)], fill=C4("#eeeef6"))
        c.poly([(30, 56), (36, 56), (36, 72), (29, 70)], fill=C4("#d6d6e4"))
        c.poly([(60, 56), (66, 56), (67, 70), (60, 72)], fill=C4("#d6d6e4"))
        c.poly([(38, 46), (44, 53), (43, 62), (36, 55)], fill=C4("#2c2a3a"))
        c.poly([(58, 46), (52, 53), (53, 62), (60, 55)], fill=C4("#2c2a3a"))
    draw_hero(dict(file="aizen", top=C4("#1c1a26"), trim=C4("#f0eef6"), pants=C4("#1c1a26"),
                   hair=C4("#5a3a2a"), style="short", eye=C4("#6a4a8a"),
                   belt=C4("#f0eef6"), emblem=C4("#9a7ac8"), aura=C4("#a67cff"),
                   robe=C4("#191722"),
                   weapon=lambda c: w_kyoka(c)),
               extras=aizen_extra)

    # ---------------- Кьёраку: шляпа с цветами, повязка, розовое кимоно, дайсё ----
    def kyoraku_extra(c):
        c.poly([(22, 31), (74, 31), (63, 17), (33, 17)], fill=C4("#c8b06a"))
        c.poly([(22, 31), (74, 31), (74, 36), (22, 36)], fill=C4("#8a7440"))
        c.circle(32, 23, 3.4, fill=C4("#e86a8a"))
        c.circle(64, 22, 3.4, fill=C4("#e86a8a"))
        c.circle(32, 23, 1.4, fill=C4("#ffd0e0"))
        c.circle(64, 22, 1.4, fill=C4("#ffd0e0"))
        acc_eyepatch(c, C4("#1c1c22"))
        c.poly([(34, 52), (62, 52), (61, 84), (35, 84)], fill=C4("#e88ba0"))
        c.poly([(43, 52), (53, 52), (50, 84), (46, 84)], fill=C4("#2a2430"))
        c.poly([(34, 70), (62, 70), (61, 76), (35, 76)], fill=C4("#2a2430"))
    draw_hero(dict(file="kyoraku", top=C4("#e88ba0"), trim=C4("#2a2430"), pants=C4("#2a2430"),
                   hair=C4("#231d2a"), style="long", eye=C4("#6a4a3a"),
                   belt=C4("#2a2430"), emblem=C4("#f2a8bc"), aura=C4("#ff9ec0"),
                   robe=C4("#262030"),
                   weapon=lambda c: w_daisho(c)),
               extras=kyoraku_extra)


# ---------------- Дио, Диаволо, Доппио (JoJo) -------------------------------

def heroes_jjba():
    # ---------------- Дио: блондин, жёлтый костюм, зелёные сердца, алый взгляд --
    def dio_extra(c):
        # белый шарф, развевающийся за спиной
        c.poly([(30, 46), (48, 52), (66, 46), (62, 40), (48, 45), (34, 40)], fill=C4("#f2f2f8"))
        c.poly([(58, 48), (78, 42), (76, 56), (60, 56)], fill=C4("#e4e4ee"))
        c.line(62, 50, 76, 46, C4("#c8c8d8"), 1.0)
        # зелёный пояс и сердце на груди
        c.rect(33, 62, 63, 67, fill=C4("#2a8a4a"), radius=2)
        c.circle(48, 55, 4.4, fill=C4("#2aa85a"))
        c.circle(48, 55, 2.0, fill=C4("#7affb0"))
        # наколенники-сердца
        c.circle(42, 77, 3.4, fill=C4("#2aa85a"))
        c.circle(54, 77, 3.4, fill=C4("#2aa85a"))
        c.circle(42, 77, 1.4, fill=C4("#7affb0"))
        c.circle(54, 77, 1.4, fill=C4("#7affb0"))
        # зелёная повязка с сердцем
        acc_headband(c, C4("#2a8a4a"))
        c.circle(33, 29.4, 3.0, fill=C4("#2aa85a"))
        # алые вампирские глаза
        c.line(39, 41, 45, 41, C4("#ff3a3a"), 1.4)
        c.line(51, 41, 57, 41, C4("#ff3a3a"), 1.4)
    draw_hero(dict(file="dio", top=C4("#f2c84a"), trim=C4("#2a8a4a"), pants=C4("#e8b83a"),
                   hair=C4("#f5dc74"), style="spiky", eye=C4("#ff3a3a"), skin=C4("#f2dcc8"),
                   belt=C4("#2a8a4a"), emblem=C4("#2aa85a"), aura=C4("#ffd24a"), glow_r=38,
                   cape=C4("#e8bc44")),
               extras=dio_extra)

    # ---------------- Диаволо: длинные волосы в розовых пятнах, тёмный плащ ----
    def diavolo_extra(c):
        for (hx, hy, hr) in [(31, 28, 2.6), (40, 21, 2.2), (57, 22, 2.4), (65, 30, 2.6),
                             (29, 44, 2.4), (68, 44, 2.4), (30, 58, 2.2), (67, 57, 2.2)]:
            c.circle(hx, hy, hr, fill=C4("#ff4a8a"))
        # открытая грудь с узором-крестом
        c.poly([(41, 50), (55, 50), (52, 64), (44, 64)], fill=C4("#f0c9a4"))
        c.line(45, 53, 51, 61, C4("#ff4a8a"), 1.4)
        c.line(51, 53, 45, 61, C4("#ff4a8a"), 1.4)
        # наплечники плаща
        c.poly([(30, 48), (38, 46), (36, 62), (26, 58)], fill=C4("#3a1a44"))
        c.poly([(66, 48), (58, 46), (60, 62), (70, 58)], fill=C4("#31163a"))
        # золотые браслеты
        c.rect(25, 66, 33, 70, fill=C4("#ffb84a"), radius=2)
        c.rect(63, 66, 71, 70, fill=C4("#ffb84a"), radius=2)
    draw_hero(dict(file="diavolo", top=C4("#2a1630"), trim=C4("#ff3a6a"), pants=C4("#241028"),
                   hair=C4("#1c1420"), style="long", eye=C4("#8ae06a"), skin=C4("#f0c9a4"),
                   belt=C4("#ffb84a"), emblem=C4("#ff3a6a"), aura=C4("#ff2a55"), glow_r=38,
                   cape=C4("#33163e")),
               extras=diavolo_extra)

    # ---------------- Доппио: юный, фиолетовый свитер, розовые брюки ------------
    def doppio_extra(c):
        for (hx, hy, hr) in [(36, 27, 2.2), (49, 21, 2.0), (60, 27, 2.2), (33, 33, 1.8)]:
            c.circle(hx, hy, hr, fill=C4("#ff7ab0"))
        # ворот свитера
        c.poly([(40, 47), (56, 47), (52, 53), (44, 53)], fill=C4("#a070d8"))
        # большие добрые глаза
        c.ellipse(41.4, 41.4, 4.4, 5.0, fill=C4("#fbfbff"))
        c.ellipse(54.6, 41.4, 4.4, 5.0, fill=C4("#fbfbff"))
        c.circle(42.0, 41.8, 2.8, fill=C4("#8a4aff"))
        c.circle(55.2, 41.8, 2.8, fill=C4("#8a4aff"))
        c.circle(40.8, 40.4, 1.1, fill=C4("#ffffff"))
        c.circle(54.0, 40.4, 1.1, fill=C4("#ffffff"))
    draw_hero(dict(file="doppio", top=C4("#7a4a9a"), trim=C4("#a070d8"), pants=C4("#e86a9a"),
                   hair=C4("#241c2c"), style="short", eye=C4("#b06aff"), skin=C4("#f6dcc4"),
                   belt=C4("#e86a9a"), emblem=C4("#c88aff"), aura=C4("#b06aff"), glow_r=30),
               extras=doppio_extra)


# ================================================================== МОНСТРЫ

def eye(cv, x, y, r, col, look=0.0):
    cv.circle(x, y, r, fill=C4("#fbfbff"))
    cv.circle(x + look, y, r * 0.66, fill=col)
    cv.circle(x + look - r * 0.28, y - r * 0.32, r * 0.26, fill=C4("#ffffff"))


def glow_eye(cv, x, y, r, col):
    cv.glow(x, y, r * 2.6, col, 0.85)
    cv.circle(x, y, r, fill=col)
    cv.circle(x, y, r * 0.45, fill=shade(col, 1.5))


def mob_rat():
    cv = Cv(72, 72)
    body = C4("#7a6350")
    cv.poly([(10, 52), (4, 44), (2, 56), (12, 58)], fill=shade(body, 0.8))       # хвост
    cv.ellipse(36, 48, 22, 15, fill=body)
    cv.ellipse(36, 53, 17, 9, fill=shade(body, 1.16))
    cv.ellipse(54, 38, 15, 13, fill=body)
    cv.poly([(62, 34), (72, 38), (63, 44)], fill=shade(body, 0.9))
    cv.circle(58, 30, 7, fill=shade(body, 0.95))
    cv.circle(58, 30, 4, fill=C4("#c98f8f"))
    cv.circle(46, 29, 6, fill=shade(body, 0.95))
    cv.circle(46, 29, 3.2, fill=C4("#c98f8f"))
    glow_eye(cv, 56, 36, 2.6, C4("#ff5a4a"))
    cv.poly([(60, 44), (62, 47), (64, 44)], fill=C4("#f6e7e0"))
    cv.circle(66, 40, 2.0, fill=C4("#f08a8a"))
    return cv.save(DIR_SPR, "rat", ow=1.5)


def mob_boar():
    cv = Cv(80, 80)
    body = C4("#5c4433")
    cv.ellipse(38, 52, 26, 20, fill=body)
    cv.ellipse(38, 58, 21, 13, fill=shade(body, 1.14))
    for x in (20, 44, 56):
        cv.poly([(x, 34), (x + 8, 22), (x + 12, 36)], fill=C4("#2f2318"))     # щетина
    cv.ellipse(60, 42, 18, 16, fill=body)
    cv.ellipse(66, 48, 11, 9, fill=shade(body, 1.2))                            # пятачок
    cv.circle(69, 48, 2.2, fill=C4("#3a2a20"))
    cv.circle(65, 46, 2.2, fill=C4("#3a2a20"))
    cv.poly([(52, 30), (54, 18), (60, 30)], fill=C4("#3a2a1c"))                 # уши
    cv.poly([(60, 52), (64, 60), (58, 60)], fill=C4("#f0e8d8"))                 # клыки
    cv.poly([(66, 52), (70, 58), (64, 59)], fill=C4("#f0e8d8"))
    glow_eye(cv, 58, 38, 2.8, C4("#ffb03a"))
    for x in (22, 34, 48):
        cv.rect(x, 66, x + 7, 80, fill=shade(body, 0.7), radius=3)
    return cv.save(DIR_SPR, "boar", ow=1.6)


def mob_crow():
    cv = Cv(72, 72)
    body = C4("#22242e")
    cv.poly([(4, 34), (24, 22), (20, 46)], fill=shade(body, 0.85))              # крыло
    cv.poly([(60, 30), (72, 16), (68, 44)], fill=shade(body, 0.85))
    cv.ellipse(38, 42, 20, 15, fill=body)
    cv.ellipse(38, 47, 14, 9, fill=shade(body, 1.3))
    cv.circle(56, 32, 11, fill=body)
    cv.poly([(64, 30), (74, 34), (64, 37)], fill=C4("#e8b23a"))                 # клюв
    glow_eye(cv, 58, 29, 2.4, C4("#ffe066"))
    cv.poly([(30, 54), (42, 52), (36, 68)], fill=shade(body, 0.8))              # хвост
    cv.line(48, 62, 50, 70, C4("#e8b23a"), 1.6, True)
    cv.line(40, 62, 40, 70, C4("#e8b23a"), 1.6, True)
    return cv.save(DIR_SPR, "crow", ow=1.5)


def mob_wasp():
    cv = Cv(72, 72)
    yel = C4("#f2c93a")
    cv.ellipse(30, 40, 12, 8, fill=C4("#dce8f5"), outline=C4("#9fb4cc"), width=1.6)
    cv.ellipse(46, 34, 13, 8, fill=C4("#dce8f5"), outline=C4("#9fb4cc"), width=1.6)
    cv.ellipse(40, 46, 20, 12, fill=yel)
    for x in (30, 38, 46, 54):
        cv.line(x, 36, x - 3, 56, C4("#2a2010"), 3.4)
    cv.circle(60, 38, 10, fill=C4("#3a2a18"))
    cv.poly([(66, 34), (78, 30), (68, 40)], fill=C4("#2a2010"))                 # жало/нос
    glow_eye(cv, 63, 35, 2.6, C4("#7affd2"))
    cv.poly([(22, 52), (14, 66), (26, 60)], fill=C4("#2a2010"))
    cv.poly([(44, 56), (40, 70), (52, 62)], fill=C4("#2a2010"))
    cv.ellipse(40, 46, 12, 4, fill=C4("#2a2010"))
    return cv.save(DIR_SPR, "wasp", ow=1.5)


# ---------------- Эльфийский лес: осквернённые существа ---------------------

def mob_treant():
    """Осквернённый энт. Специально НЕ похож на фоновые деревья:
    фиолетово-бурая кора, светящиеся багровые трещины, горящие глаза,
    когтистые ветви-руки, рваный силуэт и фиолетовая аура скверны."""
    cv = Cv(96, 96)
    bark = C4("#40303c")
    bark2 = C4("#5c4453")
    cv.glow(48, 52, 40, C4("#a03cff"), 0.45)
    # корни-ноги
    for x in (32, 46, 60):
        cv.poly([(x - 7, 74), (x + 7, 74), (x + 3, 92), (x - 12, 90)], fill=shade(bark, 0.8))
    # тело
    cv.poly([(30, 44), (66, 44), (64, 78), (32, 78)], fill=bark)
    cv.poly([(38, 46), (58, 46), (56, 76), (40, 76)], fill=bark2)
    # светящиеся трещины
    for pts in ([(44, 50), (42, 60), (46, 66)], [(52, 52), (54, 62), (50, 72)],
                [(38, 56), (40, 64)], [(60, 54), (58, 64)]):
        cv.bez(pts, C4("#ff3a6e"), 2.0)
    cv.glow(48, 60, 14, C4("#ff3a6e"), 0.55)
    # голова — рваная, с горящими глазами и зубастой пастью
    cv.poly([(28, 22), (40, 12), (48, 20), (58, 10), (68, 22), (66, 42), (30, 42)], fill=bark)
    cv.poly([(34, 24), (62, 24), (60, 40), (36, 40)], fill=shade(bark2, 1.1))
    glow_eye(cv, 41, 31, 4.0, C4("#ff2a5a"))
    glow_eye(cv, 56, 31, 4.0, C4("#ff2a5a"))
    for i in range(5):
        cv.poly([(40 + i * 4, 36), (43 + i * 4, 42), (46 + i * 4, 36)], fill=C4("#ffd8e2"))
    # ветви-руки с когтями
    cv.bez([(30, 50), (16, 44), (10, 28)], bark, 6.0)
    cv.bez([(10, 28), (4, 22)], C4("#c8b0c0"), 3.0)
    cv.bez([(10, 28), (12, 18)], C4("#c8b0c0"), 3.0)
    cv.bez([(66, 50), (82, 46), (88, 30)], bark, 6.0)
    cv.bez([(88, 30), (94, 24)], C4("#c8b0c0"), 3.0)
    cv.bez([(88, 30), (86, 20)], C4("#c8b0c0"), 3.0)
    # мох и шипы
    cv.ellipse(40, 44, 8, 3, fill=C4("#3c6b46"))
    cv.ellipse(58, 46, 7, 3, fill=C4("#3c6b46"))
    for (x, y) in [(24, 60), (72, 62), (30, 40), (66, 38)]:
        cv.poly([(x, y), (x + 3, y - 8), (x + 6, y)], fill=C4("#7a5a7a"))
    return cv.save(DIR_SPR, "treant", ow=1.9)


def mob_hound():
    cv = Cv(80, 80)
    body = C4("#2c1f33")
    cv.poly([(8, 44), (2, 30), (14, 38)], fill=shade(body, 0.8))                # хвост
    cv.ellipse(36, 46, 24, 15, fill=body)
    cv.ellipse(36, 51, 18, 9, fill=shade(body, 1.25))
    cv.ellipse(58, 38, 15, 13, fill=body)
    cv.poly([(52, 26), (50, 10), (60, 24)], fill=C4("#1d1424"))                 # уши
    cv.poly([(62, 26), (66, 10), (70, 28)], fill=C4("#1d1424"))
    cv.poly([(66, 40), (80, 44), (66, 50)], fill=shade(body, 0.9))              # морда
    for i in range(4):
        cv.poly([(66 + i * 3, 46), (68 + i * 3, 52), (70 + i * 3, 46)], fill=C4("#f0e0f0"))
    glow_eye(cv, 58, 36, 3.0, C4("#b04aff"))
    for x in (22, 36, 52):
        cv.rect(x, 58, x + 8, 78, fill=shade(body, 0.7), radius=3)
    cv.poly([(30, 32), (36, 22), (42, 34)], fill=C4("#4a3160"))
    return cv.save(DIR_SPR, "hound", ow=1.6)


def mob_wraith():
    cv = Cv(80, 80)
    clo = C4("#26384a")
    cv.glow(40, 40, 30, C4("#4ad8ff"), 0.4)
    cv.poly([(24, 34), (40, 10), (56, 34), (64, 74), (52, 66), (40, 78), (28, 66), (16, 74)],
            fill=clo)
    cv.poly([(30, 36), (40, 16), (50, 36), (46, 62), (34, 62)], fill=shade(clo, 1.35))
    cv.poly([(30, 36), (40, 30), (50, 36), (44, 52), (36, 52)], fill=C4("#0c1420"))   # лицо
    glow_eye(cv, 35, 40, 3.2, C4("#7affff"))
    glow_eye(cv, 46, 40, 3.2, C4("#7affff"))
    cv.poly([(22, 44), (16, 56), (26, 50)], fill=shade(clo, 0.8))
    cv.poly([(58, 44), (66, 54), (56, 50)], fill=shade(clo, 0.8))
    cv.arc(40, 46, 4, 3, 20, 160, C4("#9ff5ff"), 1.2)
    for y in (62, 70):
        cv.ellipse(40, y, 12, 3, fill=C4("#3ad0ff", ))
    return cv.save(DIR_SPR, "wraith", ow=1.6)


def mob_wisp():
    cv = Cv(72, 72)
    cv.glow(36, 36, 26, C4("#7affc8"), 0.6)
    cv.circle(36, 36, 15, fill=C4("#8affd0"))
    cv.circle(36, 34, 10, fill=C4("#e6fff5"))
    cv.circle(33, 31, 5, fill=C4("#ffffff"))
    for i, (dx, dy) in enumerate([(-4, 18), (6, 16), (0, 22)]):
        cv.poly([(36 + dx - 5, 42), (36 + dx + 5, 42), (36 + dx + (i - 1) * 4, 60)], fill=C4("#5ce8b0"))
    glow_eye(cv, 31, 36, 2.0, C4("#0a3a2a"))
    glow_eye(cv, 42, 36, 2.0, C4("#0a3a2a"))
    return cv.save(DIR_SPR, "wisp", ow=1.5)


# ---------------- Горы ------------------------------------------------------

def mob_golem():
    cv = Cv(96, 96)
    rock = C4("#6b6f78")
    rock2 = C4("#8d929c")
    cv.rect(24, 34, 72, 78, fill=rock, radius=14)
    cv.rect(32, 24, 64, 44, fill=rock2, radius=12)
    cv.rect(24, 44, 36, 74, fill=shade(rock, 0.85), radius=8)                    # руки
    cv.rect(60, 44, 72, 74, fill=shade(rock, 0.85), radius=8)
    cv.rect(30, 74, 46, 92, fill=shade(rock, 0.75), radius=8)                    # ноги
    cv.rect(50, 74, 66, 92, fill=shade(rock, 0.75), radius=8)
    for (x, y, r) in [(40, 40, 3), (56, 52, 4), (34, 62, 3), (62, 68, 3), (46, 30, 2.5)]:
        cv.circle(x, y, r, fill=shade(rock, 0.7))
    glow_eye(cv, 40, 34, 3.4, C4("#66e0ff"))
    glow_eye(cv, 56, 34, 3.4, C4("#66e0ff"))
    cv.bez([(44, 44), (48, 50), (54, 44)], C4("#3a8fbf"), 1.6)
    cv.poly([(30, 22), (36, 12), (42, 24)], fill=C4("#eaf4ff"))                  # снег на плечах
    cv.poly([(54, 24), (62, 14), (68, 26)], fill=C4("#eaf4ff"))
    return cv.save(DIR_SPR, "golem", ow=1.9)


def mob_snow_wolf():
    cv = Cv(84, 84)
    fur = C4("#cfd9e6")
    cv.poly([(6, 44), (0, 26), (16, 40)], fill=shade(fur, 0.82))                 # хвост
    cv.ellipse(36, 48, 25, 16, fill=fur)
    cv.ellipse(36, 53, 19, 10, fill=C4("#f2f7ff"))
    cv.ellipse(60, 40, 15, 13, fill=fur)
    cv.poly([(54, 28), (52, 10), (62, 26)], fill=shade(fur, 0.88))
    cv.poly([(64, 28), (68, 10), (72, 30)], fill=shade(fur, 0.88))
    cv.poly([(68, 42), (82, 46), (68, 52)], fill=C4("#e8f0fb"))
    cv.circle(80, 45, 2.2, fill=C4("#3a4a5a"))
    glow_eye(cv, 60, 38, 3.0, C4("#4ac8ff"))
    for x in (22, 36, 52):
        cv.rect(x, 60, x + 8, 82, fill=shade(fur, 0.75), radius=4)
    for (x, y) in [(28, 36), (40, 34), (48, 38)]:
        cv.poly([(x, y), (x + 4, y - 8), (x + 8, y + 1)], fill=C4("#f6fbff"))
    return cv.save(DIR_SPR, "snow_wolf", ow=1.7)


def mob_bat():
    cv = Cv(76, 76)
    body = C4("#2a2438")
    for sx in (-1, 1):
        pts = [(38 + sx * 4, 38), (38 + sx * 22, 22), (38 + sx * 34, 30),
               (38 + sx * 28, 46), (38 + sx * 20, 38), (38 + sx * 12, 48)]
        cv.poly(pts, fill=shade(body, 1.15))
        cv.line(38 + sx * 4, 38, 38 + sx * 30, 32, C4("#4a3f66"), 1.4)
    cv.ellipse(38, 42, 11, 13, fill=body)
    cv.circle(38, 30, 10, fill=body)
    cv.poly([(29, 24), (30, 10), (38, 22)], fill=body)                           # уши
    cv.poly([(47, 24), (46, 10), (38, 22)], fill=body)
    glow_eye(cv, 34, 30, 2.6, C4("#ff5a7a"))
    glow_eye(cv, 42, 30, 2.6, C4("#ff5a7a"))
    cv.poly([(35, 36), (37, 40), (39, 36)], fill=C4("#f0e8f0"))
    cv.poly([(40, 36), (42, 40), (44, 36)], fill=C4("#f0e8f0"))
    return cv.save(DIR_SPR, "bat", ow=1.6)


def mob_wyvern():
    cv = Cv(112, 112)
    body = C4("#5a4a6b")
    wing = C4("#7a5f8f")
    cv.poly([(44, 52), (6, 12), (14, 44), (30, 40), (34, 58), (46, 62)], fill=wing)   # крыло
    cv.poly([(62, 50), (104, 10), (98, 44), (82, 40), (76, 58), (62, 60)], fill=wing)
    cv.line(44, 52, 10, 16, shade(wing, 1.3), 1.6)
    cv.line(62, 50, 100, 14, shade(wing, 1.3), 1.6)
    cv.ellipse(52, 62, 20, 15, fill=body)
    cv.ellipse(52, 68, 15, 9, fill=shade(body, 1.3))
    cv.bez([(36, 70), (22, 86), (4, 88)], body, 8.0)                             # хвост
    cv.poly([(4, 88), (14, 80), (18, 92)], fill=C4("#8a6aa8"))
    cv.circle(70, 42, 13, fill=body)                                             # голова
    cv.poly([(78, 42), (100, 46), (78, 54)], fill=shade(body, 1.2))              # морда
    glow_eye(cv, 72, 38, 3.2, C4("#ffd24a"))
    cv.poly([(66, 28), (72, 14), (78, 30)], fill=C4("#3a2f4a"))                  # рог
    cv.poly([(80, 50), (84, 58), (76, 56)], fill=C4("#f2e8d0"))
    for i in range(3):
        cv.poly([(78 + i * 5, 46), (80 + i * 5, 50), (82 + i * 5, 46)], fill=C4("#f2e8d0"))
    cv.poly([(42, 74), (52, 74), (48, 96)], fill=shade(body, 0.8))               # лапы
    cv.poly([(58, 72), (68, 72), (64, 94)], fill=shade(body, 0.8))
    for i in range(4):
        cv.poly([(46 + i * 5, 54), (49 + i * 5, 46), (52 + i * 5, 54)], fill=C4("#8a6aa8"))
    return cv.save(DIR_SPR, "wyvern", ow=1.9)


# ---------------- Гуманоидные мобы (та же база, свои палитры) ---------------

def mob_humanoids():
    # Разбойник (лес) — стреляет кинжалами
    def bandit_extra(c):
        c.poly([(28, 30), (48, 16), (68, 30), (62, 26), (48, 22), (34, 26)], fill=C4("#2a1c1c"))
        c.rect(34, 34, 62, 44, fill=C4("#7a2a2a"), radius=4)
    draw_hero(dict(anim=4, file="bandit", top=C4("#4a3a2a"), trim=C4("#7a2a2a"), pants=C4("#2e2418"),
                   hair=C4("#2a1c1c"), style="short", eye=C4("#e8a03a"),
                   belt=C4("#8a7a4a"), emblem=C4("#c0a060"),
                   weapon=lambda c: w_knife(c)),
               extras=bandit_extra)
    # Тёмный эльф (эльфийский лес) — стреляет тёмными стрелами
    def delf_extra(c):
        c.poly([(22, 40), (30, 26), (34, 40)], fill=C4("#c8b8e8"))
        c.poly([(74, 40), (66, 26), (62, 40)], fill=C4("#c8b8e8"))
        c.circle(48, 50, 4.0, fill=C4("#8a4ad8"))
        c.rect(30, 30, 66, 34, fill=C4("#2a2040"), radius=2)
    draw_hero(dict(anim=4, file="dark_elf", top=C4("#2a2340"), trim=C4("#7a4ac8"), pants=C4("#1c1830"),
                   hair=C4("#e8e4ff"), style="long", eye=C4("#b06aff"), skin=C4("#cfc0e8"),
                   belt=C4("#7a4ac8"), emblem=C4("#b06aff"), aura=C4("#8a4ae0"),
                   weapon=lambda c: w_bow(c, C4("#3a2a55"), C4("#c8a8ff"))),
               extras=delf_extra)
    # Ледяной шаман (горы) — стреляет ледяными осколками
    def shaman_extra(c):
        c.poly([(30, 22), (48, 6), (66, 22), (60, 30), (36, 30)], fill=C4("#cfe8ff"))
        c.poly([(40, 30), (56, 30), (52, 66), (48, 70), (44, 66)], fill=C4("#eaf4ff"))
        c.bez([(36, 44), (44, 52), (52, 44), (60, 52)], C4("#8ad8ff"), 1.6)
    draw_hero(dict(anim=4, file="ice_shaman", top=C4("#2a4a7a"), trim=C4("#8ad8ff"), pants=C4("#1c3050"),
                   hair=C4("#dff0ff"), style="long", eye=C4("#8ae8ff"), skin=C4("#bcd8f0"),
                   belt=C4("#8ad8ff"), emblem=C4("#cfe8ff"), aura=C4("#6ac8ff"),
                   weapon=lambda c: w_staff(c, C4("#8ae8ff"), C4("#3a5a8a"))),
               extras=shaman_extra)
    # Суккуб (комната отаку) — стреляет сердечками
    def succ_extra(c):
        for sx in (-1, 1):
            c.poly([(48 + sx * 14, 30), (48 + sx * 34, 14), (48 + sx * 30, 44), (48 + sx * 16, 40)],
                   fill=C4("#5a2a58"))
            c.poly([(48 + sx * 14, 34), (48 + sx * 26, 24), (48 + sx * 24, 40)], fill=C4("#7a3a78"))
        c.poly([(38, 22), (42, 8), (48, 20)], fill=C4("#e04a7a"))
        c.poly([(58, 22), (54, 8), (48, 20)], fill=C4("#e04a7a"))
        c.bez([(60, 60), (76, 66), (72, 52)], C4("#e04a7a"), 2.4)
        c.poly([(72, 54), (76, 46), (80, 56)], fill=C4("#e04a7a"))
    draw_hero(dict(anim=4, file="succubus", top=C4("#5a1f3a"), trim=C4("#e04a7a"), pants=C4("#3a1226"),
                   hair=C4("#2a1030"), style="long", eye=C4("#ff4a8a"), skin=C4("#e8b8d8"),
                   belt=C4("#e04a7a"), emblem=C4("#ff6aa0"), aura=C4("#ff4a8a")),
               extras=succ_extra)


    # Ведьмочка на метле (комната отаку)
    def witch_extra(c):
        acc_hat(c, C4("#3a2340"), C4("#ffb84a"))
        c.poly([(30, 30), (66, 30), (60, 26), (48, 22), (36, 26)], fill=C4("#3a2340"))
    draw_hero(dict(anim=4, file="witch", top=C4("#4a2a58"), trim=C4("#c86ad8"), pants=C4("#2a1830"),
                   hair=C4("#c86ad8"), style="long", eye=C4("#ffd24a"),
                   belt=C4("#ffb84a"), emblem=C4("#c86ad8"), aura=C4("#b04ad8"),
                   weapon=lambda c: w_broom(c)),
               extras=witch_extra)
    # Нэко-тян
    def neko_extra(c):
        c.poly([(32, 24), (28, 6), (42, 20)], fill=C4("#f0a84a"))
        c.poly([(64, 24), (68, 6), (54, 20)], fill=C4("#f0a84a"))
        c.circle(48, 20, 6, fill=C4("#f0a84a"))
        c.circle(48, 20, 3.2, fill=C4("#ffd0a0"))
        for i in range(3):
            c.line(30 + i * 2, 43, 40 + i * 2, 43, C4("#7a5a3a"), 0.9)
        c.bez([(62, 62), (80, 58), (76, 40)], C4("#f0a84a"), 3.0)
    draw_hero(dict(anim=4, file="neko", top=C4("#f2f2f8"), trim=C4("#e04a6a"), pants=C4("#e04a6a"),
                   hair=C4("#f0a84a"), style="long", eye=C4("#4ad8a8"),
                   belt=C4("#e04a6a"), emblem=C4("#ffd84a"), aura=C4("#ffb04a")),
               extras=neko_extra)
    # Гяру с битой
    def gyaru_extra(c):
        c.poly([(30, 26), (48, 16), (66, 26), (60, 22), (48, 20), (36, 22)], fill=C4("#f2d24a"))
        c.circle(30, 44, 2.6, fill=C4("#ffe066"))
    draw_hero(dict(anim=4, file="gyaru", top=C4("#f2e6c8"), trim=C4("#e08a4a"), pants=C4("#d84a5a"),
                   hair=C4("#f2d24a"), style="long", eye=C4("#c84a8a"), skin=C4("#e8b88a"),
                   belt=C4("#e08a4a"), emblem=C4("#ffd24a"), aura=C4("#ffc04a"),
                   weapon=lambda c: w_bat(c)),
               extras=gyaru_extra)
    # Мейдочка с ножом
    def maid_extra(c):
        c.rect(30, 26, 66, 30, fill=C4("#ffffff"), radius=2)
        c.rect(38, 30, 46, 40, fill=C4("#2a2a36"), radius=1)
        c.poly([(30, 56), (66, 56), (70, 80), (26, 80)], fill=C4("#2a2a36"))
        c.poly([(26, 80), (70, 80), (66, 74), (30, 74)], fill=C4("#ffffff"))
    draw_hero(dict(anim=4, file="maid", top=C4("#2a2a36"), trim=C4("#ffffff"), pants=C4("#ffffff"),
                   hair=C4("#3a2a4a"), style="bun", eye=C4("#e04a6a"),
                   belt=C4("#ffffff"), emblem=C4("#e04a6a"), aura=C4("#b0b0ff"),
                   weapon=lambda c: w_knife(c)),
               extras=maid_extra)


# ================================================================== БОССЫ

def boss_bear():
    cv = Cv(168, 168)
    fur = C4("#1b1a22")
    fur2 = C4("#2c2b36")
    cv.glow(84, 92, 74, C4("#ff3a3a"), 0.35)
    cv.ellipse(84, 104, 54, 44, fill=fur)                              # тело
    cv.ellipse(84, 116, 40, 28, fill=fur2)
    # лапы
    for x in (40, 128):
        cv.ellipse(x, 140, 22, 18, fill=shade(fur, 1.1))
        for i in range(4):
            cv.poly([(x - 16 + i * 9, 152), (x - 12 + i * 9, 164), (x - 8 + i * 9, 152)],
                    fill=C4("#e8e0d8"))
    # голова
    cv.ellipse(84, 56, 42, 36, fill=fur)
    cv.ellipse(62, 34, 15, 15, fill=fur)                               # уши
    cv.ellipse(106, 34, 15, 15, fill=fur)
    cv.ellipse(62, 34, 8, 8, fill=C4("#4a3a3a"))
    cv.ellipse(106, 34, 8, 8, fill=C4("#4a3a3a"))
    cv.ellipse(84, 74, 24, 18, fill=fur2)                              # морда
    cv.ellipse(84, 66, 10, 7, fill=C4("#0e0e14"))                      # нос
    cv.poly([(74, 82), (84, 92), (94, 82)], fill=C4("#3a1414"))
    for i in range(4):
        cv.poly([(76 + i * 6, 82), (79 + i * 6, 90), (82 + i * 6, 82)], fill=C4("#f2eae0"))
    glow_eye(cv, 66, 52, 7.0, C4("#ff2a2a"))
    glow_eye(cv, 102, 52, 7.0, C4("#ff2a2a"))
    cv.bez([(52, 60), (44, 74), (50, 88)], C4("#5a2a2a"), 2.6)         # шрам
    cv.bez([(20, 92), (10, 108), (18, 118)], fur, 12.0)                # лапы-руки
    cv.bez([(148, 92), (158, 108), (150, 118)], fur, 12.0)
    for i in range(3):
        cv.poly([(6 + i * 4, 112), (10 + i * 4, 128), (16 + i * 4, 114)], fill=C4("#e8e0d8"))
        cv.poly([(146 + i * 4, 114), (150 + i * 4, 128), (154 + i * 4, 112)], fill=C4("#e8e0d8"))
    return cv.save(DIR_SPR, "bear_boss", ow=2.2)


def boss_elf_king():
    cv = Cv(168, 168)
    robe = C4("#2a1c3a")
    robe2 = C4("#4a2a6a")
    skin = C4("#cfc0e8")
    cv.glow(84, 88, 76, C4("#a03cff"), 0.45)
    cv.poly([(58, 66), (110, 66), (128, 156), (40, 156)], fill=robe)   # мантия
    cv.poly([(70, 70), (98, 70), (104, 154), (64, 154)], fill=robe2)
    for x in (60, 78, 96, 112):                                        # светящиеся полосы
        cv.bez([(x, 84), (x + 4, 118), (x - 2, 150)], C4("#c04aff"), 2.0)
    cv.poly([(60, 60), (74, 42), (84, 56), (94, 42), (108, 60)], fill=robe2)   # воротник
    cv.ellipse(84, 44, 26, 26, fill=skin)                              # голова
    cv.poly([(28, 46), (60, 34), (62, 46)], fill=skin)                 # уши
    cv.poly([(140, 46), (108, 34), (106, 46)], fill=skin)
    cv.poly([(54, 30), (84, 6), (114, 30), (104, 22), (84, 18), (64, 22)], fill=C4("#e8c04a"))
    for i in range(5):                                                 # корона-шипы
        cv.poly([(58 + i * 13, 28), (62 + i * 13, 8), (68 + i * 13, 28)], fill=C4("#f2d45a"))
    glow_eye(cv, 74, 44, 5.0, C4("#ff3aff"))
    glow_eye(cv, 96, 44, 5.0, C4("#ff3aff"))
    cv.line(78, 56, 92, 56, C4("#3a1a4a"), 2.0)                        # рот
    cv.bez([(60, 76), (34, 96), (28, 74)], robe, 11.0)                 # руки
    cv.bez([(108, 76), (134, 96), (140, 74)], robe, 11.0)
    cv.bez([(140, 74), (146, 30), (140, 14)], C4("#6a4a2a"), 5.0)      # посох
    cv.circle(140, 12, 10, fill=C4("#c04aff"))
    cv.circle(140, 12, 5, fill=C4("#f2d0ff"))
    cv.poly([(122, 30), (128, 14), (134, 30)], fill=C4("#4a2a6a"))
    return cv.save(DIR_SPR, "elf_king", ow=2.2)


def boss_dragon():
    cv = Cv(168, 168)
    body = C4("#5a1f2a")
    body2 = C4("#8a2a36")
    wing = C4("#3a1420")
    cv.glow(84, 88, 78, C4("#ff6a2a"), 0.4)
    # крылья
    cv.poly([(74, 76), (6, 20), (16, 62), (40, 56), (36, 88), (70, 96)], fill=wing)
    cv.poly([(94, 76), (162, 20), (152, 62), (128, 56), (132, 88), (98, 96)], fill=wing)
    cv.line(74, 76, 12, 26, shade(wing, 1.6), 2.4)
    cv.line(94, 76, 156, 26, shade(wing, 1.6), 2.4)
    cv.line(74, 78, 40, 62, shade(wing, 1.4), 1.8)
    cv.line(94, 78, 128, 62, shade(wing, 1.4), 1.8)
    # хвост
    cv.bez([(60, 128), (26, 148), (8, 132)], body, 14.0)
    cv.poly([(2, 130), (18, 122), (16, 142)], fill=body2)
    # тело
    cv.ellipse(84, 108, 40, 34, fill=body)
    cv.ellipse(84, 116, 28, 22, fill=body2)
    for i in range(4):                                                # брюхо-чешуя
        cv.arc(84, 108 + i * 8, 22, 6, 20, 160, shade(body2, 1.4), 1.6)
    # шея и голова
    cv.poly([(70, 84), (98, 84), (92, 60), (76, 60)], fill=body)
    cv.ellipse(84, 54, 26, 22, fill=body)
    cv.poly([(100, 54), (140, 62), (100, 72)], fill=body2)             # морда
    cv.poly([(104, 66), (136, 66), (104, 74)], fill=C4("#3a1420"))
    for i in range(4):
        cv.poly([(104 + i * 8, 62), (108 + i * 8, 70), (112 + i * 8, 62)], fill=C4("#f6ecd8"))
    glow_eye(cv, 92, 46, 6.0, C4("#ffd24a"))
    cv.poly([(68, 38), (58, 12), (78, 34)], fill=C4("#2a1018"))        # рога
    cv.poly([(96, 38), (108, 12), (104, 38)], fill=C4("#2a1018"))
    for i in range(5):
        cv.poly([(70 + i * 12, 34), (74 + i * 12, 22), (80 + i * 12, 34)], fill=C4("#ff8a3a"))
    # лапы
    cv.poly([(56, 128), (76, 128), (70, 160)], fill=shade(body, 0.85))
    cv.poly([(92, 128), (112, 128), (104, 160)], fill=shade(body, 0.85))
    for i in range(3):
        cv.poly([(58 + i * 6, 158), (61 + i * 6, 166), (64 + i * 6, 158)], fill=C4("#f6ecd8"))
        cv.poly([(94 + i * 6, 158), (97 + i * 6, 166), (100 + i * 6, 158)], fill=C4("#f6ecd8"))
    cv.glow(120, 60, 16, C4("#ff9a2a"), 0.5)
    return cv.save(DIR_SPR, "dragon", ow=2.2)


def boss_otaku():
    cv = Cv(168, 168)
    skin = C4("#f0c9a4")
    shirt = C4("#d8d2c0")
    cv.glow(84, 96, 70, C4("#ffd24a"), 0.25)
    # ноги
    cv.rect(58, 132, 80, 164, fill=C4("#3a3a4a"), radius=8)
    cv.rect(90, 132, 112, 164, fill=C4("#3a3a4a"), radius=8)
    # огромный живот
    cv.ellipse(84, 108, 46, 40, fill=shirt)
    cv.ellipse(84, 118, 34, 26, fill=shade(shirt, 1.1))
    cv.circle(78, 118, 8, fill=C4("#b8a888"))                          # пятно
    cv.circle(96, 106, 5, fill=C4("#b8a888"))
    cv.bez([(70, 96), (78, 104), (72, 112)], C4("#8a7a5a"), 1.8)
    # руки
    cv.bez([(44, 100), (24, 118), (34, 136)], shirt, 13.0)
    cv.bez([(124, 100), (146, 118), (136, 136)], shirt, 13.0)
    cv.circle(34, 140, 9, fill=skin)
    cv.circle(136, 140, 9, fill=skin)
    # голова: лысеющая
    cv.ellipse(84, 58, 34, 32, fill=skin)
    cv.ellipse(84, 44, 30, 20, fill=shade(skin, 1.08))                 # блик лысины
    cv.ellipse(84, 34, 16, 7, fill=shade(skin, 1.16))
    for (x, y) in [(60, 44), (66, 36), (104, 36), (110, 44)]:          # редкие волосы
        cv.line(x, y, x + 2, y + 12, C4("#3a2a1a"), 2.0)
    # очки и безумные глаза
    for sx in (-1, 1):
        cv.ellipse(84 + sx * 14, 58, 12, 11, fill=None, outline=C4("#20202a"), width=2.6)
        cv.circle(84 + sx * 14, 58, 6, fill=C4("#ffffff"))
        cv.circle(84 + sx * 14, 58, 3, fill=C4("#22aa44"))
    cv.line(84, 56, 84, 56, C4("#20202a"), 2.0)
    cv.ellipse(84, 80, 13, 9, fill=C4("#7a2a2a"))                      # открытый рот
    cv.ellipse(84, 84, 8, 4, fill=C4("#3a1010"))
    cv.line(70, 44, 78, 42, C4("#3a2a1a"), 2.4)
    cv.line(98, 44, 90, 42, C4("#3a2a1a"), 2.4)
    # пот и слюна
    cv.poly([(52, 60), (56, 70), (48, 70)], fill=C4("#8ad8ff"))
    cv.poly([(116, 54), (120, 64), (112, 64)], fill=C4("#8ad8ff"))
    # фигурка аниме-тянки в руке
    fx_, fy_ = 146, 120
    cv.rect(fx_ - 8, fy_ - 20, fx_ + 8, fy_ + 10, fill=C4("#e86a8a"), radius=4)
    cv.circle(fx_, fy_ - 26, 10, fill=C4("#f2e0d0"))
    cv.poly([(fx_ - 12, fy_ - 30), (fx_ + 12, fy_ - 30), (fx_ + 10, fy_ - 44), (fx_ - 10, fy_ - 44)],
            fill=C4("#f2d24a"))
    cv.circle(fx_ - 4, fy_ - 26, 2.2, fill=C4("#3a5bbf"))
    cv.circle(fx_ + 4, fy_ - 26, 2.2, fill=C4("#3a5bbf"))
    cv.rect(fx_ - 10, fy_ + 10, fx_ + 10, fy_ + 16, fill=C4("#7a5a3a"), radius=2)
    return cv.save(DIR_SPR, "otaku_boss", ow=2.2)


# ================================================================== ПРОПСЫ

def prop_pine(name="pine", height=92, snow=False):
    cv = Cv(72, 96)
    green = C4("#2c5232") if not snow else C4("#2e5a3a")
    cv.rect(32, 76, 40, 94, fill=C4("#3a2a1c"))                        # ствол
    for i in range(4):
        y = 16 + i * 16
        w = 12 + i * 7
        cv.poly([(36, y), (36 + w, y + 26), (36 - w, y + 26)], fill=shade(green, 0.8 + i * 0.1))
        cv.poly([(36, y + 2), (36 + w * 0.5, y + 20), (36 - w * 0.5, y + 20)], fill=shade(green, 1.15))
        if snow:
            cv.poly([(36, y), (36 + w * 0.62, y + 14), (36 - w * 0.62, y + 14)], fill=C4("#e8f2ff"))
    return cv.save(DIR_PROP, name, ow=1.5)


def prop_tree(name="tree", leafy=C4("#35573b"), bark=C4("#4a3627")):
    cv = Cv(96, 104)
    cv.rect(42, 62, 54, 100, fill=bark)
    cv.rect(46, 40, 52, 70, fill=shade(bark, 0.9))
    for (x, y, r) in [(48, 34, 28), (28, 46, 18), (68, 46, 18), (40, 20, 16), (58, 24, 15)]:
        cv.circle(x, y, r, fill=leafy)
        cv.circle(x - r * 0.3, y - r * 0.35, r * 0.55, fill=shade(leafy, 1.22))
    cv.bez([(46, 60), (30, 52), (24, 60)], bark, 3.0)
    cv.bez([(50, 56), (66, 48), (72, 56)], bark, 3.0)
    return cv.save(DIR_PROP, name, ow=1.5)


def prop_bush(name="bush", col=C4("#37633f")):
    cv = Cv(72, 60)
    for (x, y, r) in [(36, 36, 18), (20, 42, 13), (52, 42, 13), (28, 28, 12), (46, 30, 12)]:
        cv.circle(x, y, r, fill=col)
        cv.circle(x - r * 0.3, y - r * 0.35, r * 0.5, fill=shade(col, 1.25))
    for (x, y) in [(22, 40), (40, 44), (54, 38)]:
        cv.circle(x, y, 2.2, fill=C4("#c84a5a"))
    return cv.save(DIR_PROP, name, ow=1.4)


def prop_mushroom(name="mushroom", cap=C4("#b03a3a"), glow=False):
    cv = Cv(56, 56)
    cv.rect(23, 30, 33, 46, fill=C4("#e8dccb"), radius=3)
    cv.poly([(8, 32), (28, 12), (48, 32)], fill=cap)
    cv.ellipse(28, 30, 20, 8, fill=shade(cap, 1.2))
    for (x, y, r) in [(20, 24, 3.2), (33, 22, 2.6), (28, 30, 2.2)]:
        cv.circle(x, y, r, fill=C4("#f2e8e0"))
    if glow:
        cv.glow(28, 26, 18, C4("#7affc0"), 0.5)
    return cv.save(DIR_PROP, name, ow=1.4)


def prop_rock(name="rock1", col=C4("#6b6f78"), size=(80, 64), snow=False):
    cv = Cv(size[0], size[1])
    w, h = size
    pts = [(w * 0.1, h * 0.9), (w * 0.16, h * 0.42), (w * 0.4, h * 0.14),
           (w * 0.68, h * 0.2), (w * 0.9, h * 0.56), (w * 0.82, h * 0.92)]
    cv.poly(pts, fill=col)
    cv.poly([(w * 0.4, h * 0.14), (w * 0.68, h * 0.2), (w * 0.6, h * 0.5), (w * 0.34, h * 0.46)],
            fill=shade(col, 1.25))
    cv.poly([(w * 0.1, h * 0.9), (w * 0.3, h * 0.52), (w * 0.34, h * 0.46), (w * 0.26, h * 0.9)],
            fill=shade(col, 0.78))
    cv.bez([(w * 0.5, h * 0.3), (w * 0.56, h * 0.5), (w * 0.48, h * 0.66)], shade(col, 0.6), 1.4)
    if snow:
        cv.poly([(w * 0.16, h * 0.44), (w * 0.4, h * 0.14), (w * 0.68, h * 0.2), (w * 0.76, h * 0.36),
                 (w * 0.5, h * 0.4), (w * 0.3, h * 0.34)], fill=C4("#eaf4ff"))
        cv.poly([(w * 0.2, h * 0.86), (w * 0.34, h * 0.6), (w * 0.42, h * 0.86)], fill=C4("#dfeeff"))
    return cv.save(DIR_PROP, name, ow=1.6)


def prop_boulder():
    return prop_rock("boulder", C4("#8f96a4"), (120, 96), snow=True)


def prop_dead_tree():
    cv = Cv(84, 100)
    bark = C4("#3a3038")
    cv.poly([(36, 96), (44, 96), (42, 40), (38, 40)], fill=bark)
    cv.bez([(40, 56), (22, 40), (14, 26)], bark, 5.0)
    cv.bez([(42, 48), (62, 34), (70, 18)], bark, 5.0)
    cv.bez([(40, 40), (34, 22), (28, 12)], bark, 4.0)
    cv.bez([(42, 34), (50, 18), (58, 8)], bark, 4.0)
    cv.bez([(14, 26), (8, 18)], bark, 3.0)
    cv.bez([(70, 18), (78, 12)], bark, 3.0)
    cv.poly([(30, 96), (50, 96), (46, 88), (34, 88)], fill=shade(bark, 0.8))
    return cv.save(DIR_PROP, "dead_tree", ow=1.5)


def prop_ice_crystal():
    cv = Cv(72, 84)
    cv.glow(36, 46, 26, C4("#7ad8ff"), 0.4)
    for (x, h, w) in [(26, 44, 10), (40, 60, 12), (54, 40, 9)]:
        cv.poly([(x, 78), (x - w, 78 - h * 0.5), (x, 78 - h), (x + w, 78 - h * 0.5)], fill=C4("#8ad8ff"))
        cv.poly([(x, 78 - h), (x + w, 78 - h * 0.5), (x + 2, 78 - h * 0.4)], fill=C4("#dcf4ff"))
    return cv.save(DIR_PROP, "ice_crystal", ow=1.5)


def prop_snow_patch():
    cv = Cv(96, 60)
    cv.ellipse(48, 34, 44, 22, fill=C4("#e8f2ff"))
    cv.ellipse(38, 28, 24, 12, fill=C4("#f8fcff"))
    cv.ellipse(64, 40, 20, 10, fill=C4("#d8e8fa"))
    return cv.save(DIR_PROP, "snow_patch", ow=1.2)


def prop_flower(col=C4("#c86ad8")):
    cv = Cv(48, 56)
    cv.line(24, 30, 24, 52, C4("#3a6a3a"), 2.2)
    for i in range(5):
        a = i * 72 * math.pi / 180
        cv.circle(24 + math.cos(a) * 9, 22 + math.sin(a) * 9, 6.5, fill=col)
    cv.circle(24, 22, 5, fill=C4("#ffe98a"))
    cv.glow(24, 22, 14, col, 0.45)
    return cv.save(DIR_PROP, "flower", ow=1.4)


def prop_world_tree():
    cv = Cv(280, 300)
    bark = C4("#33283a")
    leaf = C4("#245c4a")
    cv.glow(140, 130, 120, C4("#4ad8a0"), 0.35)
    cv.poly([(118, 290), (162, 290), (156, 150), (124, 150)], fill=bark)
    for i in range(6):                                                  # корни
        sx = -1 if i < 3 else 1
        k = i % 3
        cv.bez([(130 + sx * 18, 220 + k * 20), (140 + sx * 60, 250 + k * 14),
                (140 + sx * 96, 288)], bark, 12.0)
    for (x, y, r) in [(140, 120, 74), (80, 150, 48), (200, 148, 50), (110, 70, 44),
                      (176, 72, 42), (140, 40, 34)]:
        cv.circle(x, y, r, fill=leaf)
        cv.circle(x - r * 0.3, y - r * 0.35, r * 0.55, fill=shade(leaf, 1.16))
    for (x, y) in [(90, 130), (150, 100), (200, 132), (120, 60), (178, 52)]:
        cv.glow(x, y, 16, C4("#9affd0"), 0.8)
        cv.circle(x, y, 5, fill=C4("#e6fff4"))
    cv.bez([(140, 190), (100, 170), (74, 186)], bark, 8.0)
    cv.bez([(140, 176), (180, 156), (206, 172)], bark, 8.0)
    return cv.save(DIR_PROP, "world_tree", ow=2.2)


# ---------------- Комната отаку: постеры и мебель ---------------------------

def _frame(cv, w, h, col=C4("#f2e6c8"), inner=C4("#1a1420")):
    cv.rect(0, 0, w, h, fill=col, radius=3)
    cv.rect(3, 3, w - 3, h - 3, fill=inner, radius=2)


def _fake_text(cv, x0, y0, x1, rows=2, col=C4("#f2f2f8"), h=3.0):
    for r in range(rows):
        y = y0 + r * (h + 2)
        cv.rect(x0, y, x1 - r * 6, y + h, fill=col, radius=1)


def poster_girl(name, hair, bg, outfit, eyeb, style="twin", skin=C4("#f6d8c0")):
    W, H = 72, 104
    cv = Cv(W, H)
    _frame(cv, W, H)
    cv.rect(4, 4, W - 4, H - 4, fill=bg, radius=2)
    for i in range(5):
        cv.rect(4, 4 + i * 22, W - 4, 26 + i * 22, fill=shade(bg, 1.0 + 0.05 * (i % 2)), radius=2)
    cv.circle(W * 0.5, 40, 30, fill=shade(bg, 1.35))
    if style in ("twin", "long"):
        cv.ellipse(W * 0.5, 46, 24, 30, fill=hair)
    if style == "twin":
        cv.ellipse(14, 52, 9, 22, fill=shade(hair, 0.92))
        cv.ellipse(W - 14, 52, 9, 22, fill=shade(hair, 0.92))
    cv.poly([(22, 96), (W - 22, 96), (W - 26, 66), (26, 66)], fill=outfit)
    cv.poly([(38, 66), (W - 38, 66), (W * 0.5, 82)], fill=shade(outfit, 1.25))
    cv.rect(33, 58, 39, 68, fill=shade(skin, 0.92), radius=2)
    cv.ellipse(W * 0.5, 44, 20, 21, fill=skin)
    cv.poly([(16, 40), (22, 20), (W * 0.5, 14), (W - 22, 20), (W - 16, 40),
             (W - 26, 28), (W * 0.5, 22), (26, 28)], fill=shade(hair, 1.1))
    cv.poly([(16, 40), (22, 34), (22, 52), (17, 48)], fill=shade(hair, 0.95))
    cv.poly([(W - 16, 40), (W - 22, 34), (W - 22, 52), (W - 17, 48)], fill=shade(hair, 0.95))
    for sx in (-1, 1):
        ex = W * 0.5 + sx * 9
        cv.ellipse(ex, 46, 6.4, 7.6, fill=C4("#ffffff"))
        cv.ellipse(ex + sx * 1.0, 47, 4.6, 6.0, fill=eyeb)
        cv.ellipse(ex + sx * 1.0, 48.5, 3.0, 3.4, fill=shade(eyeb, 0.5))
        cv.circle(ex + sx * 1.0 - 2.2, 43.6, 1.9, fill=C4("#ffffff"))
        cv.circle(ex + sx * 1.0 + 2.4, 49.6, 1.2, fill=C4("#ffffff"))
        cv.line(ex - 6, 38.6, ex + 6, 38.0, shade(hair, 0.5), 1.4)
    cv.ellipse(W * 0.5 - 14, 56, 4.4, 2.4, fill=(240, 140, 150, 130))
    cv.ellipse(W * 0.5 + 14, 56, 4.4, 2.4, fill=(240, 140, 150, 130))
    cv.arc(W * 0.5, 58, 4.6, 3.4, 20, 160, C4("#c85a6a"), 1.2)
    cv.poly([(W * 0.5 - 16, 20), (W * 0.5 - 4, 26), (W * 0.5 - 16, 30)], fill=C4("#ff5a8a"))
    cv.poly([(W * 0.5 + 16, 20), (W * 0.5 + 4, 26), (W * 0.5 + 16, 30)], fill=C4("#ff5a8a"))
    cv.circle(W * 0.5, 26, 4, fill=C4("#ff86ac"))
    cv.rect(6, H - 16, W - 6, H - 6, fill=shade(bg, 0.55), radius=2)
    _fake_text(cv, 10, H - 13, W - 12, 1, C4("#ffe98a"), 3.0)
    return cv.save(DIR_PROP, name, ow=1.2)


def poster_game(name, c1, c2, motif="star"):
    W, H = 72, 104
    cv = Cv(W, H)
    _frame(cv, W, H, C4("#2a2a36"), c2)
    cv.rect(4, 4, W - 4, H - 4, fill=c1, radius=2)
    for i in range(6):
        cv.rect(4, 4 + i * 20, W - 4, 22 + i * 20, fill=shade(c1, 1.0 + 0.06 * (i % 2)), radius=2)
    cx, cy = W * 0.5, 42
    if motif == "star":
        pts = []
        for i in range(10):
            a = -math.pi / 2 + i * math.pi / 5
            r = 22 if i % 2 == 0 else 9
            pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
        cv.poly(pts, fill=C4("#ffe24a"))
        cv.circle(cx - 5, cy - 6, 3, fill=C4("#fff6b0"))
    elif motif == "mushroom":
        cv.ellipse(cx, cy - 4, 22, 16, fill=C4("#e04a4a"))
        cv.rect(cx - 8, cy - 2, cx + 8, cy + 18, fill=C4("#f2e6c8"), radius=3)
        cv.circle(cx - 8, cy - 10, 4, fill=C4("#fff2f2"))
        cv.circle(cx + 8, cy - 6, 3.4, fill=C4("#fff2f2"))
    elif motif == "invader":
        for sx in range(-1, 2):
            for sy in (0, 1):
                cv.rect(cx + sx * 12 - 5, cy - 12 + sy * 10, cx + sx * 12 + 5, cy - 4 + sy * 10,
                        fill=C4("#8affc8"), radius=2)
        cv.rect(cx - 16, cy + 10, cx + 16, cy + 18, fill=C4("#8affc8"), radius=2)
        cv.circle(cx - 14, cy - 12, 3.4, fill=C4("#8affc8"))
        cv.circle(cx + 14, cy - 12, 3.4, fill=C4("#8affc8"))
    elif motif == "racer":
        cv.rect(cx - 26, cy - 6, cx + 26, cy + 12, fill=C4("#f24a4a"), radius=5)
        cv.rect(cx - 12, cy - 18, cx + 14, cy - 2, fill=C4("#4ad8ff"), radius=4)
        cv.circle(cx - 14, cy + 14, 7, fill=C4("#2a2a36"))
        cv.circle(cx + 16, cy + 14, 7, fill=C4("#2a2a36"))
        cv.line(cx - 26, cy, cx + 26, cy - 4, C4("#ffe24a"), 2.0)
    elif motif == "sword":
        cv.line(cx, cy - 24, cx, cy + 14, C4("#e8eef8"), 6.0, True)
        cv.line(cx, cy - 24, cx, cy + 10, C4("#ffffff"), 2.0, True)
        cv.line(cx - 14, cy + 10, cx + 14, cy + 10, C4("#e8bf4a"), 4.0)
        cv.line(cx, cy + 12, cx, cy + 26, C4("#6b4a2a"), 4.0)
    cv.rect(6, H - 22, W - 6, H - 6, fill=shade(c1, 0.5), radius=2)
    _fake_text(cv, 10, H - 18, W - 12, 2, C4("#ffffff"), 3.4)
    return cv.save(DIR_PROP, name, ow=1.2)


def prop_shelf():
    cv = Cv(96, 116)
    wood = C4("#4a3423")
    cv.rect(4, 4, 92, 112, fill=wood, radius=4)
    for row in range(3):
        y0 = 12 + row * 34
        cv.rect(8, y0 + 28, 88, y0 + 32, fill=shade(wood, 1.35), radius=2)
        for i in range(6):
            x = 12 + i * 13
            h = 18 + ((i + row) % 3) * 4
            col = [C4("#c84a5a"), C4("#4a8ad8"), C4("#e8bf4a"), C4("#5ac88a"), C4("#a05ad8")][(i + row) % 5]
            cv.rect(x, y0 + 28 - h, x + 9, y0 + 28, fill=col, radius=1)
            cv.line(x + 2, y0 + 28 - h + 3, x + 7, y0 + 28 - h + 3, C4("#ffffff"), 0.9)
    return cv.save(DIR_PROP, "shelf", ow=1.4)


def prop_tv():
    cv = Cv(104, 88)
    cv.rect(6, 8, 98, 76, fill=C4("#1c1c24"), radius=6)
    cv.rect(12, 14, 92, 66, fill=C4("#2a4a6a"), radius=4)
    for i in range(8):
        cv.rect(14, 16 + i * 6, 90, 20 + i * 6, fill=shade(C4("#2a4a6a"), 1.0 + 0.08 * (i % 2)))
    cv.poly([(30, 58), (52, 26), (74, 58)], fill=C4("#8ae8ff"))
    cv.circle(52, 34, 7, fill=C4("#ffe24a"))
    cv.rect(44, 76, 60, 84, fill=C4("#14141c"), radius=2)
    cv.rect(30, 82, 74, 86, fill=C4("#14141c"), radius=2)
    return cv.save(DIR_PROP, "tv", ow=1.4)


def prop_pc_desk():
    cv = Cv(112, 92)
    cv.rect(8, 62, 104, 70, fill=C4("#5a4433"), radius=3)
    cv.rect(14, 70, 22, 88, fill=C4("#3a2c20"), radius=2)
    cv.rect(90, 70, 98, 88, fill=C4("#3a2c20"), radius=2)
    cv.rect(30, 14, 84, 58, fill=C4("#1c1c24"), radius=4)
    cv.rect(34, 18, 80, 54, fill=C4("#0e3a2a"), radius=3)
    for i in range(6):
        cv.rect(38, 22 + i * 5, 60 + (i * 7) % 18, 24 + i * 5, fill=C4("#4aff9a"), radius=1)
    cv.rect(46, 58, 68, 62, fill=C4("#1c1c24"), radius=2)
    cv.rect(16, 56, 44, 62, fill=C4("#2a2a36"), radius=2)
    cv.glow(56, 36, 30, C4("#4aff9a"), 0.35)
    return cv.save(DIR_PROP, "pc_desk", ow=1.4)


def prop_sofa():
    cv = Cv(120, 76)
    fab = C4("#5a3a6a")
    cv.rect(6, 26, 114, 70, fill=fab, radius=10)
    cv.rect(12, 14, 108, 44, fill=shade(fab, 1.2), radius=10)
    cv.rect(6, 44, 20, 70, fill=shade(fab, 0.85), radius=8)
    cv.rect(100, 44, 114, 70, fill=shade(fab, 0.85), radius=8)
    cv.rect(46, 30, 74, 58, fill=C4("#e8a04a"), radius=8)
    cv.circle(60, 44, 8, fill=C4("#f2d24a"))
    cv.circle(57, 42, 2.4, fill=C4("#3a2a10"))
    cv.circle(64, 42, 2.4, fill=C4("#3a2a10"))
    cv.arc(60, 46, 4, 3, 20, 160, C4("#3a2a10"), 1.2)
    return cv.save(DIR_PROP, "sofa", ow=1.4)


def prop_figures():
    cv = Cv(88, 76)
    cv.rect(6, 56, 82, 70, fill=C4("#4a3423"), radius=3)
    for i, (hair, dress) in enumerate([(C4("#f2d24a"), C4("#e86a8a")), (C4("#6ad8ff"), C4("#8a6ad8")),
                                       (C4("#ff8ac8"), C4("#f2f2f8"))]):
        x = 20 + i * 24
        cv.poly([(x - 8, 56), (x + 8, 56), (x + 5, 36), (x - 5, 36)], fill=dress)
        cv.circle(x, 28, 9, fill=C4("#f6d8c0"))
        cv.poly([(x - 10, 24), (x + 10, 24), (x + 8, 12), (x - 8, 12)], fill=hair)
        cv.circle(x - 3, 28, 2.0, fill=C4("#3a5bbf"))
        cv.circle(x + 3, 28, 2.0, fill=C4("#3a5bbf"))
        cv.rect(x - 6, 56, x + 6, 60, fill=C4("#2a2a36"), radius=1)
    cv.glow(44, 36, 30, C4("#ffd24a"), 0.25)
    return cv.save(DIR_PROP, "figures", ow=1.4)


# ================================================================== СНАРЯДЫ / FX

def fx_arrow(name="arrow", col=C4("#c8a870"), tip=C4("#e8eef8"), glow=None):
    cv = Cv(64, 24)
    cv.line(4, 12, 56, 12, col, 3.4, True)
    cv.poly([(56, 6), (64, 12), (56, 18)], fill=tip)
    for (x, dy) in [(6, -5), (6, 5)]:
        cv.poly([(x, 12), (x + 10, 12 + dy), (x + 14, 12)], fill=C4("#e8e0d0"))
    if glow:
        cv.glow(34, 12, 12, glow, 0.5)
    return cv.save(DIR_FX, name, ow=1.2)


def fx_orb(name, col, r=12, core=True):
    cv = Cv(48, 48)
    cv.glow(24, 24, r + 8, col, 0.75)
    cv.circle(24, 24, r, fill=col)
    if core:
        cv.circle(24, 24, r * 0.62, fill=shade(col, 1.35))
        cv.circle(21, 21, r * 0.34, fill=C4("#ffffff"))
    return cv.save(DIR_FX, name, ow=1.4)


def fx_fireball():
    cv = Cv(56, 56)
    cv.glow(28, 28, 20, C4("#ff7a1a"), 0.8)
    cv.poly([(8, 28), (24, 14), (50, 28), (24, 42)], fill=C4("#ff8a2a"))
    cv.poly([(14, 28), (26, 18), (44, 28), (26, 38)], fill=C4("#ffd24a"))
    cv.circle(30, 28, 8, fill=C4("#fff2b0"))
    cv.circle(26, 22, 5, fill=C4("#ffb04a"))
    return cv.save(DIR_FX, "fireball", ow=1.3)


def fx_ice_shard():
    cv = Cv(48, 24)
    cv.glow(24, 12, 12, C4("#7ad8ff"), 0.6)
    cv.poly([(4, 12), (20, 4), (44, 12), (20, 20)], fill=C4("#8ae4ff"))
    cv.poly([(16, 10), (30, 8), (40, 12), (22, 14)], fill=C4("#dcf6ff"))
    return cv.save(DIR_FX, "ice_shard", ow=1.2)


def fx_dagger():
    cv = Cv(48, 24)
    cv.poly([(10, 12), (30, 6), (44, 12), (30, 18)], fill=C4("#dfe6f0"))
    cv.poly([(16, 11), (30, 8), (40, 12), (24, 13)], fill=C4("#ffffff"))
    cv.line(4, 12, 14, 12, C4("#6b4a2a"), 4.0, True)
    return cv.save(DIR_FX, "dagger", ow=1.2)


def fx_heart():
    cv = Cv(44, 44)
    cv.glow(22, 22, 16, C4("#ff4a8a"), 0.7)
    cv.circle(15, 17, 8, fill=C4("#ff5a9a"))
    cv.circle(29, 17, 8, fill=C4("#ff5a9a"))
    cv.poly([(7, 22), (37, 22), (22, 40)], fill=C4("#ff5a9a"))
    cv.circle(14, 15, 3.4, fill=C4("#ffc0d8"))
    return cv.save(DIR_FX, "heart", ow=1.2)


def fx_sun():
    cv = Cv(64, 64)
    cv.glow(32, 32, 26, C4("#ffc93a"), 0.85)
    for i in range(10):
        a = i * math.pi / 5
        cv.poly([(32 + math.cos(a) * 12, 32 + math.sin(a) * 12),
                 (32 + math.cos(a + 0.2) * 26, 32 + math.sin(a + 0.2) * 26),
                 (32 + math.cos(a - 0.2) * 26, 32 + math.sin(a - 0.2) * 26)], fill=C4("#ffb02a"))
    cv.circle(32, 32, 13, fill=C4("#ffe86a"))
    cv.circle(29, 29, 6, fill=C4("#fffbe0"))
    return cv.save(DIR_FX, "sun", ow=1.3)


def fx_xp_gem():
    cv = Cv(36, 36)
    cv.glow(18, 18, 14, C4("#7ad8ff"), 0.6)
    cv.poly([(18, 2), (32, 14), (18, 34), (4, 14)], fill=C4("#6ad0ff"))
    cv.poly([(18, 2), (26, 14), (18, 30), (12, 14)], fill=C4("#c8f0ff"))
    return cv.save(DIR_FX, "xp_gem", ow=1.2)


def fx_shadow_bolt():
    cv = Cv(52, 52)
    cv.glow(26, 26, 20, C4("#8a6aff"), 0.8)
    cv.poly([(26, 4), (40, 26), (26, 48), (12, 26)], fill=C4("#5a3ac8"))
    cv.poly([(26, 12), (34, 26), (26, 40), (18, 26)], fill=C4("#b0a0ff"))
    return cv.save(DIR_FX, "shadow_bolt", ow=1.3)


# ================================================================== ИКОНКИ СПОСОБНОСТЕЙ

def icon(name, bg, fg, shape):
    cv = Cv(48, 48)
    cv.rect(2, 2, 46, 46, fill=shade(bg, 0.45), radius=10)
    cv.rect(5, 5, 43, 43, fill=bg, radius=8)
    cv.rect(5, 5, 43, 22, fill=shade(bg, 1.18), radius=8)
    if shape == "slash":
        cv.arc(24, 24, 15, 15, 200, 60, fg, 4.0)
        cv.arc(24, 24, 9, 9, 200, 60, shade(fg, 1.3), 2.4)
    elif shape == "wave":
        for i, r in enumerate((6, 12, 18)):
            cv.arc(16, 24, r, r * 0.9, -60, 60, shade(fg, 1.0 + i * 0.12), 3.0)
    elif shape == "orb":
        cv.circle(24, 24, 13, fill=fg)
        cv.circle(20, 20, 6, fill=C4("#ffffff"))
    elif shape == "beam":
        cv.poly([(6, 24), (18, 15), (42, 20), (42, 28), (18, 33)], fill=fg)
        cv.poly([(10, 24), (20, 19), (38, 22), (38, 26), (20, 29)], fill=shade(fg, 1.35))
    elif shape == "nova":
        for r in (16, 11, 6):
            cv.circle(24, 24, r, fill=None, outline=shade(fg, 1.0 + (16 - r) * 0.02), width=2.6)
        cv.circle(24, 24, 3, fill=C4("#ffffff"))
    elif shape == "zone":
        cv.circle(24, 24, 16, fill=None, outline=fg, width=3.0)
        for i in range(8):
            a = i * math.pi / 4
            cv.circle(24 + math.cos(a) * 16, 24 + math.sin(a) * 16, 2.6, fill=C4("#ffffff"))
        cv.circle(24, 24, 5, fill=fg)
    elif shape == "shield":
        cv.poly([(24, 6), (40, 12), (40, 26), (24, 42), (8, 26), (8, 12)], fill=fg)
        cv.poly([(24, 11), (35, 15), (35, 25), (24, 36), (13, 25), (13, 15)], fill=shade(fg, 1.35))
    elif shape == "buff":
        for i, x in enumerate((16, 24, 32)):
            cv.poly([(x, 8), (x + 6, 20), (x + 2.6, 20), (x + 2.6, 38), (x - 2.6, 38),
                     (x - 2.6, 20), (x - 6, 20)], fill=shade(fg, 1.0 + i * 0.1))
    elif shape == "summon":
        cv.circle(24, 15, 7, fill=fg)
        cv.poly([(12, 42), (36, 42), (32, 24), (16, 24)], fill=fg)
        cv.circle(24, 15, 3, fill=shade(fg, 1.4))
    elif shape == "clone":
        cv.circle(16, 16, 6, fill=shade(fg, 0.85))
        cv.poly([(7, 40), (26, 40), (23, 25), (10, 25)], fill=shade(fg, 0.85))
        cv.circle(32, 18, 6, fill=fg)
        cv.poly([(23, 42), (42, 42), (39, 27), (26, 27)], fill=fg)
    elif shape == "teleport":
        for r in (17, 12, 7):
            cv.arc(24, 24, r, r, 0, 300, shade(fg, 1.0 + (17 - r) * 0.03), 2.6)
        cv.circle(24, 24, 4, fill=C4("#ffffff"))


    elif shape == "heart":
        cv.circle(17, 18, 8, fill=fg)
        cv.circle(31, 18, 8, fill=fg)
        cv.poly([(9, 23), (39, 23), (24, 40)], fill=fg)
    elif shape == "sun":
        for i in range(8):
            a = i * math.pi / 4
            cv.line(24 + math.cos(a) * 11, 24 + math.sin(a) * 11, 24 + math.cos(a) * 19,
                    24 + math.sin(a) * 19, fg, 3.0, True)
        cv.circle(24, 24, 9, fill=fg)
        cv.circle(24, 24, 4.4, fill=C4("#fffbe0"))
    elif shape == "water":
        cv.poly([(24, 6), (38, 26), (30, 40), (18, 40), (10, 26)], fill=fg)
        cv.poly([(24, 12), (32, 26), (26, 34), (20, 34), (16, 26)], fill=shade(fg, 1.4))
    elif shape == "chains":
        for i in range(3):
            cv.ellipse(14 + i * 10, 24, 6, 9, fill=None, outline=fg, width=3.0)
    elif shape == "eye":
        cv.ellipse(24, 24, 18, 11, fill=fg)
        cv.circle(24, 24, 6, fill=shade(bg, 0.6))
        cv.circle(24, 24, 3, fill=C4("#ffffff"))
    elif shape == "trap":
        cv.circle(24, 24, 15, fill=None, outline=fg, width=2.6)
        for i in range(6):
            a = i * math.pi / 3
            cv.poly([(24 + math.cos(a) * 15, 24 + math.sin(a) * 15),
                     (24 + math.cos(a + 0.5) * 6, 24 + math.sin(a + 0.5) * 6),
                     (24 + math.cos(a - 0.5) * 6, 24 + math.sin(a - 0.5) * 6)], fill=fg)
    elif shape == "bow":
        cv.arc(20, 24, 15, 20, -80, 80, fg, 4.0)
        cv.line(26, 6, 26, 42, shade(fg, 1.4), 1.6)
        cv.line(14, 24, 40, 24, C4("#ffffff"), 2.2, True)
    elif shape == "fire":
        cv.poly([(24, 4), (34, 20), (30, 30), (38, 26), (34, 42), (14, 42), (10, 28), (18, 24)],
                fill=fg)
        cv.poly([(24, 18), (31, 30), (28, 40), (20, 40), (17, 30)], fill=C4("#fff2b0"))
    elif shape == "ice":
        for i in range(3):
            a = i * math.pi / 3
            cv.line(24 - math.cos(a) * 15, 24 - math.sin(a) * 15, 24 + math.cos(a) * 15,
                    24 + math.sin(a) * 15, fg, 3.0, True)
        cv.circle(24, 24, 5, fill=shade(fg, 1.4))
    elif shape == "wind":
        for i, y in enumerate((14, 24, 34)):
            cv.arc(22, y, 12, 6, 0, 200, shade(fg, 1.0 + i * 0.08), 3.0)
            cv.line(22, y, 40, y, shade(fg, 1.0 + i * 0.08), 3.0)
    elif shape == "earth":
        cv.poly([(6, 40), (16, 18), (26, 30), (34, 12), (42, 40)], fill=fg)
        cv.poly([(16, 18), (26, 30), (20, 40), (14, 40)], fill=shade(fg, 1.3))
    elif shape == "void":
        cv.circle(24, 24, 16, fill=shade(bg, 0.25))
        for i in range(6):
            a = i * math.pi / 3
            cv.arc(24, 24, 16, 16, a * 57.3, a * 57.3 + 30, fg, 3.0)
        cv.circle(24, 24, 5, fill=fg)
    elif shape == "kick":
        cv.poly([(8, 12), (22, 12), (22, 24), (40, 24), (40, 36), (8, 36)], fill=fg)
        cv.poly([(12, 16), (20, 16), (20, 28), (12, 28)], fill=shade(fg, 1.35))
    elif shape == "hand":
        cv.rect(18, 18, 30, 42, fill=fg, radius=4)
        for i in range(4):
            cv.rect(11 + i * 5.4, 6 + (i % 2) * 3, 16 + i * 5.4, 22, fill=shade(fg, 1.1), radius=2.4)
        cv.rect(8, 24, 15, 34, fill=shade(fg, 0.9), radius=3)
    elif shape == "skull":
        cv.circle(24, 20, 13, fill=fg)
        cv.rect(16, 28, 32, 40, fill=fg, radius=3)
        cv.circle(19, 20, 4, fill=shade(bg, 0.5))
        cv.circle(29, 20, 4, fill=shade(bg, 0.5))
        cv.line(21, 33, 21, 39, shade(bg, 0.5), 1.8)
        cv.line(27, 33, 27, 39, shade(bg, 0.5), 1.8)
    elif shape == "axe":
        cv.line(16, 40, 30, 10, shade(fg, 0.8), 3.6, True)
        cv.poly([(26, 8), (42, 12), (38, 28), (28, 24)], fill=fg)
    elif shape == "star":
        pts = []
        for i in range(10):
            a = -math.pi / 2 + i * math.pi / 5
            r = 18 if i % 2 == 0 else 8
            pts.append((24 + math.cos(a) * r, 24 + math.sin(a) * r))
        cv.poly(pts, fill=fg)
    elif shape == "bolt":
        cv.poly([(28, 4), (14, 26), (22, 26), (18, 44), (34, 20), (25, 20)], fill=fg)
    elif shape == "clock":
        cv.circle(24, 24, 15, fill=shade(bg, 0.3), outline=fg, width=2.8)
        cv.line(24, 24, 24, 13, fg, 3.0, True)
        cv.line(24, 24, 33, 28, fg, 3.0, True)
        cv.circle(24, 24, 2.6, fill=C4("#ffffff"))
    elif shape == "knives":
        for i in range(3):
            x = 13 + i * 11
            cv.poly([(x - 3, 38 - i * 2), (x + 1, 8 + i * 3), (x + 4, 38 - i * 2)], fill=fg)
            cv.rect(x - 4, 34 - i * 2, x + 4, 43 - i * 2, fill=shade(fg, 0.55), radius=2)
    elif shape == "roller":
        cv.rect(10, 26, 38, 42, fill=shade(fg, 0.7), radius=4)
        cv.rect(8, 16, 40, 28, fill=fg, radius=6)
        cv.line(8, 22, 40, 22, shade(fg, 0.6), 2.0)
        cv.rect(20, 5, 32, 16, fill=shade(fg, 1.2), radius=3)
    elif shape == "fist":
        cv.rect(14, 16, 34, 40, fill=fg, radius=8)
        for i in range(3):
            cv.line(18 + i * 6, 18, 18 + i * 6, 30, shade(fg, 0.6), 2.0)
        cv.rect(10, 24, 16, 34, fill=shade(fg, 1.1), radius=3)
    elif shape == "stand":
        cv.circle(24, 13, 7, fill=fg)
        cv.poly([(12, 43), (36, 43), (33, 22), (15, 22)], fill=fg)
        cv.poly([(8, 20), (16, 20), (14, 38), (8, 33)], fill=shade(fg, 0.8))
        cv.poly([(40, 20), (32, 20), (34, 38), (40, 33)], fill=shade(fg, 0.8))
        cv.rect(17, 26, 31, 31, fill=shade(bg, 0.45), radius=2)
    elif shape == "rewind":
        for i in range(3):
            cv.poly([(10 + i * 10, 12), (10 + i * 10, 36), (20 + i * 10, 24)], fill=shade(fg, 1.0 + i * 0.1))
    elif shape == "slow":
        cv.circle(24, 24, 15, fill=shade(bg, 0.3), outline=fg, width=2.8)
        cv.line(24, 24, 24, 14, fg, 2.6, True)
        cv.line(24, 24, 16, 24, fg, 2.6, True)
        cv.circle(24, 24, 9, fill=None, outline=shade(fg, 0.7), width=1.2)
    elif shape == "mask":
        cv.ellipse(24, 22, 14, 15, fill=fg)
        cv.ellipse(18, 20, 3.4, 2.6, fill=shade(bg, 0.35))
        cv.ellipse(30, 20, 3.4, 2.6, fill=shade(bg, 0.35))
        cv.arc(24, 30, 6, 4, 20, 160, shade(bg, 0.35), 2.0)
    elif shape == "line":
        cv.line(6, 38, 42, 10, shade(fg, 0.65), 7.0, True)
        cv.line(6, 38, 42, 10, fg, 3.4, True)
        cv.circle(42, 10, 3.2, fill=C4("#ffffff"))
    else:
        cv.circle(24, 24, 12, fill=fg)
    return cv.save(DIR_ICON, name, ow=1.6)


ICONS = [
    ("icon_sword", "#7a4a2a", "#e8e28a", "slash"),
    ("icon_whirl", "#3a3a6a", "#cfd8ff", "nova"),
    ("icon_wave", "#2a5a7a", "#9ad8ff", "wave"),
    ("icon_axe", "#5a3a2a", "#ffcf6a", "axe"),
    ("icon_roar", "#6a3a2a", "#ff9a5a", "star"),
    ("icon_quake", "#4a3a2a", "#e8b06a", "earth"),
    ("icon_bow", "#2a5a2a", "#a8e86a", "bow"),
    ("icon_rain", "#2a5a3a", "#8affb0", "bow"),
    ("icon_volley", "#3a5a2a", "#d8ff8a", "bow"),
    ("icon_pierce", "#2a4a4a", "#8affea", "bolt"),
    ("icon_bomb", "#6a2a2a", "#ff8a4a", "fire"),
    ("icon_ice", "#2a3a6a", "#8ae4ff", "ice"),
    ("icon_orb", "#3a2a6a", "#8ad8ff", "orb"),
    ("icon_fire", "#6a2a1a", "#ff9a3a", "fire"),
    ("icon_water", "#1a3a6a", "#4ab0ff", "water"),
    ("icon_wind", "#2a5a4a", "#8affd0", "wind"),
    ("icon_earth", "#4a3a1a", "#d8a04a", "earth"),
    ("icon_frost", "#1a4a6a", "#a8f0ff", "ice"),
    ("icon_red", "#6a1a2a", "#ff4a5a", "orb"),
    ("icon_blue", "#1a2a6a", "#4a8aff", "orb"),
    ("icon_purple", "#4a1a6a", "#c06aff", "beam"),
    ("icon_infinity", "#1a4a6a", "#8ae0ff", "shield"),
    ("icon_void", "#2a1a4a", "#c8a8ff", "void"),
    ("icon_cleave_h", "#4a1a2a", "#ff8ab0", "slash"),
    ("icon_cleave_v", "#4a1a2a", "#ffb0c8", "slash"),
    ("icon_shrine", "#3a1420", "#ff4a6a", "skull"),
    ("icon_wall", "#4a1a2a", "#ff6a8a", "wave"),
    ("icon_multi", "#4a1a3a", "#ffa0d8", "slash"),
    ("icon_smash", "#3a2a2a", "#e8e0d8", "hand"),
    ("icon_stomp", "#2a2a3a", "#cfd8e8", "nova"),
    ("icon_swipe", "#33333f", "#e0e8f8", "slash"),
    ("icon_dashstrike", "#2a3a4a", "#8ae8ff", "teleport"),
    ("icon_chain", "#3a3a2a", "#d8c890", "chains"),
    ("icon_sun_axe", "#6a4a1a", "#ffd24a", "axe"),
    ("icon_sun_line", "#6a4a1a", "#ffe86a", "beam"),
    ("icon_sun_throw", "#6a3a1a", "#ffc93a", "sun"),
    ("icon_sun_punch", "#6a2a1a", "#ffb04a", "hand"),
    ("icon_sun_buff", "#6a5a1a", "#fff08a", "buff"),
    ("icon_kick", "#3a3a4a", "#ffe08a", "kick"),
    ("icon_hand", "#4a3a1a", "#ffe08a", "hand"),
    ("icon_slam", "#3a2a1a", "#ffd06a", "earth"),
    ("icon_multi_hand", "#4a2a1a", "#ffe0a0", "hand"),
    ("icon_zero", "#5a2a1a", "#fff2b0", "nova"),
    ("icon_shadow", "#2a1a4a", "#a88aff", "summon"),
    ("icon_exchange", "#1a1a3a", "#8a7aff", "teleport"),
    ("icon_tele", "#1a2a3a", "#8ad8ff", "wind"),
    ("icon_ant", "#1a1a2a", "#8a6aff", "summon"),
    ("icon_igris", "#2a1a2a", "#e0a0ff", "summon"),
    ("icon_kuro", "#141420", "#b0a0ff", "skull"),
    ("icon_dragon", "#1a2a4a", "#8ad8ff", "bolt"),
    ("icon_hypno", "#2a1a4a", "#c8a8ff", "eye"),
    ("icon_clone", "#2a2a4a", "#c8d8ff", "clone"),
    ("icon_trap", "#1a3a3a", "#6ae8d8", "trap"),
    ("icon_bankai", "#3a1a2a", "#ff9ac0", "water"),
    ("icon_act1", "#2a3a5a", "#a0d8ff", "shield"),
    ("icon_act2", "#2a1a3a", "#e0a0ff", "skull"),
    ("icon_act3", "#1a3a5a", "#8ad8ff", "water"),
    ("icon_act4", "#1a1a3a", "#c0b0ff", "void"),
    ("icon_dash", "#2a3a5a", "#c8f0ff", "wind"),
    # --- Сукуна: тонкие разрезы и сетка
    ("icon_cleave_plane", "#4a1a2a", "#ff9ac0", "line"),
    ("icon_grid_cut", "#4a1a2a", "#ff7a9a", "line"),
    # --- Эсканор: летящая линия через всю карту
    ("icon_sun_fly", "#6a4a1a", "#ffe86a", "line"),
    # --- Дио (стенд «Мир»)
    ("icon_timestop", "#3a3418", "#ffe066", "clock"),
    ("icon_knives", "#3a3418", "#e8ecf8", "knives"),
    ("icon_roller", "#3a3418", "#ffd24a", "roller"),
    ("icon_muda", "#3a2a18", "#ffdf7a", "fist"),
    ("icon_stand_world", "#3a3418", "#ffe066", "stand"),
    # --- Диаволо (стенд «Кинг Кримсон»)
    ("icon_timeskip", "#4a1420", "#ff5a7a", "rewind"),
    ("icon_invuln", "#4a1420", "#ff8aa0", "shield"),
    ("icon_slow", "#3a1424", "#ff6a90", "slow"),
    ("icon_doppio", "#3a2440", "#c88aff", "mask"),
    ("icon_stand_crimson", "#4a1420", "#ff4a6a", "stand"),
    # --- карточки прокачки (обычные / редкие / эпические / легендарные)
    ("icon_xp", "#4a3a10", "#8ae8ff", "star"),
    ("icon_crit", "#5a1a1a", "#ffd24a", "star"),
    ("icon_vamp", "#4a1420", "#ff5a6a", "heart"),
    ("icon_slowhit", "#20304a", "#9ad8ff", "slow"),
    ("icon_poison", "#1a3a2a", "#8aff6a", "water"),
    ("icon_burn", "#5a2a10", "#ff9a3a", "fire"),
    ("icon_chain", "#3a2a1a", "#ffb04a", "nova"),
    ("icon_shield_up", "#1a2a4a", "#8ad8ff", "shield"),
    ("icon_double", "#3a1a3a", "#ff8ad0", "slash"),
    ("icon_bloodthirst", "#4a1420", "#ff4a5a", "fist"),
    ("icon_rage", "#5a1a1a", "#ff6a4a", "fire"),
    ("icon_magnet_field", "#1a3a4a", "#8ae0ff", "wind"),
    ("icon_feast", "#3a1420", "#ff7a9a", "heart"),
    ("icon_immortal", "#3a3418", "#ffe86a", "shield"),
    ("icon_meteor", "#5a1a1a", "#ff8a3a", "fire"),
    ("icon_rewind", "#2a2a4a", "#a8d8ff", "rewind"),
]


def summon_shadow():
    cv = Cv(80, 80)
    cv.glow(40, 44, 30, C4("#8a6aff"), 0.5)
    cv.ellipse(40, 62, 20, 16, fill=C4("#1a1626"))
    cv.ellipse(40, 40, 17, 16, fill=C4("#221c34"))
    cv.poly([(26, 34), (40, 20), (54, 34), (48, 28), (40, 26), (32, 28)], fill=C4("#120f1c"))
    cv.poly([(22, 74), (34, 50), (46, 50), (58, 74)], fill=C4("#140f1f"))
    glow_eye(cv, 33, 42, 3.4, C4("#b0a0ff"))
    glow_eye(cv, 47, 42, 3.4, C4("#b0a0ff"))
    cv.bez([(56, 58), (70, 52), (66, 40)], C4("#2a2140"), 4.0)
    return cv.save(DIR_SPR, "summon_shadow", ow=1.8)


def summon_ber():
    cv = Cv(96, 96)
    cv.glow(48, 52, 36, C4("#8a6aff"), 0.5)
    for x in (34, 48, 62):
        cv.rect(x - 5, 62, x + 5, 92, fill=C4("#14121c"), radius=4)
    cv.ellipse(48, 52, 26, 20, fill=C4("#1c1a26"))
    cv.ellipse(48, 58, 18, 12, fill=C4("#2a2636"))
    cv.ellipse(48, 32, 18, 15, fill=C4("#100e18"))
    cv.poly([(30, 28), (16, 20), (26, 38)], fill=C4("#2a2636"))            # жвала
    cv.poly([(66, 28), (80, 20), (70, 38)], fill=C4("#2a2636"))
    cv.line(40, 18, 32, 4, C4("#2a2636"), 3.4, True)                        # усы
    cv.line(56, 18, 64, 4, C4("#2a2636"), 3.4, True)
    glow_eye(cv, 41, 32, 3.6, C4("#a890ff"))
    glow_eye(cv, 55, 32, 3.6, C4("#a890ff"))
    for i in range(3):
        cv.poly([(34 + i * 14, 44), (38 + i * 14, 36), (42 + i * 14, 44)], fill=C4("#4a3fa0"))
    return cv.save(DIR_SPR, "summon_ber", ow=1.9)


def summon_igris():
    cv = Cv(96, 96)
    cv.glow(48, 52, 36, C4("#c04ad8"), 0.5)
    cv.rect(34, 62, 62, 88, fill=C4("#2a1a2a"), radius=6)
    cv.rect(22, 44, 34, 68, fill=C4("#3a2030"), radius=7)                  # руки
    cv.rect(62, 44, 74, 68, fill=C4("#3a2030"), radius=7)
    cv.rect(30, 40, 66, 68, fill=C4("#6a1a2a"), radius=10)                 # торс-доспех
    cv.rect(38, 46, 58, 62, fill=C4("#8a2a3a"), radius=6)
    cv.ellipse(48, 30, 17, 17, fill=C4("#3a2f3a"))                         # шлем
    cv.rect(38, 24, 58, 40, fill=C4("#2a2230"), radius=6)
    cv.poly([(32, 26), (40, 8), (48, 20)], fill=C4("#b03040"))             # гребень
    cv.poly([(64, 26), (56, 8), (48, 20)], fill=C4("#b03040"))
    glow_eye(cv, 41, 32, 3.4, C4("#ff5a7a"))
    glow_eye(cv, 55, 32, 3.4, C4("#ff5a7a"))
    cv.poly([(38, 46), (58, 46), (48, 60)], fill=C4("#c04ad8"))            # герб
    cv.line(70, 62, 92, 16, C4("#dfe6f0"), 5.0, True)                      # меч
    cv.line(68, 66, 74, 58, C4("#3a2030"), 4.0, True)
    return cv.save(DIR_SPR, "summon_igris", ow=1.9)


def summon_stand_world():
    """Стенд «Мир» Дио: золотой гигант с часами на голове и сердцами на коленях."""
    cv = Cv(96, 96)
    cv.glow(48, 50, 36, C4("#ffe066"), 0.5)
    gold = C4("#e8c24a")
    gold_l = C4("#ffe58a")
    gold_d = C4("#b08a1e")
    dark = C4("#1e3a2c")
    cv.poly([(36, 70), (46, 70), (44, 90), (34, 90)], fill=gold_d)
    cv.poly([(50, 70), (60, 70), (62, 90), (52, 90)], fill=gold_d)
    cv.circle(39, 77, 5.0, fill=C4("#2aa85a"))
    cv.circle(57, 77, 5.0, fill=C4("#2aa85a"))
    cv.circle(39, 77, 2.4, fill=C4("#7affb0"))
    cv.circle(57, 77, 2.4, fill=C4("#7affb0"))
    cv.poly([(24, 34), (72, 34), (66, 52), (60, 72), (36, 72), (30, 52)], fill=gold)
    cv.poly([(24, 34), (72, 34), (70, 42), (26, 42)], fill=gold_l)
    cv.poly([(38, 44), (58, 44), (54, 70), (42, 70)], fill=dark)
    cv.line(40, 46, 56, 46, gold_l, 1.6)
    cv.circle(48, 56, 5.0, fill=C4("#2aa85a"))
    cv.circle(48, 56, 2.2, fill=C4("#7affb0"))
    cv.ellipse(26, 36, 10, 8, fill=C4("#2aa85a"))
    cv.ellipse(70, 36, 10, 8, fill=C4("#2aa85a"))
    cv.ellipse(26, 34, 6, 4.4, fill=C4("#7affb0"))
    cv.ellipse(70, 34, 6, 4.4, fill=C4("#7affb0"))
    cv.poly([(10, 40), (22, 40), (22, 64), (12, 64)], fill=gold_d)
    cv.poly([(74, 40), (86, 40), (84, 64), (74, 64)], fill=gold_d)
    cv.circle(17, 68, 6.4, fill=gold)
    cv.circle(79, 68, 6.4, fill=gold)
    cv.ellipse(48, 18, 13, 12, fill=gold)
    cv.rect(38, 12, 58, 24, fill=dark, radius=4)
    cv.poly([(40, 14), (48, 20), (56, 14), (52, 24), (44, 24)], fill=gold_l)
    cv.circle(48, 14, 4.6, fill=C4("#f4f6ff"))
    cv.line(48, 14, 48, 11, C4("#2a2430"), 1.2)
    cv.line(48, 14, 51, 15, C4("#2a2430"), 1.2)
    glow_eye(cv, 42, 18, 2.6, C4("#ff4a4a"))
    glow_eye(cv, 54, 18, 2.6, C4("#ff4a4a"))
    cv.rect(32, 12, 38, 26, fill=gold_l, radius=3)
    cv.rect(58, 12, 64, 26, fill=gold_l, radius=3)
    return cv.save(DIR_SPR, "stand_world", ow=1.9)


def summon_stand_crimson():
    """Стенд «Кинг Кримсон» Диаволо: багровый гигант с белой сеткой и рогами."""
    cv = Cv(96, 96)
    cv.glow(48, 50, 36, C4("#ff2a55"), 0.5)
    red = C4("#c81a3a")
    red_l = C4("#ff4a6a")
    red_d = C4("#8a1030")
    navy = C4("#241c44")
    cv.poly([(36, 68), (46, 68), (44, 90), (34, 90)], fill=navy)
    cv.poly([(50, 68), (60, 68), (62, 90), (52, 90)], fill=navy)
    cv.poly([(22, 32), (74, 32), (68, 52), (60, 72), (36, 72), (28, 52)], fill=red)
    cv.poly([(22, 32), (74, 32), (72, 41), (24, 41)], fill=red_l)
    for i in range(4):
        cv.line(30 + i * 12, 38, 38 + i * 12, 70, C4("#f2eaf0"), 1.6)
        cv.line(42 + i * 10, 38, 30 + i * 10, 70, C4("#f2eaf0"), 1.0)
    cv.poly([(42, 44), (54, 44), (48, 58)], fill=navy)
    cv.ellipse(24, 34, 9, 8, fill=navy)
    cv.ellipse(72, 34, 9, 8, fill=navy)
    cv.poly([(8, 40), (22, 40), (22, 62), (10, 62)], fill=navy)
    cv.poly([(74, 40), (88, 40), (86, 62), (74, 62)], fill=navy)
    cv.circle(16, 66, 6.4, fill=red_l)
    cv.circle(80, 66, 6.4, fill=red_l)
    cv.ellipse(48, 18, 12, 11, fill=red)
    cv.poly([(36, 12), (30, 0), (40, 8)], fill=red_l)
    cv.poly([(60, 12), (66, 0), (56, 8)], fill=red_l)
    cv.poly([(38, 16), (48, 22), (58, 16), (56, 26), (40, 26)], fill=red_d)
    glow_eye(cv, 42, 17, 2.8, C4("#ffe04a"))
    glow_eye(cv, 54, 17, 2.8, C4("#ffe04a"))
    cv.line(44, 24, 52, 24, C4("#f2eaf0"), 1.4)
    return cv.save(DIR_SPR, "stand_crimson", ow=1.9)


def netero_statue():
    """Статуя Гуаньинь Нетеро: 4 кадра — покой, замах, удар ладонью, удар вниз."""
    gold = C4("#e8c24a")
    gold_l = C4("#ffe58a")
    gold_d = C4("#a8801e")

    def base_cv():
        cv = Cv(128, 128)
        cv.glow(64, 62, 52, C4("#ffd24a"), 0.45)
        cv.ellipse(64, 104, 30, 12, fill=C4("#2a2430"))
        cv.ellipse(64, 100, 30, 10, fill=C4("#4a3a22"))
        for i in range(5):
            cv.arc(34 + i * 15, 98, 9, 6, 190, 350, gold_d, 3.0)
        cv.poly([(46, 60), (82, 60), (88, 100), (40, 100)], fill=gold)
        cv.poly([(46, 60), (82, 60), (80, 72), (48, 72)], fill=gold_l)
        cv.poly([(64, 62), (70, 62), (68, 98), (64, 98)], fill=gold_d)
        cv.line(52, 62, 26, 44, gold_d, 3.4, True)
        cv.line(76, 62, 102, 44, gold_d, 3.4, True)
        cv.circle(64, 44, 13, fill=gold_l)
        cv.circle(64, 44, 13, outline=gold, width=2.4)
        cv.circle(64, 40, 6, fill=gold)
        cv.poly([(57, 30), (64, 20), (71, 30), (64, 26)], fill=gold_d)
        cv.line(57, 46, 60, 48, C4("#3a2a12"), 1.4)
        cv.line(71, 46, 68, 48, C4("#3a2a12"), 1.4)
        cv.circle(64, 50, 1.6, fill=C4("#c84a2a"))
        return cv

    def arms_idle(cv):
        cv.poly([(50, 66), (58, 66), (56, 88), (48, 86)], fill=gold_d)
        cv.poly([(78, 66), (70, 66), (72, 88), (80, 86)], fill=gold_d)
        cv.circle(53, 88, 5.4, fill=gold_l)
        cv.circle(75, 88, 5.4, fill=gold_l)

    def arms_raise(cv):
        cv.poly([(78, 60), (88, 58), (96, 22), (86, 20)], fill=gold_d)
        cv.circle(91, 18, 7.0, fill=gold_l)
        cv.poly([(50, 66), (58, 66), (56, 88), (48, 86)], fill=gold_d)
        cv.circle(53, 88, 5.4, fill=gold_l)

    def arms_palm(cv):
        cv.poly([(78, 54), (112, 44), (114, 62), (82, 70)], fill=gold)
        cv.poly([(108, 40), (124, 38), (124, 66), (110, 64)], fill=gold_l)
        for i in range(4):
            cv.line(111 + i * 3.4, 40, 112 + i * 3.4, 26, gold_l, 2.4, True)
        cv.poly([(50, 66), (58, 66), (56, 88), (48, 86)], fill=gold_d)
        cv.circle(53, 88, 5.4, fill=gold_l)

    def arms_slam(cv):
        cv.poly([(44, 62), (56, 62), (46, 106), (34, 100)], fill=gold)
        cv.poly([(72, 62), (84, 62), (94, 100), (82, 106)], fill=gold)
        cv.circle(40, 104, 6.5, fill=gold_l)
        cv.circle(88, 106, 6.5, fill=gold_l)

    imgs = []
    for fn in (arms_idle, arms_raise, arms_palm, arms_slam):
        cv = base_cv()
        fn(cv)
        imgs.append(add_outline_img(cv.im, OUTLINE, 1.9, S))
    return write_strip(imgs, DIR_SPR, "statue", 56)


def prop_shrine():
    """Храм «Гробница зла» Сукуны: тёмный храм с рогами и кровавой аурой."""
    cv = Cv(200, 200)
    cv.glow(100, 120, 86, C4("#ff2a4a"), 0.38)
    dark = C4("#2a1420")
    mid = C4("#4a1a2a")
    red = C4("#c81a3a")
    red_l = C4("#ff4a6a")
    cv.rect(24, 168, 176, 190, fill=C4("#1c1018"), radius=6)
    cv.rect(30, 160, 170, 172, fill=C4("#2a1622"), radius=4)
    cv.rect(48, 120, 152, 162, fill=dark, radius=4)
    cv.rect(54, 124, 146, 160, fill=C4("#1a0c14"), radius=3)
    for x in (58, 78, 118, 138):
        cv.rect(x, 122, x + 8, 160, fill=mid, radius=2)
    cv.poly([(84, 160), (84, 136), (100, 126), (116, 136), (116, 160)], fill=C4("#0c0509"))
    cv.poly([(88, 160), (88, 140), (100, 131), (112, 140), (112, 160)], fill=red)
    cv.poly([(92, 160), (92, 144), (100, 137), (108, 144), (108, 160)], fill=red_l)
    cv.poly([(30, 122), (170, 122), (150, 100), (50, 100)], fill=mid)
    cv.poly([(30, 122), (170, 122), (164, 112), (36, 112)], fill=dark)
    cv.line(30, 122, 22, 112, red, 4.0, True)
    cv.line(170, 122, 178, 112, red, 4.0, True)
    cv.rect(62, 76, 138, 102, fill=dark, radius=3)
    for x in (72, 96, 122):
        cv.rect(x, 78, x + 7, 100, fill=mid, radius=2)
    cv.poly([(44, 78), (156, 78), (132, 54), (68, 54)], fill=mid)
    cv.poly([(44, 78), (156, 78), (148, 68), (52, 68)], fill=dark)
    cv.poly([(68, 54), (52, 22), (74, 44)], fill=red)
    cv.poly([(132, 54), (148, 22), (126, 44)], fill=red)
    cv.poly([(52, 22), (48, 8), (58, 18)], fill=red_l)
    cv.poly([(148, 22), (152, 8), (142, 18)], fill=red_l)
    cv.circle(100, 48, 9, fill=C4("#e8e0d8"))
    cv.circle(96, 46, 2.6, fill=C4("#1a0c14"))
    cv.circle(104, 46, 2.6, fill=C4("#1a0c14"))
    cv.line(100, 54, 100, 58, C4("#1a0c14"), 2.0)
    cv.circle(100, 70, 5.4, fill=C4("#ffd24a"))
    for (x, y0, y1) in [(64, 124, 150), (136, 124, 152), (100, 132, 160)]:
        cv.line(x, y0, x, y1, C4("#ff2a4a"), 2.0)
    return cv.save(DIR_PROP, "shrine", ow=1.8)


def prop_castle():
    """Жёлтый замок Айзена (банкай): золотые башни, стены и шпили."""
    cv = Cv(200, 200)
    cv.glow(100, 120, 88, C4("#ffd24a"), 0.4)
    y0 = C4("#e8b23a")
    y1 = C4("#ffe07a")
    y2 = C4("#a87a1e")
    dk = C4("#3a2a10")
    cv.rect(20, 172, 180, 192, fill=C4("#2a2210"), radius=6)
    cv.rect(26, 164, 174, 176, fill=y2, radius=4)
    cv.rect(76, 70, 124, 166, fill=y0, radius=4)
    cv.rect(82, 78, 118, 160, fill=y1, radius=3)
    cv.poly([(70, 70), (130, 70), (100, 28)], fill=y0)
    cv.poly([(74, 68), (126, 68), (100, 36)], fill=y1)
    cv.line(100, 28, 100, 6, y2, 3.2, True)
    cv.circle(100, 6, 4.4, fill=C4("#fff2b0"))
    for y in (86, 106, 126):
        cv.rect(94, y, 106, y + 12, fill=dk, radius=5)
    for cx in (46, 154):
        cv.rect(cx - 16, 96, cx + 16, 164, fill=y0, radius=3)
        cv.rect(cx - 10, 104, cx + 10, 158, fill=y1, radius=2)
        cv.poly([(cx - 20, 96), (cx + 20, 96), (cx, 62)], fill=y0)
        cv.poly([(cx - 15, 94), (cx + 15, 94), (cx, 70)], fill=y1)
        cv.rect(cx - 5, 112, cx + 5, 124, fill=dk, radius=4)
    for x in range(28, 172, 16):
        cv.rect(x, 156, x + 9, 166, fill=y1, radius=1)
    cv.poly([(88, 166), (88, 144), (100, 134), (112, 144), (112, 166)], fill=dk)
    cv.poly([(92, 166), (92, 146), (100, 139), (108, 146), (108, 166)], fill=C4("#ffe98a"))
    cv.line(46, 62, 46, 46, y2, 2.6, True)
    cv.poly([(47, 46), (66, 52), (47, 58)], fill=C4("#ff6a8a"))
    return cv.save(DIR_PROP, "castle_yellow", ow=1.8)


def fx_steamroller():
    """Асфальтоукладчик Дио (ROAD ROLLER DA) — паровой каток."""
    cv = Cv(120, 120)
    cv.glow(60, 64, 44, C4("#ffd24a"), 0.35)
    yel = C4("#f2c23a")
    yel_d = C4("#a8801e")
    steel = C4("#8a94a4")
    dk = C4("#2a2a34")
    cv.rect(30, 26, 96, 40, fill=yel, radius=4)
    cv.rect(34, 40, 60, 84, fill=yel_d, radius=4)
    cv.rect(38, 46, 56, 62, fill=C4("#7ad2ff"), radius=3)
    cv.poly([(30, 26), (40, 14), (92, 14), (98, 26)], fill=yel)
    cv.rect(62, 62, 112, 100, fill=steel, radius=12)
    cv.rect(66, 66, 108, 80, fill=C4("#b8c2d0"), radius=8)
    cv.line(66, 84, 110, 84, C4("#5a6474"), 2.4)
    cv.circle(86, 86, 10, fill=None, outline=dk, width=3.0)
    cv.rect(44, 10, 52, 24, fill=dk, radius=2)
    cv.circle(48, 8, 5, fill=(220, 220, 230, 140))
    cv.circle(40, 4, 4, fill=(220, 220, 230, 100))
    return cv.save(DIR_FX, "steamroller", ow=1.8)


def fx_knife():
    """Метательный нож Дио (остриё вправо)."""
    cv = Cv(72, 40)
    cv.glow(40, 20, 20, C4("#dbe6ff"), 0.3)
    cv.poly([(18, 15), (66, 20), (18, 25)], fill=C4("#c8d2e2"))
    cv.poly([(22, 17), (62, 20), (22, 23)], fill=C4("#f4f8ff"))
    cv.rect(6, 16, 20, 24, fill=C4("#3a2a2a"), radius=2)
    cv.rect(18, 13, 23, 27, fill=C4("#ffd24a"), radius=1)
    cv.circle(8, 20, 2.4, fill=C4("#ffd24a"))
    return cv.save(DIR_FX, "knife", ow=1.6)


def fx_meteor():
    """Метеор для легендарной карточки «Метеоритный дождь»."""
    cv = Cv(96, 96)
    cv.glow(48, 52, 40, C4("#ff7a2a"), 0.55)
    cv.poly([(20, 22), (70, 34), (86, 58), (64, 76), (22, 70), (8, 44)], fill=C4("#ff8a2a"))
    cv.poly([(26, 30), (62, 38), (74, 56), (60, 68), (30, 64), (18, 46)], fill=C4("#ffc24a"))
    cv.ellipse(52, 50, 24, 22, fill=C4("#4a2a22"))
    cv.ellipse(52, 50, 24, 22, outline=C4("#2a1614"), width=2.4)
    cv.ellipse(46, 44, 12, 9, fill=C4("#7a4630"))
    cv.poly([(36, 52), (48, 42), (58, 50), (50, 62), (40, 60)], fill=C4("#c8542a"))
    cv.poly([(52, 40), (66, 46), (64, 58), (54, 52)], fill=C4("#ff8a3a"))
    cv.line(40, 58, 56, 52, C4("#ffd24a"), 2.4)
    cv.line(50, 44, 62, 50, C4("#ffd24a"), 1.8)
    return cv.save(DIR_FX, "meteor", ow=1.8)


def fx_void():
    """Картинка «Бескрайней пустоты» Годжо: космос, звёзды и знак бесконечности."""
    size = 512
    cx = cy = size / 2.0
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    px = im.load()
    for y in range(size):
        for x in range(size):
            dx = x - cx
            dy = y - cy
            r = math.hypot(dx, dy) / (size * 0.5)
            if r > 1.0:
                continue
            ang = math.atan2(dy, dx)
            sw = 0.5 + 0.5 * math.sin(ang * 3.0 + r * 9.0)
            base_r = 10 + 40 * (1.0 - r) * sw + 26 * (1.0 - r)
            base_g = 8 + 26 * (1.0 - r) * sw + 12 * (1.0 - r)
            base_b = 44 + 90 * (1.0 - r) * (0.6 + 0.4 * sw) + 60 * (1.0 - r)
            a = 255 if r < 0.96 else int(255 * max(0.0, (1.0 - r) / 0.04))
            px[x, y] = (int(base_r), int(base_g), int(base_b), a)
    glow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([cx - 96, cy - 96, cx + 96, cy + 96], fill=(150, 200, 255, 110))
    glow = glow.filter(ImageFilter.GaussianBlur(46))
    im.alpha_composite(glow)
    d = ImageDraw.Draw(im)
    rnd = random.Random(4242)
    for i in range(620):
        a0 = rnd.uniform(0, 2 * math.pi)
        rr = (rnd.random() ** 0.6) * 246
        sx = cx + math.cos(a0) * rr
        sy = cy + math.sin(a0) * rr
        s = rnd.choice((1, 1, 1, 2, 2, 3))
        c = rnd.choice(((255, 255, 255), (200, 230, 255), (255, 230, 200), (190, 170, 255)))
        d.ellipse([sx - s, sy - s, sx + s, sy + s], fill=c + (235,))
    for i, rr in enumerate((248, 226, 198, 162, 122, 86)):
        d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], outline=(170, 210, 255, 90 - i * 10), width=2)
    for i in range(28):
        a1 = math.tau * i / 28.0
        r0 = 150 + 22 * math.sin(i * 1.7)
        d.line([cx + math.cos(a1) * r0, cy + math.sin(a1) * r0,
                cx + math.cos(a1) * 250, cy + math.sin(a1) * 250], fill=(200, 230, 255, 55), width=3)
    pts = []
    a0 = 116.0
    for i in range(0, 361, 3):
        t = math.radians(i)
        den = 1.0 + math.sin(t) ** 2
        pts.append((cx + a0 * math.cos(t) / den, cy + a0 * math.sin(t) * math.cos(t) / den))
    for wdt, col in ((26, (110, 165, 255, 70)), (14, (190, 225, 255, 150)), (6, (255, 255, 255, 240))):
        d.line(pts, fill=col, width=wdt, joint="curve")
    p = os.path.join(DIR_FX, "void.png")
    im.save(p)
    return p


def main():
    heroes()
    heroes_jjba()
    summon_shadow()
    summon_ber()
    summon_igris()
    summon_stand_world()
    summon_stand_crimson()
    netero_statue()
    mob_rat()
    mob_boar()
    mob_crow()
    mob_wasp()
    mob_treant()
    mob_hound()
    mob_wraith()
    mob_wisp()
    mob_golem()
    mob_snow_wolf()
    mob_bat()
    mob_wyvern()
    mob_humanoids()
    boss_bear()
    boss_elf_king()
    boss_dragon()
    boss_otaku()
    prop_pine("pine")
    prop_pine("pine_snow", snow=True)
    prop_tree()
    prop_tree("tree_elven", C4("#2b5f66"), C4("#33291c"))
    prop_bush("bush")
    prop_bush("bush_elven", C4("#2d6a63"))
    prop_mushroom("mushroom")
    prop_mushroom("mushroom_glow", C4("#7a3a9a"), glow=True)
    prop_rock("rock_small", C4("#6b6f78"), (64, 48))
    prop_rock("rock_big", C4("#6b6f78"), (96, 76))
    prop_rock("rock_forest", C4("#5c5f66"), (72, 56))
    prop_boulder()
    prop_rock("rock_snow", C4("#8a8f9a"), (76, 60), snow=True)
    prop_dead_tree()
    prop_ice_crystal()
    prop_snow_patch()
    prop_flower()
    prop_world_tree()
    prop_shrine()
    prop_castle()
    poster_girl("poster_girl_1", C4("#f2d24a"), C4("#3a2a5a"), C4("#e86a8a"), C4("#4a8aff"), "twin")
    poster_girl("poster_girl_2", C4("#6ad8ff"), C4("#2a3a6a"), C4("#f2f2f8"), C4("#8a4aff"), "long")
    poster_girl("poster_girl_3", C4("#ff8ac8"), C4("#4a1a3a"), C4("#3a2a4a"), C4("#ff4a8a"), "twin")
    poster_girl("poster_girl_4", C4("#8affb0"), C4("#1a3a2a"), C4("#f2d24a"), C4("#22aa66"), "long")
    poster_girl("poster_girl_5", C4("#f2f2f8"), C4("#3a1a2a"), C4("#c84a5a"), C4("#e04a5a"), "twin")
    poster_girl("poster_girl_6", C4("#c88aff"), C4("#241a3a"), C4("#8a4ad8"), C4("#ffa04a"), "long")
    poster_game("poster_game_1", C4("#2a3a8a"), C4("#141a2a"), "star")
    poster_game("poster_game_2", C4("#8a2a2a"), C4("#2a1414"), "mushroom")
    poster_game("poster_game_3", C4("#1a4a3a"), C4("#0e1a16"), "invader")
    poster_game("poster_game_4", C4("#6a3a1a"), C4("#1a1410"), "racer")
    poster_game("poster_game_5", C4("#3a2a6a"), C4("#14121c"), "sword")
    prop_shelf()
    prop_tv()
    prop_pc_desk()
    prop_sofa()
    prop_figures()
    fx_arrow()
    fx_orb("magic_orb", C4("#7ad2ff"))
    fx_orb("dark_orb", C4("#8a4ae0"))
    fx_orb("black_orb", C4("#1c1c2a"))
    fx_orb("purple_orb", C4("#b06aff"))
    fx_orb("rock_shot", C4("#8a8f9a"), 11)
    fx_fireball()
    fx_ice_shard()
    fx_dagger()
    fx_heart()
    fx_sun()
    fx_xp_gem()
    fx_shadow_bolt()
    fx_steamroller()
    fx_knife()
    fx_meteor()
    fx_void()
    for (nm, bg, fg, sh) in ICONS:
        icon(nm, C4(bg), C4(fg), sh)
    print("sprites done")


if __name__ == "__main__":
    main()


















