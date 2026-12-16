class_name RecallVeil
extends CanvasLayer
## The long-Recall transition on the recaller's own screen (client only,
## drawing only): a warm ember veil over everything with the town's name in
## the middle. RecallSystem drives it (begin as the cast ends, arrived on the
## server's "done", abort otherwise); RecallTransition holds the timeline.
## Nothing here takes input (mouse_filter IGNORE) or touches the sim.
## Tuning: data/recall.cfg [transition], re-read when Tuning.version moves.

const SHADER := preload("res://ui/recall_veil.gdshader")
## Above the HUD (1) and the loot HUD and panels (2).
const LAYER := 5
## Frames the veil is drawn at alpha 0 at start, so its shader compiles
## before the first recall needs it.
const PREWARM_FRAMES := 3

var transition := RecallTransition.new()
var _rect: ColorRect
var _material: ShaderMaterial
var _name: Label
var _tuning_version := -1
var _prewarm := PREWARM_FRAMES
## How many times the veil has risen and how many reached a named arrival
## (the client's summary).
var shown := 0
var arrivals := 0


func _ready() -> void:
	layer = LAYER
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_rect.material = _material
	add_child(_rect)
	_name = Label.new()
	_name.set_anchors_preset(Control.PRESET_FULL_RECT)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name.add_theme_color_override("font_outline_color", Color(0.18, 0.05, 0.02))
	_name.add_theme_constant_override("outline_size", 8)
	_name.add_theme_color_override("font_shadow_color", Color(0.3, 0.08, 0.02, 0.6))
	_name.add_theme_constant_override("shadow_offset_y", 3)
	add_child(_name)
	_apply_tuning()
	_material.set_shader_parameter("veil_alpha", 0.0)
	_name.modulate.a = 0.0


## The cast is about to end on a long recall: start rising.
func begin() -> void:
	if transition.phase != RecallTransition.Phase.RISING:
		shown += 1
	transition.begin(_now())


## The server moved us to `town_name`: hold with the name, then fade.
func arrived(town_name: String) -> void:
	if transition.phase == RecallTransition.Phase.IDLE:
		shown += 1
	arrivals += 1
	_name.text = town_name
	transition.arrived(_now())


## Cancelled, refused or no answer: fade from where it is, no name.
func abort() -> void:
	transition.abort(_now())


func is_showing() -> bool:
	return transition.phase != RecallTransition.Phase.IDLE


func _process(_delta: float) -> void:
	if _tuning_version != Tuning.version:
		_apply_tuning()
	var now := _now()
	if transition.waited_too_long(now):
		transition.abort(now)
	var showing := transition.update(now)
	if _prewarm > 0:
		_prewarm -= 1
		showing = true
	visible = showing
	if not showing:
		return
	var size := get_viewport().get_visible_rect().size
	_material.set_shader_parameter("aspect", size.x / maxf(1.0, size.y))
	_material.set_shader_parameter("veil_alpha", RecallTransition.eased(transition.alpha(now)))
	_name.modulate.a = RecallTransition.eased(transition.name_alpha(now))


func _apply_tuning() -> void:
	_tuning_version = Tuning.version
	transition.set_timings(
			float(Tuning.get_optional("recall", "transition", "fade_in", 0.4)),
			float(Tuning.get_optional("recall", "transition", "hold", 0.7)),
			float(Tuning.get_optional("recall", "transition", "fade_out", 0.9)),
			float(Tuning.get_optional("recall", "transition", "wait_max", 2.0)))
	_material.set_shader_parameter("glow_color", _color("glow_color", Color(1, 0.55, 0.2)))
	_material.set_shader_parameter("edge_color", _color("edge_color", Color(0.16, 0.04, 0.02)))
	_material.set_shader_parameter("ember_color", _color("ember_color", Color(1, 0.8, 0.4)))
	_material.set_shader_parameter("ember_amount",
			float(Tuning.get_optional("recall", "transition", "ember_amount", 0.22)))
	_name.add_theme_color_override("font_color", _color("name_color", Color(1, 0.93, 0.8)))
	_name.add_theme_font_size_override("font_size",
			int(Tuning.get_optional("recall", "transition", "name_size", 52)))


static func _color(key: String, fallback: Color) -> Color:
	var value: Variant = Tuning.get_optional("recall", "transition", key, fallback)
	return value if value is Color else fallback


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
