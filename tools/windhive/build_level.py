"""Собирает levels/Level_03_Windhive.tscn: дерево, площадки, потоки, листва, ящики. Места ветвей — BRANCHES в tools/blender/gen_windtree.py.
  python tools/windhive/build_level.py
ВНИМАНИЕ: переписывает уровень целиком. После первой правки уровня руками больше не запускать.
Порядок: blender gen_windtree.py -> импорт -> tools/windhive/bake_tree.gd -> этот скрипт. В конце печатает зазоры прыжков."""
import re,ast,math
import os,sys
if '--force' not in sys.argv: raise SystemExit('Уровень уже правят руками: враги, навигация. Переписать целиком — ключ --force')
R=os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..')).replace('\\','/')+'/'
sys.dont_write_bytecode=True;sys.path.insert(0,R+'tools/blender'); import gen_windtree as GW
AY,PS=GW.ARENA_Y,1.2                                              # высота арены; во столько раз площадки крупнее модели
RL,RS=6.5*PS,3.6*PS
src=open(R+'levels/Level_02_SunkenGardens.tscn',encoding='utf-8').read().replace('\r\n','\n')
gen=open(R+'tools/blender/gen_windtree.py',encoding='utf-8').read()
B=ast.literal_eval(re.search(r'BRANCHES = (\{.*?\n\})',gen,re.S).group(1))
ext=[];ids={}
def res(path,typ='PackedScene'):
    if path not in ids:
        ids[path]='r%d'%(len(ids)+1); ext.append('[ext_resource type="%s" path="%s" id="%s"]'%(typ,path,ids[path]))
    return 'ExtResource("%s")'%ids[path]
def f(x): return ('%.5f'%x).rstrip('0').rstrip('.') if abs(x)>1e-6 else '0'
def basis(yaw,s=1):
    a=math.radians(yaw);c,n=math.cos(a)*s,math.sin(a)*s
    return [c,0,n,0,s,0,-n,0,c]
def T(b,p): return 'Transform3D('+', '.join(f(v) for v in b+list(p))+')'
out=[]
def group(n,parent='.'): out.append('[node name="%s" type="Node3D" parent="%s"]\n'%(n,parent))
def inst(n,parent,path,p,yaw=0,props='',b=None): out.append('[node name="%s" parent="%s" instance=%s]\ntransform = %s\n%s'%(n,parent,res(path),T(b or basis(yaw),p),props+'\n' if props else ''))
def mark(n,parent,p,yaw=0): out.append('[node name="%s" type="Marker3D" parent="%s"]\ntransform = %s\n'%(n,parent,T(basis(yaw),p)))
W='res://levels/components/Windhive/'
# ---- дерево
group('Tree')
for n in ('TreeIsland','WindTree'): inst(n,'Tree',W+'Tree/%s.tscn'%n,(0,0,0))
inst('ShaftDoor','Tree',W+'Tree/ShaftDoor.tscn',(0,0,0))
out.append('[node name="CloudSea" type="MeshInstance3D" parent="Tree"]\nmaterial_override = %s\ncast_shadow = 0\nmesh = %s\n'%(res(W+'windhive_clouds.tres','Material'),res('res://assets/models/environment/windhive/meshes/CloudSea.res','ArrayMesh')))
group('Branches')
for n,(x,y,z,c) in B.items(): inst('Branch_'+n,'Branches',W+'Tree/Branch_%s.tscn'%n,(x,y,z))
# ---- площадки
group('Platforms')
YAW=dict(P1=65,P2=-55,P3=60,P4=113,P5=145,S1=16,S2=60,S3=113)
NAME=dict(P1='Platform1_Village',P2='Platform2_Village',P3='Platform3',P4='Platform4',P5='Platform5_LastWind',S1='Small1_FirstVoid',S2='Small2_MillCrossing',S3='Small3_Side')
for k,y in YAW.items(): inst(NAME[k],'Platforms',W+('NestPlatformL' if k[0]=='P' else 'NestPlatformS')+'.tscn',B[k][:3],b=basis(y,PS))
inst('WindArena','.',W+'WindArena.tscn',(0,AY,0),25)
def bridge(n,a,b):
    d=[b[i]-a[i] for i in range(3)];L=math.sqrt(sum(v*v for v in d));z=[v/L for v in d];h=math.hypot(z[0],z[2])
    x=[z[2]/h,0,-z[0]/h];y=[z[1]*x[2]-z[2]*x[1],z[2]*x[0]-z[0]*x[2],z[0]*x[1]-z[1]*x[0]]
    bb=[x[0],y[0],z[0],x[1],y[1],z[1],x[2],y[2],z[2]]
    inst(n,'Bridges',W+'NestBridge.tscn',[(a[i]+b[i])/2 for i in range(3)],b=bb); print(n,'len %.2f'%L)
def edge(k,to,r):
    a,b=B[k],to;h=math.hypot(b[0]-a[0],b[2]-a[2]);return (a[0]+(b[0]-a[0])/h*r,a[1],a[2]+(b[2]-a[2])/h*r)
group('Bridges')
bridge('Bridge_P3_Mill',edge('P3',B['S2'],RL),edge('S2',B['P3'],RS))
bridge('Bridge_P4_Side',edge('P4',B['S3'],RL-0.05),edge('S3',B['P4'],RS-0.05))
h=math.hypot(B['P5'][0],B['P5'][2]);d=(B['P5'][0]/h,B['P5'][2]/h);EY=GW.EXIT_Y
bridge('Bridge_Shaft_1',(d[0]*3.3,EY+.05,d[1]*3.3),(d[0]*7.4,EY+.05,d[1]*7.4))
bridge('Bridge_Shaft_2',(d[0]*6.3,EY+.02,d[1]*6.3),(d[0]*10.4,EY+.02,d[1]*10.4))
# ---- потоки: имя -> место, height, доп. свойства
group('Whistles')
WH=dict(Wind1_Show=((-6.9,0.0,20.2),8.4,''),Wind2_Try=(B['S1'][:3],13.0,''),
 Wind3_Breath=(B['Whistle3'][:3],13.4,'blow_time = 4.3\npause_time = 1.6'),Wind4_DashIn=(B['Whistle4'][:3],12.4,''),
 Wind5_Chain=(B['Whistle5'][:3],8.5,''),Wind6_Chain=(B['Whistle6'][:3],15.3,''),Wind7_Arena=((-12.1,EY,17.4),round(AY+5.4-EY-.27,1),''),
 Wind_Shaft=((0,0.03,0.4),EY+1.9,'strength = 9.0'))
for n,(p,h,e) in WH.items(): inst(n,'Whistles',W+'StoneWhistle.tscn',p,0,'height = %s%s'%(h,'\n'+e if e else ''))
# ---- домики, ящики, сундуки, алтари
def at(k,dx,dz,dy=0.0): q=PS if k[0]=='P' or k in ('S1','S2','S3') else 1; return (B[k][0]+dx*q,B[k][1]+dy,B[k][2]+dz*q)
MM=[]
def mm(name,mesh,items,extra,mat=True):
    buf=[]
    for (x,y,z),yaw,sc,tilt in items:
        a=math.radians(yaw);c,n=math.cos(a)*sc,math.sin(a)*sc;ct,st=math.cos(tilt),math.sin(tilt)
        buf+=[c,n*st,n*ct,x,0,sc*ct,-sc*st,y,-n,c*st,c*ct,z]
    MM.append('[sub_resource type="MultiMesh" id="MM_%s"]\ntransform_format = 1\ninstance_count = %d\nmesh = %s\nbuffer = PackedFloat32Array(%s)\n'%(name,len(items),res(mesh,'ArrayMesh'),', '.join(f(v) for v in buf)))
    out.append('[node name="%s" type="MultiMeshInstance3D" parent="Foliage"]\n%s%smultimesh = SubResource("MM_%s")\n'%(name,'material_override = %s\n'%res(W+'windhive_palette.tres','Material') if mat else '',extra,name))
group('Foliage')
import random
rnd=random.Random(77);caps=[]
def clear(p,sc):   # листва не встаёт между камерой и героем: ни у площадок, ни у потоков
    lo,hi=p[1]-2.0*sc,p[1]+1.6*sc
    for k,(x,y,z,c) in B.items():
        if math.hypot(p[0]-x,p[2]-z)<(RL if k[0]=='P' else RS)+7+1.8*sc and hi>y-0.5 and lo<y+6.5: return False
    for (x,y,z),h,_ in WH.values():
        if h<40 and math.hypot(p[0]-x,p[2]-z)<3.5+2*sc and hi>y and lo<y+h+3: return False
    return True
def cap(p,sc):
    if clear(p,sc): caps.append((p,rnd.uniform(0,360),sc,0))
    else: cap.no+=1
cap.no=0
for b in GW.BOUGHS:
    for i,e in enumerate(GW.bough_ends(b)):
        cap(e,rnd.uniform(1.6,1.95) if i==0 else rnd.uniform(1.2,1.5))
for i in range(22):                                              # под ареной
    a=math.tau*i/22;near=-1.45<((a+math.pi)%math.tau-math.pi)<0.1
    cap((math.sin(a)*(11.2 if near else 12.4),AY-(1.4 if near else 1.7)+rnd.uniform(-.25,.25),math.cos(a)*(11.2 if near else 12.4)),rnd.uniform(0.85,0.95) if near else rnd.uniform(1.1,1.3))
for k in range(36):                                              # редкие кисти прямо на стволе
    a,y=rnd.uniform(0,math.tau),rnd.uniform(9,AY-6); cap((math.sin(a)*5.9,y,math.cos(a)*5.9),rnd.uniform(0.5,0.75))
print('листва',len(caps),'отброшено',cap.no)
rnd.shuffle(caps)
for i,n in enumerate(('FoliageRed','FoliageOrange','FoliageGold')):
    mm(n,'res://assets/models/environment/windhive/meshes/%s.res'%n,caps[len(caps)*i//3:len(caps)*(i+1)//3],'')
busy=[(0,0,9.1),(-6.9,20.2,2.6),(15.6,18.0,1.2),(11.5,22.5,1.0),(12.6,21.6,1.0),(-12.0,21.5,1.0)]+[(0.3*k,6+k,1.5) for k in range(0,6)]
def spots(n,r0,sc,sep=0.0,clump=0):
    got=[];centers=[]
    while len(got)<n:
        if clump and len(centers)<clump or not clump:
            a,q=rnd.uniform(0,math.tau),20.6*math.sqrt(rnd.random());x,z=2+math.sin(a)*q,9+math.cos(a)*q
            if clump: centers.append((x,z))
        else:
            cx,cz=rnd.choice(centers);x,z=cx+rnd.gauss(0,1.5),cz+rnd.gauss(0,1.5)
        if math.hypot(x-2,z-9)>20.7 or any(math.hypot(x-bx,z-bz)<br+r0 for bx,bz,br in busy) or any(math.hypot(x-g[0][0],z-g[0][2])<sep for g in got): continue
        got.append(((x,0.0,z),rnd.uniform(0,360),rnd.uniform(*sc),0))
    return got
SG='res://assets/models/environment/sunken_gardens/meshes/%s.res'
low='cast_shadow = 0\ngi_mode = 0\nvisibility_range_end = %.1f\nvisibility_range_end_margin = 6.0\n'
mm('Grass_A',SG%'Grass_A',spots(380,0.2,(0.8,1.3),0,26),low%48,False); mm('Grass_B',SG%'Grass_B',spots(250,0.2,(0.8,1.3),0,22),low%48,False)
mm('BigLeaf_A',SG%'BigLeaf_A',spots(16,0.8,(0.8,1.2),2.0),low%80,False); mm('BigLeaf_B',SG%'BigLeaf_B',spots(12,0.8,(0.8,1.2),2.0),low%80,False)
mm('Flowers_Pink',SG%'Flowers_Pink',spots(34,0.3,(0.8,1.2),0,8),low%60,False); mm('Flowers_White',SG%'Flowers_White',spots(30,0.3,(0.8,1.2),0,7),low%60,False)
leaves=[((x,0.02,z),y,q,rnd.uniform(-.25,.25)) for (x,_,z),y,q,_ in spots(150,0,(0.7,1.5),0,20)]
for k in ('P1','P2','P3','P4','P5','S1','S2','S3'):
    for _ in range(9 if k[0]=='P' else 4):
        a,q=rnd.uniform(0,math.tau),rnd.uniform(0.3,0.85)*(6.2 if k[0]=='P' else 3.3)*PS; leaves.append(((B[k][0]+math.sin(a)*q,B[k][1]+0.06,B[k][2]+math.cos(a)*q),rnd.uniform(0,360),rnd.uniform(.7,1.3),rnd.uniform(-.15,.15)))
mm('FallenLeaves','res://assets/models/environment/windhive/meshes/FallenLeaf.res',leaves,low%50)
group('Houses')
inst('House1','Houses',W+'NestHouse.tscn',at('P1',-3.0,-2.4),40); inst('House2','Houses',W+'NestHouse.tscn',at('P2',3.2,-2.2),-40); inst('House3','Houses',W+'NestHouse.tscn',at('P3',-1.2,-4.0),15)
group('Crates')
C=[('P1',-4.6,1.4,10),('P1',-3.9,2.7,40),('P1',1.0,-4.9,0),('P2',4.9,1.0,20),('P2',4.4,2.3,-15),('P2',0.2,-5.0,30),('P3',-5.0,1.0,15),('P3',-4.6,2.2,50),
 ('P4',3.0,-4.0,5),('P4',1.7,-4.6,35),('P4',4.4,2.6,-10),('S3',1.6,-1.4,20),('S3',2.0,0.1,-20),('P5',-4.2,-2.4,10),('P5',-4.8,-1.0,45),('S2',-0.8,2.4,20)]
for i,(k,x,z,y) in enumerate(C): inst('Crate%d'%(i+1),'Crates','res://entities/interactive/WoodenCrate/WoodenCrate.tscn',at(k,x,z,0.05),y)
for i,(x,z) in enumerate([(11.5,22.5),(12.6,21.6),(-12.0,21.5)]): inst('CrateGround%d'%(i+1),'Crates','res://entities/interactive/WoodenCrate/WoodenCrate.tscn',(x,0.05,z),i*25)
loot=res('res://entities/interactive/Chest_1/chest_loot_entry.gd','Script')
sub=['[sub_resource type="Resource" id="Loot%d"]\nscript = %s\n'%(i,loot)+('item_index = 1\n' if i>5 else '') for i in range(7)]
arr='loot_entries = Array[%s]([%s])'%(loot,', '.join('SubResource("Loot%d")'%i for i in range(7)))
group('Chests'); CH='res://entities/interactive/Chest_1/Chest_1.tscn'
out.append('[node name="ShaftGlow" type="OmniLight3D" parent="Tree"]\ntransform = %s\nlight_color = Color(1, 0.72, 0.4, 1)\nlight_energy = 2.5\nomni_range = 6.0\n'%T(basis(0),(0,GW.SHELF_Y+2.1,-0.9)))
for n,p,y in (('SideChest',at('S3',0.6,1.4),-30),('SecretChest',B['Secret'][:3],60),('ShaftChest',(0,GW.SHELF_Y,-2.45),0)):
    inst(n,'Chests',CH,p,y,'persistent_id = &"level_03_%s"\n%s'%(re.sub('Chest','_chest',n).lower(),arr))
group('MemoryNodes'); MN='res://entities/interactive/MemoryNode/MemoryNode.tscn'
inst('Halfway','MemoryNodes',MN,at('P3',3.4,-3.0),0,'checkpoint_id = &"level_03_halfway"'); inst('BeforeArena','MemoryNodes',MN,at('P5',3.0,2.4),0,'checkpoint_id = &"level_03_before_arena"')
mark('PlayerStart','.',(15.6,0.3,18.0),215)
# ---- места для будущего
group('Places')
def arena(a,r,y=0): a=math.radians(a+25); return (math.sin(a)*r,AY+y,math.cos(a)*r)
for n,p in (('VabitaLesson_Glide',(7.5,0,20.5)),('Enemy_P1_Guard',at('P1',2,1)),('Enemy_P2_GuardA',at('P2',-1,-2)),('Enemy_P2_GuardB',at('P2',0,2.5)),('Enemy_P3_Blower',at('P3',1,2)),
 ('Mill_Yarn',at('S2',0,0)),('Enemy_P4_GuardA',at('P4',-2,0)),('Enemy_P4_GuardB',at('P4',1,2)),('Enemy_Branch_ConeRoller',at('Step5',0,0)),('Queen_Preview',arena(-20,12)),
 ('Boss_Queen',arena(180,5)),('Boss_PlayerEntry',arena(-60,10.5)),('LevelExit',arena(180,7.5))): mark(n,'Places',p)
q=arena(180,5)
out.append('[node name="QueenBoss" parent="." node_paths=PackedStringArray("arena") instance=%s]\ntransform = %s\narena = NodePath("../WindArena")\n'%(res('res://entities/enemies/windhive/queen_boss.tscn'),T(basis(25),q)))
# ---- системные узлы из Level_02
def node(name,parent='.'):
    m=re.search(r'\[node name="%s"[^\n]*parent="%s"[^\n]*\]\n.*?(?=\n\[node|\Z)'%(re.escape(name),re.escape(parent)),src,re.S); return m.group(0).rstrip()+'\n'
sysn=[node(n) for n in ('DebugOverlay','PlayerHUD','OcclusionManager')]
sysn.append('[node name="OcclusionCut" type="Node" parent="."]\nscript = %s\n'%res(W+'occlusion_cut.gd','Script'))
env=node('EnvironmentSystem'); sysn.append(re.sub(r'\n.*',' ',env,flags=re.S).rstrip()+'''
time_of_day = 8.4
is_playing = false
sun_color = SubResource("EveSun")
sun_energy = SubResource("EveEnergy")
sky_top_color = SubResource("EveTop")
sky_horizon_color = SubResource("EveHorizon")
sky_bottom_color = SubResource("EveBottom")
cloud_light_color = SubResource("EveCloudLight")
cloud_shadow_color = SubResource("EveCloudShadow")
''')
sysn.append(node('WorldEnvironment','EnvironmentSystem'))
sysn.append(node('Camera3D')); sysn.append(node('PhantomCameraHost','Camera3D')); sysn.append(node('PhantomCamera3D')); sysn+= [node('CameraShaker','PhantomCamera3D'),node('CameraInput','PhantomCamera3D')]
body='\n'.join(sysn)
body=re.sub(r' unique_id=\d+','',body)
assert 'collision_mask = 200' in body; body=body.replace('collision_mask = 200','collision_mask = 136')   # ветви камеру не толкают, их прячет OcclusionCut
def one(i,c): return '[sub_resource type="Gradient" id="%s"]\noffsets = PackedFloat32Array(0, 1)\ncolors = PackedColorArray(%s, 1, %s, 1)\n'%(i,c,c)
for i,c in (('EveSun','1, 0.90, 0.78'),('EveTop','0.43, 0.37, 0.68'),('EveHorizon','0.97, 0.70, 0.52'),('EveBottom','0.80, 0.54, 0.54'),('EveCloudLight','1, 0.86, 0.74'),('EveCloudShadow','0.76, 0.56, 0.64')): sub.append(one(i,c))
sub.append('[sub_resource type="Curve" id="EveEnergy"]\n_limits = [0.0, 2.0, 0.0, 1.0]\n_data = [Vector2(0, 0.78), 0.0, 0.0, 0, 0, Vector2(1, 0.78), 0.0, 0.0, 0, 0]\npoint_count = 2\n')
for i in ('ShaderMaterial_86enh','Sky_w3bij','Environment_iobgm','Resource_wnpoo','Resource_amyr0'):
    t=re.search(r'\[sub_resource type="\w+" id="%s"\]\n.*?(?=\n\[)'%i,src,re.S).group(0).rstrip()+'\n'
    if i.startswith('Shader'):
        for k,c in (('top','0.43, 0.37, 0.68'),('horizon','0.97, 0.70, 0.52'),('bottom','0.80, 0.54, 0.54')): t=re.sub(r'(sky_%s_color = Color\().*?\)'%k,r'\g<1>%s, 1)'%c,t)
    if i.startswith('Env'):
        for a,b in (('ambient_light_color = Color(0.45, 0.85, 0.8, 1)','ambient_light_color = Color(0.62, 0.55, 0.78, 1)\nambient_light_energy = 0.75'),('fog_light_color = Color(0.62, 0.88, 0.82, 1)','fog_light_color = Color(0.88, 0.66, 0.60, 1)'),('volumetric_fog_albedo = Color(0.8, 0.95, 0.86, 1)','volumetric_fog_albedo = Color(1, 0.9, 0.76, 1)'),('fog_depth_begin = 70.0','fog_depth_begin = 90.0'),('ambient_light_source = 3','ambient_light_source = 2'),('sdfgi_enabled = true\nsdfgi_use_occlusion = true\n',''),('ssil_intensity = 2.0','ssil_intensity = 1.0'),('fog_density = 0.75','fog_density = 0.6'),('volumetric_fog_density = 0.004','volumetric_fog_density = 0.0015')):
            assert a in t,a; t=t.replace(a,b)
    sub.append(t)
alltext=''.join(sub)+body
used=set(re.findall(r'ExtResource\("([^"]+)"\)',alltext))-set(ids.values())
for i in sorted(used):
    ext.append(re.search(r'\[ext_resource [^\n]*id="%s"\]'%re.escape(i),src).group(0))
pl=res('res://entities/player/player.tscn'); sc=res('res://levels/level_03_windhive.gd','Script')
root='''[node name="Level03_Windhive" type="Node3D" node_paths=PackedStringArray("shaft_door", "player_start", "phantom_camera", "hud")]
script = %s
shaft_door = NodePath("Tree/ShaftDoor")
player_scene = %s
player_start = NodePath("PlayerStart")
phantom_camera = NodePath("PhantomCamera3D")
hud = NodePath("PlayerHUD")
'''%(sc,pl)
open(R+'levels/Level_03_Windhive.tscn','w',encoding='utf-8',newline='\n').write('[gd_scene format=3]\n\n'+'\n'.join(ext)+'\n\n'+'\n'.join(sub+MM)+'\n'+root+'\n'+'\n'.join(out)+'\n'+body+'\n[editable path="EnvironmentSystem"]\n')
# ---- расчёт переходов: зазор от края до края и перепад
rad=lambda k:B[k][3] or (RL if k[0]=='P' else RS)
print('--- прыжки');
for a,b in (('P1','Step1'),('Step1','S1'),('P2','Step2'),('Step2','Step3'),('Step3','Whistle3'),('S2','Step4'),('Step4','Step5'),('Step5','Whistle4'),('P4','Step6'),('Step6','Whistle5'),('P3','Secret')):
    g=math.hypot(B[a][0]-B[b][0],B[a][2]-B[b][2])-rad(a)-rad(b); print('%s->%s gap %.1f up %+.1f'%(a,b,g,B[b][1]-B[a][1]))
print('--- потоки: от оси потока до края, запас высоты')
def g2(p,k): return math.hypot(p[0]-B[k][0],p[2]-B[k][2])-rad(k)
for w,k in (('Wind1_Show','P1'),('Wind2_Try','P2'),('Wind3_Breath','P3'),('Wind4_DashIn','P4'),('Wind6_Chain','P5')): print(w,k,'gap %.1f drop %.1f'%(g2(WH[w][0],k),WH[w][0][1]+.27+WH[w][1]-B[k][1]))
p5=WH['Wind5_Chain'][0];p6=WH['Wind6_Chain'][0];print('Wind5->Wind6 %.1f drop %.1f'%(math.hypot(p5[0]-p6[0],p5[2]-p6[2])-1.5,p5[1]+.27+WH['Wind5_Chain'][1]-p6[1]))
p7=WH['Wind7_Arena'][0];print('Wind7->Arena %.1f drop %.1f'%(math.hypot(p7[0],p7[2])-13.1,p7[1]+.27+WH['Wind7_Arena'][1]-AY))
