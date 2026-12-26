class_name Sfx
extends RefCounted
## Plays sounds from anywhere in the game: Sfx.play("ui_click"),
## Sfx.play_at("slam", position). Sound ids are data/audio.cfg's; an unknown
## one is silent. Every call does nothing on a server, in tests and on a client
## without sound (no AudioDirector), so game code never has to ask, and nothing
## here returns anything the game could depend on.

## The client's /root/Main/Audio while it exists.
static var director: AudioDirector


## A flat sound: menus, notices, things that happen to you.
static func play(id: String, db := 0.0) -> void:
	if is_instance_valid(director):
		director.play(id, db)


## A sound in the world, `delay` s from now.
static func play_at(id: String, at: Vector3, db := 0.0, delay := 0.0, pitch := 1.0) -> void:
	if is_instance_valid(director):
		director.play_at(id, at, db, delay, pitch)


## A fanfare (assets/audio/stings/): the music dips under it.
static func sting(id: String) -> void:
	if is_instance_valid(director):
		director.sting("stings/" + id)


## A hit as the client shows it (World._show_hit; result: World.HIT_*).
static func hit(attacker_id: int, target: Node3D, result: int) -> void:
	if is_instance_valid(director):
		director.world_sounds.hit(attacker_id, target, result)


## A zone appeared, `age` ticks old (more than 0: it was there before we came near).
static func zone(params: ZoneParams, visual: Node3D, age: int) -> void:
	if is_instance_valid(director):
		director.world_sounds.zone(params, visual, age)


static func zone_triggered(kind: String, at: Vector3) -> void:
	play_at(SoundDefs.current().zone(kind, "trigger") if is_instance_valid(director) else "", at)


## The best item's rarity decides what a drop sounds like (loot.cfg's ids).
static func loot_drop(items: Array[Item], db: ItemDatabase, at: Vector3) -> void:
	if not is_instance_valid(director):
		return
	var best := ""
	for item in items:
		if director.has_sound("loot_" + item.rarity) and (best.is_empty()
				or db.rarity_order.find(item.rarity) > db.rarity_order.find(best)):
			best = item.rarity
	play_at("loot_" + (best if not best.is_empty() else "common"), at)


## A gather node gave its last piece.
static func node_emptied(node: GatherNode) -> void:
	var params := GatherNodeParams.get_kind(node.kind) if is_instance_valid(director) else null
	if params:
		play_at(str(Tuning.get_optional("audio", "gathering", params.tradeskill, "")), node.position)


## The Sound tab moved a slider.
static func volumes_changed() -> void:
	if is_instance_valid(director):
		director.apply_volumes()
