class_name HitFeedback
## Floating combat text ("-80", "Blocked", "Evaded", ...) over whoever was hit.
## Client only, placeholder look (to be replaced by real VFX). Tuning:
## data/combat.cfg [combat_text]. Labels over one target never overlap: a new
## one takes a free slot beside or above the ones still showing
## (CombatTextLayout).

## Metadata on our labels: where CombatTextLayout placed it (Vector2, meters)
## and when it was made (Time.get_ticks_msec()).
const META_OFFSET := &"combat_text_offset"
const META_BORN := &"combat_text_born"


static func _tuning(key: String) -> Variant:
	return Tuning.get_value("combat", "combat_text", key)


## The live labels over `parent`: (offset x, offset y, seconds risen) each.
## A label stops rising after `rise_time` s (it fades out where it stopped).
static func live_labels(parent: Node3D, now_msec: int, rise_time: float) -> Array[Vector3]:
	var live: Array[Vector3] = []
	for child in parent.get_children():
		if child is Label3D and child.has_meta(META_OFFSET) and not child.is_queued_for_deletion():
			var offset: Vector2 = child.get_meta(META_OFFSET)
			var age := minf((now_msec - int(child.get_meta(META_BORN))) / 1000.0, rise_time)
			live.append(Vector3(offset.x, offset.y, age))
	return live


static func spawn_label(parent: Node3D, height: float, damage: float, result: int) -> void:
	var pixel_size: float = _tuning("pixel_size")
	var rise: float = _tuning("rise")
	var duration: float = _tuning("duration")
	var layout := CombatTextLayout.new(
			Vector2(_tuning("slot_spacing_x"), _tuning("slot_spacing_y")),
			rise / duration if duration > 0.0 else 0.0)
	var now := Time.get_ticks_msec()
	var slot := layout.place(live_labels(parent, now, duration))
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.pixel_size = pixel_size
	label.font_size = 56
	label.outline_size = 10
	# Sideways along the screen (the label's own plane, in its pixels), up in the world.
	label.offset = Vector2(slot.x / pixel_size, 0.0)
	label.position = Vector3(0.0, height + slot.y, 0.0)
	label.set_meta(META_OFFSET, slot)
	label.set_meta(META_BORN, now)
	match result:
		World.HIT_EVADED:
			label.text = "Evaded"
			label.modulate = Color(0.75, 0.9, 1.0)
		World.HIT_BLOCKED:
			label.text = "Blocked" if damage <= 0.0 else "Blocked -%d" % damage
			label.modulate = Color(0.8, 0.85, 0.9)
		World.HIT_GUARD_BROKEN:
			label.text = "Guard broken!" if damage <= 0.0 else "Guard broken! -%d" % damage
			label.modulate = Color(1.0, 0.55, 0.15)
		World.HIT_PARRIED:
			label.text = "Parried!"
			label.modulate = Color(0.55, 0.85, 1.0)
		World.HIT_STATUS_DAMAGE:
			# Damage over time (bleed): smaller, darker red, no flash.
			label.text = "-%d" % damage
			label.font_size = 40
			label.modulate = Color(0.85, 0.15, 0.25)
		World.HIT_HEALED:
			# Healing (Pyre Heart): green, smaller, no flash.
			label.text = "+%d" % damage
			label.font_size = 40
			label.modulate = Color(0.45, 1.0, 0.45)
		World.HIT_DEFEATED:
			label.text = "-%d  Defeated!" % damage
			label.modulate = Color(1.0, 0.3, 0.2)
		World.HIT_ABSORBED:
			# A hit a Ward shield took all of (Gauntlet).
			label.text = "Absorbed"
			label.modulate = Color(0.6, 0.85, 1.0)
		World.HIT_SHIELDED:
			# A boss's shield took it (BossShield: a warder still lives).
			label.text = "Shielded"
			label.modulate = Color(0.6, 0.85, 1.0)
		World.HIT_CRITICAL:
			# A crit (Headsman): bigger, orange.
			label.text = "Critical! -%d" % damage
			label.font_size = 68
			label.modulate = Color(1.0, 0.55, 0.1)
		World.HIT_UNSHAKEN:
			# Hyper armor refused the stagger or knockback (Juggernaut heavies).
			label.text = "Unshaken -%d" % damage
			label.modulate = Color(0.95, 0.75, 0.45)
		_:
			label.text = "-%d" % damage
			label.modulate = Color(1.0, 0.85, 0.3)
	parent.add_child(label)
	var tween := label.create_tween()
	tween.set_parallel()
	tween.tween_property(label, "position:y", height + slot.y + rise, duration)
	tween.tween_property(label, "modulate:a", 0.0, duration).set_delay(_tuning("fade_delay"))
	tween.chain().tween_callback(label.queue_free)


## Whether a result should flash the target red.
static func flashes(result: int) -> bool:
	return result in [World.HIT_DAMAGED, World.HIT_CRITICAL, World.HIT_UNSHAKEN, World.HIT_DEFEATED,
			World.HIT_GUARD_BROKEN]
