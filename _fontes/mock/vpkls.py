import struct,sys,re,os
def load(dirvpk):
    d=open(dirvpk,'rb').read()
    sig,ver,tree=struct.unpack_from('<III',d,0)
    off=28 if ver==2 else 12
    i=off; files={}
    def cs():
        nonlocal i
        j=d.index(b'\0',i); s=d[i:j].decode('latin-1'); i=j+1; return s
    while True:
        ext=cs()
        if not ext: break
        while True:
            path=cs()
            if not path: break
            while True:
                name=cs()
                if not name: break
                crc,pre,arch,eo,el,term=struct.unpack_from('<IHHIIH',d,i); i+=18
                files[path+'/'+name+'.'+ext]=(arch,eo,el,d[i:i+pre]); i+=pre
    return files,off+tree
def read(dirvpk,files,base,f):
    arch,eo,el,pre=files[f]
    if arch==0x7fff:
        d=open(dirvpk,'rb'); d.seek(base+eo); return pre+d.read(el)
    a=dirvpk.replace('_dir.vpk','_%03d.vpk'%arch); d=open(a,'rb'); d.seek(eo); return pre+d.read(el)
if __name__=='__main__':
    dv=sys.argv[1]; pat=re.compile(sys.argv[2])
    files,base=load(dv)
    for f in sorted(files):
        if pat.search(f):
            if f.endswith('.mdl'):
                b=read(dv,files,base,f)
                hmin=struct.unpack_from('<3f',b,104); hmax=struct.unpack_from('<3f',b,116)
                print(f, [round(x,1) for x in hmin], [round(x,1) for x in hmax])
            else: print(f)
