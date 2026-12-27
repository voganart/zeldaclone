import sys,os
from PIL import Image,ImageDraw,ImageFont
R,O=sys.argv[1:3];BG=(126,132,142)
F=lambda s,b=1:ImageFont.truetype('C:/Windows/Fonts/'+('arialbd.ttf' if b else 'arial.ttf'),s)
T={'now':('Сейчас','текущая модель, без плаща'),'A':('A · Наследник Хранителей','кремовая туника, синий плащ до колен'),'B':('B · Искра Ткакамчи','тёмно-синяя туника, алый плащ «ласточкин хвост»'),'C':('C · Бабушкино одеяло','фиолетовая туника, короткий золотой плащ')}
W,H=520,860
def tile(k,v):
    im=Image.open(f'{R}/{k}_{v}.png');bb=(60,60,580,920);return im.crop(bb)
def draw(ks,path,big=False):
    n=len(ks);hd=92;im=Image.new('RGB',((W*n) if not big else W*2,hd+(H*2 if not big else H)),BG);d=ImageDraw.Draw(im)
    for i,k in enumerate(ks):
        x=i*W
        if not big:
            if i%2: d.rectangle((x,0,x+W,im.height),fill=(134,140,150))
        c=x+(W if big else W//2)
        d.text((c,34),T[k][0],font=F(32),fill='white',anchor='mm');d.text((c,70),T[k][1],font=F(19,0),fill=(230,233,238),anchor='mm')
        for m,v in enumerate(('front','back')):
            t=tile(k,v);pos=(x+(m*W if big else 0),hd+(0 if big else m*H));im.paste(t,pos,t)
    im.save(path)
draw(['now','A','B','C'],f'{O}/overview.png')
for k in 'ABC': draw([k],f'{O}/variant_{k}.png',True)
