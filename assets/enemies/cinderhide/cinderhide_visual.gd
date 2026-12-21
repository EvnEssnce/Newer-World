extends Node3D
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
 $Asset.scale=Vector3.ONE*1.4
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
 _prepare_fx()
 _init_boss()
 pose_seconds(-1.0,0.0)

## Use elapsed seconds at steady speed. For changing speeds supply integrated forward metres.
func pose_seconds(attack_time: float, idle_clock: float, move_speed_mps := 0.0, distance_m := -1.0) -> void:
 var clip := "Idle"
 var at := fposmod(idle_clock,3.0)
 if attack_time >= 0:
  clip = "Slam"
  at = clampf(attack_time,0.0,2.45)
 elif move_speed_mps > 0.05:
  clip = "Wander" if move_speed_mps < 1.8 else ("Chase" if move_speed_mps < 3.8 else "Return")
  var speed := 1.0 if clip == "Wander" else (2.6 if clip == "Chase" else 5.0)
  var distance := distance_m if distance_m >= 0 else move_speed_mps * idle_clock
  at = fposmod(distance/(speed*1.4),player.get_animation(clip).length)
 if clip != _last:
  for mesh in _bind:
   mesh.transform = _bind[mesh]
  player.play(clip)
  _last = clip
 player.seek(at,true)
 if clip in ["Chase","Wander","Return"]:
  _contact(clip,at)
 var heat := smoothstep(0.0,1.3,attack_time)*(1.0-smoothstep(1.3,1.45,attack_time))
 for mat in heat_materials:
  mat.emission_energy_multiplier = 1.87 + 5.8*heat + _phase_heat

 _fx(attack_time,heat)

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


## Seekable presentation. All positions use Cinderhide local metres.
@export var fx_enabled := true
@export var fx_lights := true
var _fx_root := Node3D.new()
var _heat_lamps: Array[OmniLight3D] = []
var _hands: Array[Node3D] = []
var _stone_spray: MultiMeshInstance3D
var _sparks: MultiMeshInstance3D
var _floor_fx := ShaderMaterial.new()
var _launch: Array[Vector3] = []
var _delay: Array[float] = []
var _radius: Array[float] = []
var _contact_z := 2.24

func _cloud(count: int, burning: bool) -> MultiMeshInstance3D:
 var out := MultiMeshInstance3D.new()
 var mm := MultiMesh.new()
 mm.transform_format = MultiMesh.TRANSFORM_3D
 mm.use_colors = true
 mm.instance_count = count
 var stone := SphereMesh.new()
 stone.radius = 1.
 stone.height = 1.58
 stone.radial_segments = 5
 stone.rings = 2
 var mat := StandardMaterial3D.new()
 mat.vertex_color_use_as_albedo = true
 mat.roughness = .94
 if burning:
  mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
  mat.emission_enabled = true
  mat.emission = Color(1.,.157,.017)
  mat.emission_energy_multiplier = 4.
 stone.material = mat
 mm.mesh = stone
 out.multimesh = mm
 out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 _fx_root.add_child(out)
 return out

func _prepare_fx() -> void:
 _fx_root.name = "SlamFX"
 add_child(_fx_root)
 var plate := MeshInstance3D.new()
 var slab := PlaneMesh.new()
 slab.size = Vector2(7.26,4.4)
 plate.mesh = slab
 plate.position = Vector3(0,.028,-2.2)
 plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 _floor_fx.shader = preload("fracture.gdshader")
 plate.material_override = _floor_fx
 _fx_root.add_child(plate)
 for side in ["L","R"]:
  _hands.append($Asset.find_child("Hammer_"+side))
  var lamp := OmniLight3D.new()
  lamp.light_color = Color("ff6127")
  lamp.omni_range = 1.72
  lamp.shadow_enabled = false
  _fx_root.add_child(lamp)
  _heat_lamps.append(lamp)
 _stone_spray = _cloud(44,false)
 _sparks = _cloud(96,true)
 var rng := RandomNumberGenerator.new()
 rng.seed = 6207
 for i in 140:
  var a := rng.randf_range(-PI,PI)
  var speed := rng.randf_range(1.15,3.9)
  var up := rng.randf_range(1.9,5.9)
  _launch.append(Vector3(sin(a)*speed,up,cos(a)*speed))
  _delay.append(rng.randf_range(.0,.068))
  _radius.append(rng.randf_range(.018,.092) if i<44 else rng.randf_range(.005,.018))
  if i<44:
   _stone_spray.multimesh.set_instance_color(i,Color("82634a")*rng.randf_range(.48,1.24))
  else:
   _sparks.multimesh.set_instance_color(i-44,Color("ffe575"))

func _fx(time: float,heat: float) -> void:
 _fx_root.visible = fx_enabled and time>=0.0 and time<2.40
 if not _fx_root.visible: return
 _floor_fx.set_shader_parameter("phase",time)
 var age := time-86./60.
 var flash := 1.-smoothstep(0.,.33,age)
 var at: Array[Vector3] = []
 for k in 2:
  var pos := to_local(_hands[k].to_global(Vector3(0,-.29,-.06)))
  at.append(pos)
  var lamp := _heat_lamps[k]
  lamp.visible = fx_lights and (age<.33)
  lamp.position = pos + Vector3(0,.054,-.4)
  lamp.light_energy = heat*2.65 if age<0.0 else flash*5.
 _floor_fx.set_shader_parameter("center_z",_contact_z)
 _stone_spray.visible = age>=0. and age<.9
 _sparks.visible = age<.63 and time>.12
 if age>=.9: return
 for i in range(0 if age>=0. else 44,140 if age<.63 else 44):
  var speed := _launch[i]
  var t := age-_delay[i]
  var pos: Vector3
  var size := _radius[i]
  var rot := Basis(Vector3(1,1,0).normalized(),time*8.+i)
  if age<0.:
   var phase := fposmod(time*1.72+i*.61803,1.)
   pos = at[i%2]+Vector3(speed.x*.119,phase*.68-.21,speed.z*.119)
   size *= heat*sin(phase*PI)
  else:
   var life := 2.*speed.y/15.5
   pos = Vector3(-1.4252 if i%2==0 else 1.4252,.03,-_contact_z)+speed*(t+.062)
   pos.y = .032+t*(speed.y-7.75*t)
   size *= (1.-smoothstep(life*.68,life,t)) if t>0. else 0.
   if i>=44: size *= 1.-smoothstep(.32,.62,t)
  size = maxf(size,.00001)
  var xf := Transform3D(rot.scaled(Vector3(size,size*1.32,size*.76)),pos)
  if i<44: _stone_spray.multimesh.set_instance_transform(i,xf)
  else: _sparks.multimesh.set_instance_transform(i-44,xf)

var _phase_heat:=0.
var _orbits:MultiMeshInstance3D
var is_far:=false
var _close_meshes:Dictionary={}
var _far_meshes:Dictionary={}

func _init_boss():
 var other=preload("CinderhideFar.glb").instantiate()
 for piece:MeshInstance3D in $Asset.find_children("*","MeshInstance3D",true,false):
  var copy:MeshInstance3D=other.get_node($Asset.get_path_to(piece))
  assert(copy.mesh.get_surface_count()==piece.mesh.get_surface_count())
  for k in piece.mesh.get_surface_count():assert(copy.mesh.surface_get_material(k).resource_name==piece.mesh.surface_get_material(k).resource_name)
  _close_meshes[piece]=piece.mesh
  _far_meshes[piece]=copy.mesh
 other.free()
 _orbits=_cloud(144,true)
 _orbits.reparent(self,false)
 _orbits.visible=false
 _orbits.multimesh.mesh.material.emission_energy_multiplier=6.
 for i in 144:
  _orbits.multimesh.set_instance_color(i,Color("ffce65"))

func update_distance(distance_m:float):
 var want:=distance_m>29. if is_far else distance_m>=33.
 if want==is_far:return
 is_far=want
 for piece in _close_meshes:
  var overrides:=[]
  for k in piece.mesh.get_surface_count():overrides.append(piece.get_surface_override_material(k))
  piece.mesh=_far_meshes[piece] if want else _close_meshes[piece]
  for k in overrides.size():piece.set_surface_override_material(k,overrides[k])

func set_phase_time(t:float,points:Array=[]):
 _orbits.visible=fx_enabled and t>=0. and t<1.85
 _phase_heat=0.
 if not _orbits.visible:return
 var start:Vector3=to_local($Asset.find_child("Mantle").to_global(Vector3(0,.62,-.52)))
 _phase_heat=5.*(1.-smoothstep(.0,1.65,t))
 for i in 144:
  var side:=floori(i/48.)
  var angle:=side*TAU/3.+PI*.416
  var end:Vector3=points[side] if points.size()==3 else Vector3(cos(angle),0.,sin(angle))*5.
  var u:=float(i%48)/47.
  var v:=clampf((t-.79*u)/.79,0.,1.)
  var phase:=maxf(0.,t-.79-.79*u)
  var a:=u*TAU*3.+t*6.
  var pos:=start.lerp(end,v)+Vector3.UP*(2.15*sin(v*PI)+phase*(3.7+1.9*cos(i*5.))+.06)
  pos+=Vector3(cos(a),0.,sin(a))*(.03+.128*v+.56*clampf(v*7.-6.,0.,1.)+.18*phase)
  var size:=maxf(.00001,.036*smoothstep(.0,.17,t-.79*u)*(1.-smoothstep(.25,.76,phase)))
  var dir:Vector3=(end-start+Vector3.UP*(2.15*PI*cos(v*PI))).normalized()
  if v>=1.:dir=Vector3.UP
  var stretch:=4.2+1.4*sin(2.37*i)
  var basis:=Basis(Quaternion(Vector3.UP,dir))*Basis.from_scale(Vector3(size*.58,size*stretch,size*.66))
  _orbits.multimesh.set_instance_transform(i,Transform3D(basis,pos))


