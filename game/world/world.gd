class_name World
extends Node3D
## The shared game world, at /root/Main/World on the server and every client.
##
## Server: spawns a player when a client says it's ready, simulates players from
## their inputs every physics tick, runs enemies (one per marker under
## EnemySpawns), resolves melee hits and sends snapshots of everyone.
## Client: sends its inputs every tick, predicts its own player, draws other
## players and enemies interpolated between snapshots, and shows hits the server
## reports.
## Builds (class, weapons, mastery) live in the BuildService child "Builds".

## Results sent with each hit event.
const HIT_DAMAGED := 0
const HIT_EVADED := 1
const HIT_DEFEATED := 2
const HIT_BLOCKED := 3
const HIT_GUARD_BROKEN := 4
## Negated by the target's parry (Riposte), which answers with a counter.
const HIT_PARRIED := 5
## Damage over time from a status (bleed).
const HIT_STATUS_DAMAGE := 6
## Healing (damage = health restored; attacker = the healer). Pyre Heart, the
## Mantle of Renewal capstone.
const HIT_HEALED := 7
## A damaging hit that crit (Headsman). Only ever sent to clients (for the
## label): on the server the strike's result is HIT_DAMAGED.
const HIT_CRITICAL := 8
## A hit a Ward shield took all of (only on the wire, like HIT_CRITICAL).
const HIT_ABSORBED := 9
## A damaging hit whose stagger or knockback the target's hyper armor refused
## (Juggernaut heavies; only on the wire, like HIT_CRITICAL).
const HIT_UNSHAKEN := 10
## A hit on a boss its shield took (BossShield: a warder still lives): no
## damage, stagger, push or status.
const HIT_SHIELDED := 11
const HIT_NAMES := ["hit", "evaded", "defeated", "blocked", "guard broken", "parried",
		"status damage", "healed", "critical", "absorbed", "unshaken", "shielded"]

const PLAYER_SCENE := preload("res://game/player/player.tscn")
const ENEMY_SCENE := preload("res://game/enemy/enemy.tscn")
const HUD_SCENE := preload("res://ui/hud.tscn")
## Inputs per packet the server accepts; anything larger is dropped as malformed.
const MAX_INPUTS_PER_PACKET := 8
const SPAWN_RADIUS := 3.0
## Bot fight phase: walk to this distance from the target before swinging.
const BOT_ATTACK_DISTANCE := 1.6
## The bot fights enemies within this many meters rather than other players.
const BOT_ENEMY_RANGE := 15.0
## The bot uses a self-buff (Bloodlust) once its target is this close.
const BOT_BUFF_REACH := 2.0
## Ability phase: the first press waits (briefly) until the target is this close.
const BOT_ABILITY_REACH := 2.5
## Bot: ms after its Vault press in the air (_bot_vault_input) during which
## it presses no other ability, so the buffered press fires on landing.
const BOT_VAULT_WAIT_MS := 500
## Bot: throws a projectile ability at a target at least this far away
## (meters), and within this fraction of the projectile's reach.
const BOT_THROW_MIN := 3.0
const BOT_THROW_REACH := 0.75
## Bot fight turn: starts its heavy once the target is this close (m), or this
## far into the turn (s), whichever comes first, so the heavy lands.
const BOT_HEAVY_REACH := 2.2
const BOT_HEAVY_BY := 0.7
## Bot (not --bot-party): a duel from BOT_DUEL_START s after joining (the bots
## have just joined, at full health, and the Husks are still walking over from
## their camps): the bots target each other in pairs (BotPairs: sorted peer
## ids, 1st with 2nd, 3rd with 4th, ...) and nothing else. It begins at
## BOT_DUEL_START, or as soon as the partner is in view if that's later (bots
## that joined late: several on a busy machine), but not after
## BOT_DUEL_LATEST; its times below count from there. The lower peer
## id swings for 2 s (heavies, starting once within BOT_HEAVY_REACH or by
## BOT_DUEL_HEAVY_BY s, again until BOT_DUEL_HEAVY_LAST s if one was
## interrupted, then lights) while the other only holds its guard toward it,
## for BOT_DUEL_GUARD s (long enough for a heavy started that late to land
## on it), and on until its partner has hit that guard (each bot counts from
## its own joining and sight of the other, which can be seconds apart when
## many start at once on a busy machine). Then the other lowers its guard and the first heavies it whenever
## it's alive and in reach: it dies, rises (a Rebirth: its first death, with
## the starting Ember) and dies again (a respawn). The duel is over for the
## first after two kills, for the other once it has respawned, and for both
## BOT_DUEL_LENGTH s after it began. So a guard hit, a knocked-back player, a
## Rebirth, a death and a respawn happen in every run (the smoke test's
## server, force and ember checks). It replaces the first ability phase and
## circling.
const BOT_DUEL_START := 3.0
const BOT_DUEL_LATEST := 8.0
const BOT_DUEL_GUARD := 2.8
const BOT_DUEL_LENGTH := 7.0
const BOT_DUEL_HEAVY_BY := 1.5
const BOT_DUEL_HEAVY_LAST := 1.5
## Bot (not --bot-party): no hit has landed on the duel's guard (the Husks got to
## one of the pair first): from this long after joining (s), during phases
## BOT_GUARD_RETRY_PHASES of every cycle, the pair goes back to it (one guards,
## the other heavies that guard) until one has.
const BOT_GUARD_RETRY_FROM := 16.0
const BOT_GUARD_RETRY_PHASES := Vector2(0.0, 4.0)
## Bot: still without a ground or an air dodge this long after joining (s; its
## circlings fell to errands, deaths or staggers): it tries every 2 s until done.
const BOT_DODGE_RETRY_FROM := 12.0
## Bot, --bot-party: once in the party (from BOT_DUEL_START s after joining),
## each bot goes to its partner and swings BOT_ALLY_HEAVIES heavies at it, so
## the server's ally check (no damage between party members) is reached in
## every run; otherwise they'd only swing at each other when no enemy happened
## to be near. It gives up after BOT_ALLY_LENGTH s of trying.
const BOT_ALLY_HEAVIES := 2
const BOT_ALLY_LENGTH := 6.0
## Bot: after its first Forge trip that crafted, it pushes the training dummy
## (7 m from the Forge) once: a heavy, or a knockback ability, so an enemy is
## moved by force in every run. Gives up after this long (s).
const BOT_DUMMY_TIMEOUT := 6.0
const ABILITY_BUTTONS := (PlayerState.BUTTON_ABILITY_1 | PlayerState.BUTTON_ABILITY_2
		| PlayerState.BUTTON_ABILITY_3 | PlayerState.BUTTON_WING_1 | PlayerState.BUTTON_WING_2)
## Client: each ability/Wing key's input action and button bit (Q E R, Z C).
const ABILITY_KEYS := [
	[&"ability_1", PlayerState.BUTTON_ABILITY_1], [&"ability_2", PlayerState.BUTTON_ABILITY_2],
	[&"ability_3", PlayerState.BUTTON_ABILITY_3], [&"wing_1", PlayerState.BUTTON_WING_1],
	[&"wing_2", PlayerState.BUTTON_WING_2],
]

# Server
var _tick := 0
var _snapshot_interval := 3
## Lag compensation ([lag_compensation] in data/network.cfg): where every player
## and enemy stood on recent ticks (by peer id / enemy id), so a player's melee
## and beam hits are tested where its client drew the targets (_lag_position).
var _lag_comp := true
var _lag_max_rewind := 21
var _lag_break_distance := 1.5
var _histories: Dictionary[int, PositionHistory] = {}
## Server, over every player (SUMMARY inputs): ticks one had no input to run
## (its packets were late), inputs that never came, inputs dropped from a full
## queue, and the longest queue.
var _input_starved := 0
var _input_lost := 0
var _input_dropped := 0
var _input_queue_max := 0
var _lag_rewound_tests := 0
var _lag_rewind_ticks := 0
var _lag_rewind_ticks_max := 0
## Hits that landed only because of the rewind (the target's current position missed).
var _lag_saved_hits := 0
# MeleeWalls (data/combat.cfg [melee_walls]): touches tested for a clear line,
# rays cast, touches refused because a wall was in the way.
var _wall_tests := 0
var _wall_rays := 0
var _walls_blocked := 0
## Snapshot sizes (encoded bytes, per recipient), for "SUMMARY net".
var _snapshots_sent := 0
var _snapshot_bytes := 0
var _snapshot_bytes_max := 0
## Server: which players and enemies each client's snapshots carry (network.cfg
## [interest]).
var _interest := Interest.new()
## Server: entries left out of snapshots by interest management (out of range:
## players, enemies).
var _hidden_players := 0
var _hidden_enemies := 0
## Server: snapshots that rotated (everything in view didn't fit
## max_snapshot_bytes, Interest.pick) and the entries they skipped (in view,
## listed by id only: the client keeps drawing them).
var _rotated_snapshots := 0
var _skipped_entries := 0
var _max_snapshot_bytes := 0
## Server: reliable gameplay events (hits, projectiles, zones, shock rings) sent
## to a client, and left out because it couldn't see them (event_recipients).
var _events_sent := 0
var _events_culled := 0
## Largest single entries seen: own player (full state), another player, enemy.
var _entry_bytes_max := [0, 0, 0]
var _max_input_buffer := 8
var _max_inputs_per_tick := 2
var _hits := 0
var _deaths := 0
var _respawns := 0
var _blocks := 0
var _guard_breaks := 0
## Enemy kills by kind (enemy id kind -> count), for the summary.
var _kills_by_kind: Dictionary[String, int] = {}
## Campmates that joined a fight because one of their camp was pulled.
var _camp_alerts := 0
## Server: zones enemies put down ([cast_<id>], the Gloamwarden).
var _enemy_zone_casts := 0
## Boss phases fired, adds they called and adds removed (SUMMARY enemy_kinds).
var _boss_phases_fired := 0
var _boss_adds_spawned := 0
var _boss_adds_removed := 0
## Hits a boss's shield took (BossShield) and shields broken (SUMMARY enemy_kinds).
var _boss_shield_blocked := 0
var _boss_shields_broken := 0
var _boss_heat_burns := 0
var _boss_heat_damage := 0.0
## BossWingGates event -> times (SUMMARY wing_gates).
var _wing_gate_events: Dictionary[String, int] = {}
## Server: carried-item statuses applied or refreshed, and removed
## (CarriedStatus; SUMMARY loot_carry). Ticks between checks (loot.cfg [carried]).
var _carry_applied := 0
var _carry_removed := 0
var _carry_check_ticks := 15
## Where each living player stands as enemies see it (_enemy_targets), this tick.
var _enemy_view: Dictionary = {}
## Enemy swings that connected with a player (including blocked ones).
var _enemy_hits := 0
## Player hits on enemies.
var _enemy_damaged := 0
var _enemy_kills := 0
## Taunts (forces_target statuses) applied to enemies.
var _taunts := 0
## Enemies that gained threat from a heal (one per enemy per heal).
var _heal_threat := 0
## Player attacks that connected with another player (including evaded/blocked).
var _pvp_hits := 0
## Player attacks that touched an ally and were ignored (once per attack and ally).
var _ally_hits_ignored := 0
## Player-vs-player harm refused because one of them stood in a town (no PvP
## in towns, town_blocks_pvp).
var _town_pvp_refused := 0
var _ability_uses := 0
## Ability hits that connected with a player or enemy (including blocked/parried).
var _ability_hits := 0
var _parries := 0
var _swaps := 0
## Light combo steps after the first started (light_chains=), and of them the
## combo's last step (light_finishers=).
var _light_chains := 0
var _light_finishers := 0
# Statuses (for the smoke test summary)
## Statuses applied by the server (debuffs from hits, on-hit bleeds), and how
## many of those landed on enemies.
var _statuses_applied := 0
var _statuses_on_enemies := 0
## Abilities started that buff their user (applied inside the sim).
var _self_buffs := 0
## Damage-over-time ticks (bleed) that dealt damage, and their total damage.
var _status_ticks := 0
var _status_damage := 0.0
## Debuffs between allies: refused by _give_status (should never even be tried,
## since hits on allies are ignored), and applied (must stay 0).
var _ally_statuses_refused := 0
var _ally_statuses_applied := 0
## Forced movement started (see _force_player / _force_enemy): on players (by
## anyone), on players by another player, on enemies, and launches among them.
var _forced_players := 0
var _forced_pvp := 0
var _forced_enemies := 0
var _launches := 0
## Weapon id -> abilities started with it.
var _ability_uses_by_weapon: Dictionary[String, int] = {}
# Ember, Wings and Rebirth (for the smoke test summary)
## Ember the server granted (damage dealt/taken, healing) and Ember spent on
## Wing abilities (in the sim), totals over all players.
var _ember_gained := 0.0
var _ember_spent := 0.0
var _wing_uses := 0
## Rebirths started (died with enough Ember) and finished (rose again).
var _rebirths_started := 0
var _rebirths := 0
## Heals that restored health, and the health restored.
var _heals := 0
var _healed := 0.0
## Health restored by out-of-combat regeneration; Rebirth bursts and their hits.
var _regen_healed := 0.0
var _rebirth_bursts := 0
var _rebirth_burst_hits := 0
## Hits on an ally that a Shield Wall holder blocked for them.
var _shield_wall_covers := 0
## Hold the Line pokes (Spear capstone).
var _line_pokes := 0
## Juggernaut (server): critical hits (Headsman), Hooked targets staggered
## (Warden), chargers staggered by Brace, Bloodied stacks gained.
var _crits := 0
## Crits from gear crit chance (Sear), a subset of _crits.
var _gear_crits := 0
## Hits on players that their armor reduced, and the damage it stopped.
var _armored_hits := 0
var _armor_stopped := 0.0
## Gear perks (PerkDefs) that went off, perk id -> times (SUMMARY perks), and
## the health/Ember/damage they gave.
var _perk_triggers: Dictionary[String, int] = {}
## Server: gear perks' cooldowns and what they follow between ticks.
var _perk_clock := PerkClock.new()
var _perk_amounts: Dictionary[String, float] = {}
var _hook_staggers := 0
var _brace_staggers := 0
var _ramp_stacks := 0
## Juggernaut: Earthshaker aftershocks sent, Tempest Wings wall stuns, Anchor
## Defiant stacks given (one per taunted enemy).
var _aftershocks := 0
var _wall_stuns := 0
var _roar_guards := 0
## Hits whose stagger or forced movement hyper armor refused.
var _armor_absorbed := 0
## Earthshaker rings rolling outward (server), and the targets they hit.
var _shock_rings: Array[ShockRing] = []
var _aftershock_hits := 0
## Hooking Pull hits that didn't mark Hooked (no Warden capstone).
var _hooks_unmarked := 0
## Assassin (server): backstabs (hits from behind or on an unaware enemy),
## Primed crits used, Feint reads (a blocked/evaded Feint, or one landing on
## an enemy mid-swing).
var _backstabs := 0
var _primed_crits := 0
var _feint_reads := 0
## Throwing Knives (server): Marked hits used, free Fans of Knives (Flurry),
## heals cut by poison (Venom).
var _marked_hits := 0
## Server: a healing mark (Sapped) used by the hit being worked out: the fraction
## of its damage that heals the marker (_marked_scale -> _heal_from_mark).
var _mark_heal_due := 0.0
## Hits that used a healing mark (SUMMARY mage mark_heals=).
var _mark_heals := 0
var _flurry_fans := 0
var _heal_cuts := 0
## Ranger (server): Ignites that detonated stacks (and stacks used), loaded
## chamber shots (Siege), heavy shots that pierce (Marksman), Parting Shot
## buffs from rolls, hits on a Hunter's Mark target by its marker.
var _ignites := 0
var _ignited_stacks := 0
var _loaded_shots := 0
var _piercing_heavies := 0
var _parting_shots := 0
var _hunted_hits := 0
## Zones (server): Mirror Image decoy bursts, Shadow Swaps.
var _decoy_bursts := 0
var _shadow_swaps := 0
## Mage (server): ally heals/shields from beams, Wards given, damage absorbed,
## Focus and Ascendant refunds.
var _ally_supports := 0
var _shields := 0
var _absorbed := 0.0
var _focus_refunds := 0
var _aura_refunds := 0
## Paladin (server): Devotion heal pulses, cleansed debuffs, blessings given,
## deflected and reflected projectiles, damage Guardian Wing moved, Kindle Life
## revivals, Judgment marks.
var _heal_pulses := 0
var _cleanses := 0
var _blessings := 0
var _deflections := 0
var _reflections := 0
var _shared_damage := 0.0
var _kindled := 0
var _judgments := 0

## World/Map: the level (ground, walls, enemy/node/station/spawn markers).
var map: GameMap
## Parties (World/Party, both sides). See are_allies.
var party: PartySystem
## World/Loot: drops, pickup, inventories (both sides).
var loot: LootSystem
## World/Tradeskills: tradeskill levels and XP (both sides).
var tradeskills: TradeskillSystem
## World/Gathering: gathering nodes (both sides; markers under World/Map/GatherNodes).
var gathering: GatheringSystem
## World/Crafting: crafting stations and recipes (both sides; markers under World/Map/Stations).
var crafting: CraftingSystem
## World/Fishing: casting a line into ponds and streams (both sides).
var fishing: FishingSystem
## World/Npcs: NPCs and dialogue (both sides; markers under World/Map/Npcs).
var npcs: NpcSystem
## World/Interact: quest interactables (both sides; markers under World/Map/Interactables).
var interact: InteractSystem
## World/Defend: "defend a spot" quest events (both sides).
var defend: DefendSystem
## World/Recall: recall to the nearest town (both sides; markers under World/Map/Towns).
var recall: RecallSystem
## World/Trade: trading items between two players (both sides).
var trade: TradeSystem
## World/Progression: character level and weapon mastery (both sides; server holds them).
var progression: ProgressionSystem
## World/Quests: quests under way and done (both sides; server holds them).
var quests: QuestSystem
## World/Journal: places, lore pages and first-time bonuses (both sides).
var journal: JournalSystem
## World/Saves (server only, else null): loading and saving characters.
var saves: SaveService
## Projectiles (World/Projectiles, both sides).
var _projectiles: ProjectileSystem
## World/Zones: ground zones and summons (the AREA and SUMMON tags).
var zones: ZoneSystem
## World/WingLights: braziers and mirrors only Wing abilities light.
var wing_lights: WingLightSystem
## World/EnemyNav (server only, else null): the walkable area enemies path on.
var enemy_navigation: EnemyNavigation

# Client
var _hud: Hud
var _local_player: Player
var _render_clock := RenderClock.new()
## _render_clock's time this frame (-1 before the first snapshot).
var _render_time := -1.0
## Bots: how smooth the connection looks (NetFeel), or null; and the render
## clock at its last frame.
var _net_feel: NetFeel = null
var _feel_time := 0.0
var _interpolation_delay := 0.1
## Client: how far past its newest sample a remote body is drawn (s), and the
## fastest it carries on (m/s) (network.cfg [client], SnapshotGap).
var _remote_smoothing := 0.0
var _remote_snap_distance := 2.0
var _extrapolate_max := 0.0
var _extrapolate_max_speed := 0.0
var _input_redundancy := 3
var _snapshots_received := 0
## Remote players that left: peer id -> meters seen moving (for the summary,
## since the other bot can quit a moment before this one prints it).
var _departed_seen := {}
## Client: players and enemies dropped because they left the snapshot (left the
## game or out of view: interest management).
var _out_of_view := 0
## Client: players and enemies kept through a snapshot that skipped their entry
## (a crowd rotating: still in view).
var _skipped_kept := 0
## Client, drawing only (ViewFade, network.cfg [client] view_fade_*): seconds
## a body takes to fade in as it comes into view and out as a ghost as it
## leaves, the distance (m) under which it pops instead, and how far (m) the
## local player may move between two snapshots before nothing fades.
var _view_fade_in := 0.0
var _view_fade_out := 0.0
var _view_fade_near := 0.0
var _view_fade_jump := 0.0
## Client: bodies that left view, fading out where they were last drawn: out
## of World/Players and World/Enemies, so nothing finds, hits or counts them.
var _ghosts: Node3D
## Client: the local player's position at the previous snapshot (its jumps).
var _fade_anchor := Vector3.INF
## Bot: the peer id of the last other player it saw (its turn order).
var _bot_other_peer := 0
## Bot: its duel partner (BotPairs) and when their duel began (bot_time,
## -1 = not yet; see BOT_DUEL_START). A new partner (more bots still joining)
## before BOT_DUEL_LATEST starts it over.
var _bot_duel_partner := 0
var _bot_duel_from := -1.0
## Client: msec (Time.get_ticks_msec) when our player appeared; -1 = not yet. A
## bot's schedule counts from here (bot_time), not from launch: loading takes longer
## on a busy machine and as the game's art grows, and the time lost skipped the
## fights at the start of the schedule.
var _joined_msec := -1
## Bot, --bot-party: heavies started within reach of its ally, and when it
## began (bot_time; -1 = not yet). See BOT_ALLY_HEAVIES.
var _bot_ally_heavies := 0
var _bot_ally_from := -1.0
## Bot: its duel partner has hit its guard, or it its partner's (blocked or
## broken), so the guard may come down (see BOT_DUEL_GUARD, BOT_GUARD_RETRY_FROM).
var _bot_duel_guard_hit := false
## Bot: the previous tick's bot_time (s).
var _bot_last_t := 0.0
## Bot: sidesteps an errand walk past what blocks it (_bot_errand_move).
var _bot_unstick := BotUnstick.new()
## The click that captures the mouse mustn't also attack: after capturing, the
## attack button has to be released once before it counts.
var _attack_blocked := true
## Hold to aim: an aimed-zone ability's key casts on release (AimHold).
var _aim_hold := AimHold.new()
var _hits_landed := 0
var _hits_taken := 0
## Client, drawing only: hits by others held until the render clock reaches the
## tick they happened on (HitDisplayQueue; network.cfg [client]
## hit_display_sync, hit_display_max_delay s).
var _hit_display := HitDisplayQueue.new()
var _hit_display_sync := true
var _hit_display_max_delay := 0.3
## Client summary: hit events received, shown (at once or later), held, shown
## by the cap, dropped (no target: on arrival, or gone while held), and the
## held ones' delays.
var _hits_received := 0
var _hits_shown := 0
var _hits_held := 0
var _hits_capped := 0
var _hits_dropped := 0
var _hits_dropped_held := 0
var _hit_delay_total_ms := 0
var _hit_delay_max_ms := 0
## Local time (msec) when the local player respawns, or -1 when alive.
var _respawn_at_msec := -1
var _bot := false
var _bot_last_phase := 0.0
var _bot_swaps_before := 0
## The bot slots its status abilities once, when its first build arrives.
var _bot_status_slots_sent := false
## Wing presses already made this cycle ("<cycle>:<ability id>").
var _bot_wing_pressed := {}
## Time (s) of the hitting ability that follows a self-buff, or -1.
var _bot_followup_at := -1.0
var _bot_first_ability_pressed := false
## Bot ability/Wing/dodge presses held back during its own light/heavy windup
## (a press there would cancel the swing: animation canceling).
var _bot_held_presses := 0
var _bot_next_weapon_msec := 0
## Bot fight turn: when (s, like _bot_input's t) its last heavy hold began, or -1.
var _bot_heavy_at := -1.0
## Bot: the attack_serial of the last light it continued into a combo step
## (_bot_chain_input), so each step gets one tap.
var _bot_chain_serial := -1
## Bot: it has been moved by force / had a status from a Husk's hit since
## joining (_bot_invites_husk_hit).
var _bot_seen_forced := false
var _bot_seen_husk_status := false
## Bot: a damage-over-time tick (a bleed) has hurt it since joining.
var _bot_seen_dot := false
## Bot: it has died and come back by a respawn (not a Rebirth) since joining;
## dead last tick, and whether that death is a Rebirth.
var _bot_seen_respawn := false
var _bot_was_dead := false
var _bot_death_rebirths := false
## Bot: other players it has killed (the duel's attacker stops after two).
var _bot_player_kills := 0
## Bot: the training dummy push (_bot_dummy_input): 0 = not yet, 1 = under way,
## 2 = done. When it began (ms), and when its push began (ms, -1 = walking).
var _bot_dummy_step := 0
var _bot_dummy_msec := -1
var _bot_dummy_push_msec := -1
var _bot_dummy_swapped := false
## Bot: how long its dummy push holds attack (ms; 0 for a knockback ability).
var _bot_dummy_hold := 0
## Bot: its Vault test (_bot_vault_input): 0 = not yet, 1 = jumped, 2 = pressed;
## when it jumped or pressed (ms); the press on this tick's buttons; waiting to
## jump; presses made in the air and Vaults started.
var _bot_vault_step := 0
var _bot_vault_msec := 0
var _bot_vault_press := 0
var _bot_vault_armed := false
var _bot_vaults_pressed_in_air := 0
var _bot_vaults_started := 0
var _bot_was_vaulting := false
var _verbose := false
var _log_timer := 0.0
## The physics tick the HUD was last filled in at.
var _hud_tick := -1
var _last_screenshot_slot := -1
var _mastery_panel: MasteryPanel

@onready var _players: Node3D = $Players
@onready var _enemies: Node3D = $Enemies
var _builds: BuildService


func _ready() -> void:
	_verbose = LaunchArgs.has_flag("verbose")
	_add_map()
	_add_party_system()
	_add_projectile_system()
	_add_zone_system()
	_builds = BuildService.new()
	_builds.name = "Builds"
	add_child(_builds)
	_add_loot_system()
	# World/Tradeskills must exist on the server and every client (RPCs by path).
	tradeskills = TradeskillSystem.new()
	tradeskills.name = "Tradeskills"
	add_child(tradeskills)
	loot.tradeskills = tradeskills
	_add_wing_lights()
	_add_gathering_system()
	# Gathering feeds tradeskills (server): XP per gather; the skill's level shortens
	# the gather time and can add a bonus unit.
	gathering.gathered.connect(tradeskills.on_gathered)
	# ...and the class's gathering passive ([gathering] in the class file) too.
	gathering.time_multiplier_hook = _gather_time_multiplier
	gathering.yield_bonus_hook = _gather_bonus_yield
	_add_crafting_system()
	_add_fishing_system()
	# A gather or a catch may turn up a cinder (server).
	gathering.gathered.connect(crafting.on_gathered)
	fishing.caught.connect(crafting.on_gathered)
	_add_npc_system()
	_add_recall_system()
	_add_trade_system()
	# World/Progression: character and weapon mastery levels (both sides).
	progression = ProgressionSystem.new()
	progression.name = "Progression"
	add_child(progression)
	# Kills (World._damage_enemy), gathers and crafts (tradeskill XP) give XP; level-ups raise the tree
	# points World/Builds allows (server).
	gathering.gathered.connect(progression.on_gathered)
	fishing.caught.connect(progression.on_gathered)
	tradeskills.xp_earned.connect(progression.on_tradeskill_xp)
	_builds.progression = progression
	progression.points_changed.connect(_builds.on_points_changed)
	_add_quest_system()
	_add_journal_system()
	_add_interact_system()
	_add_defend_system()
	if multiplayer.is_server():
		var snapshot_rate: int = Tuning.get_value("network", "server", "snapshot_rate")
		_snapshot_interval = maxi(1, roundi(Engine.physics_ticks_per_second / float(snapshot_rate)))
		_carry_check_ticks = maxi(1, roundi(Engine.physics_ticks_per_second
				* float(Tuning.get_value("loot", "carried", "check_interval"))))
		_interest = Interest.new(Tuning.get_value("network", "interest", "enter_radius"),
				Tuning.get_value("network", "interest", "exit_radius"),
				Tuning.get_value("network", "interest", "event_margin"))
		_interest.set_rotation(Tuning.get_value("network", "interest", "nearest_players"),
				Tuning.get_value("network", "interest", "nearest_enemies"),
				Tuning.get_value("network", "interest", "max_skipped"))
		_max_snapshot_bytes = Tuning.get_value("network", "interest", "max_snapshot_bytes")
		_max_input_buffer = Tuning.get_value("network", "server", "max_input_buffer")
		_max_inputs_per_tick = Tuning.get_value("network", "server", "max_inputs_per_tick")
		_lag_comp = Tuning.get_value("network", "lag_compensation", "enabled")
		_lag_max_rewind = roundi(float(Tuning.get_value("network", "lag_compensation", "max_rewind"))
				* Engine.physics_ticks_per_second)
		_lag_break_distance = Tuning.get_value("network", "lag_compensation", "teleport_distance")
		Net.player_left.connect(_on_peer_left)
		_add_save_service()
		enemy_navigation = EnemyNavigation.new()
		enemy_navigation.name = "EnemyNav"
		add_child(enemy_navigation)
		enemy_navigation.bake_static(self)
		_spawn_enemies()
	else:
		_interpolation_delay = Tuning.get_value("network", "client", "interpolation_delay")
		var clock_rate: int = Tuning.get_value("network", "server", "snapshot_rate")
		_render_clock = RenderClock.new(_interpolation_delay,
				Tuning.get_value("network", "client", "interpolation_extra_max"), 1.0 / clock_rate)
		_remote_smoothing = Tuning.get_value("network", "client", "remote_smoothing")
		_remote_snap_distance = Tuning.get_value("network", "client", "remote_snap_distance")
		_extrapolate_max = Tuning.get_value("network", "client", "extrapolate_max")
		_extrapolate_max_speed = Tuning.get_value("network", "client", "extrapolate_max_speed")
		_view_fade_in = Tuning.get_value("network", "client", "view_fade_in")
		_view_fade_out = Tuning.get_value("network", "client", "view_fade_out")
		_view_fade_near = (float(Tuning.get_value("network", "client", "view_fade_near"))
				* float(Tuning.get_value("network", "interest", "enter_radius")))
		_view_fade_jump = Tuning.get_value("network", "client", "view_fade_jump")
		_ghosts = Node3D.new()
		_ghosts.name = "Ghosts"
		add_child(_ghosts)
		var fade_prewarm := FadePrewarm.new()
		fade_prewarm.name = "FadePrewarm"
		add_child(fade_prewarm)
		_input_redundancy = Tuning.get_value("network", "client", "input_redundancy")
		_hit_display_sync = Tuning.get_value("network", "client", "hit_display_sync")
		_hit_display_max_delay = Tuning.get_value("network", "client", "hit_display_max_delay")
		_bot = LaunchArgs.has_flag("bot")
		_net_feel = NetFeel.new() if _bot else null
		Player.show_hitboxes = LaunchArgs.has_flag("hitboxes")
		# The lighting and quality preset (data/graphics.cfg, PlayerSettings) on the
		# map's environment, sun and the window's viewport: drawing, client only.
		GraphicsQuality.apply(map, get_viewport())
		# Region moods (data/regions.cfg): the sun, sky and fog of the region
		# the camera is in, over that look.
		RegionMoodDriver.attach(map, GraphicsQuality.current_values())
		# Ripples and spray where bodies wade through water (data/graphics.cfg [wading]).
		WadingSplashes.attach(self)
		_hud = HUD_SCENE.instantiate()
		add_child(_hud)
		_hud.setup_progression(progression)
		_hud.setup_points(_builds)
		_hud.setup_recall(recall)
		# The minimap and the full map (M); --map-panel opens the full map, for screenshots.
		_hud.setup_minimap(self, LaunchArgs.has_flag("map-panel"))
		# The quest tracker and the quest log (J); --quest-log-panel opens the log, for screenshots.
		_hud.setup_quests(quests, LaunchArgs.has_flag("quest-log-panel"))
		# The journal (H) and its "Discovered" banner; --journal-panel opens it, for screenshots.
		_hud.setup_journal(journal, LaunchArgs.has_flag("journal-panel"))
		_mastery_panel = MasteryPanel.new()
		_hud.add_child(_mastery_panel)
		_mastery_panel.setup(_builds)
		# For checking the panel from --screenshot-dir frames; =wings opens the Wings tab.
		if LaunchArgs.has_flag("mastery-panel") or LaunchArgs.get_value("mastery-panel") == "wings":
			_mastery_panel.toggle()
			if LaunchArgs.get_value("mastery-panel") == "wings":
				_mastery_panel.show_wings()
		# Load the player model and its clips now, not as the first player spawns
		# (a long frame there cost a prediction correction).
		CharacterModel.preload_assets()
		_client_ready.rpc_id(1)


func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		_server_tick(delta)
	elif _local_player:
		_client_tick(delta)


func _process(delta: float) -> void:
	if multiplayer.is_server():
		return
	if _render_clock.has_started():
		_render_clock.step(Time.get_ticks_usec() / 1000000.0)
		_render_time = _render_clock.time
		if _net_feel:
			_net_feel.note_clock(_render_time - _feel_time, delta)
			_feel_time = _render_time
		for player: Player in _players.get_children():
			if not player.is_local:
				player.interpolate(_render_time, _extrapolate_max, _extrapolate_max_speed)
		for enemy: Enemy in _enemies.get_children():
			enemy.viewer_distance = INF if _local_player == null \
					else enemy.global_position.distance_to(_local_player.global_position)
			enemy.interpolate(_render_time, _extrapolate_max, _extrapolate_max_speed)
		if _net_feel:
			_note_net_feel(delta)
		_step_view_fades(delta)
	_show_due_hits(delta)
	_update_hud()
	_maybe_save_screenshot()
	if _verbose:
		_log_timer += delta
		if _log_timer >= 2.0:
			_log_timer = 0.0
			print(_describe_players())


## Bots: how smoothly everyone else was drawn this frame (SUMMARY net_feel).
func _note_net_feel(delta: float) -> void:
	for player: Player in _players.get_children():
		if not player.is_local:
			_net_feel.note_body(player.peer_id, player.global_position,
					_render_time - player.newest_sample(), _extrapolate_max, delta)
	for enemy: Enemy in _enemies.get_children():
		_net_feel.note_body(enemy.enemy_id, enemy.global_position,
				_render_time - enemy.newest_sample(), _extrapolate_max, delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_hitboxes"):
		Player.show_hitboxes = not Player.show_hitboxes
	elif event.is_action_pressed(&"toggle_mastery") and _mastery_panel:
		_mastery_panel.toggle()


# --- Server ---

func _server_tick(delta: float) -> void:
	_tick += 1
	for player: Player in _players.get_children():
		if player.state.dead:
			_server_dead_player(player)
		if player.last_processed_seq > 0 and player.queued_inputs() == 0:
			_input_starved += 1
		player.server_process_inputs(_max_inputs_per_tick, delta)
		if player.blessing_until_tick >= 0 and _tick >= player.blessing_until_tick:
			player.blessing_until_tick = -1
			player.state.remove_rebirth_charge()  # Phoenix Blessing ran out unused
		_perk_clock.note_guard(player.peer_id, player.state.blocking, _tick)
		_check_wall_stun(player)
		_apply_player_status_damage(player)
		_apply_player_status_heal(player)
		_regen_health(player)
		_banked_fire(player)
	_enemy_view = _enemy_targets()
	for enemy: Enemy in _enemies.get_children():
		if enemy.dead:
			if enemy.boss_id != 0 or enemy.temporary:
				continue  # an add or event enemy never respawns (removed instead)
			if _tick >= enemy.respawn_at_tick:
				enemy.respawn()
				if _verbose:
					print("[server] enemy %d respawned" % enemy.enemy_id)
		else:
			enemy.server_step(_enemy_view, delta)
			_check_wall_stun(enemy)
			_apply_enemy_status_damage(enemy)
	for enemy: Enemy in _enemies.get_children():
		if enemy.brain.take_pulled() and not enemy.dead:
			_alert_camp(enemy)
	_step_boss_adds()
	_step_temporary_enemies()
	_step_boss_shields()
	_step_wing_gates()
	_step_boss_heat()
	if _tick % _carry_check_ticks == 0:
		_step_carried_statuses()
	for player: Player in _players.get_children():
		_hold_the_line(player)
	_projectiles.server_step(delta)
	_step_shock_rings(delta)
	zones.server_step()
	_record_positions()
	if _tick % _snapshot_interval == 0:
		_broadcast_snapshot()
		# With the views just updated: zones placed before a client joined or
		# came within range reach it now (once).
		zones.server_catch_up()


## Lag compensation: every player's and enemy's position at the end of this tick
## (what a snapshot sent now shows).
func _record_positions() -> void:
	if not _lag_comp:
		return
	for player: Player in _players.get_children():
		_history_of(player.peer_id).record(_tick, player.global_position)
	for enemy: Enemy in _enemies.get_children():
		_history_of(enemy.enemy_id).record(_tick, enemy.global_position)


func _history_of(id: int) -> PositionHistory:
	var history: PositionHistory = _histories.get(id)
	if history == null:
		# A few ticks more than the longest rewind, so an old view still finds one.
		history = PositionHistory.new(_lag_max_rewind + 3, _lag_break_distance)
		_histories[id] = history
	return history


## Server: where a target (peer id, or enemy id < 0) is tested for one of
## `attacker`'s hits: where it stood on the tick the attacker's client was
## drawing it (Player.last_view_tick, at most [lag_compensation] max_rewind
## back), not where it is now. Only the touch test moves back: blocks, parries,
## facing and i-frames stay the target's own, current ones.
func _lag_position(attacker: Player, target_id: int, current: Vector3) -> Vector3:
	if not _lag_comp or attacker.last_view_tick < 0 or not _histories.has(target_id):
		return current
	var view := clampi(attacker.last_view_tick, _tick - _lag_max_rewind, _tick)
	var rewound := _histories[target_id].at(view, current)
	if rewound != current:
		_lag_rewound_tests += 1
		_lag_rewind_ticks += _tick - view
		_lag_rewind_ticks_max = maxi(_lag_rewind_ticks_max, _tick - view)
	return rewound


## Counts a hit that the target's current position would have missed.
func _note_lag_hit(attacker: Player, attack: AttackParams, beam: PackedVector3Array,
		tested: Vector3, current: Vector3, radius: float, height: float) -> void:
	if tested != current and not MeleeHitbox.touches(attacker.global_position,
			attacker.state.yaw, attack, beam, current, radius, height):
		_lag_saved_hits += 1


## Server, physics step only: a hitbox (or a Hold the Line poke, a Rebirth
## burst) touched a target; it only counts when a line through the world
## (layer 1) runs clear from the attacker's chest (a beam: from its start,
## `beam`[0], after the chest sees it) to one of the target's sample points
## (MeleeWalls, data/combat.cfg [melee_walls]). Positions are the ones the hit
## test used (a player's attack: the lag-compensated target). Rays are cast only
## here, so only for targets already touched. `target_rid` is left out of the
## query (bodies aren't on layer 1 anyway).
func _clear_of_walls(attacker_feet: Vector3, attacker_height: float, beam: PackedVector3Array,
		target_feet: Vector3, target_height: float, target_rid: RID) -> bool:
	var params := MeleeWalls.tuned()
	if not params.enabled:
		return true
	var chest := MeleeWalls.origin(attacker_feet, attacker_height, params)
	var exclude: Array[RID] = [target_rid]
	var check := MeleeWalls.check(chest, beam[0] if beam.size() == 2 else chest,
			MeleeWalls.target_points(target_feet, target_height, params),
			MeleeWalls.world_ray(get_world_3d().direct_space_state, exclude))
	_wall_tests += 1
	_wall_rays += check.rays
	if not check.clear:
		_walls_blocked += 1
	return check.clear


## Body height of a player (id > 0) or an enemy (id < 0), for MeleeWalls.
static func _body_height_of(id: int) -> float:
	return Player.BODY_HEIGHT if id > 0 else Enemy.BODY_HEIGHT


## Each recipient gets its own player's full entry (Player.get_snapshot: what
## reconciliation needs) and everyone else's slim one (get_view_snapshot), in
## NetCodec bytes (with NetStrings.current(): weapon ids, Wing sets and enemy
## kinds go as table indices). Every entry is encoded once and reused for every
## recipient.
## Interest management: a recipient gets only the players and enemies near it,
## itself and its party members (Interest.update). When they don't all fit
## max_snapshot_bytes, they rotate (Interest.pick): the entries left out this
## time are listed by id, so the client keeps them (it drops only what no
## longer comes in either list).
func _broadcast_snapshot() -> void:
	var table := NetStrings.current()
	var full := {}
	var views := {}  # peer id -> view entry bytes
	var positions := {}  # peer id / enemy id -> position
	var skip_sizes := {}  # id -> bytes in the skipped list
	for player: Player in _players.get_children():
		full[player.peer_id] = NetCodec.encode(player.get_snapshot(), table)
		views[player.peer_id] = NetCodec.encode(player.get_view_snapshot(), table)
		positions[player.peer_id] = player.global_position
		skip_sizes[player.peer_id] = _skip_size(player.peer_id)
		_note_entry_size(0, full[player.peer_id].size())
		_note_entry_size(1, views[player.peer_id].size())
	var enemy_entries := {}  # enemy id -> entry bytes
	for enemy: Enemy in _enemies.get_children():
		enemy_entries[enemy.enemy_id] = NetCodec.encode(enemy.get_snapshot(), table)
		positions[enemy.enemy_id] = enemy.global_position
		skip_sizes[enemy.enemy_id] = _skip_size(enemy.enemy_id)
		_note_entry_size(2, enemy_entries[enemy.enemy_id].size())
	# Headers: the outer array, both lists and the skipped list (counts up to
	# 16,383 take 2 bytes each).
	var none: Array[int] = []
	var fixed := _snapshot_bytes_for(-1, none, none, full, views, enemy_entries).size() + 4
	for peer_id in _connected_player_ids():
		var always: Array = [peer_id]
		for other: int in views:
			if other != peer_id and are_allies(peer_id, other):
				always.append(other)
		var in_view := _interest.update(peer_id, positions[peer_id], positions, always)
		var sizes := {}
		for id in in_view:
			if id < 0:
				sizes[id] = enemy_entries[id].size()
			else:
				sizes[id] = (full[id] if id == peer_id else views[id]).size()
		var pick := _interest.pick(peer_id, positions[peer_id], in_view, positions, sizes,
				skip_sizes, fixed, _max_snapshot_bytes, always)
		if not pick.skipped.is_empty():
			_rotated_snapshots += 1
			_skipped_entries += pick.skipped.size()
		var data := _snapshot_bytes_for(peer_id, pick.carried, pick.skipped, full, views,
				enemy_entries)
		var seen_players := 0
		for id in in_view:
			if id > 0:
				seen_players += 1
		_hidden_players += views.size() - seen_players
		_hidden_enemies += enemy_entries.size() - (in_view.size() - seen_players)
		_snapshots_sent += 1
		_snapshot_bytes += data.size()
		_snapshot_bytes_max = maxi(_snapshot_bytes_max, data.size())
		_receive_snapshot.rpc_id(peer_id, _tick, data)


## One recipient's snapshot bytes: `[players, enemies, skipped]`: the entries
## of `carried` (its own player's full entry, the others' view entries), then
## the ids in view whose entries were left out this time (PackedInt32Array).
func _snapshot_bytes_for(peer_id: int, carried: Array[int], skipped: Array[int], full: Dictionary,
		views: Dictionary, enemy_entries: Dictionary) -> PackedByteArray:
	var seen_players: Array[int] = []
	var seen_enemies: Array[int] = []
	for id in carried:
		if id > 0:
			seen_players.append(id)
		else:
			seen_enemies.append(id)
	var buffer := StreamPeerBuffer.new()
	NetCodec.write_array_header(buffer, 3)
	NetCodec.write_array_header(buffer, seen_players.size())
	for id in seen_players:
		buffer.put_data(full[id] if id == peer_id else views[id])
	NetCodec.write_array_header(buffer, seen_enemies.size())
	for id in seen_enemies:
		buffer.put_data(enemy_entries[id])
	buffer.put_data(NetCodec.encode(PackedInt32Array(skipped)))
	return buffer.data_array


## Bytes an id takes in a snapshot's skipped list (its varint).
static func _skip_size(id: int) -> int:
	return NetCodec.encode(PackedInt32Array([id])).size() - 2  # less the tag and count


func _note_entry_size(kind: int, size: int) -> void:
	_entry_bytes_max[kind] = maxi(_entry_bytes_max[kind], size)


## Peers with a player in the world. A peer can be mid-disconnect for a moment
## before player_left fires, so check the connection too.
func _connected_player_ids() -> Array[int]:
	var connected := multiplayer.get_peers()
	var ids: Array[int] = []
	for player: Player in _players.get_children():
		if player.peer_id in connected:
			ids.append(player.peer_id)
	return ids


## Server: the clients that get a reliable gameplay event about `ids`
## (attacker, target, owner) happening at `at`: those that see one of them (or
## are one), or are within the interest event radius + `extra` m of `at`
## (Interest.event_recipients). Counted for "SUMMARY net events_sent= events_culled=".
func event_recipients(ids: Array, at: Vector3, extra := 0.0, use_place := true) -> Array[int]:
	var viewers := event_viewers()
	var result := _interest.event_recipients(viewers, ids, at, extra, use_place)
	note_events(result.size(), viewers.size() - result.size())
	return result


## Server: every connected peer with a player -> its server position (the
## viewers Interest.event_recipients chooses from).
func event_viewers() -> Dictionary:
	var viewers := {}
	for peer_id in _connected_player_ids():
		viewers[peer_id] = (_players.get_node(str(peer_id)) as Node3D).global_position
	return viewers


## Server: the interest views (Interest; lasting things catch up with it:
## ZoneSystem.server_catch_up).
func interest() -> Interest:
	return _interest


## Server: the still-connected peers of a recipient list fixed earlier (a
## projectile's or zone's, so no client has half of one), counted like
## event_recipients.
func connected_of(recipients: Array[int]) -> Array[int]:
	var connected := _connected_player_ids()
	var result: Array[int] = []
	for peer_id in recipients:
		if peer_id in connected:
			result.append(peer_id)
	note_events(result.size(), connected.size() - result.size())
	return result


## Server: counts events sent and left out (for the summary).
func note_events(sent: int, culled: int) -> void:
	_events_sent += sent
	_events_culled += maxi(0, culled)


## The client's World is up: spawn the character it chose at login
## (AccountService.character_of; a peer that hasn't chosen one is ignored).
@rpc("any_peer", "call_remote", "reliable")
func _client_ready() -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if _players.has_node(str(peer_id)):
		return
	var accounts := get_node_or_null("../Accounts") as AccountService
	var character: Dictionary = accounts.character_of(peer_id) if accounts else {}
	if character.is_empty():
		print("[server] peer %d sent ready without choosing a character: ignored" % peer_id)
		return
	var class_id: String = character["class_id"]
	var player: Player = PLAYER_SCENE.instantiate()
	player.name = str(peer_id)
	player.peer_id = peer_id
	var angle := _players.get_child_count() * TAU / 8.0
	player.position = map.player_spawns()[0] + Vector3(cos(angle), 0.0, sin(angle)) * SPAWN_RADIUS \
			+ Vector3.UP * 0.1
	player.attack_stepped.connect(_on_attack_stepped)
	player.ability_started.connect(_on_ability_started)
	player.weapon_swapped.connect(_on_weapon_swapped)
	player.light_chained.connect(_on_light_chained)
	player.projectile_released.connect(_projectiles.server_fire)
	player.projectile_released.connect(_knife_flurry)
	player.dodged.connect(_parting_shot)
	player.dodged.connect(_roll_zone)
	player.roll_ended.connect(zones.server_roll_ended)
	player.zone_placed.connect(func(p: Player) -> void:
		zones.server_place_for_attack(p, p.state.current_attack(p.params)))
	player.equip_finished.connect(loot.finish_equip)
	player.equip_finished.connect(gathering.finish_gather)
	player.equip_finished.connect(crafting.finish_craft)
	player.equip_finished.connect(recall.finish_recall)
	player.equip_finished.connect(interact.finish_interact)
	# The character's save (build, bag, gear, tradeskills) through the normal
	# rules; a new character's is its class default. Null without a database.
	var save: CharacterSave = saves.load_character(character["id"]) if saves else null
	progression.add_player(peer_id, save)  # before the build: its levels give the tree points
	var refused := _builds.setup_player(player, class_id, save)
	if save and not refused.is_empty():
		saves.note_refused(save, refused)
	_players.add_child(player)
	_builds.send_build(player)
	loot.add_player(peer_id, save)
	wing_lights.send_to(peer_id)
	player.health = player.max_health()  # saved gear can raise it
	player.state.stamina = player.state.max_stamina(player.params)  # and stamina
	tradeskills.add_player(peer_id, save)
	quests.add_player(peer_id, save)  # after the bag and levels: a ready quest's rewards
	journal.add_player(peer_id, save)
	gathering.add_player(peer_id)
	recall.send_cooldown(peer_id)  # a cooldown kept from an earlier visit: the HUD shows it
	if saves:
		saves.track(peer_id, save)
	print("[server] peer %d joined as %s, a %s (%d players)" % [
			peer_id, character["name"], player.build.class_def.id, _players.get_child_count()])


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _submit_inputs(inputs: Array) -> void:
	if not multiplayer.is_server() or inputs.size() > MAX_INPUTS_PER_PACKET:
		return
	var player := _players.get_node_or_null(str(multiplayer.get_remote_sender_id())) as Player
	if player:
		var lost := player.inputs_lost
		var dropped := player.inputs_dropped
		player.server_queue_inputs(inputs, _max_input_buffer)
		_input_lost += player.inputs_lost - lost
		_input_dropped += player.inputs_dropped - dropped
		_input_queue_max = maxi(_input_queue_max, player.queued_inputs())


func _on_peer_left(peer_id: int) -> void:
	var player := _players.get_node_or_null(str(peer_id))
	if player:
		_players.remove_child(player)
		player.queue_free()
	_histories.erase(peer_id)
	_interest.forget(peer_id)
	_perk_clock.forget(peer_id)
	print("[server] peer %d left (%d players)" % [peer_id, _players.get_child_count()])


## Server: a player's hitbox (attack or ability) is live this step. It can hit
## other players and enemies, each at most once per hit window. An attack with
## max_targets skips to its recovery once it has hit that many (Shield Charge
## stops at its first contact), but everything its hitbox touches on the step it
## reaches the limit is still hit, and so is everything within its impact_radius
## then, so a charge into a group hits the whole group.
## Server: a light combo's later step started (counted for SUMMARY abilities).
func _on_light_chained(player: Player) -> void:
	_light_chains += 1
	if player.state.light_step == player.state.weapon(player.params).light_steps() - 1:
		_light_finishers += 1


func _on_attack_stepped(attacker: Player) -> void:
	var attack := _with_range_upgrade(attacker, attacker.state.current_attack(attacker.params))
	if _target_limit_reached(attacker, attack):
		return
	var damage_scale := (attacker.damage_multiplier(attack)
			* attacker.state.statuses.damage_dealt_multiplier(attacker.params.statuses))
	if attack.window_ramp != 0.0:  # Searing Ray: later windows hit harder
		damage_scale *= 1.0 + attack.window_ramp * maxi(0, attack.window_at(attacker.state.attack_tick))
	# After damage_multiplier: it tells a heavy apart by identity.
	attack = _with_hammer_capstones(attacker, attack)
	var connected := _hit_targets(attacker, attack, damage_scale)
	if (connected > 0 and attack.impact_radius > 0.0
			and _target_limit_reached(attacker, attack)):
		connected += _hit_targets(attacker, attack.radial_copy(attack.impact_radius),
				damage_scale)
	if connected > 0:
		_on_player_attack_connected(attacker, attack, connected)


## Server: one pass of an attacker's hitbox (`attack`, which may be a radial
## impact copy) over every player and enemy not yet hit this window. Returns
## how many it connected with.
func _hit_targets(attacker: Player, attack: AttackParams, damage_scale: float) -> int:
	var connected := 0
	var read := false
	var execute := attacker.execute_bonus()
	var beam := _beam_of(attacker, attack)
	if not attacker.attack_results.has(attacker.peer_id) and (_supports_allies(attack)
			or attack.self_heal > 0.0):
		# Ward, Cleansing Flame, Phoenix Blessing, Benediction: the user too.
		attacker.attack_results[attacker.peer_id] = true
		if attack.self_heal > 0.0:
			_heal_player(attacker, attack.self_heal * attacker.damage_multiplier(attack), attacker.peer_id)
		if _supports_allies(attack):
			_support_one(attacker, attack, attacker)
	for target: Player in _players.get_children():
		if target == attacker:
			continue
		var target_pos := _lag_position(attacker, target.peer_id, target.global_position)
		if _ally_support(attacker, attack, target, beam, target_pos) or attack.allies_only:
			continue
		var result := _strike_player(attacker.peer_id, attacker.global_position,
				attacker.state.yaw, attack, attacker.attack_results, target, target_pos,
				damage_scale, execute, beam)
		if result >= 0:
			_note_lag_hit(attacker, attack, beam, target_pos, target.global_position,
					Player.BODY_RADIUS, Player.BODY_HEIGHT)
		if result in [HIT_BLOCKED, HIT_GUARD_BROKEN, HIT_EVADED]:
			read = true
		if result >= 0:
			_pvp_hits += 1
		if result >= 0 and result != HIT_EVADED:
			connected += 1
		if result == HIT_DAMAGED:
			_give_hit_statuses(attacker.peer_id, attack,
					attacker.on_hit_statuses_for_window(), target)
			_hamstringer(attacker, target)
	for enemy: Enemy in _enemies.get_children():
		if enemy.dead or attacker.attack_results.has(enemy.enemy_id) or attack.allies_only:
			continue
		var enemy_pos := _lag_position(attacker, enemy.enemy_id, enemy.global_position)
		if not MeleeHitbox.touches(attacker.global_position, attacker.state.yaw, attack, beam,
				enemy_pos, Enemy.BODY_RADIUS, Enemy.BODY_HEIGHT):
			continue
		if not _clear_of_walls(attacker.global_position, Player.BODY_HEIGHT, beam, enemy_pos,
				Enemy.BODY_HEIGHT, enemy.get_rid()):
			continue
		_note_lag_hit(attacker, attack, beam, enemy_pos, enemy.global_position,
				Enemy.BODY_RADIUS, Enemy.BODY_HEIGHT)
		attacker.attack_results[enemy.enemy_id] = true
		connected += 1
		if enemy.brain.mode == EnemyBrain.Mode.ATTACK:
			read = true
		if not strike_enemy(attacker.peer_id, attacker.global_position, attacker.state.yaw,
				attack, enemy, damage_scale, attacker.on_hit_statuses_for_window, execute):
			_hamstringer(attacker, enemy)
	if read:
		_feint_read(attacker, attack)
	return connected


## Server: an aimed beam's line (or an aimed cone's axis: AttackParams.aimed_beam,
## aimed_cone) this step, as [origin, unit direction]: from the attacker's beam
## origin toward its aim point (World.aim_point: the crosshair of the input just
## simulated, so a channel follows it), pitch included. Empty for any other attack.
func _beam_of(attacker: Player, attack: AttackParams) -> PackedVector3Array:
	if not (attack.aimed_beam or attack.aimed_cone):
		return PackedVector3Array()
	var tuning := AimRay.tuned()
	var origin := AimRay.beam_origin(attacker.global_position, attacker.state.yaw, tuning)
	return PackedVector3Array([origin, AimRay.beam_direction(origin,
			aim_point(attacker, attack.allies_only), attacker.aim_ray(), tuning)])


## Server: a player's attack (or projectile) connected with a living enemy:
## damage (× its damage-taken statuses), Ember, stagger, and if it survives the
## attack's statuses (plus on_hit's, e.g. Bloodlust's bleed; on_hit returns
## Array[Vector2i]) and force away from attacker_pos. execute: the attacker's
## execute bonus (Finishing Thrust, MasteryTree.execute_multiplier on the
## enemy's health). Returns true if it died.
func strike_enemy(attacker_id: int, attacker_pos: Vector3, attacker_yaw: float,
		attack: AttackParams, enemy: Enemy, damage_scale: float, on_hit: Callable,
		execute := Vector2.ZERO) -> bool:
	if enemy.warded:
		if enemy.gates != null and not enemy.is_flying():
			# Striking a ward only Wing abilities open still builds the Ember for one.
			_ember_from_damage(attacker_id, null, attack.damage * damage_scale)
		_shielded_hit(enemy, attacker_id, attack.damage * damage_scale)
		return false
	var was_staggered := enemy.brain.mode == EnemyBrain.Mode.STAGGERED
	var backstab := _is_backstab(attacker_id, attacker_pos, enemy)
	var crit := _crit_multiplier(attacker_id, attack, was_staggered, backstab)
	var base := attack.damage + _detonate(attacker_id, attack, enemy.statuses, enemy.status_defs, null)
	var damage := (base * damage_scale * crit
			* _backstab_scale(attacker_id, attack, backstab)
			* _marked_scale(attacker_id, attack, enemy.statuses, enemy.status_defs, null)
			* _hunted_scale(attacker_id, enemy.statuses, enemy.status_defs)
			* _far_sight_scale(attacker_id, enemy)
			* _execute_scale(execute, attack, enemy.health / enemy.max_health, attacker_id)
			* enemy.statuses.damage_taken_multiplier(enemy.status_defs))
	_enemy_damaged += 1
	_ember_from_damage(attacker_id, null, damage)
	var stagger := _with_hook_stagger(attacker_id, enemy,
			_with_surge_stagger(attacker_id, attack.stagger_ticks))
	_lifesteal(attacker_id, attack, damage)
	_heal_from_mark(attacker_id, damage)
	if _damage_enemy(enemy, damage, stagger, attacker_id,
			HIT_CRITICAL if crit > 1.0 else HIT_DAMAGED):
		return true
	_give_hit_statuses(attacker_id, attack, on_hit.call(), enemy)
	_stoked(attacker_id, enemy.enemy_id)
	_force_enemy(attacker_pos, attacker_yaw, attack, enemy, was_staggered, attacker_id)
	return false


func _on_ability_started(player: Player) -> void:
	var started := player.state.current_ability(player.params)
	if started and started.swap_places:
		_shadow_swap(player)
	if started:
		_mage_ability_started(player, started)
	if started and not started.recalls.is_empty():
		_projectiles.server_recall(player, started)
	if player.state.is_using_wing():
		_on_wing_started(player)
		return
	_ability_uses += 1
	if not player.state.current_ability(player.params).self_status.is_empty():
		_self_buffs += 1
	var weapon_id := player.state.weapon_id()
	_ability_uses_by_weapon[weapon_id] = _ability_uses_by_weapon.get(weapon_id, 0) + 1
	if _verbose:
		print("[server] peer %d uses %s" % [player.peer_id,
				player.state.current_ability(player.params).id])


## Server: a player's attack or ability connected with `count` targets this step.
func _on_player_attack_connected(attacker: Player, attack: AttackParams, count: int) -> void:
	_paladin_hit_heals(attacker, attack)
	if attacker.state.is_using_ability():
		_ability_hits += count
	elif attacker.state.attack_type == PlayerState.ATTACK_HEAVY:
		attacker.last_heavy_hit_tick = _tick
	_ramp_on_hit(attacker)
	if _target_limit_reached(attacker, attack):
		attacker.state.end_active_window(attacker.params)


## True once an attack with max_targets has connected with that many targets.
func _target_limit_reached(attacker: Player, attack: AttackParams) -> bool:
	if attack.max_targets <= 0:
		return false
	var connected := 0
	for hit: bool in attacker.attack_results.values():
		if hit:
			connected += 1
	return connected >= attack.max_targets


## Server: an enemy's swing is live this tick.
func _on_enemy_attack_stepped(enemy: Enemy) -> void:
	if enemy.swing_misses:
		return
	var damage_scale := enemy.statuses.damage_dealt_multiplier(enemy.status_defs)
	for target: Player in _players.get_children():
		if enemy.dead:  # Splinters killed it mid-swing
			return
		var result := _strike_player(enemy.enemy_id, enemy.global_position, enemy.brain.yaw,
				enemy.params.attack, enemy.attack_results, target, target.global_position,
				damage_scale)
		if result >= 0 and result != HIT_EVADED:
			_enemy_hits += 1
			_judgment(enemy, target)
		if result == HIT_DAMAGED:
			_give_hit_statuses(enemy.enemy_id, enemy.params.attack,
					enemy.statuses.take_on_hit_statuses(enemy.status_defs), target)


## Server: resolves one attack against one player, at most once per hit window
## (`results`, keyed by target id). A player in i-frames evades but can still be
## hit later in the same active window if their i-frames run out first. A
## parrying player (Riposte) facing the attacker negates it and counters. A
## blocking player facing the attacker takes stamina damage instead. Allies
## (are_allies) are ignored entirely: no damage, stagger, block cost or label.
## damage_scale: the attacker's damage modifiers; execute: its execute bonus
## (Finishing Thrust, scaled by the target's health); beam: an aimed beam's line
## (_beam_of). Returns the HIT_* result, or -1 if the attack didn't connect (or
## already did).
func _strike_player(attacker_id: int, attacker_pos: Vector3, attacker_yaw: float,
		attack: AttackParams, results: Dictionary[int, bool], target: Player,
		target_pos: Vector3, damage_scale: float = 1.0, execute := Vector2.ZERO,
		beam := PackedVector3Array()) -> int:
	if target.state.dead or results.get(target.peer_id, false):
		return -1
	# target_pos: where the hitbox tests the target (World._lag_position for a
	# player's attack; its current position for an enemy's).
	if not MeleeHitbox.touches(attacker_pos, attacker_yaw, attack, beam, target_pos,
			Player.BODY_RADIUS, Player.BODY_HEIGHT):
		return -1
	# A wall between them (MeleeWalls); allies are ignored by resolve_strike anyway.
	if (not are_allies(attacker_id, target.peer_id) and not _clear_of_walls(attacker_pos,
			_body_height_of(attacker_id), beam, target_pos, Player.BODY_HEIGHT, target.get_rid())):
		return -1
	var result := resolve_strike(attacker_id, attacker_pos, attacker_yaw, attack, results, target,
			damage_scale, execute)
	if result in [HIT_DAMAGED, HIT_BLOCKED, HIT_GUARD_BROKEN]:
		_brace_counter(attacker_id, target)
	return result


## Server: the rest of _strike_player once something touched the target (a
## hitbox, or a projectile: then attacker_pos is a point back along its path,
## so a guard or a parry must face where it came from, and knockback pushes
## along it). Same rules and results. A target that isn't guarding against it
## but stands behind a blocking ally's Shield Wall is covered (_covered_hit).
func resolve_strike(attacker_id: int, attacker_pos: Vector3, attacker_yaw: float,
		attack: AttackParams, results: Dictionary[int, bool], target: Player,
		damage_scale: float = 1.0, execute := Vector2.ZERO) -> int:
	if target.state.dead or results.get(target.peer_id, false):
		return -1
	if are_allies(attacker_id, target.peer_id):
		results[target.peer_id] = true  # counted once per attack
		_ally_hits_ignored += 1
		return -1
	if town_blocks_pvp(attacker_id, target.peer_id):
		# No PvP in towns: like an ally, nothing at all (once per attack; a
		# projectile flies on).
		results[target.peer_id] = true
		_town_pvp_refused += 1
		return -1
	if target.state.is_invulnerable(target.params):
		if results.has(target.peer_id):
			return -1
		results[target.peer_id] = false
		_send_hit(attacker_id, target.peer_id, 0.0, HIT_EVADED)
		_ashen_step(target)
		_perk_status(target, "slipstream")
		return HIT_EVADED
	results[target.peer_id] = true
	if _try_parry(attacker_id, attacker_pos, target):
		return HIT_PARRIED
	var guarded := _guards_against(target, attacker_pos)
	if not guarded:
		var holder := _shield_wall_holder(attacker_id, attacker_pos, target)
		if holder:
			return _covered_hit(attacker_id, attacker_pos, attacker_yaw, attack, damage_scale,
					execute, holder, target)
	var was_staggered := target.state.is_staggered()
	var backstab := _is_backstab(attacker_id, attacker_pos, target)
	var crit := _crit_multiplier(attacker_id, attack, was_staggered, backstab)
	var base_damage := ((attack.damage
			+ _detonate(attacker_id, attack, target.state.statuses, target.params.statuses, target))
			* damage_scale * crit
			* _backstab_scale(attacker_id, attack, backstab)
			* _marked_scale(attacker_id, attack, target.state.statuses, target.params.statuses, target)
			* _hunted_scale(attacker_id, target.state.statuses, target.params.statuses)
			* _far_sight_scale(attacker_id, target)
			* _execute_scale(execute, attack, target.health / target.max_health(), attacker_id))
	var damage := _after_armor(base_damage
			* target.state.statuses.damage_taken_multiplier(target.params.statuses)
			* target.damage_taken_multiplier() * _crowd_multiplier(target), attacker_id, target)
	var result := HIT_DAMAGED
	var unblocked := damage
	if guarded:
		var stamina_before := target.state.stamina
		var broke := target.state.take_blocked_hit(attack, target.params,
				target.block_stamina_multiplier())
		if not broke:
			_second_breath(target, stamina_before - target.state.stamina)
		damage *= attack.through_guard(target.params.block_damage_taken)
		result = HIT_GUARD_BROKEN if broke else HIT_BLOCKED
		if broke:
			_guard_breaks += 1
		else:
			_blocks += 1
	damage -= _guardian_share(target, damage, attacker_id)
	var absorbed := _absorb(target, damage)
	damage -= absorbed
	target.health = maxf(0.0, target.health - damage)
	# Before a fatal hit kills: its Ember counts toward a Rebirth.
	_ember_from_damage(attacker_id, target, damage)
	if target.health <= 0.0:
		result = HIT_DEFEATED
		_kill_player(target)
	var unshaken := false
	if result == HIT_DAMAGED:
		var stagger := _with_hook_stagger(attacker_id, target,
				_with_surge_stagger(attacker_id, attack.stagger_ticks))
		unshaken = _hyper_armor_holds(target, stagger, attack, was_staggered)
		target.state.apply_stagger(stagger, target.params)
	if result == HIT_DAMAGED or result == HIT_GUARD_BROKEN:
		_force_player(attacker_id, attacker_pos, attacker_yaw, attack, target, was_staggered)
	_hits += 1
	var shown := result
	if result == HIT_DAMAGED:
		shown = HIT_ABSORBED if damage <= 0.0 and absorbed > 0.0 else (
				HIT_UNSHAKEN if unshaken else HIT_CRITICAL if crit > 1.0 else HIT_DAMAGED)
	_send_hit(attacker_id, target.peer_id, damage, shown)
	if result == HIT_BLOCKED:
		_splinters(target, attacker_id, unblocked)
	if result == HIT_DAMAGED:
		_stoked(attacker_id, target.peer_id)
	if result != HIT_DEFEATED:
		_mantle_heal(target, base_damage, result != HIT_DAMAGED)
	if result == HIT_DAMAGED or result == HIT_DEFEATED:
		_lifesteal(attacker_id, attack, damage + absorbed)
	_heal_from_mark(attacker_id, damage + absorbed)
	return result


## Server: the Ashen Step perk: a hit that met target's i-frames (an evade,
## reported once per hit) heals it a fraction of its max health.
func _ashen_step(target: Player) -> void:
	var perk := target.perk("ashen_step")
	if perk == null or target.state.dead:
		return
	var healed := _heal_player(target, PerkDefs.evade_heal(perk.amount, target.max_health()), 0)
	_count_perk("ashen_step", healed)


## Server: the Splinters perk: target blocked a hit from attacker_id that would
## have done `unblocked` damage; the attacker (a hostile player or a living
## enemy; allies never get here) takes a fraction of it, like damage over
## time (no armor, block, crit or i-frames), through the normal death paths.
func _splinters(target: Player, attacker_id: int, unblocked: float) -> void:
	var perk := target.perk("splinters")
	if perk == null:
		return
	var damage := PerkDefs.splinter_damage(perk.amount, unblocked)
	if damage <= 0.0:
		return
	if attacker_id < 0:
		var enemy := _enemies.get_node_or_null(str(attacker_id)) as Enemy
		if enemy == null or enemy.dead:
			return
		_count_perk("splinters", damage)
		_damage_enemy(enemy, damage, 0, target.peer_id, HIT_DAMAGED)
		return
	var attacker := _player_by_id(attacker_id)
	if attacker == null or attacker == target or attacker.state.dead \
			or are_allies(attacker_id, target.peer_id):
		return
	if town_blocks_pvp(attacker_id, target.peer_id):
		_town_pvp_refused += 1
		return
	_count_perk("splinters", damage)
	attacker.health = maxf(0.0, attacker.health - damage)
	_ember_from_damage(target.peer_id, attacker, damage)
	var result := HIT_DAMAGED
	if attacker.health <= 0.0:
		result = HIT_DEFEATED
		_kill_player(attacker)
	_send_hit(target.peer_id, attacker.peer_id, damage, result)


## Server: the Hamstringer perk: a heavy attack from the weapon out that
## damaged `target` (a Player or a living Enemy) gives it the perk's status
## for its duration.
func _hamstringer(attacker: Player, target: Node3D) -> void:
	if attacker.state.attack_type != PlayerState.ATTACK_HEAVY:
		return
	var perk := attacker.perk("hamstringer")
	if perk == null:
		return
	var index := StatusDefs.current().index_of(perk.status)
	if index < 0:
		return
	if _give_status(attacker.peer_id, target, index, 1,
			roundi(perk.duration * Engine.physics_ticks_per_second)):
		_count_perk("hamstringer")


## Server: gives a player its own perk's status (Changeover, Slipstream, Banked
## Fire, Ashrunner, Rising Heat) for the perk's duration, if it has that perk
## working now. A server event; the HUD shows it like any status.
func _perk_status(player: Player, perk_id: String) -> void:
	var perk := player.perk(perk_id)
	if perk == null or player.state.dead:
		return
	if _give_status(player.peer_id, player, StatusDefs.current().index_of(perk.status), 1,
			_perk_ticks(perk.duration)):
		_count_perk(perk_id)


static func _perk_ticks(seconds: float) -> int:
	return roundi(seconds * Engine.physics_ticks_per_second)


func _on_weapon_swapped(player: Player) -> void:
	_swaps += 1
	_perk_status(player, "changeover")


## Server: the Second Breath perk: a hit blocked just after the guard went up
## gives back the stamina it cost.
func _second_breath(target: Player, cost: float) -> void:
	var perk := target.perk("second_breath")
	if perk == null or cost <= 0.0 or not _perk_clock.guard_is_fresh(target.peer_id, _tick,
			_perk_ticks(perk.duration)):
		return
	target.state.refund_stamina(cost, target.params)
	_count_perk("second_breath", cost)


## Server: the Stoked perk: another stack for a damaging hit on the target the
## player keeps hitting; a new target starts over (PerkClock.stoke; the perk's
## cooldown is how long the old one must have gone without a hit).
func _stoked(attacker_id: int, target_id: int) -> void:
	var attacker := _player_by_id(attacker_id)
	var perk := attacker.perk("stoked") if attacker else null
	if perk == null or attacker.state.dead:
		return
	var step := _perk_clock.stoke(attacker_id, target_id, _tick, _perk_ticks(perk.cooldown))
	if step == PerkClock.Stoke.IGNORE:
		return
	if step == PerkClock.Stoke.RESTART:
		attacker.state.remove_status(StatusDefs.current().index_of(perk.status))
	_perk_status(attacker, "stoked")


## Server: the Banked Fire perk: health falling below the threshold, whatever
## took it (checked once a tick).
func _banked_fire(player: Player) -> void:
	var perk := player.perk("banked_fire")
	if perk == null:
		return
	if _perk_clock.fell_below(player.peer_id, player.health / player.max_health(),
			perk.threshold) and _perk_clock.use(player.peer_id, perk.id, _tick,
			_perk_ticks(perk.cooldown)):
		_perk_status(player, "banked_fire")


## Server: the perks a Wing ability sets off: Backdraft, Rising Heat and
## Hearthlight (its owner and party members in reach).
func _wing_perks(player: Player) -> void:
	_perk_status(player, "rising_heat")
	var backdraft := player.perk("backdraft")
	if backdraft and player.state.cut_ability_cooldowns(_perk_ticks(backdraft.amount)):
		_count_perk("backdraft")
	var light := player.perk("hearthlight")
	if light == null or not _perk_clock.use(player.peer_id, light.id, _tick,
			_perk_ticks(light.cooldown)):
		return
	var healed := 0.0
	for target: Player in _players.get_children():
		if are_allies(player.peer_id, target.peer_id) and target.global_position.distance_to(
				player.global_position) <= light.distance:
			healed += _heal_player(target, light.amount * target.max_health(), player.peer_id)
	_count_perk("hearthlight", healed)


## The Far Sight perk of the attacking player on a target this far off; 1 for
## anyone else.
func _far_sight_scale(attacker_id: int, target: Node3D) -> float:
	var attacker := _player_by_id(attacker_id)
	var perk := attacker.perk("far_sight") if attacker else null
	if perk == null:
		return 1.0
	var scale := PerkDefs.far_multiplier(perk.amount, perk.distance,
			attacker.global_position.distance_to(target.global_position))
	if scale > 1.0:
		_count_perk("far_sight")
	return scale


## Server: the Quickened perk: a crit shortens the weapon's longest cooldown.
func _quickened(attacker: Player) -> void:
	var perk := attacker.perk("quickened")
	if perk and _perk_clock.use(attacker.peer_id, perk.id, _tick, _perk_ticks(perk.cooldown)) \
			and attacker.state.cut_longest_cooldown(_perk_ticks(perk.amount)):
		_count_perk("quickened")


## True if a player's own guard is up and faces attacker_pos (within its block arc).
func _guards_against(player: Player, attacker_pos: Vector3) -> bool:
	return player.state.blocking and MeleeHitbox.is_in_front(player.global_position,
			player.state.yaw, attacker_pos, player.params.block_arc)


## Shield Wall: a living ally of target (not target itself, and not an ally of
## the attacker) that is blocking with a cover status (StatusEffects.cover_box),
## facing attacker_pos within its block arc, with target inside the box
## straight behind it (MeleeHitbox.is_behind). Null if none.
func _shield_wall_holder(attacker_id: int, attacker_pos: Vector3, target: Player) -> Player:
	for holder: Player in _players.get_children():
		if holder == target or holder.state.dead or not holder.state.blocking:
			continue
		if (not are_allies(holder.peer_id, target.peer_id)
				or are_allies(attacker_id, holder.peer_id)):
			continue
		var box := holder.state.statuses.cover_box(holder.params.statuses)
		if box.x <= 0.0:
			continue
		if (_guards_against(holder, attacker_pos)
				and MeleeHitbox.is_behind(holder.global_position, holder.state.yaw,
					target.global_position, box.x, box.y)):
			return holder
	return null


## Server: Shield Wall. holder blocks a hit meant for target (an ally behind
## it) through the normal blocked-hit path: the holder's stamina (its block
## modifiers), block_damage_taken of the damage, a guard break (stagger, and
## the attack's force) if it runs out or the attack breaks blocks. The target
## takes nothing. Both are reported (the target as a 0-damage HIT_BLOCKED, so
## its client shows "Blocked"). Returns HIT_BLOCKED for the target, so a
## projectile that guards stop stops here.
func _covered_hit(attacker_id: int, attacker_pos: Vector3, attacker_yaw: float,
		attack: AttackParams, damage_scale: float, execute: Vector2, holder: Player,
		target: Player) -> int:
	_shield_wall_covers += 1
	var was_staggered := holder.state.is_staggered()
	var damage := _after_armor(attack.damage * damage_scale
			* _execute_scale(execute, attack, holder.health / holder.max_health(), attacker_id)
			* holder.state.statuses.damage_taken_multiplier(holder.params.statuses)
			* holder.damage_taken_multiplier() * _crowd_multiplier(holder)
			* holder.params.block_damage_taken, attacker_id, holder)
	var broke := holder.state.take_blocked_hit(attack, holder.params,
			holder.block_stamina_multiplier())
	var result := HIT_GUARD_BROKEN if broke else HIT_BLOCKED
	if broke:
		_guard_breaks += 1
	else:
		_blocks += 1
	holder.health = maxf(0.0, holder.health - damage)
	_ember_from_damage(attacker_id, holder, damage)
	if holder.health <= 0.0:
		result = HIT_DEFEATED
		_kill_player(holder)
	elif broke:
		_force_player(attacker_id, attacker_pos, attacker_yaw, attack, holder, was_staggered)
	_hits += 1
	if _verbose:
		print("[server] peer %d's Shield Wall covers peer %d" % [holder.peer_id, target.peer_id])
	_send_hit(attacker_id, holder.peer_id, damage, result)
	_send_hit(attacker_id, target.peer_id, 0.0, HIT_BLOCKED)
	return HIT_BLOCKED


# --- Hold the Line (Spear capstone) ---

## Server, every tick after players and enemies have moved: a player with a
## "hold_the_line" node in the tree of the weapon that's out, while blocking,
## strikes each hostile player or living enemy that enters (outside last tick,
## inside now) the reach box of the node's internal ability (`applies_to`,
## e.g. line_poke) once, then not that target again for the ability's cooldown.
## Server only: it never touches the holder's PlayerState, so nothing to
## predict. The strike goes through resolve_strike / strike_enemy (blocks,
## i-frames, parries, statuses, Ember, execute bonus as usual).
func _hold_the_line(player: Player) -> void:
	var poke: AbilityParams = null
	if player.build and not player.state.dead:
		var node := player.build.weapon_effect(player.state.weapon_id(), "hold_the_line")
		if node:
			var weapon := player.state.weapon(player.params)
			poke = weapon.ability(weapon.ability_index(node.applies_to))
	if poke == null:
		player.line_inside.clear()
		return
	var pos := player.global_position
	var yaw := player.state.yaw
	var inside: Dictionary[int, bool] = {}
	# Behind a wall (MeleeWalls) isn't inside, so coming round it is entering;
	# rays only while the guard is up, when a poke can follow.
	for target: Player in _players.get_children():
		if (target != player and not target.state.dead
				and not are_allies(player.peer_id, target.peer_id)
				and not town_blocks_pvp(player.peer_id, target.peer_id)
				and MeleeHitbox.hits(pos, yaw, poke, target.global_position,
					Player.BODY_RADIUS, Player.BODY_HEIGHT)
				and (not player.state.blocking or _clear_of_walls(pos, Player.BODY_HEIGHT,
					PackedVector3Array(), target.global_position, Player.BODY_HEIGHT,
					target.get_rid()))):
			inside[target.peer_id] = true
	for enemy: Enemy in _enemies.get_children():
		if (not enemy.dead and MeleeHitbox.hits(pos, yaw, poke, enemy.global_position,
				Enemy.BODY_RADIUS, Enemy.BODY_HEIGHT)
				and (not player.state.blocking or _clear_of_walls(pos, Player.BODY_HEIGHT,
					PackedVector3Array(), enemy.global_position, Enemy.BODY_HEIGHT,
					enemy.get_rid()))):
			inside[enemy.enemy_id] = true
	if player.state.blocking:
		var poked := false
		for id: int in inside:
			if player.line_inside.has(id) or _tick < player.line_ready_at.get(id, 0):
				continue
			player.line_ready_at[id] = _tick + poke.cooldown_ticks
			if not poked:
				_send_line_poke(player.peer_id)
				poked = true
			_line_poke(player, poke, id)
	player.line_inside = inside


## Server: tells every client a Hold the Line poke went out (once per holder
## and tick, however many it strikes; blocked, parried or evaded still pokes),
## culled like hit events (clients that see the holder or are near it). Drawing
## only: the holder's stab (Player.show_line_poke).
func _send_line_poke(holder_id: int) -> void:
	var holder := _player_by_id(holder_id)
	var at := holder.global_position if holder else Vector3.ZERO
	for peer_id in event_recipients([holder_id], at, 0.0, holder != null):
		_receive_line_poke.rpc_id(peer_id, holder_id)


## Client: a Hold the Line poke by `holder_id` (World._send_line_poke).
@rpc("authority", "call_remote", "reliable")
func _receive_line_poke(holder_id: int) -> void:
	var holder := _players.get_node_or_null(str(holder_id)) as Player
	if holder:
		holder.show_line_poke(0.0 if holder.is_local else _interpolation_delay)


## Server: one Hold the Line poke on a player (id > 0) or an enemy (id < 0).
func _line_poke(player: Player, poke: AbilityParams, target_id: int) -> void:
	_line_pokes += 1
	if _verbose:
		print("[server] peer %d holds the line: pokes %d" % [player.peer_id, target_id])
	var scale := (player.damage_multiplier(poke)
			* player.state.statuses.damage_dealt_multiplier(player.params.statuses))
	var execute := player.execute_bonus()
	if target_id > 0:
		var target := _player_by_id(target_id)
		var results: Dictionary[int, bool] = {}
		if target and resolve_strike(player.peer_id, player.global_position, player.state.yaw,
				poke, results, target, scale, execute) == HIT_DAMAGED:
			_give_hit_statuses(player.peer_id, poke, _no_on_hit_statuses(), target)
		return
	for enemy: Enemy in _enemies.get_children():
		if enemy.enemy_id == target_id and not enemy.dead:
			strike_enemy(player.peer_id, player.global_position, player.state.yaw, poke, enemy,
					scale, _no_on_hit_statuses, execute)


## No on-hit statuses (Hold the Line's pokes don't use up Bloodlust charges).
func _no_on_hit_statuses() -> Array[Vector2i]:
	return []


# --- Juggernaut: Halberd and Greataxe mechanics (server only) ---

## The execute bonuses on one hit: the attacker's tree bonus (Finishing
## Thrust, captured as `execute`) times the attack's own (Executioner's Swing,
## AttackParams.execute), each MasteryTree.execute_multiplier on the target's
## health fraction.
func _execute_scale(execute: Vector2, attack: AttackParams, health_fraction: float,
		attacker_id := 0) -> float:
	return (MasteryTree.execute_multiplier(execute, health_fraction)
			* MasteryTree.execute_multiplier(attack.execute, health_fraction)
			* _executioner_scale(attacker_id, health_fraction))


## The Executioner perk (PerkDefs.execute_multiplier) of the attacking player's
## weapon out (a projectile's thrower: the weapon out when it lands); 1 for
## anyone else.
func _executioner_scale(attacker_id: int, health_fraction: float) -> float:
	var attacker := _player_by_id(attacker_id)
	var perk := attacker.perk("executioner") if attacker else null
	if perk == null:
		return 1.0
	var scale := PerkDefs.execute_multiplier(perk.amount, perk.threshold, health_fraction)
	if scale > 1.0:
		_count_perk("executioner")
	return scale


## Counts a perk going off (SUMMARY perks), with an amount (healed, Ember, damage).
func _count_perk(id: String, amount := 0.0) -> void:
	_perk_triggers[id] = _perk_triggers.get(id, 0) + 1
	_perk_amounts[id] = _perk_amounts.get(id, 0.0) + amount
	if _verbose:
		print("[server] perk %s (%.1f)" % [id, amount])


## Crits: the [crit] multiplier if the attacking player's tree covers this
## attack and its condition holds (the Halberd's Headsman capstone,
## "crit_staggered": the target was staggered before the hit; the Dual
## Talons' Predator capstone, "crit_backstab": a backstab), or the attacker is
## Primed (Feint: its next hit crits, using the status up), or else on a roll
## of its gear's crit chance (Sear); else 1. Enemies never crit.
func _crit_multiplier(attacker_id: int, attack: AttackParams, target_staggered: bool,
		backstab := false) -> float:
	var attacker := _player_by_id(attacker_id)
	if attacker == null:
		return 1.0
	var crit := attacker.crit_multiplier(attack, target_staggered, backstab)
	if crit <= 1.0:
		var primed := attacker.state.statuses.next_hit_crit_status(attacker.params.statuses)
		if primed >= 0:
			attacker.state.remove_status(primed)
			crit = attacker.params.crit_damage_multiplier
			_primed_crits += 1
	if crit <= 1.0 and randf() < attacker.gear.bonus("crit_chance"):
		crit = attacker.params.crit_damage_multiplier
		_gear_crits += 1
	if crit > 1.0:
		_crits += 1
		_quickened(attacker)
	return crit


## Armor: the fraction of a hit's damage that gets through the target's armor
## (GearScore.mitigation), against the attacker's weapon gear score (a
## player's weapon or Wing Enhancement item, an enemy's [stats] gear_score).
## Hits only; damage over time ignores armor.
func _armor_multiplier(attacker_id: int, target: Player) -> float:
	if target.gear.armor <= 0.0:
		return 1.0
	var curve := GearScore.current()
	var attacker_gs := curve.base
	var attacker := _player_by_id(attacker_id)
	if attacker:
		attacker_gs = attacker.attack_gear_score(curve.base)
	elif attacker_id < 0:
		var enemy := _enemies.get_node_or_null(str(attacker_id)) as Enemy
		if enemy:
			attacker_gs = enemy.params.gear_score
	return 1.0 - curve.mitigation(target.gear.armor, attacker_gs)


## The damage a hit does after the target's armor, counted for the summary.
func _after_armor(damage: float, attacker_id: int, target: Player) -> float:
	var through := damage * _armor_multiplier(attacker_id, target)
	if through < damage:
		_armored_hits += 1
		_armor_stopped += damage - through
	return through


## Maelstrom ("ability_range"): the ability in use with its tree's range
## (Player.with_range_upgrade, which F3 draws too). Only the server tests hits.
func _with_range_upgrade(player: Player, attack: AttackParams) -> AttackParams:
	return Player.with_range_upgrade(player.build, player.state, attack)


## The Warden capstone ("hook_stagger"): a hit from a player whose weapon tree
## (of the weapon that's out) has it, on a target carrying the node's mark
## status (applies_to: Hooked, from Hooking Pull) applied by that same player,
## staggers for at least the node's amount (seconds) and uses the mark up.
## Returns the stagger ticks to apply. target: a Player or an Enemy.
func _with_hook_stagger(attacker_id: int, target: Node3D, stagger_ticks: int) -> int:
	var attacker := _player_by_id(attacker_id)
	if attacker == null or attacker.build == null or attacker.state.is_using_wing():
		return stagger_ticks
	var node := attacker.build.weapon_effect(attacker.state.weapon_id(), "hook_stagger")
	if node == null:
		return stagger_ticks
	var index := attacker.params.statuses.index_of(node.applies_to)
	var player := target as Player
	var statuses: StatusEffects = player.state.statuses if player else (target as Enemy).statuses
	if index < 0 or statuses.source_of(index) != attacker_id:
		return stagger_ticks
	if player:
		player.state.remove_status(index)
	else:
		statuses.remove(index)
	_hook_staggers += 1
	if _verbose:
		print("[server] peer %d's hook staggers %s" % [attacker_id, target.name])
	return maxi(stagger_ticks, roundi(node.amount * Engine.physics_ticks_per_second))


## Brace: a melee hit (a hitbox, not a projectile) landed on a player. If the
## target's statuses stagger chargers (Braced: charge_stagger) and this hit
## counts as a charge (the attacking player was dashing, or it landed within
## the status's charge_window), the attacker is staggered: a player through
## apply_stagger (immunities apply; a server event), an enemy's brain.
func _brace_counter(attacker_id: int, target: Player) -> void:
	var attacker := _player_by_id(attacker_id)
	var dashing := attacker != null and attacker.state.is_dashing(attacker.params)
	var ticks := target.state.statuses.charge_stagger_ticks(target.params.statuses, dashing)
	if ticks <= 0:
		return
	if attacker:
		if attacker.state.dead or attacker.state.statuses.stagger_immune(attacker.params.statuses):
			return
		# Brace is the counter to charges: it staggers through hyper armor
		# (Charging Chop).
		attacker.state.apply_stagger(ticks, attacker.params, true)
	else:
		var enemy := _enemies.get_node_or_null(str(attacker_id)) as Enemy
		if enemy == null or enemy.dead or enemy.statuses.stagger_immune(enemy.status_defs):
			return
		if not enemy.stagger(ticks):
			return
	_brace_staggers += 1
	if _verbose:
		print("[server] peer %d's Brace staggers %d" % [target.peer_id, attacker_id])


## Iron Hide: the multiplier on damage a player takes from its crowd statuses
## (StatusEffects.crowd_damage_taken_multiplier), counting living enemies and
## hostile players within the largest crowd_radius. 1 without one.
func _crowd_multiplier(player: Player) -> float:
	var defs := player.params.statuses
	var radius := player.state.statuses.crowd_radius(defs)
	if radius <= 0.0:
		return 1.0
	var pos := player.global_position
	var nearby := 0
	for enemy: Enemy in _enemies.get_children():
		if not enemy.dead and enemy.global_position.distance_to(pos) <= radius:
			nearby += 1
	for other: Player in _players.get_children():
		if (other != player and not other.state.dead and not are_allies(player.peer_id, other.peer_id)
				and other.global_position.distance_to(pos) <= radius):
			nearby += 1
	return player.state.statuses.crowd_damage_taken_multiplier(defs, nearby)


## The Greataxe's Bloodied capstone ("ramp_on_hit"): each step a player's
## melee attack or ability connects (with the weapon whose tree has it out)
## gives it a stack of the node's status (applies_to: Bloodied, more damage
## per stack, refreshed by every hit, so it falls off soon after the hits stop).
func _ramp_on_hit(attacker: Player) -> void:
	if attacker.build == null or attacker.state.is_using_wing():
		return
	var node := attacker.build.weapon_effect(attacker.state.weapon_id(), "ramp_on_hit")
	if node and _give_status(attacker.peer_id, attacker,
			attacker.params.statuses.index_of(node.applies_to), 1, -1):
		_ramp_stacks += 1


# --- Assassin: Dual Talons mechanics (server only) ---

## A backstab: a player's hit (attacker_id > 0) from within [backstab]
## rear_arc behind the target's facing (attacker_pos: for a projectile, a
## point back along its path), or on an enemy whose threat target isn't the
## attacker (idle, or fighting someone else) when unaware_enemies is on
## (EnemyBrain.is_unaware_of; never for an always_aware enemy, the dummy).
## target: a Player or an Enemy.
func _is_backstab(attacker_id: int, attacker_pos: Vector3, target: Node3D) -> bool:
	var attacker := _player_by_id(attacker_id) if attacker_id > 0 else null
	if attacker == null:
		return false
	var p := attacker.params
	var player := target as Player
	var yaw: float = player.state.yaw if player else (target as Enemy).brain.yaw
	var behind := MeleeHitbox.is_in_front(target.global_position, yaw + PI, attacker_pos,
			p.backstab_rear_arc)
	if not behind and player == null and p.backstab_unaware_enemies:
		var enemy := target as Enemy
		behind = enemy.brain.is_unaware_of(attacker_id, enemy.params)
	if behind:
		_backstabs += 1
	return behind


## The attacker's backstab damage multiplier for this attack (Backstab
## passives, Player.backstab_multiplier) when `backstab`, else 1.
func _backstab_scale(attacker_id: int, attack: AttackParams, backstab: bool) -> float:
	if not backstab:
		return 1.0
	var attacker := _player_by_id(attacker_id)
	return attacker.backstab_multiplier(attack) if attacker else 1.0


## Feint ("read_status"): a player's attack that a player blocked or evaded,
## or that landed on an enemy mid-swing, gives the attacker its read_status
## (Primed: the next hit crits). Once per step.
func _feint_read(attacker: Player, attack: AttackParams) -> void:
	if attack.read_status.is_empty():
		return
	if _give_status(attacker.peer_id, attacker,
			attacker.params.statuses.index_of(attack.read_status), 1, -1):
		_feint_reads += 1
		if _verbose:
			print("[server] peer %d reads its target: %s" % [attacker.peer_id, attack.read_status])


# --- Assassin: Throwing Knives mechanics (server only) ---

## Marked Blade / Sapping Pulse: a hit from the player who marked the target (a
## mark status, StatusEffects.mark_from) deals 1 + marked_bonus as much and uses
## the mark up. Which hits use it is the mark's mark_attacks: "melee" (not a
## thrown or recalled knife: Marked) or "light_heavy" (a light or heavy attack,
## projectiles included: Sapped). A mark with mark_heal leaves that fraction of
## the hit's damage to heal the marker (_mark_heal_due, _heal_from_mark).
## target_player: the target if it's a player (removing a status is then a
## server event), null for an enemy. Else 1.
func _marked_scale(attacker_id: int, attack: AttackParams, statuses: StatusEffects,
		defs: StatusDefs, target_player: Player) -> float:
	_mark_heal_due = 0.0
	if attacker_id <= 0:
		return 1.0
	var index := statuses.mark_from(defs, attacker_id)
	if index < 0:
		return 1.0
	var def := defs.get_def(index)
	if def.mark_attacks == "light_heavy":
		if attack is AbilityParams:
			return 1.0
	elif not attack.projectile.is_empty() or not attack.recalls.is_empty():
		return 1.0  # knives (Recall's included) don't use the mark
	if target_player:
		target_player.state.remove_status(index)
	else:
		statuses.remove(index)
	_marked_hits += 1
	_mark_heal_due = def.mark_heal
	return 1.0 + def.marked_bonus


## After a hit that used a healing mark (Sapped): heals the marker that
## fraction of the damage dealt.
func _heal_from_mark(attacker_id: int, damage: float) -> void:
	var fraction := _mark_heal_due
	_mark_heal_due = 0.0
	var attacker := _player_by_id(attacker_id)
	if fraction > 0.0 and damage > 0.0 and attacker:
		_heal_player(attacker, damage * fraction, attacker_id)
		_mark_heals += 1


## Venom capstone ("heal_cut"): healing on a target carrying a status
## (applies_to: Poison) applied by a player with the node in the tree of one of
## its equipped weapons is cut by its amount (the biggest cut counts). 1 = no cut.
func _heal_cut(target: Player) -> float:
	var cut := 0.0
	for source: Player in _players.get_children():
		if source.build == null or source == target:
			continue
		for weapon_id in source.build.weapons:
			var node := source.build.weapon_effect(weapon_id, "heal_cut")
			if node == null:
				continue
			var index := source.params.statuses.index_of(node.applies_to)
			if index >= 0 and target.state.statuses.source_of(index) == source.peer_id:
				cut = maxf(cut, node.amount)
	if cut > 0.0:
		_heal_cuts += 1
	return maxf(0.0, 1.0 - cut)


## Flurry capstone ("knife_flurry"), on every projectile release: a light or
## heavy throw (not an ability) with the weapon whose tree has it is counted
## (Player.throw_counter, once per attack); every amount-th also sends out the
## ability applies_to (Fan of Knives) from where the player stands, for free.
func _knife_flurry(player: Player) -> void:
	if player.build == null or player.state.is_using_ability():
		return
	var node := player.build.weapon_effect(player.state.weapon_id(), "knife_flurry")
	if node == null or not player.throw_counter.register(player.state.attack_serial, roundi(node.amount)):
		return
	var weapon := player.state.weapon(player.params)
	var fan := weapon.ability(weapon.ability_index(node.applies_to))
	if fan:
		_flurry_fans += 1
		_projectiles.server_fire_attack(player, fan)


# --- Ranger: Longbow, Crossbow and Firebolts mechanics (server only) ---

## Hunter's Mark: the target's damage_taken_from_source statuses applied by
## this attacker (StatusEffects.damage_taken_from). 1 without one.
func _hunted_scale(attacker_id: int, statuses: StatusEffects, defs: StatusDefs) -> float:
	if attacker_id <= 0:
		return 1.0
	var scale := statuses.damage_taken_from(defs, attacker_id)
	if scale != 1.0:
		_hunted_hits += 1
	return scale


## Ignite ("detonates_status"): uses up every stack of that status on the
## target and returns detonate_damage per stack (added to the hit's base
## damage). The Flashfire capstone ("ignite_ember", the weapon tree that's
## out) gives the attacker amount Ember per stack. target_player: the target if
## it's a player (removing is a server event), null for an enemy.
func _detonate(attacker_id: int, attack: AttackParams, statuses: StatusEffects,
		defs: StatusDefs, target_player: Player) -> float:
	if attack.detonates_status.is_empty():
		return 0.0
	var index := defs.index_of(attack.detonates_status)
	var stacks := statuses.stacks_of(index) if index >= 0 else 0
	if stacks <= 0:
		return 0.0
	if target_player:
		target_player.state.remove_status(index)
	else:
		statuses.remove(index)
	_ignites += 1
	_ignited_stacks += stacks
	var attacker := _player_by_id(attacker_id)
	if attacker and attacker.build:
		var refund := attacker.build.weapon_effect(attacker.state.weapon_id(), "ignite_ember")
		if refund:
			_give_ember(attacker, refund.amount * stacks, true)
	return attack.detonate_damage * stacks


## The most stacks source_id's application of `def` may reach: the Kindling
## capstone ("status_cap" with applies_to = the status, in the tree of one of
## the source's equipped weapons) multiplies max_stacks by its amount. 0 = the
## status's own.
func _stack_cap(source_id: int, def: StatusDef) -> int:
	var source := _player_by_id(source_id) if source_id > 0 else null
	if source == null or source.build == null:
		return 0
	for weapon_id in source.build.weapons:
		var node := source.build.weapon_effect(weapon_id, "status_cap")
		if node and node.applies_to == def.id:
			return roundi(def.max_stacks * node.amount)
	return 0


## Server, as a player's projectiles are thrown (ProjectileSystem.server_fire_attack):
## [damage factor, pierce at least] from the weapon tree that's out. Marksman
## ("heavy_pierce"): heavy shots pierce amount targets. Siege
## ("loaded_chamber"): a light or heavy shot released at least `threshold`
## seconds after this player's previous one deals 1 + amount as much (a
## reloaded crossbow). Abilities and server-side throws get [1, 0].
func release_mods(player: Player, attack: AttackParams) -> Vector2:
	var kind := player.attack_kind(attack)
	if player.build == null or kind == "ability" or player.state.is_using_ability():
		return Vector2(1.0, 0.0)
	var weapon_id := player.state.weapon_id()
	var result := Vector2(1.0, 0.0)
	var pierce := player.build.weapon_effect(weapon_id, "heavy_pierce")
	if pierce and kind == "heavy":
		result.y = pierce.amount
		_piercing_heavies += 1
	var chamber := player.build.weapon_effect(weapon_id, "loaded_chamber")
	var now := server_tick()
	if chamber and (player.last_release_tick < 0 or now - player.last_release_tick
			>= chamber.threshold * Engine.physics_ticks_per_second):
		result.x = 1.0 + chamber.amount
		_loaded_shots += 1
	player.last_release_tick = now
	return result


## The Ranger Wings' Parting Shot capstone ("roll_empower"): every roll gives the
## player the node's status (Parting Shot: more damage on the next hit).
func _parting_shot(player: Player) -> void:
	if player.build == null:
		return
	var node := player.build.wing_effect("roll_empower")
	if node and _give_status(player.peer_id, player,
			player.params.statuses.index_of(node.status), 1, -1):
		_parting_shots += 1


# --- Mage: heals, shields, channels (server only) ---

## Mending Beam / Ward ("ally_heal", "ally_shield"): an ally of the attacker (not
## itself) that the hitbox touches is healed or shielded once per hit window
## instead of struck. Returns true if `target` is such an ally (handled or not).
func _ally_support(attacker: Player, attack: AttackParams, target: Player,
		beam: PackedVector3Array, target_pos: Vector3) -> bool:
	if not _supports_allies(attack):
		return false
	if not are_allies(attacker.peer_id, target.peer_id):
		return false
	if (attacker.attack_results.has(target.peer_id)
			or not MeleeHitbox.touches(attacker.global_position, attacker.state.yaw, attack, beam,
				target_pos, Player.BODY_RADIUS, Player.BODY_HEIGHT)
			or not _clear_of_walls(attacker.global_position, Player.BODY_HEIGHT, beam,
				target_pos, Player.BODY_HEIGHT, target.get_rid())):
		return true
	if target.state.dead:
		# Kindle Life: its last hit window raises a fallen ally it touches.
		if attack.revives and attack.window_at(attacker.state.attack_tick) == attack.windows - 1:
			attacker.attack_results[target.peer_id] = true
			_kindle_life(target)
		return true
	attacker.attack_results[target.peer_id] = true
	_support_one(attacker, attack, target)
	_ally_supports += 1
	return true


## Whether an attack does anything for allies (_ally_support handles it).
func _supports_allies(attack: AttackParams) -> bool:
	return (attack.ally_heal > 0.0 or attack.ally_shield > 0.0 or not attack.ally_status.is_empty()
			or attack.cleanses or attack.grants_rebirth or attack.revives)


## What an ally-support attack does for one ally (or the user itself): heal,
## Ward, its ally_status, a cleanse (with the Purifier passive "cleanse_rebirth",
## also seconds off the Rebirth cooldown), an extra Rebirth (Phoenix Blessing).
func _support_one(attacker: Player, attack: AttackParams, target: Player) -> void:
	if attack.ally_heal > 0.0 and target != attacker:
		_heal_player(target, attack.ally_heal * attacker.damage_multiplier(attack), attacker.peer_id)
	if attack.ally_shield > 0.0:
		_shield_player(target, attack.ally_shield, attacker.peer_id)
	if not attack.ally_status.is_empty() and target != attacker:  # a link to someone else
		_give_status(attacker.peer_id, target, target.params.statuses.index_of(attack.ally_status), 1, -1)
	if attack.cleanses:
		_cleanses += target.state.cleanse(target.params)
		var node := attacker.build.wing_effect("cleanse_rebirth") if attacker.build else null
		if node:
			target.state.reduce_rebirth_cooldown(roundi(node.amount * Engine.physics_ticks_per_second))
	if attack.grants_rebirth:
		target.state.grant_rebirth_charge()
		target.blessing_until_tick = _tick + attack.blessing_ticks
		_blessings += 1
		var refill := attacker.build.wing_effect("blessing_ember") if attacker.build else null
		if refill and target.state.ember < refill.amount:
			target.state.gain_ember(target.params, refill.amount - target.state.ember, false)


## Ward: gives `target` the absorb status (absorbs) and an absorb pool of at
## least `amount` (Player.absorb), from `source_id`.
func _shield_player(target: Player, amount: float, source_id: int) -> void:
	var index := target.params.statuses.index_of("ward")
	if amount <= 0.0 or target.state.dead or index < 0:
		return
	if _give_status(source_id, target, index, 1, -1):
		target.absorb = maxf(target.absorb, amount)
		_shields += 1


## How much of `damage` the target's Ward absorbs (taking it from the pool and
## removing the status once it's empty). A pool without the status is gone.
func _absorb(target: Player, damage: float) -> float:
	var index := target.state.statuses.absorb_status(target.params.statuses)
	if index < 0:
		target.absorb = 0.0
		return 0.0
	var taken := minf(damage, target.absorb)
	target.absorb -= taken
	_absorbed += taken
	if target.absorb <= 0.0:
		target.state.remove_status(index)
	return taken


## Siphon ("lifesteal"): heals the attacking player a fraction of the damage it
## dealt; with the Siphon capstone ("siphon_share", the weapon tree that's out)
## its allies within the node's threshold (m) get the same.
func _lifesteal(attacker_id: int, attack: AttackParams, damage: float) -> void:
	if attack.lifesteal <= 0.0 or damage <= 0.0:
		return
	var attacker := _player_by_id(attacker_id)
	if attacker == null:
		return
	var amount := damage * attack.lifesteal
	_heal_player(attacker, amount, attacker_id)
	var share := attacker.build.weapon_effect(attacker.state.weapon_id(), "siphon_share") if attacker.build else null
	if share == null:
		return
	for ally: Player in _players.get_children():
		if (ally != attacker and are_allies(attacker_id, ally.peer_id)
				and ally.global_position.distance_to(attacker.global_position) <= share.threshold):
			_heal_player(ally, amount, attacker_id)


## Lifeweaver capstone ("overheal_shield", in the healer's weapon tree that's
## out): healing past max health becomes a Ward of that much x amount.
func _overheal_shield(healer: Player, target: Player, excess: float) -> void:
	if healer == null or healer.build == null or excess <= 0.0:
		return
	var node := healer.build.weapon_effect(healer.state.weapon_id(), "overheal_shield")
	if node:
		_shield_player(target, excess * node.amount, healer.peer_id)


## Server, as any ability starts: the Focus capstone ("focus_refund": an ability
## started within threshold s of landing a heavy refunds its Ember cost) and the
## Ascendant capstone ("aura_refund": the Wing ability applies_to cuts your
## weapon ability cooldowns by amount).
func _mage_ability_started(player: Player, started: AbilityParams) -> void:
	if player.build == null:
		return
	if started.ember_cost > 0.0 and not player.state.is_using_wing():
		var focus := player.build.weapon_effect(player.state.weapon_id(), "focus_refund")
		if (focus and player.last_heavy_hit_tick >= 0
				and _tick - player.last_heavy_hit_tick <= focus.threshold * Engine.physics_ticks_per_second):
			player.state.gain_ember(player.params, player.state.ember_cost_of(started), false)
			_focus_refunds += 1
	var aura := player.build.wing_effect("aura_refund")
	if aura and player.state.is_using_wing() and started.id == aura.applies_to:
		player.state.reduce_ability_cooldowns(aura.amount)
		_aura_refunds += 1


# --- Paladin: healing hits, deflection, sharing, blessings (server only) ---

## Each step a player's attack connects: Consecrating Strikes (a hit_heal
## status heals it and allies within its radius), Uplifting Blow
## (heals_lowest_ally: the lowest-health ally within heal_radius, the user
## included) and the Devotion capstone ("hit_pulse_heal": every count-th attack
## that connects heals the user and allies within threshold m by amount).
func _paladin_hit_heals(attacker: Player, attack: AttackParams) -> void:
	var defs := attacker.params.statuses
	var consecrate := attacker.state.statuses.hit_heal(defs)
	if consecrate.x > 0.0:
		_heal_around(attacker, consecrate.x, consecrate.y)
	if attack.heals_lowest_ally > 0.0:
		var lowest: Player = null
		for ally: Player in _players.get_children():
			if (ally.state.dead or not are_allies(attacker.peer_id, ally.peer_id)
					or ally.global_position.distance_to(attacker.global_position) > attack.heal_radius):
				continue
			if lowest == null or ally.health / ally.max_health() < lowest.health / lowest.max_health():
				lowest = ally
		if lowest:
			_heal_player(lowest, attack.heals_lowest_ally * attacker.damage_multiplier(attack),
					attacker.peer_id)
	var pulse := attacker.build.weapon_effect(attacker.state.weapon_id(), "hit_pulse_heal") if attacker.build else null
	if pulse and attacker.hit_counter.register(attacker.state.attack_serial, pulse.count):
		_heal_around(attacker, pulse.amount, pulse.threshold)
		_heal_pulses += 1


## Heals `healer` and its living allies within `radius` m by `amount`.
func _heal_around(healer: Player, amount: float, radius: float) -> void:
	for ally: Player in _players.get_children():
		if (not ally.state.dead and are_allies(healer.peer_id, ally.peer_id)
				and ally.global_position.distance_to(healer.global_position) <= radius):
			_heal_player(ally, amount, healer.peer_id)


## The Discipline capstone ("parry_heal", the weapon that's out): a successful
## parry heals the parrier and its nearest living ally (within 15 m) by amount.
func _parry_heal(parrier: Player) -> void:
	var node := parrier.build.weapon_effect(parrier.state.weapon_id(), "parry_heal") if parrier.build else null
	if node == null:
		return
	_heal_player(parrier, node.amount, parrier.peer_id)
	var nearest: Player = null
	for ally: Player in _players.get_children():
		if ally == parrier or ally.state.dead or not are_allies(parrier.peer_id, ally.peer_id):
			continue
		var d := ally.global_position.distance_to(parrier.global_position)
		if d <= 15.0 and (nearest == null or d < nearest.global_position.distance_to(parrier.global_position)):
			nearest = ally
	if nearest:
		_heal_player(nearest, node.amount, parrier.peer_id)


## Spinning Staves / Staff Spin ("deflects"): true if `target` is in such an
## ability (windup through its last hit window) and the projectile isn't an
## ally's. Reported as a 0-damage block.
func deflects(target: Player, owner_id: int) -> bool:
	var ability := target.state.current_ability(target.params)
	if (ability == null or not ability.deflects or are_allies(owner_id, target.peer_id)
			or target.state.attack_tick >= ability.recovery_start_tick()):
		return false
	_deflections += 1
	_send_hit(owner_id, target.peer_id, 0.0, HIT_BLOCKED)
	return true


## The Paladin Wings' Aegis capstone ("wall_reflect", on the wall owner's Wing
## tree, applies_to = the wall's zone kind): a projectile stopped by that wall
## flies back the way it came, now its owner's.
func reflect_projectile(wall: Zone, proj: Projectile, at: Vector3) -> void:
	var owner := _player_by_id(wall.owner_id)
	var node := owner.build.wing_effect("wall_reflect") if owner and owner.build else null
	if node == null or node.applies_to != wall.params.id or proj.attack == null:
		return
	var back := -Vector2(proj.velocity.x, proj.velocity.z)
	if back.is_zero_approx():
		return
	_reflections += 1
	_projectiles.server_fire_from(owner, proj.attack, at - Vector3(proj.velocity.normalized().x,
			0.0, proj.velocity.normalized().z) * 0.6, PlayerState.yaw_for_direction(back),
			proj.damage_scale)


## Guardian Wing ("damage_share" on the target, applied by a living player):
## that fraction of a hit's damage goes to the guardian instead. Returns the
## amount taken off the target.
func _guardian_share(target: Player, damage: float, attacker_id: int) -> float:
	var share := target.state.statuses.damage_share(target.params.statuses)
	if share[0] < 0 or damage <= 0.0:
		return 0.0
	var guardian := _player_by_id(target.state.statuses.source_of(share[0]))
	if guardian == null or guardian == target or guardian.state.dead:
		return 0.0
	var taken: float = damage * share[1]
	guardian.health = maxf(0.0, guardian.health - taken)
	_shared_damage += taken
	if guardian.health <= 0.0:
		_kill_player(guardian)
		_send_hit(attacker_id, guardian.peer_id, taken, HIT_DEFEATED)
	else:
		_send_hit(attacker_id, guardian.peer_id, taken, HIT_STATUS_DAMAGE)
	return taken


## Kindle Life: raises a fallen ally where it lies, like a Rebirth, whatever its
## Ember or Rebirth cooldown (it doesn't start the cooldown either).
func _kindle_life(target: Player) -> void:
	target.respawn_at_tick = -1
	_rebirth(target)
	_kindled += 1


## Ember a dying player is let off its Rebirth by its own Ember Ward perk
## (server only: the threshold the client predicts with is unchanged; only the
## server decides a Rebirth). Counted when it made the difference.
func _ember_ward(dying: Player) -> float:
	var perk := dying.perk("ember_ward")
	if perk == null:
		return 0.0
	if not dying.state.can_rebirth(dying.params, _rebirth_discount(dying)) \
			and dying.state.can_rebirth(dying.params, _rebirth_discount(dying) + perk.amount):
		_count_perk("ember_ward")  # the perk made the difference
	return perk.amount


## Ember a dying player is let off its Rebirth (the Paladin Wings' Purifier
## passive "rebirth_discount": amount, from a living ally within threshold m
## who has it). The largest counts.
func _rebirth_discount(dying: Player) -> float:
	var best := 0.0
	for ally: Player in _players.get_children():
		if ally == dying or ally.state.dead or ally.build == null or not are_allies(ally.peer_id, dying.peer_id):
			continue
		var node := ally.build.wing_effect("rebirth_discount")
		if node and ally.global_position.distance_to(dying.global_position) <= node.threshold:
			best = maxf(best, node.amount)
	return best


## The Longstaff's Sanctuary capstone ("zone_ally_status", applies_to = a zone
## kind): allies in the owner's zone of that kind get the node's status.
func _sanctuary(zone: Zone, ally: Player) -> void:
	var owner := _player_by_id(zone.owner_id)
	if owner == null or owner.build == null:
		return
	for weapon_id in owner.build.weapons:
		var node := owner.build.weapon_effect(weapon_id, "zone_ally_status")
		if node and node.applies_to == zone.params.id:
			_give_status(zone.owner_id, ally, ally.params.statuses.index_of(node.status), 1, -1)
			return


## The Longstaff's Judgment capstone ("judgment_mark", applies_to = a zone
## kind): an enemy whose swing reaches a player standing in such a zone of a
## player with the node gets the node's status from that player.
func _judgment(enemy: Enemy, target: Player) -> void:
	for kind in _judgment_kinds():
		for zone in zones.zones_at(target.global_position, kind):
			var owner := _player_by_id(zone.owner_id)
			if owner == null or not are_allies(owner.peer_id, target.peer_id):
				continue
			for weapon_id in owner.build.weapons:
				var node := owner.build.weapon_effect(weapon_id, "judgment_mark")
				if node and node.applies_to == kind and _give_status(owner.peer_id, enemy,
						enemy.status_defs.index_of(node.status), 1, -1):
					_judgments += 1
					return


## Zone kinds some player's Judgment capstone watches.
func _judgment_kinds() -> PackedStringArray:
	var kinds := PackedStringArray()
	for player: Player in _players.get_children():
		if player.build == null:
			continue
		for weapon_id in player.build.weapons:
			var node := player.build.weapon_effect(weapon_id, "judgment_mark")
			if node and not node.applies_to in kinds:
				kinds.append(node.applies_to)
	return kinds


# --- Zones and summons (server; ZoneSystem places and ticks them) ---

## Where each living player stands, as enemies see it (peer id -> position):
## a player with a live decoy (Ember Double) is seen at the decoy instead.
func _enemy_targets() -> Dictionary:
	var targets := {}
	for player: Player in _players.get_children():
		if player.state.dead:
			continue
		var decoy := zones.decoy_for(player.peer_id)
		targets[player.peer_id] = decoy.position if decoy else player.global_position
	return targets


## A zone's pulse (or a trap firing) reaches `target` (a Player or an Enemy):
## its damage (like damage over time: no block, crit or armor; × damage taken),
## healing (_heal_player), and status (_give_status, which refuses debuffs on
## allies), all from the zone's owner.
func zone_effect(zone: Zone, target: Node3D) -> void:
	var p := zone.params
	var player := target as Player
	var enemy := target as Enemy
	if p.affects == ZoneParams.AFFECTS_BOTH and player and are_allies(zone.owner_id, player.peer_id):
		# Sanctified Ground: allies are healed (and, with the Sanctuary capstone,
		# protected), never hurt.
		if p.heal > 0.0:
			_heal_player(player, p.heal, zone.owner_id)
		_sanctuary(zone, player)
		return
	if player and p.affects != ZoneParams.AFFECTS_ALLY and town_blocks_pvp(zone.owner_id, player.peer_id):
		_town_pvp_refused += 1
		return
	if p.damage > 0.0:
		if player:
			var damage := (p.damage * player.state.statuses.damage_taken_multiplier(player.params.statuses)
					* player.damage_taken_multiplier() * _crowd_multiplier(player))
			player.health = maxf(0.0, player.health - damage)
			_ember_from_damage(zone.owner_id, player, damage)
			var result := HIT_STATUS_DAMAGE
			if player.health <= 0.0:
				result = HIT_DEFEATED
				_kill_player(player)
			_send_hit(zone.owner_id, player.peer_id, damage, result)
		elif enemy:
			var damage := p.damage * enemy.statuses.damage_taken_multiplier(enemy.status_defs)
			_ember_from_damage(zone.owner_id, null, damage)
			if _damage_enemy(enemy, damage, 0, zone.owner_id, HIT_STATUS_DAMAGE):
				return
	if p.heal > 0.0 and player and p.affects != ZoneParams.AFFECTS_BOTH:
		_heal_player(player, p.heal, zone.owner_id)
	if not p.applies_status.is_empty() and not (player and player.state.dead):
		_give_status(zone.owner_id, target, StatusDefs.current().index_of(p.applies_status),
				p.status_stacks, p.status_duration_ticks)
	# The Mage Wings' Binder capstone ("bind_silence"): its zone (applies_to)
	# also gives the node's status (silence) to hostiles.
	var owner := _player_by_id(zone.owner_id)
	var bind := owner.build.wing_effect("bind_silence") if owner and owner.build else null
	if (bind and bind.applies_to == p.id and p.affects == ZoneParams.AFFECTS_HOSTILE
			and not (player and player.state.dead)):
		_give_status(zone.owner_id, target, StatusDefs.current().index_of(bind.status), 1, -1)


## A heal zone's pulse that didn't reach its owner heals the owner its
## owner_heal (Renewal Pulse: a heal ability heals its caster too). Server.
func zone_owner_heal(zone: Zone) -> void:
	var owner := _player_by_id(zone.owner_id)
	if owner:
		_heal_player(owner, zone.params.owner_heal, zone.owner_id)


## Conflagration capstone ("zone_grow", applies_to = a status): the owner's
## pulse zones that apply that status (burning ground) grow by amount x their
## size each pulse, up to threshold x. 0 = no growth.
func zone_growth(zone: Zone) -> Vector2:
	var owner := _player_by_id(zone.owner_id)
	if owner == null or owner.build == null:
		return Vector2.ZERO
	for weapon_id in owner.build.weapons:
		var node := owner.build.weapon_effect(weapon_id, "zone_grow")
		if node and node.applies_to == zone.params.applies_status:
			return Vector2(node.amount, node.threshold)
	return Vector2.ZERO


## Extra re-arms for a trap `owner_id` places (the Crossbow's Trapper capstone,
## "trap_rearm" in the tree of one of its equipped weapons). 0 for other zones.
func trap_rearms(owner_id: int, p: ZoneParams) -> int:
	var owner := _player_by_id(owner_id)
	if owner == null or owner.build == null or p.trigger != ZoneParams.TRIGGER_TRAP:
		return 0
	for weapon_id in owner.build.weapons:
		var node := owner.build.weapon_effect(weapon_id, "trap_rearm")
		if node:
			return roundi(node.amount)
	return 0


## A decoy ended. The Assassin Wings' Mirror Image capstone ("decoy_burst"):
## it bursts, dealing the node's amount to every hostile within its threshold
## (m) and giving them its status.
func on_decoy_ended(zone: Zone) -> void:
	sync_decoy_flag(zone.owner_id)
	var owner := _player_by_id(zone.owner_id)
	var node := owner.build.wing_effect("decoy_burst") if owner and owner.build else null
	if node == null:
		return
	_decoy_bursts += 1
	var status := StatusDefs.current().index_of(node.status)
	for enemy: Enemy in _enemies.get_children():
		if enemy.dead or enemy.global_position.distance_to(zone.position) > node.threshold:
			continue
		if not _damage_enemy(enemy, node.amount * enemy.statuses.damage_taken_multiplier(
				enemy.status_defs), 0, owner.peer_id, HIT_DAMAGED) and status >= 0:
			_give_status(owner.peer_id, enemy, status, 1, -1)
	for player: Player in _players.get_children():
		if (player.state.dead or are_allies(owner.peer_id, player.peer_id)
				or town_blocks_pvp(owner.peer_id, player.peer_id)
				or player.global_position.distance_to(zone.position) > node.threshold):
			continue
		player.health = maxf(0.0, player.health - node.amount)
		if player.health <= 0.0:
			_kill_player(player)
			_send_hit(owner.peer_id, player.peer_id, node.amount, HIT_DEFEATED)
			continue
		_send_hit(owner.peer_id, player.peer_id, node.amount, HIT_DAMAGED)
		if status >= 0:
			_give_status(owner.peer_id, player, status, 1, -1)


## Fire Trail: a roll while the player has a status with roll_zone uses up one
## stack and places that zone: a strip kind (ZoneParams.strip) along the roll
## once it ends (ZoneSystem.server_roll_started / server_roll_ended), any other
## where the roll starts.
func _roll_zone(player: Player) -> void:
	var defs := player.params.statuses
	for e in player.state.statuses.entries:
		var def := defs.get_def(e.status)
		if def and not def.roll_zone.is_empty():
			var kind := ZoneParams.get_kind(def.roll_zone)
			if kind and kind.strip:
				zones.server_roll_started(player, def.roll_zone)
			else:
				zones.server_spawn(def.roll_zone, player.peer_id, player.global_position, player.state.yaw)
			player.state.use_status_stack(e.status)
			return


## Shadow Swap ("swap_places"): the player trades places with its newest decoy.
## It can only start while one is out (needs_decoy, PlayerState.decoy_active);
## a decoy that ended the same tick leaves nothing to swap with. Teleports are
## server events (PlayerState.note_teleport).
func _shadow_swap(player: Player) -> void:
	var from := player.global_position
	var decoy := zones.decoy_for(player.peer_id)
	if decoy:
		_teleport(player, decoy.position)
		zones.server_move(decoy, from)
		_shadow_swaps += 1


## Server: a decoy of `owner_id` was placed or ended: tells its sim whether one
## is out now (PlayerState.set_decoy_active, a server event), so a predicted
## Shadow Swap press can tell.
func sync_decoy_flag(owner_id: int) -> void:
	var owner := _player_by_id(owner_id)
	if owner:
		owner.state.set_decoy_active(zones.decoy_for(owner_id) != null)


func _teleport(player: Player, to: Vector3) -> void:
	player.global_position = to
	player.velocity = Vector3.ZERO
	player.state.note_teleport()


## Server: moves `player` to `to` at once (a server event, so its prediction
## takes it without a correction): RecallSystem's arrival in town.
func teleport_player(player: Player, to: Vector3) -> void:
	_teleport(player, to)


# --- Juggernaut: War Hammer capstones, Wing tree effects (server only) ---

## Server, every live tick of a player's attack: the War Hammer capstones of
## the weapon that's out. Earthshaker ("heavy_shockwave"): each heavy is
## counted once (HeavyCounter); every amount-th starts the internal ability
## applies_to's ring (ShockRing, its ring_* keys) around where the player
## stands (_spawn_shock_ring). Breaker ("heavy_breaks_block"): returns a copy
## of the heavy that always breaks blocks. Otherwise returns `attack`
## unchanged. Never touches the predicted sim.
func _with_hammer_capstones(attacker: Player, attack: AttackParams) -> AttackParams:
	if attacker.build == null or attacker.state.attack_type != PlayerState.ATTACK_HEAVY:
		return attack
	var weapon_id := attacker.state.weapon_id()
	var shock := attacker.build.weapon_effect(weapon_id, "heavy_shockwave")
	if shock and attacker.heavy_counter.register(attacker.state.attack_serial, roundi(shock.amount)):
		var weapon := attacker.state.weapon(attacker.params)
		var wave := weapon.ability(weapon.ability_index(shock.applies_to))
		if wave:
			_aftershocks += 1
			_spawn_shock_ring(attacker, wave, "weapon_%s" % weapon_id)
	if attacker.build.weapon_effect(weapon_id, "heavy_breaks_block") and not attack.breaks_block:
		var breaking := attack.copy()
		breaking.breaks_block = true
		return breaking
	return attack


## Server: starts an Earthshaker ring (ShockRing) of `attack` (an internal
## ability; its ring_* keys in `file`) around `player`'s feet, scaled by its
## damage modifiers now (like a projectile at release), and tells the clients
## that see its owner or are near it (_receive_shock_ring, event_recipients).
func _spawn_shock_ring(player: Player, attack: AbilityParams, file: String) -> void:
	var section := "ability_%s" % attack.id
	var ring := ShockRing.from_tuning(file, section, player.global_position)
	ring.owner_id = player.peer_id
	ring.attack = attack
	ring.damage_scale = (player.damage_multiplier(attack)
			* player.state.statuses.damage_dealt_multiplier(player.params.statuses))
	ring.execute = player.execute_bonus()
	_shock_rings.append(ring)
	var color: Color = Tuning.get_optional(file, section, "ring_color", Color(0.85, 0.65, 0.35, 1.0))
	for peer_id in event_recipients([player.peer_id], ring.center, ring.max_radius):
		_receive_shock_ring.rpc_id(peer_id, player.peer_id, ring.center, _tick, ring.speed,
				ring.max_radius, ring.thickness, color)
	if _verbose:
		print("[server] peer %d aftershock ring at %s" % [player.peer_id, ring.center])


## Server, each tick after projectiles: grows every Earthshaker ring and hits
## each living player and enemy its band passes, once each, through the normal
## strike path (allies ignored; guards, parries and knockback measured from the
## ring's center). A ring whose owner left ends.
func _step_shock_rings(delta: float) -> void:
	for ring: ShockRing in _shock_rings.duplicate():
		ring.step(delta)
		if _player_by_id(ring.owner_id) == null:
			_shock_rings.erase(ring)
			continue
		for target: Player in _players.get_children():
			if (target.peer_id == ring.owner_id or target.state.dead
					or not ring.can_hit(target.peer_id)
					or not ring.touches(target.global_position, Player.BODY_RADIUS)):
				continue
			var result := resolve_strike(ring.owner_id, ring.center,
					ring.outward_yaw(target.global_position), ring.attack, ring.results, target,
					ring.damage_scale, ring.execute)
			if result < 0 or result == HIT_EVADED:
				continue
			_aftershock_hits += 1
			if result == HIT_DAMAGED:
				_give_hit_statuses(ring.owner_id, ring.attack, [] as Array[Vector2i], target)
		for enemy: Enemy in _enemies.get_children():
			if (enemy.dead or not ring.can_hit(enemy.enemy_id)
					or not ring.touches(enemy.global_position, Enemy.BODY_RADIUS)):
				continue
			ring.register_hit(enemy.enemy_id)
			_aftershock_hits += 1
			strike_enemy(ring.owner_id, ring.center, ring.outward_yaw(enemy.global_position),
					ring.attack, enemy, ring.damage_scale,
					func() -> Array[Vector2i]: return [] as Array[Vector2i], ring.execute)
		if ring.is_done():
			_shock_rings.erase(ring)


## Client: an Earthshaker ring started at `center` on server tick `tick`. Your
## own shows at once; someone else's waits for the render clock (they're drawn
## in the past), like their projectiles.
@rpc("authority", "call_remote", "reliable")
func _receive_shock_ring(owner_id: int, center: Vector3, tick: int, speed: float,
		max_radius: float, thickness: float, color: Color) -> void:
	var delay := 0.0
	var render := render_tick()
	if owner_id != multiplayer.get_unique_id() and render >= 0.0:
		delay = (tick - render) / Engine.physics_ticks_per_second
	var visual := ShockRingVisual.new()
	add_child(visual)
	visual.setup(center, speed, max_radius, thickness, color, delay)
	Sfx.play_at("shockwave", center, 0.0, delay)
	if _verbose:
		# The --screenshot-dir frame number, to find the ring in the frames.
		print("[client] aftershock ring from %d (frame %d)" % [owner_id, Time.get_ticks_msec() / 250])


## Server: false if status_id is a capstone's mark (Hooked, from Hooking Pull)
## and the player source_id hasn't learned that capstone (Caught on the Hook)
## in the tree of the weapon that's out (CharacterBuild.applies_mark): then the
## hit doesn't apply it. True otherwise (enemies, any other status).
func _mark_learned(source_id: int, status_id: String) -> bool:
	var source := _player_by_id(source_id) if source_id > 0 else null
	if source == null or source.build == null or source.state.is_using_wing():
		return true
	if source.build.applies_mark(source.state.weapon_id(), status_id):
		return true
	_hooks_unmarked += 1
	return false


## Server: where a hit's force moves its target (ForceParams.displacement). A
## player attacker's "force_distance" Wing passives (Tempest Wings) push
## knockbacks and shoves farther (ForceParams.scaled), never pulls.
func _force_displacement(attacker_id: int, force: ForceParams, attacker_pos: Vector3,
		attacker_yaw: float, target_pos: Vector3, p: PlayerParams) -> Vector2:
	var moved := force.displacement(attacker_pos, attacker_yaw, target_pos, p.force_max_distance,
			p.force_pull_gap)
	var attacker := _player_by_id(attacker_id) if attacker_id > 0 else null
	if attacker == null or attacker.build == null or force.direction == ForceParams.DIRECTION_TOWARD:
		return moved
	return ForceParams.scaled(moved, attacker.build.wing_effect_amount("force_distance"),
			p.force_max_distance)


## The wall_stun_source for a force a player (attacker_id) just started: the
## attacker if it has the Tempest Wings capstone ("wall_stun") and it isn't a
## pull, else 0.
func _wall_stun_source(attacker_id: int, force: ForceParams) -> int:
	var attacker := _player_by_id(attacker_id) if attacker_id > 0 else null
	if (attacker == null or attacker.build == null or force.direction == ForceParams.DIRECTION_TOWARD
			or attacker.build.wing_effect("wall_stun") == null):
		return 0
	return attacker_id


## Server, after a player or enemy moved this tick: Tempest Wings. A target
## knocked back by a player with the capstone (wall_stun_source) that was
## driven into a wall (ForcedMotion.pushed_into_wall) gets the capstone's
## status (a stun) for amount seconds, once per knockback, through
## _give_status (allies and immunities refuse it).
func _check_wall_stun(target: Node3D) -> void:
	var player := target as Player
	var enemy := target as Enemy
	var source_id: int = player.wall_stun_source if player else enemy.wall_stun_source
	if source_id == 0:
		return
	var force: ForcedMotion = player.state.force if player else enemy.force
	var body := target as CharacterBody3D
	var dead: bool = player.state.dead if player else enemy.dead
	if not dead and force.is_active() and not (body.is_on_wall()
			and ForcedMotion.pushed_into_wall(force.velocity, body.get_wall_normal())):
		return  # still being pushed, no wall yet
	if player:
		player.wall_stun_source = 0
	else:
		enemy.wall_stun_source = 0
	if dead or not force.is_active():
		return
	var source := _player_by_id(source_id)
	var node := source.build.wing_effect("wall_stun") if source and source.build else null
	if node == null:
		return
	var ticks := roundi(node.amount * Engine.physics_ticks_per_second)
	if _give_status(source_id, target, StatusDefs.current().index_of(node.status), 1, ticks):
		_wall_stuns += 1
		if _verbose:
			print("[server] %d knocked into a wall: stunned" % (player.peer_id if player else enemy.enemy_id))


## Server: a taunt from source_id landed on an enemy. With the Anchor capstone
## ("roar_guard") and the taunt coming from its ability (applies_to, i.e.
## Challenger's Roar is running), the source gains amount stacks of the
## capstone's status (Defiant: stacking damage reduction).
func _roar_guard(source_id: int) -> void:
	var source := _player_by_id(source_id) if source_id > 0 else null
	if source == null or source.build == null or source.state.dead:
		return
	var node := source.build.wing_effect("roar_guard")
	if node == null or not source.state.is_using_ability():
		return
	if source.state.current_ability(source.params).id != node.applies_to:
		return
	if _give_status(source_id, source, StatusDefs.current().index_of(node.status),
			maxi(1, roundi(node.amount)), -1):
		_roar_guards += 1


## Hyper armor (Juggernaut heavies and big abilities): true (and counted) if
## the target is in hyper armor and this damaging hit would otherwise have
## staggered it (`stagger_ticks`) or moved it (the attack's force), so the hit
## shows "Unshaken". PlayerState.apply_stagger / start_force do the refusing.
func _hyper_armor_holds(target: Player, stagger_ticks: int, attack: AttackParams,
		was_staggered: bool) -> bool:
	var state := target.state
	if not state.has_hyper_armor(target.params):
		return false
	var defs := target.params.statuses
	var staggers := stagger_ticks > 0 and not state.statuses.stagger_immune(defs)
	var force := attack.force
	var moves := (force != null and not (force.needs_stagger and not was_staggered)
			and not state.statuses.force_immune(defs))
	if not staggers and not moves:
		return false
	_armor_absorbed += 1
	if _verbose:
		print("[server] %s's hyper armor holds" % target.name)
	return true


func _print_juggernaut_summary() -> void:
	print("SUMMARY juggernaut crits=%d hook_staggers=%d brace_staggers=%d bloodied_stacks=%d aftershocks=%d aftershock_hits=%d wall_stuns=%d roar_guards=%d hooks_unmarked=%d armor_absorbed=%d" % [
			_crits, _hook_staggers, _brace_staggers, _ramp_stacks, _aftershocks, _aftershock_hits,
			_wall_stuns, _roar_guards, _hooks_unmarked, _armor_absorbed])
	print("SUMMARY summons decoy_bursts=%d shadow_swaps=%d" % [_decoy_bursts, _shadow_swaps])
	print("SUMMARY paladin heal_pulses=%d cleanses=%d blessings=%d deflections=%d reflections=%d shared_damage=%d kindled=%d judgments=%d" % [
			_heal_pulses, _cleanses, _blessings, _deflections, _reflections, roundi(_shared_damage),
			_kindled, _judgments])
	print("SUMMARY mage ally_supports=%d shields=%d absorbed=%d focus_refunds=%d aura_refunds=%d mark_heals=%d" % [
			_ally_supports, _shields, roundi(_absorbed), _focus_refunds, _aura_refunds, _mark_heals])
	print("SUMMARY ranger ignites=%d ignited_stacks=%d loaded_shots=%d piercing_heavies=%d parting_shots=%d hunted_hits=%d" % [
			_ignites, _ignited_stacks, _loaded_shots, _piercing_heavies, _parting_shots, _hunted_hits])
	print("SUMMARY assassin backstabs=%d primed_crits=%d feint_reads=%d marked_hits=%d flurry_fans=%d heal_cuts=%d embedded=%d recalled=%d" % [
			_backstabs, _primed_crits, _feint_reads, _marked_hits, _flurry_fans, _heal_cuts,
			_projectiles.embedded_count, _projectiles.recalled_count])


## Server: a player's health reached 0 (a hit or damage over time). With
## enough Ember and Rebirth ready, a Rebirth starts (_server_dead_player raises
## them when it's done); otherwise the respawn timer.
func _kill_player(target: Player) -> void:
	target.state.kill()
	_deaths += 1
	# What a death puts out (items.cfg lost_on_death: the Harvest Flame).
	loot.lose_items(target.peer_id, LostItems.DEATH)
	if target.state.start_rebirth(target.params, _rebirth_discount(target) + _ember_ward(target)):
		target.respawn_at_tick = -1
		_rebirths_started += 1
		print("[server] peer %d rebirth started" % target.peer_id)
		return
	target.respawn_at_tick = _tick + target.params.respawn_ticks


## Server: damages an enemy (a hit, or damage over time) and reports it with
## alive_result, or HIT_DEFEATED if it died. Returns true if it died.
func _damage_enemy(enemy: Enemy, damage: float, stagger_ticks: int, attacker_id: int,
		alive_result: int) -> bool:
	if enemy.warded and damage > 0.0:
		_shielded_hit(enemy, attacker_id, damage)
		return false
	if enemy.gates != null and enemy.gates.stage == BossWingGates.Stage.GROUNDED:
		damage = enemy.gates.capped_damage(enemy.params.wing_gates, damage, enemy.health,
				enemy.params.max_health)
	var killed := enemy.take_hit(damage, stagger_ticks, attacker_id, _credited_weapon(attacker_id))
	if killed:
		enemy.respawn_at_tick = _tick + enemy.params.respawn_ticks
		_enemy_kills += 1
		_kills_by_kind[enemy.kind] = _kills_by_kind.get(enemy.kind, 0) + 1
		if enemy.gates != null:
			wing_lights.put_out(enemy.camp)
		if enemy.gives_rewards:
			loot.on_enemy_killed(enemy)
			progression.on_enemy_killed(enemy)
			quests.on_enemy_killed(enemy)
			journal.on_enemy_killed(enemy)
			gathering.on_enemy_killed(enemy)
		_kill_perks(enemy)
		if enemy.boss_id != 0:
			enemy.despawn_at_tick = _tick + _add_corpse_ticks(enemy)
		elif enemy.temporary:
			enemy.despawn_at_tick = _tick + enemy.corpse_ticks
	elif not enemy.params.phases.is_empty():
		for phase in enemy.phases.step(enemy.params.phases, enemy.health / enemy.max_health):
			_call_adds(enemy, phase)
	_send_hit(attacker_id, enemy.enemy_id, damage, HIT_DEFEATED if killed else alive_result)
	return killed


## Server: the perks of every player with kill credit on `enemy` (its
## damaged_by, as loot and XP use): Kindling gives Ember (a server event),
## Ashrunner speed. Its Stoked hitters may start on the next target at once.
func _kill_perks(enemy: Enemy) -> void:
	_perk_clock.target_fell(enemy.enemy_id)
	for peer: int in enemy.damaged_by:
		var player := _player_by_id(peer)
		if player:
			_perk_status(player, "ashrunner")
		var perk := player.perk("kindling") if player else null
		if perk == null or player.state.dead:
			continue
		var before := player.state.ember
		_give_ember(player, perk.amount, false)
		_count_perk("kindling", player.state.ember - before)


## The weapon a player's damage counts for (weapon mastery XP): the one out,
## or "" during a Wing ability or for a non-player. Damage over time and
## projectiles count for the weapon out when they land.
func _credited_weapon(attacker_id: int) -> String:
	var attacker := _player_by_id(attacker_id)
	if attacker == null or attacker.state.is_using_wing():
		return ""
	return attacker.state.weapon_id()


## Server: if the target is in a parry window (Riposte) and the attacker is in
## front of it, the hit is negated and the target starts its counter strike,
## turned toward the attacker. Returns true if parried.
func _try_parry(attacker_id: int, attacker_pos: Vector3, target: Player) -> bool:
	if not target.state.is_parrying(target.params):
		return false
	var parry := target.state.current_ability(target.params)
	if not MeleeHitbox.is_in_front(target.global_position, target.state.yaw, attacker_pos,
			parry.parry_arc):
		return false
	var to_attacker := Vector2(attacker_pos.x - target.global_position.x,
			attacker_pos.z - target.global_position.z)
	var face := target.state.yaw
	if not to_attacker.is_zero_approx():
		face = PlayerState.yaw_for_direction(to_attacker)
	target.state.start_counter(target.params, face)
	_parries += 1
	_parry_heal(target)
	_send_hit(attacker_id, target.peer_id, 0.0, HIT_PARRIED)
	return true


# --- Forced movement (the FORCE tag) ---

## Server: a hit from `attack` landed on a player (damaged or guard broken, not
## evaded, blocked, parried or fatal): starts its knockback / pull / launch, if
## it has one. Allies never move each other (checked here too, though
## _strike_player already skips them). An attack with force_needs_stagger only
## moves a target that was staggered before this hit. PlayerState.start_force
## refuses targets in i-frames, dead or immune. A server event, so the target's
## client reconciles without counting a correction.
func _force_player(attacker_id: int, attacker_pos: Vector3, attacker_yaw: float,
		attack: AttackParams, target: Player, was_staggered: bool) -> void:
	var force := attack.force
	if force == null or (force.needs_stagger and not was_staggered):
		return
	if are_allies(attacker_id, target.peer_id):
		return
	if town_blocks_pvp(attacker_id, target.peer_id):
		_town_pvp_refused += 1
		return
	var p := target.params
	var tps := float(Engine.physics_ticks_per_second)
	var moved := target.state.start_force(p,
			_force_displacement(attacker_id, force, attacker_pos, attacker_yaw,
					target.global_position, p),
			force.ticks(p.gravity, p.force_max_height, tps),
			force.launch_speed(p.gravity, p.force_max_height), 1.0 / tps)
	if not moved:
		return
	target.wall_stun_source = _wall_stun_source(attacker_id, force)
	_forced_players += 1
	if attacker_id > 0:
		_forced_pvp += 1
	if force.height > 0.0:
		_launches += 1
	if _verbose:
		print("[server] %d moves %d (force)" % [attacker_id, target.peer_id])


## Server: like _force_player, for a player's hit on an enemy (which survived).
func _force_enemy(attacker_pos: Vector3, attacker_yaw: float, attack: AttackParams, enemy: Enemy,
		was_staggered: bool, attacker_id := 0) -> void:
	var force := attack.force
	if force == null or (force.needs_stagger and not was_staggered):
		return
	var p := PlayerParams.current()
	var tps := float(Engine.physics_ticks_per_second)
	var moved := enemy.start_force(
			_force_displacement(attacker_id, force, attacker_pos, attacker_yaw,
					enemy.global_position, p),
			force.ticks(p.gravity, p.force_max_height, tps),
			force.launch_speed(p.gravity, p.force_max_height), 1.0 / tps)
	if not moved:
		return
	enemy.wall_stun_source = _wall_stun_source(attacker_id, force)
	_forced_enemies += 1
	if force.height > 0.0:
		_launches += 1
	if _verbose:
		print("[server] enemy %d moved (force)" % enemy.enemy_id)


func _print_force_summary() -> void:
	var uses := PackedStringArray()
	for weapon_id: String in _ability_uses_by_weapon:
		uses.append("%s=%d" % [weapon_id, _ability_uses_by_weapon[weapon_id]])
	print("SUMMARY force players=%d pvp=%d enemies=%d launches=%d" % [
			_forced_players, _forced_pvp, _forced_enemies, _launches])
	print("SUMMARY ability_uses_by_weapon %s" % " ".join(uses))


## The enemies this machine has (all on the server; those in view on a client).
func enemy_nodes() -> Array[Node]:
	return _enemies.get_children()


func _spawn_enemies() -> void:
	var next_id := -1
	for marker: Marker3D in map.markers("EnemySpawns"):
		var enemy: Enemy = ENEMY_SCENE.instantiate()
		enemy.enemy_id = next_id
		enemy.name = str(next_id)
		enemy.kind = marker.get_meta("kind", "husk")
		enemy.home = marker.position
		enemy.position = marker.position
		enemy.navigation = enemy_navigation
		enemy.camp = marker.get_meta("camp", "")
		enemy.marker_name = marker.name
		enemy.placed_gear_score = placed_gear_score(enemy.enemy_id)
		enemy.title = placed_name(enemy.enemy_id)
		enemy.attack_stepped.connect(_on_enemy_attack_stepped)
		enemy.projectile_released.connect(_on_enemy_projectile)
		enemy.zone_cast.connect(_on_enemy_zone_cast)
		_enemies.add_child(enemy)
		next_id -= 1


## The gear score enemy_id's marker places it at (metadata/gear_score; ids
## count the EnemySpawns markers from -1, the same on every machine); a marker
## without one takes its region's default_gear_score (data/regions.cfg), except
## a stationary kind (the training dummy); else -1 for its kind's own.
func placed_gear_score(enemy_id: int) -> int:
	if DefendEvent.is_event_id(enemy_id):
		# A defend event's wave enemy: its spot and wave name it, on every machine.
		var spot := DefendEvent.spot_of(enemy_id)
		if interact == null or spot < 0 or spot >= interact.objects.size():
			return -1
		var event := DefendEvent.def_at(QuestDefs.current().defends, interact.objects[spot].id)
		var wave := DefendEvent.wave_of(enemy_id)
		return event.waves[wave].gear_score if event and wave < event.waves.size() else -1
	if BossPhases.is_add_id(enemy_id):
		# An add: its boss's phase names it (BossPhases.add_id), on every machine.
		var boss_index := -BossPhases.boss_of(enemy_id) - 1
		var bosses := map.markers("EnemySpawns")
		if boss_index < 0 or boss_index >= bosses.size():
			return -1
		var phases := EnemyParams.for_kind(String(bosses[boss_index].get_meta("kind", "husk"))).phases
		var phase := BossPhases.phase_of(enemy_id)
		return phases[phase].add_gear_score if phase < phases.size() else -1
	var index := -enemy_id - 1
	var spawns := map.markers("EnemySpawns")
	if index < 0 or index >= spawns.size():
		return -1
	var marker := spawns[index]
	if marker.has_meta("gear_score"):
		return int(marker.get_meta("gear_score"))
	var params := EnemyParams.for_kind(String(marker.get_meta("kind", "husk")))
	if params and params.stationary:
		return -1
	return map.regions().default_gear_score_at(marker.position)


## The name enemy_id's marker gives it (metadata/name: a named enemy such as
## "Bram's Husk", read from the map on every machine, like placed_gear_score);
## "" = its kind's name.
func placed_name(enemy_id: int) -> String:
	var index := -enemy_id - 1
	var spawns := map.markers("EnemySpawns")
	if index < 0 or index >= spawns.size():
		return ""
	return String(spawns[index].get_meta("name", ""))


## Server: `enemy` just started fighting (it was pulled): the idle members of
## its camp join in against its target (EnemyBrain.alert). Kinds and camps
## come from the EnemySpawns markers (metadata/kind, metadata/camp).
func _alert_camp(enemy: Enemy) -> void:
	if enemy.camp.is_empty() or enemy.brain.target_id <= 0:
		return
	for mate: Enemy in _enemies.get_children():
		if mate != enemy and not mate.dead and mate.camp == enemy.camp \
				and mate.brain.alert(enemy.brain.target_id, mate.params):
			_camp_alerts += 1


## Server: boss `boss` reached phase `phase` (BossPhases): its adds appear on
## a circle around it (pulled back toward it where a wall is in the way) and
## join its fight against its target, like an alerted campmate.
func _call_adds(boss: Enemy, phase: int) -> void:
	_boss_phases_fired += 1
	var def: BossPhases.Phase = boss.params.phases[phase]
	if not def.text.is_empty():
		for peer: int in boss.damaged_by:
			if _player_by_id(peer):
				loot.notify(peer, def.text)
	if def.add_kind.is_empty() or def.add_count <= 0 or boss.boss_id != 0:
		return
	var offsets := BossPhases.add_offsets(def.add_count, def.add_radius, randf() * TAU)
	for slot in def.add_count:
		var add_id := BossPhases.add_id(boss.enemy_id, phase, slot)
		var old := _enemies.get_node_or_null(str(add_id)) as Enemy
		if old:
			_remove_add(old)
		var add: Enemy = ENEMY_SCENE.instantiate()
		add.enemy_id = add_id
		add.name = str(add_id)
		add.kind = def.add_kind
		add.boss_id = boss.enemy_id
		add.gives_rewards = def.add_rewards
		add.camp = boss.camp
		add.placed_gear_score = def.add_gear_score
		var spot := _add_spot(boss.global_position, offsets[slot])
		add.home = spot
		add.position = spot
		add.navigation = enemy_navigation
		if def.add_lifetime_ticks > 0:
			add.despawn_at_tick = _tick + def.add_lifetime_ticks
		add.attack_stepped.connect(_on_enemy_attack_stepped)
		add.projectile_released.connect(_on_enemy_projectile)
		add.zone_cast.connect(_on_enemy_zone_cast)
		_enemies.add_child(add)
		_boss_adds_spawned += 1
		if boss.brain.target_id > 0:
			add.brain.alert(boss.brain.target_id, add.params)
			for peer: int in boss.brain.threat.threat.keys():
				if peer != boss.brain.target_id:
					add.brain.add_threat(peer, maxf(add.params.threat_proximity, 0.001), add.params)
	if _verbose:
		print("[server] enemy %d phase %s: %d %s" % [boss.enemy_id, def.id, def.add_count, def.add_kind])


## Where an add stands: `offset` (x, z) from the boss on the ground, or nearer
## the boss when a wall (layer 1) is between them; the boss's own spot if both fail.
func _add_spot(center: Vector3, offset: Vector2) -> Vector3:
	var space := get_world_3d().direct_space_state
	for scale: float in [1.0, 0.5]:
		var x := center.x + offset.x * scale
		var z := center.z + offset.y * scale
		var spot := Vector3(x, map.ground_height(x, z), z)
		var query := PhysicsRayQueryParameters3D.create(center + Vector3.UP, spot + Vector3.UP, 1)
		if space.intersect_ray(query).is_empty():
			return spot
	return center


## Ticks a dead add lies there before it's removed (its phase's add_corpse_time).
func _add_corpse_ticks(add: Enemy) -> int:
	var boss := _enemies.get_node_or_null(str(add.boss_id)) as Enemy
	var phase := BossPhases.phase_of(add.enemy_id)
	if boss and phase >= 0 and phase < boss.params.phases.size():
		return boss.params.phases[phase].add_corpse_ticks
	return Engine.physics_ticks_per_second * 3


## Server, every tick: adds leave once their boss is dead, gone or walking
## home (a reset or leash), when their lifetime runs out, and a dead add's body
## after its corpse time.
func _step_boss_adds() -> void:
	for add: Enemy in _enemies.get_children():
		if add.boss_id == 0:
			continue
		var boss := _enemies.get_node_or_null(str(add.boss_id)) as Enemy
		var boss_gone := boss == null or boss.dead or boss.brain.mode == EnemyBrain.Mode.RETURN \
				or boss.brain.mode == EnemyBrain.Mode.IDLE
		if (add.dead and _tick >= add.despawn_at_tick) or (not add.dead and (boss_gone \
				or (add.despawn_at_tick >= 0 and _tick >= add.despawn_at_tick))):
			_remove_add(add)


## Server, every tick: each boss with a [shield] (BossShield) is warded while
## a warder of its camp lives (unless the shield broke this fight); the
## server keeps its shield status on it meanwhile (clients draw it from
## snapshots: the status line and its marker ring) and takes it off as the
## shield breaks, with the break's feed line to the players fighting it.
func _step_boss_shields() -> void:
	for boss: Enemy in _enemies.get_children():
		var def := boss.params.shield
		if def == null:
			continue
		if boss.dead:
			boss.warded = false
			continue
		var alive := 0
		for other: Enemy in _enemies.get_children():
			if other != boss and not other.dead and other.kind == def.warder_kind \
					and other.camp == boss.camp and not boss.camp.is_empty():
				alive += 1
		var idle := boss.brain.mode == EnemyBrain.Mode.IDLE
		var was := boss.warded
		boss.warded = boss.shield.step(alive, idle)
		var index := boss.status_defs.index_of(def.status)
		if boss.warded:
			# Kept on with a long time left; refreshed when half has run.
			var full := boss.status_defs.get_def(index).duration_ticks
			if boss.statuses.ticks_left(index) * 2 < full:
				boss.statuses.apply(boss.status_defs, index, 1, full, 0)
		elif boss.statuses.has(index):
			boss.statuses.remove(index)
		if BossShield.just_broke(was, boss.warded, idle):
			_boss_shields_broken += 1
			if not def.break_text.is_empty():
				for peer: int in boss.brain.threat.threat.keys():
					if _player_by_id(peer):
						loot.notify(peer, def.break_text)
			if _verbose:
				print("[server] enemy %d's shield broke" % boss.enemy_id)


## Server, every tick after the enemies: bosses with a [heat] (BossHeat) burn
## every living player on their threat table within its radius. Like damage over
## time (no block, i-frames, parry or stagger), except that armor stops part of
## it, against the heat's own gear score.
func _step_boss_heat() -> void:
	for boss: Enemy in _enemies.get_children():
		var def := boss.params.heat
		if def == null:
			continue
		var fighting := (not boss.dead and boss.brain.mode != EnemyBrain.Mode.IDLE
				and boss.brain.mode != EnemyBrain.Mode.RETURN)
		if not boss.heat.step(def, fighting):
			continue
		var burned: Array[Player] = []
		for player: Player in _players.get_children():
			var to := player.global_position - boss.global_position
			if (not player.state.dead and boss.brain.threat.has(player.peer_id)
					and Vector2(to.x, to.z).length() <= def.radius):
				burned.append(player)
		var seconds := boss.heat.ticks / float(Engine.physics_ticks_per_second)
		var damage := def.damage_at(seconds, burned.size())
		for player in burned:
			_burn_player(boss, def, player, damage)


## Server: one burn of `boss`'s heat on player (`raw` damage before armor).
func _burn_player(boss: Enemy, def: BossHeat.Def, player: Player, raw: float) -> void:
	if not boss.heat.warned.has(player.peer_id):
		boss.heat.warned[player.peer_id] = true
		if not def.text.is_empty():
			loot.notify(player.peer_id, def.text)
	var damage := (raw * (1.0 - GearScore.current().mitigation(player.gear.armor, def.gear_score))
			* player.state.statuses.damage_taken_multiplier(player.params.statuses)
			* player.damage_taken_multiplier() * _crowd_multiplier(player))
	damage -= _absorb(player, damage)
	player.health = maxf(0.0, player.health - damage)
	_boss_heat_burns += 1
	_boss_heat_damage += damage
	_ember_from_damage(boss.enemy_id, player, damage)
	var result := HIT_STATUS_DAMAGE
	if player.health <= 0.0:
		result = HIT_DEFEATED
		_kill_player(player)
	_send_hit(boss.enemy_id, player.peer_id, damage, result)


## Server: a hit (or damage over time, a zone pulse...) on a warded boss: its
## shield takes all of it. The attacker still gains threat as if it landed, so
## the boss turns on whoever strikes it.
func _shielded_hit(enemy: Enemy, attacker_id: int, damage: float) -> void:
	_boss_shield_blocked += 1
	if attacker_id > 0 and not enemy.is_flying():
		enemy.brain.add_threat(attacker_id, damage * enemy.params.threat_per_damage, enemy.params)
	_send_hit(attacker_id, enemy.enemy_id, 0.0, HIT_SHIELDED)


## Server, every tick: each boss with [wing_gates] (BossWingGates): lands once
## its lights burn, flies to its perch, closes its ward, starts over when
## nobody fights it; `warded` and its status follow.
func _step_wing_gates() -> void:
	for boss: Enemy in _enemies.get_children():
		if boss.gates == null or boss.dead:
			continue
		var def := boss.params.wing_gates
		if not boss.in_flight():
			var lit := def.lights and wing_lights.rules.all_lit(boss.camp)
			for event in boss.gates.step(def, lit, boss.health / boss.max_health):
				_wing_gate_event(boss, event)
			if boss.gates.abandoned(def, _is_fought(boss, def.abandon_range)):
				wing_lights.put_out(boss.camp)
				boss.end_fight()
		boss.warded = boss.is_flying() or boss.gates.warded(def)
		var wanted := boss.gates.status(def)
		for key: String in def.statuses:
			var id: String = def.statuses[key]
			var index := boss.status_defs.index_of(id)
			if id == wanted:
				# Kept on; refreshed when half its time has run.
				var full := boss.status_defs.get_def(index).duration_ticks
				if boss.statuses.ticks_left(index) * 2 < full:
					boss.statuses.apply(boss.status_defs, index, 1, full, 0)
			elif boss.statuses.has(index):
				boss.statuses.remove(index)


## Whether a living player on `boss`'s threat table is within `distance` m of it.
func _is_fought(boss: Enemy, distance: float) -> bool:
	for peer: int in boss.brain.threat.threat.keys():
		var player := _player_by_id(peer)
		if player and not player.state.dead \
				and _flat_distance(player.global_position, boss.global_position) <= distance:
			return true
	return false


func _wing_gate_event(boss: Enemy, event: String) -> void:
	var def := boss.params.wing_gates
	_wing_gate_events[event] = _wing_gate_events.get(event, 0) + 1
	match event:
		BossWingGates.LANDED:
			wing_lights.hold(boss.camp)
			boss.fly_to(boss.home)
			# Everyone around is in the fight, the nearest first.
			var near: Array = []
			for player: Player in _players.get_children():
				var distance := _flat_distance(player.global_position, boss.home)
				if not player.state.dead and distance <= def.abandon_range:
					near.append([distance, player.peer_id])
			near.sort()
			for entry: Array in near:
				boss.brain.alert(entry[1], boss.params)
				boss.brain.add_threat(entry[1], 0.001, boss.params)
		BossWingGates.GAP:
			for perch in map.markers("BossPerches"):
				if perch.get_meta("camp", "") == boss.camp:
					boss.home = perch.global_position
					boss.fly_to(boss.home)
					break
	_tell_fighters(boss, def.texts.get(event, ""))
	if _verbose:
		print("[server] enemy %d wing gate: %s" % [boss.enemy_id, event])


## A feed line to everyone on `boss`'s threat table.
func _tell_fighters(boss: Enemy, text: String) -> void:
	if text.is_empty():
		return
	for peer: int in boss.brain.threat.threat.keys():
		if _player_by_id(peer):
			loot.notify(peer, text)


## Server: player started a Wing ability: it lights the wing lights beside
## them and works on every boss with wing gates in reach.
func _wing_gates_used(player: Player) -> void:
	wing_lights.server_wing_used(player)
	for boss: Enemy in _enemies.get_children():
		if boss.gates == null or boss.dead or boss.is_flying():
			continue
		var def := boss.params.wing_gates
		var was_closed := boss.gates.torn_left == 0
		var result := boss.gates.wing_used(def, player.state.wing_level,
				_flat_distance(player.global_position, boss.global_position))
		match result:
			BossWingGates.TOO_WEAK:
				loot.notify(player.peer_id, def.texts.get(result, ""))
			BossWingGates.TORN:
				if was_closed:
					boss.brain.add_threat(player.peer_id, 0.001, boss.params)
					_wing_gate_event(boss, result)
			BossWingGates.FINISHED:
				_wing_gate_event(boss, result)
				boss.warded = false
				_damage_enemy(boss, boss.health, 0, player.peer_id, HIT_DAMAGED)


## Server, every loot.cfg [carried] check_interval: a player whose bag holds an
## item with an items.cfg carry_status (the Frozen Heartcore's Heavy Cold) has
## that status kept on (applied with its full time, refreshed when half has
## run: a server event, so prediction takes it); once the item leaves the bag
## the status comes off. Rules in CarriedStatus.
func _step_carried_statuses() -> void:
	var carry := ItemDatabase.current().carry_statuses()
	if carry.is_empty():
		return
	var carried := CarriedStatus.carried_status_ids(carry)
	for player: Player in _players.get_children():
		var bag := loot.bag_of(player.peer_id)
		var ids := PackedStringArray()
		if bag:
			for item in bag.items:
				ids.append(item.item_id)
		var wanted := CarriedStatus.wanted(ids, carry)
		for status_id in carried:
			var index := player.params.statuses.index_of(status_id)
			if index < 0:
				continue
			var def := player.params.statuses.get_def(index)
			match CarriedStatus.action(wanted.has(status_id), player.state.statuses.has(index),
					player.state.statuses.ticks_left(index), def.duration_ticks, player.state.dead):
				CarriedStatus.APPLY:
					if player.state.apply_status(player.params, index, 1, def.duration_ticks):
						_carry_applied += 1
				CarriedStatus.REMOVE:
					if player.state.remove_status(index):
						_carry_removed += 1


## Server: a defend event's wave enemy (DefendSystem): `kind` at `gear_score`
## (-1 = its own), appearing `offset` (x, z) from the event's spot `anchor`
## (pulled in where a wall is between), whose home is the spot itself (so its
## leash keeps it on the defence); never respawns (temporary), its body leaves
## `corpse_ticks` after it falls; `rewards` false = no loot, XP or quest
## credit. Alerted on `targets` (peer ids; the first is its target).
func spawn_event_enemy(enemy_id: int, kind: String, gear_score: int, anchor: Vector3,
		offset: Vector2, rewards: bool, corpse_ticks: int, targets: Array[int]) -> Enemy:
	var old := _enemies.get_node_or_null(str(enemy_id)) as Enemy
	if old:
		remove_event_enemy(old)
	var enemy: Enemy = ENEMY_SCENE.instantiate()
	enemy.enemy_id = enemy_id
	enemy.name = str(enemy_id)
	enemy.kind = kind
	enemy.temporary = true
	enemy.corpse_ticks = corpse_ticks
	enemy.gives_rewards = rewards
	enemy.placed_gear_score = gear_score
	var spot := _add_spot(anchor, offset)
	enemy.home = anchor
	enemy.position = spot
	enemy.navigation = enemy_navigation
	enemy.attack_stepped.connect(_on_enemy_attack_stepped)
	enemy.projectile_released.connect(_on_enemy_projectile)
	enemy.zone_cast.connect(_on_enemy_zone_cast)
	_enemies.add_child(enemy)
	if not targets.is_empty():
		enemy.brain.alert(targets[0], enemy.params)
		for peer in targets.slice(1):
			enemy.brain.add_threat(peer, maxf(enemy.params.threat_proximity, 0.001), enemy.params)
	return enemy


## Server: takes a defend event's enemy out of the world.
func remove_event_enemy(enemy: Enemy) -> void:
	_enemies.remove_child(enemy)
	_histories.erase(enemy.enemy_id)
	enemy.queue_free()


## Server, every tick: a fallen event enemy's body leaves after its corpse time.
func _step_temporary_enemies() -> void:
	for enemy: Enemy in _enemies.get_children():
		if enemy.temporary and enemy.dead and _tick >= enemy.despawn_at_tick:
			remove_event_enemy(enemy)


func _remove_add(add: Enemy) -> void:
	_enemies.remove_child(add)
	_histories.erase(add.enemy_id)
	add.queue_free()
	_boss_adds_removed += 1


## Server: an enemy's swing reached its projectile release: thrown from its
## hands at its target's body (params.aim_height over the feet, where enemies
## see the target: a decoy counts), or straight ahead if it has none. A
## blinded swing that misses (swing_misses) throws nothing.
func _on_enemy_projectile(enemy: Enemy) -> void:
	if enemy.swing_misses:
		return
	var yaw := enemy.brain.yaw
	var aim: Vector3 = enemy.global_position + Vector3(-sin(yaw), 0.0, -cos(yaw)) * 10.0
	if _enemy_view.has(enemy.brain.target_id):
		aim = _enemy_view[enemy.brain.target_id]
	_projectiles.server_fire_enemy(enemy, enemy.params.attack, aim + Vector3.UP * enemy.params.aim_height)


## Server: an enemy's [cast_<id>] is due (EnemyCasts): its zone goes down at
## its feet, its target's or everyone's it fights, owned by the enemy (ZoneSystem: an enemy's "ally" zone reaches
## enemies, its "hostile" one players).
func _on_enemy_zone_cast(enemy: Enemy, zone_kind: String) -> void:
	var spots := PackedVector3Array([enemy.global_position])
	match EnemyCasts.placement(enemy.params.casts, zone_kind):
		EnemyCasts.AT_TARGET:
			if _enemy_view.has(enemy.brain.target_id):
				spots[0] = _enemy_view[enemy.brain.target_id]
		EnemyCasts.AT_EVERYONE:
			spots.clear()
			for id: int in _enemy_view:
				if enemy.brain.threat.has(id):
					spots.append(_enemy_view[id])
			spots = EnemyCasts.apart(spots, ZoneParams.get_kind(zone_kind).radius)
	for at in spots:
		if zones.server_spawn(zone_kind, enemy.enemy_id, at, enemy.brain.yaw) != null:
			_enemy_zone_casts += 1


## Server: brings a dead player back with full health at a random point
## around the map's spawn point nearest where they fell (GameMap.player_spawns).
## The point must be exactly on the ground (a spawn point stands on level
## ground): the body's on-floor flag isn't synced, so a mid-air teleport makes
## the client's prediction disagree for a tick.
func _respawn(player: Player) -> void:
	var angle := randf() * TAU
	var spawn := GameMap.nearest_point(map.player_spawns(), player.global_position)
	player.global_position = spawn + Vector3(cos(angle), 0.0, sin(angle)) * SPAWN_RADIUS
	player.velocity = Vector3.ZERO
	player.health = player.max_health()
	player.state.revive(player.params)
	player.respawn_at_tick = -1
	_respawns += 1
	print("[server] peer %d respawned" % player.peer_id)


## Ids are peer ids for players and negative ids for enemies. Sent to the
## clients that see the attacker or target (both always get theirs) or are
## near the target (event_recipients); others would skip it anyway. With the
## server tick it happened on: clients show others' hits when their render
## clock gets there (HitDisplayQueue).
func _send_hit(attacker_id: int, target_id: int, damage: float, result: int) -> void:
	if _verbose:
		print("[server] %d -> %d: %s %d" % [attacker_id, target_id, HIT_NAMES[result], damage])
	var target: Node3D = _player_by_id(target_id) if target_id > 0 \
			else _enemies.get_node_or_null(str(target_id)) as Node3D
	var at := target.global_position if target else Vector3.ZERO
	for peer_id in event_recipients([attacker_id, target_id], at, 0.0, target != null):
		_receive_hit.rpc_id(peer_id, attacker_id, target_id, damage, result, _tick)


# --- Statuses ---

## Server: a hit damaged target (a Player or an Enemy). Applies the attack's
## own status (applies_status) and the attacker's on-hit statuses (on_hit:
## [index, stacks] each, from StatusEffects.take_on_hit_statuses, e.g.
## Bloodlust's bleed).
func _give_hit_statuses(source_id: int, attack: AttackParams, on_hit: Array[Vector2i],
		target: Node3D) -> void:
	var defs := StatusDefs.current()
	for status: Array in attack.target_statuses():
		if not _mark_learned(source_id, status[0]):
			continue
		_give_status(source_id, target, defs.index_of(status[0]), status[1], status[2])
	for status in on_hit:
		_give_status(source_id, target, status.x, status.y, -1)


## Server: applies one status from source_id to target (a Player or an Enemy).
## Allies never debuff each other. A player's status is a server event.
## Returns true if applied.
func _give_status(source_id: int, target: Node3D, index: int, stacks: int,
		duration_ticks: int) -> bool:
	var def := StatusDefs.current().get_def(index)
	if def == null:
		return false
	var player := target as Player
	var enemy := target as Enemy
	var target_id := player.peer_id if player else enemy.enemy_id
	var between_allies := source_id != target_id and are_allies(source_id, target_id)
	if def.is_debuff() and between_allies:
		_ally_statuses_refused += 1
		return false
	if def.is_debuff() and town_blocks_pvp(source_id, target_id):
		_town_pvp_refused += 1
		return false
	var applied := false
	var cap := _stack_cap(source_id, def)
	if player:
		applied = player.state.apply_status(player.params, index, stacks, duration_ticks, source_id,
				cap)
	else:
		applied = enemy.apply_status(index, stacks, duration_ticks, source_id, cap)
	if not applied:
		return false
	_statuses_applied += 1
	if enemy:
		_statuses_on_enemies += 1
		if def.forces_target:
			_taunts += 1
			_roar_guard(source_id)
	if def.is_debuff() and between_allies:
		_ally_statuses_applied += 1
	if _verbose:
		print("[server] %d -> %d: status %s x%d" % [source_id, target_id, def.id, stacks])
	return true


## Server: damage over time (bleed) from a player's sim steps this tick.
## Multiplied by its damage_taken statuses (Exposed); can kill.
func _apply_player_status_damage(player: Player) -> void:
	var raw := player.status_damage_pending
	player.status_damage_pending = 0.0
	if raw <= 0.0 or player.state.dead:
		return
	var damage := (raw * player.state.statuses.damage_taken_multiplier(player.params.statuses)
			* player.damage_taken_multiplier() * _crowd_multiplier(player))
	player.health = maxf(0.0, player.health - damage)
	_status_ticks += 1
	_status_damage += damage
	_ember_from_damage(player.state.statuses.last_damage_source, player, damage)
	var result := HIT_STATUS_DAMAGE
	if player.health <= 0.0:
		result = HIT_DEFEATED
		_kill_player(player)
	_send_hit(player.state.statuses.last_damage_source, player.peer_id, damage, result)


## Server: damage over time (bleed) from an enemy's server_step this tick.
func _apply_enemy_status_damage(enemy: Enemy) -> void:
	var raw := enemy.status_damage
	enemy.status_damage = 0.0
	if raw <= 0.0 or enemy.dead:
		return
	var damage := raw * enemy.statuses.damage_taken_multiplier(enemy.status_defs)
	_status_ticks += 1
	_status_damage += damage
	_ember_from_damage(enemy.statuses.last_damage_source, null, damage)
	_damage_enemy(enemy, damage, 0, enemy.statuses.last_damage_source, HIT_STATUS_DAMAGE)


# --- Ember, Wings and Rebirth ---

## Server: a dead player. A finished Rebirth rises where it fell; otherwise
## the normal respawn timer.
func _server_dead_player(player: Player) -> void:
	if player.state.is_rebirthing():
		if player.state.rebirth_done():
			_rebirth(player)
	elif _tick >= player.respawn_at_tick:
		_respawn(player)


## Server: a Rebirth is over: back where they fell with rebirth_health, the
## Ember left after its cost, and the Rebirth cooldown running.
func _rebirth(player: Player) -> void:
	player.health = player.max_health() * player.params.rebirth_health_fraction
	player.state.finish_rebirth(player.params)
	_rebirths += 1
	print("[server] peer %d rose again (rebirth)" % player.peer_id)
	_rebirth_burst(player)
	quests.on_rebirth(player.peer_id)


## Meters above or below the risen player a Rebirth burst still reaches.
const REBIRTH_BURST_HEIGHT := 2.0


## Server: rising from a Rebirth bursts into flame: every hostile player and
## living enemy within [rebirth] burst_radius (horizontal, REBIRTH_BURST_HEIGHT
## up or down) takes burst_max_health_fraction of its own max health, times its
## damage-taken statuses; like damage over time, no block, armor or i-frames.
## Clients draw a fire ring as the body rises (Player._show_phoenix).
func _rebirth_burst(player: Player) -> void:
	var radius := player.params.rebirth_burst_radius
	var fraction := player.params.rebirth_burst_fraction
	if radius <= 0.0 or fraction <= 0.0:
		return
	_rebirth_bursts += 1
	var center := player.global_position
	for target: Player in _players.get_children():
		if (target.state.dead or are_allies(player.peer_id, target.peer_id)
				or town_blocks_pvp(player.peer_id, target.peer_id)
				or not _in_burst(center, target.global_position, radius)
				or not _clear_of_walls(center, Player.BODY_HEIGHT, PackedVector3Array(),
					target.global_position, Player.BODY_HEIGHT, target.get_rid())):
			continue
		var damage := (target.max_health() * fraction
				* target.state.statuses.damage_taken_multiplier(target.params.statuses))
		target.health = maxf(0.0, target.health - damage)
		_rebirth_burst_hits += 1
		_ember_from_damage(player.peer_id, target, damage)
		var result := HIT_DAMAGED
		if target.health <= 0.0:
			result = HIT_DEFEATED
			_kill_player(target)
		_send_hit(player.peer_id, target.peer_id, damage, result)
	for enemy: Enemy in _enemies.get_children():
		if (enemy.dead or not _in_burst(center, enemy.global_position, radius)
				or not _clear_of_walls(center, Player.BODY_HEIGHT, PackedVector3Array(),
					enemy.global_position, Enemy.BODY_HEIGHT, enemy.get_rid())):
			continue
		var damage := (enemy.params.max_health * fraction
				* enemy.statuses.damage_taken_multiplier(enemy.status_defs))
		_rebirth_burst_hits += 1
		_ember_from_damage(player.peer_id, null, damage)
		_damage_enemy(enemy, damage, 0, player.peer_id, HIT_DAMAGED)


static func _in_burst(center: Vector3, pos: Vector3, radius: float) -> bool:
	return (Vector2(pos.x - center.x, pos.z - center.z).length() <= radius
			and absf(pos.y - center.y) <= REBIRTH_BURST_HEIGHT)


## Server (GatheringSystem's hooks): the tradeskill level's gather time and
## bonus units, with the class's gathering passive (ClassDef.gather_*) and the
## Forager's Eye perk (time only).
func _gather_time_multiplier(peer: int, skill: String) -> float:
	var class_def := _class_of(peer)
	var player := _player_by_id(peer)
	var perk := player.perk("foragers_eye") if player else null
	if perk:
		_count_perk("foragers_eye")
	return (tradeskills.gather_time_multiplier(peer, skill)
			* (class_def.gather_time_multiplier(skill) if class_def else 1.0)
			* (PerkDefs.gather_multiplier(perk.amount) if perk else 1.0))


func _gather_bonus_yield(peer: int, skill: String) -> int:
	var class_def := _class_of(peer)
	return tradeskills.bonus_yield(peer, skill,
			class_def.gather_extra_chance(skill) if class_def else 0.0)


func _class_of(peer: int) -> ClassDef:
	var player := _player_by_id(peer)
	return player.build.class_def if player and player.build else null


## Server: out-of-combat health regeneration this tick (Player.regen_step).
func _regen_health(player: Player) -> void:
	var amount := player.regen_step()
	if amount > 0.0:
		player.health = minf(player.max_health(), player.health + amount)
		_regen_healed += amount


## Server: Ember for damage. The target (a Player; null for an enemy) gains
## for damage taken, the attacker (if it's a player) for damage dealt; both are
## then in combat (even for a fully blocked hit).
func _ember_from_damage(attacker_id: int, target: Player, damage: float) -> void:
	if target:
		_give_ember(target, damage * target.params.ember_per_damage_taken, true)
	var attacker := _player_by_id(attacker_id)
	if attacker and attacker != target:
		_give_ember(attacker, damage * attacker.params.ember_per_damage_dealt, true)


## Server: adds Ember to a player (a server event; nothing while dead).
func _give_ember(player: Player, amount: float, in_combat: bool) -> void:
	if player.state.dead:
		return
	var before := player.state.ember
	amount *= 1.0 + player.gear.bonus("ember_gain_pct")  # Kindle
	if player.build:
		amount *= player.build.class_def.ember_gain  # the Mage gains more
	player.state.gain_ember(player.params, amount, in_combat)
	_ember_gained += player.state.ember - before


## Server: heals a player, capped at max health, and gives the healer Ember for
## the health really restored (the one place every heal goes through: Pyre
## Heart and the Mantle of Renewal now, allies' heals later). healer_id: a peer
## id, or 0 for the target itself. Healing isn't combat. Returns the health
## restored.
func _heal_player(target: Player, amount: float, healer_id: int) -> float:
	if target.state.dead or amount <= 0.0:
		return 0.0
	amount *= (1.0 + target.gear.bonus("healing_pct")) * _heal_cut(target)  # Tend, Venom
	amount *= target.state.statuses.healing_multiplier(target.params.statuses, false)  # Withering
	var source := _player_by_id(healer_id)
	if source:
		amount *= source.state.statuses.healing_multiplier(source.params.statuses, true)  # Aura
		amount *= 1.0 + source.level_bonus_healing  # the Paladin's level bonus
	var healed := minf(amount, target.max_health() - target.health)
	_overheal_shield(source, target, amount - maxf(healed, 0.0))
	if healed <= 0.0:
		return 0.0
	target.health += healed
	_heals += 1
	_healed += healed
	var healer := _player_by_id(healer_id)
	if healer == null:
		healer = target
	_give_ember(healer, healed * healer.params.ember_per_heal, false)
	# Healing someone an enemy is fighting draws its attention to the healer.
	for enemy: Enemy in _enemies.get_children():
		if not enemy.dead and enemy.brain.threat.has(target.peer_id):
			enemy.on_heal(target.peer_id, healer.peer_id, healed)
			_heal_threat += 1
	_send_hit(healer.peer_id, target.peer_id, healed, HIT_HEALED)
	return healed


## Server: healing over time (Pyre Heart) from a player's sim steps this tick.
func _apply_player_status_heal(player: Player) -> void:
	var amount := player.status_heal_pending
	player.status_heal_pending = 0.0
	if amount > 0.0:
		_heal_player(player, amount, player.state.statuses.last_heal_source)


func _on_wing_started(player: Player) -> void:
	var wing := player.state.current_ability(player.params)
	_wing_uses += 1
	_ember_spent += player.state.ember_cost_of(wing)
	_wing_gates_used(player)
	_wing_perks(player)
	if _verbose:
		print("[server] peer %d uses wing %s (ember %.0f left)" % [player.peer_id, wing.id,
				player.state.ember])


## The status index of the self-buff a player's Wing ability gives (e.g. Ember
## Mantle's Warded), or -1.
func _wing_self_status(player: Player, ability_id: String) -> int:
	var pool := player.state.wings(player.params)
	var wing := pool.ability(pool.ability_index(ability_id))
	if wing == null or wing.self_status.is_empty():
		return -1
	return player.params.statuses.index_of(wing.self_status)


## Server: an attacker's stagger, with the Crushing Wingbeat capstone
## ("surge_stagger"): while its Wing ability's self-buff (Wingbeat Surge's
## Empowered) is on, hits stagger for at least the node's amount (seconds).
func _with_surge_stagger(attacker_id: int, stagger_ticks: int) -> int:
	var attacker := _player_by_id(attacker_id)
	if attacker == null or attacker.build == null:
		return stagger_ticks
	var node := attacker.build.wing_effect("surge_stagger")
	if node == null or not attacker.state.statuses.has(_wing_self_status(attacker, node.applies_to)):
		return stagger_ticks
	return maxi(stagger_ticks, roundi(node.amount * Engine.physics_ticks_per_second))


## Server, after a hit the target survived: the Mantle of Renewal capstone
## ("mantle_heal") heals the node's amount x the damage its Wing ability's
## self-buff (Ember Mantle's Warded) prevented.
func _mantle_heal(target: Player, base_damage: float, guarded: bool) -> void:
	if target.build == null:
		return
	var node := target.build.wing_effect("mantle_heal")
	if node == null:
		return
	var index := _wing_self_status(target, node.applies_to)
	var stacks := target.state.statuses.stacks(index)
	if stacks <= 0:
		return
	var prevented := base_damage * maxf(0.0, -target.params.statuses.get_def(index).damage_taken * stacks)
	if guarded:
		prevented *= target.params.block_damage_taken
	_heal_player(target, prevented * node.amount, target.peer_id)


## A player by peer id, or null (AccountService: character select's rules).
func player_of(peer_id: int) -> Player:
	return _player_by_id(peer_id)


## A player by peer id (null for enemies' ids, 0 or a player who left).
func _player_by_id(id: int) -> Player:
	if id <= 0:
		return null
	return _players.get_node_or_null(str(id)) as Player


func _print_ember_summary() -> void:
	print("SUMMARY ember gained=%d spent=%d wing_uses=%d rebirths_started=%d rebirths=%d heals=%d healed=%d rebirth_bursts=%d rebirth_burst_hits=%d regen_healed=%d" % [
			roundi(_ember_gained), roundi(_ember_spent), _wing_uses, _rebirths_started, _rebirths,
			_heals, roundi(_healed), _rebirth_bursts, _rebirth_burst_hits, roundi(_regen_healed)])


# --- Parties and allies ---

## The single answer to "are these two on the same side?". Ids are peer ids for
## players and negative ids for enemies: a player is its own ally, members of
## the same party are allies, and enemies are never allies (PartyRules.allied).
## Authoritative on the server; a client only knows its own party.
func are_allies(a: int, b: int) -> bool:
	return party.are_allies(a, b)


## Server: no PvP in towns (data/towns.cfg [pvp], TownSafety): true when a and
## b are two players who aren't allies (allies never harm each other anyway)
## and either stands in a town's safe area now, so no damage, debuff, forced
## movement or other harm passes between them. An id that isn't a player now
## (an enemy, a gone owner) leaves only the other's position to decide; two
## players are needed for the rule. Counted by the callers that refuse
## something (note_town_pvp_refused). are_allies stays "same party": heals
## and buffs don't follow this.
func town_blocks_pvp(a: int, b: int) -> bool:
	if a <= 0 or b <= 0 or a == b or recall == null or recall.pvp_in_towns():
		return false
	if are_allies(a, b):
		return false
	var pa := _player_by_id(a)
	var pb := _player_by_id(b)
	if pa == null and pb == null:
		return false
	return ((pa != null and recall.safe_town_at(pa.global_position) >= 0)
			or (pb != null and recall.safe_town_at(pb.global_position) >= 0))


## Server: harm (a hit, debuff, push, zone effect) refused by town_blocks_pvp
## (SUMMARY party ... town_pvp_refused=).
func note_town_pvp_refused() -> void:
	_town_pvp_refused += 1


## World/Party must exist on the server and every client: its RPCs are matched
## by node path.
func _add_party_system() -> void:
	party = PartySystem.new()
	party.name = "Party"
	party.players = _players
	add_child(party)


## World/WingLights must exist on the server and every client (RPCs by path).
func _add_wing_lights() -> void:
	wing_lights = WingLightSystem.new()
	wing_lights.name = "WingLights"
	wing_lights.markers = map.group_node("WingLights")
	wing_lights.players = _players
	wing_lights.loot = loot
	add_child(wing_lights)


## World/Zones must exist on the server and every client (RPCs by path).
func _add_zone_system() -> void:
	zones = ZoneSystem.new()
	zones.name = "Zones"
	zones.world = self
	zones.players = _players
	zones.enemies = _enemies
	add_child(zones)


## World/Loot must exist on the server and every client (RPCs by path).
func _add_loot_system() -> void:
	loot = LootSystem.new()
	loot.name = "Loot"
	loot.players = _players
	loot.builds = _builds
	_builds.loot = loot
	add_child(loot)


## World/Map: the level data/world.cfg names (GameMap), first, so its ground
## and markers are in place before anything reads them. An unknown id falls
## back to the test map (logged).
func _add_map() -> void:
	var id := GameMap.current_id()
	var start := Time.get_ticks_usec()
	map = GameMap.instantiate_map(id)
	if map == null:
		id = "test_map"
		map = GameMap.instantiate_map(id)
	map.name = "Map"
	add_child(map)
	move_child(map, 0)
	# Instancing and adding it builds the terrain, decor and water (their _ready).
	print("[%s] map: %s (loaded in %.0f ms)" % ["server" if multiplayer.is_server() else "client", id,
			(Time.get_ticks_usec() - start) / 1000.0])


## World/Gathering must exist on the server and every client (RPCs by path).
func _add_gathering_system() -> void:
	gathering = GatheringSystem.new()
	gathering.name = "Gathering"
	gathering.players = _players
	gathering.loot = loot
	gathering.tradeskills = tradeskills
	gathering.markers = map.group_node("GatherNodes")
	gathering.enemies = _enemies
	loot.gathering = gathering
	add_child(gathering)


## World/Crafting must exist on the server and every client (RPCs by path).
func _add_crafting_system() -> void:
	crafting = CraftingSystem.new()
	crafting.name = "Crafting"
	crafting.players = _players
	crafting.loot = loot
	crafting.tradeskills = tradeskills
	crafting.markers = map.group_node("Stations")
	loot.crafting = crafting
	add_child(crafting)


## World/Fishing must exist on the server and every client (RPCs by path). A
## catch counts like a gather: tradeskill XP, quests and first-time bonuses.
func _add_fishing_system() -> void:
	fishing = FishingSystem.new()
	fishing.name = "Fishing"
	fishing.players = _players
	fishing.loot = loot
	fishing.tradeskills = tradeskills
	fishing.map = map
	fishing.time_multiplier_hook = _gather_time_multiplier
	fishing.yield_bonus_hook = _gather_bonus_yield
	loot.fishing = fishing
	add_child(fishing)
	fishing.caught.connect(tradeskills.on_gathered)


## World/Npcs must exist on the server and every client (RPCs by path).
func _add_npc_system() -> void:
	npcs = NpcSystem.new()
	npcs.name = "Npcs"
	npcs.players = _players
	npcs.loot = loot
	npcs.markers = map.group_node("Npcs")
	loot.npcs = npcs
	add_child(npcs)


## World/Recall must exist on the server and every client (RPCs by path).
func _add_recall_system() -> void:
	recall = RecallSystem.new()
	recall.name = "Recall"
	recall.players = _players
	recall.loot = loot
	recall.markers = map.group_node("Towns")
	recall.teleport_hook = teleport_player
	add_child(recall)


## World/Trade must exist on the server and every client (RPCs by path).
func _add_trade_system() -> void:
	trade = TradeSystem.new()
	trade.name = "Trade"
	trade.players = _players
	trade.loot = loot
	trade.party = party
	add_child(trade)
	# Server: a bag that changes during a trade drops what's gone from its offer.
	loot.save_changed.connect(trade.on_bag_changed)


## World/Quests must exist on the server and every client (RPCs by path). The
## server counts kills (_damage_enemy), gathers and crafts toward objectives.
func _add_quest_system() -> void:
	quests = QuestSystem.new()
	quests.name = "Quests"
	quests.players = _players
	quests.loot = loot
	quests.progression = progression
	quests.tradeskills = tradeskills
	quests.npcs = npcs
	add_child(quests)
	if not multiplayer.is_server() and DisplayServer.get_name() != "headless":
		var story := StoryWorld.new()
		story.name = "StoryWorld"
		story.quests = quests
		story.map = map
		add_child(story)
	# Recipes a quest teaches (requires_quest) check its completion.
	crafting.quests = quests
	gathering.gathered.connect(quests.on_gathered)
	fishing.caught.connect(quests.on_gathered)
	crafting.crafted.connect(quests.on_crafted)
	# A quest waiting for bag room for its reward tries again when the bag changes.
	loot.save_changed.connect(quests.on_bag_changed)
	# Quest items a quest still names can't be discarded.
	loot.keeps_quest_item = quests.keeps_item
	# Completed quests open loot tiers (LootRules).
	loot.quests = quests


## World/Journal must exist on the server and every client (RPCs by path). The
## server's kills (_damage_enemy), gathers and crafts give first-time bonuses.
func _add_journal_system() -> void:
	journal = JournalSystem.new()
	journal.name = "Journal"
	journal.players = _players
	journal.progression = progression
	journal.map = map
	add_child(journal)
	if multiplayer.is_server():
		gathering.gathered.connect(journal.on_gathered)
		fishing.caught.connect(journal.on_gathered)
		crafting.crafted.connect(journal.on_crafted)


## World/Interact must exist on the server and every client (RPCs by path).
## A finished use counts toward the user's quests (QuestSystem.on_interacted).
func _add_interact_system() -> void:
	interact = InteractSystem.new()
	interact.name = "Interact"
	interact.players = _players
	interact.loot = loot
	interact.quests = quests
	interact.markers = map.group_node("Interactables")
	interact.enemies = _enemies
	interact.spawns = map.group_node("EnemySpawns")
	interact.journal = journal
	loot.interact = interact
	add_child(interact)


## World/Defend must exist on the server and every client (RPCs by path).
## A finished use at a defend event's spot starts it (InteractSystem).
func _add_defend_system() -> void:
	defend = DefendSystem.new()
	defend.name = "Defend"
	defend.players = _players
	defend.quests = quests
	defend.loot = loot
	defend.interact = interact
	defend.world = self
	interact.defend = defend
	add_child(defend)


## Server: World/Saves loads characters as they join and saves them (the
## database is AccountService's). Marked by every system whose state a save holds.
func _add_save_service() -> void:
	saves = SaveService.new()
	saves.name = "Saves"
	var accounts := get_node_or_null("../Accounts") as AccountService
	saves.persistence = accounts.persistence if accounts else null
	saves.players = _players
	saves.loot = loot
	saves.tradeskills = tradeskills
	saves.progression = progression
	saves.quests = quests
	saves.journal = journal
	add_child(saves)
	_builds.save_changed.connect(saves.mark_changed)
	loot.save_changed.connect(saves.mark_changed)
	trade.saved_hook = saves.save_now
	tradeskills.save_changed.connect(saves.mark_changed)
	progression.save_changed.connect(saves.mark_changed)
	quests.save_changed.connect(saves.mark_changed)
	journal.save_changed.connect(saves.mark_changed)


## Server: writes everyone online to the database now (Main, at shutdown).
func save_everyone() -> void:
	if saves:
		saves.save_everyone()


# --- Projectiles (the PROJ tag; see ProjectileSystem) ---

## World/Projectiles must exist on the server and every client (RPCs by path).
func _add_projectile_system() -> void:
	_projectiles = ProjectileSystem.new()
	_projectiles.name = "Projectiles"
	_projectiles.world = self
	_projectiles.players = _players
	_projectiles.enemies = _enemies
	add_child(_projectiles)


## Where `player`'s crosshair points: its aim ray (Player.aim_ray: rebuilt from
## its position and its last simulated input's aim_yaw/aim_pitch, never taken
## from the client) cast against the world (layer 1), players (2) and enemies
## (4) within [aim] max_distance of data/camera.cfg, skipping the player itself,
## its allies and the dead; nothing hit = the point at max_distance. Server:
## authoritative (projectiles, and later AoE placement); the local client
## computes the same for its cosmetic throws (other players' bodies are drawn
## in the past there, so a point on one can differ slightly). Physics step only.
## for_allies (an allies_only beam: Mending Beam, Ward): skips hostiles and
## enemies instead, so it lands on the ally under the crosshair.
func aim_point(player: Player, for_allies := false) -> Vector3:
	var tuning := AimRay.tuned()
	var exclude: Array[RID] = [player.get_rid()]
	var skip := func(collider: Object) -> bool:
		if collider is Player:
			var other := collider as Player
			var dead := other.view_state.dead if (not multiplayer.is_server() and not other.is_local) else other.state.dead
			return dead or are_allies(player.peer_id, other.peer_id) != for_allies
		if collider is Enemy:
			return for_allies or (collider as Enemy).dead
		return false
	return AimRay.cast(get_world_3d().direct_space_state, player.aim_ray(), tuning.max_distance,
			1 | 2 | 4, exclude, skip)


func server_tick() -> int:
	return _tick


func is_verbose() -> bool:
	return _verbose


## Client: the render clock in server ticks (what remote players are drawn
## at), or -1 before the first snapshot.
func render_tick() -> float:
	return _render_time * Engine.physics_ticks_per_second if _render_time >= 0.0 else -1.0


## Bot: seconds into its 8 s cycle (see _bot_input).
func bot_phase() -> float:
	return fmod(bot_time(), 8.0)


## Client: our player has appeared in this world.
func has_joined() -> bool:
	return _joined_msec >= 0


## Bot: seconds since its player appeared in the world (0 before that).
func bot_time() -> float:
	return 0.0 if _joined_msec < 0 else (Time.get_ticks_msec() - _joined_msec) / 1000.0


## Server: a projectile connected (any result but an ally pass), for the same
## counters melee hits feed (the party check's pvp_hits, ability_hits).
func note_projectile_hit(from_ability: bool, on_player: bool) -> void:
	if on_player:
		_pvp_hits += 1
	if from_ability:
		_ability_hits += 1


# --- Client ---

func _client_tick(delta: float) -> void:
	var move := Vector2.ZERO
	var buttons := 0
	var aim_yaw := _local_player.get_camera_yaw()
	var aim_pitch := _local_player.get_camera_pitch()
	if _bot:
		# Level: pitch-aimed leaps go their full distance. --bot-aim-pitch=DEG
		# (up = positive) tilts its aim, to check pitch-aimed throws in screenshots.
		aim_pitch = deg_to_rad(LaunchArgs.get_value("bot-aim-pitch", "0").to_float())
		if (not _bot_status_slots_sent and _builds.local_build
				and _local_player.state.can_change_loadout()):
			_builds.bot_slot_status_abilities(_local_player.params)
			_bot_status_slots_sent = true
		var bot := _bot_input()
		move = bot[0]
		buttons = bot[1]
		aim_yaw = bot[2]
		if not LaunchArgs.get_value("screenshot-dir").is_empty():
			# Screenshots look where the bot aims (its throws fly away from the
			# camera); its move is world space, so undo the camera's turn.
			_local_player.set_camera_yaw(aim_yaw)
			_local_player.set_camera_pitch(aim_pitch)  # the crosshair shows its aim
			var world_move := Vector3(move.x, 0.0, move.y).rotated(Vector3.UP, -aim_yaw)
			move = Vector2(world_move.x, world_move.z)
		if not party.bot_may_attack():
			buttons &= ~(PlayerState.BUTTON_ATTACK | PlayerState.BUTTON_ABILITY_1
					| PlayerState.BUTTON_ABILITY_2 | PlayerState.BUTTON_ABILITY_3
					| PlayerState.BUTTON_WING_1 | PlayerState.BUTTON_WING_2)
	else:
		move = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
		if Input.is_action_pressed(&"jump"):
			buttons |= PlayerState.BUTTON_JUMP
		if Input.is_action_just_pressed(&"dodge"):
			buttons |= PlayerState.BUTTON_DODGE
		var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		buttons |= _ability_and_swap_buttons(captured)
		var attack_held := Input.is_action_pressed(&"attack")
		if not captured or not attack_held:
			_attack_blocked = not captured
		if captured and attack_held and not _attack_blocked:
			buttons |= PlayerState.BUTTON_ATTACK
		if captured and Input.is_action_pressed(&"block"):
			buttons |= PlayerState.BUTTON_BLOCK
	# The tick everyone else is drawn at: the server tests this input's hits there
	# (lag compensation).
	var view_tick := roundi(render_tick())
	var inputs := _local_player.client_predict(move, buttons, aim_yaw, aim_pitch, delta,
			_input_redundancy, view_tick)
	_submit_inputs.rpc_id(1, inputs)


## Keys for this tick: Q / E / R (abilities), Z / C (Wings) and X (weapon
## swap), sent only on the tick they're pressed; an aimed-zone ability's key on
## the tick it's released instead (AimHold; right click or a freed mouse
## cancels it).
func _ability_and_swap_buttons(captured: bool) -> int:
	var buttons := 0
	if Input.is_action_just_pressed(&"swap_weapon"):
		buttons |= PlayerState.BUTTON_SWAP
	var pressed := 0
	var released := 0
	var aimed := 0
	for i in ABILITY_KEYS.size():
		var bit: int = ABILITY_KEYS[i][1]
		if Input.is_action_just_pressed(ABILITY_KEYS[i][0]):
			pressed |= bit
		if Input.is_action_just_released(ABILITY_KEYS[i][0]):
			released |= bit
		var attack := _slot_attack(bit)
		if attack and ZoneSystem.is_aimed(attack):
			aimed |= bit
	var cancel := not captured or Input.is_action_just_pressed(&"block")
	return buttons | _aim_hold.step(pressed, released, aimed, cancel)


## The local player's ability (or Wing ability) in the slot of this button
## bit, or null.
func _slot_attack(bit: int) -> AttackParams:
	var state := _local_player.state
	var params := _local_player.params
	for slot in PlayerState.ABILITY_SLOTS:
		if bit == PlayerState.BUTTON_ABILITY_1 << slot:
			return state.weapon(params).ability(state.slot_ability(slot))
	for slot in PlayerState.WING_SLOTS:
		if bit == PlayerState.BUTTON_WING_1 << slot:
			return state.wings(params).ability(state.wing_slot_ability(slot))
	return null


## Client: the aimed-zone ability whose key the local player holds to aim (its
## landing marker follows the crosshair: ZoneSystem._update_marker), or null.
func held_aimed_attack() -> AttackParams:
	if _local_player == null or _bot or not _aim_hold.is_holding():
		return null
	return _slot_attack(_aim_hold.held_bit)


## Bot input for testing without a second person. Repeats every 8 s:
## 0–4 s: fight. The target is the nearest living enemy within BOT_ENEMY_RANGE,
## or else the nearest other player. The fight has two 2 s turns; the bot with
## the lower peer id (compared with its duel partner, BotPairs, else the
## nearest other player) attacks in the first, the other in the second. On its turn a bot holds for a heavy once
## within reach (_bot_attack_turn), then taps two lights; off its turn it holds
## block, except against a Husk until a Husk's hit has landed on it
## (_bot_invites_husk_hit). From 3 s after joining the bots duel instead
## (BOT_DUEL_START): each targets its partner, the first heavies into the
## other's guard, then kills it twice (a Rebirth, then a respawn). In a party
## (--bot-party) each swings at the other then instead (BOT_ALLY_HEAVIES).
## 4–6 s: abilities, same target. Both bots hold block and each presses two
## different ability slots, about 1 s apart: the first bot at 4.0 and 5.0, the
## other at 4.5 and 5.5 (each first press waits up to 0.3 s for the target to
## be within BOT_ABILITY_REACH; see _bot_ability_button for which ability).
## On its own turn and in the ability phase, a ready self-buff (Bloodlust) is
## used once the target is within BOT_BUFF_REACH (_bot_self_buff_input).
## Wing abilities: see _bot_wing_input (Surge, Mantle, Diving Strike); at 7.6
## it also respecs its Wing slots for the next cycle (BuildService.bot_respec_wings).
## 6–8 s: walk in circles; swap weapons at 6.95 (after any ability; again at
## 7.2 if that press didn't swap), jump at
## 7.25, air dodge at 7.4, ground dodge at 7.95, and a free respec at 7.6
## of the next cycle's focus weapon (BuildService.bot_respec; odd cycles also
## learn and slot new abilities, e.g. Rising Cut) and that cycle's weapons.
## Weapons: the default loadout in the first cycle, then a focus weapon is out
## for the fight and abilities, two cycles at a time, starting with the Spear
## (BuildService.bot_weapons_for_cycle); X swaps to the other one for the
## circling, and the 7.6 request puts the next focus out.
## Fighting comes first because players spawn close together.
## Errands that skip all of this: the first gather right after joining
## (GatheringSystem.bot_first_move), its first drop
## (LootSystem.bot_fetch_move), Forge trips (CraftingSystem.bot_trip; the
## second bot's a cycle after the first's) and the training dummy
## push after the first craft (_bot_dummy_input).
## Returns [move, buttons, aim_yaw].
func _bot_input() -> Array:
	var t := bot_time()
	var last_t := _bot_last_t
	_bot_last_t = t
	var phase := bot_phase()
	var cycle := floori(t / 8.0)
	if phase < 3.5 and _bot_dummy_step != 1:  # (the dummy push may swap)
		_bot_sync_weapons(cycle)
	var crossed := func(at: float) -> bool: return _bot_last_phase < at and phase >= at
	var move := Vector2.ZERO
	var buttons := 0
	var aim_yaw := 0.0
	if phase < 4.0:
		_bot_first_ability_pressed = false
	_bot_note_husk_hits()
	_bot_note_vault()
	# --bot-recall: stands still and recalls to town right after joining, first.
	var recalling: Variant = recall.bot_step(_local_player)
	if recalling != null:
		_bot_last_phase = phase
		return [recalling, 0, _local_player.get_camera_yaw()]
	# --bot-interact: stands still while it uses a quest interactable in reach.
	var using: Variant = interact.bot_step(_local_player)
	if using != null:
		_bot_last_phase = phase
		return [using, 0, _local_player.get_camera_yaw()]
	# --bot-reselect: stands still until it has been back to character select.
	var accounts := get_node_or_null("../Accounts") as AccountService
	if accounts and accounts.bot_holds_still():
		_bot_last_phase = phase
		return [Vector2.ZERO, 0, _local_player.get_camera_yaw()]
	var other_player := _nearest_remote_player()
	# Remembered: with interest management the other bot can be out of view.
	if other_player != null:
		_bot_other_peer = other_player.peer_id
	# Its duel partner (BotPairs: sorted peer ids paired off, so with more than
	# two bots every duel has both sides); the turn order goes by it too, else
	# (the odd one out) by the nearest player.
	var partner := _bot_partner(other_player)
	var partner_player := _players.get_node_or_null(str(partner)) as Player if partner != 0 \
			else null
	var turn_peer := partner if partner != 0 else _bot_other_peer
	var first_turn := turn_peer == 0 or multiplayer.get_unique_id() < turn_peer
	var party := LaunchArgs.has_flag("bot-party")
	if partner != _bot_duel_partner and t < BOT_DUEL_LATEST:
		_bot_duel_partner = partner
		_bot_duel_from = -1.0
		_bot_duel_guard_hit = false
		_bot_player_kills = 0
	if (_bot_duel_from < 0.0 and not party and t >= BOT_DUEL_START and t < BOT_DUEL_LATEST
			and partner_player != null and partner == _bot_duel_partner):
		_bot_duel_from = BOT_DUEL_START if last_t < BOT_DUEL_START else t
		if _verbose:
			print("[client] duel with %d from %.2f s" % [partner, _bot_duel_from])
	var duel := (_bot_duel_from >= 0.0 and t < _bot_duel_from + BOT_DUEL_LENGTH
			and partner_player != null and partner == _bot_duel_partner
			and (_bot_player_kills < 2 if first_turn else not _bot_seen_respawn))
	# No guard hit in the duel: back to it (see BOT_GUARD_RETRY_FROM).
	var guard_retry := (not duel and not party and not _bot_duel_guard_hit
			and t >= BOT_GUARD_RETRY_FROM and partner_player != null
			and partner == _bot_duel_partner
			and phase >= BOT_GUARD_RETRY_PHASES.x and phase < BOT_GUARD_RETRY_PHASES.y)
	duel = duel or guard_retry
	var ally_swing := party and _bot_ally_swing(t, partner_player)
	# Forge trips (they start as a circling does) from cycle 1, the second bot's
	# a cycle after the first's, so both never miss the same fight (nor the
	# first fights, which the Husk kills for the loot checks need).
	crafting.bot_first_trip_cycle = 1 if first_turn else 2
	# Pushing the training dummy after the first craft (presses only that).
	var dummy: Variant = _bot_dummy_input()
	if dummy != null:
		dummy[0] = _bot_errand_move(dummy[0])
		_bot_last_phase = phase
		return dummy
	# A trip to the Forge (it has materials; starts as the circling does, may run
	# into the next fight phase): walks there, crafts with the panel open,
	# presses nothing meanwhile (CraftingSystem.bot_trip).
	var trip: Variant = null if gathering.bot_busy(_local_player) \
			else crafting.bot_trip(_local_player, phase, cycle)
	# Else the run's first gather, right after joining (not during the duel).
	if trip == null and not duel and not ally_swing:
		trip = gathering.bot_first_move(_local_player)
	# Else its first drop, if that's out of reach.
	if trip == null and not duel and not ally_swing:
		trip = loot.bot_fetch_move(_local_player)
	if phase >= 6.0 and not duel and not ally_swing:
		var circle_t := t + float(multiplayer.get_unique_id() % 100)
		move = Vector2(cos(circle_t * 0.8), sin(circle_t * 0.8))
		# Else gathers a node nearby (walks to it, stands while gathering).
		var gather_move: Variant = null if trip != null \
				else gathering.bot_move(_local_player, phase, cycle)
		if gather_move != null:
			move = _bot_errand_move(gather_move)
		# With an air jump (Ranger: Second Wind) a double jump first: jump, let
		# go, jump again near the top; down well before the swap below.
		if _local_player.state.air_jumps > 0 and (
				(phase >= 6.05 and phase < 6.1) or (phase >= 6.2 and phase < 6.25)):
			buttons |= PlayerState.BUTTON_JUMP
		if crossed.call(6.95):
			buttons |= PlayerState.BUTTON_SWAP
			_bot_swaps_before = _local_player.swaps
		elif crossed.call(7.2) and _local_player.swaps == _bot_swaps_before:
			buttons |= PlayerState.BUTTON_SWAP  # the first press didn't swap (e.g. staggered)
		if phase >= 7.25 and phase < 7.3:
			buttons |= PlayerState.BUTTON_JUMP
		if crossed.call(7.4) or crossed.call(7.95):
			buttons |= PlayerState.BUTTON_DODGE
	else:
		var target: Node3D = partner_player if duel or ally_swing \
				else _nearest_enemy(BOT_ENEMY_RANGE)
		if target == null:
			target = other_player
		if target:
			var to := target.global_position - _local_player.global_position
			var flat := Vector2(to.x, to.z)
			# Aim like a player: the crosshair's line (shoulder_offset right of the
			# camera yaw) through the target, so attack facing (AimRay.attack_facing)
			# points at it.
			var aim := _local_player.params.aim
			aim_yaw = PlayerState.yaw_for_direction(flat) + atan2(aim.shoulder_offset,
					maxf(flat.length(), aim.melee_min_reach))
			if flat.length() > BOT_ATTACK_DISTANCE:
				move = flat.normalized()
			var turn_start := 0.0 if first_turn else 2.0
			var turn_time := phase - turn_start
			# Guard down against a Husk until one's hit has landed (see
			# _bot_invites_husk_hit), from the duel on (not during it).
			var inviting := (not duel and (party or t >= BOT_DUEL_START) and target is Enemy
					and _bot_invites_husk_hit(target))
			if guard_retry:
				if first_turn:
					buttons |= _bot_execute_input(t, flat.length(), partner_player.state.blocking)
				else:
					buttons |= PlayerState.BUTTON_BLOCK
			elif duel:
				# The lower peer id swings for 2 s, the other only guards; then
				# the other lowers its guard and the first heavies it.
				var duel_time := t - _bot_duel_from
				var crossed_duel := func(at: float) -> bool:
					return last_t < _bot_duel_from + at and t >= _bot_duel_from + at
				if first_turn and duel_time < 2.0:
					# Its first heavy waits (up to BOT_DUEL_HEAVY_BY) for the
					# partner's guard: a partner that saw it later starts later.
					var reach := flat.length() if partner_player.state.blocking else INF
					buttons |= _bot_attack_turn(t, duel_time, reach, true,
							crossed_duel.call(1.35) or crossed_duel.call(1.75))
				elif duel_time < BOT_DUEL_GUARD or (not first_turn and not _bot_duel_guard_hit):
					buttons |= PlayerState.BUTTON_BLOCK
				elif first_turn:
					buttons |= _bot_execute_input(t, flat.length(), not partner_player.state.dead)
			elif ally_swing:
				var heavy_at := _bot_heavy_at
				buttons |= _bot_execute_input(t, flat.length(), not partner_player.state.dead)
				if _bot_heavy_at != heavy_at:
					_bot_ally_heavies += 1
			elif phase >= 4.0:
				# Abilities: guard up between them (an ability drops it, holding block
				# brings it back), alternating with the other bot every 0.5 s. The
				# first waits up to 0.3 s for the target to be within reach.
				buttons |= PlayerState.BUTTON_BLOCK
				var offset := 0.0 if first_turn else 0.5
				if (not _bot_first_ability_pressed and phase >= 4.0 + offset
						and (flat.length() <= BOT_ABILITY_REACH or phase >= 4.3 + offset)):
					_bot_first_ability_pressed = true
					buttons |= _bot_ability_button(cycle * 2, true)
				else:
					# A ground-only launch (Vault) slotted: a jump in place of the
					# second press, then the press while falling (_bot_vault_input).
					var vault := _bot_vault_input(crossed.call(5.0 + offset))
					if vault != 0:
						buttons |= vault
					elif crossed.call(5.0 + offset):
						buttons |= _bot_ability_button(cycle * 2 + 1, false)
			elif turn_time < 0.0 or turn_time >= 2.0:
				# Guard up for the whole off turn: other players are drawn ~0.1 s in
				# the past, too late to react to a light attack's windup.
				if not inviting:
					buttons |= PlayerState.BUTTON_BLOCK
			else:
				buttons |= _bot_attack_turn(t, turn_time, flat.length(), false,
						crossed.call(turn_start + 1.35) or crossed.call(turn_start + 1.75))
				buttons |= _bot_chain_input()
			# The duel is only heavies, lights and a guard (at an ally, heavies).
			if not duel and not ally_swing:
				if phase >= 4.0 or (turn_time >= 0.0 and turn_time < 2.0):
					# Not on the off turn: that guard stays up.
					buttons |= _bot_self_buff_input(flat.length(), t, cycle)
				buttons |= _bot_wing_input(cycle, phase, turn_time, flat.length(), inviting)
				if (buttons & ABILITY_BUTTONS) == 0:
					buttons |= _bot_projectile_button(flat.length())
	# (Also after a duel that took the circling.)
	if crossed.call(7.6):
		var next := _builds.bot_weapons_for_cycle(cycle + 1)
		if not next.is_empty():
			_builds.bot_respec(next[0], cycle)
			_builds.bot_request_weapons(next, _local_player.state.equipped)
		_builds.bot_respec_wings(cycle + 1)
	if not duel and not ally_swing and trip == null and not gathering.bot_busy(_local_player):
		buttons |= _bot_dodge_retry(t, last_t)
	if trip != null:
		move = _bot_errand_move(trip)
		buttons = 0  # a jump or dodge at the station would cancel the craft
		_bot_held_presses = 0
	# Don't cancel its own swing: presses during a light/heavy's windup wait for
	# the windup to end (in the hit window the sim buffers them as before).
	var cancel_buttons := ABILITY_BUTTONS | PlayerState.BUTTON_DODGE
	if (_local_player.state.attack_cancel_phase(_local_player.params)
			== PlayerState.CANCEL_WINDUP):
		_bot_held_presses |= buttons & cancel_buttons
		buttons &= ~cancel_buttons
	else:
		buttons |= _bot_held_presses
		_bot_held_presses = 0
	# The Vault press waits in the buffer for the landing: no other ability or
	# Wing press replaces it meanwhile (_bot_vault_input).
	if (_bot_vault_step == 2 and _bot_vaults_started == 0
			and Time.get_ticks_msec() - _bot_vault_msec < BOT_VAULT_WAIT_MS):
		buttons = (buttons & ~ABILITY_BUTTONS) | _bot_vault_press
	_bot_vault_press = 0
	_bot_last_phase = phase
	return [move, buttons, aim_yaw]


## Bot: an errand walk's move (to the Forge or a gather node, in a straight
## line), sidestepping a collider in the way (BotUnstick).
func _bot_errand_move(wanted: Vector2) -> Vector2:
	var position := Vector2(_local_player.global_position.x, _local_player.global_position.z)
	var sidesteps := _bot_unstick.sidesteps
	var move := _bot_unstick.step(Time.get_ticks_msec(), position, wanted)
	if _verbose and _bot_unstick.sidesteps != sidesteps:
		print("[client] errand walk stuck at (%.1f, %.1f): sidesteps (frame %d)" % [
				position.x, position.y, Time.get_ticks_msec() / 250])
	return move


## Bot: its duel partner's peer id (BotPairs, over everyone playing as
## AccountService.names has them), or 0 with none (the odd one out). Until
## the names are in, the nearest player's.
func _bot_partner(nearest: Player) -> int:
	var accounts := get_node_or_null("../Accounts") as AccountService
	var peers: Array[int] = accounts.names.peers() if accounts else ([] as Array[int])
	if peers.size() < 2:
		return nearest.peer_id if nearest else 0
	return BotPairs.partner(multiplayer.get_unique_id(), peers)


## Bot, on its fight turn: holds attack 0.3 s for a heavy once the target is
## within BOT_HEAVY_REACH (or BOT_HEAVY_BY s into the turn), so the heavy lands
## rather than whiffing on the way; then taps lights when `light` (1.35 and
## 1.75 s into the turn). In the duel (BOT_DUEL_START) it waits longer for
## reach, and starts another heavy if the first was interrupted (a Husk's
## stagger) while there's still time for it to land on the guard. Returns the
## buttons.
func _bot_attack_turn(t: float, turn_time: float, distance: float, duel: bool,
		light: bool) -> int:
	var started := _bot_heavy_at >= t - turn_time  # this turn
	var again := (duel and started and t - _bot_heavy_at >= 0.5
			and turn_time < BOT_DUEL_HEAVY_LAST and not _local_player.state.is_attacking())
	var heavy_by := BOT_DUEL_HEAVY_BY if duel else BOT_HEAVY_BY
	if (not started and (distance <= BOT_HEAVY_REACH or turn_time >= heavy_by)) or again:
		_bot_heavy_at = t
		started = true
	if not started:
		return 0
	if t - _bot_heavy_at < 0.3:
		return PlayerState.BUTTON_ATTACK  # held 0.3 s: heavy
	return PlayerState.BUTTON_ATTACK if light else 0  # one tick: light on release


## Bot, on its fight turn: one tap in the recovery of each of its lights that
## has a combo step after it (the Broadsword's), so its lights chain through
## the combo (SUMMARY abilities light_chains=). Returns the buttons.
func _bot_chain_input() -> int:
	var state := _local_player.state
	if (state.attack_type != PlayerState.ATTACK_LIGHT or state.attack_serial == _bot_chain_serial
			or not state.is_attack_recovering(_local_player.params)
			or state.light_step + 1 >= state.weapon(_local_player.params).light_steps()):
		return 0
	_bot_chain_serial = state.attack_serial
	return PlayerState.BUTTON_ATTACK  # one tick: a light on release, buffered


## Bot, the duel's attacker once the other's guard is down: holds attack 0.3 s
## for a heavy whenever the other is alive, within BOT_HEAVY_REACH and it isn't
## attacking already. Returns the buttons.
func _bot_execute_input(t: float, distance: float, alive: bool) -> int:
	if t - _bot_heavy_at < 0.3:
		return PlayerState.BUTTON_ATTACK
	if (alive and distance <= BOT_HEAVY_REACH and t - _bot_heavy_at >= 0.5
			and not _local_player.state.is_attacking()):
		_bot_heavy_at = t
		return PlayerState.BUTTON_ATTACK
	return 0


## Bot: the dodges it hasn't managed yet (see BOT_DODGE_RETRY_FROM): a jump and
## a dodge 0.15 s later, a second after that a dodge on the ground. `t`, `last_t`
## = this and the previous tick's bot_time. Returns the buttons.
func _bot_dodge_retry(t: float, last_t: float) -> int:
	if t < BOT_DODGE_RETRY_FROM or _local_player.state.dead:
		return 0
	var crossed := func(at: float) -> bool:
		return floorf((t - at) / 2.0) > floorf((last_t - at) / 2.0)
	var buttons := 0
	if _local_player.air_dodges == 0:
		if fmod(t, 2.0) < 0.05:
			buttons |= PlayerState.BUTTON_JUMP
		if crossed.call(0.15):
			buttons |= PlayerState.BUTTON_DODGE
	if _local_player.dodges == _local_player.air_dodges and crossed.call(1.15):
		buttons |= PlayerState.BUTTON_DODGE
	return buttons


## Bot, --bot-party: true while it should go and swing at its ally (see
## BOT_ALLY_HEAVIES), until its last heavy there has had 1 s to land. `t` =
## bot_time; `ally` = its partner, or null while out of view.
func _bot_ally_swing(t: float, ally: Player) -> bool:
	if ally == null or t < BOT_DUEL_START or party.member_count() < 2:
		return false
	if _bot_ally_from < 0.0:
		_bot_ally_from = t
		if _verbose:
			print("[client] swings at its ally %d from %.2f s" % [ally.peer_id, t])
	if t >= _bot_ally_from + BOT_ALLY_LENGTH:
		return false
	return _bot_ally_heavies < BOT_ALLY_HEAVIES or t - _bot_heavy_at < 1.0


## Bot, every tick: notes when it has been moved by force, when it carries
## the status a Husk's swing applies (for a damage-over-time one, the smoke
## test's bleed: when a tick has hurt it), whatever gave it (a duel guard
## break, the other bot's Bloodlust count as well), and
## when it has come back from a death by a respawn rather than a Rebirth.
func _bot_note_husk_hits() -> void:
	var state := _local_player.state
	if state.dead:
		if not _bot_was_dead:
			_bot_death_rebirths = false
		if state.rebirth_left > 0:
			_bot_death_rebirths = true
	elif _bot_was_dead and not _bot_death_rebirths:
		_bot_seen_respawn = true
	_bot_was_dead = state.dead
	if state.force.is_active():
		_bot_seen_forced = true
	var husk := EnemyParams.for_kind("husk")
	if husk and not husk.attack.applies_status.is_empty():
		var defs := _local_player.params.statuses
		var index := defs.index_of(husk.attack.applies_status)
		# A damage-over-time status (the bleed) counts once a tick has hurt it:
		# a death right after the hit (a second Husk) cuts it short.
		var dot := defs.get_def(index).damage_per_interval > 0.0
		if _bot_seen_dot if dot else state.statuses.has(index):
			_bot_seen_husk_status = true


## Bot: true until an enemy's hit has moved it by force (if that enemy's swing
## pushes) and given it the swing's status (if it applies one). Until then the
## bot keeps its guard down against that enemy on its off turn (and skips
## guard Wings), so an unguarded Husk hit (forced movement and a status on a
## predicted player, then a bleed tick in the smoke test) happens in every run,
## party or not. Then it blocks as before.
func _bot_invites_husk_hit(enemy: Enemy) -> bool:
	var attack := enemy.params.attack
	return ((attack.force != null and not _bot_seen_forced)
			or (not attack.applies_status.is_empty() and not _bot_seen_husk_status))


## Bot: after its first Forge trip that crafted, pushes the training dummy
## once (it stands 7 m from the Forge; bots otherwise ignore it): walks to it,
## then a heavy if the weapon out's heavy pushes, else a ready knockback
## ability, else swaps once to the other weapon and tries that. Over once the
## push has had time to land (1.5 s, not attacking), or after
## BOT_DUMMY_TIMEOUT s. Returns [move, buttons, aim_yaw] while under way, else
## null.
func _bot_dummy_input() -> Variant:
	if _bot_dummy_step == 2 or (_bot_dummy_step == 0 and crafting.bot_trips_crafted == 0):
		return null
	var now := Time.get_ticks_msec()
	var state := _local_player.state
	var dummy: Enemy = null
	for enemy: Enemy in _enemies.get_children():
		if enemy.params.stationary and not enemy.dead:
			dummy = enemy
	if _bot_dummy_step == 0:
		_bot_dummy_step = 1
		_bot_dummy_msec = now
		if _verbose:
			print("[client] walking to the training dummy (frame %d)" % [now / 250])
	if (dummy == null or now - _bot_dummy_msec > BOT_DUMMY_TIMEOUT * 1000.0
			or (_bot_dummy_push_msec >= 0 and now - _bot_dummy_push_msec > 1500
				and not state.is_attacking())):
		_bot_dummy_step = 2
		if _verbose:
			print("[client] training dummy push %s (frame %d)" % [
					"done" if _bot_dummy_push_msec >= 0 else "gave up", now / 250])
		return null
	var to := dummy.global_position - _local_player.global_position
	var flat := Vector2(to.x, to.z)
	var aim := _local_player.params.aim
	var aim_yaw := PlayerState.yaw_for_direction(flat) + atan2(aim.shoulder_offset,
			maxf(flat.length(), aim.melee_min_reach))
	if _bot_dummy_push_msec >= 0:
		# Holds attack long enough for a heavy, if that's the push.
		var held := now - _bot_dummy_push_msec < _bot_dummy_hold
		return [Vector2.ZERO, PlayerState.BUTTON_ATTACK if held else 0, aim_yaw]
	if state.dead:
		return [Vector2.ZERO, 0, aim_yaw]
	if flat.length() > BOT_ATTACK_DISTANCE:
		return [flat.normalized(), 0, aim_yaw]
	if not state.can_act() or state.is_attacking() or state.is_swapping():
		return [Vector2.ZERO, 0, aim_yaw]
	var weapon := state.weapon(_local_player.params)
	if _pushes(weapon.heavy_attack):
		_bot_dummy_push_msec = now
		# Past the heavy hold time (ms).
		_bot_dummy_hold = roundi(weapon.heavy_hold_ticks * 1000.0 / Engine.physics_ticks_per_second) + 150
		return [Vector2.ZERO, PlayerState.BUTTON_ATTACK, aim_yaw]
	for slot in PlayerState.ABILITY_SLOTS:
		var index := state.slot_ability(slot)
		if _pushes(weapon.ability(index)) and state.cooldown_left(index) == 0:
			_bot_dummy_push_msec = now
			_bot_dummy_hold = 0
			return [Vector2.ZERO, PlayerState.BUTTON_ABILITY_1 << slot, aim_yaw]
	if not _bot_dummy_swapped:
		_bot_dummy_swapped = true
		return [Vector2.ZERO, PlayerState.BUTTON_SWAP, aim_yaw]
	return [Vector2.ZERO, 0, aim_yaw]  # waits for a knockback ability's cooldown



## True if attack moves what it hits without needing it staggered first.
static func _pushes(attack: AttackParams) -> bool:
	return attack != null and attack.force != null and not attack.force.needs_stagger


## One of the equipped weapon's filled ability slots. The farthest-knockback
## ability (one whose force doesn't need a staggered target, e.g. Low Sweep) is
## always the first press of a cycle (even turns), and the second press uses it
## again only if it's off cooldown (the smoke test shortens Low Sweep's), so
## forced movement gets exercised whenever that weapon is out. Otherwise the
## first press of the phase (irst) prefers a ready self-buff (Bloodlust, so
## the second press's hits carry it), else a ready ability that applies a status
## (Opening Strike); the rest rotate through the ready abilities without a
## self-buff with 	urn (offset by peer id so two bots differ).
func _bot_ability_button(turn: int, first: bool = false) -> int:
	var state := _local_player.state
	var weapon := state.weapon(_local_player.params)
	var filled: Array[int] = []
	var hitting: Array[int] = []
	var force_slot := -1
	var farthest := 0.0
	for slot in PlayerState.ABILITY_SLOTS:
		var ability := weapon.ability(state.slot_ability(slot))
		if ability == null or ability.launch_from_ground:
			continue  # (Vault: only from its jump, _bot_vault_input)
		filled.append(slot)
		if ability.self_status.is_empty() and state.cooldown_left(state.slot_ability(slot)) == 0:
			hitting.append(slot)
		var force := ability.force
		if force != null and not force.needs_stagger and force.distance > farthest:
			farthest = force.distance
			force_slot = slot
	if force_slot >= 0:
		if turn % 2 == 0 or state.cooldown_left(state.slot_ability(force_slot)) == 0:
			return PlayerState.BUTTON_ABILITY_1 << force_slot
		filled.erase(force_slot)
		hitting.erase(force_slot)
	if filled.is_empty():
		return 0
	if not first:
		# Recall once its knives are in (the attack turn threw them).
		for slot in filled:
			var index := state.slot_ability(slot)
			if not weapon.ability(index).recalls.is_empty() and state.cooldown_left(index) == 0:
				return PlayerState.BUTTON_ABILITY_1 << slot
	if first:
		for key in ["self_status", "applies_status"]:
			for slot in filled:
				var index := state.slot_ability(slot)
				if not str(weapon.ability(index).get(key)).is_empty() and state.cooldown_left(index) == 0:
					return PlayerState.BUTTON_ABILITY_1 << slot
	var pool := hitting if not hitting.is_empty() else filled
	var slot := pool[(turn + multiplayer.get_unique_id()) % pool.size()]
	return PlayerState.BUTTON_ABILITY_1 << slot


## Bot, in the ability phase with a ground-only launch (Vault) slotted on the
## weapon out (BuildService.bot_slot_status_abilities), once a run: at `start`
## (its second ability press) it jumps instead, then presses the launch while
## falling, so the press is held back in the air and fires on landing
## (PlayerState._held_back): the smoke test predicts both. Returns the buttons,
## 0 when it isn't vaulting (then the usual press).
func _bot_vault_input(start: bool) -> int:
	if _bot_vault_step >= 2:
		return 0
	var state := _local_player.state
	var weapon := state.weapon(_local_player.params)
	var slot := -1
	for s in PlayerState.ABILITY_SLOTS:
		var ability := weapon.ability(state.slot_ability(s))
		if ability != null and ability.launch_from_ground:
			slot = s
	if slot < 0:
		_bot_vault_step = 0
		return 0
	var now := Time.get_ticks_msec()
	if _bot_vault_step == 0:
		# From `start` on, as soon as it can (not mid-ability).
		_bot_vault_armed = _bot_vault_armed or start
		if (_bot_vault_armed and state.on_floor and state.can_attack()
				and state.cooldown_left(state.slot_ability(slot)) == 0):
			_bot_vault_step = 1
			_bot_vault_msec = now
			return PlayerState.BUTTON_JUMP
		return 0
	if not state.on_floor and _local_player.velocity.y < -2.0:
		_bot_vault_step = 2
		_bot_vault_msec = now
		_bot_vaults_pressed_in_air += 1
		if _verbose:
			print("[client] presses Vault in the air")
		_bot_vault_press = PlayerState.BUTTON_ABILITY_1 << slot
		return _bot_vault_press
	if now - _bot_vault_msec > 1500:
		_bot_vault_step = 0  # the jump didn't happen (e.g. staggered): next cycle
	return 0


## Bot: counts its Vault starts (a ground-only launch beginning, predicted).
func _bot_note_vault() -> void:
	var state := _local_player.state if _local_player else null
	if state == null:
		return
	var ability := state.current_ability(_local_player.params)
	var vaulting := ability != null and ability.launch_from_ground
	if vaulting and not _bot_was_vaulting:
		_bot_vaults_started += 1
		if _verbose:
			print("[client] vaults (on_floor=%s)" % state.on_floor)
	_bot_was_vaulting = vaulting


## Bot, on its own fight turn and in the ability phase: a ready self-buff
## (Bloodlust) is used as soon as the target is within BOT_BUFF_REACH, followed
## 0.4 s later by a hitting ability, so the buffed hits land while the target
## is close.
func _bot_self_buff_input(distance: float, t: float, cycle: int) -> int:
	# The follow-up waits out a light/heavy's windup, which a press would cancel
	# (animation canceling), so the bot's heavies still land.
	var in_windup := (_local_player.state.attack_cancel_phase(_local_player.params)
			== PlayerState.CANCEL_WINDUP)
	if _bot_followup_at > 0.0 and t >= _bot_followup_at and not in_windup:
		_bot_followup_at = -1.0
		return _bot_ability_button(cycle * 2 + 1, false)
	if distance > BOT_BUFF_REACH or _local_player.state.is_attacking():
		return 0
	var button := _bot_self_buff_button()
	if button != 0:
		_bot_followup_at = t + 0.4
	return button


## Bot Wing abilities (Z / C), at most one press of each ability per cycle, by
## role (_bot_wing_role, so it works for every class's Wings): a damage buff
## (Wingbeat Surge) as its attack turn starts, a burst around it (Gale Burst,
## Challenger's Roar) later in that turn, after its heavy, a
## guard (Ember Mantle, Unbowed) as its block turn starts (or a heal, Pyre
## Heart, if that's slotted and it's hurt), and a dive (Diving Strike, Meteor
## Drop) whenever the target is 3-7 m away before the circling phase. While a
## Rebirth is ready it only spends Ember above the Rebirth threshold, so it
## keeps a Rebirth for its next death (the decision the design asks players to
## make). turn_time: seconds into its attack turn (outside 0-2 = its block turn).
func _bot_wing_input(cycle: int, phase: float, turn_time: float, distance: float,
		inviting: bool) -> int:
	var state := _local_player.state
	if state.is_attacking() or state.dead:
		return 0
	if not _bot_wing_pressed.has("cycle") or _bot_wing_pressed["cycle"] != cycle:
		_bot_wing_pressed = {"cycle": cycle}
	var roles: Array[String] = []
	if distance >= 3.0 and distance <= 7.0:
		roles.append("dive")
	if phase < 4.0 and turn_time >= 0.0 and turn_time < 0.3:
		roles.append("offense")
	if phase < 4.0 and turn_time >= 1.0 and turn_time < 2.0:
		roles.append("burst")  # after its heavy (a press at once would replace it)
	var off_time := turn_time + 2.0 if turn_time < 0.0 else turn_time - 2.0
	# (Not while inviting a Husk's hit: Unbowed would refuse its knockback.)
	if phase < 4.0 and off_time >= 0.0 and off_time < 0.3 and not inviting:
		if _local_player.health < _local_player.max_health() * 0.8:
			roles.append("heal")
		roles.append("guard")
	var wanted: Array[String] = []
	var pool := state.wings(_local_player.params)
	for role in roles:
		for index in (pool.abilities.size() if pool else 0):
			var wing := pool.ability(index)
			if wing and _bot_wing_role(wing) == role:
				wanted.append(wing.id)
	for ability_id in wanted:
		if _bot_wing_pressed.has(ability_id):
			continue
		var slot := _bot_wing_slot(ability_id)
		if slot >= 0:
			_bot_wing_pressed[ability_id] = true
			return PlayerState.BUTTON_WING_1 << slot
	return 0


## Bot: what a Wing ability is for. "dive": it dashes or teleports (Diving
## Strike, Meteor Drop, Ashstep); "burst": it hits around you (Gale Burst, Challenger's Roar); "heal":
## its self-buff heals (Pyre Heart); "offense": its self-buff adds damage
## (Wingbeat Surge); "guard": any other self-buff (Ember Mantle, Unbowed).
func _bot_wing_role(wing: AbilityParams) -> String:
	if wing.moves_user():  # a dash or a teleport (Ashstep)
		return "dive"
	if wing.shape != AttackParams.SHAPE_NONE:
		return "burst"
	var defs := _local_player.params.statuses
	var buff := defs.get_def(defs.index_of(wing.self_status)) if not wing.self_status.is_empty() else null
	if buff and buff.heal_per_interval > 0.0:
		return "heal"
	if buff and buff.damage_dealt > 0.0:
		return "offense"
	return "guard"


## The Wing slot holding a ready, affordable Wing ability (one whose own
## condition holds: PlayerState.ability_ready_for), or -1. While a
## Rebirth is ready, affordable means Ember stays at the Rebirth threshold.
func _bot_wing_slot(ability_id: String) -> int:
	var state := _local_player.state
	var params := _local_player.params
	var pool := state.wings(params)
	for slot in PlayerState.WING_SLOTS:
		var index := state.wing_slot_ability(slot)
		var wing := pool.ability(index)
		if (wing == null or wing.id != ability_id or state.wing_cooldown_left(index) > 0
				or not state.ability_ready_for(wing, params)):
			continue  # (ability_ready_for: Shadow Swap waits for its decoy)
		var keep := state.rebirth_ember_needed(params) if state.can_rebirth(params) else 0.0
		if state.ember - state.ember_cost_of(wing) >= keep:
			return slot
	return -1


## Bot, before the circling phase: a ready projectile ability (Javelin Cast,
## Boomerang Axe) is thrown whenever the target is at least BOT_THROW_MIN
## meters away and within BOT_THROW_REACH of the projectile's reach. Returns its
## button, or 0.
func _bot_projectile_button(distance: float) -> int:
	var state := _local_player.state
	if distance < BOT_THROW_MIN or state.is_attacking() or state.dead:
		return 0
	var weapon := state.weapon(_local_player.params)
	for slot in PlayerState.ABILITY_SLOTS:
		var index := state.slot_ability(slot)
		var ability := weapon.ability(index)
		if ability == null or ability.projectile.is_empty() or state.cooldown_left(index) > 0:
			continue
		var kind := ProjectileParams.get_kind(ability.projectile)
		if kind and distance <= kind.reach() * BOT_THROW_REACH:
			return PlayerState.BUTTON_ABILITY_1 << slot
	return 0


## The slot of a ready ability with a self_status (Bloodlust), or 0.
func _bot_self_buff_button() -> int:
	var state := _local_player.state
	var weapon := state.weapon(_local_player.params)
	for slot in PlayerState.ABILITY_SLOTS:
		var index := state.slot_ability(slot)
		var ability := weapon.ability(index)
		if ability and not ability.self_status.is_empty() and state.cooldown_left(index) == 0:
			return PlayerState.BUTTON_ABILITY_1 << slot
	return 0
## Bot: makes sure this cycle's weapons are equipped with the focus weapon out
## (right after joining, or if the 7.6 s request was refused). At most one
## request every 0.5 s, and never mid-attack or mid-swap.
func _bot_sync_weapons(cycle: int) -> void:
	var now := Time.get_ticks_msec()
	if now < _bot_next_weapon_msec or not _local_player.state.can_change_loadout():
		return
	if _builds.bot_request_weapons(_builds.bot_weapons_for_cycle(cycle), _local_player.state.equipped):
		_bot_next_weapon_msec = now + 500


## "crag:1,husk:2" (sorted by kind; "none" when empty), for SUMMARY lines.
static func _kind_counts(counts: Dictionary[String, int]) -> String:
	var kinds := counts.keys()
	kinds.sort()
	var parts: PackedStringArray = []
	for kind: String in kinds:
		parts.append("%s:%d" % [kind, counts[kind]])
	return ",".join(parts) if not parts.is_empty() else "none"


## Skips the training dummy (stationary), so bots fight Husks and each other.
func _nearest_enemy(max_distance: float) -> Enemy:
	var nearest: Enemy
	var best := max_distance
	for enemy: Enemy in _enemies.get_children():
		var distance := enemy.global_position.distance_to(_local_player.global_position)
		if not enemy.dead and not enemy.params.stationary and distance < best:
			best = distance
			nearest = enemy
	return nearest


func _nearest_remote_player() -> Player:
	var nearest: Player
	var best := INF
	for player: Player in _players.get_children():
		if player.is_local:
			continue
		var distance := player.global_position.distance_to(_local_player.global_position)
		if distance < best:
			best = distance
			nearest = player
	return nearest


## `data`: NetCodec bytes of [players, enemies, skipped], with
## NetStrings.current() (the same table as the server's: built from its
## tuning). This client's own entry is Player.get_snapshot(), everyone else's
## Player.get_view_snapshot(). `skipped`: ids still in view whose entries this
## snapshot left out (a crowd rotating, Interest.pick): kept as they are.
@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _receive_snapshot(tick: int, data: PackedByteArray) -> void:
	var decoded: Variant = NetCodec.decode(data, NetStrings.current())
	if not decoded is Array or decoded.size() != 3:
		push_error("[client] snapshot %d didn't decode (%d bytes)" % [tick, data.size()])
		return
	_snapshots_received += 1
	var states: Array = decoded[0]
	var server_time := tick / float(Engine.physics_ticks_per_second)
	# Everyone else is drawn a little behind the server, on a steady clock.
	_render_clock.note_snapshot(server_time, Time.get_ticks_usec() / 1000000.0)
	var my_id := multiplayer.get_unique_id()
	var skipped := {}
	for id in (decoded[2] as PackedInt32Array):
		skipped[id] = true
	var seen := {}
	var arrived: Array[Node3D] = []  # spawned now: they may fade in (_fade_view)
	for state: Array in states:
		var peer_id: int = state[0]
		seen[peer_id] = true
		var player := _players.get_node_or_null(str(peer_id)) as Player
		if player == null:
			player = _spawn_client_player(peer_id, peer_id == my_id, state[1])
			if not player.is_local:
				arrived.append(player)
		var health: Vector2  # (health, max health)
		if player.is_local:
			player.client_receive_ack(state[1], state[2], state[3], state[4])
			health = state[5]
		else:
			player.push_snapshot(server_time, state[1], state[2])
			health = state[3]
		# Whatever base the client knows, the drawn max is the server's.
		player.bonus_max_health += health.y - player.max_health()
		player.set_health(health.x)
	# Missing from both lists: it left, or it's out of view (interest
	# management): either way it's dropped here (left to fade out as a ghost)
	# and spawned fresh if it comes back. Skipped: still in view, drawn on
	# from what it has.
	var departed: Array[Node3D] = []
	for player: Player in _players.get_children():
		if skipped.has(player.peer_id):
			_skipped_kept += 1
		elif not seen.has(player.peer_id):
			if _verbose:
				print("[client] peer %d left or out of view" % player.peer_id)
			_out_of_view += 1
			_departed_seen[player.peer_id] = _departed_seen.get(player.peer_id, 0.0) + player.distance_seen
			_players.remove_child(player)
			departed.append(player)
			if _net_feel:
				_net_feel.forget(player.peer_id)
	_receive_enemy_states(server_time, decoded[1], skipped, arrived, departed)
	_fade_view(arrived, departed)


## Enemy snapshot entries: Enemy.get_snapshot(). `skipped`: ids kept as they are.
## `arrived` / `departed`: enemies spawned now / dropped now are added (they
## may fade, _fade_view).
func _receive_enemy_states(server_time: float, enemy_states: Array, skipped: Dictionary,
		arrived: Array[Node3D], departed: Array[Node3D]) -> void:
	var seen := {}
	for state: Array in enemy_states:
		var enemy_id: int = state[0]
		seen[enemy_id] = true
		var enemy := _enemies.get_node_or_null(str(enemy_id)) as Enemy
		if enemy == null:
			enemy = ENEMY_SCENE.instantiate()
			enemy.enemy_id = enemy_id
			enemy.name = str(enemy_id)
			enemy.kind = state[1]
			enemy.placed_gear_score = placed_gear_score(enemy_id)
			enemy.title = placed_name(enemy_id)
			enemy.position = state[2]
			enemy.glide = RemoteGlide.new(_remote_smoothing, _remote_snap_distance)
			_enemies.add_child(enemy)
			arrived.append(enemy)
		enemy.push_snapshot(server_time, state[2], state[3], state[4], state[5], state[7])
		enemy.max_health = state[9] if state.size() > 9 else enemy.params.max_health
		enemy.set_health(state[6])
		enemy.set_statuses(state[8])
	for enemy: Enemy in _enemies.get_children():
		if skipped.has(enemy.enemy_id):
			_skipped_kept += 1
		elif not seen.has(enemy.enemy_id):
			_out_of_view += 1
			_enemies.remove_child(enemy)
			departed.append(enemy)
			if _net_feel:
				_net_feel.forget(enemy.enemy_id)


## Client, after a snapshot: the bodies that came into view fade in and the
## ones that left fade out as ghosts (ViewFade.fades: not on joining, not
## after the local player's own respawn or teleport, not for a body near it);
## the rest appear or are freed at once. A ghost of a body coming back is
## replaced, its fade carried on from where it was (no flicker). Drawing only.
func _fade_view(arrived: Array[Node3D], departed: Array[Node3D]) -> void:
	var here := _local_player.global_position if _local_player else Vector3.INF
	var jump := here.distance_to(_fade_anchor) if _fade_anchor.is_finite() and here.is_finite() else INF
	var first := not _fade_anchor.is_finite()
	_fade_anchor = here
	for body: Node3D in arrived:
		var ghost := _ghosts.get_node_or_null(_ghost_name(body)) as Node3D
		var from := 0.0
		if ghost:
			var ghost_fade: ViewFade = ghost.get("view_fade")
			from = ghost_fade.progress if ghost_fade else 0.0
			_ghosts.remove_child(ghost)
			ghost.queue_free()
		var distance := _flat_distance(body.position, here)
		var fades := ViewFade.fades(_view_fade_in, first, jump, _view_fade_jump, distance,
				_view_fade_near)
		if fades:
			body.set("view_fade", ViewFade.fading_in(_view_fade_in, from))
		if _verbose and not first:
			print("[client] %s in view at %.0f m: %s (frame %d)" % [_ghost_name(body), distance,
					"fades in" if fades else "at once", Time.get_ticks_msec() / 250])
	for body: Node3D in departed:
		var distance := _flat_distance(body.position, here)
		var fades := ViewFade.fades(_view_fade_out, first, jump, _view_fade_jump, distance,
				_view_fade_near)
		if _verbose:
			print("[client] %s out of view at %.0f m: %s (frame %d)" % [_ghost_name(body), distance,
					"fades out" if fades else "at once", Time.get_ticks_msec() / 250])
		if fades:
			var fade: ViewFade = body.get("view_fade")
			body.set("view_fade", ViewFade.fading_out(_view_fade_out,
					fade.progress if fade else 1.0))
			var old := _ghosts.get_node_or_null(_ghost_name(body))
			if old:
				_ghosts.remove_child(old)
				old.queue_free()
			body.name = _ghost_name(body)
			_ghosts.add_child(body)
		else:
			body.queue_free()


## A ghost's node name under World/Ghosts: never a live body's id.
static func _ghost_name(body: Node3D) -> String:
	var player := body as Player
	return "player_%d" % player.peer_id if player else "enemy_%d" % (body as Enemy).enemy_id


## Horizontal metres between two positions (World/Players, World/Enemies and
## World/Ghosts sit at the origin, so a body's position is its global one, in
## the tree or not).
static func _flat_distance(a: Vector3, b: Vector3) -> float:
	if not a.is_finite() or not b.is_finite():
		return INF
	return Vector2(a.x - b.x, a.z - b.z).length()


## Client, each frame after drawing: fades move on; a body faded in drops
## its fade, a ghost faded out is freed. Ghosts keep drawing their last pose
## (Player/Enemy.interpolate: on through their last samples, a moment past
## them by SnapshotGap, then held).
func _step_view_fades(delta: float) -> void:
	for container: Node3D in [_players, _enemies]:
		for body: Node3D in container.get_children():
			var fade: ViewFade = body.get("view_fade")
			if fade:
				fade.step(delta)
				if fade.shown():
					body.set("view_fade", null)
	for ghost: Node3D in _ghosts.get_children():
		if ghost.is_queued_for_deletion():
			continue
		var player := ghost as Player
		if player:
			player.interpolate(_render_time, _extrapolate_max, _extrapolate_max_speed)
		else:
			(ghost as Enemy).interpolate(_render_time, _extrapolate_max, _extrapolate_max_speed)
		var fade: ViewFade = ghost.get("view_fade")
		if fade == null or fade.gone():
			_ghosts.remove_child(ghost)
			ghost.queue_free()
		else:
			fade.step(delta)


## Counters, the bot's reads and the respawn banner take the hit on arrival;
## only its drawing (number, flash, label) may wait for the render clock to
## reach `hit_tick` when someone else landed it (HitDisplayQueue).
@rpc("authority", "call_remote", "reliable")
func _receive_hit(attacker_id: int, target_id: int, damage: float, result: int,
		hit_tick: int) -> void:
	var my_id := multiplayer.get_unique_id()
	_hits_received += 1
	if _bot and result == HIT_DEFEATED and attacker_id == my_id and target_id > 0:
		_bot_player_kills += 1
	if (_bot and result in [HIT_BLOCKED, HIT_GUARD_BROKEN]
			and (target_id == my_id and attacker_id == _bot_duel_partner
			or attacker_id == my_id and target_id == _bot_duel_partner)):
		_bot_duel_guard_hit = true
	if _bot and result == HIT_STATUS_DAMAGE and target_id == my_id:
		_bot_seen_dot = true
	if result in [HIT_DAMAGED, HIT_CRITICAL, HIT_UNSHAKEN, HIT_DEFEATED, HIT_GUARD_BROKEN]:
		if attacker_id == my_id:
			_hits_landed += 1
		if target_id == my_id:
			_hits_taken += 1
			if result == HIT_DEFEATED and _local_player:
				var respawn_seconds := _local_player.params.respawn_ticks / float(Engine.physics_ticks_per_second)
				_respawn_at_msec = Time.get_ticks_msec() + roundi(respawn_seconds * 1000.0)
	if HitDisplayQueue.show_on_arrival(attacker_id, my_id, _hit_display_sync, hit_tick,
			render_tick(), _hit_display_max_delay):
		_show_hit(attacker_id, target_id, damage, result, false)
	else:
		_hit_display.add(attacker_id, target_id, damage, result, hit_tick)
		_hits_held += 1


## Client: draws a hit on its target (the DPS readout counts the local
## player's own); a target gone by now (left, out of view) is skipped.
func _show_hit(attacker_id: int, target_id: int, damage: float, result: int, held: bool) -> void:
	var container := _enemies if target_id < 0 else _players
	var target := container.get_node_or_null(str(target_id))
	if target == null or target.is_queued_for_deletion():
		if held:
			_hits_dropped_held += 1
			if _verbose:
				print("[client] held hit %d -> %d dropped: target gone" % [attacker_id, target_id])
		else:
			_hits_dropped += 1
		return
	_hits_shown += 1
	target.show_hit(damage, result)
	Sfx.hit(attacker_id, target, result)
	if target_id < 0 and attacker_id == multiplayer.get_unique_id():
		(target as Enemy).record_my_damage(damage, result)


## Client, each frame after the render clock moved: shows the held hits whose
## tick it reached (or that waited hit_display_max_delay).
func _show_due_hits(delta: float) -> void:
	if _hit_display.size() == 0:
		return
	for entry in _hit_display.take_due(render_tick(), delta, _hit_display_max_delay):
		if render_tick() < entry.tick:
			_hits_capped += 1
		var ms := roundi(entry.waited * 1000.0)
		_hit_delay_total_ms += ms
		_hit_delay_max_ms = maxi(_hit_delay_max_ms, ms)
		_show_hit(entry.attacker_id, entry.target_id, entry.damage, entry.result, true)


func _spawn_client_player(peer_id: int, local: bool, pos: Vector3) -> Player:
	var player: Player = PLAYER_SCENE.instantiate()
	player.name = str(peer_id)
	player.peer_id = peer_id
	player.is_local = local
	player.position = pos
	var accounts := get_node_or_null("../Accounts") as AccountService
	if accounts:
		player.body = accounts.body_of(peer_id)
	if not local:
		player.glide = RemoteGlide.new(_remote_smoothing, _remote_snap_distance)
	_players.add_child(player)
	if local:
		_local_player = player
		_joined_msec = Time.get_ticks_msec()
		player.projectile_released.connect(_projectiles.client_fire)
	else:
		print("[client %d] sees peer %d (body %s)" % [multiplayer.get_unique_id(), peer_id,
				player.body if not player.body.is_empty() else "default"])
	return player


func _update_hud() -> void:
	# What it shows only changes with a physics tick: a screen faster than that
	# would rebuild the same texts.
	var tick := Engine.get_physics_frames()
	if _hud == null or tick == _hud_tick:
		return
	_hud_tick = tick
	var lines := PackedStringArray([
		"Peer %d   Players: %d   Ping: %d ms   FPS: %d" % [
				multiplayer.get_unique_id(), _players.get_child_count(), Net.get_ping_ms(),
				roundi(Engine.get_frames_per_second())],
		"Snapshots: %d   Prediction corrections: %d" % [
				_snapshots_received, _local_player.corrections if _local_player else 0],
		"Hits landed: %d   Hits taken: %d   F3: hitboxes %s" % [
				_hits_landed, _hits_taken, "on" if Player.show_hitboxes else "off"],
	])
	if _bot:
		lines.append("BOT MODE")
	_hud.set_info("\n".join(lines))
	if _local_player:
		_hud.set_health(_local_player.health, _local_player.max_health())
		_hud.set_stamina(_local_player.state.stamina, _local_player.state.max_stamina(_local_player.params))
		var banner := ""
		if _local_player.state.is_rebirthing():
			var rebirth_seconds := ceili(_local_player.state.rebirth_left
					/ float(Engine.physics_ticks_per_second))
			banner = "Rebirth\nRising from the ashes in %d" % rebirth_seconds
		elif _local_player.state.dead:
			var seconds_left := maxi(0, ceili((_respawn_at_msec - Time.get_ticks_msec()) / 1000.0))
			banner = "Defeated\nRespawning in %d" % seconds_left
		_hud.set_banner(banner)
		_update_loadout_hud()
		_update_wing_hud()
		_update_status_hud()


## The ability bar and weapon line, from the local player's predicted state.
func _update_loadout_hud() -> void:
	var state := _local_player.state
	var params := _local_player.params
	var weapon := state.weapon(params)
	var other := ""
	if state.weapons.size() >= PlayerState.WEAPON_SLOTS:
		other = params.weapon(state.weapons[1 - state.equipped]).display_name
	_hud.set_weapons(weapon.display_name, other, state.is_swapping())
	# Magazine (Throwing Knives): progress of the reload (empty) or refill.
	var shots := state.ammo_left(params)
	var timer := state.ammo_timer[state.equipped]
	var full_wait := weapon.reload_ticks if shots == 0 else weapon.refill_ticks
	_hud.set_ammo(shots, weapon.ammo,
			1.0 - float(timer) / full_wait if timer > 0 and full_wait > 0 else -1.0, shots == 0)
	var tps := float(Engine.physics_ticks_per_second)
	for slot in PlayerState.ABILITY_SLOTS:
		var ability := weapon.ability(state.slot_ability(slot))
		if ability == null:
			_hud.set_ability(slot, "", 0.0, 0.0)
			continue
		var left := state.cooldown_left(state.slot_ability(slot))
		_hud.set_ability(slot, ability.display_name,
				left / float(maxi(1, ability.cooldown_ticks)), left / tps)


## The Wing slots, Ember bar and Rebirth line, from the local player's
## predicted state.
func _update_wing_hud() -> void:
	var state := _local_player.state
	var params := _local_player.params
	var tps := float(Engine.physics_ticks_per_second)
	var pool := state.wings(params)
	for slot in PlayerState.WING_SLOTS:
		var index := state.wing_slot_ability(slot)
		var wing := pool.ability(index)
		if wing == null:
			_hud.set_wing(slot, "", 0.0, 0.0, 0.0, false)
			continue
		var left := state.wing_cooldown_left(index)
		var charges := state.wing_charges(index)
		_hud.set_wing(slot, wing.display_name, left / float(maxi(1, wing.cooldown_ticks)), left / tps,
				state.ember_cost_of(wing), state.can_afford(wing), charges.x, charges.y)
	var ward := _local_ember_ward()
	var needed := maxf(0.0, state.rebirth_ember_needed(params) - ward)
	var rebirth := ""
	if state.is_rebirthing():
		rebirth = "Rebirthing..."
	elif state.rebirth_cooldown > 0:
		var seconds := ceili(state.rebirth_cooldown / tps)
		@warning_ignore("integer_division")
		rebirth = "Rebirth in %d:%02d" % [seconds / 60, seconds % 60]
	elif state.ember >= needed:
		rebirth = "Rebirth ready"
	else:
		rebirth = "Rebirth needs %d Ember" % roundi(needed)
	if state.rebirth_charges > 0:
		rebirth += "  (+%d extra)" % state.rebirth_charges
	_hud.set_ember(state.ember, state.ember_cap(params), needed,
			rebirth, state.can_rebirth(params, ward))


## Client: the Ember Ward perk's discount on the local player's worn gear (the
## server applies it; the HUD shows the lower threshold).
func _local_ember_ward() -> float:
	if loot == null:
		return 0.0
	for item: Item in loot.equipment.items.values():
		if item.perk == "ember_ward":
			var perk := PerkDefs.current().get_perk("ember_ward")
			return perk.amount if perk else 0.0
	return 0.0


## The status row, from the local player's predicted state.
func _update_status_hud() -> void:
	var defs := _local_player.params.statuses
	var tps := float(Engine.physics_ticks_per_second)
	var entries: Array = []
	for e in _local_player.state.statuses.entries:
		var def := defs.get_def(e.status)
		if def:
			entries.append([def.display_name, e.stacks, e.ticks_left / tps, def.is_debuff()])
	_hud.set_statuses(entries)
	_hud.set_blind(_local_player.state.statuses.blind_amount(defs))


## Debug: with --screenshot-dir=PATH, saves this game window's image every 0.25 s
## (game pixels only, not the desktop), for checking visuals without a person.
func _maybe_save_screenshot() -> void:
	var dir := LaunchArgs.get_value("screenshot-dir")
	if dir.is_empty() or _local_player == null:
		return
	var slot := Time.get_ticks_msec() / 250
	if slot == _last_screenshot_slot:
		return
	_last_screenshot_slot = slot
	var image := get_viewport().get_texture().get_image()
	image.save_png(dir.path_join("frame_%04d.png" % slot))


func _describe_players() -> String:
	var parts := PackedStringArray()
	for player: Player in _players.get_children():
		var p := player.global_position
		parts.append("%s%d@(%.1f, %.1f)" % ["*" if player.is_local else "", player.peer_id, p.x, p.z])
	return "[client %d] %s" % [multiplayer.get_unique_id(), "  ".join(parts)]


## Printed when the process exits via --quit-after; used by tools/smoke_test.ps1.
## Party size for the client summary (PartySystem.summary_members), taken a second before `--quit-after` ends
## (Main._quit_after); -1 = not taken, use the current size.
var _summary_party_members := -1


func sample_summary_party() -> void:
	if party:
		_summary_party_members = party.summary_members()


func print_summary() -> void:
	if multiplayer.is_server():
		print("SUMMARY server players=%d ticks=%d hits=%d deaths=%d respawns=%d blocks=%d guard_breaks=%d" % [
				_players.get_child_count(), _tick, _hits, _deaths, _respawns, _blocks, _guard_breaks])
		var switches := 0
		for enemy: Enemy in _enemies.get_children():
			switches += enemy.brain.target_switches
		print("SUMMARY enemies count=%d enemy_hits=%d enemy_damaged=%d enemy_kills=%d target_switches=%d taunts=%d heal_threat=%d" % [
				_enemies.get_child_count(), _enemy_hits, _enemy_damaged, _enemy_kills, switches,
				_taunts, _heal_threat])
		var spawned: Dictionary[String, int] = {}
		var fall_resets := 0
		var flees := 0
		var corners := 0
		for enemy: Enemy in _enemies.get_children():
			spawned[enemy.kind] = spawned.get(enemy.kind, 0) + 1
			fall_resets += enemy.fall_resets
			flees += enemy.brain.flees
			corners += enemy.brain.corners
		print("SUMMARY enemy_kinds spawned=%s kills=%s camp_alerts=%d %s fall_resets=%d enemy_zone_casts=%d boss_phases=%d boss_adds=%d boss_adds_removed=%d boss_shield_blocked=%d boss_shields_broken=%d boss_heat_burns=%d boss_heat_damage=%.0f flees=%d cornered=%d" % [
				_kind_counts(spawned), _kind_counts(_kills_by_kind), _camp_alerts,
				_projectiles.enemy_summary(), fall_resets, _enemy_zone_casts, _boss_phases_fired,
				_boss_adds_spawned, _boss_adds_removed, _boss_shield_blocked, _boss_shields_broken,
				_boss_heat_burns, _boss_heat_damage,
				flees, corners])
		print("SUMMARY loot_carry applied=%d removed=%d" % [_carry_applied, _carry_removed])
		enemy_navigation.print_summary()
		print("SUMMARY party formed=%d parties=%d pvp_hits=%d ally_hits_ignored=%d shield_wall_covers=%d town_pvp_refused=%d" % [
				party.rules.formed_count, party.rules.party_count(), _pvp_hits, _ally_hits_ignored,
				_shield_wall_covers, _town_pvp_refused])
		print("SUMMARY abilities uses=%d ability_hits=%d parries=%d swaps=%d builds=%d builds_refused=%d line_pokes=%d light_chains=%d light_finishers=%d" % [
				_ability_uses, _ability_hits, _parries, _swaps, _builds.accepted, _builds.rejected,
				_line_pokes, _light_chains, _light_finishers])
		print("SUMMARY statuses applied=%d on_enemies=%d self_buffs=%d dot_ticks=%d dot_damage=%d ally_refused=%d ally_applied=%d" % [
				_statuses_applied, _statuses_on_enemies, _self_buffs, _status_ticks,
				roundi(_status_damage), _ally_statuses_refused, _ally_statuses_applied])
		_print_force_summary()
		_print_ember_summary()
		_print_juggernaut_summary()
		wing_lights.print_summary()
		print("SUMMARY wing_gates landed=%d torn=%d closed=%d gaps=%d last_cores=%d finished=%d" % [
				_wing_gate_events.get(BossWingGates.LANDED, 0), _wing_gate_events.get(BossWingGates.TORN, 0),
				_wing_gate_events.get(BossWingGates.WARD_CLOSED, 0), _wing_gate_events.get(BossWingGates.GAP, 0),
				_wing_gate_events.get(BossWingGates.LAST_CORES, 0), _wing_gate_events.get(BossWingGates.FINISHED, 0)])
		zones.print_summary()
		_projectiles.print_summary()
		loot.print_summary()
		tradeskills.print_summary()
		progression.print_summary()
		quests.print_summary()
		journal.print_summary()
		gathering.print_summary()
		crafting.print_summary()
		fishing.print_summary()
		npcs.print_summary()
		recall.print_summary()
		interact.print_summary()
		defend.print_summary()
		trade.print_summary()
		saves.print_summary()
		print("SUMMARY gear_combat gear_crits=%d armored_hits=%d armor_stopped=%d" % [
				_gear_crits, _armored_hits, roundi(_armor_stopped)])
		var perk_parts := PackedStringArray()
		for id in PerkDefs.IMPLEMENTED:
			perk_parts.append("%s=%d" % [id, _perk_triggers.get(id, 0)])
		print("SUMMARY perks %s splinter_damage=%d ashen_healed=%d kindling_ember=%d" % [
				" ".join(perk_parts), roundi(_perk_amounts.get("splinters", 0.0)),
				roundi(_perk_amounts.get("ashen_step", 0.0)),
				roundi(_perk_amounts.get("kindling", 0.0))])
		print("SUMMARY net snapshots_sent=%d bytes_avg=%d bytes_max=%d own_entry_max=%d other_entry_max=%d enemy_entry_max=%d hidden_players=%d hidden_enemies=%d rotated=%d skipped=%d longest_wait=%d events_sent=%d events_culled=%d" % [
				_snapshots_sent, _snapshot_bytes / maxi(1, _snapshots_sent), _snapshot_bytes_max,
				_entry_bytes_max[0], _entry_bytes_max[1], _entry_bytes_max[2],
				_hidden_players, _hidden_enemies, _rotated_snapshots, _skipped_entries,
				_interest.longest_wait, _events_sent, _events_culled])
		print("SUMMARY inputs starved_ticks=%d lost=%d dropped=%d queue_max=%d" % [
				_input_starved, _input_lost, _input_dropped, _input_queue_max])
		print("SUMMARY lag_comp enabled=%s rewound_tests=%d rewind_ticks_avg=%.1f rewind_ticks_max=%d saved_hits=%d" % [
				_lag_comp, _lag_rewound_tests, _lag_rewind_ticks / maxf(1.0, _lag_rewound_tests),
				_lag_rewind_ticks_max, _lag_saved_hits])
		print("SUMMARY melee_walls enabled=%s tests=%d rays=%d blocked=%d" % [
				MeleeWalls.tuned().enabled, _wall_tests, _wall_rays, _walls_blocked])
		return
	_projectiles.print_client_summary()
	loot.print_client_summary()
	tradeskills.print_client_summary()
	progression.print_client_summary()
	quests.print_client_summary()
	journal.print_client_summary()
	gathering.print_client_summary()
	crafting.print_client_summary()
	fishing.print_client_summary()
	npcs.print_client_summary()
	recall.print_client_summary()
	interact.print_client_summary()
	defend.print_client_summary()
	trade.print_client_summary()
	if _local_player:
		print("SUMMARY client=%d snapshots=%d corrections=%d dodges=%d air_dodges=%d attacks=%d hits_landed=%d abilities=%d swaps=%d" % [
				multiplayer.get_unique_id(), _snapshots_received, _local_player.corrections,
				_local_player.dodges, _local_player.air_dodges, _local_player.attacks, _hits_landed,
				_local_player.abilities_used, _local_player.swaps])
		print("SUMMARY client=%d party_members=%d air_jumps=%d" % [
				multiplayer.get_unique_id(),
				_summary_party_members if _summary_party_members >= 0 else party.summary_members(),
				_local_player.air_jumps])
		if _bot:
			print("SUMMARY client=%d vaults pressed_in_air=%d started=%d" % [
					multiplayer.get_unique_id(), _bot_vaults_pressed_in_air, _bot_vaults_started])
	var seen := _departed_seen.duplicate()
	for player: Player in _players.get_children():
		if not player.is_local:
			seen[player.peer_id] = seen.get(player.peer_id, 0.0) + player.distance_seen
	if _net_feel:
		print("SUMMARY client=%d net_feel %s clock_extra_ms=%d correction_max=%.2f server_moves=%d hair=%d" % [
				multiplayer.get_unique_id(), _net_feel.summary(), roundi(_render_clock.extra() * 1000.0),
				_local_player.worst_correction if _local_player else 0.0,
				_local_player.expected_corrections if _local_player else 0,
				_local_player.hair_corrections if _local_player else 0])
	print("SUMMARY client=%d out_of_view=%d skipped_kept=%d" % [multiplayer.get_unique_id(),
			_out_of_view, _skipped_kept])
	print("SUMMARY client=%d hit_display sync=%s hits_received=%d hits_shown=%d held=%d capped=%d dropped=%d dropped_held=%d pending=%d hit_delay_avg_ms=%d hit_delay_max_ms=%d" % [
			multiplayer.get_unique_id(), "on" if _hit_display_sync else "off", _hits_received,
			_hits_shown, _hits_held, _hits_capped, _hits_dropped, _hits_dropped_held,
			_hit_display.size(),
			roundi(_hit_delay_total_ms / maxf(1.0, _hits_held - _hit_display.size())),
			_hit_delay_max_ms])
	for peer_id: int in seen:
		print("SUMMARY client=%d remote=%d moved=%.1f" % [
				multiplayer.get_unique_id(), peer_id, seen[peer_id]])
