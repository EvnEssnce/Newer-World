extends Node3D
var materials: Array[StandardMaterial3D] = []
var heat_materials: Array[StandardMaterial3D] = []
var parts := {}
func _ready():
 var copies := {}
 for mesh in $Asset.find_children("*","MeshInstance3D",true,false):
  parts[mesh.name]=mesh
  for i in mesh.mesh.get_surface_count():
   var original=mesh.mesh.surface_get_material(i)
   if not copies.has(original):
    var mat=original.duplicate()
    copies[original]=mat
    mat.resource_name=original.resource_name
    materials.append(mat)
    if mat.resource_name=="Ashweave":mat.vertex_color_use_as_albedo=true
    if mat.resource_name=="Eyes":mat.emission_energy_multiplier=2.4
    if mat.resource_name=="Ember":heat_materials.append(mat)
   mesh.set_surface_override_material(i,copies[original])
 pose_seconds(-1,0)
func pose_seconds(attack_time:float,idle_clock:float,speed:float=0,distance_m:float=-1):
 var moving=speed>.05 and attack_time<0
 var running=speed>2.
 var stride=2.38 if running else 1.19
 var phase=(distance_m if distance_m>=0 else speed*idle_clock)/stride
 var attack=smoothstep(.0,.60,attack_time)
 var plunge=smoothstep(.60,.75,attack_time)
 var recover=smoothstep(.75,1.35,attack_time)
 var raised=attack*(1.-plunge)
 var hit=plunge*(1.-recover)
 var breath=sin(idle_clock*3.)
 var chest=parts.Chest
 chest.position.y=.98+(.032*sin(phase*TAU*2.) if moving else .008*breath)-.056*raised-.064*hit
 chest.rotation=Vector3(-.098+.063*raised-.33*hit,.21*raised+.32*hit,.08*raised)
 parts.Face.rotation=Vector3(-.055+.16*hit,.076*sin(idle_clock),.044)
 for i in 2:
  var s=1. if i==0 else -1.
  var n=str(i)
  var motion=sin((phase+.5*i)*TAU) if moving else 0.
  parts["Wing"+n].rotation=Vector3(-.094+.022*breath,-s*(.065+.22*raised),s*(.041+.025*breath+.27*raised+.2*hit))
  var arm=parts["Arm"+n]
  var fore=parts["Fore"+n]
  arm.rotation=Vector3(.053+.39*motion+(2.427 if i==0 else .91)*raised+(1.77 if i==0 else -.72)*hit,0.,s*(.113+.48*raised+.23*hit))
  fore.rotation.x=.27+.055*breath+.4*raised-.21*hit
  if i==0:
   var grip=parts.Club
   var g=chest.basis*arm.basis*fore.basis*parts.Hand0.basis
   var angle=-2.10+.59*raised+.34*hit
   var target=Vector3(.43-1.78*raised-.56*hit,cos(angle)+.35*raised,sin(angle)+.83*raised).normalized()
   grip.basis=g.inverse()*Basis(Quaternion(Vector3.UP,target))*Basis.from_scale(Vector3(1.15,1.338,1.15))
  var hip=Vector3(.128*s,chest.position.y,0.)
  var foot=Vector3(.169*s,.103,-.066*s)
  if moving:
   var p=fposmod(phase+i*.5,1.)
   var stance=.295 if running else .55
   var t=clampf((p-stance)/(1.-stance),0.,1.)
   foot.z=stride*stance*((p/stance if p<stance else 1.-smoothstep(0.,1.,t))-.5)
   foot.y+=sin(PI*t)*(.235 if running else .148)
  var axis=foot-hip
  var pole=Vector3(s*.143,0,-1)
  var knee=hip+axis*.50+pole.slide(axis.normalized()).normalized()*sqrt(maxf(0.,.46*.46-.25*axis.length_squared()))
  for j in 2:
   var item=parts[("Thigh" if j==0 else "Calf")+n]
   var d=(knee-hip if j==0 else foot-knee)
   item.position=hip if j==0 else knee
   item.basis=Basis(Quaternion(Vector3.DOWN,d.normalized()))*Basis.from_scale(Vector3(1,d.length()/(.446 if j==0 else .431),1))
  parts["Foot"+n].position=foot

