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

 $Asset/AnimationPlayer.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
 pose_seconds(-1,0)

func pose_seconds(attack_time:float,idle_clock:float,speed:float=0,distance_m:float=-1):
 var player:AnimationPlayer=$Asset/AnimationPlayer
 var clip="Bite" if attack_time>=0.0 else ("Idle" if absf(speed)<.05 else ("Retreat" if speed<0 else ("Wander" if speed<3.75 else ("Chase" if speed<6.25 else "Return"))))
 var duration=player.get_animation(clip).length
 var t=fposmod(idle_clock,duration)
 if clip=="Bite":
  t=clampf(attack_time,0.,duration)
 elif clip!="Idle":
  var distance=distance_m if distance_m>=0. else absf(speed)*idle_clock
  t=fposmod(distance/float({"Wander":2.,"Retreat":4.,"Chase":5.5,"Return":7.}[clip]),duration)
 if player.current_animation!=clip:player.play(clip)
 player.seek(t,true)
 # Preserve the short tooth snap after importer interpolation.
 if clip=="Bite":
  parts.Jaw.rotation.x=-.116-.81*clampf(t/.35,0.,1.)+.95*clampf((t-.35)/.075,0.,1.)-.14*clampf((t-.5)/.35,0.,1.)
 else:
  parts.Jaw.rotation.x=-.116
 for mat in materials:
  if mat.resource_name=="Eyes":mat.emission_energy_multiplier=1.23+2.*smoothstep(0.,.35,attack_time)*(1.-smoothstep(.35,.5,attack_time))

