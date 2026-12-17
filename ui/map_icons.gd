class_name MapIcons
extends RefCounted
## The symbols on the minimap and the full map (client), drawn in code on any
## CanvasItem: small, outlined in dark so they read on grass, rock and snow.
## `at` is the icon's centre in the canvas item's coordinates, `size` its
## width in pixels.

const OUTLINE := Color(0.05, 0.05, 0.07, 0.9)
const YOU := Color(1.0, 0.86, 0.35)
const PARTY := Color(0.35, 0.9, 0.75)
const OTHER_PLAYER := Color(0.92, 0.94, 1.0)
const DUMMY := Color(0.75, 0.68, 0.55)
const DEAD := Color(0.45, 0.45, 0.48)
const STATION := Color(0.95, 0.66, 0.3)
const SHRINE := Color(1.0, 0.55, 0.2)
const CAMP := Color(0.85, 0.3, 0.25)
## An NPC: a cream figure on a dark brown badge.
const NPC := Color(0.98, 0.9, 0.7)
const NPC_BADGE := Color(0.24, 0.17, 0.1, 0.95)
## Quest marks (NpcSystem.mark_for), NpcVisual's colours.
const MARK_COLORS := {"offer": NpcVisual.OFFER_COLOR, "turn_in": NpcVisual.TURN_IN_COLOR}
## Behind each gather node's symbol.
const BADGE := Color(0.08, 0.08, 0.1, 0.6)
## Gather node kinds' colours (by the node's visual: ore, wood, fiber).
const NODE_COLORS := {
	"ore": Color(0.86, 0.52, 0.32),
	"wood": Color(0.72, 0.95, 0.35),
	"fiber": Color(0.78, 0.6, 0.95),
}
## A depleted node: this much of its colour's alpha.
const DEPLETED_ALPHA := 0.35
## A ring round the badge of a tier 2/3 node (GatherNodeVisual's tier colours).
const TIER_RINGS := {2: Color(0.62, 0.8, 1.0), 3: Color(1.0, 0.45, 0.25)}
## Pixels: the tier ring's width.
const TIER_RING_WIDTH := 2.6
## How much of the tier's colour tints a tier 2/3 node's dark badge.
const TIER_BADGE_TINT := 0.3
## A tier 2/3 node's icon is this much bigger than its `size` (per tier past 1).
const TIER_GROWTH := 0.12
## A tier 2/3 node's pips (one per tier) in a row over its badge: each pip's
## radius and the gap between their centres, as fractions of the icon's size.
const TIER_PIP_RADIUS := 0.17
const TIER_PIP_SPACING := 0.5
## A node above your level: its symbol in this grey, the level beside it.
const LOCKED := Color(0.55, 0.55, 0.58)
const LOCKED_TEXT := Color(0.82, 0.82, 0.85)


## You: an arrowhead pointing along `direction` (a unit vector on the map).
static func draw_you(ci: CanvasItem, at: Vector2, direction: Vector2, size: float) -> void:
	var forward := direction * size * 0.55
	var side := direction.orthogonal() * size * 0.4
	var points := PackedVector2Array([at + forward, at - forward * 0.75 + side,
			at - forward * 0.35, at - forward * 0.75 - side])
	var outline := PackedVector2Array()
	for point in points:
		outline.append(at + (point - at) * 1.0 + (point - at).normalized() * 2.2)
	ci.draw_colored_polygon(outline, OUTLINE)
	ci.draw_colored_polygon(points, YOU)


## A field of view: a faint wedge from `at` along `direction`, `half_angle`
## radians either side, `length` pixels long.
static func draw_view_cone(ci: CanvasItem, at: Vector2, direction: Vector2, half_angle: float,
		length: float) -> void:
	var points := PackedVector2Array([at])
	var steps := 8
	for i in steps + 1:
		var angle := -half_angle + 2.0 * half_angle * i / steps
		points.append(at + direction.rotated(angle) * length)
	var colors := PackedColorArray([Color(YOU, 0.28)])
	for i in steps + 1:
		colors.append(Color(YOU, 0.0))
	ci.draw_polygon(points, colors)


## Another player: a round pip (party members get a ring).
static func draw_player(ci: CanvasItem, at: Vector2, size: float, party: bool, dead: bool) -> void:
	var color := DEAD if dead else (PARTY if party else OTHER_PLAYER)
	ci.draw_circle(at, size * 0.5 + 1.2, OUTLINE)
	ci.draw_circle(at, size * 0.5, color)
	if party:
		ci.draw_arc(at, size * 0.5 + 2.6, 0.0, TAU, 16, Color(PARTY, 0.85), 1.4, true)


## How enemy icons look (data/minimap.cfg [enemies]): one fighting (chasing,
## attacking or staggered: `enemy_fighting`) is bigger, bright, with a pale
## rim; one idle or walking home is a dimmer, muted red. The defaults here are
## the file's values (the legend and tests use them as they are).
class EnemyStyle:
	var fighting_color := Color(1.0, 0.16, 0.1)
	var idle_color := Color(0.62, 0.33, 0.3)
	var fighting_scale := 1.35
	var rim_color := Color(1.0, 0.86, 0.8)
	var rim_width := 1.3


## The enemy style from data/minimap.cfg [enemies].
static func enemy_style_from_tuning() -> EnemyStyle:
	var style := EnemyStyle.new()
	style.fighting_color = Tuning.get_value("minimap", "enemies", "fighting_color")
	style.idle_color = Tuning.get_value("minimap", "enemies", "idle_color")
	style.fighting_scale = float(Tuning.get_value("minimap", "enemies", "fighting_scale"))
	style.rim_color = Tuning.get_value("minimap", "enemies", "rim_color")
	style.rim_width = float(Tuning.get_value("minimap", "enemies", "rim_width"))
	return style


## Whether an enemy in brain mode `mode` (EnemyBrain.Mode, as the client draws
## it from its snapshots) is drawn as fighting: chasing, attacking or staggered.
## Idle and walking home (RETURN: it has given up) are not.
static func enemy_fighting(mode: int) -> bool:
	return mode == EnemyBrain.Mode.CHASE or mode == EnemyBrain.Mode.ATTACK \
			or mode == EnemyBrain.Mode.STAGGERED


## The width in pixels of an enemy icon drawn at `size` (fighting ones grow).
static func enemy_size(size: float, fighting: bool, style: EnemyStyle) -> float:
	return size * style.fighting_scale if fighting else size


## An enemy: a small diamond (the training dummy a muted square, never
## fighting). `fighting` (`enemy_fighting`) draws it bigger and brighter with
## a pale rim; `style` defaults to EnemyStyle's defaults.
static func draw_enemy(ci: CanvasItem, at: Vector2, size: float, dummy: bool, fighting := false,
		style: EnemyStyle = null) -> void:
	var r := size * 0.55
	if dummy:
		ci.draw_rect(Rect2(at - Vector2(r, r) * 0.8, Vector2(r, r) * 1.6), OUTLINE)
		ci.draw_rect(Rect2(at - Vector2(r, r) * 0.55, Vector2(r, r) * 1.1), DUMMY)
		return
	if style == null:
		style = EnemyStyle.new()
	r = enemy_size(size, fighting, style) * 0.55
	var rim := style.rim_width if fighting else 0.0
	ci.draw_colored_polygon(_diamond(at, r + rim + 1.3), OUTLINE)
	if rim > 0.0:
		ci.draw_colored_polygon(_diamond(at, r + rim), style.rim_color)
	ci.draw_colored_polygon(_diamond(at, r), style.fighting_color if fighting else style.idle_color)


static func _diamond(at: Vector2, r: float) -> PackedVector2Array:
	return PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r),
			at + Vector2(-r, 0)])


## A gather node of `visual` (ore, wood, fiber): ore a cut stone, wood a
## bushy tree crown on a short trunk, fiber a tuft of three thin blades;
## dimmed while depleted. A tier 2/3 node is a little bigger, its badge tinted
## and ringed in its tier's colour, with one pip per tier in a row over it;
## one above your level (`locked_level` > 0) is grey with that level beside it.
static func draw_node(ci: CanvasItem, at: Vector2, size: float, visual: String, available: bool,
		tier := 1, locked_level := 0) -> void:
	var color: Color = NODE_COLORS.get(visual, Color(0.8, 0.8, 0.8))
	if locked_level > 0:
		color = LOCKED
	var alpha := 1.0 if available else DEPLETED_ALPHA
	if not available:
		color = color.lerp(Color(0.6, 0.6, 0.6), 0.5)
	color.a = alpha
	var outline := Color(OUTLINE, OUTLINE.a * alpha)
	var tiered := TIER_RINGS.has(tier)
	size = tier_size(size, tier) if tiered else size
	var r := size * 0.5
	var ring := Color.WHITE
	if tiered:
		ring = TIER_RINGS[tier]
		if locked_level > 0:
			ring = ring.lerp(LOCKED, 0.6)
	# A dark badge behind the symbol so it reads on grass and forest alike
	# (tinted by a tier 2/3 node's colour).
	var badge := BADGE.lerp(Color(ring, BADGE.a), TIER_BADGE_TINT) if tiered else BADGE
	ci.draw_circle(at, r + 2.5, Color(badge, badge.a * alpha))
	if tiered:
		ci.draw_arc(at, r + 2.5, 0.0, TAU, 24, Color(OUTLINE, OUTLINE.a * alpha), TIER_RING_WIDTH + 1.6, true)
		ci.draw_arc(at, r + 2.5, 0.0, TAU, 24, Color(ring, 0.95 * alpha), TIER_RING_WIDTH, true)
		var pip := size * TIER_PIP_RADIUS
		for pip_at in tier_pips(at, size, tier):
			ci.draw_circle(pip_at, pip + 1.1, Color(OUTLINE, OUTLINE.a * alpha))
			ci.draw_circle(pip_at, pip, Color(ring, alpha))
	if locked_level > 0:
		var font := ThemeDB.fallback_font
		var font_size := maxi(8, roundi(size * 0.75))
		var text_at := at + Vector2(r + 4.0, font_size * 0.35)
		ci.draw_string_outline(font, text_at, str(locked_level), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
				3, Color(OUTLINE, OUTLINE.a * alpha))
		ci.draw_string(font, text_at, str(locked_level), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
				Color(LOCKED_TEXT, alpha))
	match visual:
		"wood":
			# The trunk first, so the crown sits over its top.
			ci.draw_line(at + Vector2(0, r * 0.3), at + Vector2(0, r * 1.15), outline, 3.0)
			ci.draw_line(at + Vector2(0, r * 0.3), at + Vector2(0, r * 1.05),
					Color(0.55, 0.38, 0.22, alpha), 1.4)
			_outlined(ci, crown_points(at + Vector2(0, -r * 0.2), r * 0.95), color, outline)
			# A lighter lobe for a bit of depth.
			ci.draw_circle(at + Vector2(-r * 0.3, -r * 0.5), r * 0.22, Color(color.lightened(0.35), alpha))
		"fiber":
			# A tuft: three thin pointed blades fanning up from one base, tied.
			var base := at + Vector2(0, r * 0.95)
			for lean: float in [-0.6, 0.6, 0.0]:  # the middle blade drawn on top
				var up := Vector2(sin(lean), -cos(lean))
				var length := r * (2.05 if lean == 0.0 else 1.75)
				var side := up.orthogonal() * r * 0.3
				var blade := PackedVector2Array([base, base + up * length * 0.45 + side,
						base + up * length, base + up * length * 0.45 - side])
				_outlined(ci, blade, color, outline)
			ci.draw_line(base + Vector2(-r * 0.35, -r * 0.3), base + Vector2(r * 0.35, -r * 0.3),
					outline, 1.6)
		_:  # ore and anything else: a cut stone
			var stone := PackedVector2Array([at + Vector2(-r * 0.5, -r), at + Vector2(r * 0.5, -r),
					at + Vector2(r, 0), at + Vector2(r * 0.5, r), at + Vector2(-r * 0.5, r),
					at + Vector2(-r, 0)])
			_outlined(ci, stone, color, outline)
			ci.draw_line(at + Vector2(-r * 0.5, -r * 0.2), at + Vector2(r * 0.4, r * 0.3),
					Color(color.lightened(0.45), alpha), 1.2)


## A tier 2/3 node's icon size: `size` grown by TIER_GROWTH per tier past 1.
## Pure.
static func tier_size(size: float, tier: int) -> float:
	return size * (1.0 + TIER_GROWTH * maxi(tier - 1, 0))


## The centres of a node's tier pips: none for tier 1, else `tier` of them in
## a row centred over the badge of an icon `size` wide at `at` (just above its
## ring, so they stay clear of the symbol and the locked level on the right).
## Pure.
static func tier_pips(at: Vector2, size: float, tier: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	if tier < 2:
		return out
	var spacing := size * TIER_PIP_SPACING
	var y := at.y - (size * 0.5 + 2.5 + TIER_RING_WIDTH * 0.5 + size * TIER_PIP_RADIUS * 0.6)
	for i in tier:
		out.append(Vector2(at.x + (i - (tier - 1) / 2.0) * spacing, y))
	return out


## A crafting station: an anvil.
static func draw_station(ci: CanvasItem, at: Vector2, size: float) -> void:
	var r := size * 0.5
	ci.draw_circle(at, r + 2.5, OUTLINE)
	ci.draw_circle(at, r + 1.2, Color(0.2, 0.15, 0.1, 0.95))
	var anvil := PackedVector2Array([at + Vector2(-r * 0.85, -r * 0.45), at + Vector2(r * 0.85, -r * 0.45),
			at + Vector2(r * 0.55, -r * 0.05), at + Vector2(r * 0.25, -r * 0.05),
			at + Vector2(r * 0.45, r * 0.55), at + Vector2(-r * 0.45, r * 0.55),
			at + Vector2(-r * 0.25, -r * 0.05), at + Vector2(-r * 0.6, -r * 0.05)])
	ci.draw_colored_polygon(anvil, STATION)


## An NPC: a head and shoulders on a round badge, with its quest mark
## (NpcDefs.MARK_*, "" = none) over it.
static func draw_npc(ci: CanvasItem, at: Vector2, size: float, mark := "") -> void:
	var r := size * 0.5
	ci.draw_circle(at, r + 1.4, OUTLINE)
	ci.draw_circle(at, r, NPC_BADGE)
	ci.draw_circle(at + Vector2(0.0, -r * 0.28), r * 0.3, NPC)
	var shoulders := PackedVector2Array()
	for i in 9:
		var angle := PI + PI * i / 8.0
		shoulders.append(at + Vector2(cos(angle) * r * 0.62, r * 0.62 + sin(angle) * r * 0.5))
	ci.draw_colored_polygon(shoulders, NPC)
	if MARK_COLORS.has(mark):
		draw_quest_mark(ci, at + Vector2(0.0, -r - size * 0.42), size * 0.7, mark)


## A quest mark: a diamond in the mark's colour (ember = to offer, gold = to
## turn in), the turn-in one with a dark dot.
static func draw_quest_mark(ci: CanvasItem, at: Vector2, size: float, mark: String) -> void:
	var r := size * 0.5
	var color: Color = MARK_COLORS.get(mark, NpcVisual.OFFER_COLOR)
	var diamond := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r * 0.7, 0),
			at + Vector2(0, r), at + Vector2(-r * 0.7, 0)])
	_outlined(ci, diamond, color, OUTLINE)
	if mark == NpcDefs.MARK_TURN_IN:
		ci.draw_circle(at, r * 0.2, OUTLINE)


## A spawn shrine: a small flame.
static func draw_shrine(ci: CanvasItem, at: Vector2, size: float) -> void:
	var r := size * 0.5
	var flame := PackedVector2Array([at + Vector2(0, -r * 1.2), at + Vector2(r * 0.55, -r * 0.1),
			at + Vector2(r * 0.6, r * 0.45), at + Vector2(0, r * 0.85), at + Vector2(-r * 0.6, r * 0.45),
			at + Vector2(-r * 0.55, -r * 0.1)])
	_outlined(ci, flame, SHRINE, OUTLINE)
	ci.draw_circle(at + Vector2(0, r * 0.3), r * 0.28, Color(1.0, 0.9, 0.5))


## An enemy camp: a red ring with crossed ticks (where its enemies live).
static func draw_camp(ci: CanvasItem, at: Vector2, size: float, alpha: float) -> void:
	var r := size * 0.5
	ci.draw_arc(at, r + 1.0, 0.0, TAU, 20, Color(OUTLINE, 0.8 * alpha), 3.5, true)
	ci.draw_arc(at, r, 0.0, TAU, 20, Color(CAMP, alpha), 1.8, true)
	var d := r * 0.5
	ci.draw_line(at + Vector2(-d, -d), at + Vector2(d, d), Color(CAMP, alpha), 1.6, true)
	ci.draw_line(at + Vector2(d, -d), at + Vector2(-d, d), Color(CAMP, alpha), 1.6, true)


## A bushy tree crown around `center`, about `radius` across from it: a
## round outline of `lobes` bumps (scalloped like leaves), its bottom cut flat
## at 0.6 of the radius where the trunk comes out. A simple polygon (each point
## at its own angle from the center), closed by the draw. Pure.
static func crown_points(center: Vector2, radius: float, lobes := 6, steps := 48) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in steps:
		var angle := TAU * i / steps
		var bump := sqrt(absf(sin(angle * lobes * 0.5)))
		var reach := radius * (0.8 + 0.2 * bump)
		var point := Vector2(cos(angle), sin(angle)) * reach
		point.y = minf(point.y, radius * 0.6)
		points.append(center + point)
	return points


static func _outlined(ci: CanvasItem, points: PackedVector2Array, color: Color, outline: Color) -> void:
	ci.draw_colored_polygon(points, color)
	var loop := points.duplicate()
	loop.append(points[0])
	ci.draw_polyline(loop, outline, 1.4, true)
