extends TestCase
## FadePrewarm: the shaders a view fade switches bodies to are kept for the
## run (a copy of each material in each mode a fade gives it), once per key.


func test_an_opaque_part_is_kept_opaque_and_alpha() -> void:
	var modes := FadePrewarm.fade_modes(BaseMaterial3D.TRANSPARENCY_DISABLED)
	assert_eq(modes.size(), 2)
	assert_eq(modes[0], BaseMaterial3D.TRANSPARENCY_DISABLED)
	assert_eq(modes[1], BaseMaterial3D.TRANSPARENCY_ALPHA)


func test_a_see_through_part_keeps_only_its_own_mode() -> void:
	for own: BaseMaterial3D.Transparency in [BaseMaterial3D.TRANSPARENCY_ALPHA,
			BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR]:
		var modes := FadePrewarm.fade_modes(own)
		assert_eq(modes.size(), 1, "a fade doesn't change it")
		assert_eq(modes[0], own)


func test_keeps_a_copy_per_mode_once_per_key() -> void:
	var key := "test:%d" % Time.get_ticks_usec()
	var opaque := StandardMaterial3D.new()
	opaque.albedo_color = Color(0.4, 0.3, 0.5)
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var before := FadePrewarm.kept_count()
	assert_false(FadePrewarm.is_kept(key))
	assert_true(FadePrewarm.keep(key, [opaque, glass, null]))
	assert_true(FadePrewarm.is_kept(key))
	assert_eq(FadePrewarm.kept_count(), before + 3, "opaque twice, the glass once, null skipped")
	assert_false(FadePrewarm.keep(key, [opaque]), "a key is kept once")
	assert_eq(FadePrewarm.kept_count(), before + 3)


func test_copies_leave_the_originals_alone() -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.2, 0.6, 0.3, 1.0)
	FadePrewarm.keep("test_originals:%d" % Time.get_ticks_usec(), [m])
	assert_eq(m.transparency, BaseMaterial3D.TRANSPARENCY_DISABLED)
	assert_eq(m.albedo_color, Color(0.2, 0.6, 0.3, 1.0))
