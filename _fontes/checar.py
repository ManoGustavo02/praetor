# Checagem antes de publicar: sintaxe, tamanho enviado aos jogadores, textos EN/PT, ícones, lista do loader.
# Uso: python checar.py (precisa de lupa)
import io,re,os,glob
from lupa.luajit21 import LuaRuntime
import lzma,sys
sys.stdout.reconfigure(encoding="utf-8")
A=os.path.dirname(os.path.dirname(os.path.abspath(__file__))).replace("\\","/")+"/praetor/"
L=LuaRuntime(); ld=L.eval("function(s,n) local f,e=loadstring(s,n) return e end")
src={}
def gm(s):
    # GLua: continue, !=, &&, ||, !, // e /* */
    return s
bad=0
for f in glob.glob(A+"lua/**/*.lua",recursive=True):
    s=io.open(f,encoding="utf-8").read(); src[f.replace("\\","/")]=s
    e=ld(re.sub(r"\bcontinue\b","do end",s),"@"+os.path.basename(f))
    if e: bad+=1; print("SINTAXE",e)
print(len(src),"arquivos, erros:",bad)
# o GMod não envia para o jogador arquivo com mais de 64 KB comprimido (LZMA): quem entra fica sem ele
tam=sorted(((len(lzma.compress(v.encode(),format=lzma.FORMAT_ALONE)),k.split("/")[-1]) for k,v in src.items() if not k.split("/")[-1].startswith("sv_")),reverse=True)
print("maiores enviados:",", ".join("%s %d KB"%(n,t//1024) for t,n in tam[:4]))
for t,n in tam:
    if t>45*1024: print("ARQUIVO GRANDE DEMAIS:",n,t)
al="\n".join(v for k,v in src.items() if "sh_lang" not in k)
lang="\n".join(v for k,v in src.items() if "sh_lang" in k)
keys={}
# carrega os idiomas
L.execute("Praetor={Lang={}} P=Praetor")
m=re.findall(r"(?m)(?:^|[{,;\t ])([a-z][a-z0-9_]*) = \"",lang)
from collections import Counter
c=Counter(m)
used=set(re.findall(r'P\.L\("([a-z0-9_]+)"',al))|set(re.findall(r'P\.Notify\([^,]+, "([a-z0-9_]+)"',al))|set(re.findall(r'return "((?:err|ok)_[a-z0-9_]+)"',al))
print("chaves usadas sem texto:",[k for k in used if c[k]==0 and not k.endswith("_")])
print("chaves só em um idioma:",[k for k in used if c[k]==1][:20])
ic={os.path.basename(x)[:-4] for x in glob.glob(A+"materials/praetor/icons/*.png")}
ui=set(re.findall(r'UI\.Icon(?:Rot)?\("([a-z0-9_]+)"',al))|set(re.findall(r'icon = "([a-z0-9_]+)"',al))
print("ícones faltando:",[i for i in ui if i not in ic])
auto=src[A+"lua/autorun/_praetor.lua"]
lst=set(re.findall(r'"((?:sh|sv|cl)_[a-z0-9_]+\.lua)"',auto)); fs={os.path.basename(k) for k in src if "/lua/praetor/" in k}
print("fora do loader:",fs-lst," no loader sem arquivo:",lst-fs)
evu=set(re.findall(r'spr\("([a-z_]+)"',al))|set(re.findall(r'hang\("([a-z_]+)"',al)); evf={os.path.basename(x)[:-4] for x in glob.glob(A+"materials/praetor/events/*.png")}
print("eventos faltando:",evu-evf-{"post_","pic_"})
