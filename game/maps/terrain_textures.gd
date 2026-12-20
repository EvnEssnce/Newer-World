class_name TerrainTextures
extends RefCounted
## The ground's material on a client (Terrain): terrain.gdshader with the
## tiling textures data/graphics.cfg [terrain_textures] names, their scales
## and blend settings. Drawing only: the server, a headless client and the
## editor keep Terrain's plain vertex-colour material and never load any of
## it. A texture file that isn't there (none ship yet: SOURCES.md in
## assets/textures/terrain/ says what to fetch) leaves its layer on the
## vertex colours, logged once per path; with none at all the ground looks
## exactly as without textures. The material is built once per tuning
## (Tuning.version) and shared.

const SHADER := preload("res://game/maps/terrain.gdshader")

## The pond shore's bands ([terrain_textures] shore_*, meters over the
## surface) when the data has none: as the per-triangle colours had them
## (TerrainShape.ground_kind).
const SHORE_DEFAULTS := {"shore_bed_below": -0.3, "shore_sand_above": 0.2,
		"shore_damp_above": 0.5}

static var _material: ShaderMaterial
static var _version := -1
## Paths already logged as missing (each once per run).
static var _logged := {}


## True if this machine draws the ground with the texture shader: a client
## with a screen, outside the editor, with [terrain_textures] enabled.
static func wanted() -> bool:
	if Engine.is_editor_hint() or DisplayServer.get_name() == "headless":
		return false
	return bool(Tuning.get_optional("graphics", "terrain_textures", "enabled", false))


## The shared material (built again when the tuning changes).
static func material() -> ShaderMaterial:
	if _material and _version == Tuning.version:
		return _material
	_version = Tuning.version
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	var value := func(key: String, default: Variant) -> Variant:
		return Tuning.get_optional("graphics", "terrain_textures", key, default)
	_material.set_shader_parameter("macro_tint", clampf(float(value.call("macro_tint", 0.75)), 0.0, 1.0))
	_material.set_shader_parameter("triplanar_sharpness", maxf(float(value.call("triplanar_sharpness", 6.0)), 1.0))
	_material.set_shader_parameter("detile_strength", clampf(float(value.call("detile_strength", 0.5)), 0.0, 1.0))
	for key: String in SHORE_DEFAULTS:
		_material.set_shader_parameter(key, float(value.call(key, SHORE_DEFAULTS[key])))
	_material.set_shader_parameter("shore_soften", maxf(float(value.call("shore_soften", 0.08)), 0.0))
	_material.set_shader_parameter("shore_jitter", maxf(float(value.call("shore_jitter", 0.04)), 0.0))
	var colors := shore_colors()
	for key: String in colors:
		_material.set_shader_parameter(key, colors[key])
	var loaded := 0
	for layer in TerrainWeights.NAMES:
		var path := String(value.call(layer, ""))
		var scale := maxf(float(value.call(layer + "_scale", 4.0)), 0.1)
		_material.set_shader_parameter("scale_" + layer, scale)
		var texture := load_texture(path, "terrain textures", "that layer keeps the plain ground colours")
		_material.set_shader_parameter("use_" + layer, texture != null)
		if texture:
			_material.set_shader_parameter("tex_" + layer, texture)
			_material.set_shader_parameter("avg_" + layer, average_color(texture.get_image()))
			loaded += 1
	_material.set_meta("textures_loaded", loaded)
	set_enabled(GraphicsQuality.current_values().get("terrain_textures", true))
	return _material


## Where Astra's Ashvale ground pass draws (terrain.gdshader ashvale_area,
## town_center): the Ashvale region's rectangle on the ground and the plaza's
## centre; an empty rect (another map, [astra_art] terrain off) turns it off.
static func set_ashvale_area(rect: Rect2, town: Vector2) -> void:
	var on := rect.has_area() and AstraArt.wanted("terrain")
	var area := Vector4(rect.position.x, rect.position.y, rect.end.x, rect.end.y) if on else Vector4.ZERO
	var mat := material()
	mat.set_shader_parameter("ashvale_area", area)
	mat.set_shader_parameter("ashvale_fade", maxf(float(AstraArt.value("terrain_fade", 35.0)), 0.0))
	mat.set_shader_parameter("town_center", town)


## The shore's colour uniforms from TerrainShape's colours (pure): the bed
## as a multiple of the sand (the shader tints the bed from the sand colour
## each vertex carries, region palette included), the damp bank as a
## multiple of the grass, how damp, and the damp land's mud share.
static func shore_colors() -> Dictionary:
	var sand := (TerrainShape.SAND + TerrainShape.SAND_DARK) / 2.0
	var bed := (TerrainShape.BED + TerrainShape.BED_DARK) / 2.0
	var grass := (TerrainShape.GRASS + TerrainShape.GRASS_LIGHT) / 2.0
	var damp := TerrainShape.DAMP_GRASS
	return {
		"shore_bed_ratio": Vector3(bed.r / sand.r, bed.g / sand.g, bed.b / sand.b),
		"shore_damp_ratio": Vector3(damp.r / grass.r, damp.g / grass.g, damp.b / grass.b),
		"shore_damp": TerrainShape.POND_DAMP,
		"shore_damp_mud": TerrainWeights.DAMP_MUD,
	}


## Turns the textures on or off (the graphics preset); off or with none
## loaded = the plain vertex colours.
static func set_enabled(on: bool) -> void:
	if _material:
		_material.set_shader_parameter("textures_on",
				on and int(_material.get_meta("textures_loaded", 0)) > 0)


## The texture at `path` with mipmaps, or null (logged once: "[client]
## <what>: no <path> (<fallback>)") if there's no such file. An imported
## texture loads as a resource; a plain image file Godot hasn't imported
## (e.g. one under build/ for a test) loads straight. Shared with
## ModelTextures.
static func load_texture(path: String, what: String, fallback: String) -> Texture2D:
	if path.is_empty():
		return null
	var image: Image
	if ResourceLoader.exists(path):
		var texture := load(path) as Texture2D
		if texture:
			image = texture.get_image()
			if image and image.has_mipmaps():
				return texture
	elif FileAccess.file_exists(path):
		image = Image.load_from_file(path)
	if image == null or image.is_empty():
		if not _logged.has(path):
			_logged[path] = true
			print("[client] %s: no %s (%s)" % [what, path, fallback])
		return null
	if image.is_compressed():
		image.decompress()
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## The mean colour of `image` (linear, from its sRGB pixels), sampled on a
## grid of at most 64 x 64 pixels.
static func average_color(image: Image) -> Vector3:
	if image == null or image.is_empty():
		return Vector3.ONE
	var img := image
	if img.is_compressed():
		img = img.duplicate()
		img.decompress()
	var steps := 64
	var sum := Color(0, 0, 0)
	var n := 0
	for j in steps:
		for i in steps:
			var c := img.get_pixel(i * img.get_width() / steps, j * img.get_height() / steps).srgb_to_linear()
			sum += c
			n += 1
	return Vector3(sum.r / n, sum.g / n, sum.b / n)
