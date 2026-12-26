class_name EnemyLook
extends RefCounted
## How an enemy kind looks (client only): placeholder low-poly parts built in
## code on the enemy's model, and how they move during a swing. One script per
## kind, game/enemy/looks/<kind>_look.gd (extends EnemyLook), picked by the
## enemy's kind; a kind without one looks like a Husk. Cosmetic only: hits use
## Enemy.BODY_RADIUS / BODY_HEIGHT and the [attack] hitbox whatever the look.
##
## Enemy owns the shared parts and effects: `body` (the capsule, base_color()),
## `body_pivot` (tilts when staggered, lies down when dead), `model` (turns with
## the enemy's yaw), the eyes and the club from enemy.tscn (hidden unless the
## look shows them), the name label.
##
## Tint: every material made with material() / add_box() (and the capsule's,
## the eyes' and the club's, which Enemy registers with tint_material()) shows
## the red windup telegraph, the white hit flash and the dead grey: Enemy calls
## apply_tint() every frame after pose(). A look that animates a part's own
## colour (the Cragmaw's hot fists, the Seer's orb glow) sets it with
## set_base_color() / set_base_emission(), never on the material itself, so the
## tint goes on top of it.

## The windup telegraph: every part glows toward this colour as the swing winds up.
const TELEGRAPH_COLOR := Color(1.0, 0.15, 0.05)
## Every part's colour (and emissive parts' glow) during a hit flash.
const HIT_COLOR := Color(1.0, 1.0, 1.0)
## Every part's colour while dead; emissive parts stop glowing.
const DEAD_COLOR := Color(0.25, 0.25, 0.27)


## One tinted material and the colours the look wants it to have untinted.
class TintedMaterial:
	var material: StandardMaterial3D
	var albedo: Color
	var emission: Color
	var energy: float
	## Its own transparency mode (a view fade switches an opaque one to alpha).
	var transparency: BaseMaterial3D.Transparency
	## The glow last given to it by apply_tint().
	var shown_energy: float

## Turns with its yaw. Scale it for a bigger or smaller kind.
var model: Node3D
## Child of model at half the body height: tilts when staggered, lies down when dead.
var body_pivot: Node3D
## The capsule (radius 0.5, height 2.2, centered on body_pivot).
var body: MeshInstance3D
## The Husk's club (body_pivot/ClubPivot/Club): hidden unless the look shows it.
var club_pivot: Node3D
## The glowing eyes (body_pivot/Eyes), shown by default.
var eyes: MeshInstance3D
var params: EnemyParams

var _tinted: Array[TintedMaterial] = []
## What apply_tint() last showed: the same again only needs the glows that
## changed (rewriting every material of every creature each frame is slow).
## Cleared whenever a part's own colour changes.
var _shown_tint: Array = []


## The look for an enemy kind: looks/<kind>_look.gd, else the Husk's.
static func for_kind(kind: String) -> EnemyLook:
	var path := "res://game/enemy/looks/%s_look.gd" % kind
	if not ResourceLoader.exists(path):
		path = "res://game/enemy/looks/husk_look.gd"
	var script: GDScript = load(path)
	return script.new()


## Adds the kind's parts (meshes under model / body_pivot). Called once, when
## the enemy enters the client's tree; the fields above are set by then.
func build() -> void:
	pass


## The body's color when it isn't telegraphing, flashing or dead.
func base_color() -> Color:
	return Color(0.42, 0.3, 0.48)


## Height of the name label over its feet (m).
func label_height() -> float:
	return 2.7


## Lays the body down while dead (body_pivot is reset when alive). Default:
## on its back, for an upright body.
func dead_pose() -> void:
	body_pivot.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
	body_pivot.position.y = Enemy.BODY_RADIUS


## Poses the parts. attack_tick: ticks since its swing started (fractional, for
## smooth swings), -1 when not swinging; never called while dead.
func pose(_attack_tick: float) -> void:
	pass


## Client: one of its zone casts (`zone_kind`) landed `age` seconds ago (a late
## copy can arrive part-way through) at `at` (the zone's place). Default:
## nothing to show.
func zone_cast_seen(_zone_kind: String, _age: float, _at := Vector3.ZERO) -> void:
	pass


# --- Helpers for pose() ---

## 0..1 through the windup (0 when not winding up).
func windup_fraction(attack_tick: float) -> float:
	var windup := float(params.attack.windup_ticks)
	if attack_tick < 0.0 or attack_tick >= windup:
		return 0.0
	return attack_tick / maxf(windup, 1.0)


## 0..1 through the hit window (the strike), -1 outside it.
func strike_fraction(attack_tick: float) -> float:
	var a := params.attack
	var start := float(a.windup_ticks)
	if attack_tick < start or attack_tick >= start + a.active_ticks:
		return -1.0
	return (attack_tick - start) / maxf(a.active_ticks, 1.0)


## 0..1 through the recovery, -1 outside it.
func recovery_fraction(attack_tick: float) -> float:
	var a := params.attack
	var start := float(a.windup_ticks + a.active_ticks)
	if attack_tick < start:
		return -1.0
	return clampf((attack_tick - start) / maxf(a.recovery_ticks, 1.0), 0.0, 1.0)


## A flat-shaded material for placeholder parts, tinted with the body (telegraph,
## hit flash, dead).
func material(color: Color, emission := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	tint_material(m)
	return m


## A box part added under parent at position, rotated by rotation (radians).
func add_box(parent: Node3D, size: Vector3, position: Vector3, color: Color,
		rotation := Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material(color)
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = position
	part.rotation = rotation
	parent.add_child(part)
	return part


# --- Tint (telegraph, hit flash, dead) ---

## Tints m with the body from now on; its current colours are its untinted ones.
## Twice is harmless (the Seer's robe shares the capsule's material).
func tint_material(m: StandardMaterial3D) -> void:
	if _entry(m) != null:
		return
	var t := TintedMaterial.new()
	t.material = m
	t.albedo = m.albedo_color
	t.emission = m.emission
	t.energy = m.emission_energy_multiplier
	t.transparency = m.transparency
	_tinted.append(t)
	_shown_tint = []


## The materials tint_material() took, in order.
func tinted_materials() -> Array[StandardMaterial3D]:
	var out: Array[StandardMaterial3D] = []
	for t in _tinted:
		out.append(t.material)
	return out


## A look's own colour for a tinted part (shown as is when nothing tints it).
func set_base_color(m: StandardMaterial3D, albedo: Color) -> void:
	var t := _entry(m)
	if t != null and t.albedo != albedo:
		t.albedo = albedo
		_shown_tint = []


## A look's own glow for a tinted part (the material needs emission_enabled
## from the start: switching it on later compiles a shader mid-fight).
func set_base_emission(m: StandardMaterial3D, color: Color, energy: float) -> void:
	var t := _entry(m)
	if t != null:
		if t.emission != color:
			t.emission = color
			_shown_tint = []
		t.energy = energy


## Colours every tinted material: telegraph 0..1 through the windup, flash
## during a hit flash, dead. `alpha` (a view fade, ViewFade) multiplies each
## part's own alpha and leaves its colour to the tint.
func apply_tint(telegraph: float, flash: bool, dead: bool, alpha := 1.0) -> void:
	var tint := [telegraph, flash, dead, alpha]
	if tint == _shown_tint:
		for t in _tinted:
			if t.energy != t.shown_energy and not dead and t.material.emission_enabled:
				t.material.emission_energy_multiplier = t.energy
				t.shown_energy = t.energy
		return
	_shown_tint = tint
	for t in _tinted:
		var color := tinted_albedo(t.albedo, telegraph, flash, dead)
		color.a = t.albedo.a * alpha
		t.material.albedo_color = color
		var mode := faded_transparency(t.transparency, alpha)
		if t.material.transparency != mode:
			t.material.transparency = mode
		if t.material.emission_enabled:
			t.material.emission = tinted_emission(t.emission, telegraph, flash)
			t.material.emission_energy_multiplier = 0.0 if dead else t.energy
			t.shown_energy = t.energy


## A part's transparency mode at a view fade's `alpha`: its own, or alpha
## blending while an opaque part is faded. Pure.
static func faded_transparency(own: BaseMaterial3D.Transparency,
		alpha: float) -> BaseMaterial3D.Transparency:
	if alpha < 1.0 and own == BaseMaterial3D.TRANSPARENCY_DISABLED:
		return BaseMaterial3D.TRANSPARENCY_ALPHA
	return own


## A part's colour: dead grey, else the hit flash's white, else its own colour
## glowing toward the telegraph red by telegraph (0..1). Pure.
static func tinted_albedo(base: Color, telegraph: float, flash: bool, dead: bool) -> Color:
	if dead:
		return DEAD_COLOR
	if flash:
		return HIT_COLOR
	return base.lerp(TELEGRAPH_COLOR, clampf(telegraph, 0.0, 1.0))


## An emissive part's glow colour: white in a hit flash, else its own toward the
## telegraph red (its energy is its own; none while dead). Pure.
static func tinted_emission(base: Color, telegraph: float, flash: bool) -> Color:
	if flash:
		return HIT_COLOR
	return base.lerp(TELEGRAPH_COLOR, clampf(telegraph, 0.0, 1.0))


func _entry(m: StandardMaterial3D) -> TintedMaterial:
	for t in _tinted:
		if t.material == m:
			return t
	return null
