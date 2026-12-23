# Acerta letras que o GMod desenha com espaço torto em tamanho pequeno: recuo negativo na esquerda vira 1 px
# inteiro ("cha t"), e o "(" encostava na letra seguinte. Rodar uma vez sobre resource/fonts/praetor_body*.ttf.
import os
from fontTools.ttLib import TTFont
D = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "praetor", "resource", "fonts")
for f in ("praetor_body", "praetor_body_heavy", "praetor_body_black"):
    p = os.path.join(D, f + ".ttf"); t = TTFont(p); glyf, hm, cm = t["glyf"], t["hmtx"], t.getBestCmap(); done = {}
    for c, g in cm.items():
        if not (0x21 <= c <= 0x24F) or g in done or chr(c) in "jJ": continue
        gl = glyf[g]; adv, lsb = hm[g]
        if gl.numberOfContours <= 0: continue
        dx = 6 - lsb if lsb < 6 else (62 - lsb if chr(c) in "([{" and lsb > 62 else 0)
        if not dx: continue
        gl.coordinates.translate((dx, 0)); gl.recalcBounds(glyf); hm[g] = (adv, lsb + dx); done[g] = dx
    t.save(p); print(f, done)
