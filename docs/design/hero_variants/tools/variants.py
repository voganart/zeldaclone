# Собирает hero_A/B/C.glb: правит только POSITION и TEXCOORD_0 в копии character.glb (скелет, веса, анимации — байт в байт)
import sys,os,numpy as np
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from parts import load,acc
SRC=sys.argv[1];OUT=sys.argv[2]
raw=open(SRC,'rb').read();j,b=load(SRC);base=len(raw)-len(b)
pr=[m for m in j['meshes'] if m['name']=='Character_mesh'][0]['primitives'][0];A=pr['attributes']
P,po=acc(j,b,A['POSITION']);U,uo=acc(j,b,A['TEXCOORD_0']);J,_=acc(j,b,A['JOINTS_0']);W,_=acc(j,b,A['WEIGHTS_0']);I,_=acc(j,b,pr['indices']);I=I.reshape(-1,3).astype(int)
names=[j['nodes'][n]['name'] for n in j['skins'][0]['joints']]
def wt(f): return np.array([[f(names[k]) for k in r] for r in J]).astype(float).__mul__(W).sum(1)
smooth=lambda a,b_,x:(lambda t:t*t*(3-2*t))(np.clip((x-a)/(b_-a),0,1))
def cell(u): return (int(u[0]*1024/51.7),int(u[1]*1024/51.8))
C=[cell(U[I[np.any(I==i,1)][0]].mean(0)) for i in range(len(P))]
def part(i):
    c=C[i];x,y,z=P[i]
    if c==(3,0): return 'brow' if 1.5<y<1.6 and z>.27 and abs(x)<.23 and i in BROW else ('sole' if y<.3 else 'hair')
    if c==(3,1): return 'hands' if abs(x)>.36 and y<1.0 else 'skin'
    if c==(0,9): return 'boot' if y<.3 else 'tunic'
    if c==(5,0): return 'boot' if y<.3 else ('cuff' if abs(x)>.4 else 'belt')
    if c==(5,9): return 'sleeve'
    return {(2,0):'face',(2,6):'scarf',(4,8):'brooch' if y>.9 else 'buckle',(4,9):'pants'}[c]
# брови — отдельные куски из 22 треугольников
q={};w=[q.setdefault(tuple(np.round(p,4)),len(q)) for p in P];par=list(range(len(q)))
def f(x):
    while par[x]!=x:x=par[x]
    return x
for t in I:
    for k in (1,2):par[f(w[t[k]])]=f(w[t[0]])
root=[f(x) for x in w];BROW=set()
for r in set(root):
    ix=[i for i in range(len(P)) if root[i]==r]
    v=P[ix]
    if C[ix[0]]==(3,0) and v[:,1].min()>1.5 and v[:,1].max()<1.59:BROW|=set(ix)
PART=[part(i) for i in range(len(P))]
def build(name,shape,colors):
    p=P.astype(float).copy();h=wt(lambda n:n=='head.x');piv=np.array([0,1.21,.0])
    p+=(p-piv)*((shape['head']-1)*h)[:,None]
    for s in (-1,1):
        m=wt(lambda n:n.split('.')[0].rstrip('123_base') in('hand','thumb','middle') and n.endswith('.l' if s>0 else '.r'))
        c=np.array([s*.655,.724,-.033]);p+=(p-c)*((shape['hands']-1)*m)[:,None]
        m=((np.sign(P[:,0])==s)&(P[:,1]<.30)&(np.abs(P[:,0])<.4))*(1-smooth(.2,.3,P[:,1]));c=np.array([s*.16,0,.02])
        d=(p-c)*np.array([1,.5,1]);p+=d*((shape['boots']-1)*m)[:,None]
    core=(np.abs(P[:,0])<.35)&(P[:,1]<1.0)
    p[:,1]+=core*shape['hem']*smooth(.26,.42,P[:,1])*(1-smooth(.55,.95,P[:,1]))
    t=wt(lambda n:n.startswith(('spine','root')))*(P[:,1]<1.0)*smooth(.42,.6,P[:,1])*(1-smooth(.85,1.0,P[:,1]))
    p[:,0]*=1+(shape.get('waist',1)-1)*t
    u=U.copy()
    for i in range(len(P)):
        c=colors.get(PART[i])
        if c: u[i]=((c[0]+.5)*51.75/1024,(c[1]+.5)*51.8/1024)
    o=bytearray(raw);v=p.astype('<f4');o[base+po:base+po+v.nbytes]=v.tobytes();o[base+uo:base+uo+u.nbytes]=u.astype('<f4').tobytes()
    # границы POSITION в json той же длины не правим: 5–12 % внутрь габарита, Godot считает AABB сам
    open(os.path.join(OUT,name),'wb').write(o)
    print(name,'head',P[:,1].max().round(3),'->',p[:,1].max().round(3),'max shift',np.abs(p-P).max().round(3))
CR=(4,11)
build('hero_A.glb',dict(head=.93,hands=1.10,boots=1.08,hem=.045),
  dict(tunic=(1,3),sleeve=(3,5),pants=(1,5),scarf=(4,6),belt=(1,1),cuff=(1,1),boot=(1,1),sole=(3,0),hair=(5,0),brow=(5,0),brooch=CR,buckle=(5,8)))
build('hero_B.glb',dict(head=.95,hands=1.12,boots=1.10,hem=.035,waist=.95),
  dict(tunic=(1,9),sleeve=(7,4),pants=(2,3),scarf=(5,8),belt=(6,2),cuff=(6,2),boot=(6,2),sole=(3,0),hair=(1,8),brow=(5,0),brooch=CR,buckle=(5,8)))
build('hero_C.glb',dict(head=.90,hands=1.10,boots=1.12,hem=.05,waist=.94),
  dict(tunic=(2,10),sleeve=(5,2),pants=(3,4),scarf=(4,9),belt=(1,1),cuff=(1,1),boot=(2,4),sole=(1,4),hair=(3,0),brow=(3,0),brooch=CR,buckle=(4,8)))
from collections import Counter;print(Counter(PART))
