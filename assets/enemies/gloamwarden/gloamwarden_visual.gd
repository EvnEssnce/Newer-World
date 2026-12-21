extends Node3D
var materials:Array[StandardMaterial3D]=[]
var ward_time:=-1.
var frost_time:=-1.
@onready var mantle:Node3D=$Asset.find_child("Mantle",true,false)
@onready var palm:Node3D=$Asset.find_child("Palm",true,false)
@onready var crook:Node3D=$Asset.find_child("Crook",true,false)
@onready var staff:Node3D=$Asset.find_child("Staff",true,false)
@onready var head:Node3D=$Asset.find_child("Cowl",true,false)
func _ready():
 var shared:={}
 for part:MeshInstance3D in $Asset.find_children("*","MeshInstance3D",true,false):
  for i in part.mesh.get_surface_count():
   var src:=part.mesh.surface_get_material(i)
   if not shared.has(src):
    var mat:=src.duplicate() as StandardMaterial3D
    mat.vertex_color_use_as_albedo=src.resource_name=="Frostweave"
    shared[src]=mat
    materials.append(mat)
   part.set_surface_override_material(i,shared[src])
 pose_seconds(-1.,0.)

func set_zone_times(ward:float,frost:float):
 ward_time=ward
 frost_time=frost

func pose_seconds(t:float,clock:float,speed:=0.,_distance_m:=-1.):
 var wind:=smoothstep(0.,.70,t)-smoothstep(.70,.83,t)
 var hit:=smoothstep(.70,.84,t)-smoothstep(.85,1.45,t)
 var wave:=sin(clock*2.3)
 var ward:=smoothstep(0.,.35,ward_time)-smoothstep(4.55,5.,ward_time)
 var frost:=smoothstep(0.,.55,frost_time)-smoothstep(.6,.8,frost_time)
 mantle.position.y=1.13+.014*wave
 mantle.rotation=Vector3(-.11*wind+.195*hit+.035*minf(absf(speed),4.),-.28*wind+.31*hit,.016*wave)
 head.rotation.x=-mantle.rotation.x*.78
 palm.rotation.x=.06*wave+.68*ward+1.23*frost-.22*hit
 crook.rotation.x=.07+.42*wind+.47*hit+.025*wave
 staff.rotation.x=-crook.rotation.x-mantle.rotation.x+.36*wind-1.86*hit
 for mat in materials:
  if mat.emission_enabled:mat.emission_energy_multiplier=1.9+.31*wave+wind*3.+hit*5.+ward*(1.+cos(TAU*(ward_time-.1)))+frost*6.

