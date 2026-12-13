# Lê um modelo do jogo (mdl + vvd + vtx) com uv e textura, e os pontos de encaixe (attachments).
import struct, sys, os, re
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vpkls
G = "D:/SteamLibrary/steamapps/common/GarrysMod/"
PAKS = [G + p for p in ("sourceengine/hl2_misc_dir.vpk", "sourceengine/hl2_textures_dir.vpk", "garrysmod/garrysmod_dir.vpk")]
_c = {}
def rd(path):
    path = path.lower().replace("\\", "/")
    if os.path.isfile(G + "garrysmod/" + path): return open(G + "garrysmod/" + path, "rb").read()
    for p in PAKS:
        if p not in _c: _c[p] = vpkls.load(p)
        f, b = _c[p]
        if path in f: return vpkls.read(p, f, b, path)
    return None
def cstr(b, o): return b[o:b.index(b"\0", o)].decode("latin1")
def load(path):
    b = path[:-4]; v = rd(b + ".vvd"); m = rd(path); x = rd(b + ".dx90.vtx")
    n, fx, fs, ds = struct.unpack_from("<i", v, 16)[0], *struct.unpack_from("<3i", v, 48)
    V = np.frombuffer(v, dtype=np.float32, count=n * 12, offset=ds).reshape(-1, 12)
    pos, nor, uv = V[:, 4:7], V[:, 7:10], V[:, 10:12]
    if fx:
        o = []
        for i in range(fx):
            _, sv, nv = struct.unpack_from("<3i", v, fs + i * 12); o += range(sv, sv + nv)
        pos, nor, uv = pos[o], nor[o], uv[o]
    nt, to = struct.unpack_from("<2i", m, 204); ncd, cdo = struct.unpack_from("<2i", m, 212); nsk, nsf, sko = struct.unpack_from("<3i", m, 220)
    names = [cstr(m, to + i * 64 + struct.unpack_from("<i", m, to + i * 64)[0]) for i in range(nt)]
    dirs = [cstr(m, struct.unpack_from("<i", m, cdo + i * 4)[0]) for i in range(ncd)]
    skin = [struct.unpack_from("<h", m, sko + i * 2)[0] for i in range(nsk)]
    nat, ato = struct.unpack_from("<2i", m, 240)
    att = {cstr(m, ato + i * 92 + struct.unpack_from("<i", m, ato + i * 92)[0]): struct.unpack_from("<12f", m, ato + i * 92 + 12) for i in range(nat)}
    # o jogo desenha a malha na pose do osso, que pode estar girada em relação à malha gravada
    nb, bo = struct.unpack_from("<2i", m, 156); M = np.eye(4)
    if nb == 1:
        p0 = struct.unpack_from("<3f", m, bo + 32); qx, qy, qz, qw = struct.unpack_from("<4f", m, bo + 44)
        # a animação parada pode trocar a rotação do osso (Quat48 / Quat64)
        na_, ai = struct.unpack_from("<2i", m, 180)
        if na_:
            blk, off = struct.unpack_from("<2i", m, ai + 52); o = ai + off
            if blk == 0 and off:
                fl = m[o + 1]
                if fl & 2:
                    a_, b_, c_ = struct.unpack_from("<3H", m, o + 4); qx, qy = (a_ - 32768) / 32768, (b_ - 32768) / 32768; qz = ((c_ & 0x7fff) - 16384) / 16384
                    qw = max(0, 1 - qx * qx - qy * qy - qz * qz) ** .5 * (-1 if c_ & 0x8000 else 1)
                elif fl & 32:
                    v64 = struct.unpack_from("<Q", m, o + 4)[0]; f21 = lambda n: ((v64 >> n & 0x1fffff) - 1048576) / 1048576.5; qx, qy, qz = f21(0), f21(21), f21(42)
                    qw = max(0, 1 - qx * qx - qy * qy - qz * qz) ** .5 * (-1 if v64 >> 63 else 1)
        Rm = np.array([[1 - 2 * (qy * qy + qz * qz), 2 * (qx * qy - qz * qw), 2 * (qx * qz + qy * qw)], [2 * (qx * qy + qz * qw), 1 - 2 * (qx * qx + qz * qz), 2 * (qy * qz - qx * qw)], [2 * (qx * qz - qy * qw), 2 * (qy * qz + qx * qw), 1 - 2 * (qx * qx + qy * qy)]])
        B = np.eye(4); B[:3, :3] = Rm; B[:3, 3] = p0
        M = B @ np.vstack([np.array(struct.unpack_from("<12f", m, bo + 96)).reshape(3, 4), [0, 0, 0, 1]])
        pos = pos @ M[:3, :3].T + M[:3, 3]; nor = nor @ M[:3, :3].T
    out = {}
    nbp, bpo = struct.unpack_from("<2i", x, 28); bpM = struct.unpack_from("<2i", m, 232)[1]
    for bp in range(nbp):
        o = bpo + bp * 8; _, mo = struct.unpack_from("<2i", x, o); oM = bpM + bp * 16; mM = oM + struct.unpack_from("<i", m, oM + 12)[0]
        _, lo = struct.unpack_from("<2i", x, o + mo); l = o + mo + lo; nme, meo = struct.unpack_from("<2i", x, l)
        vidx = struct.unpack_from("<i", m, mM + 84)[0] // 48; mesh0 = mM + struct.unpack_from("<i", m, mM + 76)[0]
        for me in range(nme):
            q = l + meo + me * 9; nsg, sgo = struct.unpack_from("<2i", x, q); mat = struct.unpack_from("<i", m, mesh0 + me * 116)[0]; voff = struct.unpack_from("<i", m, mesh0 + me * 116 + 12)[0]
            idx_all = []
            for sg in range(nsg):
                r = q + sgo + sg * 25; nv, vo, ni, io_ = struct.unpack_from("<4i", x, r)
                vid = [struct.unpack_from("<H", x, r + vo + k * 9 + 4)[0] for k in range(nv)]
                idx_all += [vidx + voff + vid[i] for i in np.frombuffer(x, dtype=np.uint16, count=ni, offset=r + io_)]
            t = names[skin[mat] if mat < len(skin) else mat]
            out.setdefault(t, []).extend(idx_all)
    return {t: (pos[i], nor[i], uv[i]) for t, i in out.items()}, dirs, att
def texture(name, dirs):
    for d in dirs:
        vmt = rd("materials/" + (d + name).replace("\\", "/").lstrip("/") + ".vmt")
        if not vmt: continue
        t = re.search(r'"?\$basetexture"?\s+"?([^"\r\n]+)"?', vmt.decode("latin1"), re.I)
        if t:
            b = rd("materials/" + t.group(1).strip().replace("\\", "/").lower().removesuffix(".vtf") + ".vtf")
            if b: return b
    return None
if __name__ == "__main__":
    for p in sys.argv[1:]:
        try: t, d, a = load(p)
        except Exception as e: print("??", p, repr(e)[:80]); continue
        P = np.concatenate([v[0] for v in t.values()]); N = np.concatenate([v[1] for v in t.values()])
        print(p.split("/")[-1], "min", P.min(0).round(1), "max", P.max(0).round(1), "encosto em", (P[P[:, 2] > P[:, 2].min() + .75 * np.ptp(P[:, 2])].mean(0) - (P.max(0) + P.min(0)) / 2).round(0)[:2], {k: np.round(v, 1).tolist() for k, v in a.items()})
        tri = P.reshape(-1, 3, 3); nt = N.reshape(-1, 3, 3).mean(1); up = nt[:, 2] > 0.9
        ar = np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=1) / 2
        z = tri[up][:, :, 2].mean(1).round(0); h = {}
        for zz, aa in zip(z, ar[up]): h[zz] = h.get(zz, 0) + aa
        print("   superfícies de cima (z: área):", sorted(((float(k), int(v)) for k, v in h.items() if v > 25)))
