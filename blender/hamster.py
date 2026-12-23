# 仓鼠和滚轮。全部由脚本生成，Blender 5 可用。
# 渲染一帧：WC="#eef4ff" ONLY=2 PH=0.25 blender -b --factory-startup -P hamster.py -- toy out.png 400 400 24
#   PH     动作进度 0 到 1；应用里跑步用 24 帧、睡觉 12 帧
#   POSE   run 或 sleep；WC 滚轮颜色；ONLY=2 仓鼠加滚轮，ONLY=1 只有仓鼠（菜单栏图标，另加 HR=-.35）
#   CHECK  =1 不渲染，只检查有没有穿模
import bpy, math, random, sys
from mathutils import Vector
mode,out,W,H,N=sys.argv[sys.argv.index("--")+1:][:5];W,H,N=int(W),int(H),int(N)
random.seed(11);bpy.ops.wm.read_factory_settings(use_empty=True);S=bpy.context.scene;D=bpy.data;C=S.collection
def lin(h):
    f=lambda c:c/12.92 if c<=.04045 else ((c+.055)/1.055)**2.4
    return [f(int(h[i:i+2],16)/255) for i in(1,3,5)]+[1]
mats={}
def mat(c,rough=.42,sss=.12,coat=.25,fabric=0,emit=0,metal=0,wood=0):
    k=(c,rough,sss,coat,fabric,emit,metal,wood)
    if k in mats:return mats[k]
    m=D.materials.new("m");m.use_nodes=True;nt=m.node_tree;b=next(n for n in nt.nodes if n.type=='BSDF_PRINCIPLED')
    def s(n,v):
        if n in b.inputs:b.inputs[n].default_value=v
    s("Base Color",lin(c));s("Roughness",rough);s("Subsurface Weight",sss);s("Subsurface Radius",(.25,.12,.08));s("Subsurface Scale",.12);s("Coat Weight",coat);s("Coat Roughness",.18);s("Metallic",metal)
    if emit:s("Emission Color",lin(c));s("Emission Strength",emit)
    if fabric or wood or sss:
        tc=nt.nodes.new("ShaderNodeTexCoord");no=nt.nodes.new("ShaderNodeTexNoise");bu=nt.nodes.new("ShaderNodeBump")
        no.inputs["Scale"].default_value=170 if fabric else 9 if not wood else 5;no.inputs["Detail"].default_value=4;bu.inputs["Strength"].default_value=.35 if fabric else .035;bu.inputs["Distance"].default_value=.02
        nt.links.new(tc.outputs["Object"],no.inputs["Vector"]);nt.links.new(no.outputs[0],bu.inputs["Height"]);nt.links.new(bu.outputs["Normal"],b.inputs["Normal"])
    if fabric:s("Sheen Weight",.45);s("Sheen Roughness",.4)
    mats[k]=m;return m
def finish(o,smooth=True):
    if smooth:
        for p in o.data.polygons:p.use_smooth=True
    return o
def mesh_from(fn,name):
    fn();o=bpy.context.object;finish(o);me=o.data;me.name=name;D.objects.remove(o);return me
def bake(o):
    dg=bpy.context.evaluated_depsgraph_get();me=D.meshes.new_from_object(o.evaluated_get(dg));D.objects.remove(o);return me
def rbox(w,d,h,r,seg=5,puff=0):
    bpy.ops.mesh.primitive_cube_add(size=1);o=bpy.context.object;o.scale=(w,d,h);bpy.ops.object.transform_apply(scale=True)
    b=o.modifiers.new("b","BEVEL");b.width=r;b.segments=seg
    if puff:
        s=o.modifiers.new("s","SUBSURF");s.levels=1;s.render_levels=1
    finish(o);bpy.context.view_layer.update();return bake(o)
def sph(r,sx=1,sy=1,sz=1,seg=40):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r,segments=seg,ring_count=seg//2);o=bpy.context.object;o.scale=(sx,sy,sz);bpy.ops.object.transform_apply(scale=True);finish(o);me=o.data;D.objects.remove(o);return me
def cyl(r,h):
    bpy.ops.mesh.primitive_cylinder_add(radius=r,depth=h,vertices=32);o=bpy.context.object;b=o.modifiers.new("b","BEVEL");b.width=r*.4;b.segments=4;finish(o);bpy.context.view_layer.update();return bake(o)
def lathe(p,seg=64):
    v=[];f=[]
    for i in range(seg):
        a=i/seg*math.tau
        for r,z in p:v.append((r*math.cos(a),r*math.sin(a),z))
    n=len(p)
    for i in range(seg):
        for j in range(n-1):f.append((i*n+j,((i+1)%seg)*n+j,((i+1)%seg)*n+j+1,i*n+j+1))
    me=D.meshes.new("lathe");me.from_pydata(v,[],f);me.update()
    for q in me.polygons:q.use_smooth=True
    return me
def tube(pts,r):
    cu=D.curves.new("c","CURVE");cu.dimensions='3D';cu.bevel_depth=r;cu.bevel_resolution=6;cu.use_fill_caps=True;sp=cu.splines.new('NURBS');sp.points.add(len(pts)-1);sp.use_endpoint_u=True;sp.order_u=3
    for q,p in zip(sp.points,pts):q.co=(*p,1)
    return cu
def capsule(r,h):
    p=[(r*math.sin(a),-h/2-r*math.cos(a)) for a in[i/10*math.pi/2 for i in range(11)]]+[(r*math.cos(a),h/2+r*math.sin(a)) for a in[i/10*math.pi/2 for i in range(11)]]
    return lathe([(max(x,.0005),z) for x,z in p],36)
def add(me,m,loc=(0,0,0),rot=(0,0,0),par=None,sc=1):
    if m.name not in [x.name for x in me.materials if x]:
        me=me.copy() if me.materials else me;me.materials.clear();me.materials.append(m)
    o=D.objects.new("o",me);o.location=loc;o.rotation_euler=rot;o.scale=(sc,)*3 if not isinstance(sc,tuple) else sc;C.objects.link(o)
    if par:o.parent=par
    return o
reg={}
def part(key,me,m,*a,**k): # one mesh copy per (shape, colour)
    kk=(key,m.name)
    if kk not in reg:
        c=me.copy();c.materials.clear();c.materials.append(m);reg[kk]=c
    o=D.objects.new("o",reg[kk]);o.location=a[0];o.rotation_euler=a[1] if len(a)>1 else(0,0,0);C.objects.link(o);o.parent=k.get("par");s=k.get("sc",1);o.scale=(s,s,s) if not isinstance(s,tuple) else s;return o
def empty(loc=(0,0,0),rz=0,par=None):
    o=D.objects.new("e",None);o.location=loc;o.rotation_euler=(0,0,rz);C.objects.link(o);o.parent=par;return o
def sector(R0,R1,a,z0,z1,bev=.1,seg=90):
    v=[];n=seg+1
    for z in(z0,z1):
        for R in(R0,R1):
            for i in range(n):t=-a+2*a*i/seg;v.append((R*math.sin(t),R*math.cos(t),z))
    f=[];i0,i1,j0,j1=0,n,2*n,3*n
    for i in range(seg):f+=[(i0+i,i0+i+1,i1+i+1,i1+i),(j0+i,j1+i,j1+i+1,j0+i+1),(i0+i,j0+i,j0+i+1,i0+i+1),(i1+i,i1+i+1,j1+i+1,j1+i)]
    f+=[(i0,i1,j1,j0),(i0+seg,j0+seg,j1+seg,i1+seg)]
    me=D.meshes.new("sec");me.from_pydata(v,[],f);me.update();o=D.objects.new("s",me);C.objects.link(o)
    if bev:
        b=o.modifiers.new("b","BEVEL");b.width=bev;b.segments=5;b.limit_method='ANGLE';b.angle_limit=.9
        for p in me.polygons:p.use_smooth=True
    return o
def area(loc,target,size,power,color="#ffffff"):
    l=D.lights.new("a","AREA");l.energy=power;l.size=size;l.color=lin(color)[:3];o=D.objects.new("a",l);o.location=loc;o.rotation_euler=(Vector(target)-Vector(loc)).to_track_quat('-Z','Y').to_euler();C.objects.link(o);return o
def world(c,s):
    w=D.worlds.new("w");S.world=w;w.use_nodes=True;b=next(n for n in w.node_tree.nodes if n.type=='BACKGROUND');b.inputs[0].default_value=lin(c);b.inputs[1].default_value=s
def camera(loc,target,lens,focus=None,f=2.8):
    c=D.cameras.new("c");c.lens=lens;o=D.objects.new("c",c);o.location=loc;o.rotation_euler=(Vector(target)-Vector(loc)).to_track_quat('-Z','Y').to_euler();C.objects.link(o);S.camera=o
    if focus is not None:c.dof.use_dof=True;c.dof.focus_distance=(Vector(focus)-Vector(loc)).length;c.dof.aperture_fstop=f
# ==== 小玩具机：正面是 y=0，1 单位 = 100pt，面板 4.0 x 7.2 ====
import os
CPU=float(os.environ.get("CPU",".17"));MEM=float(os.environ.get("MEM",".24"));DISK=float(os.environ.get("DISK",".33"));POSE=os.environ.get("POSE","run");PH=float(os.environ.get("PH","0"))
OFF=[int(x) for x in os.environ.get("OFF","9").split(",") if x!=""]
BLUE,DEEP,CREAM,ORANGE,YEL='#38a5ee','#1767ad','#fff8e8','#ff5a1f','#ffc21a'
WX,WZ,WR=-.5,2.02,1.14
def shape(splines,ext,bev,m,y0,name="p"): # 平面轮廓（带孔）挤出并倒角；正面落在 y=y0
    cu=D.curves.new(name,"CURVE");cu.dimensions='2D';cu.fill_mode='BOTH';cu.extrude=ext;cu.bevel_depth=bev;cu.bevel_resolution=6
    for pts in splines:
        sp=cu.splines.new('POLY');sp.points.add(len(pts)-1);sp.use_cyclic_u=True
        for q,p in zip(sp.points,pts):q.co=(p[0],p[1],0,1)
    cu.materials.append(m);o=D.objects.new(name,cu);o.rotation_euler=(math.pi/2,0,0);o.location=(0,y0+ext+bev,0);C.objects.link(o);return o
def rr(cx,cz,w,h,r,n=14):
    p=[]
    for sx,sz,a0 in((1,1,0),(-1,1,90),(-1,-1,180),(1,-1,270)):
        for i in range(n+1):
            a=math.radians(a0+90*i/n);p.append((cx+sx*(w/2-r)+r*math.cos(a),cz+sz*(h/2-r)+r*math.sin(a)))
    return p
def circ(cx,cz,r,n=128):return [(cx+r*math.cos(i/n*math.tau),cz+r*math.sin(i/n*math.tau)) for i in range(n)]
body=mat(BLUE,.36,.05,.35);deep=mat(DEEP,.5,.05,.1);cream=mat(CREAM,.45,.15,.2);orange=mat(ORANGE,.3,.08,.5);yel=mat(YEL,.32,.1,.4)
TX=(1.2,1.65);TZ0,TZ1=1.18,3.12
KX=[-1.5+.75*i for i in range(5)];KZ=(.12,-.42)
shape([rr(0,0,3.88,7.08,.36),circ(WX,WZ,WR+.02),rr(1.425,2.15,.92,2.14,.26),rr(0,-.15,3.72,1.16,.2),rr(0,-.98,3.0,.1,.045)],.2,.06,body,0)
shape([rr(0,0,3.8,7.0,.34),circ(WX,WZ,WR+.06)],.05,.02,deep,.62)                       # 机身背板
# 圆窗：奶油色内胆 + 一圈灯泡
cup=lathe([(.001,1.05),(1.0,1.05),(WR+.02,.85),(WR+.07,.1)],128);o=add(cup,mat('#ffe9b0',.6,.1,0,emit=.28),(WX,0,WZ),(-math.pi/2,0,0))
rim=lathe([(WR+.03,.12),(WR+.03,-.06),(WR+.07,-.11),(WR+.21,-.11),(WR+.25,-.06),(WR+.25,.05)],128);add(rim,cream,(WX,0,WZ),(-math.pi/2,0,0))
NB=30;bulb=sph(.052,seg=20)
for i in range(NB):
    a=math.pi/2-i/NB*math.tau;on=i<round(CPU*NB)
    add(bulb,mat('#ff7a00',.3,0,.5,emit=.9) if on else mat('#e9d6b4',.35,.2,.4),(WX+(WR+.14)*math.cos(a),-.115,WZ+(WR+.14)*math.sin(a)))
# 滚轮
stand=empty((WX,.42,WZ),-.30);wh=empty((0,0,0),0,stand);wh.rotation_euler=(0,0 if POSE=='sleep' else PH*math.radians(40),0)
def acrylic(alpha):
    m=D.materials.new("ac");m.use_nodes=True;bs=next(n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED');bs.inputs["Base Color"].default_value=lin(os.environ.get("WC","#eef4ff"));bs.inputs["Roughness"].default_value=.22;bs.inputs["Alpha"].default_value=alpha;bs.inputs["Coat Weight"].default_value=.8;bs.inputs["Coat Roughness"].default_value=.06;return m
A1,A2,A3=acrylic(1),acrylic(.2),acrylic(1);RY=(-math.pi/2,0,0)
def ring(R,w,h,y,m,par):
    p=[(R+w*math.cos(t),h*math.sin(t)) for t in[i/12*math.tau for i in range(13)]];add(lathe(p,128),m,(0,y,0),RY,par)
HW=.62
ring(1.05,.034,.034,-HW,A1,wh);ring(1.05,.034,.034,HW,A1,wh)
add(lathe([(1.045,-HW),(1.045,HW)],128),A2,(0,0,0),RY,wh)
rung=capsule(.026,2*HW-.03)
for i in range(18):
    a=i/18*math.tau;add(rung,A1,(1.026*math.cos(a),0,1.026*math.sin(a)),(math.pi/2,0,0),wh)
for i in range(9):
    a=i/9*math.tau+.26;add(capsule(.02,.9),A1,(.56*math.sin(a),HW,.56*math.cos(a)),(0,a,0),wh)
ring(.13,.024,.03,HW,A3,wh);add(sph(.085,1,.7,1,32),A3,(0,HW,0),(0,0,0),wh)
for sx in(-1,1):
    t=tube([(0,HW+.1,0),(sx*.34,HW+.1,-.62),(sx*.66,HW+.1,-1.2)],.036);t.materials.append(A1);k=D.objects.new("leg",t);C.objects.link(k);k.parent=stand
add(rbox(1.7,1.4,.07,.034,7),A1,(0,.04,-1.23),(0,0,0),stand)
# ---- 仓鼠：朝 +x 跑，稍微转向镜头
def blob(parts,vox=.028,it=10):
    bm=[]
    for (x,y,z),(a,b,c),r in parts:
        o=add(sph(1,seg=32),mat('#d98a3d'),(x,y,z),r,None,(a,b,c));bm.append(o)
    bpy.context.view_layer.update();bpy.ops.object.select_all(action='DESELECT')
    vs=[];fs=[]
    for o in bm:
        k=len(vs);vs+=[tuple(o.matrix_world@v.co) for v in o.data.vertices];fs+=[tuple(k+i for i in p.vertices) for p in o.data.polygons];D.objects.remove(o)
    me=D.meshes.new("ham");me.from_pydata(vs,[],fs);me.update();o=D.objects.new("ham",me);C.objects.link(o)
    r=o.modifiers.new("r","REMESH");r.mode='VOXEL';r.voxel_size=vox;s=o.modifiers.new("s","SMOOTH");s.factor=.5;s.iterations=it
    finish(o);bpy.context.view_layer.update();me=bake(o)
    for p in me.polygons:p.use_smooth=True
    return me
def furmat(paint):
    m=D.materials.new("fur");m.use_nodes=True;nt=m.node_tree;b=next(n for n in nt.nodes if n.type=='BSDF_PRINCIPLED');at=nt.nodes.new("ShaderNodeVertexColor");at.layer_name="Col";nt.links.new(at.outputs[0],b.inputs["Base Color"])
    b.inputs["Roughness"].default_value=.85;b.inputs["Sheen Weight"].default_value=.5;b.inputs["Sheen Roughness"].default_value=.35;b.inputs["Subsurface Weight"].default_value=.12;b.inputs["Subsurface Scale"].default_value=.05
    return m
def paint(me,fn):
    ca=me.color_attributes.get("Col") or me.color_attributes.new("Col",'FLOAT_COLOR','POINT')
    for v in me.vertices:ca.data[v.index].color=fn(v.co)
def mix(a,b,t):t=max(0,min(1,t));t=t*t*(3-2*t);return [a[i]*(1-t)+b[i]*t for i in range(3)]+[1]
FUR,LIGHT,PINK,DARK=lin('#e3a04c'),lin('#fff3df'),lin('#f79a94'),lin('#a85a22')
def ell(p,c,r):return math.sqrt(sum(((p[i]-c[i])/r[i])**2 for i in range(3)))
def limb(pts,vox=.018,it=6): # 一串由粗到细的球，融成一条肢体
    P=[]
    for (p,r),(p2,r2) in zip(pts,pts[1:]):
        for i in range(6):
            t=i/6;c=Vector(p).lerp(Vector(p2),t);k=r+(r2-r)*t;P.append((tuple(c),(k,k,k),(0,0,0)))
    p,r=pts[-1];P.append((p,(r,r,r),(0,0,0)));return blob(P,vox,it)
def hamster(pose):
    g=empty((0,0,0));SL=pose=="sleep";br=math.sin(PH*math.tau);H=Vector((.29,0,.13+.008*br)) if SL else Vector((.27,0,.30))
    fur=furmat(None);nt=fur.node_tree;bs=next(n for n in nt.nodes if n.type=='BSDF_PRINCIPLED');tc=nt.nodes.new("ShaderNodeTexCoord");no=nt.nodes.new("ShaderNodeTexNoise");bu=nt.nodes.new("ShaderNodeBump")
    no.inputs["Scale"].default_value=95;no.inputs["Detail"].default_value=3;bu.inputs["Strength"].default_value=.22;bu.inputs["Distance"].default_value=.01;nt.links.new(tc.outputs["Object"],no.inputs["Vector"]);nt.links.new(no.outputs[0],bu.inputs["Height"]);nt.links.new(bu.outputs["Normal"],bs.inputs["Normal"])
    def furry(me,fn):paint(me,fn);return add(me,fur,(0,0,0),(0,0,0),g)
    # 身体
    furry(blob([((-.20,0,.06+(.008*br if SL else 0)),(.47,.40+(.008*br if SL else 0),.37+(.012*br if SL else 0)),(0,-.12,0)),((.06,0,.08),(.34,.35,.32),(0,0,0))],.024,10),lambda p:mix(FUR,LIGHT,(1.12-ell(p,(.12,0,-.26),(.46,.27,.2)))*6))
    # 头单独一块，脖子有清楚的转折
    head=blob([(tuple(H),(.40,.43,.385),(0,0,0)),(tuple(H+Vector((.13,-.20,-.13))),(.21,.21,.19),(0,0,0)),(tuple(H+Vector((.13,.20,-.13))),(.21,.21,.19),(0,0,0)),(tuple(H+Vector((.27,0,-.09))),(.15,.17,.13),(0,0,0))],.022,9)
    hy=-.40;hg=empty((0,0,0),0,g);hg.rotation_euler=(0,.03*math.sin(PH*2*math.tau),hy);hg.location=H-Vector((H.x*math.cos(hy)-H.y*math.sin(hy),H.x*math.sin(hy)+H.y*math.cos(hy),H.z))
    def fh(p):
        c=mix(FUR,LIGHT,(1.12-ell(p,tuple(H+Vector((.26,0,-.17))),(.33,.38,.215)))*7)
        c=mix(c,LIGHT,(1.1-ell(p,tuple(H+Vector((.33,0,.10))),(.16,.055,.20)))*5)
        for y in(-1,1):c=mix(c,lin('#ff9a84'),(1.1-ell(p,tuple(H+Vector((.27,y*.335,-.085))),(.12,.10,.07)))*1.1)
        return c
    paint(head,fh);add(head,fur,(0,0,0),(0,0,0),hg)
    skin=mat('#f7a79d',.55,.3,.05);eye=mat('#1f110c',.07,0,1)
    for y in(-1,1):
        e=empty(H+Vector((-.08,y*.29,.31)),0,hg);e.rotation_euler=(y*-.5,-.2,y*.5)
        em=blob([((0,0,0),(.055,.13,.135),(0,0,0))],.014,3);paint(em,lambda p:FUR);add(em,fur,(0,0,0),(0,0,0),e);add(sph(1,seg=24),skin,(.036,0,-.008),(0,0,0),e,(.033,.088,.092))
        if SL:
            t=tube([H+Vector((.384,y*.125,.045)),H+Vector((.374,y*.185,.008)),H+Vector((.336,y*.245,.045))],.0105);t.materials.append(mat('#3a1f14',.5,0,0));k=D.objects.new("lid",t);C.objects.link(k);k.parent=hg
        else:
            add(sph(.07,.65,1,1.12),eye,H+Vector((.340,y*.185,.045)),(0,0,y*.45),hg);add(sph(.02,seg=14),mat('#ffffff',.3,emit=1.2),H+Vector((.384,y*.185-.028,.08)),(0,0,0),hg)
        for k in range(3):
            w=tube([H+Vector((.39,y*.13,-.10-.02*k)),H+Vector((.43,y*(.30+.02*k),-.06-.05*k)),H+Vector((.40,y*(.47-.02*k),-.05-.085*k))],.0028);w.materials.append(mat('#fff7ea',.4,0,0));wo=D.objects.new("wk",w);C.objects.link(wo);wo.parent=hg
    add(sph(1,seg=20),mat('#f07b80',.3,.3,.4),H+Vector((.418,0,-.035)),(0,0,0),hg,(.03,.045,.03))
    for y in(-1,1):
        t=tube([H+Vector((.424,0,-.075)),H+Vector((.424,y*.028,-.108)),H+Vector((.408,y*.066,-.092))],.0075);t.materials.append(mat('#8a4030',.6,0,0));k=D.objects.new("m",t);C.objects.link(k);k.parent=hg
    # 四肢：全部独立成块，前后错开迈步
    def paw(at,n,ln,wd,yaw=0,pitch=0):
        k=empty(at,0,g);k.rotation_euler=(0,pitch,yaw);add(sph(1,seg=24),skin,(0,0,0),(0,0,0),k,(ln,wd*1.08,.052))
        for j in range(n):
            u=j-(n-1)/2;add(sph(1,seg=14),skin,(ln*.74-.014*abs(u),u*wd*.50,-.002),(0,.1,u*.12),k,(.036,wd*.31,.034))
    F=lambda p:FUR
    SC,HR,SR,LX,LZ=1.06,float(os.environ.get("HR","-.56")),-.30,.02,-.455
    def floor(x,y): # 滚轮内侧弧面在仓鼠坐标里的高度和坡度
        t=HR-SR;wx=(x*math.cos(t)-y*math.sin(t))*SC+LX;R=.972;w=max(-.9,min(.9,wx));return (-math.sqrt(R*R-w*w)-LZ)/SC,math.atan2(w,math.sqrt(R*R-w*w))*math.cos(t)
    def gait(p,S,lift): # 前半周期踩住往后带，后半周期抬起往前迈
        p%=1
        if p<.5:return S/2-S*p*2,0,0
        t=(p-.5)*2;e=t*t*(3-2*t);return -S/2+S*e,lift*math.sin(math.pi*t),math.sin(math.pi*t)
    if SL:
        for y in(-1,1):
            furry(limb([((.12,y*.30,-.06),.115),((.24,y*.30,-.17),.09),((.33,y*.21,-.195),.06)]),F);paw((.375,y*.19,-.20),4,.08,.06,-y*.25,0)
            furry(limb([((-.33,y*.24,-.04),.205),((-.22,y*.33,-.15),.14),((-.12,y*.37,-.24),.066)]),F);paw((-.05,y*.38,-.262),5,.115,.064,0,0)
    else:
        for y,ph in((-1,0),(1,.5)):
            d,up,lf=gait(PH+ph,.33,.10);x=.24+d;Y=y*.36;z,sl=floor(x,Y);z+=.062+up;sh=(.12,y*.30,.0)
            furry(limb([(sh,.115),((.16+d*.45,y*.365,z*.45),.092),((x-.02,Y,z+.055),.062)]),F);paw((x,Y,z),4,.082,.062,0,-sl+.45*lf)
        for y,ph in((-1,.5),(1,0)):
            d,up,lf=gait(PH+ph,.33,.08);x=-.24+d;Y=y*.36;z,sl=floor(x,Y);z+=.062+up;zk=max(z+.17,-.2)
            furry(limb([((-.33,y*.25,-.02),.205),((-.31+d*.45,y*.335,zk),.125),((x-.05,Y,z+.06),.066)]),F);paw((x,Y,z),5,.12,.066,0,-sl+.5*lf)
    furry(blob([((-.67,0,.02),(.075,.06,.06),(0,0,0))],.014,3),lambda p:LIGHT)
    return g
h=hamster(POSE);h.scale=(1.06,)*3;h.location=(WX-.01,.40,WZ-.575) if POSE=='sleep' else (WX+.02,.40,WZ-.455+.012*math.cos(PH*2*math.tau));h.rotation_euler=(0,-.04,float(os.environ.get("HR","-.56")))
# ---- 玻璃管
gl=D.materials.new("glass");gl.use_nodes=True;nt=gl.node_tree
for n in list(nt.nodes):nt.nodes.remove(n)
ou=nt.nodes.new("ShaderNodeOutputMaterial");mx=nt.nodes.new("ShaderNodeMixShader");tr=nt.nodes.new("ShaderNodeBsdfTransparent");gg=nt.nodes.new("ShaderNodeBsdfGlossy");fr=nt.nodes.new("ShaderNodeLayerWeight");fr.inputs[0].default_value=.28;gg.inputs["Roughness"].default_value=.05;tr.inputs[0].default_value=(.93,.98,1,1)
nt.links.new(fr.outputs["Facing"],mx.inputs[0]);nt.links.new(tr.outputs[0],mx.inputs[1]);nt.links.new(gg.outputs[0],mx.inputs[2]);nt.links.new(mx.outputs[0],ou.inputs[0])
seed=blob([((0,0,0),(.04,.03,.066),(0,0,0)),((0,0,.04),(.022,.018,.04),(0,0,0))],.01,3);seeds=[mat('#6b4a3a',.5,0,.2),mat('#8a6350',.5,0,.2),mat('#f5e6cf',.55,.1,.1)]
corn=rbox(.1,.085,.1,.035,4);corns=[mat('#ffc21a',.3,.2,.5),mat('#ffab0f',.3,.2,.5),mat('#ffd65a',.3,.2,.5)]
for k,(x,p) in enumerate(zip(TX,(MEM,DISK))):
    y=.2;R=.18;hgt=TZ1-TZ0-.1;add(lathe([(R,0),(R,hgt)],64),gl,(x,y,TZ0+.05))
    add(lathe([(.001,0),(.2,0),(.215,.03),(.215,.1),(.19,.13),(.001,.13)],64),orange,(x,y,TZ0-.02));add(lathe([(.001,.13),(.18,.13),(.215,.1),(.215,.03),(.2,0),(.001,0)],64),orange,(x,y,TZ1-.08))
    z=TZ0+.17;top=TZ0+.12+(hgt-.1)*p
    while z<top:
        for i in range(9 if k==0 else 6):
            a=i*2.4+z*31;r=(.125 if i%3 else .05)*random.uniform(.85,1.02);jz=random.uniform(-.025,.025)
            m=random.choice(seeds if k==0 else corns)
            part(("seed","corn")[k],(seed,corn)[k],m,(x+r*math.cos(a),y+r*math.sin(a),z+jz),(random.uniform(-1.3,1.3),random.uniform(-1.3,1.3),random.random()*6))
        z+=.052 if k==0 else .08
# ---- 十个按键
key=rbox(.68,.3,.47,.1,7)
for i in range(10):
    x,z=KX[i%5]*.965,KZ[i//5];off=i in OFF
    add(key,mat('#a9c4d8',.5,.1,.1) if off else cream,(x,.17 if off else .02,z));add(bulb,mat('#7f98ab',.5,0,.2) if off else mat('#2fd06f',.25,0,.6,emit=1.3),(x+.25,(.17 if off else .02)-.15,z+.145),(0,0,0),None,.75)
# ---- 小票
v=[];f=[];n=40;pw=2.72
for i in range(n+1):
    t=i/n;z=-.96-1.5*t;y=.06-.16*min(1,t*7)-.02*math.sin(t*5)-.1*max(0,t-.8)**1.2*5
    v+=[(-pw/2,y,z),(pw/2,y,z)]
for i in range(n):f.append((2*i,2*i+1,2*i+3,2*i+2))
pm=D.meshes.new("paper");pm.from_pydata(v,[],f);pm.update();po=add(pm,mat('#ffffff',.8,.05,0,emit=.1));so=po.modifiers.new("s","SOLIDIFY");so.thickness=.008;finish(po)
# ---- 三个大按钮
for x,w,m in((-1.02,1.5,orange),(.38,1.14,cream),(1.3,.6,cream)):add(rbox(w,.34,.52,.17,9),m,(x,-.02,-3.02))
# ---- 灯光、相机、渲染
world('#e4eefc',.38);area((-5,-8,9),(-.3,0,1),3,1150,'#fff1dc');area((6,-9,1),(0,0,0),6,260,'#dcecff');area((0,-7,-6),(0,0,-1),6,120,'#ffffff')
l=area((WX-.3,-2.5,WZ+2.2),(WX,.5,WZ-.3),1.2,45,'#fff0d0')
VW=4.3;c=D.cameras.new("c");c.sensor_fit='HORIZONTAL';c.sensor_width=36;c.lens=36*16/VW;c.shift_y=-1.6/VW;o=D.objects.new("c",c);o.location=(0,-16,1.6);o.rotation_euler=(math.pi/2,0,0);C.objects.link(o);S.camera=o
if os.environ.get("CHECK"):
    bpy.context.view_layer.update();inv=stand.matrix_world.inverted();mr=0;yb=-9;yf=9
    def isd(o):
        while o:
            if o==h:return True
            o=o.parent
    for q in C.objects:
        if q.type=='MESH' and isd(q):
            M=inv@q.matrix_world
            for v in q.data.vertices:
                p=M@v.co;mr=max(mr,math.hypot(p.x,p.z));yb=max(yb,p.y);yf=min(yf,p.y)
    ok=mr<1.0 and yb<HW-.03 and yf>-HW+.03;print("OK " if ok else "BAD",f"CHECK PH={PH:.3f} radius={mr:.3f} back={yb:.3f} front={yf:.3f}",flush=True);sys.exit()
if os.environ.get("ONLY"):
    def desc(o):
        while o:
            if o==h or (os.environ["ONLY"]=="2" and o==stand):return True
            o=o.parent
    for q in C.objects:
        if q.type in('MESH','CURVE') and not desc(q):q.hide_render=True
    if os.environ["ONLY"]=="2":o.location=(WX,-16,WZ+2.2);c.shift_y=-2.26/2.72;c.lens=36*16/2.72
    else:h.location=(0,0,0);h.scale=(1,1,1);o.location=(0,-16,.05);c.shift_y=0;c.lens=36*16/2.1
r=S.render;r.engine='CYCLES';r.resolution_x=W;r.resolution_y=H;r.film_transparent=True;r.image_settings.file_format='PNG';r.image_settings.color_mode='RGBA'
S.cycles.samples=N;S.cycles.use_denoising=True;S.cycles.max_bounces=8;S.cycles.transparent_max_bounces=24;S.cycles.adaptive_threshold=.012;S.cycles.use_adaptive_sampling=True
for vt in('Khronos PBR Neutral','Standard'):
    try:S.view_settings.view_transform=vt;break
    except Exception:pass
r.filepath=os.path.abspath(out);bpy.ops.render.render(write_still=True)
