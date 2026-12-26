extends TestCase
## Enemy looks' tint (EnemyLook.apply_tint): the windup telegraph, hit flash and
## dead grey reach every part a look builds, not just the capsule, and a look's
## own part colours (the Cragmaw's hot fists, the Seer's orb) combine with it.

const KINDS := ["husk", "dummy", "thorn", "seer", "crag", "warden"]

var _model: Node3D


func test_albedo_mix() -> void:
	var base := Color(0.2, 0.4, 0.6)
	assert_eq(EnemyLook.tinted_albedo(base, 0.0, false, false), base, "untinted at rest")
	assert_true(EnemyLook.tinted_albedo(base, 1.0, false, false).is_equal_approx(
			EnemyLook.TELEGRAPH_COLOR), "full telegraph at the end of the windup")
	var half := EnemyLook.tinted_albedo(base, 0.5, false, false)
	assert_almost(half.r, lerpf(base.r, EnemyLook.TELEGRAPH_COLOR.r, 0.5))
	assert_almost(half.b, lerpf(base.b, EnemyLook.TELEGRAPH_COLOR.b, 0.5))
	assert_true(EnemyLook.tinted_albedo(base, 3.0, false, false).is_equal_approx(
			EnemyLook.TELEGRAPH_COLOR), "clamped")
	assert_eq(EnemyLook.tinted_albedo(base, 0.5, true, false), EnemyLook.HIT_COLOR,
			"a flash beats the telegraph")
	assert_eq(EnemyLook.tinted_albedo(base, 0.5, true, true), EnemyLook.DEAD_COLOR,
			"dead beats everything")


func test_emission_mix() -> void:
	var glow := Color(1.0, 0.7, 0.2)
	assert_eq(EnemyLook.tinted_emission(glow, 0.0, false), glow)
	assert_true(EnemyLook.tinted_emission(glow, 1.0, false).is_equal_approx(
			EnemyLook.TELEGRAPH_COLOR))
	assert_eq(EnemyLook.tinted_emission(glow, 0.3, true), EnemyLook.HIT_COLOR)


func test_every_kind_tints_every_part() -> void:
	for kind: String in KINDS:
		var look := _built(kind)
		var parts := _materials_under(_model)
		var tinted := look.tinted_materials()
		assert_true(tinted.size() >= 3, "%s: capsule, eyes and club at least" % kind)
		for m in parts:
			assert_true(tinted.has(m), "%s: every part's material is tinted" % kind)
		look.apply_tint(1.0, false, false)
		for m in tinted:
			assert_true(m.albedo_color.r > m.albedo_color.g + 0.3,
					"%s: red at the end of the windup" % kind)
		look.apply_tint(0.0, true, false)
		for m in tinted:
			assert_eq(m.albedo_color, EnemyLook.HIT_COLOR, "%s: white in a hit flash" % kind)
		look.apply_tint(0.0, false, true)
		for m in tinted:
			assert_eq(m.albedo_color, EnemyLook.DEAD_COLOR, "%s: grey when dead" % kind)
			if m.emission_enabled:
				assert_eq(m.emission_energy_multiplier, 0.0, "%s: no glow when dead" % kind)
		look.apply_tint(0.0, false, false)
		assert_eq((look.body.material_override as StandardMaterial3D).albedo_color,
				look.base_color(), "%s: back to its own colour" % kind)
		_model.free()


func test_crag_fists_heat_under_the_tint() -> void:
	var look := _built("crag")
	var fists: Array = look.get("_fist_materials")
	var fist: StandardMaterial3D = fists[0]
	look.pose(-1.0)
	look.apply_tint(0.0, false, false)
	var rest := fist.albedo_color
	assert_eq(fist.emission_energy_multiplier, 0.0, "cold at rest")
	assert_true(fist.emission_enabled, "emission stays on: no shader switch")
	# Into the strike: no telegraph left, but the fists are still hot.
	look.pose(look.params.attack.windup_ticks + 0.5)
	look.apply_tint(0.0, false, false)
	assert_true(fist.emission_energy_multiplier > 0.0, "the fists glow in the strike")
	assert_true(fist.albedo_color.r > rest.r, "and look hot")
	look.apply_tint(0.0, true, false)
	assert_eq(fist.albedo_color, EnemyLook.HIT_COLOR, "the flash still shows on a hot fist")
	assert_eq(fist.emission, EnemyLook.HIT_COLOR)
	_model.free()


func test_a_view_fade_multiplies_alpha_and_keeps_the_tint() -> void:
	for kind: String in KINDS:
		var look := _built(kind)
		var body := look.body.material_override as StandardMaterial3D
		look.apply_tint(1.0, false, false, 0.4)
		assert_almost(body.albedo_color.a, 0.4, 0.0001, "%s: faded" % kind)
		assert_true(Color(body.albedo_color, 1.0).is_equal_approx(EnemyLook.TELEGRAPH_COLOR),
				"%s: still telegraphing" % kind)
		assert_eq(body.transparency, BaseMaterial3D.TRANSPARENCY_ALPHA, "%s: blended" % kind)
		for m in look.tinted_materials():
			assert_true(m.albedo_color.a <= 0.4001, "%s: every part fades" % kind)
		look.apply_tint(0.0, false, true, 0.5)
		assert_true(Color(body.albedo_color, 1.0).is_equal_approx(EnemyLook.DEAD_COLOR),
				"%s: dead grey under a fade" % kind)
		look.apply_tint(0.0, false, false)
		assert_eq(body.albedo_color, look.base_color(), "%s: shown again" % kind)
		assert_eq(body.transparency, BaseMaterial3D.TRANSPARENCY_DISABLED, "%s: opaque again" % kind)
		_model.free()


func test_faded_transparency_keeps_a_parts_own_mode() -> void:
	assert_eq(EnemyLook.faded_transparency(BaseMaterial3D.TRANSPARENCY_DISABLED, 1.0),
			BaseMaterial3D.TRANSPARENCY_DISABLED)
	assert_eq(EnemyLook.faded_transparency(BaseMaterial3D.TRANSPARENCY_DISABLED, 0.5),
			BaseMaterial3D.TRANSPARENCY_ALPHA)
	assert_eq(EnemyLook.faded_transparency(BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR, 0.5),
			BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR, "a part's own mode stays")


## A kind's look built on a stand-in of enemy.tscn's nodes, registered the way
## Enemy._ready does it.
func _built(kind: String) -> EnemyLook:
	var look := EnemyLook.for_kind(kind)
	_model = Node3D.new()
	var pivot := Node3D.new()
	_model.add_child(pivot)
	var body := MeshInstance3D.new()
	body.mesh = CapsuleMesh.new()
	var body_material := StandardMaterial3D.new()
	body_material.albedo_color = look.base_color()
	body.material_override = body_material
	pivot.add_child(body)
	var club_pivot := Node3D.new()
	pivot.add_child(club_pivot)
	var club := MeshInstance3D.new()
	club.mesh = BoxMesh.new()
	club.material_override = StandardMaterial3D.new()
	club_pivot.add_child(club)
	var eyes := MeshInstance3D.new()
	eyes.mesh = BoxMesh.new()
	var eye_material := StandardMaterial3D.new()
	eye_material.emission_enabled = true
	eye_material.emission = Color(1.0, 0.7, 0.2)
	eyes.material_override = eye_material
	pivot.add_child(eyes)
	look.model = _model
	look.body_pivot = pivot
	look.body = body
	look.club_pivot = club_pivot
	look.eyes = eyes
	look.params = _params()
	look.tint_material(body_material)
	look.tint_material(eye_material)
	look.tint_material(club.material_override)
	look.build()
	return look


func _params() -> EnemyParams:
	var p := EnemyParams.new()
	p.attack = AttackParams.new()
	p.attack.windup_ticks = 30
	p.attack.active_ticks = 6
	p.attack.recovery_ticks = 30
	return p


## Every StandardMaterial3D drawn under node: overrides and meshes' own.
func _materials_under(node: Node) -> Array[StandardMaterial3D]:
	var out: Array[StandardMaterial3D] = []
	if node is MeshInstance3D:
		var part := node as MeshInstance3D
		var m: Material = part.material_override
		if m == null and part.mesh != null:
			m = part.mesh.surface_get_material(0)
		if m is StandardMaterial3D and not out.has(m):
			out.append(m)
	for child in node.get_children():
		for m in _materials_under(child):
			if not out.has(m):
				out.append(m)
	return out


func test_showing_the_same_tint_again_still_follows_the_glow() -> void:
	var look := EnemyLook.new()
	var m := look.material(Color.RED, 2.0)
	look.apply_tint(0.0, false, false)
	look.set_base_emission(m, Color.RED, 5.0)
	look.apply_tint(0.0, false, false)
	assert_almost(m.emission_energy_multiplier, 5.0, 0.001, "a glow that brightens")
	look.set_base_color(m, Color.BLUE)
	look.apply_tint(0.0, false, false)
	assert_eq(m.albedo_color, Color.BLUE, "a new colour of its own")
	look.apply_tint(0.0, true, false)
	assert_eq(m.albedo_color, EnemyLook.HIT_COLOR)
	look.apply_tint(0.0, false, false)
	assert_eq(m.albedo_color, Color.BLUE, "back after the flash")
	look.apply_tint(0.0, false, true)
	look.set_base_emission(m, Color.RED, 3.0)
	look.apply_tint(0.0, false, true)
	assert_almost(m.emission_energy_multiplier, 0.0, 0.001, "nothing glows on a dead body")
