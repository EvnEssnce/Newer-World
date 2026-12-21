class_name GroundCover
extends RefCounted
## What covers the ground in a region: open grassland, patches of trees
## (groves) or forest, from two seeded noises, so every machine places the same
## trees and rocks (they collide). Pure, unit tested.
##
## The zone rule (design/world.md, Evan 2026-12-21): every zone gets the same
## mix, and each zone sets its own shares and densities in data/regions.cfg
## (forest_share, grove_share, *_trees, *_rocks, *_plants; see there). The
## shares are exact over the region's rectangle: thresholds are taken from the
## noise's own spread, sampled on a grid.

enum Kind { OPEN, GROVE, FOREST }

## Meters: forests come from a broad noise, groves from a finer one.
const FOREST_WAVELENGTH := 150.0
const GROVE_WAVELENGTH := 45.0
## How far (in noise units) a density ramps up past its threshold, so a forest
## thins out into its edge instead of stopping at a line.
const EDGE := 0.08
## Meters between samples when the thresholds are measured.
const SAMPLE_STEP := 8.0

var rect := Rect2()
var forest_share := 0.0
var grove_share := 0.0
## Per hectare (10,000 m²), for each Kind: trees, rocks and small plants.
var trees := PackedFloat32Array([0.0, 0.0, 0.0])
var rocks := PackedFloat32Array([0.0, 0.0, 0.0])
var plants := PackedFloat32Array([0.0, 0.0, 0.0])

var _forest := FastNoiseLite.new()
var _grove := FastNoiseLite.new()
var _forest_at := 1.0
var _grove_at := 1.0


func _init(area: Rect2 = Rect2(), seed_value := 0, forest := 0.0, grove := 0.0) -> void:
	rect = area
	forest_share = clampf(forest, 0.0, 1.0)
	grove_share = clampf(grove, 0.0, 1.0 - forest_share)
	for noise: FastNoiseLite in [_forest, _grove]:
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_forest.seed = seed_value
	_forest.frequency = 1.0 / FOREST_WAVELENGTH
	_grove.seed = seed_value + 7
	_grove.frequency = 1.0 / GROVE_WAVELENGTH
	_measure()


## Reads a region's cover keys; null when it has none (no forest_share).
static func from_config(section: Dictionary, area: Rect2, seed_value: int) -> GroundCover:
	if not section.has("forest_share"):
		return null
	var cover := GroundCover.new(area, seed_value, float(section["forest_share"]),
			float(section.get("grove_share", 0.0)))
	cover.trees = _three(section, "trees")
	cover.rocks = _three(section, "rocks")
	cover.plants = _three(section, "plants")
	return cover


static func _three(section: Dictionary, what: String) -> PackedFloat32Array:
	return PackedFloat32Array([float(section.get("open_" + what, 0.0)),
			float(section.get("grove_" + what, 0.0)), float(section.get("forest_" + what, 0.0))])


func kind_at(x: float, z: float) -> Kind:
	if _forest.get_noise_2d(x, z) >= _forest_at:
		return Kind.FOREST
	if _grove.get_noise_2d(x, z) >= _grove_at:
		return Kind.GROVE
	return Kind.OPEN


## Per hectare at (x, z) of `per_kind` (trees, rocks or plants), ramping up
## over EDGE past each threshold.
func density_at(per_kind: PackedFloat32Array, x: float, z: float) -> float:
	var d := per_kind[Kind.OPEN]
	var g := _grove.get_noise_2d(x, z)
	if g >= _grove_at:
		d = lerpf(d, per_kind[Kind.GROVE], _ramp(g - _grove_at))
	var f := _forest.get_noise_2d(x, z)
	if f >= _forest_at:
		d = maxf(d, lerpf(per_kind[Kind.GROVE], per_kind[Kind.FOREST], _ramp(f - _forest_at)))
	return d


## How many of `per_kind` the rectangle holds (by the sample grid), before
## roads, water and keep-outs.
func expected(per_kind: PackedFloat32Array) -> float:
	var total := 0.0
	var cell := SAMPLE_STEP * SAMPLE_STEP / 10000.0
	for p in _samples():
		total += density_at(per_kind, p.x, p.y) * cell
	return total


## The share of the rectangle's samples of each Kind (for checks).
func shares() -> PackedFloat32Array:
	var counts := PackedFloat32Array([0.0, 0.0, 0.0])
	var points := _samples()
	for p in points:
		counts[kind_at(p.x, p.y)] += 1.0
	for i in 3:
		counts[i] /= maxf(points.size(), 1.0)
	return counts


static func _ramp(past: float) -> float:
	return smoothstep(0.0, EDGE, past)


func _samples() -> PackedVector2Array:
	var points := PackedVector2Array()
	var z := rect.position.y + SAMPLE_STEP / 2.0
	while z < rect.end.y:
		var x := rect.position.x + SAMPLE_STEP / 2.0
		while x < rect.end.x:
			points.append(Vector2(x, z))
			x += SAMPLE_STEP
		z += SAMPLE_STEP
	return points


## Thresholds that make the shares come out: forest is the top forest_share of
## the broad noise; groves the top of the fine noise where it isn't forest.
func _measure() -> void:
	var points := _samples()
	if points.is_empty():
		return
	var broad := PackedFloat32Array()
	for p in points:
		broad.append(_forest.get_noise_2d(p.x, p.y))
	_forest_at = _quantile(broad, forest_share)
	var fine := PackedFloat32Array()
	for p in points:
		if _forest.get_noise_2d(p.x, p.y) < _forest_at:
			fine.append(_grove.get_noise_2d(p.x, p.y))
	var rest := 1.0 - forest_share
	_grove_at = _quantile(fine, grove_share / rest if rest > 0.0 else 0.0)


## The value above which `top` of `values` lie (1 + max: none; min: all).
static func _quantile(values: PackedFloat32Array, top: float) -> float:
	if values.is_empty() or top <= 0.0:
		return 2.0
	values.sort()
	var index := clampi(int(round(values.size() * (1.0 - top))), 0, values.size() - 1)
	return values[index]
