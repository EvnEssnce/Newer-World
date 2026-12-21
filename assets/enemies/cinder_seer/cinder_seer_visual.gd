extends Node3D
var materials: Array[StandardMaterial3D] = []
var heat_materials: Array[StandardMaterial3D] = []
var parts := {}
var lamp := OmniLight3D.new()
@export var orb_light := true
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
    if mat.resource_name=="Ember":heat_materials.append(mat)
   mesh.set_surface_override_material(i,copies[original])

 $Asset/AnimationPlayer.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
 lamp.light_color=Color("ff7226")
 lamp.omni_range=1.18
 lamp.shadow_enabled=false
 add_child(lamp)
 parts.Orb.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 pose_seconds(-1,0)

func pose_seconds(attack_time:float,idle_clock:float,speed:float=0,distance_m:float=-1):
 var player:AnimationPlayer=$Asset/AnimationPlayer
 var clip="Cast" if attack_time>=0.0 else ("Idle" if absf(speed)<.05 else ("Retreat" if speed<0 else ("Wander" if speed<2.1 else ("Chase" if speed<4.6 else "Return"))))
 var duration=player.get_animation(clip).length
 var t=fposmod(idle_clock,duration)
 if clip=="Cast":
  t=clampf(attack_time,0.,duration)
 elif clip!="Idle":
  var distance=distance_m if distance_m>=0. else absf(speed)*idle_clock
  t=fposmod(distance/float({"Wander":1.2,"Retreat":3.,"Chase":3.2,"Return":6.}[clip]),duration)
 if player.current_animation!=clip:player.play(clip)
 player.seek(t,true)

 var w=clampf(attack_time/.8,0.,1.)
 var f=clampf((attack_time-.8)/.1,0.,1.)
 var recovery=clampf((attack_time-.9)/.5,0.,1.)
 var power=w*w*(1.-recovery)
 var size=(1.+1.2*w*w)*(1.-f)
 var ball=parts.Orb
 ball.position=Vector3(0,1.38,-.55).lerp(Vector3(0,1.52,-.42),w).lerp(Vector3(0,1.42,-1.4),f)
 if attack_time>.9:
  size=.2+.8*recovery
  ball.position=Vector3(0,1.38,-.55)
 elif attack_time<0.:
  size+=.08*sin(idle_clock*3.)
  ball.position.y+=.03*sin(idle_clock*1.7)
 ball.visible=size>.02
 ball.scale=Vector3.ONE*maxf(.02,size)
 lamp.visible=orb_light and ball.visible
 lamp.position=ball.position+Vector3(0,.012,.04)
 lamp.light_energy=(.36+2.3*power)*clampf(size,0.,1.)
 for mat in heat_materials:mat.emission_energy_multiplier=1.6+4.4*power
 for mat in materials:
  if mat.resource_name=="Eyes":mat.emission_energy_multiplier=3.5+3.*power
