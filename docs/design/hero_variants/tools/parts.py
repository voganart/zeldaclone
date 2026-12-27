import json,struct,numpy as np
from collections import defaultdict
def load(p):
    b=open(p,'rb').read();n=struct.unpack('<I',b[12:16])[0];j=json.loads(b[20:20+n]);o=20+n;m=struct.unpack('<I',b[o:o+4])[0];return j,bytearray(b[o+8:o+8+m])
T={5121:('u1',1),5123:('<u2',2),5125:('<u4',4),5126:('<f4',4)};N={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
def acc(j,b,i):
    a=j['accessors'][i];v=j['bufferViews'][a['bufferView']];o=v.get('byteOffset',0)+a.get('byteOffset',0);t,s=T[a['componentType']];n=N[a['type']]
    assert v.get('byteStride',s*n)==s*n
    return np.frombuffer(b,t,a['count']*n,o).reshape(-1,n).copy(),o
if __name__=='__main__':
    j,b=load('character.glb')
    print([m.get('name') for m in j['meshes']],j.get('images'),j.get('materials'))
    m=[x for x in j['meshes'] if 'haracter' in x['name']][0]
    pr=m['primitives'][0];print(len(m['primitives']),pr)
    P,_=acc(j,b,pr['attributes']['POSITION']);U,_=acc(j,b,pr['attributes']['TEXCOORD_0']);I,_=acc(j,b,pr['indices']);I=I.reshape(-1,3).astype(int)
    print(len(P),len(I));q={};w=np.array([q.setdefault(tuple(np.round(p,4)),len(q)) for p in P]);par=list(range(len(q)))
    def f(x):
        while par[x]!=x:par[x]=par[par[x]];x=par[x]
        return x
    cell=lambda t:tuple(np.floor(np.array([U[t].mean(0)[0]*1024/51.7,U[t].mean(0)[1]*1024/51.8])).astype(int))
    for t in I:
        for k in (1,2):par[f(w[t[k]])]=f(w[t[0]])
    g=defaultdict(list)
    for t in I:g[(f(w[t[0]]),cell(t))].append(t)
    for (c,k),ts in sorted(g.items(),key=lambda x:-P[np.array(x[1])].reshape(-1,3)[:,1].max()):
        v=P[np.array(ts)].reshape(-1,3);print('comp',c,'cell',k,len(ts),v.min(0).round(2),v.max(0).round(2))
