class_name NpcWeapons
extends RefCounted
## The weapon an NPC carries at rest (client, drawing only): the players' own
## weapon models (Player's scene and builders, so a new model shows on both),
## in the same hands and grips. Long weapons stand upright in the fist, heavy
## heads rest on the ground beside the foot. NpcVisual moves them with the hands.

## How a weapon is carried standing still: as gripped, upright (staves and
## polearms), or head down.
enum Rest { HELD, UPRIGHT, HEAD_DOWN }

const _H := CharacterModel.Grip.HILT
const _F := CharacterModel.Grip.FIST
## Weapon id -> [[Player's pivot, right hand, grip, rest]...].
const PARTS := {
	"broadsword": [["_sword_pivot", true, _H, Rest.HELD],
			["_shield_pivot", false, CharacterModel.Grip.SHIELD, Rest.HELD]],
	"spear": [["_spear_pivot", true, _H, Rest.UPRIGHT]],
	"dual_axes": [["_axe_right_pivot", true, _H, Rest.HELD], ["_axe_left_pivot", false, _H, Rest.HELD]],
	"halberd": [["_halberd_pivot", true, _H, Rest.UPRIGHT]],
	"greataxe": [["_greataxe_pivot", true, _H, Rest.HEAD_DOWN]],
	"war_hammer": [["_hammer_pivot", true, _H, Rest.HEAD_DOWN]],
	"dual_talons": [["_talon_right", true, _F, Rest.HELD], ["_talon_left", false, _F, Rest.HELD]],
	"throwing_knives": [["_knife_right", true, _H, Rest.HELD], ["_knife_left", false, _H, Rest.HELD]],
	"longbow": [["_bow", false, CharacterModel.Grip.BOW, Rest.HELD]],
	"crossbow": [["_crossbow", true, _F, Rest.HELD]],
	"firebolts": [["_wrap_right", true, _F, Rest.HELD], ["_wrap_left", false, _F, Rest.HELD]],
	"great_staff": [["_staff", true, _H, Rest.UPRIGHT]],
	"gauntlet": [["_gauntlet", true, _F, Rest.HELD]],
	"dual_shortstaffs": [["_shortstaff_right", true, _H, Rest.HELD],
			["_shortstaff_left", false, _H, Rest.HELD]],
	"longstaff": [["_longstaff", true, _H, Rest.UPRIGHT]],
}


## One carried model.
class Held:
	var pivot: Node3D
	var right := true
	var grip := Transform3D.IDENTITY
	var rest := Rest.HELD


static func has(weapon_id: String) -> bool:
	return PARTS.has(weapon_id)


## The models of `weapon_id`, each a loose node for the caller to add ([] = an
## unknown weapon). A Player is made, never put in the tree, for its models.
static func build(weapon_id: String) -> Array[Held]:
	var out: Array[Held] = []
	if not has(weapon_id):
		return out
	var player := (load("res://game/player/player.tscn") as PackedScene).instantiate() as Player
	player.build_weapon_models()
	for part: Array in PARTS[weapon_id]:
		var held := Held.new()
		held.pivot = player.get(part[0])
		held.right = part[1]
		held.grip = CharacterModel.grip(part[2], part[1])
		held.rest = part[3]
		held.pivot.get_parent().remove_child(held.pivot)
		held.pivot.visible = true
		out.append(held)
	player.free()
	return out


## Where a held model sits in `hand` (its frame in the body's space, +Y up):
## its grip, turned for its rest. Pure.
static func placed(held: Transform3D, hand: Transform3D, rest: Rest) -> Transform3D:
	if rest == Rest.HELD:
		return hand * held
	var way := Vector3.UP if rest == Rest.UPRIGHT else Vector3.DOWN
	return hand * CharacterModel.point_toward(held, hand.basis.inverse() * way, 1.0)
