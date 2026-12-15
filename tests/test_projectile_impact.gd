extends TestCase
## ProjectileImpact: which end gives which burst, its size, the seeded spark
## directions, the curves; and ProjectileSystem.is_drawn (a late-confirmed own
## throw stays hidden instead of being drawn twice).


func _kind(visual := ProjectileParams.VISUAL_FEATHER, hits := true, impact := "auto") -> ProjectileParams:
	var p := ProjectileParams.new()
	p.id = "test"
	p.visual = visual
	p.hits = hits
	p.impact = impact
	p.hit_radius = 0.25
	p.length = 1.0
	p.release_height = 1.3
	return p


func test_styles_by_end() -> void:
	var p := _kind()
	assert_eq(ProjectileImpact.style_for(p, Projectile.END_HIT), ProjectileImpact.SPARK)
	assert_eq(ProjectileImpact.style_for(p, Projectile.END_WALL), ProjectileImpact.DUST)
	assert_eq(ProjectileImpact.style_for(p, Projectile.END_EXPIRED), ProjectileImpact.NONE)
	assert_eq(ProjectileImpact.style_for(p, Projectile.END_CAUGHT), ProjectileImpact.NONE)
	assert_eq(ProjectileImpact.style_for(p, ProjectileImpact.EVENT_BOUNCE), ProjectileImpact.BOUNCE)
	# A wave is the same: sparks on a target, dust on a wall.
	var wave := _kind(ProjectileParams.VISUAL_WAVE)
	assert_eq(ProjectileImpact.style_for(wave, Projectile.END_HIT), ProjectileImpact.SPARK)
	assert_eq(ProjectileImpact.style_for(wave, Projectile.END_WALL), ProjectileImpact.DUST)


func test_cosmetic_and_none_kinds_never_burst() -> void:
	for event in [Projectile.END_HIT, Projectile.END_WALL, ProjectileImpact.EVENT_BOUNCE]:
		assert_eq(ProjectileImpact.style_for(_kind(ProjectileParams.VISUAL_FEATHER, false), event),
				ProjectileImpact.NONE, "hits=false (knife_recall)")
		assert_eq(ProjectileImpact.style_for(_kind(ProjectileParams.VISUAL_FEATHER, true, "none"),
				event), ProjectileImpact.NONE, "impact none")


func test_override_forces_one_style() -> void:
	var dust := _kind(ProjectileParams.VISUAL_FEATHER, true, "dust")
	assert_eq(ProjectileImpact.style_for(dust, Projectile.END_HIT), ProjectileImpact.DUST)
	var spark := _kind(ProjectileParams.VISUAL_FEATHER, true, "spark")
	assert_eq(ProjectileImpact.style_for(spark, Projectile.END_WALL), ProjectileImpact.SPARK)


func test_validate_refuses_unknown_impact() -> void:
	var p := _kind()
	p.speed = 10.0
	assert_eq(p.validate(), "")
	p.impact = "boom"
	assert_true(not p.validate().is_empty())


func test_size_from_kind_clamped() -> void:
	var s := ProjectileImpact.Settings.new()
	s.size_per_hit_radius = 2.0
	s.size_per_length = 0.3
	s.min_size = 0.4
	s.max_size = 1.6
	var p := _kind()
	assert_almost(ProjectileImpact.size_for(p, s), 0.25 * 2.0 + 1.0 * 0.3)
	p.hit_radius = 0.0
	p.length = 0.1
	assert_almost(ProjectileImpact.size_for(p, s), 0.4, 0.001, "min")
	p.hit_radius = 5.0
	assert_almost(ProjectileImpact.size_for(p, s), 1.6, 0.001, "max")


func test_counts_durations_and_bounce_scale() -> void:
	var s := ProjectileImpact.Settings.new()
	s.spark_count = 8
	s.spark_duration = 0.3
	s.dust_duration = 0.5
	s.bounce_scale = 0.5
	assert_eq(ProjectileImpact.spark_count_for(ProjectileImpact.SPARK, s), 8)
	assert_eq(ProjectileImpact.spark_count_for(ProjectileImpact.DUST, s), 4)
	assert_eq(ProjectileImpact.spark_count_for(ProjectileImpact.BOUNCE, s), 4)
	assert_eq(ProjectileImpact.spark_count_for(ProjectileImpact.NONE, s), 0)
	assert_almost(ProjectileImpact.duration_for(ProjectileImpact.BOUNCE, s), 0.15)
	assert_almost(ProjectileImpact.duration_for(ProjectileImpact.DUST, s), 0.5)
	assert_almost(ProjectileImpact.scale_for(ProjectileImpact.BOUNCE, s), 0.5)
	assert_almost(ProjectileImpact.scale_for(ProjectileImpact.SPARK, s), 1.0)


func test_wave_bursts_on_the_ground() -> void:
	var wave := _kind(ProjectileParams.VISUAL_WAVE)
	assert_eq(ProjectileImpact.impact_point(wave, Vector3(1, 1.3, 2)), Vector3(1, 0, 2))
	assert_eq(ProjectileImpact.impact_point(_kind(), Vector3(1, 1.3, 2)), Vector3(1, 1.3, 2))


func test_spark_directions_seeded_and_in_the_cone() -> void:
	var axis := ProjectileImpact.away_from(Vector3(0, 0, -20))
	assert_true(axis.z > 0.8 and axis.y > 0.0, "back along the flight, leaning up")
	var spread := deg_to_rad(60.0)
	var a := ProjectileImpact.spark_directions(ProjectileImpact.seed_for(7, 0), 10, axis, spread)
	var b := ProjectileImpact.spark_directions(ProjectileImpact.seed_for(7, 0), 10, axis, spread)
	var c := ProjectileImpact.spark_directions(ProjectileImpact.seed_for(8, 0), 10, axis, spread)
	assert_eq(a.size(), 10)
	assert_eq(a, b, "same projectile, same sparks")
	assert_true(a != c, "another projectile, other sparks")
	assert_true(ProjectileImpact.seed_for(7, 0) != ProjectileImpact.seed_for(7, 1), "each bounce its own")
	for dir in a:
		assert_almost(dir.length(), 1.0)
		assert_true(dir.angle_to(axis) <= spread + 0.001, "within the spread")


func test_away_from_still_is_up() -> void:
	assert_eq(ProjectileImpact.away_from(Vector3.ZERO), Vector3.UP)
	assert_true(ProjectileImpact.away_from(Vector3(0, -10, 0)).y > 0.99, "a downward shot sparks up")


func test_dust_directions_flat_and_round() -> void:
	var dirs := ProjectileImpact.dust_directions(3, 6)
	assert_eq(dirs.size(), 6)
	var sum := Vector3.ZERO
	for dir in dirs:
		assert_almost(dir.y, 0.0)
		assert_almost(dir.length(), 1.0)
		sum += dir
	assert_true(sum.length() < 2.0, "spread round, not bunched")
	assert_eq(dirs, ProjectileImpact.dust_directions(3, 6))


func test_curves() -> void:
	assert_almost(ProjectileImpact.fade(0.0), 1.0)
	assert_true(ProjectileImpact.fade(0.5) < 1.0 and ProjectileImpact.fade(0.5) > ProjectileImpact.fade(0.9))
	assert_almost(ProjectileImpact.fade(1.0), 0.0)
	assert_almost(ProjectileImpact.flash_size(0.0), 0.0)
	assert_almost(ProjectileImpact.flash_size(ProjectileImpact.FLASH_PEAK), 1.0)
	assert_almost(ProjectileImpact.flash_size(ProjectileImpact.FLASH_END), 0.0)
	assert_almost(ProjectileImpact.flash_size(0.9), 0.0)
	assert_almost(ProjectileImpact.dust_travel(0.0), 0.0)
	assert_almost(ProjectileImpact.dust_travel(1.0), 1.0)
	assert_true(ProjectileImpact.dust_travel(0.5) > 0.5, "fast, then slowing")


func test_spark_falls() -> void:
	var at := ProjectileImpact.spark_offset(Vector3.RIGHT, 4.0, 10.0, 0.5)
	assert_almost(at.x, 2.0)
	assert_almost(at.y, -1.25)


func test_unconfirmed_copy_hidden_after_wait() -> void:
	var wait := ProjectileSystem.UNCONFIRMED_TICKS
	assert_true(ProjectileSystem.is_drawn(true, false, wait), "fresh own throw drawn")
	assert_false(ProjectileSystem.is_drawn(true, false, wait + 1), "unconfirmed too long: hidden")
	assert_true(ProjectileSystem.is_drawn(true, true, wait + 50), "confirmed: drawn")
	assert_false(ProjectileSystem.is_drawn(false, true, 5), "ended on its own: hidden, waiting")
