extends Node3D
## Astra's Cragmaw v3 visual (assets/enemies/cragmaw, from Astra's kit, unchanged but
## for this note): the model's AnimationPlayer driven by hand (pose_seconds),
## feet kept planted while walking (_contact). crag_look.gd mounts and drives it.
## Client-only visual. If wired to EnemyLook, tint each instance material.
var heat_materials: Array[StandardMaterial3D] = []
var materials: Array[StandardMaterial3D] = []
var _bind: Dictionary = {}
var _last := ""
var _feet: Array[Node3D] = []
var _shins: Array[Node3D] = []
var _thighs: Array[Node3D] = []
@onready var player: AnimationPlayer = $Asset/AnimationPlayer

func _ready() -> void:
 for side in ["L","R"]:
  _feet.append($Asset.find_child("Pillar_"+side))
  _shins.append($Asset.find_child("Shin_"+side))
  _thighs.append($Asset.find_child("Thigh_"+side))
 var copies := {}
 for mesh: MeshInstance3D in $Asset.find_children("*","MeshInstance3D",true,false):
  _bind[mesh] = mesh.transform
  for i in mesh.mesh.get_surface_count():
   var original := mesh.mesh.surface_get_material(i) as StandardMaterial3D
   if not copies.has(original):
    var mat := original.duplicate() as StandardMaterial3D
    mat.resource_name = original.resource_name
    copies[original] = mat
    materials.append(mat)
    if mat.resource_name == "Stone":
     mat.vertex_color_use_as_albedo = true
    elif mat.resource_name == "Eyes":
     mat.emission_energy_multiplier = 3.0
    elif mat.resource_name == "Fissure":
     heat_materials.append(mat)
   mesh.set_surface_override_material(i,copies[original])
 player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
 pose_seconds(-1.0,0.0)

## Use elapsed seconds at steady speed. For changing speeds supply integrated forward metres.
func pose_seconds(attack_time: float, idle_clock: float, move_speed_mps := 0.0, distance_m := -1.0) -> void:
 var clip := "Idle"
 var at := fposmod(idle_clock,3.0)
 if attack_time >= 0:
  clip = "Slam"
  at = clampf(attack_time,0.0,2.35)
 elif move_speed_mps > 0.05:
  clip = "Wander" if move_speed_mps < 1.8 else ("Chase" if move_speed_mps < 3.8 else "Return")
  var speed := 1.0 if clip == "Wander" else (2.6 if clip == "Chase" else 5.0)
  var distance := distance_m if distance_m >= 0 else move_speed_mps * idle_clock
  at = fposmod(distance/speed,player.get_animation(clip).length)
 if clip != _last:
  for mesh in _bind:
   mesh.transform = _bind[mesh]
  player.play(clip)
  _last = clip
 player.seek(at,true)
 if clip in ["Chase","Wander","Return"]:
  _contact(clip,at)
 var heat := smoothstep(0.0,1.2,attack_time)*(1.0-smoothstep(1.2,1.35,attack_time))
 for mat in heat_materials:
  mat.emission_energy_multiplier = 0.18 + 5.8*heat

## Restore exact in-place ground support after importer curve reduction.
func _contact(clip: String,time: float) -> void:
 var duration := player.get_animation(clip).length
 var speed := 1.0 if clip == "Wander" else (2.6 if clip == "Chase" else 5.0)
 var support := 0.55 if clip == "Wander" else (0.5 if clip == "Chase" else 0.32)
 var lift := 0.12 if clip == "Wander" else (0.212 if clip == "Chase" else 0.245)
 var stride := speed * duration * support
 for i in 2:
  var phase := fposmod(time/duration + i*0.5,1.0)
  var height := 0.0
  var advance := stride * (phase/support - 0.5)
  if phase > support:
   var t := (phase-support)/(1.0-support)
   advance = stride * (0.5-smoothstep(0.0,1.0,t))
   height = lift * pow(sin(PI*t),2)
  var foot := _feet[i]
  foot.position.y = height - foot.get_parent_node_3d().position.y
  foot.position.z = advance
  _shins[i].position = foot.position + Vector3.UP*.254
  var dy := 1.038 - foot.position.y
  var bend := acos(minf(1.0,Vector2(dy,advance).length()/1.038))
  var direction := atan2(-advance,dy)
  _shins[i].rotation.x = direction - bend
  _thighs[i].rotation.x = direction + bend
  _thighs[i].position = _shins[i].position + Vector3(0,dy+advance*tan(bend),-advance-dy*tan(bend))*.5
