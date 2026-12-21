import math
from PIL import Image, ImageDraw
S=8; N=128; W=N*S
im=Image.new('L',(W,W),0); d=ImageDraw.Draw(im)
bx,by=W/2,W*0.80   # leaf base
def leaflet(ang,length,width,serr=5):
    a=math.radians(ang); L=length*W*0.74
    ux,uy=math.sin(a),-math.cos(a); px,py=-uy,ux
    pts=[];ts=[i/60 for i in range(61)]
    for sgn in (1,-1):
        seq=ts if sgn==1 else ts[::-1]
        for t in seq:
            prof=math.sin(math.pi*t**0.75)**0.9
            saw=1+0.16*(abs(((t*serr)%1)-0.5)*2-0.5)*(1 if 0.12<t<0.97 else 0)
            w=width*W*0.5*prof*saw
            pts.append((bx+ux*L*t+px*w*sgn, by+uy*L*t+py*w*sgn))
    d.polygon(pts,fill=255)
for ang,ln,wd in [(0,1.0,0.115),(34,0.88,0.10),(-34,0.88,0.10),(66,0.68,0.085),(-66,0.68,0.085),(96,0.45,0.07),(-96,0.45,0.07)]:
    leaflet(ang,ln,wd)
d.polygon([(bx-W*0.012,by),(bx+W*0.012,by),(bx+W*0.006,W*0.96),(bx-W*0.006,W*0.96)],fill=255)
im=im.resize((N,N),Image.LANCZOS)
rgba=Image.new('RGBA',(N,N),(255,255,255,0)); rgba.putalpha(im)
rgba.save('../addon/PineappleExpressLoot/Art/leaf.tga')
bg=Image.new('RGB',(N,N),(11,18,14)); bg.paste(Image.new('RGB',(N,N),(95,196,111)),mask=im); bg.resize((256,256)).save('/tmp/leaf_prev.png')
