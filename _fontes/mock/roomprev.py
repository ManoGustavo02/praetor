import sys, io, math, struct
SP = sys.argv[1]; sys.path.insert(0, SP)
import vpkls, vtfsheet
import numpy as np
from PIL import Image
import lupa
ROOT = "D:/SteamLibrary/steamapps/common/GarrysMod/sourceengine/"
L = lupa.LuaRuntime(unpack_returned_tuples=True)
L.execute('''
Praetor = {}
function isstring(v) return type(v)=="string" end
math.Clamp=function(v,a,b) return math.max(a,math.min(b,v)) end
''')
src = io.open("D:/SteamLibrary/steamapps/common/GarrysMod/garrysmod/addons/praetor/praetor/lua/praetor/cl_jailcell.lua", encoding='utf-8').read()
# expose the light function without the engine
src = src.replace("if not render or not CreateMaterial then return end", "")
src = src.replace('local GLOW = Material("sprites/light_glow02_add")', '')
L.execute(src)
r = io.open("D:/SteamLibrary/steamapps/common/GarrysMod/garrysmod/addons/praetor/praetor/lua/praetor/cl_sitroom.lua", encoding='utf-8').read()
L.execute(r.split("if not render or not CreateMaterial then return end")[0])
day = float(sys.argv[3]) if len(sys.argv) > 3 else 0.75
shape, tint, texs, props = L.eval("function(d) local R=Praetor.SitRoom return R.Shape(R.LightFn({sky={d,d*.98,d*.95}})), R.Tint, R.Textures, R.Props end")(day)
tfiles, tbase = vpkls.load(ROOT + "hl2_textures_dir.vpk")
def tex(p): return np.asarray(vtfsheet.vtf(vpkls.read(ROOT + "hl2_textures_dir.vpk", tfiles, tbase, "materials/" + p + ".vtf")).convert('RGB').resize((256, 256)), dtype=np.float32) / 255
W1 = np.ones((4, 4, 3), dtype=np.float32)
TX = {k: (W1 if v == "vgui/white" else tex(v)) for k, v in texs.items()}; TX['prop'] = W1
TINT = {k: tuple(v[i] for i in (1, 2, 3)) for k, v in tint.items()}
tris = []
def take(t, f=lambda v: v):
    for mid, vs in t.items():
        a = np.array([[vs[i][k] for k in range(1, 9)] for i in range(1, len(vs) + 1)], dtype=np.float64)
        a[:, 5:8] = np.minimum(255, a[:, 5:8] * TINT.get(mid, (1, 1, 1)))
        tris.append((mid, a.reshape(-1, 3, 8)))
take(shape)
# móveis com a pose e a textura de verdade
import mdl, io as _io
lf = L.eval("function(d) return Praetor.SitRoom.LightFn({sky={d,d*.98,d*.95}}) end")(day)
def turn(a):
    p, y, r = (a[1], a[2], a[3]) if type(a).__name__ == "_LuaTable" else (0, a, 0)
    p, y, r = map(math.radians, (p, y, r)); cp, sp, cy, sy, cr, sr = math.cos(p), math.sin(p), math.cos(y), math.sin(y), math.cos(r), math.sin(r)
    return np.array([[cp * cy, sr * sp * cy - cr * sy, cr * sp * cy + sr * sy], [cp * sy, sr * sp * sy + cr * cy, cr * sp * sy - sr * cy], [-sp, sr * cp, cr * cp]])
seats = [("models/nova/chair_office02.mdl", -112, 0, 0, -90), ("models/nova/chair_office01.mdl", 42, 34, 0, 99), ("models/nova/chair_office01.mdl", 42, -34, 0, 81)]
for d in [tuple(i[k] for k in range(1, 6)) for i in props.values()] + seats:
    try: parts, dirs, _ = mdl.load(d[0])
    except Exception as e: print('mdl', d[0], repr(e)[:80]); continue
    R3 = turn(d[4])
    for t, (P, N, UV) in parts.items():
        if t not in TX:
            b = mdl.texture(t, dirs)
            TX[t] = np.asarray(vtfsheet.vtf(b).convert('RGB').resize((512, 512)), dtype=np.float32) / 255 if b else W1 * .6
        P2, N2 = P @ R3.T + np.array(d[1:4]), N @ R3.T
        a = np.zeros((len(P), 8)); a[:, :3] = P2; a[:, 3:5] = UV
        z = min(80, max(30, d[3] + 12)); cx, cy = max(-146, min(146, d[1])), max(-106, min(106, d[2]))
        box = {n: np.array(lf(cx, cy, z, *n)) * .82 for n in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))}
        for k in range(3):
            pos = np.array([0, 0, 0]); e = [0, 0, 0]; e[k] = 1; m_ = [0, 0, 0]; m_[k] = -1
            w = N2[:, k:k + 1] ** 2; a[:, 5:8] += np.where(N2[:, k:k + 1] > 0, box[tuple(e)], box[tuple(m_)]) * w
        tris.append((t, a.reshape(-1, 3, 8)))
WW, HH = 900, 620
def shot(eye, at, fov, out):
    eye, at = np.array(eye, float), np.array(at, float); f = at - eye; f /= np.linalg.norm(f); r = np.cross(f, [0, 0, 1]); r /= np.linalg.norm(r); u = np.cross(r, f)
    k = WW / 2 / math.tan(math.radians(fov / 2)); img = np.zeros((HH, WW, 3), np.float32); img[:] = (.45, .55, .68); zb = np.full((HH, WW), 1e9)
    gz = -900; gr = np.array([[[-600, -600, gz, 0, 0, 120, 125, 110], [600, -600, gz, 0, 0, 120, 125, 110], [600, 600, gz, 0, 0, 120, 125, 110]], [[-600, -600, gz, 0, 0, 120, 125, 110], [600, 600, gz, 0, 0, 120, 125, 110], [-600, 600, gz, 0, 0, 120, 125, 110]]], float) * day / .75
    gr[:, :, :3] /= day / .75
    for mid, T in tris + [('prop', gr)]:
        tx = TX[mid]; th, tw = tx.shape[:2]
        for t in T:
            d = t[:, :3] - eye; z = d @ f
            poly = [np.concatenate([[(d[i] @ r), (d[i] @ u), z[i]], t[i, 3:]]) for i in range(3)]
            near = 2.0; cl = []
            for i in range(3):
                a, b = poly[i], poly[(i + 1) % 3]
                if a[2] >= near: cl.append(a)
                if (a[2] >= near) != (b[2] >= near): w = (near - a[2]) / (b[2] - a[2]); cl.append(a + (b - a) * w)
            for j in range(1, len(cl) - 1):
                q = np.array([cl[0], cl[j], cl[j + 1]]); sx = WW / 2 + q[:, 0] / q[:, 2] * k; sy = HH / 2 - q[:, 1] / q[:, 2] * k
                x0, x1 = max(0, int(sx.min())), min(WW - 1, int(sx.max()) + 1); y0, y1 = max(0, int(sy.min())), min(HH - 1, int(sy.max()) + 1)
                if x1 < x0 or y1 < y0: continue
                X, Y = np.meshgrid(np.arange(x0, x1 + 1) + .5, np.arange(y0, y1 + 1) + .5)
                ar = (sx[1] - sx[0]) * (sy[2] - sy[0]) - (sx[2] - sx[0]) * (sy[1] - sy[0])
                if abs(ar) < 1e-9: continue
                w1 = ((X - sx[0]) * (sy[2] - sy[0]) - (sx[2] - sx[0]) * (Y - sy[0])) / ar; w2 = ((sx[1] - sx[0]) * (Y - sy[0]) - (X - sx[0]) * (sy[1] - sy[0])) / ar; w0 = 1 - w1 - w2
                ins = (w0 >= -1e-6) & (w1 >= -1e-6) & (w2 >= -1e-6)
                if not ins.any(): continue
                iz = w0 / q[0, 2] + w1 / q[1, 2] + w2 / q[2, 2]; zz = 1 / iz; sub = zb[y0:y1 + 1, x0:x1 + 1]; m = ins & (zz < sub)
                if not m.any(): continue
                at_ = lambda n: ((w0 * q[0, n] / q[0, 2] + w1 * q[1, n] / q[1, 2] + w2 * q[2, n] / q[2, 2]) * zz)[m]
                U, V_ = at_(3), at_(4); c = tx[(np.floor(V_ * th).astype(int)) % th, (np.floor(U * tw).astype(int)) % tw]
                col = c * np.stack([at_(5), at_(6), at_(7)], 1) / 255
                sub[m] = zz[m]; img[y0:y1 + 1, x0:x1 + 1][m] = col
    return Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))
views = [((158, 100, 78), (-100, -30, 40), 80), ((-150, 70, 80), (40, -60, 30), 85), ((-30, 96, 70), (-165, 98, 46), 60), ((60, 0, 62), (-170, 0, 60), 78), ((-118, 2, 64), (40, 0, 40), 90), ((150, -60, 66), (20, 90, 40), 80)]
if len(sys.argv) > 4: views = [views[int(k)] for k in sys.argv[4].split(",")]
rows = -(-len(views) // 2)
sheet = Image.new('RGB', (WW * 2, HH * rows))
for i, (e, a, f) in enumerate(views): sheet.paste(shot(e, a, f, None), ((i % 2) * WW, (i // 2) * HH))
sheet.save(sys.argv[2]); print('tris', sum(len(t) for _, t in tris))
