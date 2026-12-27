class_name ItemIcon
extends Control
## An item's symbol, drawn in code (no art files): a small dark tile with an
## edge and glyph in the item's rarity colour (resources: a neutral one), and
## an anvil badge in the corner for crafted gear. Which symbol comes from the
## item data (ItemDef.icon_id(): items.cfg `icon`, or the slot and the weapon
## file's `ranged`). Used by the inventory's cards and the loot feed.
## With [astra_art] item_icons on (a client with a screen), an item that has
## Astra's painted icon (assets/icons/items/<item id>.png, Inventory v4: 116
## gear, wing, trinket, material and quest icons) shows it on the same tile instead of the glyph.

## Glyph and edge colour of resources (they have no rarity).
const RESOURCE_COLOR := Color(0.8, 0.76, 0.68)
const EMPTY_COLOR := Color(0.4, 0.4, 0.45)
## The crafted badge (an anvil).
const CRAFTED_COLOR := Color(1.0, 0.8, 0.4)

## Folder of Astra's item icons, one <item id>.png each.
const ART_DIR := "res://assets/icons/items/"

## One of ItemDatabase.ICONS (or "" for a blank tile).
var icon := ""
## Astra's painted icon, drawn in place of the glyph (art_for()), or null.
var art: Texture2D
var color := EMPTY_COLOR
## False draws the dim "empty slot" look.
var filled := true
var crafted := false


## A tile for `item` (null: an empty tile showing `empty_icon`), `side` px square.
static func for_item(item: Item, db: ItemDatabase, side: float, empty_icon := "") -> ItemIcon:
	var tile := ItemIcon.new()
	tile.custom_minimum_size = Vector2(side, side)
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE  # the card shows the tooltip
	if item == null:
		tile.icon = empty_icon
		tile.filled = false
		return tile
	var def: ItemDatabase.ItemDef = db.items.get(item.item_id)
	tile.icon = def.icon_id() if def else ""
	tile.art = art_for(item.item_id)
	tile.color = resource_color(def) if def == null or def.is_resource() else item.rarity_color(db)
	tile.crafted = item.crafted
	return tile


## Astra's painted icon for `item_id` when this client draws them, else null.
static func art_for(item_id: String) -> Texture2D:
	if not AstraArt.wanted("item_icons"):
		return null
	var path := ART_DIR + item_id + ".png"
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## A resource's icon colour: its items.cfg icon_color (a tier's colour), else
## RESOURCE_COLOR.
static func resource_color(def: ItemDatabase.ItemDef) -> Color:
	return def.icon_color if def != null and def.icon_color.a > 0.0 else RESOURCE_COLOR


func _draw() -> void:
	var box := Rect2(Vector2.ZERO, size)
	var back := Color(color, 0.2) if filled else Color(0.05, 0.05, 0.07, 0.6)
	draw_rect(box, Color(0.04, 0.045, 0.06, 0.9))
	draw_rect(box, back)
	draw_rect(box.grow(-0.5), Color(color, 0.95 if filled else 0.6), false, 1.0)
	var glyph := color.lightened(0.25) if filled else Color(EMPTY_COLOR, 0.8)
	var pad := maxf(1.0, size.x * 0.08)
	if art and filled:
		draw_texture_rect(art, box.grow(-pad * 0.5), false)
	else:
		draw_set_transform(Vector2(pad, pad), 0.0, (size - Vector2(pad, pad) * 2.0) / 24.0)
		draw_glyph(self, icon, glyph, back)
		draw_set_transform(Vector2.ZERO)
	if crafted:
		_draw_anvil_badge()


## An anvil in a dark disc over the bottom-right corner.
func _draw_anvil_badge() -> void:
	var r := clampf(size.x * 0.3, 6.0, 11.0)
	var center := size - Vector2(r, r) + Vector2(1, 1)
	draw_circle(center, r, Color(0.06, 0.05, 0.03, 0.95))
	draw_circle(center, r, CRAFTED_COLOR, false, 1.0)
	# The anvil on a 14 x 9 grid around the disc's centre: a pointed horn on
	# the left, a flat face, a waist and a wide foot.
	var s := r / 8.5
	var o := center - Vector2(7, 4.5) * s
	var points := PackedVector2Array()
	for p: Vector2 in [Vector2(0, 0.4), Vector2(4.5, 0), Vector2(14, 0), Vector2(14, 3),
			Vector2(10, 3), Vector2(9.5, 5.5), Vector2(12, 7), Vector2(12, 9), Vector2(3.5, 9),
			Vector2(3.5, 7), Vector2(6, 5.5), Vector2(5.5, 3), Vector2(3.5, 2.6)]:
		points.append(o + p * s)
	draw_colored_polygon(points, CRAFTED_COLOR)


## Draws symbol `icon` on a 24 x 24 grid (the caller sets the transform).
## `back` is the tile's colour behind it (for cut-outs).
static func draw_glyph(ci: CanvasItem, icon: String, glyph: Color, back: Color) -> void:
	var dark := Color(back.darkened(0.6), 1.0)
	match icon:
		"sword":  # one blade (an empty weapon slot)
			ci.draw_line(Vector2(5, 19), Vector2(17, 7), glyph, 2.5)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(16, 5), Vector2(19, 5),
					Vector2(19, 8), Vector2(17, 7)]), glyph)
			ci.draw_line(Vector2(4, 14), Vector2(10, 20), glyph, 2.0)
		"melee":  # crossed swords
			for flip in [false, true]:
				var f := func(p: Vector2) -> Vector2: return Vector2(24.0 - p.x, p.y) if flip else p
				ci.draw_line(f.call(Vector2(7, 17)), f.call(Vector2(20.5, 3.5)), glyph, 2.2)  # blade
				ci.draw_line(f.call(Vector2(7, 17)), f.call(Vector2(4, 20)), glyph, 1.4)  # grip
				ci.draw_line(f.call(Vector2(5, 15)), f.call(Vector2(9, 19)), glyph, 2.2)  # guard
				ci.draw_circle(f.call(Vector2(3.5, 20.5)), 1.3, glyph)  # pommel
		"ranged":  # a bow with an arrow
			ci.draw_arc(Vector2(1, 12), 11.5, -1.1, 1.1, 12, glyph, 2.2)  # limbs
			var tip := Vector2(1, 12) + Vector2.from_angle(1.1) * 11.5
			ci.draw_line(Vector2(tip.x, 24.0 - tip.y), tip, glyph, 0.8)  # string
			ci.draw_line(Vector2(4, 12), Vector2(19, 12), glyph, 1.5)  # shaft
			ci.draw_colored_polygon(PackedVector2Array([Vector2(23, 12), Vector2(18.5, 9.5),
					Vector2(18.5, 14.5)]), glyph)  # head
			ci.draw_line(Vector2(4, 12), Vector2(2, 9.5), glyph, 1.2)  # fletching
			ci.draw_line(Vector2(4, 12), Vector2(2, 14.5), glyph, 1.2)
		"head":  # helmet
			var dome := PackedVector2Array()
			for i in 9:
				dome.append(Vector2(12, 14) + Vector2.from_angle(PI + PI * i / 8.0) * 8.0)
			ci.draw_colored_polygon(dome, glyph)
			ci.draw_rect(Rect2(3, 14, 18, 3), glyph)  # brim
			ci.draw_rect(Rect2(11, 7, 2, 7), dark)  # nose guard gap
		"chest":  # chestplate
			ci.draw_colored_polygon(PackedVector2Array([Vector2(8, 4), Vector2(10, 4),
					Vector2(12, 7), Vector2(14, 4), Vector2(16, 4), Vector2(21, 8),
					Vector2(18, 12), Vector2(17, 11), Vector2(17, 20), Vector2(7, 20),
					Vector2(7, 11), Vector2(6, 12), Vector2(3, 8)]), glyph)
		"legs":  # legwear
			ci.draw_rect(Rect2(6, 4, 12, 4), glyph)  # belt
			ci.draw_colored_polygon(PackedVector2Array([Vector2(6, 9), Vector2(11.5, 9),
					Vector2(10.5, 21), Vector2(6, 21)]), glyph)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(12.5, 9), Vector2(18, 9),
					Vector2(18, 21), Vector2(13.5, 21)]), glyph)
		"wings":
			ci.draw_colored_polygon(PackedVector2Array([Vector2(11, 9), Vector2(5, 4),
					Vector2(2, 8), Vector2(3, 14), Vector2(6, 18), Vector2(11, 14)]), glyph)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(13, 9), Vector2(19, 4),
					Vector2(22, 8), Vector2(21, 14), Vector2(18, 18), Vector2(13, 14)]), glyph)
			ci.draw_circle(Vector2(12, 11), 1.6, glyph)
		"seal":  # a wax seal on two ribbons, a flame pressed into it
			ci.draw_colored_polygon(PackedVector2Array([Vector2(8, 13), Vector2(12, 15),
					Vector2(9, 23), Vector2(7, 20), Vector2(4, 21)]), glyph.darkened(0.25))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(16, 13), Vector2(12, 15),
					Vector2(15, 23), Vector2(17, 20), Vector2(20, 21)]), glyph.darkened(0.25))
			ci.draw_circle(Vector2(12, 10), 7.5, glyph)
			ci.draw_circle(Vector2(12, 10), 5.6, dark, false, 0.9)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(12, 5.5), Vector2(14.6, 10),
					Vector2(13.6, 13), Vector2(10.4, 13), Vector2(9.4, 10)]), dark)
		"cinder":  # a cracked coal with sparks over it
			ci.draw_colored_polygon(PackedVector2Array([Vector2(4, 16), Vector2(7, 11),
					Vector2(13, 9), Vector2(19, 12), Vector2(20, 17), Vector2(16, 21),
					Vector2(8, 21)]), glyph.darkened(0.35))
			ci.draw_polyline(PackedVector2Array([Vector2(6, 16), Vector2(10, 14), Vector2(12, 17),
					Vector2(18, 15)]), glyph.lightened(0.4), 1.6)
			ci.draw_line(Vector2(12, 17), Vector2(13, 20.5), glyph.lightened(0.4), 1.4)
			ci.draw_circle(Vector2(8, 6), 1.3, glyph)
			ci.draw_circle(Vector2(13, 4), 1.0, glyph)
			ci.draw_circle(Vector2(16.5, 7), 1.2, glyph)
		"ore":  # a rough chunk with veins
			ci.draw_colored_polygon(PackedVector2Array([Vector2(3, 15), Vector2(6, 8),
					Vector2(12, 4), Vector2(18, 6), Vector2(21, 12), Vector2(19, 19),
					Vector2(11, 21), Vector2(5, 19)]), glyph)
			ci.draw_line(Vector2(7, 11), Vector2(11, 13), dark, 1.2)
			ci.draw_line(Vector2(11, 13), Vector2(10, 17), dark, 1.2)
			ci.draw_line(Vector2(14, 8), Vector2(17, 13), dark, 1.2)
			ci.draw_circle(Vector2(15, 16), 1.3, dark)
		"ingot":  # a bar: front face, lighter top
			ci.draw_colored_polygon(PackedVector2Array([Vector2(2, 19), Vector2(22, 19),
					Vector2(19, 12), Vector2(5, 12)]), glyph)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(5, 12), Vector2(19, 12),
					Vector2(17, 8), Vector2(7, 8)]), glyph.lightened(0.35))
			ci.draw_line(Vector2(5, 12), Vector2(19, 12), dark, 0.8)
		"log":  # a log with its cut end showing rings
			ci.draw_rect(Rect2(4, 7, 14, 10), glyph)
			ci.draw_circle(Vector2(4, 12), 5.0, glyph)
			ci.draw_line(Vector2(5, 10), Vector2(14, 10), dark, 0.8)  # bark
			ci.draw_line(Vector2(3, 14.5), Vector2(12, 14.5), dark, 0.8)
			ci.draw_circle(Vector2(18, 12), 5.0, glyph.lightened(0.35))
			ci.draw_circle(Vector2(18, 12), 3.0, dark, false, 0.8)
			ci.draw_circle(Vector2(18, 12), 0.9, dark)
		"plank":  # two boards with grain
			for board: Rect2 in [Rect2(2, 6, 20, 5), Rect2(2, 13, 20, 5)]:
				ci.draw_rect(board, glyph)
				var y := board.position.y + board.size.y * 0.5
				ci.draw_line(Vector2(5, y), Vector2(13, y), dark, 0.8)
				ci.draw_circle(Vector2(18, y), 0.8, dark)
		"fiber":  # a wheat-like stalk
			ci.draw_line(Vector2(12, 22), Vector2(12, 5), glyph, 1.2)
			for i in 4:
				var y := 7.0 + i * 3.4
				for side in [-1.0, 1.0]:
					ci.draw_colored_polygon(PackedVector2Array([Vector2(12, y + 2.0),
							Vector2(12 + side * 2.0, y + 1.6), Vector2(12 + side * 4.0, y - 1.6),
							Vector2(12 + side * 1.0, y - 0.4)]), glyph)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(12, 1.5), Vector2(13.4, 4.5),
					Vector2(12, 7), Vector2(10.6, 4.5)]), glyph)
			ci.draw_line(Vector2(12, 20), Vector2(7, 16), glyph, 1.0)  # leaf
		"cloth":  # a folded stack
			for i in 3:
				var fold := Rect2(3 + i, 15 - i * 5, 18 - i * 2, 5)
				ci.draw_rect(fold, glyph if i % 2 == 0 else glyph.lightened(0.25))
				ci.draw_circle(Vector2(fold.position.x, fold.position.y + 2.5), 2.5,
						glyph.darkened(0.15))  # the folded edge
				ci.draw_line(fold.position, fold.position + Vector2(fold.size.x, 0), dark, 0.8)
		"hide":  # a stretched pelt: a body with four leg flaps and a neck
			ci.draw_colored_polygon(PackedVector2Array([Vector2(12, 2), Vector2(14, 5),
					Vector2(19, 4), Vector2(17, 9), Vector2(18, 15), Vector2(21, 20),
					Vector2(15, 19), Vector2(12, 22), Vector2(9, 19), Vector2(3, 20),
					Vector2(6, 15), Vector2(7, 9), Vector2(5, 4), Vector2(10, 5)]), glyph)
			ci.draw_line(Vector2(12, 6), Vector2(12, 19), dark, 0.8)  # the spine
		"leather":  # a rolled hide tied with a strap
			ci.draw_rect(Rect2(3, 8, 18, 8), glyph)
			ci.draw_circle(Vector2(20, 12), 4.0, glyph.lightened(0.2))
			ci.draw_arc(Vector2(20, 12), 2.2, 0.0, TAU, 12, dark, 0.8)  # the roll's end
			ci.draw_line(Vector2(10, 7), Vector2(10, 17), dark, 1.6)  # the strap
			ci.draw_line(Vector2(3, 16), Vector2(1, 19), glyph, 1.2)  # the loose end
		"thorn":  # a curved briar spike with side barbs
			ci.draw_colored_polygon(PackedVector2Array([Vector2(5, 21), Vector2(9, 21),
					Vector2(14, 12), Vector2(20, 3), Vector2(11, 11)]), glyph)
			for barb: Array in [[Vector2(10, 15), Vector2(6, 12)], [Vector2(13, 11), Vector2(17, 13)]]:
				ci.draw_line(barb[0], barb[1], glyph, 1.4)
			ci.draw_line(Vector2(9, 19), Vector2(15, 10), dark, 0.8)
		"brand":  # a torch: a wrapped stick and its flame
			ci.draw_line(Vector2(7, 22), Vector2(13, 11), glyph.darkened(0.2), 2.6)
			ci.draw_line(Vector2(10, 16), Vector2(13, 17.5), dark, 0.8)  # binding
			ci.draw_colored_polygon(PackedVector2Array([Vector2(11, 12), Vector2(10, 7),
					Vector2(14, 1.5), Vector2(14.5, 5.5), Vector2(18, 4), Vector2(17.5, 10),
					Vector2(14.5, 13)]), glyph.lightened(0.3))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(13, 11), Vector2(13.5, 7.5),
					Vector2(15.5, 6), Vector2(16, 10)]), dark)
		"clasp":  # a feather-shaped clasp: a ring and a vane
			ci.draw_circle(Vector2(8, 16), 5.0, glyph, false, 2.0)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(11, 13), Vector2(15, 6),
					Vector2(21, 2), Vector2(19, 9), Vector2(13, 15)]), glyph)
			ci.draw_line(Vector2(12, 14), Vector2(20, 3), dark, 0.8)  # the quill
		"key":  # a ring, a shank and two teeth
			ci.draw_circle(Vector2(7, 7), 4.0, glyph, false, 2.4)
			ci.draw_line(Vector2(10, 10), Vector2(20, 20), glyph, 2.6)
			ci.draw_line(Vector2(16, 16), Vector2(19, 13), glyph, 2.2)
			ci.draw_line(Vector2(19, 19), Vector2(22, 16), glyph, 2.2)
		"badge":  # a small shield with a flame cut in it
			ci.draw_colored_polygon(PackedVector2Array([Vector2(4, 3), Vector2(20, 3),
					Vector2(20, 12), Vector2(12, 21), Vector2(4, 12)]), glyph)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(12, 5), Vector2(15, 11),
					Vector2(12, 15), Vector2(9, 11)]), dark)
		"letter":  # a folded letter with a wax seal
			ci.draw_rect(Rect2(3, 6, 18, 13), glyph)
			ci.draw_polyline(PackedVector2Array([Vector2(3, 6), Vector2(12, 13), Vector2(21, 6)]),
					dark, 1.0)  # the flap's fold
			ci.draw_circle(Vector2(12, 13.5), 2.6, Color(0.7, 0.18, 0.15))  # the seal
		"fish":  # a fish, its tail to the right
			ci.draw_colored_polygon(PackedVector2Array([Vector2(1.5, 12.5), Vector2(5, 8.5),
					Vector2(10, 7), Vector2(15, 9), Vector2(17.5, 11.5), Vector2(22.5, 6.5),
					Vector2(21.5, 12.5), Vector2(22.5, 18.5), Vector2(17.5, 13.5), Vector2(15, 16),
					Vector2(10, 18), Vector2(5, 16.5)]), glyph)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(8, 7.2), Vector2(12, 3.5),
					Vector2(14, 8.4)]), glyph.darkened(0.2))  # the back fin
			ci.draw_arc(Vector2(5.5, 12.5), 3.4, -0.9, 0.9, 8, dark, 0.9)  # the gill
			ci.draw_circle(Vector2(5, 11), 0.9, dark)
		"meal":  # a steaming bowl
			ci.draw_colored_polygon(PackedVector2Array([Vector2(2, 12), Vector2(22, 12),
					Vector2(20, 17.5), Vector2(16, 20.5), Vector2(8, 20.5), Vector2(4, 17.5)]), glyph)
			ci.draw_rect(Rect2(1.5, 10.8, 21, 1.8), glyph.lightened(0.25))
			for x: float in [8.0, 12.0, 16.0]:
				ci.draw_polyline(PackedVector2Array([Vector2(x, 8.8), Vector2(x - 1.2, 6.8),
						Vector2(x + 0.8, 5.0), Vector2(x - 0.4, 2.8)]), Color(glyph, 0.75), 1.1)
		_:  # unknown: a question mark
			ci.draw_string(ThemeDB.fallback_font, Vector2(7, 19), "?", HORIZONTAL_ALIGNMENT_LEFT,
					-1, 18, glyph)
