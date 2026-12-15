@tool
class_name TerrainWeights
extends RefCounted
## How much of each ground texture layer (grass, dirt, sand, mud, rock,
## frost) shows at a point of the terrain: six weights that sum to 1, from
## what the ground is there (TerrainShape.ground_kind: a pond's bed, its
## sandy waterline, a stream's bed or gravel, a stone or dirt flat, or open
## land), how far the nearest road is, the slope, the height and the region's
## frost share (RegionRules.frost_at). Pure; drawing only (Terrain puts them
## in the mesh, terrain.gdshader blends its textures by them; collision and
## the vertex colours never depend on them). Unit tested:
## tests/test_terrain_weights.gd.

## The layers, in the order the mesh carries them (CUSTOM0 = grass, dirt,
## sand, mud; CUSTOM1 = rock, frost).
const GRASS := 0
const DIRT := 1
const SAND := 2
const MUD := 3
const ROCK := 4
const FROST := 5
const LAYERS := 6
const NAMES: Array[String] = ["grass", "dirt", "sand", "mud", "rock", "frost"]

## What the ground is (TerrainShape.ground_kind). LAND = grass, rock or a
## road, decided by the slope, the height and the road distance.
const KIND_LAND := 0
const KIND_BED := 1
const KIND_SHORE := 2
const KIND_STREAM_BED := 3
const KIND_GRAVEL := 4
const KIND_STONE_FLAT := 5
const KIND_DIRT_FLAT := 6

## Meters over which a road's dirt fades into the land beside it, centred on
## its edge (half on the road, half off it).
const ROAD_BLEND := 1.0
## A face's normal.y at or above this is all grass, at or below ROCK_FULL all
## rock (TerrainShape's colours turn rock at 0.78, a little grey from 0.9).
const ROCK_START := 0.9
const ROCK_FULL := 0.74
## Meters: land above ROCK_HEIGHT - ROCK_HEIGHT_BLEND / 2 starts to turn rock,
## and is all rock past ROCK_HEIGHT + ROCK_HEIGHT_BLEND / 2 (the colours turn
## rock above 18 m).
const ROCK_HEIGHT := 18.0
const ROCK_HEIGHT_BLEND := 2.0
## Gravel along a stream's waterline: this share is rock, the rest sand.
const GRAVEL_ROCK := 0.5
## A damp bank (damp 0..1) has this share of mud per unit of damp.
const DAMP_MUD := 0.5
## Frost covers this much of the rock share as of the grass share (snow
## settles less on steep rock).
const FROST_ON_ROCK := 0.5


## The six weights (sum 1) for ground of `kind` that is `damp` (0..1, a
## pond's or stream's bank), `road_distance` m from the nearest road's edge
## (negative = on it; INF = none near), with face normal.y `normal_y`, at
## `height` m, in a region frosted by `frost` (0..1).
static func weights(kind: int, damp: float, road_distance: float, normal_y: float,
		height: float, frost: float) -> PackedFloat32Array:
	var w := PackedFloat32Array()
	w.resize(LAYERS)
	match kind:
		KIND_BED, KIND_STREAM_BED:
			w[MUD] = 1.0
			return w
		KIND_SHORE:
			w[SAND] = 1.0
			return w
		KIND_GRAVEL:
			w[ROCK] = GRAVEL_ROCK
			w[SAND] = 1.0 - GRAVEL_ROCK
			return w
		KIND_STONE_FLAT:
			w[ROCK] = 1.0
			return w
		KIND_DIRT_FLAT:
			w[DIRT] = 1.0
			return w
	var road := road_share(road_distance)
	var rock := maxf(slope_rock(normal_y), height_rock(height))
	var land := 1.0 - road
	var mud := land * clampf(damp, 0.0, 1.0) * DAMP_MUD
	var rock_w := (land - mud) * rock
	var grass_w := land - mud - rock_w
	var f := clampf(frost, 0.0, 1.0)
	w[DIRT] = road
	w[MUD] = mud
	w[FROST] = grass_w * f + rock_w * f * FROST_ON_ROCK
	w[GRASS] = grass_w * (1.0 - f)
	w[ROCK] = rock_w * (1.0 - f * FROST_ON_ROCK)
	return w


## The road's share (0..1) `distance` m from its edge: 1 well on it, 0.5 on
## the edge, 0 past ROAD_BLEND / 2 off it.
static func road_share(distance: float) -> float:
	return clampf(0.5 - distance / ROAD_BLEND, 0.0, 1.0)


## Rock's share from a face's steepness (normal.y).
static func slope_rock(normal_y: float) -> float:
	return clampf((ROCK_START - normal_y) / (ROCK_START - ROCK_FULL), 0.0, 1.0)


## Rock's share from height (m).
static func height_rock(height: float) -> float:
	return clampf((height - ROCK_HEIGHT) / ROCK_HEIGHT_BLEND + 0.5, 0.0, 1.0)


## `w` as 8 bytes for the mesh (two RGBA8 attributes: grass, dirt, sand, mud;
## rock, frost, 0, 0), rounded so they always sum to exactly 255 (largest
## remainders get the leftover units). Weights that sum to 0 come out as all
## grass.
static func encode(w: PackedFloat32Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(8)
	var total := 0.0
	for i in LAYERS:
		total += maxf(w[i], 0.0)
	if total <= 0.0:
		out[GRASS] = 255
		return out
	var given := 0
	var rest := PackedFloat32Array()
	rest.resize(LAYERS)
	for i in LAYERS:
		var exact := maxf(w[i], 0.0) / total * 255.0
		var whole := floori(exact)
		out[i] = whole
		given += whole
		rest[i] = exact - whole
	while given < 255:
		var best := 0
		for i in LAYERS:
			if rest[i] > rest[best]:
				best = i
		out[best] += 1
		rest[best] = -1.0
		given += 1
	return out


## `encode`'s 8 bytes as two little-endian 32-bit ints (x = grass, dirt,
## sand, mud; y = rock, frost, 0, 0), for a PackedInt32Array whose
## to_byte_array() is the mesh's CUSTOM0 / CUSTOM1 data. Signed, as a
## PackedInt32Array stores them.
static func pack(bytes: PackedByteArray) -> Vector2i:
	var a := bytes[0] | (bytes[1] << 8) | (bytes[2] << 16) | (bytes[3] << 24)
	var b := bytes[4] | (bytes[5] << 8) | (bytes[6] << 16) | (bytes[7] << 24)
	return Vector2i(a - 0x100000000 if a >= 0x80000000 else a, b - 0x100000000 if b >= 0x80000000 else b)


## True if a face this level (normal.y) has no slope rock, so its weights at a
## point don't depend on the face (Terrain shares them between faces).
static func is_level(normal_y: float) -> bool:
	return normal_y >= ROCK_START


## The weights back from `encode`'s bytes (sum 1).
static func decode(bytes: PackedByteArray) -> PackedFloat32Array:
	var w := PackedFloat32Array()
	w.resize(LAYERS)
	for i in LAYERS:
		w[i] = bytes[i] / 255.0
	return w
