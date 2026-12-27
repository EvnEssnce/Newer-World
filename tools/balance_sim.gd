extends RefCounted
## One player's damage and self-healing on targets that stand still, worked out
## from the numbers in data/ (tools/balance_report.gd runs many of these). Not a
## test of feel: every swing lands, nobody rolls or blocks.
##
## Counted: attack timelines (abilities cutting a light's or heavy's recovery),
## light combos, cooldowns, hit windows and hitboxes, projectile spread, pierce,
## bounces and returns, zones, every damaging status, attack speed, magazines,
## Ember costs, executes, the damage nodes and capstones, swapping weapons.
## Not counted: gear, crits from gear, walking between targets, backstabs (unless
## `behind`), Wing abilities, and capstones that need the enemy's or an ally's help.

const TPS := 60.0
## m between the player's and the target's centres, melee and ranged.
const MELEE_DISTANCE := 1.5
const RANGED_DISTANCE := 10.0
## A pack: a target ahead and two beside it, crowding a melee player (degrees
## round them) or standing apart in front of a ranged one (m to the side).
const PACK_ANGLE := 50.0
const PACK_SIDE := 1.4

## What the player does between abilities.
const FILL_LIGHT := 0
const FILL_HEAVY := 1


## One weapon as the player has it: its params, tree, points and Q/E/R.
class Loadout:
	extends RefCounted
	var weapon: WeaponParams
	var tree: MasteryTree
	var nodes := PackedStringArray()
	var slots := PackedStringArray()


## A damaging or marking status on one target.
class Mark:
	extends RefCounted
	var stacks := 0
	var until := 0
	var since := 0


class Target:
	extends RefCounted
	var at := Vector3.ZERO
	var health := 0.0
	var full := 0.0
	var dealt := 0.0
	var marks: Dictionary[String, Mark] = {}
	var staggered_until := -1
	var knives := 0


var params := PlayerParams.current()
var defs := StatusDefs.current()
var loadouts: Array[Loadout] = []
var targets: Array[Target] = []
var fill := FILL_LIGHT
## Staggers land (a boss's swings can't be interrupted, so Headsman's crits don't).
var staggers := true
var behind := false
var ember_gain := 1.0
## Zones get the player's damage modifiers (World.zone_effect).
var zones_scale := true

var healed := 0.0
var shielded := 0.0
## Damage by what dealt it, for the report's breakdown.
var by_source: Dictionary[String, float] = {}

var _now := 0
## The earliest tick an ability may cut in: the last basic attack's recovery start.
var _cut_from := 0
var _hand := 0
var _ready_at: Array[Dictionary] = [{}, {}]
var _combo := 0
var _combo_until := 0
var _buffs: Dictionary[String, Mark] = {}
var _ember := 50.0
var _ammo_spent := 0
var _ammo_full_at := 0
var _throws := 0
var _heavies := 0
var _hits := 0


## Fights until the targets are dead or `seconds` have passed. Returns
## [damage per second over all targets, self healing per second, seconds taken].
func run(seconds: float, health: float, pack: bool, distance: float) -> Vector3:
	for side: float in ([0.0, -1.0, 1.0] if pack else [0.0]):
		var t := Target.new()
		t.at = Vector3(side * PACK_SIDE, 0.0, -distance)
		if distance <= MELEE_DISTANCE:
			t.at = Vector3(0.0, 0.0, -distance).rotated(Vector3.UP, deg_to_rad(PACK_ANGLE) * side)
		t.health = health
		t.full = health
		targets.append(t)
	var limit := roundi(seconds * TPS)
	_ember = params.ember_resting
	while _now < limit and not _living().is_empty():
		_face(_living()[0])
		if not _use_ability():
			_basic()
	var dealt := 0.0
	for t in targets:
		_run_marks(t, _now)
		dealt += t.dealt
	var took := maxf(1.0, _now) / TPS
	return Vector3(dealt / took, healed / took, took)


## Turns to a target: the world turns so that it's straight ahead.
func _face(target: Target) -> void:
	var turn := target.at.signed_angle_to(Vector3.FORWARD, Vector3.UP)
	for t in targets:
		t.at = t.at.rotated(Vector3.UP, turn)


func _living() -> Array[Target]:
	return targets.filter(func(t: Target) -> bool: return t.health > 0.0)


func _loadout() -> Loadout:
	return loadouts[_hand]


# --- Choosing ---

## Uses the first ability that is ready before the next basic attack could
## start: buffs first, then whatever does most damage for its time. The other
## weapon's count too, after a swap. Returns false if there is none.
func _use_ability() -> bool:
	if _hand != 0 and _count_ready(_hand, 0) == 0:
		_now = maxi(_now, _cut_from) + params.swap_ticks  # done here: back to the main weapon
		_cut_from = _now
		_hand = 0
		_combo = 0
	var best := -1.0
	var pick: AbilityParams = null
	var pick_hand := _hand
	var pick_start := 0
	for hand in loadouts.size():
		if hand != _hand and _count_ready(hand, params.swap_ticks) < mini(2, loadouts[hand].slots.size()):
			continue
		for id in loadouts[hand].slots:
			var ability := loadouts[hand].weapon.ability(loadouts[hand].weapon.ability_index(id))
			if ability == null or ability.is_parry():
				continue
			var start := _cut_from if hand == _hand else _now + params.swap_ticks
			start = maxi(start, _ready_at[hand].get(id, 0))
			if start > maxi(_now, _cut_from) + (0 if hand == _hand else params.swap_ticks):
				continue
			if _ember < ability.ember_cost:
				continue
			var score := _worth(loadouts[hand], ability)
			if score > best:
				best = score
				pick = ability
				pick_hand = hand
				pick_start = start
	if pick == null or best <= 0.0:
		return false
	if pick_hand != _hand:
		_hand = pick_hand
		_combo = 0
	_now = pick_start
	_ready_at[_hand][pick.id] = _now + pick.cooldown_ticks
	_ember -= pick.ember_cost
	_combo = 0
	_perform(pick, "ability", pick.id, 1.0)
	_cut_from = _now
	return true


## How many of a weapon's slotted abilities could start `within` ticks from now.
func _count_ready(hand: int, within: int) -> int:
	var count := 0
	for id in loadouts[hand].slots:
		if _ready_at[hand].get(id, 0) <= maxi(_now, _cut_from) + within:
			count += 1
	return count


## Rough damage per second of an ability, only to put them in order. 0 = not
## worth a slot of the rotation (no damage of its own and no useful buff).
func _worth(l: Loadout, ability: AbilityParams) -> float:
	var damage := ability.damage * ability.windows * maxi(1, ability.projectile_count)
	if not ability.zone.is_empty():
		var z := ZoneParams.get_kind(ability.zone)
		if z.affects != ZoneParams.AFFECTS_ALLY:
			damage += z.damage * _pulses(z)
			damage += _status_total(z.applies_status, _pulses(z))
	for status in ability.target_statuses():
		var def := defs.get_def(defs.index_of(status[0]))
		damage += _status_total(status[0], status[1])
		if def and (def.damage_taken > 0.0 or def.damage_taken_from_source > 0.0):
			damage += 1000.0
	if not ability.recalls.is_empty():
		var first := _living()[0]
		damage = ability.damage * first.knives if first.knives >= 6 else 0.0
	if not ability.detonates_status.is_empty():
		var held: Mark = _living()[0].marks.get(ability.detonates_status)
		var stacks := held.stacks if held and held.until > _now else 0
		damage = damage + ability.detonate_damage * stacks if stacks >= 4 else 0.0
	if not ability.self_status.is_empty():
		var def := defs.get_def(defs.index_of(ability.self_status))
		if (def.attack_speed > 1.0 or def.damage_dealt > 0.0 or not def.on_hit_status.is_empty()
				or def.hit_heal > 0.0):
			return 100000.0
		if not def.roll_zone.is_empty():
			return 0.0
	if damage <= 0.0:
		return 0.0
	return damage * l.tree.damage_multiplier(l.nodes, "ability", ability.id, 1.0) \
			/ ability.total_ticks() * TPS


func _status_total(id: String, stacks: int) -> float:
	var def := defs.get_def(defs.index_of(id)) if not id.is_empty() else null
	if def == null or def.tick_interval_ticks <= 0:
		return 0.0
	return def.damage_per_interval * def.duration_ticks / def.tick_interval_ticks * stacks


func _basic() -> void:
	var w := _loadout().weapon
	_now = maxi(_now, _cut_from)
	if _now > _combo_until:
		_combo = 0
	var heavy := fill == FILL_HEAVY
	var attack := w.heavy_attack if heavy else w.light(_combo)
	var share := 1.0
	if w.ammo > 0:
		if _ammo_full_at > 0 and _now >= _ammo_full_at:
			_ammo_spent = 0
			_ammo_full_at = 0
		var left := w.ammo - _ammo_spent
		if left < attack.ammo_cost and (left <= 0 or not attack.ammo_partial):
			_ammo_full_at = mini(_ammo_full_at, _now + w.reload_ticks)
			_now = _ammo_full_at  # stands there reloading
			_cut_from = _now
			return
		var used := mini(left, attack.ammo_cost)
		share = float(used) / attack.ammo_cost
		_ammo_spent += used
		_ammo_full_at = _now + (w.reload_ticks if _ammo_spent >= w.ammo else w.refill_ticks)
	var speed := _attack_speed()
	var fast := roundi((attack.windup_ticks + attack.recovery_ticks) * (1.0 - 1.0 / speed))
	var began := _now
	_perform(attack, "heavy" if heavy else "light", "", share)
	_now -= fast
	_cut_from = began + attack.recovery_start_tick() - roundi(
			attack.windup_ticks * (1.0 - 1.0 / speed))
	if not attack.projectile.is_empty():
		_cut_from = began + attack.projectile_tick + 1
	if heavy:
		_combo = 0
		_heavies += 1
		var ring := _effect("heavy_shockwave")
		if ring and _heavies % maxi(1, roundi(ring.amount)) == 0:
			var after := w.ability(w.ability_index(ring.applies_to))
			for t in _living():
				_hit(t, after, "ability", after.id, after.damage)
	else:
		_combo = (_combo + 1) % w.light_steps()
		_combo_until = _now + w.combo_window_ticks
	var flurry := _effect("knife_flurry")
	if flurry:
		_throws += 1
		if _throws % roundi(flurry.amount) == 0:
			var fan := w.ability(w.ability_index(flurry.applies_to))
			_throw(fan, "ability", fan.id, 1.0)


# --- Doing ---

## Plays one attack from _now to its end.
func _perform(attack: AttackParams, kind: String, id: String, share: float) -> void:
	var began := _now
	if not attack.self_status.is_empty():
		_buff(attack.self_status, attack.self_status_stacks)
	if attack.self_heal > 0.0:
		_heal(attack.self_heal)
	if attack.heals_lowest_ally > 0.0:
		_heal(attack.heals_lowest_ally)
	if attack.ally_heal > 0.0 and attack.windows == 1:
		_heal(attack.ally_heal)
	shielded += attack.ally_shield
	if not attack.zone.is_empty():
		_place(ZoneParams.get_kind(attack.zone), id)
	elif not attack.recalls.is_empty():
		for t in _living():
			_hit(t, attack, kind, id, attack.damage * t.knives)
			t.knives = 0
	elif not attack.projectile.is_empty():
		_throw(attack, kind, id, share)
	elif attack.shape != AttackParams.SHAPE_NONE and not attack.allies_only:
		var reach := _loadout().tree.range_multiplier(_loadout().nodes, id)
		var tested := attack.range_copy(attack.hitbox_range * reach) if reach != 1.0 else attack
		for window in attack.windows:
			_now = began + attack.windup_ticks + window * attack.window_interval_ticks
			var struck := 0
			for t in _living():
				# A dash or a pull puts the target in reach.
				var at := t.at
				if attack is AbilityParams and (attack as AbilityParams).dash_end_tick > 0:
					at = Vector3(at.x, 0.0, -MELEE_DISTANCE)
				var touches := MeleeHitbox.hits(Vector3.ZERO, 0.0, tested, at,
						Enemy.BODY_RADIUS, Enemy.BODY_HEIGHT)
				if struck > 0 and attack.impact_radius > 0.0:
					touches = true  # the impact hits the group around the first
				elif attack.max_targets > 0 and struck >= attack.max_targets:
					break
				if touches:
					struck += 1
					_hit(t, attack, kind, id, attack.damage * (1.0 + attack.window_ramp * window))
			if struck > 0:
				_landed()
	_now = began + attack.total_ticks()


## Something the player did connected: capstones that count hits.
func _landed() -> void:
	_hits += 1
	var ramp := _effect("ramp_on_hit")
	if ramp:
		_buff(ramp.applies_to, 1)
	var pulse := _effect("hit_pulse_heal")
	if pulse and _hits % pulse.count == 0:
		_heal(pulse.amount)
	for buff_id in _buffs:
		var def := defs.get_def(defs.index_of(buff_id))
		if def.hit_heal > 0.0 and _buffs[buff_id].until > _now:
			_heal(def.hit_heal)


func _throw(attack: AttackParams, kind: String, id: String, share: float) -> void:
	var p := ProjectileParams.get_kind(attack.projectile)
	var began := _now
	_now += attack.projectile_tick
	var count := maxi(1, roundi(attack.projectile_count * share))
	var pierce := p.pierce
	var through := _effect("heavy_pierce")
	if through and kind == "heavy":
		pierce = maxi(pierce, roundi(through.amount))
	for i in count:
		var angle := ProjectileSystem.spread_offset(i, count, attack.projectile_spread)
		var way := Vector2(sin(angle), cos(angle))
		var in_path: Array[Target] = []
		for t in _living():
			var flat := Vector2(t.at.x, -t.at.z)
			var along := flat.dot(way)
			var reach := p.speed * p.lifetime_ticks / TPS + p.hit_radius
			if (along > 0.0 and along <= reach
					and absf(flat.cross(way)) <= Enemy.BODY_RADIUS + p.hit_radius):
				in_path.append(t)
		if in_path.is_empty() and p.homing_turn > 0.0:
			in_path.append(_living()[0])
		in_path.sort_custom(func(a: Target, b: Target) -> bool:
			return a.at.length_squared() < b.at.length_squared())
		var struck: Array[Target] = in_path.slice(0, pierce + 1)
		if p.bounces > 0 and not struck.is_empty():
			for t in _living():
				if t not in struck and struck.size() <= p.bounces:
					struck.append(t)
		for leg in (2 if p.returns else 1):
			for t in struck:
				_hit(t, attack, kind, id, attack.damage)
				if not attack.embeds.is_empty():
					t.knives = mini(t.knives + 1, defs.get_def(defs.index_of(attack.embeds)).max_stacks)
		if not struck.is_empty():
			_landed()
	_now = began


func _pulses(z: ZoneParams) -> int:
	if z.trigger != ZoneParams.TRIGGER_PULSE:
		return 1 + z.rearms if z.trigger == ZoneParams.TRIGGER_TRAP else 0
	var first := z.first_pulse_ticks if z.first_pulse_ticks > 0 else z.interval_ticks
	return maxi(0, 1 + (z.duration_ticks - first) / z.interval_ticks)


## A zone on the targets for its whole time (they stand still). Its pulses are
## counted at once; its statuses last from the last one.
func _place(z: ZoneParams, id: String) -> void:
	var pulses := _pulses(z)
	if z.affects != ZoneParams.AFFECTS_HOSTILE:
		_heal(z.heal * pulses if z.owner_heal <= 0.0 else z.owner_heal * pulses)
	if z.affects == ZoneParams.AFFECTS_ALLY:
		return
	var scale := _zone_scale(id)
	for t in _living():
		_deal(t, z.damage * pulses * scale * _taken(t), id)
		if not z.applies_status.is_empty():
			_mark(t, z.applies_status, z.status_stacks * pulses, z.status_duration_ticks,
					z.duration_ticks)


## How a zone's damage scales with the player's modifiers.
func _zone_scale(id: String) -> float:
	var l := _loadout()
	return l.tree.damage_multiplier(l.nodes, "ability", id, 1.0) * _dealt() if zones_scale else 1.0


func _hit(t: Target, attack: AttackParams, kind: String, id: String, damage: float) -> void:
	if t.health <= 0.0:
		return
	var l := _loadout()
	_run_marks(t, _now)
	if not attack.detonates_status.is_empty() and t.marks.has(attack.detonates_status):
		damage += attack.detonate_damage * t.marks[attack.detonates_status].stacks
		t.marks.erase(attack.detonates_status)
	var scale := l.tree.damage_multiplier(l.nodes, kind, id, 1.0) * _dealt() * _taken(t)
	var crit := l.tree.crit_multiplier(l.nodes, kind, id,
			t.staggered_until > _now, params.crit_damage_multiplier, behind,
			_combo + 1 if kind == "light" else 0)
	if behind:
		scale *= l.tree.backstab_multiplier(l.nodes, kind, id)
	var fraction := t.health / t.full
	scale *= MasteryTree.execute_multiplier(l.tree.execute_bonus(l.nodes), fraction)
	scale *= MasteryTree.execute_multiplier(attack.execute, fraction)
	if kind != "ability":
		for mark_id: String in t.marks.keys():
			var def := defs.get_def(defs.index_of(mark_id))
			if def.marked_bonus > 0.0 and (def.mark_attacks == "light_heavy"
					or attack.projectile.is_empty()):
				scale *= 1.0 + def.marked_bonus
				_heal(damage * scale * crit * def.mark_heal)
				t.marks.erase(mark_id)
	var done := damage * scale * crit
	_deal(t, done, id if not id.is_empty() else kind)
	if attack.lifesteal > 0.0:
		_heal(done * attack.lifesteal)
	if staggers and attack.stagger_ticks > 0:
		t.staggered_until = _now + attack.stagger_ticks
	for status in attack.target_statuses():
		_mark(t, status[0], status[1], status[2])
	for buff_id: String in _buffs.keys():
		var def := defs.get_def(defs.index_of(buff_id))
		if def.on_hit_status.is_empty() or _buffs[buff_id].until <= _now or _buffs[buff_id].stacks <= 0:
			continue
		_mark(t, def.on_hit_status, def.on_hit_stacks)
		if def.consume_on_hit:
			_buffs[buff_id].stacks -= 1


func _deal(t: Target, damage: float, source: String) -> void:
	var done := minf(damage, t.health)
	if done <= 0.0:
		return
	t.health -= done
	t.dealt += done
	by_source[source] = by_source.get(source, 0.0) + done
	_ember = minf(params.ember_cap, _ember + done * params.ember_per_damage_dealt * ember_gain)


# --- Statuses ---

func _mark(t: Target, id: String, stacks: int, duration := -1, extra := 0) -> void:
	var def := defs.get_def(defs.index_of(id))
	if def == null or stacks <= 0:
		return
	_run_marks(t, _now)
	var m: Mark = t.marks.get(id)
	if m == null or m.until <= _now:
		m = Mark.new()
		m.since = _now
		t.marks[id] = m
	var cap := def.max_stacks
	var higher := _effect("status_cap")
	if higher and higher.applies_to == id:
		cap = roundi(cap * higher.amount)
	m.stacks = mini(cap, m.stacks + stacks)
	m.until = maxi(m.until, _now + extra + (duration if duration > 0 else def.duration_ticks))


## Damage over time up to tick `to`.
func _run_marks(t: Target, to: int) -> void:
	for id: String in t.marks.keys():
		var m := t.marks[id]
		var def := defs.get_def(defs.index_of(id))
		var end := mini(to, m.until)
		if def.tick_interval_ticks > 0 and end > m.since:
			_deal(t, def.damage_per_interval * m.stacks * (end - m.since)
					/ def.tick_interval_ticks * _taken(t), id)
		m.since = maxi(m.since, end)
		if m.until <= to:
			t.marks.erase(id)


func _taken(t: Target) -> float:
	var sum := 1.0
	var mine := 1.0
	for id in t.marks:
		if t.marks[id].until > _now:
			var def := defs.get_def(defs.index_of(id))
			sum += def.damage_taken * t.marks[id].stacks
			mine += def.damage_taken_from_source
	return maxf(0.0, sum) * mine


func _dealt() -> float:
	var sum := 1.0
	for id in _buffs:
		if _buffs[id].until > _now:
			sum += defs.get_def(defs.index_of(id)).damage_dealt * _buffs[id].stacks
	return sum


func _attack_speed() -> float:
	var sum := 1.0
	for id in _buffs:
		if _buffs[id].until > _now:
			sum += (defs.get_def(defs.index_of(id)).attack_speed - 1.0) * _buffs[id].stacks
	return clampf(sum, 1.0, StatusEffects.MAX_ATTACK_SPEED)


func _buff(id: String, stacks: int) -> void:
	var def := defs.get_def(defs.index_of(id))
	var m: Mark = _buffs.get(id)
	if m == null or m.until <= _now:
		m = Mark.new()
		_buffs[id] = m
	m.stacks = mini(def.max_stacks, m.stacks + stacks)
	m.until = _now + def.duration_ticks


func _heal(amount: float) -> void:
	healed += amount


func _effect(effect: String) -> MasteryTree.MasteryNode:
	var l := _loadout()
	return l.tree.effect_node(l.nodes, effect)
