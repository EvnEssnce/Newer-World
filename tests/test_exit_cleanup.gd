extends TestCase
## Things that kept memory alive until the game closed (the "leaked at exit"
## errors): the static-cache sweep and Astra's creature controller, which must
## not hold its look strongly (the look holds it), plus the death fall's curve.

const AstraCreature := preload("res://game/enemy/looks/astra_creature.gd")


func test_static_names_reads_static_vars_only() -> void:
	var source := "static var _meshes: Dictionary = {}\nvar _plain := 1\n" \
			+ "static var _material: StandardMaterial3D\nconst X := 2\n\tstatic var nested := 3\n"
	var names := StaticCaches.static_names(source)
	assert_eq(Array(names), ["_meshes", "_material"])


func test_creature_does_not_keep_its_look_alive() -> void:
	var look := EnemyLook.new()
	var astra := AstraCreature.new()
	astra._look_ref = weakref(look)
	assert_true(astra._look == look)
	look = null
	assert_true(astra._look == null)


func test_fall_curve_falls_then_settles_lying() -> void:
	assert_almost(AstraCreature.fall_curve(0.0), 0.0, 0.0001)
	assert_true(AstraCreature.fall_curve(AstraCreature.FALL_TIME * 0.5) < 0.3)
	assert_almost(AstraCreature.fall_curve(AstraCreature.FALL_TIME), 1.0, 0.0001)
	assert_almost(AstraCreature.fall_curve(3.0), 1.0, 0.001)
