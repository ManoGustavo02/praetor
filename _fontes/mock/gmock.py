# Mini GMod fora do jogo: carrega os .lua de verdade do Praetor (LuaJIT via lupa), monta as
# telas com um Derma simplificado (gmock.lua) e grava PNG. Também aponta texto que sai do
# painel e textos um em cima do outro. Uso: python gmock.py <cena.lua> <pasta de saída> [largura altura]
import sys, os, io, math, glob, zlib, time
from PIL import Image, ImageDraw, ImageFont, ImageChops
from lupa.luajit21 import LuaRuntime
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..", "praetor")
CUT = os.environ.get("GMOCK_CUT")
import numpy as np
LINEAR = not os.environ.get("GMOCK_SRGB")
_c = np.arange(256) / 255.0
LIN = np.where(_c <= .04045, _c / 12.92, ((_c + .055) / 1.055) ** 2.4).astype(np.float32)
_l = np.arange(4096) / 4095.0
GAM = (np.where(_l <= .0031308, _l * 12.92, 1.055 * _l ** (1 / 2.4) - .055) * 255 + .5).astype(np.uint8)
W, H = (int(sys.argv[3]), int(sys.argv[4])) if len(sys.argv) > 4 else (1920, 1080)
BG = Image.open(os.environ["GMOCK_BG"]).convert("RGB").resize((W, H)) if os.environ.get("GMOCK_BG") else None
FONTS = {}
for f in glob.glob(os.path.join(ROOT, "resource", "fonts") + "/*.ttf"):
    FONTS[ImageFont.truetype(f, 20).getname()[0].lower()] = f
SYS = {"segoe ui": "C:/Windows/Fonts/segoeui.ttf", "consolas": "C:/Windows/Fonts/consola.ttf"}


class B:
    def __init__(s):
        s.fonts, s.font = {}, None
        s.ox = s.oy = 0
        s.clip, s.prect = (0, 0, W, H), (0, 0, W, H)
        s.mul, s.masks, s.tex, s.texts, s.owner = 1.0, {}, {}, [], ""
        s.img = None
        s.sten, s.smask = None, Image.new("L", (W, H), 0)
        s.new()

    def new(s):
        s.img, s.texts = (BG.copy() if BG else Image.new("RGB", (W, H), (70, 84, 70))), []

    def mkfont(s, name, face, size, weight):
        p = FONTS.get(face.lower()) or SYS.get(face.lower()) or SYS["segoe ui"]
        px = size
        while True:
            f = ImageFont.truetype(p, px)
            a, d = f.getmetrics()
            if a + d <= size * 1.04 or px <= 4: break
            px -= 1
        s.fonts[name] = (f, a + d)

    def setfont(s, n): s.font = s.fonts.get(n) or s.fonts["DermaDefault"]

    def size(s, t):
        f, h = s.font
        ls = str(t).split("\n")
        return int(math.ceil(max(f.getlength(l) for l in ls))), h * len(ls)

    def state(s, ox, oy, x1, y1, x2, y2, mul, owner, pw, ph):
        s.ox, s.oy, s.mul, s.owner = ox, oy, mul, owner
        s.clip = (max(0, int(x1)), max(0, int(y1)), min(W, int(x2)), min(H, int(y2)))
        s.prect = (ox, oy, ox + pw, oy + ph)

    def noclip(s, v):
        if v: s.keep, s.clip = s.clip, (0, 0, W, H)
        elif getattr(s, "keep", None): s.clip = s.keep

    def blit(s, mask, x, y, col, a):
        a = a * s.mul
        if a <= 0.5: return
        x, y = int(round(x)), int(round(y))
        w, h = mask.size
        c = s.clip
        l, t, r, b = max(x, c[0]), max(y, c[1]), min(x + w, c[2]), min(y + h, c[3])
        if r <= l or b <= t: return
        m = mask.crop((l - x, t - y, r - x, b - y))
        if s.sten:
            if s.sten == "w": s.smask.paste(255, (l, t, r, b), m.point(lambda v: 255 if v > 127 else 0)); return
            k = s.smask.crop((l, t, r, b))
            m = ImageChops.multiply(m, k if s.sten == "eq" else ImageChops.invert(k))
        if a < 254.5 and LINEAR:
            # o jogo mistura em luz linear: um preto a 80% por cima de algo claro fica bem mais claro que num editor
            k = (np.asarray(m, dtype=np.float32) * (a / 65025.0))[..., None]
            dst = LIN[np.asarray(s.img.crop((l, t, r, b)))]
            if isinstance(col, Image.Image): src = LIN[np.asarray(col.crop((l - x, t - y, r - x, b - y)))]
            else: src = LIN[np.array([max(0, min(255, int(v))) for v in col])]
            o = dst + (src - dst) * k
            s.img.paste(Image.fromarray(GAM[(o * 4095 + .5).astype(np.int32)]), (l, t))
            return
        if a < 254.5: m = m.point(lambda v, k=a / 255: int(v * k))
        if isinstance(col, Image.Image): s.img.paste(col.crop((l - x, t - y, r - x, b - y)), (l, t), m)
        else: s.img.paste(tuple(max(0, min(255, int(v))) for v in col), (l, t, r, b), m)

    def push(s, dx, dy):
        s.mst = getattr(s, "mst", []); s.mst.append((s.ox, s.oy)); s.ox += dx; s.oy += dy

    def pop(s):
        if getattr(s, "mst", None): s.ox, s.oy = s.mst.pop()

    def stencil(s, mode):
        if mode == "clear": s.smask = Image.new("L", (W, H), 0)
        else: s.sten = mode or None

    def rect(s, x, y, w, h, r, g, b, a):
        x2, y2, x, y = round(x + w), round(y + h), round(x), round(y)
        if x2 <= x or y2 <= y: return
        s.blit(Image.new("L", (min(x2 - x, 4000), min(y2 - y, 4000)), 255), x + s.ox, y + s.oy, (r, g, b), a)

    def rbox(s, rad, x, y, w, h, r, g, b, a, c="1111"):
        w, h = int(round(w)), int(round(h))
        if w <= 0 or h <= 0 or w > 5000 or h > 5000: return
        rad = max(0, int(min(rad, w / 2, h / 2)))
        k = (rad, w, h, c)
        m = s.masks.get(k)
        if m is None:
            m = Image.new("L", (w, h), 255)
            if rad > 0:
                cm = Image.new("L", (rad * 4, rad * 4), 0)
                ImageDraw.Draw(cm).ellipse((0, 0, rad * 8 - 1, rad * 8 - 1), fill=255)
                cm = cm.resize((rad, rad), Image.BOX)
                F = Image.Transpose
                for i, (px, py, op) in enumerate([(0, 0, None), (w - rad, 0, F.FLIP_LEFT_RIGHT), (0, h - rad, F.FLIP_TOP_BOTTOM), (w - rad, h - rad, F.ROTATE_180)]):
                    if c[i] == "1": m.paste(cm if op is None else cm.transpose(op), (px, py))
            if len(s.masks) < 3000: s.masks[k] = m
        s.blit(m, x + s.ox, y + s.oy, (r, g, b), a)

    def quarter(s, rad, x, y, c, r, g, b, a):
        rad = int(rad); k = ("q", rad, c); m = s.masks.get(k)
        if m is None:
            b4 = Image.new("L", (rad * 8, rad * 8), 0); ImageDraw.Draw(b4).ellipse((0, 0, rad * 8 - 1, rad * 8 - 1), fill=255)
            i = c.index("1"); ox, oy = (i % 2) * rad * 4, (i // 2) * rad * 4
            m = s.masks[k] = b4.crop((ox, oy, ox + rad * 4, oy + rad * 4)).resize((rad, rad), Image.BOX)
        s.blit(m, x + s.ox, y + s.oy, (r, g, b), a)

    def poly(s, pts, r, g, b, a):
        P = [(float(pts[i][1]), float(pts[i][2])) for i in range(1, len(pts) + 1)]
        x0, y0 = math.floor(min(p[0] for p in P)), math.floor(min(p[1] for p in P))
        x1, y1 = math.ceil(max(p[0] for p in P)) + 1, math.ceil(max(p[1] for p in P)) + 1
        if x1 - x0 > 3000 or y1 - y0 > 3000 or x1 <= x0 or y1 <= y0: return
        m = Image.new("L", ((x1 - x0) * 4, (y1 - y0) * 4), 0)
        ImageDraw.Draw(m).polygon([((p[0] - x0) * 4, (p[1] - y0) * 4) for p in P], fill=255)
        s.blit(m.resize((x1 - x0, y1 - y0), Image.BOX), x0 + s.ox, y0 + s.oy, (r, g, b), a)

    def polytex(s, p, pts, r, g, b, a):
        # polígono com textura (uv em escala simples, sem giro)
        im = s.tex.get(p)
        P = [tuple(float(pts[i][k]) for k in (1, 2, 3, 4)) for i in range(1, len(pts) + 1)]
        x0, x1, y0, y1 = min(q[0] for q in P), max(q[0] for q in P), min(q[1] for q in P), max(q[1] for q in P)
        u0, u1, v0, v1 = min(q[2] for q in P), max(q[2] for q in P), min(q[3] for q in P), max(q[3] for q in P)
        if im is None or x1 - x0 < 1 or y1 - y0 < 1: return
        w, h = int(round(x1 - x0)), int(round(y1 - y0))
        pic = im.convert("RGB").resize((w, h), Image.LANCZOS, box=(u0 * im.width, v0 * im.height, u1 * im.width, v1 * im.height))
        m = Image.new("L", (w * 4, h * 4), 0)
        ImageDraw.Draw(m).polygon([((q[0] - x0) * 4, (q[1] - y0) * 4) for q in P], fill=255)
        s.blit(m.resize((w, h), Image.BOX), x0 + s.ox, y0 + s.oy, pic, a)

    def text(s, t, x, y, r, g, b, a):
        f, h = s.font
        t = str(t)
        if t == "": return
        w = int(math.ceil(f.getlength(t)))
        m = Image.new("L", (max(1, w + 2), h + 2), 0)
        ImageDraw.Draw(m).text((0, 0), t, font=f, fill=255)
        s.blit(m, x + s.ox, y + s.oy, (r, g, b), a)
        if a * s.mul > 40 and t.strip(): s.texts.append((t, x + s.ox, y + s.oy, w, h, s.owner, s.prect, s.clip))

    def mat(s, p):
        if p not in s.tex:
            q = os.path.join(ROOT, "materials", p)
            if not os.path.isfile(q): q = os.path.join(os.environ.get("GMOCK_EXTRA", ""), p)
            s.tex[p] = Image.open(q).convert("RGBA") if os.path.isfile(q) else None
        return s.tex[p] is not None

    def texrect(s, p, x, y, w, h, r, g, b, a, ang=0):
        g_ = g
        im = s.tex.get(p)
        w, h = int(round(w)), int(round(h))
        if w < 1 or h < 1: return
        if im is None:
            if "gradient-" in p:
                g = Image.linear_gradient("L").resize((w, h))
                s.blit(g if p.endswith("-d") else g.transpose(Image.Transpose.FLIP_TOP_BOTTOM), x + s.ox, y + s.oy, (r, g_, b), a)
                return
            if p != "#white": return
            if not ang: s.rect(x, y, w, h, r, g, b, a); return
            c, n = math.cos(math.radians(-ang)), math.sin(math.radians(-ang))
            cx, cy = x + w / 2, y + h / 2
            s.poly([None] and {i + 1: {1: cx + dx * c - dy * n, 2: cy + dx * n + dy * c} for i, (dx, dy) in enumerate([(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)])}, r, g, b, a)
            return
        im = im.resize((w, h), Image.LANCZOS)
        if ang:
            im = im.rotate(ang, expand=True, resample=Image.BICUBIC)
            x -= (im.width - w) / 2
            y -= (im.height - h) / 2
        rgb = im.convert("RGB")
        if (r, g, b) != (255, 255, 255): rgb = ImageChops.multiply(rgb, Image.new("RGB", rgb.size, (int(r), int(g), int(b))))
        s.blit(im.getchannel("A"), x + s.ox, y + s.oy, rgb, a)

    def save(s, name):
        s.img.save(os.path.join(OUT, name + ".png"))
        seen, T = set(), s.texts
        def say(m):
            if m not in seen:
                seen.add(m)
                print("  !", name, m)
        for t, x, y, w, h, o, pr, cl in T:
            if CUT and t.endswith("..."): say("CORTADO COM ... %r em %s" % (t[:60], o))
            if x + w < cl[0] or x > cl[2] or y + h < cl[1] or y > cl[3]: continue
            if x < pr[0] - 2 or x + w > pr[2] + 2: say("SAI PELOS LADOS %r em %s  texto %d..%d painel %d..%d" % (t[:50], o, x, x + w, pr[0], pr[2]))
            elif x + w > cl[2] + 2 or x < cl[0] - 2: say("CORTADO NOS LADOS %r em %s" % (t[:50], o))
            if y < pr[1] - 5 or y + h > pr[3] + 6: say("SAI NA ALTURA %r em %s  texto %d..%d painel %d..%d" % (t[:50], o, y, y + h, pr[1], pr[3]))
        vis = lambda q: min(q[2] + q[4], q[7][3]) - max(q[2], q[7][1]) > 4 and min(q[1] + q[3], q[7][2]) - max(q[1], q[7][0]) > 4
        T = [q for q in T if vis(q)]
        for i, p in enumerate(T):
            for q in T[i + 1:]:
                ow = min(p[1] + p[3], q[1] + q[3]) - max(p[1], q[1])
                oh = min(p[2] + p[4], q[2] + q[4]) - max(p[2], q[2])
                if ow > 4 and oh > min(p[4], q[4]) * 0.42 and not (p[0] == q[0] and abs(p[1] - q[1]) < 8):
                    say("SOBREPOSTO %r x %r (%s / %s)" % (p[0][:34], q[0][:34], p[5], q[5]))


OUT = sys.argv[2]
os.makedirs(OUT, exist_ok=True)
L = LuaRuntime(unpack_returned_tuples=True, encoding="utf-8", register_eval=False)


def read(p):
    q = os.path.join(ROOT, p)
    return io.open(q, encoding="utf-8").read() if os.path.isfile(q) else None


g = L.globals()
g.PY, g.PYREAD = B(), read
g.PYEXISTS = lambda p: os.path.exists(os.path.join(ROOT, p)) or os.path.exists(os.path.join(os.environ.get("GMOCK_EXTRA", "?"), p.replace("materials/", "")))
g.PYCRC = lambda t: str(zlib.crc32(str(t).encode()) & 0xffffffff)
g.SCRW, g.SCRH = W, H
L.execute(io.open(os.path.join(HERE, "gmock.lua"), encoding="utf-8").read())
L.execute(io.open(sys.argv[1], encoding="utf-8").read())
