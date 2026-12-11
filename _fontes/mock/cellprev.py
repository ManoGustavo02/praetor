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
day = float(sys.argv[3]) if len(sys.argv) > 3 else 0.75
g = L.eval('''function(day)
 local J=Praetor.JailCell
 local function c(k) return {k*day,k*day*0.98,k*day*0.95} end
 local s={xp=c(1),xn=c(.6),yp=c(.8),yn=c(.55),top=c(1.05),mid=c(.9)}
 local f=J.LightFn(s)
 local shell=J.Shell(f)
 local door=J.Door(function(x,y,z,nx,ny,nz) return f(63+x,J.DOOR_Y2+y,z,nx,ny,nz) end)
 return shell,door,J.DOOR_Y2,J.Props
end''')
shell, door, dy2, props = g(day)
tfiles, tbase = vpkls.load(ROOT + "hl2_textures_dir.vpk")
def tex(p): return np.asarray(vtfsheet.vtf(vpkls.read(ROOT + "hl2_textures_dir.vpk", tfiles, tbase, "materials/" + p + ".vtf")).resize((256, 256)), dtype=np.float32) / 255
W1 = np.ones((4, 4, 3), dtype=np.float32)
TX = dict(outer=tex("concrete/concretewall019a"), inner=tex("concrete/concretewall009a"), floor=tex("concrete/concretefloor016a"), roof=tex("concrete/concretewall001a"),
          steel=tex("metal/metalfloor002a"), steelbox=tex("metal/metalfloor002a"), brass=W1, dark=W1, glow=W1, prop=W1)
TINT = dict(steel=(0.95, 1, 1.12), steelbox=(0.8, 0.85, 0.98), brass=(.78, .6, .26), dark=(.05, .05, .06))
tris = []
def take(t, f=lambda v: v):
    for mid, vs in t.items():
        a = np.array([[vs[i][k] for k in range(1, 9)] for i in range(1, len(vs) + 1)], dtype=np.float64)
        tn = TINT.get(mid, (1, 1, 1))
        a[:, 5:8] = np.minimum(255, a[:, 5:8] * tn)
        a = f(a); tris.append((mid, a.reshape(-1, 3, 8)))
take(shell)
op = float(sys.argv[4]) if len(sys.argv) > 4 else 0
def hinge(a):
    t = math.radians(95 * op); c, s = math.cos(t), math.sin(t); x, y = a[:, 0].copy(), a[:, 1].copy()
    a[:, 0] = x * c - y * s + 63; a[:, 1] = x * s + y * c + dy2; return a
take(door, hinge)
# furniture: triangles from vvd + vtx
mf, mb = vpkls.load(ROOT + "hl2_misc_dir.vpk")
def mdl(path):
    b = path[:-4]; rd = lambda e: vpkls.read(ROOT + "hl2_misc_dir.vpk", mf, mb, b + e)
    v = rd('.vvd'); n, fx, fs, ds = struct.unpack_from('<i', v, 16)[0], *struct.unpack_from('<3i', v, 48)
    V = np.frombuffer(v, dtype=np.float32, count=n * 12, offset=ds).reshape(-1, 12)
    pos, nor = V[:, 4:7], V[:, 7:10]
    if fx:
        o = []
        for i in range(fx):
            lod, sv, nv = struct.unpack_from('<3i', v, fs + i * 12); o += range(sv, sv + nv)
        pos, nor = pos[o], nor[o]
    m = rd('.mdl'); x = rd('.dx90.vtx'); out = []
    nbp, bpo = struct.unpack_from('<2i', x, 28); bpM = struct.unpack_from('<2i', m, 232)[1]
    for bp in range(nbp):
        o = bpo + bp * 8; nm, mo = struct.unpack_from('<2i', x, o); oM = bpM + bp * 16; mM = oM + struct.unpack_from('<i', m, oM + 12)[0]
        nl, lo = struct.unpack_from('<2i', x, o + mo); l = o + mo + lo; nme, meo = struct.unpack_from('<2i', x, l)
        vidx = struct.unpack_from('<i', m, mM + 84)[0] // 48; mesh0 = mM + struct.unpack_from('<i', m, mM + 76)[0]
        for me in range(nme):
            q = l + meo + me * 9; nsg, sgo = struct.unpack_from('<2i', x, q); voff = struct.unpack_from('<i', m, mesh0 + me * 116 + 12)[0]
            for sg in range(nsg):
                r = q + sgo + sg * 25; nv, vo, ni, io_, ns, so = struct.unpack_from('<6i', x, r)
                vid = [struct.unpack_from('<H', x, r + vo + k * 9 + 4)[0] for k in range(nv)]
                idx = np.frombuffer(x, dtype=np.uint16, count=ni, offset=r + io_)
                out += [vidx + voff + vid[i] for i in idx]
    return pos[out], nor[out]
for i in props.values():
    try: P, N = mdl(i[1])
    except Exception as e: print('mdl', i[1], e); continue
    t = math.radians(i[5]); c, s = math.cos(t), math.sin(t); a = np.zeros((len(P), 8))
    a[:, 0] = P[:, 0] * c - P[:, 1] * s + i[2]; a[:, 1] = P[:, 0] * s + P[:, 1] * c + i[3]; a[:, 2] = P[:, 2] + i[4]
    nx, ny = N[:, 0] * c - N[:, 1] * s, N[:, 0] * s + N[:, 1] * c
    sh = np.clip(.45 + .35 * N[:, 2] + .25 * nx, .15, 1) * 190
    a[:, 5] = sh; a[:, 6] = sh * .95; a[:, 7] = sh * .85; tris.append(('prop', a.reshape(-1, 3, 8)))
    print(i[1].split('/')[-1], a[:, :3].min(0).round(1), a[:, :3].max(0).round(1))
WW, HH = 900, 620
def shot(eye, at, fov, out):
    eye, at = np.array(eye, float), np.array(at, float); f = at - eye; f /= np.linalg.norm(f); r = np.cross(f, [0, 0, 1]); r /= np.linalg.norm(r); u = np.cross(r, f)
    k = WW / 2 / math.tan(math.radians(fov / 2)); img = np.zeros((HH, WW, 3), np.float32); img[:] = (.45, .55, .68); zb = np.full((HH, WW), 1e9)
    gz = 0; gr = np.array([[[-600, -600, gz, 0, 0, 120, 125, 110], [600, -600, gz, 0, 0, 120, 125, 110], [600, 600, gz, 0, 0, 120, 125, 110]], [[-600, -600, gz, 0, 0, 120, 125, 110], [600, 600, gz, 0, 0, 120, 125, 110], [-600, 600, gz, 0, 0, 120, 125, 110]]], float) * day / .75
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
views = [((230, 130, 95), (0, 0, 52), 50), ((-210, -150, 120), (0, 0, 52), 50), ((52, 46, 64), (-40, -20, 38), 95), ((-40, -10, 64), (60, 6, 50), 95)]
sheet = Image.new('RGB', (WW * 2, HH * 2))
for i, (e, a, f) in enumerate(views): sheet.paste(shot(e, a, f, None), ((i % 2) * WW, (i // 2) * HH))
sheet.save(sys.argv[2]); print('tris', sum(len(t) for _, t in tris))
