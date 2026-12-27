# blender -b -P render.py -- <папка с glb> <папка вывода> <палитра>
import bpy,sys,os,math
D,OUT,PAL=sys.argv[-3:]
COL,ROW=7,8
def hem(kind,u):
    if kind=='round': return 1-.22*u*u
    if kind=='tails': return .74+.26*math.sin(min(abs(u)/.67,1)*math.pi/2) if abs(u)<=.67 else 1-.10*(abs(u)-.67)/.33
    if kind=='ragged': return [.92,.8,1,.84,.97,.8,.9][round((u+1)*3)]
    return 1
SETS={'now':('character.glb',None),
 'A':('hero_A.glb',dict(kind='round',L=.76,W=.37,main='0E738F',trim='55DBDE',inner='0A4F6C')),
 'B':('hero_B.glb',dict(kind='tails',L=.80,W=.38,main='C23A2C',trim='F2AD28',inner='6D1D1C')),
 'C':('hero_C.glb',dict(kind='ragged',L=.60,W=.38,main='F2AD28',trim='FFF1CA',inner='AA7219'))}
def lin(h): return tuple(((int(h[i:i+2],16)/255+.055)/1.055)**2.4 if int(h[i:i+2],16)>10 else int(h[i:i+2],16)/255/12.92 for i in (0,2,4))+(1,)
def toon(name,color=None):
    m=bpy.data.materials.new(name);m.use_nodes=True;n=m.node_tree.nodes;l=m.node_tree.links;n.clear()
    out=n.new('ShaderNodeOutputMaterial');em=n.new('ShaderNodeEmission');mix=n.new('ShaderNodeMix');mix.data_type='RGBA';mix.blend_type='MULTIPLY';mix.inputs['Factor'].default_value=1
    d=n.new('ShaderNodeBsdfDiffuse');s=n.new('ShaderNodeShaderToRGB');r=n.new('ShaderNodeValToRGB');r.color_ramp.interpolation='CONSTANT'
    e=r.color_ramp.elements;e[0].color=(.42,.40,.58,1);e[1].position=.22;e[1].color=(.78,.75,.86,1);x=e.new(.5);x.color=(1,1,1,1)
    l.new(d.outputs[0],s.inputs[0]);l.new(s.outputs[0],r.inputs[0]);l.new(r.outputs[0],mix.inputs[7]);l.new(mix.outputs[2],em.inputs[0])
    if color: mix.inputs[6].default_value=color
    else:
        t=n.new('ShaderNodeTexImage');t.image=bpy.data.images.load(PAL,check_existing=True);t.interpolation='Closest';l.new(t.outputs[0],mix.inputs[6])
    l.new(em.outputs[0],out.inputs[0]);return m
SC={'A':(4,6),'B':(5,8),'C':(4,9)}
def uvk(me,p):
    u=me.uv_layers[0].data[p.loop_start].uv;return (int(u.x*1024/51.7),int((1-u.y)*1024/51.8))
def outline():
    m=bpy.data.materials.new('ol');m.use_nodes=True;m.use_backface_culling=True;n=m.node_tree.nodes;n.clear();o=n.new('ShaderNodeOutputMaterial');e=n.new('ShaderNodeEmission');m.node_tree.links.new(e.outputs[0],o.inputs[0]);return m
def add_outline(o,t=.016):
    o.data.materials.append(outline());s=o.modifiers.new('ol','SOLIDIFY');s.thickness=t;s.offset=1;s.use_flip_normals=True;s.material_offset=len(o.data.materials)-1;s.use_rim=False
from mathutils import Vector
def cape(c,mw,bvh):
    vs=[];fs=[];mi=[];sub=3;NC=(COL-1)*sub+1;NR=(ROW-1)*2+1
    def H(u):
        k=(u+1)*3;a=min(int(k),5);f=k-a;ha=hem(c['kind'],a/3-1);hb=hem(c['kind'],(a+1)/3-1);return ha+(hb-ha)*f
    for side in (0,1):
        for r in range(NR):
            v=r/(NR-1)
            for i in range(NC):
                u=i/(NC-1)*2-1;h=H(u)
                x=(.25+(c['W']-.25)*v**.8)*u*(1+.0*v);z=1.075-.03*u*u-(c['L']-.03)*h*v
                q=v**1.25;y=(.195-.15*u*u)*(1-q)+(.37-.10*u*u)*q+.028*v*math.cos(u*math.pi*2.5+.6)
                p=mw@Vector((x+.02*v,y,z))
                # не глубже поверхности туники: луч сзади по мешу без платка и рук
                hit=bvh.ray_cast(Vector((p.x,2,p.z)),Vector((0,-1,0)))
                if hit[0] and z>.4: p.y=max(p.y,hit[0].y+.05)
                if r==0 and side==0 and i%3==0: print('PIN',[round(q_,3) for q_ in p])
                p.y-=side*.018;vs.append(p)
    n=NR*NC
    for r in range(NR-1):
        for i in range(NC-1):
            a=r*NC+i;t=(r>=NR-2 or i==0 or i==NC-2) and c['kind']!='ragged' or r>=NR-2
            fs.append((a,a+1,a+NC+1,a+NC));mi.append(1 if t else 0);fs.append((n+a,n+a+NC,n+a+NC+1,n+a+1));mi.append(2)
    ring=[i for i in range(NC)]+[r*NC+NC-1 for r in range(1,NR)]+[(NR-1)*NC+i for i in range(NC-2,-1,-1)]+[r*NC for r in range(NR-2,0,-1)]
    for k in range(len(ring)):
        a,b=ring[k],ring[(k+1)%len(ring)];fs.append((a,n+a,n+b,b));mi.append(1)
    me=bpy.data.meshes.new('cape');me.from_pydata(vs,[],fs);o=bpy.data.objects.new('cape',me);bpy.context.collection.objects.link(o)
    for h in ('main','trim','inner'): me.materials.append(toon('c'+h,lin(c[h])))
    for p,m in zip(me.polygons,mi):p.material_index=m;p.use_smooth=True
    import bmesh;bm=bmesh.new();bm.from_mesh(me);bmesh.ops.recalc_face_normals(bm,faces=bm.faces);bm.to_mesh(me)
    add_outline(o);return o
for key,(glb,cp) in SETS.items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(D,glb))
    if 'Icosphere' in bpy.data.objects: bpy.data.objects.remove(bpy.data.objects['Icosphere'])
    o=bpy.data.objects['Character_mesh'];arm=bpy.data.objects['root'];arm.hide_render=True
    for t in arm.animation_data.nla_tracks:t.mute=True
    a=bpy.data.actions['Boy_idle'];arm.animation_data.action=a;arm.animation_data.action_slot=a.slots[0];sc=bpy.context.scene;sc.frame_set(0)
    pose_copy=[type('V',(),{'co':v.co.copy()}) for v in o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh().vertices]
    o.data.materials.clear();o.data.materials.append(toon('hero'))
    # склеить швы для ровной обводки
    w=o.modifiers.new('w','WELD');w.merge_threshold=.0005;add_outline(o)
    if cp:
        from mathutils.bvhtree import BVHTree
        posed=pose_copy;fs=[]
        rest=o.data
        for pl in rest.polygons:
            cc=[rest.vertices[v].co for v in pl.vertices];x=max(abs(k.x) for k in cc)
            q=uvk(rest,pl)
            if x<.36: fs.append(tuple(pl.vertices))
        bvh=BVHTree.FromPolygons([o.matrix_world@v.co for v in posed],fs)
        b=arm.pose.bones['spine_02.x'];cape(cp,arm.matrix_world@b.matrix@b.bone.matrix_local.inverted()@arm.matrix_world.inverted(),bvh)
    sc.render.engine='BLENDER_EEVEE_NEXT';sc.render.film_transparent=True;sc.view_settings.view_transform='Standard';sc.render.resolution_x=640;sc.render.resolution_y=960;sc.eevee.taa_render_samples=32
    sd=bpy.data.lights.new('s','SUN');sd.energy=3.0;sd.use_shadow=True;so=bpy.data.objects.new('s',sd);sc.collection.objects.link(so)
    cd=bpy.data.cameras.new('c');cd.type='ORTHO';cd.ortho_scale=2.3;co=bpy.data.objects.new('c',cd);sc.collection.objects.link(co);sc.camera=co
    from mathutils import Vector
    for view,az in (('front',-90+35),('back',90+35)):
        r=math.radians(az);d=Vector((math.cos(r),math.sin(r),.30));co.location=Vector((0,.05,.97))+d*5;co.rotation_euler=(-d).to_track_quat('-Z','Y').to_euler()
        ld=Vector((math.cos(r-.6),math.sin(r-.6),.9));so.rotation_euler=(-ld).to_track_quat('-Z','Y').to_euler()
        sc.render.filepath=os.path.join(OUT,f'{key}_{view}.png');bpy.ops.render.render(write_still=True)
