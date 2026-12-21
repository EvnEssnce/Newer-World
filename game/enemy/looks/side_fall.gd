extends RefCounted
## How a four-legged body of Astra's (the Emberhart, the Thornling) dies: it
## tips over onto its side, never leaving the ground, and its limbs settle on
## it. Drawing only; its maths needs no scene, so it is tested headless
## (tests/test_side_fall.gd).
##
## Astra's leg pieces (thigh, shin, hoof) are siblings, not a chain: each leg
## is turned as one rigid piece about its hip, so it can't come apart. Every
## frame the body is set down so its lowest point just touches the ground.
## The ground is flat at the height the body stood on.

## The body lies flat this far over (radians).
const LYING := PI / 2.0
## How much of its chest height its hooves slide out as it tips: 0 = planted
## (it ends up a chest height to the side), 1 = its chest drops straight down.
const SLIDE := 0.5
## The most a lying leg sinks toward the ground about its hip (radians), and
## how far each leg swings fore or aft so the pair don't lie in one another.
const LEG_SINK := 1.0
const LEG_SPLAY: Array[float] = [0.2, -0.12, -0.2, 0.12]
## The most a head sinks toward the ground (radians), and the share of a
## twisting head's turn that its neck takes (the rest is at the skull).
const HEAD_SINK := 0.7
const NECK_SHARE := 0.35
## Halvings when looking for the turn that just touches the ground.
const STEPS := 9

## Mesh -> its convex hull's points (its lowest point at any turn is one of them).
static var _hulls := {}

## [node, points] of the body: what it rests on (not the head or the legs).
var _body: Array = []
## Four of [[node, points] x3], from the hip down.
var _legs: Array = []
## [node, points] of the neck and what's on it, and the head on the neck (or null).
var _head: Array = []
## The part of _head kept out of the ground: the skull and its antlers when it
## has one (the neck's fur may sink in), else all of it.
var _crown: Array = []
var _neck: Node3D
var _skull: Node3D
var _visual: Node3D
var _chest_height := 0.0
## How far (m) thorns and fur sink into the ground.
var _sink := 0.0
## Every part -> its own transform as it died.
var _rest := {}


## `visual`: Astra's model, its meshes named Chest, `neck` (under it, with
## `skull` on it, "" = none) and <leg_parts[0..2]><0..3> for the legs.
func _init(visual: Node3D, chest_height: float, sink: float, leg_parts: Array[String],
		neck: String, skull := "") -> void:
	_visual = visual
	_chest_height = chest_height
	_sink = sink
	_neck = visual.find_child(neck, true, false) as Node3D
	_skull = visual.find_child(skull, true, false) as Node3D if skull != "" else null
	var leg_nodes := {}
	for i in 4:
		var leg: Array = []
		for part in leg_parts:
			var node := visual.find_child(part + str(i), true, false) as MeshInstance3D
			leg.append([node, hull(node.mesh)])
			leg_nodes[node] = true
		_legs.append(leg)
	for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or leg_nodes.has(mesh):
			continue
		var entry := [mesh, hull(mesh.mesh)]
		if mesh == _neck or _neck.is_ancestor_of(mesh):
			_head.append(entry)
			if _skull == null or mesh == _skull or _skull.is_ancestor_of(mesh):
				_crown.append(entry)
		else:
			_body.append(entry)


## Remembers the pose it died in; call before the first apply().
func begin() -> void:
	_rest.clear()
	for entry: Array in _all_parts():
		_rest[entry[0]] = (entry[0] as Node3D).transform


## Puts every part back as it died (a respawn).
func end() -> void:
	for node: Node3D in _rest:
		node.transform = _rest[node]
	_rest.clear()


## Poses it `fall` of the way over (0 standing .. 1 on its side, a little past
## in the bounce), its limbs `slack` (0..1) of the way to the ground. Returns
## the model's place: from its own space (feet at the origin) to the ground's.
func apply(fall: float, slack: float) -> Transform3D:
	for node: Node3D in _rest:
		node.transform = _rest[node]
	var turn := LYING * fall
	var place := Transform3D(Basis(Vector3.BACK, turn),
			Vector3(_chest_height * SLIDE * sin(turn), 0.0, 0.0))
	var low := _lowest(_body, place)
	for leg: Array in _legs:
		low = minf(low, _lowest(leg, place))
	place.origin.y = -low - _sink * clampf(fall, 0.0, 1.0)
	_settle_head(place, turn, slack)
	if slack > 0.0:
		for i in _legs.size():
			_settle_leg(_legs[i], place, slack, LEG_SPLAY[i])
	return place


## The lowest point of the whole body at `place` (m over the ground).
func lowest(place: Transform3D) -> float:
	return _lowest(_all_parts(), place)


## The head: while it would go into the ground (antlers), it turns back
## upright just enough to rest on it; one clear of the ground sinks to it.
func _settle_head(place: Transform3D, turn: float, slack: float) -> void:
	if _lowest(_crown, place) < 0.0:
		var enough := _least(func(amount: float) -> bool:
			_twist_head(place, -turn * amount)
			return _lowest(_crown, place) >= 0.0)
		_twist_head(place, -turn * enough)
	elif slack > 0.0:
		var hinge := place * _to_visual(_neck)
		var out := (place * _to_visual(_head[0][0])) * _middle(_head[0][1]) - hinge.origin
		var axis := out.cross(Vector3.DOWN)
		if axis.length_squared() < 0.0001:
			return
		axis = axis.normalized()
		var sink := _least(func(amount: float) -> bool:
			_turn_about([_neck], place, hinge.origin, Basis(axis, HEAD_SINK * amount))
			return _lowest(_crown, place) <= 0.0)
		_turn_about([_neck], place, hinge.origin, Basis(axis, HEAD_SINK * sink * slack))


## Turns the neck and the skull by `angle` in all about the body's length.
func _twist_head(place: Transform3D, angle: float) -> void:
	var share := NECK_SHARE if _skull else 1.0
	_neck.transform = _rest[_neck]
	_turn_about([_neck], place, (place * _to_visual(_neck)).origin, Basis(Vector3.BACK, angle * share))
	if _skull:
		_skull.transform = _rest[_skull]
		_turn_about([_skull], place, (place * _to_visual(_skull)).origin,
				Basis(Vector3.BACK, angle * (1.0 - share)))


## A lying leg sinks about its hip until its hoof touches the ground, in one piece.
func _settle_leg(leg: Array, place: Transform3D, slack: float, splay: float) -> void:
	var nodes: Array = [leg[0][0], leg[1][0], leg[2][0]]
	var hip := (place * _to_visual(nodes[0])).origin
	var foot: Array = [leg[2]]
	var spread := Basis(Vector3.UP, splay * slack)
	var sink := _least(func(amount: float) -> bool:
		_turn_about(nodes, place, hip, spread * Basis(Vector3.BACK, -LEG_SINK * amount))
		return _lowest(foot, place) <= 0.0)
	_turn_about(nodes, place, hip, spread * Basis(Vector3.BACK, -LEG_SINK * sink * slack))


## Sets sibling `nodes` to their rest pose turned by `turned` about `hinge`
## (both in the ground's space).
func _turn_about(nodes: Array, place: Transform3D, hinge: Vector3, turned: Basis) -> void:
	var parent := place * _to_visual(nodes[0].get_parent())
	var about := Transform3D(Basis.IDENTITY, hinge) * Transform3D(turned, Vector3.ZERO) \
			* Transform3D(Basis.IDENTITY, -hinge)
	var local := parent.affine_inverse() * about * parent
	for node: Node3D in nodes:
		node.transform = local * (_rest[node] as Transform3D)


## The least amount 0..1 for which `reached` holds, supposing it keeps holding
## past it; 1 when it never does.
static func _least(reached: Callable) -> float:
	if reached.call(0.0):
		return 0.0
	var under := 0.0
	var over := 1.0
	for i in STEPS:
		var middle := (under + over) / 2.0
		if reached.call(middle):
			over = middle
		else:
			under = middle
	return over


func _all_parts() -> Array:
	var out := _body + _head
	for leg: Array in _legs:
		out += leg
	return out


func _lowest(parts: Array, place: Transform3D) -> float:
	var low := INF
	for part: Array in parts:
		for point: Vector3 in place * _to_visual(part[0]) * (part[1] as PackedVector3Array):
			low = minf(low, point.y)
	return low


## From `node`'s space to the model's.
func _to_visual(node: Node3D) -> Transform3D:
	var out := Transform3D.IDENTITY
	while node != null and node != _visual:
		out = node.transform * out
		node = node.get_parent() as Node3D
	return out


static func _middle(points: PackedVector3Array) -> Vector3:
	var sum := Vector3.ZERO
	for point in points:
		sum += point
	return sum / maxf(points.size(), 1.0)


## The corners of a mesh's convex hull, worked out once per mesh.
static func hull(mesh: Mesh) -> PackedVector3Array:
	if not _hulls.has(mesh):
		_hulls[mesh] = mesh.create_convex_shape(true, false).points
	return _hulls[mesh]
