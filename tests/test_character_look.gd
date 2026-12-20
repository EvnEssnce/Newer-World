extends TestCase
## CharacterModel's materials (client drawing only): the code's flat colours
## by default, or the model's own materials (data/graphics.cfg [character]
## own_materials: an artist's textured model) in copies per body that the
## player's hit/parry/armour colours tint and the view fade fades.


func test_tint_multiplies() -> void:
	var own := Color(0.5, 0.8, 0.2, 1.0)
	assert_eq(CharacterModel.tinted(own, Color.WHITE), own, "white leaves it as made")
	var red := CharacterModel.tinted(own, Color(1.0, 0.5, 0.0, 0.4))
	assert_almost(red.r, 0.5)
	assert_almost(red.g, 0.4)
	assert_almost(red.b, 0.0)
	assert_almost(red.a, 0.4, 0.001, "the tint's alpha fades it")


func test_flat_colours_by_default() -> void:
	CharacterModel._own_materials = false
	var body := _built()
	var flat := StandardMaterial3D.new()
	var joints := StandardMaterial3D.new()
	body.set_materials(flat, joints)
	assert_false(body.shows_own_materials())
	assert_true(body.own_materials().is_empty())
	assert_true(body._surfaces.size() >= 2, "the Y Bot's surface and joints")
	for mesh: MeshInstance3D in body._surfaces:
		assert_true(mesh.material_override == flat or mesh.material_override == joints,
				mesh.name)
	body.show_look(Color.RED)  # nothing to tint: the flat materials carry it
	assert_eq(flat.albedo_color, Color.WHITE, "show_look leaves the flat ones")
	body.free()


func test_own_materials_are_copied_per_body() -> void:
	CharacterModel._own_materials = true
	var first := _built()
	var second := _built()
	first.set_materials(StandardMaterial3D.new(), StandardMaterial3D.new())
	second.set_materials(StandardMaterial3D.new(), StandardMaterial3D.new())
	assert_true(first.shows_own_materials())
	assert_false(first.own_materials().is_empty())
	for mesh: MeshInstance3D in first._surfaces:
		assert_eq(mesh.material_override, null, "%s: no flat override" % mesh.name)
	for i in first.own_materials().size():
		assert_true(first.own_materials()[i] != second.own_materials()[i],
				"each body tints its own copy")
	var made := first._surfaces[0].mesh.surface_get_material(0) as BaseMaterial3D
	var made_colour := made.albedo_color
	first.show_look(Color(1.0, 0.2, 0.2, 0.5), Vector2(0.8, 0.3))
	var copy := first.own_materials()[0]
	assert_almost(copy.albedo_color.g, first._own_albedo[0].g * 0.2)
	assert_almost(copy.albedo_color.a, first._own_albedo[0].a * 0.5)
	assert_eq(copy.transparency, BaseMaterial3D.TRANSPARENCY_ALPHA, "faded: alpha blending")
	assert_almost(copy.metallic, 0.8, 0.001, "armour's sheen")
	assert_eq(made.albedo_color, made_colour, "the imported material is untouched")
	assert_eq(second.own_materials()[0].albedo_color, second._own_albedo[0],
			"the other body is untouched")
	first.show_look(Color.WHITE)
	assert_eq(copy.albedo_color, first._own_albedo[0], "back as made")
	assert_eq(copy.transparency, first._own_modes[0], "back to its own mode")
	assert_almost(copy.metallic, first._own_sheen[0].x, 0.001, "its own metallic")
	first.free()
	second.free()
	CharacterModel._own_materials = false


func test_own_false_keeps_the_given_look() -> void:
	CharacterModel._own_materials = true
	var body := _built()
	var glow := StandardMaterial3D.new()
	body.set_materials(glow, glow, false)
	assert_false(body.shows_own_materials(), "the Ember Double keeps its glow")
	for mesh: MeshInstance3D in body._surfaces:
		assert_eq(mesh.material_override, glow, mesh.name)
	body.free()
	CharacterModel._own_materials = false


func _built() -> CharacterModel:
	var body := CharacterModel.new()
	body._ready()  # builds the model without a scene tree
	return body
