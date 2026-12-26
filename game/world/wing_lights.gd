class_name WingLights
extends RefCounted
## Braziers and mirrors that only a phoenix's own Ember lights: a Wing ability
## of any class used beside one (Act 3: the drowned braziers of 3.3, Brenna's
## mirrors in 3.5). Lights with the same `camp` are one set. A light burns
## `burn_ticks` and goes out, unless its set is held (a boss it brought down
## is still fighting: World). Rules only, pure and unit tested
## (tests/test_wing_lights.gd); WingLightSystem runs them on the server.


class Light:
	extends RefCounted
	var id := ""
	var name := ""
	var camp := ""
	var position := Vector3.ZERO
	## Ticks it still burns; 0 = out.
	var left := 0


var lights: Array[Light] = []
## How near (m, horizontal) a Wing ability must start to light one, and how
## far above or below it.
var reach := 6.0
var height := 4.0
## The least wing level that lights one (0 = any wings).
var wing_level := 0
var burn_ticks := 3600
## Sets whose burning lights don't go out.
var held: Dictionary[String, bool] = {}


## Adds a light; returns a problem or "".
func add(id: String, shown: String, camp: String, position: Vector3) -> String:
	if id.is_empty() or camp.is_empty():
		return "wing light '%s' needs metadata id and camp" % shown
	for light in lights:
		if light.id == id:
			return "wing light id '%s' used twice" % id
	var light := Light.new()
	light.id = id
	light.name = shown
	light.camp = camp
	light.position = position
	lights.append(light)
	return ""


## A player with wings of `level` used a Wing ability at `at`: the indices of
## the lights it lit (or fed again: a burning one starts its time over but
## isn't listed).
func use(at: Vector3, level: int) -> PackedInt32Array:
	var lit := PackedInt32Array()
	if level < wing_level:
		return lit
	for i in lights.size():
		var to := lights[i].position - at
		if Vector2(to.x, to.z).length() > reach or absf(to.y) > height:
			continue
		if lights[i].left <= 0:
			lit.append(i)
		lights[i].left = burn_ticks
	return lit


## One tick. True if a light went out.
func step() -> bool:
	var changed := false
	for light in lights:
		if light.left > 0 and not held.has(light.camp):
			light.left -= 1
			changed = changed or light.left == 0
	return changed


## True while every light of `camp` burns (false for a set with none).
func all_lit(camp: String) -> bool:
	var count := lit_count(camp)
	return count.x > 0 and count.x == count.y


## (burning, all) lights of `camp`.
func lit_count(camp: String) -> Vector2i:
	var count := Vector2i.ZERO
	for light in lights:
		if light.camp == camp:
			count += Vector2i(1 if light.left > 0 else 0, 1)
	return count


## Puts out every light of `camp` and lets go of it. True if one was burning.
func put_out(camp: String) -> bool:
	held.erase(camp)
	var changed := false
	for light in lights:
		if light.camp == camp and light.left > 0:
			light.left = 0
			changed = true
	return changed


## Which lights burn, one byte each (what clients get).
func to_bytes() -> PackedByteArray:
	var bytes := PackedByteArray()
	for light in lights:
		bytes.append(1 if light.left > 0 else 0)
	return bytes
