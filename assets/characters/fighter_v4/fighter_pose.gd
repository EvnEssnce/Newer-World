extends RefCounted
## One driver per Fighter. Pass true for the female build. Cache across LOD changes.
var rig: Skeleton3D
var feet: Array[int] = []
var toes: Array[int] = []
var roots: Array[int] = []
var points: Array[PackedVector3Array] = []
var fractions: Array[PackedFloat32Array] = []
var before := {}
static var samples: Dictionary = {}

func _init(s: Skeleton3D, female: bool):
 rig = s
 if samples.is_empty():
  var path := (get_script() as Script).resource_path.get_base_dir().path_join("contact_points.json")
  samples = JSON.parse_string(FileAccess.get_file_as_string(path))
 for side in ["Left", "Right"]:
  feet.append(s.find_bone("mixamorig_"+side+"Foot"))
  toes.append(s.find_bone("mixamorig_"+side+"ToeBase"))
  roots.append(s.find_bone("Wing"+side))
  var p := PackedVector3Array()
  var w := PackedFloat32Array()
  for v in samples["Fighter_Female" if female else "Fighter_Male"][points.size()]:
   p.append(Vector3(v[0],v[1],v[2]))
   w.append(v[3])
  points.append(p)
  fractions.append(w)

## Execute BEFORE animation seek, upper/lower blending or held-pose capture.
func restore() -> void:
 for b in before:
  rig.set_bone_pose(b,before[b])
 before.clear()

func skin_pose(i: int) -> Transform3D:
 return rig.get_bone_global_pose(i)*rig.get_bone_global_rest(i).affine_inverse()

func lowest(side: int) -> Vector3:
 var foot := skin_pose(feet[side])
 var toe := skin_pose(toes[side])
 var low := Vector3(0,INF,0)
 var p := points[side]
 var w := fractions[side]
 for k in p.size():
  var v := (foot*p[k]).lerp(toe*p[k],w[k])
  if v.y < low.y:
   low = v
 return low

## Execute AFTER body animation and IK. Floor Y is in skeleton coordinates.
func finish(progress: float, grounded: bool, floor_y := 0.0, windup := 0.0) -> void:
 var amount := smoothstep(0.0,1.0,progress)
 var chest := rig.get_bone_parent(roots[0])
 # Newer World fix (2026-12-20): the wing roots' rest place and angle are taken
 # relative to the chest, so they turn with it when the torso spins (v4 held
 # them at the skeleton's rest angle: 130 degrees off the back in attack_light).
 var chest_turn := rig.get_bone_global_pose(chest).basis*rig.get_bone_global_rest(chest).basis.inverse()
 var chest_up := chest_turn.y
 var upright := smoothstep(.62,.94,chest_up.y)
 var balance := lerpf(.80*upright*(1.0-windup),1.0,amount)
 if balance > 0.0:
  var center := (rig.get_bone_global_pose(roots[0]).origin+rig.get_bone_global_pose(roots[1]).origin)*.5
  var rest_center := (rig.get_bone_global_rest(roots[0]).origin+rig.get_bone_global_rest(roots[1]).origin)*.5
  for b in roots:
   before[b] = rig.get_bone_pose(b)
   var parent := rig.get_bone_global_pose(rig.get_bone_parent(b))
   var anchor := center + chest_turn*(Vector3(0,0,-.092*upright) + rig.get_bone_global_rest(b).origin-rest_center)
   rig.set_bone_pose_position(b,rig.get_bone_pose_position(b).lerp(parent.affine_inverse()*anchor,balance))
   var target := parent.basis.inverse()*chest_turn*rig.get_bone_global_rest(b).basis
   var q := rig.get_bone_pose_rotation(b)
   rig.set_bone_pose_rotation(b,q.slerp(target.orthonormalized().get_rotation_quaternion(),balance))
 # Preserve the authored twist of the back while raising the hilt angle.
 if windup>0.0:
  var hand := rig.find_bone("mixamorig_RightHand")
  var h := rig.get_bone_global_pose(hand).basis
  var axis := h.x.cross(chest_up)
  if axis.length_squared()>.00001:
   before[hand]=rig.get_bone_pose(hand)
   orient(hand,Basis(axis.normalized(),.69*windup)*h)
 if not grounded:
  return
 for side in 2:
  var b := feet[side]
  var low := lowest(side)
  if low.y >= floor_y + .0015:
   continue

  var knee := rig.get_bone_parent(b)
  var thigh := rig.get_bone_parent(knee)
  var hip := rig.get_bone_global_pose(thigh)
  var shin := rig.get_bone_global_pose(knee)
  var foot := rig.get_bone_global_pose(b)
  var upper := shin.origin-hip.origin
  var lower := foot.origin-shin.origin
  var goal := foot.origin+Vector3.UP*(floor_y+.0015-low.y)
  var axis := (goal-hip.origin).normalized()
  var reach := clampf(goal.distance_to(hip.origin),absf(upper.length()-lower.length())+.00001,upper.length()+lower.length()-.00001)
  var along := (upper.length_squared()-lower.length_squared()+reach*reach)/(2*reach)
  var pole := upper.slide((foot.origin-hip.origin).normalized())
  if pole.length_squared()<.000001:
   pole = skin_pose(thigh).basis.z
  var bent := axis*along+pole.slide(axis).normalized()*sqrt(maxf(0,upper.length_squared()-along*along))
  var top := Basis(Quaternion(upper.normalized(),bent.normalized()))*hip.basis
  var bottom := Basis(Quaternion(lower.normalized(),(axis*reach-bent).normalized()))*shin.basis
  for j in [thigh,knee,b]:
   before[j] = rig.get_bone_pose(j)
  orient(thigh,top)
  orient(knee,bottom)
  orient(b,foot.basis)

func orient(j: int, basis: Basis) -> void:
 var parent := rig.get_bone_global_pose(rig.get_bone_parent(j))
 rig.set_bone_pose_rotation(j,(parent.basis.inverse()*basis).orthonormalized().get_rotation_quaternion())


## Input is local source clip time in seconds. Multiply by the active layer weight.
static func heavy_weight(seconds: float) -> float:
 return smoothstep(.43,.70,seconds)*(1.0-smoothstep(1.30,1.55,seconds))
