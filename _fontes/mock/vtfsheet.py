import sys,struct,re,io
sys.path.insert(0,sys.argv[1])
import vpkls
from PIL import Image,ImageDraw
BPP={13:8,15:16,14:16}
def vtf(b):
    w,h=struct.unpack_from('<HH',b,16); frames=struct.unpack_from('<H',b,24)[0]
    fmt=struct.unpack_from('<I',b,52)[0]
    def size(w,h):
        if fmt==13 or fmt==20: return max(1,(w+3)//4)*max(1,(h+3)//4)*8
        if fmt in(14,15): return max(1,(w+3)//4)*max(1,(h+3)//4)*16
        if fmt in(0,12,11,1,16): return w*h*4
        if fmt in(2,3): return w*h*3
        raise Exception('fmt %d'%fmt)
    n=size(w,h); data=b[-n:] if frames<=1 else b[-n*frames:-n*(frames-1)]
    if fmt in(13,20,14,15):
        four={13:b'DXT1',20:b'DXT1',14:b'DXT3',15:b'DXT5'}[fmt]
        hd=b'DDS '+struct.pack('<7I',124,0x81007,h,w,n,0,0)+b'\0'*44+struct.pack('<2I4s5I',32,4,four,0,0,0,0,0)+struct.pack('<5I',0x1000,0,0,0,0)
        return Image.open(io.BytesIO(hd+data)).convert('RGB')
    if fmt in(2,3):
        im=Image.frombytes('RGB',(w,h),data)
        if fmt==3: r,g,bb=im.split(); im=Image.merge('RGB',(bb,g,r))
        return im
    im=Image.frombytes('RGBA',(w,h),data); r,g,bb,a=im.split()
    if fmt in(12,16): im=Image.merge('RGB',(bb,g,r))
    return im.convert('RGB')
if __name__=='__main__':
    dv=sys.argv[2]; pat=re.compile(sys.argv[3]); out=sys.argv[4]
    files,base=vpkls.load(dv); L=[f for f in sorted(files) if pat.search(f) and not re.search('normal|mask|_ref|height',f)][:72]
    T=150; cols=9; im=Image.new('RGB',(cols*T,((len(L)+cols-1)//cols)*(T+14)),(20,20,20)); d=ImageDraw.Draw(im)
    for i,f in enumerate(L):
        x,y=(i%cols)*T,(i//cols)*(T+14)
        try: im.paste(vtf(vpkls.read(dv,files,base,f)).resize((T-4,T-4)),(x,y))
        except Exception as e: d.text((x,y+20),str(e),fill='red')
        d.text((x,y+T-4),f.split('/')[-1][:-4],fill='white')
    im.save(out); print(len(L))
