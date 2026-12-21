extends Node3D
const FX=preload("telegraph.gdshader")
const FAR=preload("RimeFar.glb")
var materials:Array[StandardMaterial3D]=[]
var swaps:Dictionary={}
var is_far:=false

var ring:MeshInstance3D
var shard:MeshInstance3D
var nova:MeshInstance3D
var cone:MeshInstance3D
var dome:MeshInstance3D
var beam:MeshInstance3D
var fists:Array[Node3D]=[]
var ice:StandardMaterial3D
var warning:StandardMaterial3D
var warded:=false
var ward_point:=Vector3.ZERO
var ring_time:=-1.
var nova_time:=-1.
var broken:=-1.
var clock:=0.
## Newer World: the game draws the ring's and nova's own ground warnings
## (ZoneVisual), so this kit's copies stay hidden unless set (the falling
## shard and the slam cone still show).
var zone_art:=false
@onready var mantle:Node3D=$Asset.find_child("Mantle",true,false)
@onready var palm:Node3D=$Asset.find_child("Palm",true,false)
@onready var crook:Node3D=$Asset.find_child("Crook",true,false)
@onready var staff:Node3D=$Asset.find_child("Staff",true,false)
@onready var head:Node3D=$Asset.find_child("Cowl",true,false)
@onready var veil:Node3D=$Asset.find_child("Aurora",true,false)
func _ready():
 $Asset.scale=Vector3.ONE*1.65
 var shared:={}
 var low:=FAR.instantiate()
 for part:MeshInstance3D in $Asset.find_children("*","MeshInstance3D",true,false):
  var target=low.get_node($Asset.get_path_to(part))
  assert(part.mesh.get_surface_count()==target.mesh.get_surface_count())
  var list:Array=[]
  for i in part.mesh.get_surface_count():
   var src:=part.mesh.surface_get_material(i)
   assert(src.resource_name==target.mesh.surface_get_material(i).resource_name)
   if not shared.has(src):
    var mat:=src.duplicate() as StandardMaterial3D
    mat.vertex_color_use_as_albedo=src.resource_name=="Frostweave"
    shared[src]=mat
    materials.append(mat)
   list.append(shared[src])
   part.set_surface_override_material(i,shared[src])
  swaps[part]=[part.mesh,target.mesh,list]
 low.free()
 ice=glint(Color(.23,.72,1.),1.9)
 warning=glint(Color(.76,.17,.08),.46)
 ring=ground(3.2)
 ring.top_level=true
 nova=ground(5.5)
 cone=ground(4.6)
 cone.material_override.set_shader_parameter("sector",PI/3.)
 cone.material_override.set_shader_parameter("cold",Color(1.,.18,.07))
 var orb=SphereMesh.new()
 orb.radius=2.78
 orb.height=6.08
 dome=element(self,orb,field())
 dome.position.y=1.97
 dome.material_override.set_shader_parameter("bubble",true)
 beam=element(self,prism(.042,.042,1.),ice)
 shard=element(self,prism(.0,.49,1.96),ice)
 shard.top_level=true
 for side in [-1.,1.]:
  var fist=Node3D.new()
  add_child(fist)
  fists.append(fist)
  var block=prism(.396,.464,.64)
  element(fist,block,warning)
  for k in 4:
   var finger=element(fist,prism(.108,.144,.63),warning)
   finger.position=Vector3((k-1.5)*.232,-.093,-.38)
   finger.rotation.x=.13
  var thumb=element(fist,prism(.164,.179,.66),warning)
  thumb.position=Vector3(-side*.43,-.03,-.233)
  thumb.rotation.z=-side*.41
  for k in 5:
   var spike=element(fist,prism(.12,0.,.93),ice)
   spike.position=Vector3(.19*(k-2),.552,.0)
   spike.rotation.z=(2-k)*.16
   spike.rotation.x=.26
 set_zone_times(-1.,-1.,global_position)
 pose_seconds(-1.,0.)

func field():
 var m=ShaderMaterial.new()
 m.shader=FX
 return m
func glint(c:Color,e:float):
 var m=StandardMaterial3D.new()
 m.albedo_color=c
 m.emission_enabled=true
 m.emission=c
 m.emission_energy_multiplier=e
 return m
func prism(a:float,b:float,h:float):
 var m=CylinderMesh.new()
 m.radial_segments=6
 m.rings=1
 m.bottom_radius=a
 m.top_radius=b
 m.height=h
 return m
func element(parent,mesh,mat)->MeshInstance3D:
 var q=MeshInstance3D.new()
 q.mesh=mesh
 q.material_override=mat
 q.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 parent.add_child(q)
 return q
func ground(radius:float):
 var mesh=PlaneMesh.new()
 mesh.size=Vector2.ONE
 var q=element(self,mesh,field())
 q.scale=Vector3.ONE*radius*2.
 q.position.y=.039
 return q
func update_distance(m:float):
 var desired:=m>25. if is_far else m>=28.
 if desired==is_far:return
 is_far=desired
 for part in swaps:
  var data=swaps[part]
  part.mesh=data[int(is_far)]
  for i in data[2].size():part.set_surface_override_material(i,data[2][i])

func set_shield(enabled:bool,warder_world_position:Vector3):
 if warded and not enabled:broken=clock
 warded=enabled
 ward_point=warder_world_position
func set_zone_times(ring_seconds:float,nova_seconds:float,ring_world_position:Vector3):
 ring_time=ring_seconds
 nova_time=nova_seconds
 ring.global_position=ring_world_position+Vector3.UP*.045
 shard.global_position=ring_world_position+Vector3.UP*(.98+4.8*(1.-pow(clampf(ring_seconds/1.3,0.,1.),2.)))
 shard.visible=ring_seconds>=0. and ring_seconds<1.3
 stage(ring,ring_seconds,1.3,1.9)
 stage(nova,nova_seconds,.9,1.6)
func stage(q,t,pulse,duration):
 q.visible=t>=0 and t<duration and (zone_art or (q!=ring and q!=nova))
 if not q.visible:return
 q.material_override.set_shader_parameter("progress",clampf(t/pulse,0.,1.))
 q.material_override.set_shader_parameter("fade",1. if t<pulse else 4.*(1.-smoothstep(pulse,duration,t)))

func pose_seconds(t:float,elapsed:float,speed:=0.,_distance_m:=-1.):
 clock=elapsed
 var wave:=sin(clock*1.77)
 var lift:=smoothstep(0.,1.29,t)-smoothstep(1.29,1.45,t)
 var impact:=smoothstep(1.29,1.45,t)-smoothstep(1.91,2.55,t)
 var charge:=smoothstep(0.,.9,nova_time)-smoothstep(.9,1.6,nova_time)
 var cast:=smoothstep(0.,1.3,ring_time)-smoothstep(1.3,1.9,ring_time)
 mantle.position.y=1.13+.014*wave
 mantle.rotation=Vector3(.15*lift-.23*impact-.026*minf(absf(speed),4.),.029*wave,.012*wave)
 head.rotation.x=-mantle.rotation.x*.74
 veil.rotation=Vector3(.047*wave,.17*sin(clock*1.31),.063*sin(clock*1.74))
 palm.rotation.x=.06*wave+.54*cast+.46*charge+.88*lift-.56*impact
 crook.rotation.x=.036*wave+.53*lift+.17*charge
 staff.rotation.x=-crook.rotation.x-mantle.rotation.x+.19*lift-.42*impact
 for mat in materials:
  if mat.emission_enabled and mat.resource_name!="Stream":
   mat.emission_energy_multiplier=1.05+.18*wave+charge+cast+impact
 stage(cone,t,1.4,1.55)
 var tone:=Color(.76,.17,.08).lerp(Color(.074,.36,.75),smoothstep(1.37,1.42,t))
 warning.albedo_color=tone
 warning.emission=tone
 var size:=smoothstep(.08,.63,t)*(1.-smoothstep(1.6,2.2,t))
 for i in 2:
  var side=1. if i else -1.
  var fist=fists[i]
  fist.visible=size>.001
  if not fist.visible:continue
  fist.scale=Vector3.ONE*size
  fist.position=Vector3(side*(1.44-.4*impact),lerpf(3.1+1.31*lift,.456,smoothstep(1.23,1.415,t)),-1.47-1.13*smoothstep(1.,1.416,t))
 var timer:=clock-broken
 var shatter:=not warded and broken>=0 and timer>=0 and timer<.38
 dome.visible=warded or shatter
 dome.material_override.set_shader_parameter("time",clock)
 dome.material_override.set_shader_parameter("fade",.52 if warded else 2.*(1.-smoothstep(0.,.38,timer)))
 dome.scale=Vector3.ONE*(1.+timer*.95 if shatter else 1.)
 var root_pos:=to_local(ward_point)
 var start:=Vector3(0,2.43,-.61)
 var delta:=root_pos-start
 beam.visible=warded and delta.length()>.1
 if beam.visible:
  beam.position=(start+root_pos)*.5
  beam.basis=Basis(Quaternion(Vector3.UP,delta.normalized()))*Basis.from_scale(Vector3(1.,delta.length(),1.))


