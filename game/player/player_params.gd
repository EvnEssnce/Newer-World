class_name PlayerParams
extends RefCounted
## Player tuning in simulation units (ticks, m/s, radians). The game builds one
## from data/movement.cfg, data/combat.cfg and every data/weapon_*.cfg with
## current(); tests build their own with fixed values.

# Movement
var move_speed := 0.0
var ground_acceleration := 0.0
var ground_deceleration := 0.0
var air_acceleration := 0.0
var jump_velocity := 0.0
## An air jump's upward speed as a fraction of jump_velocity (Second Wind).
var air_jump_velocity_multiplier := 1.0
## Holding jump keeps jumping each time the player lands (the old behaviour);
## false = a ground jump needs a fresh press (PlayerState.jump_pressed).
var jump_repeat_while_held := false

# Glide ([glide]; PlayerState.step_glide)
## The wing level that glides; 0 = nobody does.
var glide_min_wing_level := 0
var glide_speed := 8.0
var glide_acceleration := 14.0
var glide_fall_speed := 1.2
var glide_braking := 40.0
var glide_start_fall_speed := 1.0
## Most ticks of gliding per time in the air.
var glide_ticks := 120
var glide_cooldown_ticks := 0
var glide_in_combat := true
var gravity := 0.0
## Radians per second.
var turn_speed := 0.0

# Stamina
var max_stamina := 0.0
var stamina_regen_per_tick := 0.0
var stamina_regen_delay_ticks := 0

# Dodge
var dodge_stamina_cost := 0.0
var dodge_ticks := 0
## Ticks after a roll ends before the next dodge can start.
var dodge_cooldown_ticks := 0
## Meters per second during the roll.
var dodge_speed := 0.0
## I-frames cover dodge ticks in [iframe_start_tick, iframe_end_tick).
var iframe_start_tick := 0
var iframe_end_tick := 0
var dodge_buffer_ticks := 0
## Dodges allowed per time in the air. 0 = ground only.
var max_air_dodges := 0
## Most horizontal speed (m/s) left when an air dodge ends (0 = no limit); only
## while hovering (Updraft) if dodge_air_exit_hover_only. PlayerMovement.after_air_dodge.
var dodge_air_exit_speed := 0.0
var dodge_air_exit_hover_only := true

# Health
var max_health := 0.0
var respawn_ticks := 0

# Weapons. Attacks and abilities come from the equipped weapon
# (PlayerState.weapon()).
## Every weapon by id.
var weapons: Dictionary[String, WeaponParams] = {}
## Used for a weapon id that isn't in `weapons`: a state with no loadout yet
## (tests, or a client before its first snapshot).
var default_weapon := WeaponParams.new()
var swap_ticks := 0
var swap_buffer_ticks := 0
var ability_buffer_ticks := 0

# Block
## Full width of the protected arc in front of the blocker, radians.
var block_arc := 0.0
## Fraction of a blocked hit's damage that still gets through.
var block_damage_taken := 0.0
var block_move_multiplier := 0.0
var block_regen_multiplier := 0.0
## Radians per second the facing tracks the aim while blocking.
var block_turn_speed := 0.0
var guard_break_stagger_ticks := 0

## The camera's aim (data/camera.cfg): attacks face the crosshair's line
## (AimRay.attack_facing). Tests' default has no shoulder offset (faces aim_yaw).
var aim := AimRay.Params.new()

# Statuses
## Every status effect (data/status_effects.cfg). PlayerState.statuses refers
## to them by index.
var statuses := StatusDefs.new()
# Forced movement limits (any attack's force_*), meters. Also used for enemies.
var force_max_distance := 0.0
var force_max_height := 0.0
## A pull stops this far from the puller (center to center).
var force_pull_gap := 0.0
## A critical hit's damage multiplier ([crit] in combat.cfg; server).
var crit_damage_multiplier := 1.0
## Backstabs ([backstab] in combat.cfg; server): the arc behind a target that
## counts (radians), and whether a hit on an enemy that isn't targeting you is one.
var backstab_rear_arc := PI
var backstab_unaware_enemies := true

# Wings (data/wings_<class>.cfg)
## Every class's Wing ability pool, by class id.
var wings: Dictionary[String, WingParams] = {}
## Used for a wing set id that isn't in `wings` (no Wing abilities).
var default_wings := WingParams.new()

# Ember (data/ember.cfg [ember]). PlayerState.ember_cap() reads the cap.
var ember_cap := 0.0
var ember_resting := 0.0
## Ember per tick it settles toward ember_resting out of combat.
var ember_settle_per_tick := 0.0
## Ticks after dealing or taking damage that count as in combat.
var ember_combat_ticks := 0
## Ember per point of damage dealt / taken / healed (server).
var ember_per_damage_dealt := 0.0
var ember_per_damage_taken := 0.0
var ember_per_heal := 0.0

# Rebirth (data/ember.cfg [rebirth])
## Ember needed to Rebirth (PlayerState.rebirth_ember_needed reads it).
var rebirth_threshold := 0.0
var rebirth_cost := 0.0
var rebirth_ticks := 0
## Health on rising, fraction of max_health.
var rebirth_health_fraction := 0.0
## Rebirth burst ([rebirth] burst_*): rising hits every hostile within this
## many meters for this fraction of its own max health (World._rebirth_burst).
var rebirth_burst_radius := 0.0
var rebirth_burst_fraction := 0.0
var rebirth_cooldown_ticks := 0

static var _current: PlayerParams
static var _current_version := -1


## The game's tuning, loaded once (again when Tuning.version moves: the
## server's tuning). Tuning edits need a restart.
static func current() -> PlayerParams:
	if _current == null or _current_version != Tuning.version:
		_current_version = Tuning.version
		_current = from_tuning()
	return _current


static func from_tuning() -> PlayerParams:
	var tps := float(Engine.physics_ticks_per_second)
	var p := PlayerParams.new()
	p.move_speed = Tuning.get_value("movement", "player", "move_speed")
	p.ground_acceleration = Tuning.get_value("movement", "player", "ground_acceleration")
	p.ground_deceleration = Tuning.get_value("movement", "player", "ground_deceleration")
	p.air_acceleration = Tuning.get_value("movement", "player", "air_acceleration")
	p.jump_velocity = Tuning.get_value("movement", "player", "jump_velocity")
	p.air_jump_velocity_multiplier = Tuning.get_value("movement", "player", "air_jump_velocity_multiplier")
	p.jump_repeat_while_held = Tuning.get_value("movement", "jump", "repeat_while_held")
	p.glide_min_wing_level = Tuning.get_value("movement", "glide", "min_wing_level")
	p.glide_speed = Tuning.get_value("movement", "glide", "speed")
	p.glide_acceleration = Tuning.get_value("movement", "glide", "acceleration")
	p.glide_fall_speed = Tuning.get_value("movement", "glide", "fall_speed")
	p.glide_braking = Tuning.get_value("movement", "glide", "braking")
	p.glide_start_fall_speed = Tuning.get_value("movement", "glide", "start_fall_speed")
	p.glide_ticks = roundi(Tuning.get_value("movement", "glide", "duration") * tps)
	p.glide_cooldown_ticks = roundi(Tuning.get_value("movement", "glide", "cooldown") * tps)
	p.glide_in_combat = Tuning.get_value("movement", "glide", "in_combat")
	p.gravity = Tuning.get_value("movement", "player", "gravity")
	p.turn_speed = deg_to_rad(Tuning.get_value("movement", "player", "turn_speed"))

	p.max_stamina = Tuning.get_value("combat", "stamina", "max")
	p.stamina_regen_per_tick = Tuning.get_value("combat", "stamina", "regen_per_second") / tps
	p.stamina_regen_delay_ticks = roundi(Tuning.get_value("combat", "stamina", "regen_delay") * tps)

	var duration: float = Tuning.get_value("combat", "dodge", "duration")
	p.dodge_stamina_cost = Tuning.get_value("combat", "dodge", "stamina_cost")
	p.dodge_ticks = maxi(1, roundi(duration * tps))
	p.dodge_cooldown_ticks = roundi(float(Tuning.get_value("combat", "dodge", "cooldown")) * tps)
	p.dodge_speed = Tuning.get_value("combat", "dodge", "distance") / (p.dodge_ticks / tps)
	p.iframe_start_tick = roundi(Tuning.get_value("combat", "dodge", "iframe_start") * tps)
	p.iframe_end_tick = roundi(Tuning.get_value("combat", "dodge", "iframe_end") * tps)
	p.dodge_buffer_ticks = roundi(Tuning.get_value("combat", "dodge", "buffer") * tps)
	p.max_air_dodges = Tuning.get_value("combat", "dodge", "air_dodges")
	p.dodge_air_exit_speed = Tuning.get_value("combat", "dodge", "air_exit_speed")
	p.dodge_air_exit_hover_only = Tuning.get_value("combat", "dodge", "air_exit_hover_only")

	p.max_health = Tuning.get_value("combat", "health", "max")
	p.respawn_ticks = roundi(Tuning.get_value("combat", "death", "respawn_time") * tps)

	for file in Tuning.files_with_prefix("weapon_"):
		var weapon := WeaponParams.from_tuning(file.trim_prefix("weapon_"), tps)
		p.weapons[weapon.id] = weapon
	if not p.weapons.is_empty():
		p.default_weapon = p.weapons.values()[0]
	p.swap_ticks = maxi(1, roundi(Tuning.get_value("combat", "swap", "duration") * tps))
	p.swap_buffer_ticks = roundi(Tuning.get_value("combat", "swap", "buffer") * tps)
	p.ability_buffer_ticks = roundi(Tuning.get_value("combat", "abilities", "buffer") * tps)

	p.block_arc = deg_to_rad(Tuning.get_value("combat", "block", "arc"))
	p.block_damage_taken = Tuning.get_value("combat", "block", "damage_taken")
	p.block_move_multiplier = Tuning.get_value("combat", "block", "move_multiplier")
	p.block_regen_multiplier = Tuning.get_value("combat", "block", "regen_multiplier")
	p.block_turn_speed = deg_to_rad(Tuning.get_value("combat", "block", "turn_speed"))
	p.guard_break_stagger_ticks = roundi(
			Tuning.get_value("combat", "block", "guard_break_stagger") * tps)
	p.aim = AimRay.tuned()
	p.statuses = StatusDefs.current()
	_load_force_limits(p)
	_load_wings_and_ember(p, tps)
	return p


static func _load_wings_and_ember(p: PlayerParams, tps: float) -> void:
	for file in Tuning.files_with_prefix("wings_"):
		var wing_set := WingParams.from_tuning(file.trim_prefix("wings_"), tps)
		p.wings[wing_set.id] = wing_set
	p.ember_cap = Tuning.get_value("ember", "ember", "cap")
	p.ember_resting = Tuning.get_value("ember", "ember", "resting")
	p.ember_settle_per_tick = Tuning.get_value("ember", "ember", "settle_per_second") / tps
	p.ember_combat_ticks = roundi(Tuning.get_value("ember", "ember", "combat_time") * tps)
	p.ember_per_damage_dealt = Tuning.get_value("ember", "ember", "per_damage_dealt")
	p.ember_per_damage_taken = Tuning.get_value("ember", "ember", "per_damage_taken")
	p.ember_per_heal = Tuning.get_value("ember", "ember", "per_heal")
	p.rebirth_threshold = Tuning.get_value("ember", "rebirth", "threshold")
	p.rebirth_cost = Tuning.get_value("ember", "rebirth", "cost")
	p.rebirth_ticks = maxi(1, roundi(Tuning.get_value("ember", "rebirth", "duration") * tps))
	p.rebirth_health_fraction = Tuning.get_value("ember", "rebirth", "health_fraction")
	p.rebirth_burst_radius = Tuning.get_value("ember", "rebirth", "burst_radius")
	p.rebirth_burst_fraction = Tuning.get_value("ember", "rebirth", "burst_max_health_fraction")
	p.rebirth_cooldown_ticks = roundi(Tuning.get_value("ember", "rebirth", "cooldown") * tps)


## A class's Wing abilities, or default_wings (none).
func wing_set(class_id: String) -> WingParams:
	return wings.get(class_id, default_wings)


static func _load_force_limits(p: PlayerParams) -> void:
	p.force_max_distance = Tuning.get_value("combat", "force", "max_distance")
	p.force_max_height = Tuning.get_value("combat", "force", "max_height")
	p.force_pull_gap = Tuning.get_value("combat", "force", "pull_gap")
	p.crit_damage_multiplier = Tuning.get_value("combat", "crit", "damage_multiplier")
	p.backstab_rear_arc = deg_to_rad(Tuning.get_value("combat", "backstab", "rear_arc"))
	p.backstab_unaware_enemies = Tuning.get_value("combat", "backstab", "unaware_enemies")


## The weapon with this id, or default_weapon.
func weapon(weapon_id: String) -> WeaponParams:
	return weapons.get(weapon_id, default_weapon)
