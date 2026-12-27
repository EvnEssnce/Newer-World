extends RefCounted


## Local +Z is forward. The two approved Ranger skins share this bone layout.
const ROOT = "res://assets/characters/ranger_v19/"
const ITEMS = [
	["ashwood_longbow","frostbark_longbow","embercedar_longbow"],
	["iron_crossbow","frostbark_crossbow","embercedar_crossbow"],
	["cinder_wraps","silkreed_wraps","ashbloom_wraps"]
]
const TYPES = ["longbow","crossbow","firebolts"]
var phase=0.
var pinch=0.
var trigger=0.
var hand_pos=Vector3.ZERO
var ammo_dir=Vector3.BACK
var carried=false
var loaded=true
var rig: Skeleton3D
var male: bool
var kind: int
var saved = {}
var slots = {}
var equipped = []
var draw = 0.
var release = 0.
var active = ""
var cycle = 0.
var firing = false
var special = false
var plume
var carried_item: Node3D
var props: Array[GeometryInstance3D] = []
var last_alpha = 1.0

func set_alpha(alpha: float) -> void:
	if last_alpha == alpha: return
	last_alpha = alpha
	for part in props: part.transparency = 1.0 - alpha


func track(part: GeometryInstance3D):
	props.append(part)
	part.transparency = 1.0 - last_alpha


func _init(skeleton: Skeleton3D, female: bool):
	rig = skeleton
	male = not female


func restore():
	for i in saved: rig.set_bone_pose(i,saved[i])
	saved.clear()
	for obj in slots.values(): obj.visible=false
	if plume: plume.visible=false
	carried_item=null


## Piecewise stretch the authored action to the current server windup and recovery.
static func action_time(tick: float, launch: int, duration: int, cast: bool) -> float:
	var split = .54 if cast else .252
	if tick < launch:
		# Even a short light cast needs a visible hand feather before release.
		var progress = clampf(tick/maxf(1.,launch),0.,1.)
		if cast and launch > 2 and progress > 0.0:
			var gather = minf(.462/.54, 1.0-2.0/launch)
			if progress > gather:
				return lerpf(.462,.54,inverse_lerp(gather,1.0,progress))
			return .462*progress/gather
		return split*progress
	return lerpf(split,1.,clampf((tick-launch)/maxf(1.,duration-launch),0.,1.))


func prepare(model: String, attack: AttackParams, tick: float):
	active=model
	firing=attack!=null and tick>=0 and not attack.projectile.is_empty()
	cycle=action_time(tick,attack.projectile_tick,attack.total_ticks(),model=="firebolts") if firing else 0.
	special=attack!=null and not firing


# X controls the torso, Y the pelvis and legs. Capture the duration on the
# transition frame (roll exit and landing have their own blend times).
var weights := Vector2.ZERO
var _from := Vector2.ZERO
var _target := Vector2.ZERO
var _elapsed := 0.0
var _duration := 0.0
var _started := false


func _ease(target: Vector2, delta: float, blend: float) -> void:
	if not _started or target != _target:
		_from = weights
		_target = target
		_elapsed = 0.0
		_duration = blend if _started else 0.0
		_started = true
	_elapsed += delta
	if _duration <= 0.0 or _elapsed >= _duration or blend <= 0.0:
		_duration = 0.0
		weights = target
	else:
		weights = _from.lerp(target, smoothstep(0.0, _duration, _elapsed))


# Cache the visible pose before character_motion adds stride sway.
# A new shot can rewind the cycle without ending firing. Keep the stride
# free, but carry the hips when an ability plants the legs or a standing swap changes stance.
var _last_pose := {}
var _return_from := {}
var _last_kind := -1
var _was_firing := false
var _last_cycle := 0.0
var _return_time := 0.0
var _return_span := 0.0


func _reset_return() -> void:
	_last_kind = -1
	_last_pose.clear()
	_return_from.clear()


func _ease_pose_return(delta: float, blend: float) -> void:
	if _last_kind >= 0 and (kind != _last_kind or (_was_firing and (not firing or cycle < _last_cycle))):
		_return_from = _last_pose.duplicate()
		if weights.y == 0.0 or (kind == _last_kind and not firing):
			for bone in range(1, 10):
				_return_from.erase(bone)
		_return_time = 0.0
		_return_span = blend
	else:
		_return_time += delta
	_last_kind = kind
	_was_firing = firing
	_last_cycle = cycle
	if blend <= 0.0 or _return_time >= _return_span:
		_return_from.clear()
	if not _return_from.is_empty():
		var weight := smoothstep(0.0, _return_span, _return_time)
		for bone in _return_from:
			var start: Transform3D = _return_from[bone]
			rig.set_bone_pose(bone, start.interpolate_with(rig.get_bone_pose(bone), weight))
	for bone in saved:
		if bone >= 1 and bone <= 54:
			_last_pose[bone] = rig.get_bone_pose(bone)


func apply_pose(pick: PlayerAnimation, timing: PlayerAnimation.Timing, grounded: bool,
		seconds: float, delta: float, blend: float) -> void:
	# Shared clips have no braid track. Add the approved subtle secondary swing.
	if not male:
		var hair=rig.find_bone("MantleHair")
		saved[hair]=rig.get_bone_pose(hair)
		var gait=seconds*TAU/{ "walk":1.1,"run":.7,"idle":2.53 }.get(pick.clip,1.3)
		var amount=.09 if pick.clip=="run" else (.045 if pick.clip=="walk" else .015)
		var swing=Vector3(amount*sin(gait*2),0,amount*sin(gait-.55))
		rig.set_bone_pose_rotation(hair,rig.get_bone_pose_rotation(hair)*Quaternion.from_euler(swing))
	kind=TYPES.find(active)
	if kind < 0 or pick.gathering or pick.standing_up or pick.clip == PlayerAnimation.DEATH:
		_started = false
		_reset_return()
		return
	var stride := PlayerAnimation.is_stride(pick.clip, timing)
	var preserve := pick.clip == PlayerAnimation.ROLL or special or (not firing and (
			pick.upper != "" or (pick.clip != PlayerAnimation.IDLE and not stride
			and pick.clip not in PlayerAnimation.JUMPS)))
	var target := Vector2(1.0, 0.0 if stride or not grounded else 1.0)
	_ease(Vector2.ZERO if preserve else target, delta, blend)
	var index=kind*3
	for item in equipped:
		var tier=ITEMS[kind].find(item)
		if tier>=0:
			index+=tier
			break
	if kind==2: get_item(ITEMS[kind][index%3])
	# Wraps are skinned directly to the animated hands.
	if kind == 2 and weights.x == 0.0:
		_reset_return()
		return
	fit(index, 0.0 if preserve else cycle)
	var hand := 16 if kind == 0 else 39
	var solved_hand := rig.get_bone_global_pose(hand)
	var hip := rig.get_bone_global_pose(1).origin
	var spine := rig.get_bone_global_pose(10)
	# Ease the legs first. Keep the solved chest orientation independent of
	# the animated hip rotation so a stride cannot twist the aim.
	for i in range(1, 10):
		var animated: Transform3D = saved[i]
		rig.set_bone_pose(i, animated.interpolate_with(rig.get_bone_pose(i), weights.y))
	spine.origin += rig.get_bone_global_pose(1).origin - hip
	if not firing:
		spine.origin.y += weights.y * 0.004 * sin(seconds * TAU / 2.53)
	rig.set_bone_global_pose(10, spine)
	if weights.x < 1.0:
		for i in saved:
			if i < 10: continue
			var animated: Transform3D = saved[i]
			rig.set_bone_pose(i, animated.interpolate_with(rig.get_bone_pose(i), weights.x))
	# Keep the grip in hand space through the entire crossfade, including rolls.
	_ease_pose_return(delta, blend)
	var final_hand := rig.get_bone_global_pose(hand)
	if carried_item:
		carried_item.transform = final_hand * solved_hand.affine_inverse() * carried_item.transform
	if plume:
		plume.position = final_hand.origin - solved_hand.origin
	if weights.x == 0.0 and _return_from.is_empty():
		saved.clear()


func get_item(key):
	if not slots.has(key):
		var path=key
		var wrap=key.ends_with("_wraps")
		if wrap: path=("Male/" if male else "Female/")+key.trim_suffix("_wraps")
		var scene=load(ROOT+path+".glb").instantiate()
		var obj=scene
		if wrap:
			obj=scene.find_child("Wraps",true,false)
			obj.get_parent().remove_child(obj)
			scene.free()
		rig.add_child(obj)
		if wrap:
			track(obj)
		else:
			for part in obj.find_children("*", "MeshInstance3D", true, false):
				track(part)
		slots[key]=obj
	var item=slots[key]
	item.visible=true
	if not key.ends_with("_wraps"): carried_item=item
	return item


func aim(i,j,goal):
	var t=rig.get_bone_global_pose(i)
	var d=rig.get_bone_global_pose(j).origin-t.origin
	t.basis=Basis(Quaternion(d.normalized(),(goal-t.origin).normalized()))*t.basis
	rig.set_bone_global_pose(i,t)


func rod(obj,key,lo,hi,radius,tint):
	var line=obj.get_node_or_null(key)
	if line==null:
		line=MeshInstance3D.new()
		line.name=key
		line.mesh=CylinderMesh.new()
		line.mesh.radial_segments=8
		line.mesh.top_radius=radius
		line.mesh.bottom_radius=radius
		line.mesh.height=1.
		var mat=StandardMaterial3D.new()
		mat.albedo_color=Color(tint)
		line.material_override=mat
		obj.add_child(line)
		track(line)
	var delta=hi-lo
	line.transform=Transform3D(Basis(Quaternion(Vector3.UP,delta.normalized()))*Basis.from_scale(Vector3(1.,delta.length(),1.)),(hi+lo)*.5)


func orient(i,basis):
	var tr=rig.get_bone_global_pose(i)
	tr.basis=basis*rig.get_bone_global_rest(i).basis
	rig.set_bone_global_pose(i,tr)


func pos(i):return rig.get_bone_global_pose(i).origin


func reach(a):return rig.get_bone_pose_position(a+1).length()+rig.get_bone_pose_position(a+2).length()


func solve_arm(left,target,pole,palm):
	var a=14 if left else 37
	var start=pos(a)
	var d=target-start
	var l1=rig.get_bone_pose_position(a+1).length()
	var l2=rig.get_bone_pose_position(a+2).length()
	var span=clampf(d.length(),absf(l1-l2)+.001,l1+l2-.001)
	var x=(span*span+l1*l1-l2*l2)/(2*span)
	var axis=d.normalized()
	var bend=pole.slide(axis).normalized()
	var elbow=start+axis*x+bend*sqrt(maxf(0,l1*l1-x*x))
	var side=1. if left else -1.
	for i in [a,a+1]:
		var from=rig.get_bone_global_rest(i+1).origin-rig.get_bone_global_rest(i).origin
		var dest=(elbow-start if i==a else start+axis*span-elbow).normalized()
		var guide=Vector3(.88*side,-.42,.16).normalized() if i==a else Vector3(-.16*side,.05,.98).normalized()
		var up=Basis(Quaternion(guide,dest))*Vector3.UP.slide(guide).normalized()
		if i==a+1:
			var dorsum=palm.y.slide(dest)
			if dorsum.length()>.001:
				up=dorsum.normalized()
		var xx=side*dest
		var basis=Basis(xx,up,xx.cross(up)).orthonormalized()
		orient(i,basis*Basis(Quaternion(from.normalized(),Vector3.RIGHT*side)))
	orient(a+2,palm)


func string_pose(obj,depth):
	var bow=obj.find_children("*","MeshInstance3D",true,false)[0]
	if not bow.get_surface_override_material(2):
		var mat=StandardMaterial3D.new()
		mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color=Color(0,0,0,0)
		bow.set_surface_override_material(2,mat)
	var half=sqrt(.831*.831-pow(depth-.223,2))
	bow.scale.y=half/.831
	var nock=Vector3(-depth,.06,.027)
	rod(obj,"Top",nock,Vector3(-.223,half,0),.002,"ffd696")
	rod(obj,"Bottom",nock,Vector3(-.223,-half,0),.002,"ffd696")
	projectile(obj,nock,Vector3.RIGHT,.83)


func bolt(item):
	var mesh=item.find_children("*","MeshInstance3D",true,false)[0]
	for i in mesh.mesh.get_surface_count():
		if not mesh.get_surface_override_material(i) and "efd191" in mesh.mesh.surface_get_material(i).resource_name:
			var mat=StandardMaterial3D.new()
			mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color=Color(0,0,0,0)
			mesh.set_surface_override_material(i,mat)
	var nock=Vector3(0,.049+.30*release,.055)
	for side in [-1,1]:rod(item,"Cable"+str(side),Vector3(.309*side,.211,.025),nock,.0024,"efd191")
	projectile(item,nock,Vector3.UP,.51)


func stance(push,pulse):
	var angle=[-1.20,-.58,-.7][kind]
	var pelvis=rig.get_bone_global_pose(1)
	pelvis.basis=Basis(Vector3.UP,angle)*rig.get_bone_global_rest(1).basis
	pelvis.origin=Vector3(0,[.939,.907,.876][kind]-.012*pulse,.017+.045*push-.022*pulse)
	rig.set_bone_global_pose(1,pelvis)
	for side in 2:
		var sign_x=1. if side==0 else -1.
		var thigh=2+side*4
		var knee=thigh+1
		var foot=knee+1
		var base=rig.get_bone_global_rest(foot)
		var spot=Vector3(sign_x*[.118,.224,.246][kind],base.origin.y+(.0055 if male else .001),sign_x*[.29,.181,.23][kind])
		var facing=[-.93,-.16,-.18][kind] if side==0 else [-1.43,-1.02,-1.16][kind]
		var rot=Basis(Vector3.UP,facing)
		for i in [thigh,knee,foot,foot+1]:rig.reset_bone_pose(i)
		var delta=spot-pos(thigh)
		var len1=rig.get_bone_pose_position(knee).length()
		var len2=rig.get_bone_pose_position(foot).length()
		var along=(len1*len1-len2*len2+delta.length_squared())/(2*delta.length())
		var axis=delta.normalized()
		var pole=(rot*Vector3.BACK).slide(axis).normalized()
		var mid=pos(thigh)+axis*along+pole*sqrt(maxf(0.,len1*len1-along*along))
		for i in [thigh,knee]:
			orient(i,rot)
			aim(i,i+1,mid if i==thigh else spot)
		orient(foot,rot)


func solve(left,target,pole,palm,curl):
	solve_arm(left,target,pole,palm)
	var a=14 if left else 37
	var side=1. if left else -1.
	var weight=window(.355,.442,.537,.606) if kind==1 and not left else 0.
	var open=ramp(.537,.59)*(1.-ramp(.64,.92))
	var pressure=window(.075,.18,.235,.32)
	for i in range(a+3,a+18):
		var n=rig.get_bone_name(i)
		var k=int(n.right(1))-1
		var b=rig.get_bone_global_pose(i)
		if "Thumb" in n:
			var oppose=[.51,.14,.19][k]*curl
			var hook=[.08,.34,.21][k]*curl
			var spread=0.
			if kind==0 and left:
				spread=-.36 if k==0 else 0.
			if kind==1 and left:
				spread=.14 if k==0 else 0.
				hook+=.07
			if not left:
				hook=lerpf(hook,[-.24,.25,.22][k],pinch)
				oppose=lerpf(oppose,[.15,.03,.03][k],pinch)
				spread=lerpf(spread,[-.62,.09,.07][k],pinch)
				if kind==0:spread-=.095*(1.-pinch)*curl
				if kind==1:
					hook+=[.02,.15,.38][k]*weight
					spread+=[-.26,-.16,.06][k]*weight
			if kind==2:
				oppose*=.34
				spread=-side*.135*(1.-open) if k==0 else 0.
			b.basis=Basis(palm.z,-side*hook)*Basis(palm.x,-side*oppose)*Basis(palm.y,spread)*b.basis
		else:
			var f=0 if "Index" in n else (1 if "Middle" in n else (2 if "Ring" in n else 3))
			var lag=f*.004+k*.002
			var bend=[.82,1.17,.72][k]*[.93,.96,1.04,1.1][f]*curl
			var splay=[-.12,-.035,.054,.16][f]*(1.-minf(1.,curl))
			if kind==0 and left:
				bend=[.60,1.12,.86][k]*([.84,.96,.888,.758] if male else [.808,.946,.882,.75])[f]*curl
				bend*=.969+.031*pressure
				splay=0.
			if kind==0 and not left:
				var flick=window(.215+lag,.251+lag,.47+lag,.558+lag)
				var hook=[.28,1.29,.81][k]*[.93,1.02,1.,.83][f]
				bend=lerpf(hook,[.185,.28,.18][k]*(.77+f*.22),flick)
				splay=lerpf([-.082,.0,.013,.046][f],[-.105,-.014,.062,.168][f],flick)
			if kind==1 and left:
				bend=[.31,.80,.48][k]*([.08,.61,.98,.85] if male else [.013,.47,.78,.66])[f]
				bend*=.97+.03*pressure
				splay=0.
			if kind==1 and not left:
				if f==0:
					bend=lerpf([.04,.11,.07][k],[.14,.57,.37][k],trigger)*curl
					bend=lerpf(bend,[.48,1.08,.62][k],weight)
				else:
					bend*=1.-.19*window(.325+lag,.374+lag,.401+lag,.46+lag)
			if not left and pinch>0.:
				var hold=[[.35,1.01,.625],[.53,.88,.57],[.62,.96,.61],[.78,1.02,.67]][f][k]
				bend=lerpf(bend,hold,pinch)
				splay=lerpf(splay,[-.108,-.025,.034,.07][f],pinch)
			if kind==2:
				var fan=window(.415+lag,.551+lag,.63+lag,.955+lag)
				bend=[.51,.65,.41][k]*[.8,.99,1.1,1.21][f]*curl
				bend+=.09*(1.-fan)*sin(phase*TAU*2.+f*.27)*sin(PI*phase)
				splay=[-.206,-.058,.089,.231][f]*(1.-.65*curl)
			if k==0:b.basis=Basis(palm.y,side*splay)*b.basis
			b.basis=Basis(palm.z,-side*bend)*b.basis
		rig.set_bone_global_pose(i,b)


func ramp(a,b):return smoothstep(a,b,phase)


func window(a,b,c,d):return ramp(a,b)-ramp(c,d)


## Solve in the skeleton's model space. Hips and legs 1-9, spine 10-12,
## left arm chain 13-31, neck and head 32-33, right chain 36-54.
## Values below are authored pose keys in metres, radians and cycle fractions.
func fit(index,t):
	if kind<2 and t>.252:
		t=maxf(.252,preload("timing.gd").remap_time(kind,t))
	phase=t
	for i in range(1,55):
		if i==34 or i==35: continue
		saved[i]=rig.get_bone_pose(i)
		rig.reset_bone_pose(i)
	var bow=kind==0
	var load_start=.33 if bow else .547
	var pickup=.565 if bow else .723
	var seat=.895 if bow else .92
	var reload_pose=window(.26,.48,.88,1.)
	var cock=window(.355,.448,.535,.615) if kind==1 else 0.
	var rack=ramp(.452,.543)
	var level=window(.005,.145,.285,.417)
	var kick=sin(PI*ramp(.222,.307))
	var flick=ramp(.219,.252)
	release=flick*(1.-rack) if kind==1 else flick
	draw=window(.068,.178,.281,.419)
	trigger=window(.16,.228,.285,.366)
	var carry=ramp(pickup,seat)
	pinch=window(pickup-.058,pickup,seat,seat+.064)
	loaded=t<.252 or t>=seat
	carried=t>=pickup and t<seat
	var wind=ramp(.035,.392)
	var blast=ramp(.406,.55)
	var settle=ramp(.687,.999)
	var coil=wind-blast
	var drive=blast-settle
	var push=.98*drive-.39*coil
	stance(push if kind==2 else 0.,kick if kind<2 else 0.)
	var turn=[-1.04-.17*draw+-.08*reload_pose+.68*(1.-level)+.40*level,-.235-.035*kick+.025*reload_pose,-.55-.55*coil+.79*drive][kind]
	orient(10,Basis(Vector3.UP,lerpf(-.76,turn,.4)))
	orient(11,Basis(Vector3.UP,lerpf(-.76,turn,.78)))
	orient(12,Basis(Vector3.UP,turn)*Basis(Vector3.RIGHT,.14*drive-.095*coil if kind==2 else .045*reload_pose))
	if kind<2:
		var slack=1.-level
		orient(13,Basis(Vector3.UP,turn-((.53 if male else .34) if kind==1 else .34*slack)))
		orient(36,Basis(Vector3.UP,turn+((.34 if male else .14)+.21*window(.734,.86,.94,1.) if kind==1 else .29*slack+.12*level+.23*window(.0,.055,.142,.213))))
		for bone in [13,36]:
			var clavicle=rig.get_bone_global_pose(bone)
			var side=1. if bone==13 else -1.
			var clearance=1.-window(.018,.13,.865,.976) if kind==1 else window(.015,.075,.135,.18)
			var width=.035+.010*clearance if male else .017
			clavicle.origin+=Basis(Vector3.UP,turn)*Vector3(side*width,0.,.009)*(1. if kind==1 or bone==36 else slack)
			rig.set_bone_global_pose(bone,clavicle)
	orient(32,Basis(Vector3.UP,turn*.46))
	orient(33,Basis(Vector3.UP,-.23*reload_pose if kind<2 else 0.)*Basis(Vector3.RIGHT,.095-.079*level+.21*reload_pose if kind<2 else .045+.105*coil))
	var head=pos(33)
	var l=Basis(Vector3.BACK,Vector3.RIGHT,Vector3.UP)
	var r=Basis(Vector3.FORWARD,Vector3.LEFT,Vector3.UP)
	var palm_down=Basis(Vector3.FORWARD,Vector3.UP,Vector3.RIGHT)
	var grip_len=.102 if male else .089
	var quiver=rig.get_bone_global_pose(1)*rig.get_bone_global_rest(1).affine_inverse()*Vector3(-.254,1.184,-.097)
	var ammo=quiver+Vector3(-.076,.01,.024)
	var to_hand=Vector3.ZERO
	var aim_dir=Vector3.BACK
	var item
	var wrist_r
	var rotation
	var pole
	var curl
	if bow:
		item=get_item(ITEMS[0][index])
		var axis=Basis(Vector3.RIGHT,.21*(1.-level)-.035*kick)*Basis(Vector3.BACK,-.52*(1.-level))
		var anchor=head+Vector3(-.099,.029 if male else .01,.197)
		var x=anchor.x+.07-.027*reload_pose-.044*(1.-level)
		var y=lerpf(head.y-.27,anchor.y-.079,level)
		var z=pos(14).z+sqrt(maxf(.001,pow(reach(14)-.006,2)-pow(x-pos(14).x,2)-pow(y-pos(14).y,2)))
		var wrist=Vector3(x,y,z-.018*(1.-draw))
		var grip=wrist+axis*Vector3(-(.041 if male else .038),.018,grip_len-.026)
		item.transform=Transform3D(axis*Basis(Vector3.BACK,Vector3.UP,Vector3.LEFT),grip)
		var depth=lerpf(.223,grip.z-anchor.z,draw)
		var refpoint=grip+axis*Vector3(-.05,.06,-grip_len)-pos(37)
		depth=maxf(depth,refpoint.dot(axis.z)-sqrt(maxf(0.,pow(reach(37)-.012,2)-refpoint.slide(axis.z).length_squared())))
		var reset=ramp(.80,.91)
		var dist=lerpf(depth,.223,flick*(1.-reset))
		to_hand=grip+axis*Vector3(-.027,.06,-dist)
		aim_dir=axis.z
		var anchor_hand=grip+axis*Vector3(-.027,.06,-depth)
		var follow=window(.218,.279,.307,.48)
		anchor_hand=anchor_hand.lerp(anchor+Vector3(-.024,.012,-.112),follow)
		anchor_hand+=Vector3(-.196,-.202,-.055)*window(.295,.453,.455,.61)
		wrist_r=anchor_hand-axis*Vector3(.03,.016,grip_len+.012)
		rotation=axis*r
		pole=Vector3(-1.73,-.17-.21*(1.-level),-.92+1.28*(1.-level)+1.16*window(.0,.06,.139,.216))
		curl=.98-.69*window(.219,.264,.49,.60)
		solve(true,wrist,Vector3(1,-.68,0),axis*l,1.05)
		string_pose(item,dist)
	elif kind==1:
		item=get_item(ITEMS[1][index-3])
		var axis=Basis(Vector3.UP,-.036*reload_pose)*Basis(Vector3.RIGHT,.56*(1.-level)-.069*kick+.006*reload_pose)
		var stock=head+Vector3(-.135+.024*reload_pose,-.094-.046*(1.-level)-.01*reload_pose,(.178 if male else .166)-.010*kick+.034*(1.-level)+.011*reload_pose)
		var grip=stock+axis*Vector3(0,.027,.324)
		item.transform=Transform3D(axis*Basis(Vector3.LEFT,Vector3.BACK,Vector3.UP),grip)
		var support=grip+axis*Vector3( .069,-.056,.129-.037*reload_pose-grip_len-(.038 if male else .024)*(1.-level))
		solve(true,support,Vector3(1.85,-1,0),axis*Basis(Vector3.UP,-1.035)*Basis(Vector3.BACK,Vector3.DOWN,Vector3.RIGHT),.32)
		bolt(item)
		to_hand=grip+axis*Vector3(0,.055,.049+.30*release)
		aim_dir=axis.z
		wrist_r=grip+axis*Vector3(-.04,-.075,-grip_len+(.004 if male else .012))
		var swing=1.48-.73*window(.278,.362,.45,.542)-2.09*window(.45,.542,.58,.707)
		var hinge=Vector3(.072,-.155,.017)
		var handle=hinge+Vector3(.023,.154*sin(swing),.154*cos(swing))
		rod(item,"Axle",hinge,hinge-Vector3(.05,0,0),.011,"d99d47")
		rod(item,"Lever",hinge,handle,.009,"a87c36")
		rod(item,"Knob",handle,handle+Vector3(.054,0,0),.014,"785028")
		var hook=item.transform*(handle+Vector3(.026,0,0))+axis*Vector3(-.01,.035,-grip_len)
		wrist_r=wrist_r.lerp(hook,cock)+axis*Vector3(-.102,.062,0)*sin(PI*ramp(.355,.448))
		rotation=axis*r.slerp(palm_down,cock)
		pole=Vector3(-1.76,-1,0)
		curl=.98-.63*window(.332,.385,.416,.45)-.49*window(.538,.568,.66,.74)
	else:
		powerful_cast(coil,drive,blast,settle)
		return
	var lift=sin(PI*carry)
	hand_pos=ammo.lerp(to_hand,carry)+Vector3(-.323 if bow else -.255,.041,.206)*lift
	ammo_dir=Vector3(-.82,-1.,.42).normalized().slerp(aim_dir,smoothstep(.125,.89,carry))
	var pick_rotation=Basis(Vector3.RIGHT,.85*(1.-carry))*r
	if not bow:pick_rotation=pick_rotation.slerp(Basis(Vector3.UP,.29)*Basis(Vector3.RIGHT,.32)*palm_down,carry)
	var pad=Vector3(-.116,-.052,.051) if male else Vector3(-.099,-.043,.045)
	var offset=pick_rotation*pad
	var take=hand_pos-offset+Vector3(-.004,.001,-.003)*(0. if bow else carry)
	var reach_out=sin(PI*ramp(load_start,pickup))
	var carry_weight=ramp(load_start,pickup)*(1.-ramp(seat,1.))
	wrist_r=wrist_r.lerp(take,carry_weight)+Vector3(-.162,-.052,.032)*reach_out
	if not bow:wrist_r+=Vector3(-.125,.056,0)*sin(PI*ramp(seat,1.))
	rotation=rotation.slerp(pick_rotation,carry_weight)
	var route=(wrist_r-pos(37)).normalized()
	var sweep=Vector3(-1.24,-.34,-.42+.86*smoothstep(.54,.92,carry))+Vector3(0,-.53,0)*smoothstep(.32,.95,route.z)
	pole=pole.lerp(sweep.normalized(),carry_weight)
	var free=window(.259,.377,.922,.997) if bow else window(.321,.417,.925,.995)
	var offset_local=Vector3(-grip_len-.009,-.032,.017).lerp(pad,pinch)
	var relaxed=align_hand(wrist_r,pole,rotation,offset_local,free*.91)
	solve(false,relaxed[0],pole,relaxed[1],curl)
	if carried:
		var inv=item.transform.affine_inverse()
		projectile(item,inv*hand_pos,inv.basis*ammo_dir,(.83 if bow else .51)*smoothstep(-.018,.355,carry))


func projectile(obj,base,axis,length):
	# ProjectileSystem takes over on the release tick.
	var visible=loaded or carried
	var end=base+axis*length
	rod(obj,"Shaft",base,end,.0045,"b77c42")
	rod(obj,"Tip",end,end+axis*.04,.009,"c4dbd3")
	var side=axis.cross(Vector3.UP if absf(axis.y)<.86 else Vector3.RIGHT).normalized()
	for k in [-1,1]:
		rod(obj,"Vane"+str(k),base+axis*.024+side*.012*k,base+axis*.103,.007,"e0bf77")
	for key in ["Shaft","Tip","Vane1","Vane-1"]:obj.get_node(key).visible=visible


func powerful_cast(coil,drive,blast,settle):
	var lock=sin(PI*ramp(.18,.53))
	var shock=sin(PI*ramp(.55,.72))
	var left_ready=pos(14)+Vector3(-.16,-.16,.29)
	var right_ready=pos(37)+Vector3(.098,-.18,.28)
	var chamber=pos(37)+Vector3(-.139,.265,.207)
	var guard=pos(14)+Vector3(-.11,.045,.392)
	var left=left_ready.lerp(guard,coil).lerp(pos(14)+Vector3(.356,-.135,.064),drive)
	var punch=pos(37)+Vector3(.065,.045,.0)
	punch.z+=reach(37)-.017-.07*shock
	var right=right_ready.lerp(chamber,coil).lerp(punch,drive)
	right+=Vector3(-.085,.055,.026)*lock
	var a=Basis(Vector3.UP,Vector3.FORWARD,Vector3.LEFT)
	var b=Basis(Vector3.DOWN,Vector3.FORWARD,Vector3.RIGHT)
	solve(true,left,Vector3(.18,-1.,-.62),Basis(Vector3.UP,-.52*coil)*Basis(Vector3.RIGHT,.53*(1.-coil))*a,.42+.48*drive-.29*coil)
	solve(false,right,Vector3(-.94,-.51,-.14),Basis(Vector3.UP,.9*coil)*Basis(Vector3.RIGHT,.51*(1.-drive)+.27*coil)*b,.6-.38*coil-.51*drive)
	if phase>.462 and phase<.54:
		if not plume:
			plume=preload("plume.gd").new()
			rig.add_child(plume)
			for part in plume.get_children(): track(part)
		plume.pose(phase,pos(39))
# Keep a contact point fixed while the forearm takes up wrist rotation.


func align_hand(target,pole,hand,offset,amount):
	var contact=target+hand*offset
	var upper=pos(37)
	var l1=rig.get_bone_pose_position(38).length()
	var l2=rig.get_bone_pose_position(39).length()
	var basis=hand
	var wrist=target
	for it in 6:
		var v=wrist-upper
		var axis=v.normalized()
		var d=clampf(v.length(),absf(l1-l2)+.001,l1+l2-.001)
		var x=(d*d+l1*l1-l2*l2)/(2*d)
		var elbow=upper+axis*x+pole.slide(axis).normalized()*sqrt(maxf(0.,l1*l1-x*x))
		var aim=(wrist-elbow).normalized()
		var angle=acos(clampf((-hand.x).dot(aim),-1.,1.))
		var follow=amount*maxf(0.,1.-.39/maxf(.001,angle))
		var delta=Quaternion.IDENTITY.slerp(Quaternion(-hand.x,aim),follow)
		basis=Basis(delta)*hand
		wrist=contact-basis*offset
	return [wrist,basis]
