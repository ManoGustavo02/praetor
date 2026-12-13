# Praetor 1.8.0: desenhos dos eventos (TAB e chat), no estilo cartoon do Praetor (cor lisa + contorno escuro).
# Uso: python eventos.py <pasta com node_modules (@resvg/resvg-js)>
# Grava praetor/materials/praetor/events/<nome>.png (4x a medida usada na tela) e eventos_preview.png.
# As medidas do viewBox são as mesmas da tabela SPR em cl_events.lua. Peças brancas são tingidas no jogo.
import os, sys, json, subprocess
from PIL import Image

AQUI = os.path.dirname(os.path.abspath(__file__))
SAIDA = os.path.join(os.path.dirname(AQUI), "praetor", "materials", "praetor", "events")
KIT = sys.argv[1]
TMP = os.path.join(KIT, "ev")
os.makedirs(TMP, exist_ok=True); os.makedirs(SAIDA, exist_ok=True)
INK = "#100c1c"
S = f'stroke="{INK}" stroke-width="2" stroke-linejoin="round" stroke-linecap="round"'

def pole(col, light, top=""):
    return (f'<rect x="13" y="25" width="6" height="42" rx="2" fill="{col}" {S}/>'
            f'<path d="M15 28V62" stroke="{light}" stroke-width="1.4" stroke-linecap="round"/>{top}')

D = {
    # ---------------------------------------------------------------- postes: 32x64, a base encosta na janela, o cordão prende em y 24
    "post_christmas": (32, 64, f'''
        <path d="M13.5 66V31a5.5 5.5 0 0 1 11 0v3.5" fill="none" stroke="{INK}" stroke-width="8.6" stroke-linecap="round"/>
        <path d="M13.5 66V31a5.5 5.5 0 0 1 11 0v3.5" fill="none" stroke="#fff" stroke-width="5" stroke-linecap="round"/>
        <path d="M11 60l5-3.4M11 51.5l5-3.4M11 43l5-3.4M11 34.5l5-3.4M16.4 26.4l3.2 3.6M22.6 30.6l4.4-2" stroke="#e8343f" stroke-width="3" fill="none"/>
        <path d="M-1 66C-1 58 4 55.5 8 57.5 10 51.5 18 51.5 20 57 25 54 33 57 33 66Z" fill="#fff" {S}/>
        <path d="M4 63c2-3 5-3.6 7-2.6" stroke="#cfe0ff" stroke-width="2" fill="none" stroke-linecap="round"/>'''),
    "post_newyear": (32, 64, pole("#f0b52c", "#ffe08a", f'<circle cx="16" cy="22" r="5.5" fill="#ffd23f" {S}/><circle cx="14.4" cy="20.4" r="1.5" fill="#fff"/><rect x="10" y="59" width="12" height="7" rx="2" fill="#f0b52c" {S}/>')),
    "post_carnival": (32, 64, f'''
        <rect x="13" y="25" width="6" height="42" rx="2" fill="#fff" {S}/>
        <path d="M14.2 34l3.6-4M14.2 43l3.6-4M14.2 52l3.6-4M14.2 61l3.6-4" stroke="#ff4fb4" stroke-width="3"/>
        <circle cx="16" cy="22" r="5.5" fill="#4be08a" {S}/><circle cx="14.4" cy="20.4" r="1.5" fill="#fff"/>
        <rect x="10" y="59" width="12" height="7" rx="2" fill="#a98bff" {S}/>'''),
    "post_halloween": (32, 64, f'''
        <path d="M13 66l1-18-5-7 2-1.5 4 4.5.6-19 3 .4.4 24 4-3.5 1.6 2-5.4 6.5.8 11.600Z" fill="#6b4a8e" {S}/>
        <path d="M5.500 57.500c0-3 3-5 6-5s6 2 6 5.500-2 7-6 7-6-3-6-7.500Z" fill="none"/>
        <path d="M10.500 53.500c0-2 1-3 2.500-3.500" stroke="{INK}" stroke-width="2.600" fill="none" stroke-linecap="round"/>
        <ellipse cx="10.500" cy="59.500" rx="8.500" ry="6.500" fill="#ff8a2a" {S}/>
        <path d="M10.500 54.500c-2.500 2.500-2.500 7.500 0 10M10.500 54.500c2.500 2.500 2.500 7.500 0 10" stroke="#d96510" stroke-width="1.200" fill="none"/>'''),
    "post_junina": (32, 64, pole("#b9793f", "#dba56c", f'''
        <path d="M13.500 38h5M13.500 51h5" stroke="#7d4a20" stroke-width="1.500"/>
        <path d="M16 12l2.800 5.600 6.200.9-4.500 4.400 1 6.100-5.500-2.900-5.500 2.900 1-6.100-4.500-4.400 6.200-.9Z" fill="#ffd23f" {S}/>''')),
    # ---------------------------------------------------------------- pendurados: presos pelo meio do topo
    "bulb": (16, 32, f'<path d="M8 6.500c4.300 0 5.700 3.500 5 7.500-.7 4.200-3.200 8-5 8s-4.300-3.800-5-8c-.7-4 .7-7.500 5-7.500Z" fill="#fff" {S}/>'),
    "bulb_cap": (16, 32, f'<rect x="5" y="1.200" width="6" height="6.300" rx="1.500" fill="#5b5480" stroke="{INK}" stroke-width="1.800"/><path d="M5.800 11.500c.2-1.600.9-2.300 1.800-2.500" stroke="#fff" stroke-width="1.700" fill="none" stroke-linecap="round"/>'),
    "flag": (16, 32, f'<path d="M1.800 1.200H14.200V20L8 14.500 1.800 20Z" fill="#fff" {S}/>'),
    "pennant": (16, 32, f'<path d="M1.500 1.200H14.500L8 20Z" fill="#fff" {S}/>'),
    "ball": (16, 32, f'<circle cx="8" cy="14" r="6" fill="#fff" {S}/>'),
    "ball_cap": (16, 32, f'<path d="M8 1v5" stroke="{INK}" stroke-width="1.600"/><rect x="5.800" y="5" width="4.400" height="3.600" rx="1" fill="#ffe08a" stroke="{INK}" stroke-width="1.500"/><path d="M5 13.500c.3-1.500 1-2.200 2-2.500" stroke="#fff" stroke-width="1.700" fill="none" stroke-linecap="round"/>'),
    "star": (32, 32, f'<path d="M16 1v6" stroke="{INK}" stroke-width="1.600"/><path d="M16 5.500l3 6.200 6.800 1-4.900 4.700 1.200 6.800-6.100-3.200-6.100 3.200 1.200-6.800-4.900-4.700 6.800-1Z" fill="#ffd23f" {S}/><path d="M13.500 13.200l1.500-.4" stroke="#fff" stroke-width="1.600" stroke-linecap="round"/>'),
    "lantern": (32, 32, f'''<path d="M16 1v4" stroke="{INK}" stroke-width="2"/><path d="M14 8c0-3 1-4 3.500-4.500" stroke="#56964a" stroke-width="3" fill="none"/>
        <ellipse cx="10.800" cy="15.500" rx="5.500" ry="7.500" fill="#ff8a2a" {S}/><ellipse cx="21.200" cy="15.500" rx="5.500" ry="7.500" fill="#ff8a2a" {S}/><ellipse cx="16" cy="15.500" rx="6.300" ry="8.300" fill="#ff9d3f" {S}/>
        <path d="M8.600 14.500l3-3.500 2.400 3.500ZM18 14.500l2.400-3.500 3 3.500ZM9 17.500h14c-1 4-3.600 5-7 5s-6-1-7-5Z" fill="#ffe27a" stroke="{INK}" stroke-width="1.200" stroke-linejoin="round"/>'''),
    "ghost": (32, 32, f'''<path d="M16 1v4" stroke="{INK}" stroke-width="2"/><path d="M8.500 23.500V12.500C8.500 7.500 12 4.500 16 4.500s7.500 3 7.500 8v11l-2.500-2-2.500 2.500-2.500-2.500-2.500 2.500-2.500-2.500Z" fill="#f4f0ff" {S}/>
        <ellipse cx="13.300" cy="12.500" rx="1.600" ry="2.200" fill="{INK}"/><ellipse cx="18.700" cy="12.500" rx="1.600" ry="2.200" fill="{INK}"/><ellipse cx="16" cy="17" rx="1.500" ry="1.800" fill="{INK}"/>'''),
    # ---------------------------------------------------------------- Páscoa: em pé na borda
    "grass": (64, 16, "".join(f'<path d="M{x} 18C{x} 12 {x+dx*.4:.1f} {16-h*.6:.1f} {x+dx} {16-h} {x+dx*.7+3:.1f} {16-h*.5:.1f} {x+6} 14 {x+6} 18Z" fill="{c}" {S}/>'
        for x, dx, h, c in [(-3, 1, 9, "#3fae5f"), (3, 6, 12, "#5cdc8a"), (9, 2, 8, "#3fae5f"), (14, 0, 11, "#5cdc8a"), (19, 6, 9, "#3fae5f"), (25, 3, 12, "#5cdc8a"), (31, 1, 8, "#3fae5f"), (36, 6, 11, "#5cdc8a"), (42, 1, 9, "#3fae5f"), (47, 5, 12, "#5cdc8a"), (53, 2, 9, "#3fae5f"), (58, 1, 10, "#5cdc8a"), (61, 1, 9, "#3fae5f")])),
    "egg": (32, 32, f'<path d="M16 3.500c5.200 0 8.500 7.500 8.500 14S21 29.500 16 29.500 7.500 24 7.500 17.500s3.300-14 8.500-14Z" fill="#fff" {S}/>'),
    "egg_band": (32, 32, '<path d="M8.700 15.500l2.500-2.500 2.400 2.500 2.400-2.500 2.400 2.500 2.400-2.500 2.500 2.500c.3 1.400.3 2.600.2 4l-2.700-2.500-2.400 2.500-2.400-2.500-2.400 2.500-2.400-2.500-2.700 2.500c-.1-1.400 0-2.600.2-4Z" fill="#fff"/><circle cx="13" cy="24" r="1.500" fill="#fff"/><circle cx="19" cy="24" r="1.500" fill="#fff"/>'),
    "egg_shine": (32, 32, '<path d="M11.800 11c.6-2 1.500-3.300 2.600-4" stroke="#fff" stroke-width="2" fill="none" stroke-linecap="round"/>'),
    "tulip": (16, 32, f'<path d="M8 33V16" stroke="{INK}" stroke-width="4.600"/><path d="M8 33V16" stroke="#3fae5f" stroke-width="2.200"/><path d="M8 28c-3-.5-5-3-5.500-6 3 .5 5 2.500 5.500 6Z" fill="#5cdc8a" stroke="{INK}" stroke-width="1.500" stroke-linejoin="round"/>'),
    "tulip_top": (16, 32, f'<path d="M2.500 7l3 2.500L8 5l2.500 4.500 3-2.500c.8 5.500-1 10.500-5.500 10.500S1.700 12.500 2.500 7Z" fill="#fff" {S}/>'),
    "bunny": (32, 48, f'''<ellipse cx="11" cy="13" rx="4" ry="11" fill="#fff" {S}/><ellipse cx="11" cy="14" rx="1.600" ry="7.500" fill="#ffb3d9"/>
        <ellipse cx="21" cy="13" rx="4" ry="11" fill="#fff" {S}/><ellipse cx="21" cy="14" rx="1.600" ry="7.500" fill="#ffb3d9"/>
        <path d="M4 50V33C4 25.500 9.500 21.500 16 21.500S28 25.500 28 33v17Z" fill="#fff" {S}/>
        <circle cx="11.500" cy="32" r="1.900" fill="{INK}"/><circle cx="20.500" cy="32" r="1.900" fill="{INK}"/><circle cx="8.300" cy="36" r="2" fill="#ffc4e0"/><circle cx="23.700" cy="36" r="2" fill="#ffc4e0"/>
        <path d="M14.600 35.300h2.800L16 37Z" fill="#ff7cc0" stroke="{INK}" stroke-width="1"/><path d="M16 37v1.500M13.500 39.500c1 .8 2 .6 2.500-1 .5 1.600 1.500 1.800 2.500 1" stroke="{INK}" stroke-width="1.300" fill="none" stroke-linecap="round"/>'''),
    # ---------------------------------------------------------------- adesivos da foto do mapa (64x64)
    "pic_christmas": (64, 64, f'''<g transform="translate(64 0) scale(-1 1)"><g stroke-width="3"><path d="M9 43C11 21 26 8 43 11c10 2 14 12 13 23l-6.500-1.500C48 25 43 23 38 25c-5 2.500-4 9 1 16Z" fill="#e8343f" stroke="{INK}" stroke-width="3" stroke-linejoin="round"/>
        <rect x="4.500" y="39" width="44" height="13" rx="6.500" fill="#fff" stroke="{INK}" stroke-width="3"/><circle cx="53" cy="36" r="6.500" fill="#fff" stroke="{INK}" stroke-width="3"/><path d="M11 45.500h14" stroke="#cfe0ff" stroke-width="3" stroke-linecap="round"/></g></g>'''),
    "pic_newyear": (64, 64, f'''<path d="M12 52L30 12 52 46Z" fill="#4aa8ff" stroke="{INK}" stroke-width="3" stroke-linejoin="round"/><path d="M20.500 35l18-8M16.500 44l29.500-9" stroke="#ffd23f" stroke-width="5"/>
        <path d="M12 52L30 12 52 46Z" fill="none" stroke="{INK}" stroke-width="3" stroke-linejoin="round"/><circle cx="30" cy="13" r="6.500" fill="#ff4d5e" stroke="{INK}" stroke-width="3"/>'''),
    "pic_carnival": (64, 64, f'''<path d="M6 24c9-7 18-6 26 0 8-6 17-7 26 0-1 14-9 22-17 22-4.500 0-7-3-9-6.500-2 3.500-4.500 6.500-9 6.500C15 46 7 38 6 24Z" fill="#a98bff" stroke="{INK}" stroke-width="3" stroke-linejoin="round"/>
        <ellipse cx="20.500" cy="31" rx="6.500" ry="4.500" fill="{INK}"/><ellipse cx="43.500" cy="31" rx="6.500" ry="4.500" fill="{INK}"/><circle cx="32" cy="24" r="3.600" fill="#ffd23f" stroke="{INK}" stroke-width="2"/>'''),
    "pic_easter": (64, 64, f'''<path d="M24 12c8 0 13 12 13 22s-5 18-13 18-13-8-13-18 5-22 13-22Z" fill="#ffb3d9" stroke="{INK}" stroke-width="3"/><path d="M12.500 30l5-4 6.500 5 6.500-5 5 4M12.500 39l5-4 6.500 5 6.500-5 5 4" stroke="#ff6fae" stroke-width="3.500" fill="none" stroke-linejoin="round"/>
        <path d="M43 22c7 0 11 10 11 17.500S50 54 43 54s-11-7-11-14.500S36 22 43 22Z" fill="#a8e6ff" stroke="{INK}" stroke-width="3"/><circle cx="40" cy="35" r="2.600" fill="#4aa8ff"/><circle cx="47" cy="40" r="2.600" fill="#4aa8ff"/><circle cx="40" cy="46" r="2.600" fill="#4aa8ff"/>'''),
    "pic_halloween": (64, 64, f'''<path d="M30 18c0-6 2-9 8-10" stroke="{INK}" stroke-width="7" fill="none" stroke-linecap="round"/><path d="M30 18c0-6 2-9 8-10" stroke="#56964a" stroke-width="3.500" fill="none" stroke-linecap="round"/>
        <ellipse cx="19" cy="36" rx="12" ry="16" fill="#ff8a2a" stroke="{INK}" stroke-width="3"/><ellipse cx="45" cy="36" rx="12" ry="16" fill="#ff8a2a" stroke="{INK}" stroke-width="3"/><ellipse cx="32" cy="36" rx="13.500" ry="18" fill="#ff9d3f" stroke="{INK}" stroke-width="3"/>
        <path d="M15 33l6.500-7 5 7ZM37.500 33l5-7 6.500 7ZM15 39h34c-2 9-8 12-17 12s-15-3-17-12Z" fill="#ffe27a" stroke="{INK}" stroke-width="2.200" stroke-linejoin="round"/>'''),
    "pic_junina": (64, 64, f'''<ellipse cx="32" cy="44" rx="29" ry="8.500" fill="#e8c06a" stroke="{INK}" stroke-width="3"/><path d="M16 43C16 26 22 17 32 17s16 9 16 26c-9 3.500-23 3.500-32 0Z" fill="#f2cf7a" stroke="{INK}" stroke-width="3" stroke-linejoin="round"/>
        <path d="M16.200 37c10 3.500 21.600 3.500 31.600 0l.2 6c-9 3.500-23 3.500-32 0Z" fill="#e8343f" stroke="{INK}" stroke-width="2.200" stroke-linejoin="round"/>'''),
    # ---------------------------------------------------------------- o que cai
    "dot": (16, 16, '<circle cx="8" cy="8" r="6.500" fill="#fff"/>'),
    "glow": (64, 64, '<defs><radialGradient id="g"><stop offset="0" stop-color="#fff" stop-opacity="1"/><stop offset=".35" stop-color="#fff" stop-opacity=".42"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></radialGradient></defs><circle cx="32" cy="32" r="31" fill="url(#g)"/>'),
    "flake": (32, 32, '<g stroke="#fff" stroke-width="2.600" stroke-linecap="round" fill="none">' + "".join(f'<path transform="rotate({a} 16 16)" d="M16 16V3.500M12.500 6.500L16 10l3.500-3.500"/>' for a in range(0, 360, 60)) + '</g>'),
    "paper": (16, 16, '<rect x="2" y="2" width="12" height="12" rx="1.500" fill="#fff"/>'),
    "petal": (16, 16, '<path d="M2.500 12C2 6 6 2 13.500 2.500 14 9.500 9.500 14 2.500 12Z" fill="#fff"/>'),
    "bat": (64, 32, f'<path d="M32 12l-2.500-4.500-1.500 5C23 7 14 4 3 6c4 3 5.500 7 5.500 12 4-3 8-2.500 10.500 1 3-3 6.500-2.500 9 .5L32 27l4-7.500c2.500-3 6-3.500 9-.5 2.500-3.500 6.500-4 10.500-1 0-5 1.500-9 5.500-12-11-2-20 1-25 6.500l-1.500-5Z" fill="#7d5bc0" {S}/><circle cx="29.800" cy="14.500" r="1.200" fill="#ffd23f"/><circle cx="34.200" cy="14.500" r="1.200" fill="#ffd23f"/>'),
    # ---------------------------------------------------------------- cena de Halloween do TAB aberto
    "moon": (128, 128, f'''<circle cx="64" cy="64" r="56" fill="#ffe9ad" stroke="{INK}" stroke-width="4"/><path d="M64 8a56 56 0 0 1 0 112 66 66 0 0 0 0-112Z" fill="#f2cf7f"/>
        <circle cx="43" cy="42" r="9" fill="#f2cf7f"/><circle cx="36" cy="76" r="13" fill="#f2cf7f"/><circle cx="66" cy="92" r="6" fill="#f2cf7f"/><circle cx="67" cy="58" r="5" fill="#f2cf7f"/><circle cx="88" cy="46" r="8" fill="#e3b964"/><circle cx="94" cy="80" r="6" fill="#e3b964"/>
        <circle cx="64" cy="64" r="56" fill="none" stroke="{INK}" stroke-width="4"/>'''),
    "web": (128, 128, '<g stroke="#fff" fill="none" stroke-linecap="round">' + "".join(f'<path d="M0 0L{x} {y}" stroke-width="2"/>' for x, y in ((126, 6), (112, 48), (84, 84), (48, 112), (6, 126))) + "".join(f'<path d="M{r} {r*.048:.1f}Q{r*.83:.1f} {r*.19:.1f} {r*.87:.1f} {r*.373:.1f} {r*.7:.1f} {r*.44:.1f} {r*.655:.1f} {r*.655:.1f} {r*.44:.1f} {r*.7:.1f} {r*.373:.1f} {r*.87:.1f} {r*.19:.1f} {r*.83:.1f} {r*.048:.1f} {r}" stroke-width="1.600"/>' for r in (32, 58, 86, 114)) + '</g>'),
    "spider": (64, 64, f'''<g stroke="{INK}" stroke-width="3.400" fill="none" stroke-linecap="round" stroke-linejoin="round"><path d="M22 32L11 23 6 31M21 38L8 36 4 45M22 44L11 49 10 58M42 32L53 23 58 31M43 38L56 36 60 45M42 44L53 49 54 58"/></g>
        <circle cx="32" cy="22" r="9" fill="#5b3f94" stroke="{INK}" stroke-width="3"/><ellipse cx="32" cy="41" rx="14" ry="14.500" fill="#7d5bc0" stroke="{INK}" stroke-width="3"/><path d="M28 36l8 9M36 36l-8 9" stroke="#ff8a2a" stroke-width="3" stroke-linecap="round"/><circle cx="28.500" cy="20" r="2.600" fill="#fff"/><circle cx="35.500" cy="20" r="2.600" fill="#fff"/><circle cx="28.800" cy="20.500" r="1.200" fill="{INK}"/><circle cx="35.200" cy="20.500" r="1.200" fill="{INK}"/>'''),
    "cord": (16, 16, '<rect x="0" y="4" width="16" height="8" fill="#fff"/>'),
}
jobs = []
for n, (w, h, body) in D.items():
    p = os.path.join(TMP, n + ".svg")
    open(p, "w", encoding="utf-8").write(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}">{body}</svg>')
    jobs.append([p, w * 4, os.path.join(SAIDA, n + ".png")])
js = """const { Resvg } = require('@resvg/resvg-js'); const fs = require('fs');
for (const [p, w, o] of JSON.parse(fs.readFileSync(0,'utf8'))) fs.writeFileSync(o, new Resvg(fs.readFileSync(p,'utf8'), { fitTo: { mode: 'width', value: w } }).render().asPng());"""
subprocess.run(["node", "-e", js], input=json.dumps(jobs).encode(), cwd=KIT, check=True)
for _, _, o in jobs: Image.open(o).convert("RGBA").save(o, optimize=True)
prev = Image.new("RGBA", (1100, 1000), (60, 52, 92, 255)); x = y = 8; rowh = 0
for _, w, o in jobs:
    im = Image.open(o)
    if x + im.width > 1090: x, y, rowh = 8, y + rowh + 8, 0
    prev.alpha_composite(im, (x, y)); x += im.width + 8; rowh = max(rowh, im.height)
prev.crop((0, 0, 1100, y + rowh + 8)).convert("RGB").save(os.path.join(AQUI, "eventos_preview.png"))
print(len(jobs), "desenhos", sum(os.path.getsize(o) for _, _, o in jobs) // 1024, "KB")
