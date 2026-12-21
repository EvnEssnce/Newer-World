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
    if mat.resource_name=="Hide":mat.vertex_color_use_as_albedo=true
    if mat.resource_name=="Eyes":mat.emission_energy_multiplier=.96
    if mat.resource_name=="Fissure":heat_materials.append(mat)
   mesh.set_surface_override_material(i,copies[original])
 pose_seconds(-1,0)
func pose_seconds(attack_time:float,idle_clock:float,speed:float=0,distance_m:float=-1):
 var kick=attack_time>=0
 var rear=smoothstep(0.,.75,attack_time)*(1.-smoothstep(.75,.9,attack_time))
 var plunge=smoothstep(.75,.90,attack_time)*(1.-smoothstep(.9,1.45,attack_time))
 var phase=(distance_m if distance_m>=0 else speed*idle_clock)/(1.14 if speed<2 else 2.66)
 var running=speed>2 and not kick
 var walk=speed>.05 and not kick
 var chest=parts.Chest
 chest.rotation.x=rear*.45-plunge*.12
 chest.position.y=1.05+(.043*sin(phase*TAU*2) if running else .009*sin(idle_clock*3))
 parts.Neck.rotation.x=-.12*rear-.31*plunge+(.024*sin(idle_clock*2.1) if not kick else 0.)
 parts.Crown.rotation=Vector3(-.35*(rear+plunge),.10*sin(idle_clock*1.6) if not kick else 0.,0)
 for mat in heat_materials:mat.emission_energy_multiplier=1.6+3.1*(rear+plunge)+.24*sin(idle_clock*5)
 for i in 4:
  var front=i<2
  var hip=chest.transform*Vector3(.174 if i%2==0 else -.174,0.,-.98 if front else 0.)
  var hoof=Vector3(hip.x,.105,-.50 if front else .48)
  if walk:
   var p=fposmod(phase+([.0,.16,.48,.64][i] if running else [.0,.5,.75,.25][i]),1.)
   var stance=.29 if running else .58
   var lift=clampf((p-stance)/(1.-stance),0.,1.)
   hoof.z+=(2.66 if running else 1.14)*stance*((p/stance if p<stance else 1.-smoothstep(0.,1.,lift))-.5)
   hoof.y+=sin(PI*lift)*(.32 if running else .148)
  if front:
   hoof+=Vector3(0.,rear*(1.24 if i==0 else 1.14)+plunge*.074,-.48*rear-.58*plunge)
  var delta=hoof-hip
  var bend=acos(clampf(delta.length()/.99,0.,1.))*(1 if front else -1)
  var a=atan2(-delta.z,-delta.y)
  var knee=hip+Vector3.DOWN.rotated(Vector3.RIGHT,a+bend)*(.50*maxf(1.,delta.length()/.99))
  for j in 2:
   var item=parts[("Upper" if j==0 else "Shin")+str(i)]
   item.position=hip if j==0 else knee
   var v=(knee-hip if j==0 else hoof-knee)
   item.rotation.x=atan2(-v.z,-v.y)
   item.scale.y=v.length()/(.50 if j==0 else .445)
  parts["Hoof"+str(i)].position=hoof

