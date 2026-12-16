extends TestCase
## LandingDust: when a leap's landing dust fires from the drawn state (once per
## attack serial, replays included), its size, the seeded puff and pebble
## directions and the curves.

const TPS := 60.0


func _settings() -> LandingDust.Settings:
	var s := LandingDust.Settings.new()
	s.abilities = PackedStringArray(["diving_strike", "crashing_leap"])
	s.late = 0.15
	s.reference_radius = 2.5
	s.min_scale = 0.6
	s.max_scale = 1.6
	return s


func _leap(id := "diving_strike", leap := 3.0) -> AbilityParams:
	var a := AbilityParams.new()
	a.id = id
	a.leap_height = leap
	a.dash_speed = 10.0
	a.dash_start_tick = 3
	a.dash_end_tick = 33
	a.hitbox_range = 2.5
	return a


func test_lands_at_the_dash_end() -> void:
	var a := _leap()
	assert_eq(LandingDust.landing_tick(a), 33)
	assert_almost(a.leap_lift(33.0), 0.0, 0.0001, "the drawn leap is back on the ground there")
	assert_eq(LandingDust.landing_tick(_leap("diving_strike", 0.0)), -1, "no leap")
	var no_dash := _leap()
	no_dash.dash_speed = 0.0
	assert_eq(LandingDust.landing_tick(no_dash), -1, "no dash")
	assert_eq(LandingDust.landing_tick(null), -1)


func test_fires_at_the_landing_only() -> void:
	var s := _settings()
	var a := _leap()
	assert_false(LandingDust.fires(a, 20.0, -1.0, 5, -1, s, TPS), "still in the air")
	assert_false(LandingDust.fires(a, 32.9, -1.0, 5, -1, s, TPS), "just before")
	assert_true(LandingDust.fires(a, 33.0, -1.0, 5, -1, s, TPS), "touching down")
	assert_true(LandingDust.fires(a, 33.0 + 0.15 * TPS, -1.0, 5, -1, s, TPS), "a little late")
	assert_false(LandingDust.fires(a, 33.0 + 0.2 * TPS, -1.0, 5, -1, s, TPS), "too late")


func test_only_listed_abilities_with_a_leap() -> void:
	var s := _settings()
	assert_false(LandingDust.fires(_leap("lunge"), 33.0, -1.0, 5, -1, s, TPS), "not listed")
	assert_false(LandingDust.fires(_leap("crashing_leap", 0.0), 33.0, -1.0, 5, -1, s, TPS),
			"listed, no leap")
	assert_true(LandingDust.fires(_leap("crashing_leap"), 33.0, -1.0, 5, -1, s, TPS))
	assert_false(LandingDust.fires(null, 33.0, -1.0, 5, -1, s, TPS))


## Frames of the drawn tick (the local prediction): a reconciliation pulls the
## same attack back before its landing and replays it over again; one burst.
func test_once_per_serial_through_a_replay() -> void:
	var s := _settings()
	var a := _leap()
	var fired_serial := -1
	var bursts := 0
	var frames := [30.0, 32.0, 34.0, 36.0, 31.0, 33.5, 35.0, 40.0]
	var prev := -1.0
	for tick: float in frames:
		if LandingDust.fires(a, tick, prev, 7, fired_serial, s, TPS):
			fired_serial = 7
			bursts += 1
		prev = tick
	assert_eq(bursts, 1)
	# The next use (a new serial) fires again.
	assert_true(LandingDust.fires(a, 34.0, -1.0, 8, fired_serial, s, TPS))


func test_scale_follows_the_hit_radius() -> void:
	var s := _settings()
	assert_almost(LandingDust.scale_for(2.5, s), 1.0)
	assert_almost(LandingDust.scale_for(3.0, s), 1.2)
	assert_almost(LandingDust.scale_for(10.0, s), 1.6, 0.001, "capped")
	assert_almost(LandingDust.scale_for(0.5, s), 0.6, 0.001, "floored")
	s.reference_radius = 0.0
	assert_almost(LandingDust.scale_for(3.0, s), 1.0)


func test_a_listed_size_wins_over_the_hit_radius() -> void:
	var s := _settings()
	s.sizes = {"pounce": 0.45}
	assert_almost(LandingDust.scale_for(2.0, s, "pounce"), 0.45, 0.001, "not floored")
	assert_almost(LandingDust.scale_for(2.0, s, "diving_strike"), 0.8, 0.001, "others by radius")
	assert_almost(LandingDust.scale_for(2.0, s), 0.8)


func test_seeded_directions_repeat() -> void:
	var seed := LandingDust.seed_for(4, 12)
	assert_eq(seed, LandingDust.seed_for(4, 12), "same on every client")
	assert_true(seed != LandingDust.seed_for(4, 13), "the next landing differs")
	var puffs := LandingDust.puff_directions(seed, 14)
	assert_eq(puffs.size(), 14)
	assert_eq(puffs, LandingDust.puff_directions(seed, 14))
	for d in puffs:
		assert_almost(d.y, 0.0, 0.0001, "puffs go along the ground")
		assert_almost(d.length(), 1.0)
	var pebbles := LandingDust.pebble_directions(seed, 8, deg_to_rad(55.0))
	assert_eq(pebbles, LandingDust.pebble_directions(seed, 8, deg_to_rad(55.0)))
	for d in pebbles:
		assert_almost(d.length(), 1.0)
		assert_true(d.y > 0.0 and d.y < 1.0, "thrown up and out")
	var factors := LandingDust.puff_factors(seed, 14, 0.25)
	assert_eq(factors, LandingDust.puff_factors(seed, 14, 0.25))
	for f in factors:
		assert_true(f.x >= 0.75 and f.x <= 1.25 and f.y >= 0.75 and f.y <= 1.25)


func test_puffs_blow_out_and_grow() -> void:
	var s := _settings()
	var dir := Vector3(1, 0, 0)
	var start := LandingDust.puff_center(dir, 0.0, 1.0, 1.0, s)
	var end := LandingDust.puff_center(dir, 1.0, 1.0, 1.0, s)
	assert_almost(start.x, s.puff_start)
	assert_almost(start.y, 0.0)
	assert_almost(end.x, s.puff_reach)
	assert_almost(end.y, s.puff_rise)
	var half := LandingDust.puff_center(dir, 0.5, 1.0, 1.0, s)
	assert_true(half.x - start.x > end.x - half.x, "fast, then slowing")
	assert_almost(LandingDust.puff_center(dir, 1.0, 1.0, 2.0, s).x, 2.0 * s.puff_reach,
			0.001, "scaled")
	assert_true(LandingDust.puff_radius(1.0, 1.0, 1.0, s) > LandingDust.puff_radius(0.0, 1.0, 1.0, s))
	assert_almost(LandingDust.fade(0.0), 1.0)
	assert_almost(LandingDust.fade(1.0), 0.0)


func test_pebbles_come_down_and_stay() -> void:
	var dir := Vector3(cos(deg_to_rad(55.0)), sin(deg_to_rad(55.0)), 0.0)
	var top := LandingDust.pebble_offset(dir, 4.0, 14.0, dir.y * 4.0 / 14.0)
	assert_true(top.y > 0.3, "up in the air")
	var landed := LandingDust.pebble_offset(dir, 4.0, 14.0, 2.0 * dir.y * 4.0 / 14.0)
	assert_almost(landed.y, 0.0, 0.001)
	var later := LandingDust.pebble_offset(dir, 4.0, 14.0, 5.0)
	assert_almost(later.y, 0.0)
	assert_almost(later.x, landed.x, 0.001, "stays where it fell")


func test_dust_takes_some_ground_colour() -> void:
	var s := _settings()
	s.color = Color(0.6, 0.5, 0.4, 0.7)
	s.ground_tint = 0.5
	assert_eq(LandingDust.dust_color(Color(0, 0, 0, 0), s), s.color, "no ground: plain")
	var on_grass := LandingDust.dust_color(Color(0.2, 0.6, 0.2, 1.0), s)
	assert_true(on_grass.g > s.color.g, "greener on grass")
	assert_almost(on_grass.a, 0.7, 0.001, "keeps the dust's opacity")
	s.ground_tint = 0.0
	assert_eq(LandingDust.dust_color(Color(0.2, 0.6, 0.2, 1.0), s), s.color)


## A slow frame that jumps from the air to well past the landing still shows
## it; a player first drawn that late (no earlier frame of the attack) doesn't.
func test_a_slow_frame_over_the_landing_still_fires() -> void:
	var s := _settings()
	var a := _leap()
	assert_true(LandingDust.fires(a, 60.0, 25.0, 5, -1, s, TPS), "the last frame was in the air")
	assert_false(LandingDust.fires(a, 60.0, -1.0, 5, -1, s, TPS), "never drawn before")
	assert_false(LandingDust.fires(a, 60.0, 40.0, 5, -1, s, TPS), "already landed last frame")
	assert_false(LandingDust.fires(a, 60.0, 25.0, 5, 5, s, TPS), "already shown")
