# Gera (ou refaz) o bloco de traduções de uma versão no último sh_lang_N.lua.
# Lista: chave|inglês|português (um por linha; \| = barra de verdade, \n = quebra de linha).
# Uso: python genlang.py <lista.txt> <versão, ex.: 1.8.0>
import io, re, sys, time
import glob
F = sorted(glob.glob(__file__.replace("\\", "/").rsplit("/", 3)[0] + "/praetor/lua/praetor/sh_lang_*.lua"))[-1]
lista, ver = sys.argv[1], sys.argv[2]
rows = []
for i, l in enumerate(io.open(lista, encoding="utf-8").read().split("\n"), 1):
    if not l.strip() or l.startswith("#"): continue
    p = [x.replace("\0", "|") for x in l.replace("\\|", "\0").split("|")]
    if len(p) != 3: raise SystemExit("linha %d: %r" % (i, l))
    rows.append(p)
dup = {k for k in [r[0] for r in rows] if [r[0] for r in rows].count(k) > 1}
if dup: raise SystemExit("repetidas: %s" % dup)
q = lambda t: '"' + t.replace('"', '\\"') + '"'
ini, fim = "-- >>> %s\n" % ver, "-- <<< %s\n" % ver
bloco = ini + "".join('P.AddPhrases("%s", {\n%s})\n\n' % (l, "".join("\t%s = %s,\n" % (r[0], q(r[n])) for r in rows)) for l, n in (("en", 1), ("pt", 2))) + fim
s = io.open(F, encoding="utf-8", newline="").read()
if ini in s: s = s[:s.index(ini)] + s[s.index(fim) + len(fim):]
s = s.rstrip("\n") + "\n\n" + bloco
for _ in range(8):
    try: io.open(F, "w", encoding="utf-8", newline="").write(s); break
    except OSError: time.sleep(0.4)
print(len(rows), "chaves")
