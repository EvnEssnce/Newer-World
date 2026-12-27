# Newer World

Small online action RPG (10–50 players per server) with combat, gathering, crafting and
loot modeled on New World: Aeternum, using low-poly art. Godot 4.7, GDScript. The project
brief, build order and outstanding work are in `PROGRESS.md`.

**Start every session by reading this file and `PROGRESS.md`. Don't re-explore the
codebase.** Update `PROGRESS.md` at the end of every session.

## Rules

- **Server-authoritative.** The server decides movement, hits, loot, inventory, crafting.
  Clients send inputs and predict only their own movement. Never let a client tell the
  server an outcome ("I hit X", "I picked up Y").
- **Tuning values go in `data/*.cfg`, never in code.** Damage, timings, speeds, costs,
  drop rates, respawn timers. Read them with `Tuning.get_value(file, section, key)`.
  Every value gets a comment saying what it does and its units. The developer edits
  these files directly to tune game feel.
- **Persistence goes through one module** (`game/persistence/persistence.gd`). SQLite in
  dev (the godot-sqlite GDExtension in `addons/`), Postgres later. Nothing else touches the
  database or writes SQL. Schema changes are new entries appended to
  `Persistence.MIGRATIONS`, never edits to shipped ones.
- **Tests** for systems that don't depend on feel: loot rolls, damage formulas, crafting
  outputs, inventory rules, stamina/dodge rules. Combat feel is playtested by hand. Tests
  use a small in-repo runner (`tests/framework/`), not GUT: extend `TestCase`, put
  `test_*` methods in `tests/test_*.gd`, and build params by hand instead of reading
  `data/` so tuning edits don't break tests.
- **Keep game logic separate from physics where possible** (like `PlayerState`), so it
  can be unit tested without a scene.
- **Original names, art and UI.** Mechanics can be borrowed from New World; names,
  item names, art and UI layouts can't.
- One testable goal per session. Keep sessions focused (the developer is on Claude Pro).

## Layout

```
project.godot        Autoloads: Tuning, Net. Main scene: game/main.tscn. 60 physics ticks/s.
core/
  tuning.gd          Autoload. Loads every res://data/*.cfg (an exported server: data/ beside its
                     binary wins file by file, `data_paths`, pure, tested; `--data-dir=`);
                     the server sends its values to clients.
  net.gd             Autoload. ENet server/client setup, connection signals, ping.
  launch_args.gd     Command-line flags (after "--").
  perf_stats.gd      PerfStats: `--perf-log`'s frame totals (average ms/FPS, frames past
                     60 fps) for its SUMMARY perf line. Pure, unit tested.
  code_version.gd    CodeVersion: a hash of the code files (not data/), or the one an export
                     packed in (code_version.txt). Unit tested. version_check.gd: VersionCheck
                     (/root/Main/VersionCheck), refuses a client on other code; see "Networking model".
  net_codec.gd       NetCodec: compact, lossless binary encoding for snapshots. Unit tested.
                     net_strings.gd: NetStrings, its string table (weapon/class/enemy ids
                     from the data file names; `current()` follows Tuning.version).
  position_history.gd  PositionHistory: a body's recent positions per tick (lag compensation). Pure.
  interest.gd        Interest: which players/enemies each client has in view (radius with
                     hysteresis, always-visible ids), which ride a snapshot when a crowd
                     doesn't fit one packet (`pick`: rotation), and which clients
                     get a reliable gameplay event (`event_recipients`; `late_recipients`:
                     zones catching up a client). Pure, unit tested.
  correction_smoothing.gd  CorrectionSmoothing: the local player's drawn offset after a correction. Pure.
  snapshot_gap.gd    SnapshotGap: a remote body past its newest sample carries on at its last
                     velocity for `[client] extrapolate_max` s (a skipped or lost snapshot); its
                     swing carries on too (`attack_tick`). Pure.
  render_clock.gd    RenderClock: the server time others are drawn at (see "Remote players"). Pure.
  remote_glide.gd    RemoteGlide: eases a remote body to its true place after a snapshot gap. Pure.
  net_feel.gd        NetFeel: a bot's count of what a player would see as lag (`SUMMARY
                     client=N net_feel`). Pure. All three unit tested.
  camera_clamp.gd    CameraClamp: how far the camera may sit along its arm so it stays above the
                     terrain's exact heights and any water (camera.cfg [clearance]);
                     `Player._place_camera` runs it every frame after the spring arm. Pure, unit tested.
  input_actions.gd   Key bindings, registered in code: KEY_BINDINGS (defaults), ACTION_NAMES,
                     the player's overrides on top (`register`, `apply`, `version`); rebinding
                     rules (`merged`, `assign`: a taken key swaps, 1-9 and Esc refused,
                     `overrides_of`; pure, unit tested). `key_label(action)` = the bound key:
                     every hint that names a key uses it. Left/right click (attack, block) fixed;
                     Mouse 4/5 bind like keys (`mouse_code`: 2^32 + button, `BINDABLE_MOUSE`).
                     `release_key`: the key pressed to rebind is released from `Input` for the
                     actions it had, so polled actions never see it. `key_token(action)` /
                     `fill_keys(text)`: the server writes `{key:<action>}` in a notice and the
                     client shows its own key (LootHud feed lines, PartyHud notices). An action
                     with `[]` in KEY_BINDINGS has no default key (`is_optional`: the minimap
                     zoom keys; `clear_key`: right click clears either of its keys).
  aim_hold.gd        AimHold: aimed-zone abilities cast on key release (hold = marker). Pure.
game/
  main.gd/.tscn      Entry point: server or client. Adds World at /root/Main/World.
  maps/              The levels (see "Maps"): game_map.gd (GameMap: World/Map, the map
                     data/world.cfg names; marker groups, snapping, spawn points),
                     test_map.tscn (60 x 60 m, the smoke test's), ashvale.tscn (the zone,
                     the 800 x 800 m world, Ashvale its south), terrain.gd + terrain_shape.gd (TerrainShape:
                     heights, the exact collision surface, colours, water beds, stream
                     channels and their fine cells; pure, unit tested), water.gd (MapWater:
                     the ponds' and streams' surfaces and plants, visual only; prewarms
                     water.gdshader) + water_meshes.gd (WaterMeshes: surface over the
                     ground below the water, depth tint, reeds and lily pads; unit tested),
                     water_level.gd (WaterLevel: drawing at the water surface, wading
                     rules; pure, tested) + wading_splashes.gd (WadingSplashes: ripples),
                     decor.gd + decor_scatter.gd (seeded trees/rocks; pure part tested;
                     drawn in cells, decor_cells.gd: DecorCells, pure, tested),
                     graphics_quality.gd (GraphicsQuality: the lighting look and
                     Low/Medium/High presets on the map's environment, sun and viewport,
                     SDFGI on High (G1g); client only; `resolve` pure, tested; see "Maps"),
                     terrain_weights.gd (TerrainWeights: the ground's six texture layer
                     weights per vertex and their mesh encoding; pure, tested) +
                     terrain_textures.gd (TerrainTextures: the ground's texture material,
                     client only) + terrain.gdshader (see "Maps", "Terrain textures"),
                     grass.gd (MapGrass: grass tufts near the camera, client only,
                     chunks on worker threads) + grass_scatter.gd (GrassScatter: a
                     chunk's seeded tufts from the ground's grass weight; pure, tested)
                     + grass.gdshader (wind, fade) (see "Maps", "Grass"),
                     model_textures.gd (ModelTextures: the code-built models' material,
                     texture slots, the trees' sway; client only; `resolve`/`sway_weight`
                     pure, tested) + model.gdshader / model_sway.gdshader (both
                     model.gdshaderinc) (see "Maps", "Model textures"),
                     decor_meshes.gd (DecorMeshes: the procedural low-poly tree and rock
                     models, visual only; unit tested), mesh_builder.gd (MeshBuilder:
                     flat-shaded tris/quads/boxes with a colour each, for models built in
                     code), building_meshes.gd (BuildingMeshes: the town houses; unit
                     tested), blockout_building.gd (a box collider drawn as a
                     BuildingMeshes house), prop_meshes.gd (PropMeshes: braziers and
                     their fire, standing stones, ruin walls/pillars, crates, barrels,
                     fences, stalls; unit tested) + map_prop.gd (MapProp: a box collider
                     (ruin walls/pillars: fitted, `colliders`/`hulls`) + the model of
                     `kind`), region_rules.gd (RegionRules: a map's regions from
                     data/regions.cfg, `region_at`, the banner's border margin, markers'
                     default gear score, validate(); pure, unit tested;
                     `GameMap.regions()`), region_mood.gd (RegionMood: a region's
                     sun/sky/fog blended across borders and eased; pure, unit tested)
                     + region_mood_driver.gd (RegionMoodDriver, World/Map/RegionMood,
                     client only: puts it on the environment and sun), palisade.gd
                     (Palisade: the town wall and its gatehouses, colliders + one
                     procedural mesh; openings/gate colliders unit tested; @tool).
  world/world.gd     Server sim loop, snapshots, hit resolution; client input sending,
                     prediction, interpolation, hit display; test bot.
  world/wing_lights.gd       WingLights: braziers/mirrors a Wing ability lights (pure, tested);
                             wing_light_system.gd: World/WingLights (`_receive_lights`);
                             wing_light_visual.gd: their placeholder look.
  world/build_service.gd  World/Builds node: class/weapon/mastery/Wing requests (RPCs), validation.
  player/player.gd   One player; server/local/remote roles (see below), health, visuals
                     (incl. placeholder wings, the Rebirth fire and the Juggernaut
                     weapons, built in code: `_build_halberd_greataxe`,
                     `_build_hammer_model`/`_show_hammer`).
  player/character_model.gd  CharacterModel: the rigged body (client; see "Player model").
  player/tool_meshes.gd      ToolMeshes: the gathering tools (axe, pickaxe, sickle; MeshBuilder,
                             HILT grip), held while a gathering clip plays. Unit tested.
  player/player_animation.gd PlayerAnimation: which clip and where in it, from the drawn
                             state (data/animations.cfg): legs vs upper-body overlay,
                             the leap pose. Pure, unit tested.
  player/player_movement.gd  Shared deterministic sim step: PlayerState + physics.
  player/player_state.gd     Stamina, dodge, attacks, abilities, cooldowns, weapon swap,
                             stagger, death, facing, Wing abilities, Ember, Rebirth.
                             Pure logic, unit tested.
  player/health_regen.gd     HealthRegen: out-of-combat regen (combat.cfg [health_regen]:
                             after `delay` s with combat_ticks 0, a fraction of max health/s ×
                             `health_regen_pct` gear and statuses' `health_regen`). Server
                             only (`World._regen_health`). Pure, unit tested.
  player/player_params.gd    Player tuning converted to ticks/radians, every weapon and
                             Wing set, Ember/Rebirth, loaded once.
  combat/attack_params.gd    One attack's tuning (phases, hit windows, damage, hitbox). Players and enemies.
  combat/ability_params.gd   An ability: AttackParams + cooldown, dash, parry/counter, ember_cost.
  combat/weapon_params.gd    One weapon: light/heavy attacks, light combo steps (`light_chain`,
                             `light(step)`), ability pool (data/weapon_<id>.cfg).
  combat/wing_params.gd      A class's Wing ability pool (data/wings_<class>.cfg).
  combat/melee_hitbox.gd     Box/radial/cone hitbox vs capsule test, frontal arc. Pure math, unit tested.
  combat/melee_walls.gd      MeleeWalls: a touched target only counts with a clear layer-1 line
                             (see "Combat model"). Pure + `world_ray`, unit tested.
  combat/force_params.gd     An attack's forced movement (force_* keys): knockback/pull/push, launch.
  combat/forced_motion.gd    A push/launch in progress (players: in PlayerState; enemies);
                             pushed_into_wall (Tempest Wings). Unit tested.
  combat/launch_pose.gd      LaunchPose: the tilt back of a body launched upward (height while
                             pushed, held while falling, eased back on landing; animations.cfg
                             `[launch_pose]`). Drawing only, nothing synced. Pure, unit tested.
  combat/heavy_counter.gd    Counts heavies once each (War Hammer Earthshaker). Unit tested.
  combat/hit_feedback.gd     Floating combat text over whoever was hit (client); combat_text_layout.gd
                             (CombatTextLayout: a free slot per new label, pure, unit tested;
                             combat.cfg [combat_text]).
  combat/aim_ray.gd          AimRay: the crosshair's line from position, aim yaw/pitch and
                             camera.cfg (shoulder offset); `cast` finds the aim point. Pure math,
                             unit tested. `World.aim_point(player)` (server, during the physics step).
  combat/beam_visual.gd      Client look of a beam attack (`beam_color`), drawn along the aim line: core, sheath, orb,
                             tip glow; from the predicted/interpolated PlayerState (`Player._show`).
  combat/attack_area_visual.gd  AttackAreaVisual: the area the local player's own melee swing or
                             ability reaches, drawn along the ground (client, own attacks only;
                             combat.cfg [attack_area], the O panel's "Show the area your attacks
                             hit" = `PlayerSettings.attack_areas`): `outline` = the hitbox (box,
                             circle, cone), fills in the windup, bright in a hit window, fades;
                             none for throws and aimed beams. Pure parts tested (test_attack_area.gd).
  combat/shock_ring.gd       ShockRing: an expanding ground ring (Earthshaker): growth, swept band,
                             hit once. Pure logic, unit tested. shock_ring_visual.gd: its look
                             (band + ridge; also Upheaval's dust puff).
  combat/landing_dust.gd     LandingDust: a leaping slam's landing kick-up (animations.cfg
                             `[landing_dust]` lists the abilities: Diving Strike, Meteor Drop,
                             Crashing Leap, Pole Vault, Guardian's Leap, Pounce (`sizes`: its own
                             scale, 0.45)): fires at the dash end
                             from the drawn state, once per attack serial (`Player._landing_dust`;
                             replays and slow frames included), seeded puffs and pebbles, size by
                             hit radius, tinted by the ground. Pure, unit tested.
                             landing_dust_visual.gd: its look (client; prewarmed with the projectile looks).
  combat/embedded_knives.gd  Knives embedded in targets (per-thrower cap, expiry, Recall).
                             Pure logic, unit tested.
  combat/projectile_params.gd  One projectile kind (data/projectiles.cfg [projectile_<id>]).
  combat/projectile.gd       One projectile in flight: steps, boomerang legs, pierce, hit-once
                             bookkeeping, swept segment-vs-capsule test. Pure logic, unit tested.
  combat/projectile_system.gd  World/Projectiles: server flight + hits, spawn/turn/end events,
                             client copies (render clock / local cosmetic copy).
  combat/projectile_visual.gd  Client look: feather (quill + vane + streak), spinning axe or
                             wave (a crescent on the ground: Shockwave). F3: a red sphere of
                             the kind's `hit_radius` (`_hit_sphere`).
  combat/projectile_impact.gd  ProjectileImpact: a stop's burst style (hit = flash + sparks,
                             wall = dust puff, bounce = small spark, expiry/catch/`hits=false`
                             = none), size from the kind, seeded spark directions, curves
                             (projectiles.cfg `[impact]`, per kind `impact`/`impact_color`).
                             Pure, unit tested. projectile_impact_visual.gd: its look (client).
  build/class_def.gd         A class (data/class_<id>.cfg): allowed weapons, default loadout,
                             base health, its gathering passive (`[gathering]`: skill, name,
                             time_multiplier, bonus_chance; `World._gather_time_multiplier` /
                             `_gather_bonus_yield` combine it with the tradeskill level).
  build/mastery_tree.gd      A weapon's mastery tree (or a class's Wing tree) and its rules.
                             Pure logic, unit tested.
  build/character_build.gd   Class + equipped weapons + per-weapon tree allocation and slots
                             + Wing tree allocation and Z/C slots.
  build/stowed_weapons.gd    StowedWeapons: cooldowns/ammo of weapons taken out of the loadout,
                             restored less the time away (server, `Player.stowed`). Pure, tested.
  enemy/enemy.gd/.tscn       One enemy: server runs its brain, health, death; clients interpolate.
  enemy/enemy_look.gd        EnemyLook: a kind's placeholder model built in code, its swing pose
                             and every part's tint (telegraph, hit flash, dead) (client); one per kind in enemy/looks/<kind>_look.gd (husk, dummy,
                             thorn, seer, crag, warden, cinderhide: the Cragmaw's look ×1.4, scorched
                             with ember seams; rime_warden: the Cragmaw's look ×1.55, frosted, ice
                             spikes, a cold core in its chest; hart: the Emberhart, a red deer
                             with ember-tipped antlers that rears and kicks), Husk's if missing.
  enemy/looks/merged_parts.gd  MergedParts: one of Astra's creatures drawn as one mesh, a bone per
                             part (client; see "Astra's environment kits"). `merge` pure, tested.
  enemy/boss_shield.gd       BossShield: a boss's [shield] (warder_kind, status, break_text): warded
                             while a warder of its camp lives, broken for the rest of a fight once
                             they all fall, re-armed when it is IDLE. Pure, tested (test_boss_shield.gd).
  enemy/boss_wing_gates.gd   BossWingGates: a boss's [wing_gates] (aloft until its wing lights burn, a fire
                             only Wing abilities tear, the glide gap, the last cores). Pure, tested
                             (tests/test_boss_wing_gates.gd; see "Wing gates" under "Enemies").
  enemy/boss_heat.gd         BossHeat: a boss's [heat] (damage, interval, growth_per_second, radius,
                             growth_per_player, gear_score, text): burns everyone on its threat table in
                             reach while it fights, armor against its own gear_score, no block or
                             i-frames (`World._step_boss_heat`). Pure, tested (test_boss_heat.gd).
  enemy/boss_phases.gd       BossPhases: a boss's [phase_<n>] sections (at_health, add_kind/count/
                             radius/gear_score/lifetime/corpse_time/rewards, text), which fire at
                             what health (once each, `reset` re-arms), the adds' ids (`add_id`,
                             `boss_of`, `phase_of`), their circle. Pure, tested (test_boss_phases.gd).
  enemy/enemy_casts.gd       EnemyCasts: an enemy's zone casts ([cast_<id>] in its file: zone, when
                             "in_combat"/"target_near", range, cooldown, first_after); one enemy's
                             timers; `at` "self"/"target"/"everyone" (`placement`: the Rime Warden's frost
                             rings land at its target's feet, `World._enemy_view`; Old
                             Cinderhide's eruptions under each player on its threat table,
                             `apart`: players standing together share one). Enemy.zone_cast
                             → World → ZoneSystem.server_spawn (owner = the
                             enemy id; `ZoneSystem.reaches`: an enemy's "ally" zone reaches enemies,
                             "hostile" players). Pure, unit tested (tests/test_enemy_casts.gd).
  enemy/enemy_brain.gd       Enemy AI state machine (camp alerts, keep distance, flee: see
                             "Enemies"). Pure logic, unit tested (tests/test_enemy_flee.gd too).
  enemy/threat_table.gd      Threat per player, target choice, taunts. Pure logic, unit tested.
  enemy/enemy_params.gd      Enemy tuning from data/enemy_<kind>.cfg; validate() (a test runs it on
                             every kind).
  enemy/damage_meter.gd      Damage/DPS of one fight (the training dummy's readout). Unit tested.
  enemy/enemy_path.gd        EnemyPath: following a nav path, re-path rules. Pure, unit tested.
  enemy/enemy_navigation.gd  World/EnemyNav (server): navmesh baked at startup from layer 1
                             in square tiles (navigation.cfg [navmesh] tile_size, 32 m; one
                             NavigationMesh + region each, `filter_baking_aabb` + `border_size`
                             so tiles share their edges exactly; edge connections off); an
                             enemy-blocking wall going up/down rebakes only the tiles its
                             footprint + agent_radius touches, in the background, swapped in
                             together. nav_tiles.gd: NavTiles, the grid and which tiles a box
                             touches (pure, unit tested). `SUMMARY nav ... tiles= startup_bake_ms=
                             max_wall_bake_ms= max_wall_tiles= snapped_ends= unsnapped_ends=`.
                             No Recast detail mesh (`[navmesh] detail_heights=false`: its
                             overlapping triangles were Godot's "N edge error(s)" warning), so the
                             surface can sit ~1-4 m off the ground; `find_path` moves its ends
                             straight onto it first (`[paths] snap_height`; nav_height.gd:
                             NavHeight, pure, unit tested).
  items/item_database.gd     Rarity, item, affix and loot table definitions; validate().
  items/perk_defs.gd         PerkDefs: gear perks (data/perks.cfg), the roll by rarity and
                             slot, validate(), the effects' maths. Pure, unit tested (see "Loot and gear").
                             perk_clock.gd: PerkClock (server: internal cooldowns, when a guard
                             went up, Stoked's target, the fall below Banked Fire's threshold; pure, tested).
  items/item.gd              One rolled item (plain data, to_dict/from_dict).
  items/loot_roller.gd       Rolls loot tables and items (and a kill: one roll per contributor).
                             Pure logic, unit tested.
  items/inventory.gd         One player's items (slots, uids). Pure logic, unit tested.
  items/gear_score.gd        Gear score curve (New World's) and armor mitigation (data/gear.cfg).
                             Pure, unit tested.
  items/equipment.gd         Equipped gear: equip slots, class locks, weapon items following the
                             loadout, stat totals (Equipment.Stats). Pure logic, unit tested.
  items/lost_items.gd        LostItems: items.cfg lost_on_death/lost_on_recall (what a death
                             or Recall takes from the bag, the feed line; pure,
                             tests/test_lost_items.gd); LootSystem.lose_items applies it.
  items/ground_loot.gd       Personal drops on the ground: owner, reach, expiry, partial
                             pickups. Pure logic, unit tested. drop_spot.gd: DropSpot,
                             a drop's candidate spots and the first free one (pure, tested).
  items/loot_system.gd       World/Loot: kill rolls, drop/pickup/discard/equip RPCs, inventories
                             and equipment; client drop visuals, pickup prompt, bot pickups/equips.
  items/loot_drop_visual.gd  Client look of a drop: sack, rarity beam, best item's name.
  gathering/gather_node_params.gd  One node kind (data/gathering.cfg; `tier`, `level` = the
                             gathering level needed, `can_gather`/`level_error`). gather_node.gd: one node's
                             charges/respawn, reach, the F choice and crosshair pick (pure, unit tested;
                             tiers: tests/test_node_tiers.gd).
  gathering/gathering_system.gd  World/Gathering: node state, gather requests, the busy lock,
                             yields into the bag; client node looks (gather_node_visual.gd; the ore
                             rock, pine, stump and rubble are MeshBuilder models with stone/bark/
                             leaves slots, gather_node_meshes.gd: GatherNodeMeshes, unit tested,
                             on ModelTextures' material, the pine's swaying), prompt; skinning
                             bodies (skinning.gd: Skinning, an enemy kind's [skinning] as
                             GatherNodeParams, a body's skinners, refusals, F pick; pure, unit
                             tested, tests/test_skinning.gd; see "Gathering").
  tradeskills/tradeskill_defs.gd, tradeskills.gd  Skill defs (data/tradeskills.cfg) and one
                             player's levels/XP, gather speed and bonus yield; `node_xp` per node
                             kind = the tier's XP multiplier. Pure, unit tested.
  tradeskills/tradeskill_system.gd  World/Tradeskills: XP from gathers (and crafting later),
                             owner updates, level-up feed lines.
  progression/progression_defs.gd, progression.gd  Character level and per-weapon mastery
                             level (data/progression.cfg: caps, XP curves, tree points per
                             level) and one character's levels/XP. Pure, unit tested.
                             progression_system.gd: World/Progression (XP from kills and
                             gathers, owner updates and feed lines; see "Progression").
  quests/quest_defs.gd       QuestDefs: data/quests.cfg (steps of objectives: kill/gather/craft/
                             reach/talk/interact/ember/rebirth/quest_drop/deliver/defend, step
                             gives, consume; requires, min_level, requires_skills
                             (tradeskill levels), auto/giver/turn_in, rewards (skill_xp,
                             a class_weapon item: the tier item of the weapon held); kill/quest_drop `marker` = one named enemy's
                             EnemySpawns marker, craft by output `slot`/`tier` with no
                             target; taking a quest in its giver's dialogue counts its
                             own talk objective to that NPC, `on_accepted_from`),
                             validate() + validate_references(). quest_rules.gd:
                             QuestRules, one character's quests (accept, progress, steps,
                             complete, reward items all-or-none, to_dict/from_dict dropping
                             unknown ids). Pure, unit tested. quest_system.gd: World/Quests
                             (see "Quests"). quest_interactable.gd: QuestInteractable, one
                             placed quest object (Interactables markers), its [rules]
                             (`Settings`), `pick` (F, wanted ones only), `start_error`,
                             `interruption`, `from_entries`; pure, unit tested
                             (tests/test_interactables.gd). interact_system.gd: World/Interact
                             (see "Quest interactables" under "Networking model").
                             defend_event.gd: DefendEvent, a "defend a spot" event
                             ([defend_<id>] in quests.cfg: waves, clock, won/failed, wave
                             enemy ids; pure, tests/test_defend_event.gd); defend_system.gd:
                             World/Defend (see "Defend events" under "Quests").
  fishing/                   FishingRules (pure), FishingSystem (World/Fishing), FishingLines
                             (the drawn line and float); items/meals.gd: Meals, eating (pure).
  crafting/craft_progress.gd The Forge panel's progress maths, cancel rules, XP line text. Pure.
  journal/journal_defs.gd    JournalDefs: data/journal.cfg (places, lore pages, first-time XP),
                             validate(). journal.gd: Journal, what one character has found
                             (pure). journal_system.gd: World/Journal (see "Journal" under
                             "Networking model"). page_visual.gd: PageVisual, a page's post and
                             paper (glows until read). tests/test_journal.gd.
  npcs/npc_defs.gd           NpcDefs: NPC definitions (data/npcs.cfg: name, role, lines, tint),
                             talk range/tolerance/aim angle, validate(), a dialogue's Dictionary
                             and options (`dialogue`, `clean_options`, `find_option`). npc.gd: Npc,
                             one placed NPC, reach, `pick` (F), `from_entries`. Pure, unit tested
                             (tests/test_npcs.gd). npc_system.gd: World/Npcs (see "NPCs" under
                             "Networking model"); npc_visual.gd: NpcVisual (client: CharacterModel
                             idle in its tint, name + role plate, quest mark "!"/"?" diamond).
  crafting/recipe_defs.gd    Recipes (data/recipes.cfg) and station kinds (data/stations.cfg);
                             crafting_rules.gd: can-craft checks and an atomic apply (a bag copy
                             first: a failed craft loses nothing); crafting_station.gd: reach, pick.
                             Pure, unit tested. crafting_system.gd: World/Crafting (server checks,
                             the busy lock, panel, prompt, bot); station_visual.gd: the Forge
                             (StationMeshes, station_meshes.gd: a MeshBuilder smithy corner, hearth
                             + hood + chimney, bellows, anvil on a stump, quench trough, tool rack;
                             stone/metal/wood slots on ModelTextures' material; coals their own
                             flickering emissive mesh; inside FORGE_BOUNDS; unit tested).
                             **Stations are solid** (session 103): stations.cfg `colliders` (AABBs
                             in the station's frame, the Forge 4 boxes) → `CraftingSystem._build_colliders`
                             (World/Crafting/Colliders, layer 1, every machine, before the navmesh
                             bakes; turned to the marker's facing with sqrt only, corners snapped to
                             1/4096); `CraftingStation.farthest_touch` (~2.18 m) must stay under
                             `[crafting] range` (`RecipeDefs.validate`), the bot walks to a
                             `stand_spot`, grass keeps out of the footprint
                             (tests/test_station_colliders.gd).
                             recipe_pins.gd: RecipePins (client, up to 6 pinned recipe ids in
                             user://pinned_recipes.cfg; pure apart from load/save, tested).
                             salvage_rules.gd: SalvageRules (gear back into part of its recipe's
                             inputs, see "Loot and gear"; pure, unit tested).
                             augment_defs.gd: AugmentDefs (data/augments.cfg: perk seals and stat
                             cinders, made into resources by `add_items`), temper_rules.gd:
                             TemperRules (raising a piece's gear score); pure, tests/test_augments.gd;
                             see "Seals, cinders and tempering".
  persistence/persistence.gd The one database module (server): SQLite via godot-sqlite (made through
                             ClassDB, so it parses where the extension is missing), migrations in
                             `PRAGMA user_version`, accounts, characters (save parts as JSON text
                             columns; `encode`/`decode` keep ints and full-precision floats). Unit
                             tested on temporary databases (user://test_persistence/). Opened at
                             server start by AccountService (`--db=`).
  persistence/save_schedule.gd  SaveSchedule: when to save (a change saved `after_change` s
                             after the first unsaved one; everyone every `interval` s). Pure,
                             unit tested. save_service.gd: World/Saves (server), see "Saving".
  persistence/character_save.gd  CharacterSave: a character's name, class and the to_dict() of its
                             build, inventory, equipment, tradeskills, progression and quests; capture from live
                             objects, rebuild through the normal rules (`CharacterBuild.apply_saved`,
                             `Inventory.from_dict`), `drop_unknown_items`. Pure, unit tested.
  accounts/password_hash.gd  PasswordHash: PBKDF2-HMAC-SHA256, stored as one string
                             `pbkdf2_sha256$iterations$salt$key`. account_rules.gd: AccountRules,
                             name/password rules (data/accounts.cfg). login_throttle.gd: LoginThrottle,
                             failed logins per key in a window → a lockout (time passed
                             in). Pure, unit tested.
  accounts/account_service.gd  /root/Main/Accounts (both sides): login, character list/create/
                             choose RPCs, sessions per peer, hashes on worker threads; bot login;
                             player names for every machine (player_names.gd: PlayerNames, the
                             peer → name table and "Player N" fallback; pure, unit tested).
  audio/                     All sound, client only (see "Sound"): audio_director.gd (AudioDirector,
                             /root/Main/Audio: buses, voice pools, held loops, recording), sfx.gd
                             (Sfx: the static calls game code makes, silent without a director),
                             sound_defs.gd (SoundDefs: data/audio.cfg), world_sounds.gd (players,
                             creatures, hits, zones, water and fires), attack_sounds.gd (when in an
                             attack each sound falls), ui_sounds.gd (buttons, panels, dialogue,
                             quests), music_rules.gd (which piece plays) + music_player.gd.
                             Tests: tests/test_audio.gd.
  recall/recall_rules.gd     RecallRules: nearest town, start refusals, what interrupts a cast,
                             cooldown text, arrival point. Pure, unit tested. recall_system.gd:
                             World/Recall (RecallSystem; see "Recall" under "Networking model").
                             town_safety.gd: TownSafety, no PvP in towns (safe radius per
                             Towns marker, the rule; pure, unit tested; see "Parties and allies").
  party/party_rules.gd       Parties, invites, ally rule. Pure logic, unit tested.
  party/party_system.gd      World/Party: party RPCs, server validation, client keys/HUD/bot.
  trade/trade_rules.gd       TradeRules: trade requests, both offers (bag uids, part of a
                             resource stack), confirmations tied to a revision, the
                             all-or-nothing swap (on bag copies first). Pure, unit tested.
                             trade_system.gd: World/Trade (RPCs, server checks, cancels,
                             client prompt/panel, bot); see "Trade" under "Networking model".
  zones/zone_params.gd       One zone/summon kind (data/zones.cfg [zone_<id>]).
  zones/zone.gd              One placed zone: pulses, traps and re-arming, area test, wall
                             box vs segment. Pure logic, unit tested.
  zones/zone_system.gd       World/Zones: server placement, effects, decoys, wall bodies;
                             spawn/move/trigger/end events; client copies.
  zones/zone_visual.gd       Client look: disc, cloud, rain, trap, decoy, wall.
  status/status_def.gd       One status effect's tuning (data/status_effects.cfg).
  status/status_defs.gd      Every status, by index (what the network sends); validate().
  status/status_effects.gd   One owner's statuses: apply/stack/refresh, tick, queries,
                             cleanse, on-hit (Bloodlust), immunities, taunt source.
                             Pure logic, unit tested.
  status/status_marker.gd    StatusMarker: client ring around a body carrying a status with
                             `marker_color` (Sapped), popping when it ends early. Attacks'
                             `pulse_color` draws a ground ring (`Player._pulse_ring`).
ui/                  connect_menu (client start screens: address, login, a new account on its own
                     page (password twice) and a page confirming it, character list, create character with a class picker; pages built
                     in code), crosshair (screen-centre ticks + dot,
                     hidden under modal panels), hud (health/stamina/Ember bars with a
                     current/max health number, ability bar, Wing slots, weapon line, status
                     row, Rebirth banner, debug info, the XP bar along the bottom edge and
                     "N unspent points (K): ..." under its label, `CharacterBuild.unspent_points`;
                     the bottom bar's parts sit in one full-screen `BottomBar` Control that
                     `HudLayout.fit_bar` moves left, then shrinks about the bottom centre,
                     to keep it `margin` clear of the `LootHud.KEEP_CLEAR_GROUP` boxes (the
                     minimap) at any window/UI scale; 1080p × 1.0 unchanged),
                     dialogue_panel (DialoguePanel: who speaks on a plate over a card at the
                     bottom centre; what they say typed out in pieces of a few sentences
                     (dialogue_beats.gd: DialogueBeats, pure, tested), a click or F goes on;
                     the choices ("!" offer in ember, "?" turn-in in gold, Goodbye), the job
                     and the reward come with the last piece; a "note" page has nobody
                     speaking; signals `opened`, `line_shown`, `line_finished`, `closed(npc_id)`
                     and `speaking` are for sound; data/hud.cfg `[dialogue]`; `modal_ui`; Esc,
                     X, F on the last piece or walking out of range close it),
                     crafting_panel (the Forge: tabs Pinned + one per recipe skill
                     (`CraftingPanel.tabs_for`), Pin buttons; one width for every tab,
                     `CraftingPanel.panel_width` (480-960 px from the viewport, rows wrap;
                     `--crafting-panel-tabs` cycles the tabs for screenshots); beside it forge_resources
                     (ForgeResources: every bag resource and its count, raw then refined
                     by tier, `rows` pure, tested; refreshed with the panel)),
                     craft_result_dialog (after a
                     gear craft: each piece's stats, OK / Discard), pinned_recipes_hud (right
                     side, top corner: pinned recipes' have/need),
                     quest_log_panel (J, `toggle_quest_log`: QuestLogPanel, `modal_ui`; left the
                     quests under way (name, level; "> " = tracked) and a collapsible Completed
                     list, right the selected quest's summary, giver/turn-in NPC names
                     (NpcDefs), steps (done ticked and grey, the current one's counters, later
                     ones "..."), rewards (XP, mastery XP, items with ItemIcon), a Track box and
                     Abandon (two clicks, 3 s) → `QuestSystem.request_abandon`; redraws on
                     `QuestSystem.local_changed`; made by `Hud.setup_quests` on a layer-2
                     CanvasLayer; `--quest-log-panel`), journal_panel
                     (H, `toggle_journal`: JournalPanel, `modal_ui`; places, lore pages and
                     firsts over journal_view (JournalView, pure); opens on a page as it's
                     read, not for `--bot`; `--journal-panel`), discovery_banner
                     (DiscoveryBanner: "Discovered: <place>", under the region banner),
                     quest_tracker (QuestTracker: right side,
                     in `LootHud.KEEP_CLEAR_GROUP`, the tracked quests' current objectives
                     "Husks slain 2/3", done ticked; every active quest tracked (accept order) up
                     to data/hud.cfg `[quest_tracker] max_quests` unless unticked in the log
                     (`PlayerSettings.untracked_quests`, `[quests] untracked` in
                     user://settings.cfg, pruned to active quests on each update); sits in the
                     first free gap of its column, top down, clear of the pinned
                     recipes, town hint and minimap (`QuestLogView.tracker_gap`), showing the
                     wrapped rows that fit (≤ `max_lines`, "+N more"). Measure titles and
                     objectives with the HUD font, including tick space and defend timers. A moved counter glows
                     `highlight_seconds`; hidden while the full map is open), both over
                     quest_log_view (QuestLogView: objective lines, step rows, tracked ids,
                     tracker lines, counter changes, rewards, NPC names; pure,
                     tests/test_quest_log_view.gd) and quest_tick (QuestTick: the drawn tick box),
                     keybinds_panel (F1: the key list, bottom left, as bound; rebuilt on a rebind;
                     placed each frame by `HudLayout.place_list` in the lowest free gap on the
                     left clear of `KeybindsPanel.KEEP_CLEAR_GROUP` (debug text, party box, XP
                     bar) and the bottom bar (`bar_rects`); rows that don't fit are left out,
                     the last line "Hide (+N more: Settings)"; hud_layout.gd: HudLayout,
                     pure, tests/test_hud_layout.gd; data/hud.cfg),
                     settings_panel (O: a General tab (UI scale slider, minimap turning,
                     square minimap, graphics quality Low/Medium/High, "Global
                     illumination (SDFGI)" (greyed unless the preset allows it: High);
                     Defaults resets these; a "Character select" button in the footer,
                     see "Accounts") and a Keys tab (every action's two
                     keys: click, press a key (it never reaches the game), Esc cancels the
                     wait and keeps the panel open, right click clears a second; Reset keys);
                     a modal_ui panel on its own layer 2, made by `Hud`) over player_settings
                     (PlayerSettings: this machine's choices in user://settings.cfg, null =
                     the data default; `key_overrides` = rebound actions only, `[keys]`,
                     applied by `Main` on a client before anything reads the InputMap; `current()` is the one copy; the UI scale is
                     `Window.content_scale_factor`, which scales every 2D element and
                     leaves the 3D view at full resolution, applied by `Main` at client
                     start and again with the server's tuning; off 100% it also sets
                     `snap_2d_vertices_to_pixel` (`PlayerSettings.snaps_2d_vertices`: no
                     blur at 125%/150%); the settings checkboxes' icons are SVG
                     `DPITexture`s; pure parts unit tested),
                     minimap (bottom right, round or square (`[minimap] square`, or the O
                     panel; the square stays square to the screen as the map turns inside
                     it), turns with the camera unless the O panel says not to; shows nodes,
                     stations, quest marks (each tracked quest's nearest one pinned to the rim),
                     party members, and with `[minimap] show_nearby` the red dots of enemies and
                     the other players in view; party
                     members and stations pinned to its rim or square edge,
                     `MinimapMath.clamp_to_frame`; stations only within `[minimap]
                     station_pin_range` (150 m), `MinimapMath.station_on_minimap`; zoom: `[minimap]
                     zoom_steps` (40/70/110/160 m to the rim; `radius` 70 until chosen), the O panel's
                     "Minimap zoom" slider or the Minimap zoom in/out keys (no default key),
                     `PlayerSettings.minimap_radius`, `MinimapMath.step_minimap_radius`; a faint
                     view-radius ring from `view_ring_from` (100 m, with `show_nearby`); with the mouse free (Esc)
                     a left-drag pans it at its zoom (minimap_pan.gd: MinimapPan,
                     `MinimapMath.pan_minimap`, kept inside the map; clicks never reach the
                     game), a re-centre mark shows while panned (`recentre_mark`), and it
                     comes back to you on a click on the mark, when the mouse is recaptured
                     or after `[minimap] pan_return` s (5) without dragging) and map_panel (M: the whole map north up,
                     only nodes, stations, the tracked quests' marks and names, party members,
                     you and the regions (Evan, 2026-12-21: no NPCs, enemies or camps), a legend
                     in its own window right of the map (`MinimapMath.full_map_layout`); an
                     overlay, not `modal_ui`: it frees the mouse while open (no attack/block
                     reaches the game, WASD still moves) and puts it back on closing; opening
                     it closes the mouse panels, one opening closes it; the wheel (toward the
                     cursor, `MinimapMath.zoom_focus`) or = / - zoom it up to `[full_map]
                     zoom_max`, left-drag pans (`pan_focus`; right-drag does nothing), kept inside the map
                     (`MinimapMath.zoomed_square`); opens centred on you, Home (`map_center`)
                     or a middle click re-centres; icons growing by `icon_scale`; it hides
                     LootHud while open, `MapPanel.open_in`), both over map_image
                     (MapImage: the map rendered once straight down by an orthographic
                     camera, then a texture; none headless) with map_source (MapSource: what
                     this client has: players/enemies in view, nodes, stations,
                     quest targets, quest sense points), quest_targets (QuestTargets: where the
                     tracked quests' open objectives send you, `find`; pure,
                     tests/test_quest_targets.gd; see "Maps"), sense_math (SenseMath: quest sense
                     arcs' warmth and look, data/minimap.cfg `[sense]`; see "Quests"), map_icons (MapIcons: the symbols; wood a bushy crown, `crown_points`; a tier 2/3
                     node bigger (`tier_size`), its badge tinted and ringed in the tier's colour,
                     one pip per tier over it (`tier_pips`), a "Tier 2" legend entry) and minimap_math
                     (MinimapMath: transforms, rim pins (round or square), image square, spawn grouping, `free_label`; pure,
                     unit tested); added by `Hud.setup_minimap(world)`; see "Maps",
                     region_banner (RegionBanner: "Entering <region>" with "Recommended
                     level N+" (regions.cfg; no line where the minimum is 1: Ashvale), from the local player's drawn position; added by
                     `Hud.setup_minimap`),
                     mastery_panel (K: Class picker (test tool), equipped weapons, weapon trees
                     and a Wings tab, respec, slots; sized to the viewport, max 1440x840),
                     party_hud (party frames, invite prompt, party notices; built in code),
                     trade_panel (the trade window: your bag, you give, they give,
                     confirmations, Confirm/Cancel; `modal_ui`, closing it cancels the trade),
                     action_feed (ActionFeed, in LootHud: what you gathered or picked up, its
                     tradeskill XP and why a gather failed, beside the crosshair;
                     `LootHud.add_action_line`, server `LootSystem.notify_action`; in the
                     right-hand feed while a mouse panel is open; data/hud.cfg `[action_feed]`),
                     loot_hud (pickup prompt, loot feed, equip bar; the feed sits in the
                     free gap between the Controls in `LootHud.KEEP_CLEAR_GROUP` (minimap,
                     town hint, pinned recipes, quest tracker), always on the right: the oldest
                     lines show first, a line with no room waits underneath until an older one
                     fades (session 103, Evan: the top-centre fallback is gone), at most
                     `[loot_feed] max_waiting` (12) waiting; a line's time starts when it first shows; loot_feed_layout.gd: LootFeedLayout, pure, tested; data/loot.cfg
                     `[loot_feed]`; the "[F] ..." prompt and the busy bar over it rise,
                     then shrink, to keep clear of the bottom bar (`Hud.bar_rects`, Hud in
                     `Hud.GROUP`) and each other, never above the crosshair:
                     `HudLayout.fit_stack`, data/hud.cfg `[prompt]`; 1080p unchanged) and inventory_panel (I:
                     sized to the viewport (max 1560x840); a left column of detailed equipped
                     cards, one per equip slot (`InventoryPanel.equipped_width`: 25%, at least
                     240 px), the gear totals under them, and the bag on the right in up to 2
                     columns (`bag_columns`), scrolling down, in sections (`by_section`: Resources,
                     Weapons, Armor with Wing Enhancements, Other = quest items; empty ones left
                     out; display only, one shared limit); cards ~66 px high (`BAG_ICON_SIZE` 60); every bag card the same fixed width,
                     `InventoryPanel.card_width`, its text clipped inside, no type line, so columns never
                     shift (tests/test_inventory_view.gd); gear cards: a Salvage... menu, Salvage naming its yield or
                     Discard), type/class filters and sort (client view only,
                     `InventoryPanel.bag_view`), comparisons with affixes
                     (`Item.stat_changes`); cards are ItemCards (item_card.gd: double-click,
                     drag, drop, own tooltip): double-click or drag to equip/take off
                     (`equip_slot_for`, pure), the slot shows the change under way and
                     flashes; the tooltip sets the item beside what's worn. Every tooltip
                     has a solid background (`Main._solid_tooltips`)).
data/                Tuning files: network, movement, combat, camera, enemy_husk, enemy_dummy,
                     enemy_thorn, enemy_seer, enemy_crag, enemy_warden (the camp kinds, design/enemies.md),
                     enemy_cinderhide (Old Cinderhide, Ashvale's boss: [phase_1] calls Thornlings),
                     enemy_rime_warden (the Rime Warden, Coldmarch's boss: [shield], frost rings),
                     enemy_hart (the Emberhart: flees, [skinning]),
                     scaling (enemy health/damage/XP growth per gear score),
                     weapon_<id> (broadsword, spear, dual_axes; Juggernaut: halberd,
                     greataxe, war_hammer; Assassin: dual_talons, throwing_knives;
                     Ranger: longbow, crossbow, firebolts; Mage: great_staff, gauntlet;
                     Paladin: dual_shortstaffs, longstaff),
                     class_<id> (fighter, juggernaut, assassin, ranger, mage, paladin),
                     mastery (shared tree rules), mastery_<weapon>, wings_<class> (Wing
                     abilities), mastery_wings_<class> (Wing tree), ember (Ember + Rebirth),
                     loot (rarities + loot tables), items, affixes, perks (gear perks, perk chance per rarity),
                     augments (perk seals, stat cinders and their find chance, tempering), gear (gear score curve,
                     armor, equip time), party, status_effects, projectiles, zones, wing_lights, navigation, gathering
                     (node kinds), tradeskills (skills, XP curve, gathering effects),
                     recipes (refining/crafting recipes, [salvage]), stations (station kinds),
                     testing (test-only switches: the in-game class change, tradeskill join_xp,
                     full tree points, the bot's quests),
                     quests (quest rules and quests: steps, objectives, prerequisites, rewards),
                     accounts (name/password rules, max characters, hash iterations, login
                     limits and timeout),
                     name_filter (words names can't contain),
                     world (which map the server runs),
                     regions (map regions per map id: bounds, tier, GS band, default
                     gear score, map colour, palettes, moods; the entering banner),
                     trade (trade range, request timeout, offer slots, combat rule),
                     saving (periodic and after-change save delays),
                     fishing (casting, biting, which fish live where),
                     journal (places to discover, lore pages, first-time bonuses and their XP),
                     npcs (NPCs: talk range, tolerance, aim angle, view distance; each
                     NPC's name, role, lines, tint), interactables (quest objects: range,
                     tolerance, aim angle, default cast time, pose, verb, combat rule),
                     recall (Recall's cast time, cooldown, out-of-combat rule), towns (no PvP
                     in towns: pvp_in_towns, default safe radius), progression
                     (character/mastery level caps and XP curves, tree points per level),
                     animations (locomotion speeds, clip markers, ability moves, weapon
                     guards, jumps, attacking on the move, gathering loops),
                     minimap (minimap size/radius/turning, full map size, picture size),
                     settings (the settings panel's UI scale limits, step, default),
                     audio (every sound: volumes, how each plays, which weapon, ability, shot,
                     zone, creature and place makes which; music timing),
                     hud (the bottom bar's and keybinds list's margins, the bar's min scale;
                     `[quest_tracker]`: max quests/lines, width, margin, highlight time;
                     `[enemy_label]`: how near an enemy's label shows, how long a dead one's stays),
                     graphics (drawing only: decor cells and view distances; the ground's
                     textures; grass; the lighting look and quality presets; SDFGI) (.cfg).
design/              classes.md: class/weapon/ability design, then per-class implementation notes.
                     enemies.md: the enemy kinds and camps (build order 5.1).
                     animations.md: the Mixamo clips to download next (build order 6).
assets/              Art (CC0 packs: Kenney, Quaternius; Mixamo). characters/y_bot/y_bot.fbx
                     (Mixamo's Y Bot, a placeholder: names, art and UI must be original),
                     animations/mixamo/<clip>.fbx (idle, walk, run, roll, attack_light,
                     attack_heavy, block, stagger, death; the guard's legs: walk_back,
                     strafe_left/right, run_back, run_strafe_left/right; jump,
                     jump_running; ability moves: thrust_two_hand, thrust_slash,
                     cross_slash, throw, leap_attack, spin_attack, stab_one_hand,
                     vault, lunge, rising_cut, dive_strike, kneel_down, kneel_up;
                     guards: block_spear, block_dual; gathering: gather_chop,
                     gather_mine, gather_pick; recall_kneel_down/loop/up).
                     Exported (imported resources, `all_resources`); not in CodeVersion.
                     audio/ (sfx, ambience, music, stings; all .ogg, sources in
                     audio/SOURCES.md; made by tools/audio/, CC0 or in code only).
addons/godot-sqlite/ godot-sqlite v4.9 (MIT, built for Godot 4.7.1): Windows and Linux x86_64
                     and macOS (universal) binaries (`gdsqlite.gdextension` lists them). Other
                     platforms: copy their binaries from the release's addons.zip.
tests/               test_*.gd unit tests; framework/ holds the runner and TestCase.
tools/               PowerShell run scripts, unit test runner, smoke test; run_local_mac.sh
                     (macOS/Linux: server + your window + a bot, like run_local_test.ps1);
                     export_server.ps1 / export_server.sh (the Linux dedicated server).
```

## Networking model

- The server is peer 1. `World` exists at `/root/Main/World` on every machine, because
  RPCs are matched by node path. Player nodes are named by peer id under `World/Players`.
- `server_relay` is off: clients never hear from each other directly, only via snapshots.
- **Client → server**, every physics tick, `World._submit_inputs` (unreliable ordered,
  channel 1): the last `input_redundancy` inputs, each
  `[seq, move: Vector2, buttons: int, aim_yaw: float, aim_pitch: float, view_tick: int]`
  (`view_tick`: the server tick the client was drawing others at, `World.render_tick()`
  rounded; lag compensation only, not sim state). `move` is a world-space XZ
  direction (camera rotation already applied), length ≤ 1. `buttons` holds
  `PlayerState.BUTTON_*` bits: jump (1), attack (4) and block (8) are sent while held;
  dodge (2), swap (16), abilities 1–3 (32/64/128, Q/E/R) and Wings 1–2 (256/512, Z/C)
  only on the tick they're pressed (the sim buffers them). Tap vs hold (light vs heavy) is decided inside the sim
  from the held attack bit; a jump starts only on a fresh press (the bit off on the previous input,
  `PlayerState.jump_pressed`), unless `data/movement.cfg [jump] repeat_while_held`. `aim_yaw` is the camera yaw; attacks, abilities and block
  face it. `aim_pitch` is the camera pitch (radians, up = positive; the server clamps
  it to ±90°; bots send 0); only pitch-aimed dashes use it. New actions get new bits.
- **Server**: queues inputs per player (validated, bounded by `max_input_buffer`) and
  simulates at most `max_inputs_per_tick` per tick. **One input = one sim step**; a
  player with no queued input doesn't move. That keeps server and client in lockstep.
  `max_input_buffer` (30) holds the bunch that arrives after a connection hiccup: with 8
  it dropped the oldest, one counted correction each. `input_redundancy` 6 = five packets
  lost in a row lose nothing. `SUMMARY inputs starved_ticks= lost= dropped= queue_max=`.
- **Server → each client**, `snapshot_rate` times per second, `World._receive_snapshot`
  (unreliable ordered, channel 2): `tick` and `NetCodec` bytes of `[players, enemies,
  skipped]` (`skipped`: a PackedInt32Array, see rotation below),
  built per recipient (`World._broadcast_snapshot`). **Interest management**
  (`Interest`, network.cfg `[interest]`, session 63): a recipient gets only the players
  and enemies within `enter_radius` (60 m, horizontal) of its server position, kept
  until past `exit_radius` (70 m), plus itself and its party members (`are_allies`)
  wherever they are (party frames read their health from the snapshot). A client drops
  an id that is in neither list (left the game or out of view; `out_of_view=` on its
  summary) and spawns it fresh when it comes back (enemies: a dummy's DPS readout
  restarts). **Rotation** (2026-12-13, replacing session 85's caps; developer: visibility
  by distance only, never hide anyone in range): when a recipient's view doesn't fit
  `max_snapshot_bytes` (1360), `Interest.pick` fills the snapshot in this order while it
  fits: itself and its party (always, past the budget if need be), anything new in view
  (the client needs an entry to spawn it), anything skipped `max_skipped` (2) snapshots
  in a row, the nearest `nearest_players` (2) other players and `nearest_enemies` (3)
  enemies, then the rest, longest waiting first (one that doesn't fit is skipped; smaller
  ones after it may still fit). The rest are listed by id in `skipped` (their bytes
  count), so the client keeps them as they are (`skipped_kept=` on its summary); every
  snapshot states the whole view, so a lost one loses no departure. Being in view (events,
  zone catch-up) doesn't depend on riding a snapshot. `SUMMARY net ... rotated=
  skipped= longest_wait=` (snapshots that rotated, entries skipped, the longest run of
  skips; no checks). Capped smoke runs passed: `max_snapshot_bytes=420` (2 bots: 80% of
  snapshots rotated, max 416 bytes, longest_wait 2), `-Bots 4` at 600 (max 596, wait 2)
  and 420 (max 416, wait 3), corrections 0 apart from the known stray one.
  **Reliable gameplay events are culled too** (`World.event_recipients` →
  `Interest.event_recipients`): a client gets a hit, shock ring, projectile or zone
  event if it is one of the event's ids (attacker/target/owner: always its own) or
  had one of them in view at its last snapshot (its party always), or the event's
  place is within `enter_radius` + `[interest] event_margin` (15 m) + the thing's
  reach (a ring's max radius, a zone's radius/half-diagonal, a projectile's flight
  `speed × lifetime`, at most `flight_reach_max`). Hits are placed at the target.
  A projectile's or zone's recipients are fixed at its spawn/placement
  (`Projectile.recipients`, `Zone.recipients`) and get every later event of it
  (`World.connected_of`), so no client has half of one; a projectile is missed by
  one walking into view later. **Zones catch up**: after each snapshot
  `ZoneSystem.server_catch_up` → `Zone.catch_up` (pure) sends every live zone, as it
  is now, to a client that would get it if placed now but wasn't told (a joiner, one
  that walked within range or now sees the owner; `Interest.late_recipients`) and adds
  it to `Zone.recipients`; clients that left drop out (`Interest.still_present`). Owner-only RPCs (loot, XP, builds,
  crafting), names, party views and gather node states (map state, no resync)
  still go where they did. A client still skips a hit on what it doesn't have.
  `SUMMARY net ... hidden_players= hidden_enemies= events_sent= events_culled=`
  (per recipient; the smoke test checks events_sent ≥ 1); the
  smoke test runs a 20/25 m radius so the far camps are left out (checked).
  The recipient's own entry is
  `Player.get_snapshot()`: `[peer_id, position, velocity, last_processed_seq,
  PlayerState.to_array(), Vector2(health, max_health)]` (max health includes gear; one
  Vector2 is the size of a float health alone); every other player's is
  `get_view_snapshot()`: `[peer_id, position, PlayerState.view_array(),
  Vector2(health, max_health)]` (same layout as `to_array()`, with what only the owner
  needs, such as stamina, cooldowns, Ember, buffers, held presses, equip time and
  charges, left at defaults: smaller, and private). Each entry is encoded once and
  reused for every recipient. `NetCodec` is lossless (same values and types back, so
  reconciliation compares exactly what the server had): a 1-byte tag per value, small
  ints in the tag, varints, whole floats as ints, 32-bit floats when exact, 1-byte zero
  vectors and same-value int arrays. **String table** (session 84, `NetStrings`,
  `core/net_strings.gd`): snapshots encode and decode with `NetStrings.current()`, the
  sorted, de-duplicated ids from the data file names `weapon_<id>`, `class_<id>`,
  `wings_<id>` and `enemy_<kind>`. Both sides build it from the same tuning (the
  server's replaces the client's files before its World exists; rebuilt when
  `Tuning.version` moves), so nothing is sent for it. A table string is a 2-byte
  `TABLE_STRING` (tag + varint index); a `PackedStringArray` (the weapon ids) is
  `TABLE_STRING_ARRAY`, one varint per element (0 = the literal string follows, n =
  table entry n − 1). A string not in the table goes as itself, so it stays lossless;
  `PlayerState` keeps its strings in memory. Done in NetCodec (an optional `table`
  argument) rather than swapping ids in `to_array()`, so reconciliation and every
  other caller see the same values. Saves ~22 bytes per player entry (two weapon ids
  and the Wing set) and 3–6 per enemy (its kind). A field that only drawing needs stays in
  `view_array()`; one only the owner needs is reset there.
  Snapshots also drive spawning/despawning on clients: new id → spawn, an id in neither
  list → remove.
- **Local player**: applies each input immediately and remembers the predicted position
  and `PlayerState` per seq (keeping the latest acknowledged one, since two snapshots
  can acknowledge the same seq). On a snapshot, if the server's position or state for
  `last_processed_seq` differs from the prediction, it restores the server's position,
  velocity and state and replays unacknowledged inputs. "Corrections" on the HUD count
  only unexpected ones and should stay 0 on localhost; a mismatch caused by a server
  event (`PlayerState.server_events` changed: blocked hit, stagger, death, respawn,
  parry counter, ability stopped on hit, loadout or Wing slot change, a status
  applied/used up/cleansed by the server, forced movement, Ember gained, Rebirth
  started/finished, equip time started, gear stamina changed) isn't counted. `--verbose` logs
  each unexpected one, and server-side input drops. After any correction the model
  and camera glide from where they were drawn (`CorrectionSmoothing`,
  `Player._draw_offset`; `[client] correction_smoothing` s, jumps over
  `correction_snap_distance` snap): drawing only, the body moves at once.
- **Code version check** (`/root/Main/VersionCheck`, `VersionCheck`, made by `Main` on
  both sides): a client sends `_hello(CodeVersion.current())` as it connects; a match
  emits `peer_verified` (the server then sends the tuning, and only a verified peer may
  log in: `AccountService._request_login`); a mismatch gets `_refused(server_version)`
  and a disconnect after it, and the address screen says "This game (version X) doesn't
  match the server's (version Y). Get the latest NewerWorld.zip from the host." (the
  connect page also shows "Game version X"). A peer that says nothing for `[server]
  version_timeout` s (network.cfg; a build from before the check) is disconnected.
  `CodeVersion` = 12 hex of SHA-256 over every `.gd`/`.tscn`/`.tres`/`.gdshader` file
  and `project.godot` outside data/, tests/, tools/, design/, assets/, addons/ and
  build/, with `\r` removed (~10 ms); an exported game reads `res://code_version.txt`
  instead, written by `tools/write_code_version.gd` in `export_client.ps1` just before
  exporting (gitignored, deleted after). **Never change VersionCheck's path, RPCs or
  their arguments**: old builds must still reach them. `SUMMARY version code=
  accepted= refused= timed_out=` (server; the smoke test checks both bots accepted and,
  in its restart phase, a `--fake-version` client refused with the message).
- **The server's tuning wins** (`Tuning.send_to_peer` on `VersionCheck.peer_verified`): every
  `data/*.cfg` value (with the server's `--tune` overrides) goes to a client as it
  connects (`var_to_bytes` + zstd, ~35 KB, reliable RPC on `/root/Tuning`); the client
  replaces its own (`Tuning.apply_packed`, its `--tune` ignored) and `Main` only makes
  the World after both the connection and the tuning (`_enter_world`). `Tuning.version`
  moves on every load; every class that caches tuning (`PlayerParams.current()`,
  `ItemDatabase`, `StatusDefs`, `GearScore`, `ClassDef`, `MasteryTree`, `EnemyParams`,
  `ProjectileParams`/`ProjectileVisual`, `ZoneParams`, `AimRay.tuned()`, `GatherNodeParams`, `TradeskillDefs`, `RecipeDefs`, `PerkDefs`) rebuilds when it
  does: **a new cache must do the same**. Friends' builds only need the same code
  (the version check above enforces it).
- **Lag compensation** (`[lag_compensation]` in network.cfg): the server records every
  player's and enemy's position each tick (`PositionHistory`, `World._record_positions`,
  after the sim, before the snapshot) and tests a player's melee/beam/ally-support
  hitbox against where targets stood on that input's `view_tick`
  (`World._lag_position`, clamped to `max_rewind`; never back past a one-tick jump over
  `teleport_distance`: respawn, Blink). Only the touch test is rewound: blocks,
  parries, facing, i-frames, backstab arcs, knockback and the aim raycast use current
  state. Projectiles, zones, shock rings and enemy swings aren't rewound.
  `SUMMARY lag_comp rewound_tests= rewind_ticks_avg= saved_hits=` (~8 ticks on
  localhost: 0.1 s delay + snapshot spacing).
- **Loot** (`World/Loot`, `LootSystem`; see "Loot"): reliable RPCs. Client → server
  `_request_pickup()` (no arguments: the server picks up the sender's own drops in
  reach of its server position), `_request_discard(uid)`, `_request_salvage(uid)`, `_request_equip(uid,
  equip_slot)` and `_request_unequip(equip_slot)`; server → that client only
  `_receive_drop(id, position, items)` (new or what's left of one),
  `_receive_drop_removed(id)`, `_receive_inventory(items, slots, equipment)`,
  `_receive_picked(items)` (beside the crosshair), `_receive_equip_started(text, ticks,
  equip_slot)` (the equip bar's label; the slot for a gear change) and
  `_receive_notice(text, action)` (action: beside the crosshair). Items travel as `Item.to_dict()`.
  Never in snapshots. The only sim state it touches is the equip time
  (`PlayerState.start_equip`, a server event) and, for weapon items, the loadout
  (through `BuildService.apply_weapons`).
- **Gathering** (`World/Gathering`, `GatheringSystem`; nodes are `Marker3D`s under
  `World/Map/GatherNodes` with `metadata/kind`, id = marker index on both sides; never in
  snapshots): client → server `_request_gather(node_id)`; server → all
  `_receive_all_nodes(bytes)` on join and `_receive_node_state(id, available)` on change.
  The server checks alive, range + `[gather] range_tolerance`, node available, the
  node kind's `level` in its tradeskill (`GatherNodeParams.level_error`: "Needs Mining
  40.", a feed notice; `GatheringSystem.tradeskills` gives the level), bag room, then `PlayerState.start_gather(ticks, anim, face_yaw)`: the **equip lock** (`equip_left`,
  walk-only, a server event), the body turned to the node (`yaw`) and `gather_anim`
  (gathering.cfg `animation`: 1 chop, 2 mine, 3 pick; 0 for crafting and gear; synced to
  everyone, cleared in `step()` as the lock runs out and by cancel/death). Leaving range, losing health, stagger/stun/force,
  death or the node running out cancels it (`cancel_equip`); the node keeps its charge.
  On finish: yield (+ `yield_bonus_hook`) into the bag as stacks (`LootSystem.give_resources`)
  and `gathered(peer, skill, kind, amount)`. **Tradeskills** (`World/Tradeskills`): wired in
  `World._ready`: `gathered` → `on_gathered` (XP), `time_multiplier_hook` /
  `yield_bonus_hook` → `World._gather_time_multiplier` / `_gather_bonus_yield` (the
  tradeskill's level × the class's gathering passive, by skill so every node kind of
  that skill counts). **Node tiers** (build order F2/F3, `design/progression.md`): tier 1
  (ore, wood, fiber; level 1), tier 2 (gloomsteel, frostbark, silkreed; level 20, 9
  placed on Ashvale's north near the Cragmaw camps, markers after the tier 1 ones), tier 3
  (cinderglass, scorched_cedar, ashbloom; level 45, not placed yet: they wait for their
  region). A client greys the F prompt ("Gloomsteel Vein: needs Mining 20",
  `GatheringSystem.prompt_locked`) of a node above its `local` level and leaves it off both
  maps until it has the level (Evan, 2026-12-21; `MapSource.node_shown`; the "Tier 2 node"
  legend entry too, `shows_tiered_nodes`; a quest's mark still shows its place).
  `MapIcons.draw_node`: tier 2/3 bigger, a tinted badge, a thick tier-coloured ring and tier pips; `GatherNodeVisual` takes the tier's palette and size
  (`TIER_PALETTES`, sRGB, made linear by `GatherNodeMeshes.lin`; tier 2 a blue tint,
  not winter: blue-green needles, a steel-blue crown, blue resin, `TIER_SCALES`); the bot skips locked nodes. Refining at the Forge per
  tier: 3 raw + 1 refined of the tier below (level 20 / 45). Every tier gathers and respawns
  like tier 1 (Evan: locked by level only). Tradeskill cap 200 (`tradeskills.cfg
  level_cap`; tier starts 1 / 20 / 45 / 80 / 130). Server → owner
  `_receive_skills(dict)` and `_receive_level_up(skill, from, to)`; no client requests;
  `add_xp(peer, skill, xp)` for crafting; every gain also sends the owner
  `_receive_xp(skill, xp)`, a "+25 Mining XP" feed line. Saved with the character (`join_xp` only for a
  character with no saved tradeskills; a save from before a skill was added loads it
  at level 1). **Skinning** (the "Follow the Red Stag" item): a gathering tradeskill
  whose "nodes" are bodies: an enemy kind with `[skinning]` in its file (item, amount,
  time, reach, skill, level, animation; `Skinning.params_for` reads it as
  GatherNodeParams, action "Skin"; only the Emberhart, `enemy_hart.cfg`) leaves a body
  (`World._damage_enemy` → `GatheringSystem.on_enemy_killed`, rewards-giving kills only)
  that each player in `Enemy.damaged_by` may skin once while it lies there (until its
  respawn: 45 s): server → each `_receive_skinnable(enemy_id, true)`, `false` once
  skinned or gone (`_prune_bodies`); client → server `_request_skin(enemy_id)` (F after
  nodes, before stations: `GatherNode.interact_choice`'s `body_targeted`,
  `Interact.SKIN`; prompt "[F] Skin Emberhart", `GatheringSystem.target_body`). The
  server checks `Skinning.start_error` (credit and not yet skinned, alive, not busy,
  reach + `[gather] range_tolerance`, level, bag room), then the same lock, busy bar
  ("Skinning Emberhart"), cancels (`Skinning.interruption`), time multiplier, bonus
  yield and `gathered(peer, skill, enemy kind, amount)` as a node (`_active` holds the
  negative enemy id), so Skinning XP (`node_xp` by enemy kind), character XP and quest
  `gather` objectives (target "skinning") follow. No tool item (the design's Skinning
  Knife isn't built). Tanning (refining): `cured_leather` (3 Emberhart Hide) at the
  Forge. `SUMMARY gathering ... skins= skin_started= skin_refused= hides= bodies=`,
  `SUMMARY client=N gathering ... skin_requests=` (no checks; the test map has no harts).
  **Crafting** (`World/Crafting`, `CraftingSystem`; stations are `Marker3D`s under
  `World/Map/Stations`: on the test map one Forge at (-7, 0, 17), ~31 m from the Husk
  homes, out of their leash + reach; stateless): client →
  server `_request_craft(station_id, recipe_id, quantity)`; the server checks range +
  `[crafting] range_tolerance`, level, materials and bag room after the inputs go
  (`CraftingRules.check`), runs one busy lock of craft time × quantity (`start_gather`,
  same cancels as gathering), and on finish applies it atomically (inputs taken then,
  rechecked), grants XP (`TradeskillSystem.on_crafted`) and sends the bag + feed line.
  **The station panel must stay open:** closing it (Esc, F, its X, range, another panel,
  death) sends `_request_cancel_craft()`, and any move/jump/dodge input at the station
  cancels on the server (`Player.last_move`/`last_buttons`), and on the client any such
  input closes the panel once you've stood still with it open (`CraftProgress.move_closes`).
  A cancelled batch still makes its whole finished pieces (`CraftProgress.pieces_done`,
  "(2 of 5 made)"); inputs are only taken for what's made, at the
  end. Server → owner `_receive_craft_started(recipe, qty, ticks)` / `_receive_craft_ended`
  drive the panel's progress bar (then the predicted `equip_left`); after a gear craft
  `_receive_crafted_gear(items)` (Item dicts) opens the result window. The bot walks to the
  Forge on purpose once it has materials (`CraftingSystem.bot_trip`).
  Recipes have `output_kind` "item" (refining) or "gear": each piece is its own
  `CraftingRules.roll_gear` → `LootRoller.roll_item` (server RNG) at a gear score range and
  rarity weights from the crafter's level (`TradeskillDefs.gear_score_range(level, tier)` /
  `gear_rarity_weights`, `tradeskills.cfg [crafting]`; Common 85% → 30%; never Legendary)
  and needs its own free bag slot. **Gear tier** (F4): a gear recipe's tier is its output
  item's items.cfg `tier` (`Recipe.gear_tier`; recipes have no tier key). Each tier has a
  band (`tier_gear_score_min`/`max`, `tier_start_level`: tier 1 120–199 from level 1, tier
  2 200–299 from 20, tier 3 300–399 from 45; tiers 4/5 400–499 / 500–599 from 80 / 130,
  no content yet); the roll is `gear_score_spread` (10) wide, at the band's bottom at the
  tier's start level and its top at the next tier's start (the last tier: the level cap),
  linear between, held at the top past it (tier 1: 120–130 at level 1, 189–199 from 20;
  tier 2 tops at 45, tier 3 at 80). Tier 2/3 recipes
  for every weapon and Ringmail/Wayfarer, Ashplate/Ashbloom armor (levels 20/23/25
  weapons, 23/25/28 armor; 45/48/51 and 48/51/55), from that tier's refined materials;
  `RecipeDefs.validate` refuses a level below its tier's start or a tier with no band. The
  Forge rows show "Tier N · GS a–b". Levels 1/4/8 (weapons) and 1/3/6 (Padded) within a
  tier add variety, not gear score. `SUMMARY crafting ... gear_made=`.
- **NPCs** (`World/Npcs`, `NpcSystem`, both sides; Q3 first part; `Marker3D`s under
  `World/Map/Npcs`, `metadata/npc` = a data/npcs.cfg `[npc_<id>]`, the string id is the
  network id; faces the marker's −Z; snapped like other markers (`GameMap.MARKER_GROUPS`);
  never in snapshots, no collider, not hit, not on the navmesh): client → server
  `_request_talk(npc_id: String)` (F, see "Controls") and `_request_option(npc_id,
  option_id)`; server → owner `_receive_dialogue(npc_id, data)` (`NpcDefs.dialogue`:
  `{npc, name, role, lines, options: [{id, text, kind}]}`). The server checks a player,
  alive, a known NPC, within `[talk] range + range_tolerance` of its own position
  (refusals: a feed notice), emits `talked(peer_id, npc_id)`, then `send_dialogue(peer,
  npc_id, lines := [])`: lines = the argument, else `lines_hook`, else the data's; options
  = `options_hook.call(peer, npc_id)` through `NpcDefs.clean_options` (`{id, text, kind
  "offer"/"turn_in"/"talk", reply?}`), remembered per peer: an option is accepted only if
  the last dialogue of that NPC offered it (and in range, alive) → `option_chosen(peer_id,
  npc_id, option_id)`, then the dialogue again with the option's `reply` lines and options
  asked afresh. Client: `mark_hook: Callable(npc_id) -> String` → `mark_for(npc_id)`
  ("", "offer", "turn_in"): the mark over the NPC (NpcVisual; NPCs aren't on the maps, a
  tracked quest's NPC gets a quest mark there: QuestTargets). Hooks unset = no options, data lines, no marks; QuestSystem sets
  `options_hook`, `mark_hook` and connects `talked`/`option_chosen` (see "Quests"). A
  `--bot` talks once to an NPC it comes within 0.9 × range of (the test map's stands
  beside the Forge, so both bots talk on their Forge trips), again (every 5 s at most)
  to one showing a quest mark, and picks a hand-in, else an offer
  (`NpcSystem.bot_option`, at most 6 a run; plain talk options never). `--dialogue-panel`: the nearest NPC's lines and sample options,
  shown locally. `SUMMARY npcs talks= options= refused= npcs=` (server, no smoke check),
  `SUMMARY client=N npcs talks_sent= dialogues= options_sent=`. Placed: Ashvale's Act 1
  cast (Maera Dawnplume (−3, 101) by the plaza brazier, Tovin Coalhand (6.4, 93.2) beside
  the Forge, Sergeant Corra Flintwing (−29, 110) inside the west gate, Archivist Oren
  Quillsong (−110, 8.5) at the west shrine; Hesta Furrowell (29, 100) inside the east
  gate, side quest "The Lantern for Bram"; Act 2's (`tests/test_act_2_quests.gd`): at
  Coldmarch Watch Captain Sela Rimebright (−50, −290), Hollis Brightbrand (−45, −289.5) at
  the signal fire (the Watch brazier) and Oren again (`oren_north`, (−40, −281)); at
  Lanternford Tamsin Fordwell (274.5, −270) by the ford's lanterns and Elder Wyn Haybright
  (246, −303); `tests/test_npcs.gd` keeps them on level open
  ground, clear of spawn rings, nodes, the Forge, props, the palisade, water and decor);
  the test map's Maera at (−9.2, 15) beside its Forge.
- **NPC looks and greetings**: npcs.cfg `class`, `weapon`, `body` (a firehawk with a whole
  core has a class): `NpcVisual` draws the class's own body where graphics.cfg has one (else
  the tinted placeholder) with its weapon in hand (`NpcWeapons`: the players' models, long
  ones upright), and turns to whoever it talks to. `lines` are greetings, one a visit in
  turn; `lines_after` {quest id: lines} replaces them once that quest is completed (the
  last listed one done wins).
- **Notes**: `NpcSystem.send_note(peer, title, lines)` shows words in the dialogue panel
  (kept until a conversation under way closes): interactables.cfg `[note_<object id>]`
  after a use, quests.cfg `letter_title`/`letter` once a quest completes.
- **The world as a player's quests change it** (`World/StoryWorld`, `StoryWorld`, clients
  with a screen only, drawing only): a `Terrain/Streams` node or a `head_gate` MapProp with
  `metadata/after_quest` + `after_step` runs, or stands open, once the local player has
  done that step; until then the bed is dry (`TerrainShape.set_stream_dry`,
  `MapWater.set_stream_flow`) and the gate shut (`MapProp.set_open`). Collision never
  changes. The Sunfall River waits for The River Comes Home. `metadata/on_stream` lets the
  map tests accept something standing at a stream.
- **Recall** (`World/Recall`, `RecallSystem`, both sides; towns are `Marker3D`s under
  `World/Map/Towns`, `metadata/name`, id = index): the recall key (B, `recall`) sends
  `_request_recall()` (no arguments: the server picks the town nearest the player,
  `RecallRules.nearest_town`). The server refuses (`RecallRules.start_error`, a feed
  notice) with no town on the map, dead, the cooldown running ("Recall ready in 3:12."),
  in combat (`combat_ticks` > 0, `data/recall.cfg [recall] out_of_combat`), or busy
  (a lock, attack/ability, roll, swap, stagger, forced move); else
  `PlayerState.start_gather(cast ticks, recall.cfg animation)` (the walk-only equip
  lock; gather_anim "recall": everyone sees it kneel, `[gather_recall]`) and the
  owner's busy bar "Recalling to <town>" (`LootSystem.show_busy_bar`). Moving, jumping,
  dodging (`CraftProgress.is_moving` on `Player.last_move`/`last_buttons`), losing
  health, stagger/stun/force, death or entering combat cancels it (`cancel_equip`, no
  cooldown; `RecallRules.interruption`, checked every tick and once more at the
  finish). On `Player.equip_finished` the server moves the player `World.SPAWN_RADIUS`
  m around the town (`World.teleport_player`: `note_teleport`, a server event, so no
  correction) and starts the `cooldown`, kept per character id (AccountService) while
  the server runs (relogging doesn't reset it; not saved, a restart does). Owner RPCs:
  `_receive_recall_ended(result, town)` (done/cancelled/refused, the town id on done; the
  bot and the client summary) and `_receive_cooldown(seconds)` (as the cooldown starts, on joining with
  one running, on a refusal during it: `send_cooldown`) → the HUD's "[B] Recall 3:12"
  line over the Wing slots, hidden while Recall is ready (`Hud.setup_recall`,
  `RecallRules.hud_text`/`seconds_left`; drawing only). **Long-recall veil** (drawing only, the
  recaller's screen): a cast from ≥ `[recall] transition_distance` m (150) from its town
  shows `RecallVeil` (World/Recall/Veil, layer 5, `ui/recall_veil.gdshader`: ember glow,
  rising sparks, the town's name): it rises over the predicted cast's last `[transition]
  fade_in` s, holds `hold` s once done, fades `fade_out` s; nameless fade on a
  cancel/refusal or after `wait_max` s (`RecallTransition`, pure, tested). Nothing new in snapshots or `PlayerState`. `SUMMARY recall requests=
  started= cancelled= done= refused= towns=` (server); the smoke test's restart-phase
  bot recalls (`--bot-recall`, 0.5 s cast) and checks done ≥ 1 with no correction.
- **Trade** (`World/Trade`, `TradeSystem`, rules in `TradeRules`; data/trade.cfg;
  never in snapshots, no `PlayerState`): reliable RPCs client → server
  `_request_trade(target_id)` (G at the player nearest the crosshair within `[trade]
  range`), `_request_answer(accept)`, `_request_offer(uid, count)` (count 0 = take it
  back; gear whole, a resource stack in part), `_request_confirm(revision, yes)`,
  `_request_cancel()`; server → that client `_receive_view(view)` (`TradeRules.view_for`
  + `mine_items`/`theirs_items`, `Item.to_dict()`s with the offered count) and
  `_receive_traded(partner, gave, got)`; notices through `LootSystem.notify`. The server
  checks the sender has a player and a bag, both alive, within range by its own
  positions and (`out_of_combat`) neither in combat (`combat_ticks`); an open trade
  is cancelled on leaving, defeat, distance past `range + range_tolerance` or combat.
  **Any offer change clears both confirmations and moves the revision on; a confirm
  names the revision it saw** (an older one is refused: no bait and switch). Both
  confirmed → `TradeRules.complete` swaps on bag copies first, then the real bags
  (gear keeps its rolls with a new uid, resources merge into stacks; the slots given
  away count as room); a failure moves nothing and clears the confirmations. Both
  bags go out through `LootSystem.bag_changed` (feed lines) and both characters are
  written at once in one transaction (`SaveService.save_now`). A bag that changes
  mid-trade (`LootSystem.save_changed` → `on_bag_changed`) drops what's gone from its
  offer. Equipped gear isn't in the bag, so it can't be offered. Y/N answer a trade
  request only while no party invite waits. Closing the panel any way (Esc, Cancel,
  another `modal_ui` panel) cancels the trade. `--bot`: the lower peer id asks the
  nearest player once it holds a resource (the higher one too after 6 s,
  `BOT_HIGHER_ASKS_MS`); a bot accepts every request, offers 1 of a resource if it has
  one and confirms once either side has offered (`TradeSystem.bot_should_confirm`), so
  a bot with an empty bag still completes a trade; one trade per bot (bots never open the panel: it would
  close their Forge panel). `SUMMARY trade requested= completed= cancelled=
  items_moved=` (server; the smoke test checks a completed trade, with `range` 100 and
  `out_of_combat` off) and `SUMMARY client=N trade completed=`.
- **Accounts** (`/root/Main/Accounts`, `AccountService`, made by `Main` on both sides
  before any World; build order 3.2): the server opens the database at start (`--db=`,
  default `user://newer_world.db`; `:memory:` for the screenshot script, a fresh
  `build/smoke/restart.db` for the smoke test;
  quits if it can't). A client, once connected and holding the server's tuning, logs
  in, and only makes its World after choosing a character. Reliable RPCs: client →
  server `_request_login(account, password, create)`, `_request_create_character(name,
  class_id)`, `_request_play(character_id)`, `_request_delete_character(character_id)` (one
  of the account's, not while playing; answered with `_receive_characters`),
  `_request_rename_character(character_id, new_name)` (same; free, once per
  `[rename] cooldown_days` (7) per character: `AccountRules.rename_error(..., now)` (the
  account's, a new name, the name rules and filter, the cooldown; a change of case alone
  doesn't start it, `starts_rename_cooldown`), then `Persistence.rename_character` (unique
  ignoring case; the name and schema 3's `renamed_at`, unix seconds); the list's Rename opens
  a name field, OK/Cancel, "<old> is now <new>.", greyed with `AccountRules.available_text`
  while waiting, `--menu-preview=rename`), `_request_leave_world()` (**Character select**,
  session 103: the O panel's footer button; refused while dead or, with `[character_select]
  out_of_combat`, in combat, `AccountRules.leave_world_error`; else the character is saved
  and leaves the World like a disconnect (`Net.leave_world(peer)`: `player_leaving` then
  `player_left`) while the peer stays connected and logged in, answered with
  `_receive_left_world(error, characters)`; the client frees its World (`Main._free_world`)
  and shows the character list; `--bot-reselect[=S]` does it S s after joining and plays
  the same character again; `SUMMARY accounts ... world_leaves=`, the smoke test's restart
  phase checks it); server → that client `_receive_login(error,
  account, characters)`, `_receive_characters(error, characters)` (entries `{id, name,
  class_id, rename_in}`), `_receive_play(error)`. **Names** (`AccountService.names`, a
  `PlayerNames`, peer id → character name, both sides; never in snapshots, so it
  doesn't depend on who is in view): when a peer chooses a character (just before its
  `_receive_play`) the server sends it `_receive_names({peer: name})` for everyone
  playing, itself included, and every other playing peer `_receive_name(peer, name)`;
  a playing peer leaving sends the rest `_receive_name_removed(peer)` (only to
  connected peers: `Net.is_peer_connected`). Clients emit `name_changed(peer)`.
  Nameplates, party frames and party notices draw `AccountService.player_name(node,
  peer)`: the name, or "Player N" until it arrives. The server checks `AccountRules`
  (data/accounts.cfg; names unique ignoring case in the schema), one login per account,
  that the character is the account's, and hashes with `PasswordHash` (PBKDF2,
  `[password] iterations`, ~0.3 s) on a `WorkerThreadPool` task polled in `_process`
  (the database stays on the main thread). Login failures say only "Wrong account name
  or password." **Limits** (`[login]` in data/accounts.cfg): failed logins (wrong
  password or unknown account) are counted per peer, per account name (ignoring case)
  and per remote IP (`LoginThrottle`, three of them); `max_failures` 5 (address:
  `address_max_failures` 20) within `failure_window` 60 s lock that key for `lockout`
  60 s, and while any of an attempt's keys is locked it's refused with "Too many
  attempts. Try again in N s." before any hash runs (creating an account checks the
  lock too; a success clears the peer's and the account's counts, not the address's).
  A verified peer that hasn't chosen a character within `timeout` (300 s, from
  `VersionCheck.peer_verified`) gets `_receive_disconnect_reason(text)` ("Disconnected:
  took too long to log in.", shown on the address screen like a version refusal) and
  is disconnected. `World._client_ready()` (no arguments) spawns
  `AccountService.character_of(peer)`'s class; a peer that hasn't chosen one is
  ignored. Logging out = disconnecting (the session dies with the peer). **Net signals:**
  world systems (party, trade, crafting, loot, names...) listen to `Net.player_leaving` /
  `player_left` (a character leaving the World: a disconnect or Character select);
  `peer_left` is the connection only (AccountService sessions, VersionCheck). A new
  character is stored with its class's default build (then see "Saving"); an in-game
  class change doesn't touch the stored class, so the other class's saved build is
  refused on the next join (logged) and its gear goes back to the bag. `--bot`
  logs in alone (`start_bot`): account `--account=` (default `bot_<peer id>`, or the id as letters when the name
  filter reads its digits as a word, `bot_account_name`; made if
  missing), character `--character=` (default "Bot" + the peer id as letters), made
  with `--class=`. `SUMMARY accounts logins= accounts_created= characters_created=
  plays= refused= characters_deleted= throttled= lockouts= login_timeouts=
  characters_renamed=` (the smoke test checks every bot made both and played; the
  last four unchecked).
  **Name filter** (`data/name_filter.cfg`, `AccountRules.blocked_name`, account and character
  names): lower-cased, look-alike digits/symbols as letters, non-letters dropped, `allowed`
  words cut out; refused if it contains a `contains` word (also with repeats squeezed, for
  words of 4+ letters once squeezed) or is exactly a `whole` word: "That name isn't allowed."
- **Progression** (`World/Progression`, `ProgressionSystem`, both sides; build order 4):
  server only grants XP. A kill (`World._damage_enemy` → `on_enemy_killed`) gives every
  player in `Enemy.damaged_by` the enemy file's `[progression] kill_xp`, and its
  `mastery_xp` split by damage per weapon (`damaged_by[peer]` = weapon id → damage;
  `World._credited_weapon`: the weapon out when it landed, "" during a Wing ability;
  `Progression.mastery_split`); **every tradeskill XP gain from a gather or craft gives
  character XP too** (`TradeskillSystem.xp_earned` → `on_tradeskill_xp`,
  `[sources] tradeskill_xp_fraction` 1.0 of it, even at the skill's cap; developer's
  rule: no action gives a specific XP without character XP).
  `grant` → server → owner `_receive_progress(dict)`, `_receive_xp(xp, mastery)` ("+50 XP
  +40 Spear" feed line), `_receive_level_up(weapon_id, from, to)` ("" = character);
  `save_changed`; `points_changed` → `BuildService.on_points_changed`. Clients: `local`,
  the HUD's XP bar (`Hud.setup_progression`). **Tree points from levels:**
  `BuildService.set_points` (join, after restoring the save; class change; level-up)
  puts `Progression.weapon_points`/`wing_points` into `CharacterBuild.set_point_limits`,
  which cuts trees over them (`MasteryTree.fit`, logged); `validate`/`can_add`/`prune`
  take the limit; the limits reach the owner in `_receive_build` (`to_dict(true)`), not
  saves. `data/testing.cfg [progression] full_points` = no limits (the smoke test).
  **Level bonus** (levels 21-30): Wing points past the Wing tree's budget (22, full at
  level 20) are class bonus points (`set_points` → `CharacterBuild.level_bonus_points`,
  sent to the owner; `Player.set_level_bonus`), each worth the class file's
  `[level_bonus] stat`/`per_point` (`ClassDef.level_bonus`, `level_bonus_text`):
  server-only `max_health` (Juggernaut, `Player.max_health`), `damage` (Fighter,
  `damage_multiplier`), `healing` (Paladin, `_heal_player`); sim (synced owner-only ints
  in thousandths, `PlayerState.set_level_bonus`, a server event) `move_speed` (Assassin,
  `bonus_move_multiplier` in `PlayerMovement`), `dodge_cost` (Ranger, `dodge_cost`),
  `ember_cost` (Mage, `ember_cost_of`: every Ember cost check and spend goes through it).
  K's Wings tab and the level-up line show it.
  `SUMMARY progression ... kills_credited= gathers= xp_granted= mastery_xp_granted=
  level_ups= mastery_level_ups= xp_lines=`.
- **Quests** (`World/Quests`, `QuestSystem`, both sides; rules `QuestRules`, data
  `data/quests.cfg`; never in snapshots or `PlayerState`. Content: Act 1 1.1-1.5, Ashvale's
  final The Ash on the Ridge, Act 2 `last_signal` (2.1, Oren → Sela; pass camp, Hollis,
  10 Frostbark delivered), `shards_of_the_ward` (2.2, Sela → Oren north; 4 Gloamwardens,
  `ward_shard` ×4, all kept; 2.3 gives one back as it starts), `stopped_harvest` (2.4,
  Tamsin; Sunfall Fields Husks, `ember_sheaf` ×4, the sundial calendar, Wyn), the side
  quests): the server alone moves
  objectives on, from what it already sees: kills (`World._damage_enemy` →
  `on_enemy_killed`: everyone in `Enemy.damaged_by`, the kind and `Enemy.camp`), gathers
  (`GatheringSystem.gathered` → `on_gathered`, units; target = node kind or skill),
  crafts (`CraftingSystem.crafted(peer, recipe_id, made)` → `on_crafted`), reach (every
  `[rules] reach_interval` s from the server position, only players with a reach
  objective open), and two calls for NPCs/objects to make: **`on_talked(peer: int,
  npc_id: String) -> bool`** and **`on_interacted(peer: int, target_id: String) ->
  bool`** (true if a quest moved; an interact objective with an `item` only counts
  while the bag holds one and takes it: the feathercores laid in the brazier, session
  107). Events count only toward the current step; a step
  is done when all its objectives are; a `turn_in` NPC adds a last step
  (`Step.turn_in`) that a plain talk doesn't move: only handing in through that NPC's
  dialogue (`QuestRules.turn_in`). **NPC dialogue** (Q3; separate
  conversations 2026-12-21, Evan: a list of topics): each quest is its own
  conversation at an NPC. The server's `NpcSystem.options_hook` =
  `QuestSystem.npc_options` → `QuestRules.npc_options(npc, level, held, topic)` (pure,
  tested), one option per quest: hand-ins ("Complete: <name>", `complete:<quest>`), open
  talk objectives and deliveries whose items are held ("Continue: <name>",
  `continue:<quest>`, `visits_to`), then offers ("Quest: <name>", `offer:<quest>`,
  `offers_from`: `accept_error` is ""). **An offer is told before it is taken**: its page
  has "I'll do it" (`accept:<quest>`) and "Not now" (`later`); a lone offer is told as the
  talk starts; either answer ends the conversation when nothing else is waiting
  (`page_hook` = `npc_page`: `quest`, `stage`, `ends`, and `hint`: what this NPC offers
  from a higher level, `offers_later`). Nothing moves until one is picked, except when a
  single "Continue" is all the NPC has: `on_talked` goes straight into it.
  `option_chosen` → `_on_npc_option` → `accept` / `hand_in` / `visit` (that quest only,
  `QuestRules.on_visit`) sets the peer's page (`_pages`: quest id, lines): its name as
  the panel's title (`title_hook`), only its text (`lines_hook`: `offer_text` else
  `summary`, `complete_text`, or the objective's `says` in quests.cfg) and only its own
  options plus "Something else" (`topics`, back to the list) while other quests wait. A
  refused pick shows the list. A test checks every talk/deliver step has `says` (not a
  first talk done by taking the quest).
  Clients: `NpcSystem.mark_hook` =
  `QuestSystem.npc_mark` → `QuestRules.npc_mark(npc, level, held)` on `local` at
  `ProgressionSystem.local`'s level. Open talk objectives and deliveries with
  enough items across replicated bag stacks show the same gold mark as final
  hand-ins, ahead of offers. The mark and the options use the same rules.
  `QuestDefs.validate_npcs` checks givers, turn-ins and talk targets against npcs.cfg;
  a non-`auto` quest needs a giver. Placeholders: Husks on the Road (Corra gives),
  Ore for the Forge (Tovin gives and takes), The West Shrine (Corra gives, Oren takes),
  First Ember (Maera gives and takes, not auto: the bots' NPC path on the test map). Server
  `accept(peer, quest_id, npc = "") -> String` (refusal or ""; a non-`auto` quest needs
  its `giver` as `npc`), `abandon(peer, quest_id)`. Completion is at once: XP and
  mastery XP for the weapon out through `ProgressionSystem.grant` (level-ups, feed
  lines), items (gear rolled at its rarity/GS clamped to its tier's band, or resource
  stacks) into the bag all or none (`QuestRules.put_in_bag`, bag copy first); **no room
  = the quest waits, ready**, one notice, and completes when the bag next changes
  (`LootSystem.save_changed` → `on_bag_changed`). Client → server reliable
  `_request_accept(quest_id)` (auto quests), `_request_abandon(quest_id)`; server →
  owner `_receive_quests(QuestRules.to_dict())` (join, every change) and
  `_receive_line(text, refused)` (feed: "Quest accepted: X", "X: Husks slain 2/3",
  "Quest complete: X", refusals); client copy `local`. Saved: `CharacterSave.quests`
  (schema 3 `quests` column, in the fingerprint), `save_changed` on every change;
  unknown saved ids dropped and logged (`dropped_ids=`). `--bot` accepts
  `data/testing.cfg [quests] bot_quests` after its first state. Client UI: the quest
  log (J, `QuestLogPanel`) and the tracker (`QuestTracker`), both from `local`, redrawn on
  the `local_changed` signal (emitted in `_receive_quests`); see the ui/ layout.
  **Tradeskill gates and rewards** (Iron Under Ice): a quest's `requires_skills`
  ({skill: level}) is checked in `accept_error` through `QuestRules.skill_level`
  (a Callable; the server's = `TradeskillSystem.level`, a client's = its `local`
  copy, set by QuestSystem; unset = 0), so the giver shows no offer or "!" until
  it's met; `skill_xp` ({skill: XP}) is granted on completion through
  `TradeskillSystem.grant_xp` (feed line, level-ups, and `xp_earned`, so character
  XP too); an `items` entry `{"class_weapon": true, "tier": N, "rarity", "gear_score"}`
  is the first items.cfg weapon of that tier for the weapon out at completion
  (`QuestRules.class_weapon_item`; `reward_items(..., weapon_type)`). Quests:
  `iron_under_ice` (Tovin → Sela, Mining 20: `tovins_letter`, Frostgate's Gloamwarden
  + 3 Husks, 12 Gloomsteel Ore, 4 ingots consumed at the hand-in) and
  `bark_that_wont_burn` (Tovin → Hollis, Logging 20: `tovins_note`, Rimewood's
  Gloamwarden + 3 Thornlings, 12 Frostbark, 4 planks); both 900 XP, 600/400 skill
  XP, a Rare tier 2 class weapon GS 215, min_level 15. First Iron, The Last Signal
  and The Stopped Harvest got their design's skill_xp. `validate_skills` checks the
  skill ids. Tests: tests/test_quest_skill_rewards.gd, tests/test_iron_under_ice.gd.
  `SUMMARY quests accepted= objectives_advanced= completed= abandoned= refused=
  steps_done= reward_waits= active_now= dropped_ids= npc_accepts= turn_ins= quest_drops=
  deliveries= items_given= items_taken= rebirths= loot_unlocks= skill_xp=` (server, no smoke check) and
  `SUMMARY client=N quests updates= active= completed= lines_seen=`.
  **Follow the Red Stag** (`red_stag`, Tovin's side quest after The Waking Core;
  tests/test_red_stag.gd): talk (taking it), reach the Emberhart meadow (−72, 150),
  kill 3 `hart` + skin 3 (one step, so skins between kills count), craft 1
  `cured_leather`, hand in to Tovin (consumes 1): 1800 XP, `skill_xp` 200 Skinning
  (with its character XP, like every tradeskill gain), 3 Cured Leather, and the
  Strapped Padded recipes: a recipe's `requires_quest` (recipes.cfg, validated against
  quests.cfg) = `CraftingRules.learned_error` (pure) refuses it on the server
  (`CraftingSystem._craft_error`, `completed_quests(peer)`) and greys it in the Forge
  panel ("Learned in the quest Follow the Red Stag.") until that quest is completed;
  the bot skips such recipes.
  **Act 1 kinds and quest items** (Q5): `ember` (`at_least` N, or `settle_to` N: out of
  combat, `combat_ticks` 0, within `[rules] ember_tolerance`; checked on the reach timer,
  `QuestRules.on_ember`), `rebirth` (`World._rebirth` → `on_rebirth(peer)`),
  `quest_drop` (target/camp like kill, `item`, `chance`: each kill-credited holder of an
  open one rolls it in `on_enemy_killed` (server RNG, `QuestRules.quest_drops`), one item
  into the bag; progress = how many the bag holds, `on_items`, rechecked on every bag
  change and new step; put it after a rebirth step to gate it), `deliver` (target NPC,
  `item`, `count`: `on_talked` hands over held items, `QuestRules.on_deliver`), a step's
  `step_N_give` (items as it's done) and a quest's `consume` (taken at completion, one
  bag copy with the rewards; a `turn_in` hand-in is refused without them,
  `consume_error`). **Quest items** = items.cfg resources with `quest=true`
  (`ItemDef.quest`; `ember_thorn`, `brazier_brand`, `cold_feather_clasp`, glyphs
  thorn/brand/clasp/letter in `ItemIcon`): stack, always fit (`Inventory.add_stack(...,
  past_capacity)`), refused by trades (`TradeRules.QUEST_ITEM`), salvage and recipes
  (`RecipeDefs.validate`), hidden from the Forge's resource list, can't be discarded
  while a quest not completed names them (`QuestRules.keeps_item` via
  `LootSystem.keeps_quest_item`), taken from the bag on abandoning
  (`items_left_behind`: unless another active quest names them). Tests:
  tests/test_quest_objectives.gd, tests/test_quest_system_items.gd.
  **Reach holding an item and sense arcs** (2.3 The Pull at Frostfang): a `reach`
  objective with an `item` counts only while the bag holds one (`QuestRules.on_reach(x,
  z, held)`, nothing taken; `QuestSystem._check_reach` passes the bag). Any objective may
  carry `"sense"` (`{"x", "z"}` or a list: `Objective.sense`; a bad entry fails
  `validate()`): **client drawing only**, the server ignores it and sends nothing new.
  While the objective is open in its quest's current step (`QuestRules.sense_points` on
  `QuestSystem.local`, via `MapSource.sense_points`) the minimap's rim (`Minimap._draw_sense`,
  round or square, along `MinimapMath.frame_edge`) and the full map (round your arrow)
  draw one arc per point toward it, cold blue → pale → warm orange, wider, thicker and
  pulsing faster as it warms (`SenseMath`, ui/sense_math.gd, pure apart from
  `draw_arc`): warmth = `facing_share` × facing (1 with the camera looking at it, 0 at
  `cold_angle`° off) + the rest × nearness (1 within `near_distance`, 0 at
  `max_distance`); data/minimap.cfg `[sense]`. A sense point needs no objective there
  (2.3's cold pull toward Rime Hollow). Tests: tests/test_quest_sense.gd (also 2.3 on
  the real data and map).
  **Carried statuses** (Q6, The Thaw): items.cfg `carry_status` (resources; validated)
  = a status the server keeps on whoever has the item in the bag: every loot.cfg
  `[carried] check_interval` s `World._step_carried_statuses` applies it (full time),
  refreshes it once under half is left, removes it once the item leaves the bag
  (`CarriedStatus.action`, pure, tests/test_carried_status.gd); each a server event
  (`PlayerState.apply_status`/`remove_status`), so prediction stays exact. The Frozen
  Heartcore's Heavy Cold (×0.75 walking). `SUMMARY loot_carry applied= removed=`.
  **The Thaw** (`the_thaw`, Act 2's 2.5 merged with Coldmarch's zone final quest, Sela at
  Coldmarch Watch; requires `stopped_harvest` after the Act 2 merge): Oren at the signal
  fire, reach Rime Hollow, kill the 2 Gloamwardens of camp `rime_warden`, kill the Rime
  Warden (its `frozen_heartcore`, quest_drop 1.0), lay it in `frostfang_ring` (the
  Frostfang Stones, (5.5, −334.5); the step gives a `thawed_coal`), deliver the coal to
  Hollis, hand in to Sela: 3000 XP, 800 mastery, Epic Ringmail Hauberk GS 290,
  `unlocks_loot_tier=3`. Not built: the relit fire turning gold and the running ford.
  Tests: tests/test_the_thaw.gd (a walkthrough, tier 3 drops only after it, placement).
  **Defend events** (`World/Defend`, `DefendSystem`; rules `DefendEvent`; quests.cfg
  `[defend_<id>]`: `at` (an interactable id), `duration`, `radius`, `leave_grace`,
  `spawn_distance`, `waves` [{at, kind, count, gear_score}], `rewards`, `corpse_time`,
  feed texts): a `defend` objective (target = the event id) opens it; a finished use of
  its `at` interactable starts it (`InteractSystem.finish_interact` → `try_start`; one
  per spot; everyone with the objective open standing inside defends it). Each tick
  (server): defenders inside the radius, living and defeated → `DefendEvent.step`:
  waves due (`World.spawn_event_enemy`: an ordinary `Enemy`, `temporary` (never
  respawns; body removed `corpse_time` after it falls, `_step_temporary_enemies`), home =
  the spot, alerted on the defenders inside, id `DefendEvent.enemy_id` = -(1000000 +
  interactable index × 1000 + wave × 100 + slot), so `placed_gear_score` reads the wave's
  GS on every machine; no loot/XP/quest credit unless `rewards`); won when the time runs
  out (every defender inside, alive or not, gets `QuestSystem.on_defended`), failed after
  `leave_grace` s with no living defender inside, or at once when the defenders inside
  are all down; then the living wave enemies leave. A failed one stays open: use the
  spot again. Owner RPCs `_receive_defend(event, spot, text)` ("52 s to hold" / "return
  within 3 s!", on change) and `_receive_defend_ended` → `QuestSystem.defend_status` →
  the tracker line (`tracker_suffixes`). `SUMMARY defend started= won= failed_left=
  failed_fell= wave_enemies= removed= running_now=`, `SUMMARY quests ... defends_won=`,
  `SUMMARY client=N defend updates= running=`. Checked by hand on the test map with
  `--tune` (a bot that dies: failed_fell; a short one: won, 0 corrections).
  **Lost items** (items.cfg `lost_on_death`/`lost_on_recall`/`lost_text`, resources):
  `World._kill_player` (a Rebirth too) and `RecallSystem.finish_recall` call
  `LootSystem.lose_items` (`LostItems`), a feed line each; `SUMMARY loot_lost death= recall=`.
  **Quest-gated recipes**: recipes.cfg `quest` (a quest id): listed and craftable only
  while it's under way (`CraftingRules.listed`/`quest_error`; CraftingSystem `quests`),
  and only such a recipe may output a quest item (`RecipeDefs.validate`).
  **The bridge chapter** (after `the_thaw`; tests/test_bridge_quests.gd): `the_river_comes_home`
  (Tamsin; the head gate at (341, −246), Wyn, the named Seer `TheReeve` at the Millrace,
  its key, defend `head_gate_flood`), `names_on_the_wall` (Sela; the named Husks
  `EddaFrostholt`, `JorenPinewhistle`, `MarrecSnowden`, a badge each to Hollis) and, after the
  river, `not_among_them` (Oren north → Tovin; marks at the Frostfang Stones and the great
  brazier, Tovin's Half-Clasp, Oren's letter).
  **The Sundial's Long Shadow** (`sundial_long_shadow`, Elder Wyn, turn-in Wyn): reach
  the Sundial, 5 Sunfall Fields + 3 Millrace Husks, 10 Silkreed gathered + a Harvest
  Sheaf woven (`recipe_harvest_sheaf`, spinning 1, quest-gated), lay the sheaf and the
  Harvest Flame (from `lanternford_flame`; lost on death/Recall) at `sundial_foot`, hold
  `harvest_rite` (60 s, radius 12, Seers GS 250: 2 at 0 s, 2 at 25 s, 1 at 45 s): 1200
  XP, a Rare Wayfarer Hood GS 240 (stand-in). Not built: 300 Harvesting XP, the class
  weapon reward, the dial's brazier as a spawn shrine. tests/test_sundial_long_shadow.gd.
- **Quest interactables** (`World/Interact`, `InteractSystem`, both sides; Q5; rules
  `QuestInteractable`, data/interactables.cfg; never in snapshots; no new `PlayerState`):
  `Marker3D`s under `World/Map/Interactables` (`metadata/id` = what an `interact`
  objective's target names, `metadata/name`, optional `verb` (default `[rules] verb`
  "Use") and `cast_time` (s; default `[rules] cast_time` 1.5); snapped to the ground; each
  id once per map). Ashvale: `plaza_brazier` ("Kneel at the great brazier", just south of
  the plaza's TownBrazier, (0, 103.6)); the test map has the same id by the Test Yard
  (12, 14), so one quest works on both. An object is usable, and its "[F] <verb> <name>"
  prompt shows (quest colour), only while one of the player's quests has an open
  interact objective for it (`QuestRules.open_targets("interact")`: the client reads
  `QuestSystem.local`, the server its own rules). F's order: loot > NPC > interactable >
  node > station (`GatherNode.interact_choice`'s `use_targeted`, `Interact.USE`).
  Client → server reliable `_request_interact(id)`; the server checks
  `QuestInteractable.start_error` (known, alive, `range` + `range_tolerance` by its own
  positions, wanted now, not busy, `out_of_combat` (false)), then
  `PlayerState.start_gather(ticks, [rules] animation ("kneel": Recall's clips, quicker, seen by
  everyone), yaw toward the object)` (the walk-only lock, a server event) and the
  owner's busy bar "<verb> <name>" (`LootSystem.show_busy_bar`). Moving, jumping,
  dodging, being hurt, staggered, moved or defeated cancels it
  (`QuestInteractable.interruption`, every tick and once more at the end; notices via
  `LootSystem.notify`). On `Player.equip_finished` → `finish_interact` →
  `QuestSystem.on_interacted(peer, id)`. `--bot-interact` (with `--bot`): uses a wanted
  interactable within `range` once (stands still meanwhile, `InteractSystem.bot_step`
  from World's bot input); Act 1's quests use `plaza_brazier` (1.1) and
  `fallen_husk_west` ("Kneel beside a fallen Husk", (−49, 94) by the west road, out of the
  Husks' reach, 1.3). **Bodies:** its `metadata/body_kind` "husk" makes every dead enemy of
  that kind the object too (`InteractSystem.bodies_of`, `QuestInteractable.nearest_place`,
  on both sides), and while it's wanted a client draws a body lying at the marker.
  **Marks in the world** (`QuestMarks`, World/Interact/Marks, client drawing only): a gold
  `QuestMark` (the diamond NpcVisual uses too) over every wanted object and over a
  stationary enemy an open objective's `place` names (the training dummy);
  Act 2's 2.4 `sundial_calendar` ("Read the calendar on the Harvest Sundial", (255, −387),
  south of its plinth);
  `seer_cart` ("Search the Seers' cart", (44, −449) at Coldmarch's Divide ruins, a
  crate and a barrel `MapProp` beside it for now, 2.3);
  `lanternford_flame` (Lanternford's brazier, (240, −311.6)) and `sundial_foot`
  ((255, −396), the Sundial's north side) for "The Sundial's Long Shadow";
  the smoke test's bot quests don't, so nothing in it does. **Which ones a player may
  use** is `QuestRules.wanted_interactables(sources, held, running)`: open interact
  targets, **sources** (interactables.cfg `[source_<object id>] item`/`text`,
  `Settings.sources`: usable while an open objective names the item and the bag holds
  none; a use puts one in the bag through `QuestSystem.give_items`) and the spot of an
  open defend objective's event while none runs there (both sides: the server's
  `InteractSystem.server_wanted`, the client's `wanted_ids`). `SUMMARY interact requests= started= done= cancelled= refused= objects= items_given=`
  (server, no check), `SUMMARY client=N interact sent= done=`.
- **Journal** (`World/Journal`, `JournalSystem`, both sides; `game/journal/`,
  data/journal.cfg; never in snapshots): character XP paid once per character for each
  place walked into (server position, every `[rules] check_interval` s), lore page read,
  first kill of a kind (`World._damage_enemy`, kill credit), first gather/skin of a node
  kind, first craft of a recipe (by gear tier; quest-only recipes none). Clients request
  nothing here. Positions are x/z in the data file, not markers in the map scene; pages
  reuse World/Interact (`JournalSystem.interactables()`, appended after the map's own, ids
  `page:<id>`, wanted until read) and its lock. Server → owner `_receive_journal(dict)`
  (join and each find) and `_receive_found(category, id, xp)`; the XP itself goes through
  `ProgressionSystem.grant`. Saved inside the `progression` part under
  `CharacterSave.JOURNAL_KEY` (no schema change; older builds ignore it). A new enemy or
  node kind needs its line in `[firsts]`; a new region its places and pages (a test checks
  Ashvale's pages stand in the open). `SUMMARY journal places= pages= kills= gathers=
  crafts= xp= places_on_map= pages_on_map=`, `SUMMARY client=N journal found=` (no checks).
- **Fishing** (`World/Fishing`, `FishingSystem`, both sides; `game/fishing/`,
  data/fishing.cfg; never in snapshots): F facing water, last in F's order
  (`Interact.FISH`), sends `_request_cast()`; the server finds the water from its own
  position and aim (`FishingRules.cast_point`: ponds and streams, `cast_max` m), locks
  the angler with the walk-only gather lock (`GATHER_ANIMS` "fish", the same length every
  cast so it tells nothing) and picks a bite moment only it knows. F again =
  `_request_pull()`: early or later than `hook_window` + `hook_grace` loses it, else a fish
  by region and level goes in the bag and `caught` feeds tradeskills, progression, quests
  and the journal like a gather. Server → owner `_receive_cast/_bite/_ended`.
  `FishingLines` draws everyone's line and float from the drawn pose, nothing sent. The
  test map has no water. `SUMMARY fishing casts= caught= early= missed= interrupted=
  refused=` (no check). A new region needs fish weights; a new fish needs its item,
  `node_xp` and `[firsts]` (tests/test_fishing.gd).
- **Cooking and meals**: a `campfire` station (stations.cfg; seven on Ashvale's map, last
  under `Stations`) and the "cooking" tradeskill, on the ordinary crafting path. A meal is
  a resource with `eat_status` (items.cfg), a status with `meal=true`
  (status_effects.cfg `status_meal_*`, 15 min, one at a time, cleared by defeat, not
  saved). Eat in the bag → `LootSystem._request_eat(uid)` → `Meals.eat_error` (alive,
  not busy, out of combat) → `Meals.eat`, a server event. Quests' and the map's station
  marks go by the recipe's own station (`QuestTargets.stations_for`).
  tests/test_cooking.gd.
- **Saving** (`World/Saves`, `SaveService`, server only, no RPCs; build order 3.3):
  `World._client_ready` loads the chosen character (`load_character`: Persistence +
  `drop_unknown_items`, logged) and rebuilds it through the normal paths:
  `ProgressionSystem.add_player(peer, save)` first (`CharacterSave.progression`, schema
  2's `progression` column; levels clamped to the current caps; its levels give the
  tree points), `BuildService.setup_player(player, class, save)` (class default +
  `restore_build`, then `set_points`; refused parts logged, `SUMMARY saves
  refused_parts=`), `LootSystem.add_player(peer, save)` (bag capacity from data/; saved
  gear the class can't wear or weapon items off the loadout go back to the bag, past
  capacity if need be), full health with the gear, `TradeskillSystem.add_player(peer,
  save)`, `QuestSystem.add_player(peer, save)` (schema 3's `quests` column); then `track`. Writes go through
  `Persistence.save_characters` (one transaction) on the main thread, from
  `CharacterSave.capture` of the live objects: everyone every `[save] interval` s
  (data/saving.cfg), a character `after_change` s after its first unsaved change (the
  `save_changed(peer)` signals: `BuildService.send_build` without an error, every
  `LootSystem._send_inventory`, every tradeskill or progression XP gain, every quest
  change; `SaveSchedule` holds the
  rules), on leaving the World (`Net.player_leaving`, emitted just before `player_left` so every
  system still has the peer's data; a disconnect or Character select) and at shutdown (`Main._save_before_quitting`:
  `--quit-after` or closing the window; a killed process loses at most `interval`).
  **An action under way isn't saved:** a save is the state before it (an equip still
  has the item in the bag, a gather has yielded nothing, a craft's inputs are taken at
  the end); leaving mid-craft keeps the inputs and loses the batch, finished pieces
  included. Not saved: health, Ember, cooldowns, statuses, position, party, ground
  drops. Logs `[server] loaded/saved <name> (<reason>): bag= equipped= skill_levels=
  skill_xp= fp=<CharacterSave.fingerprint>` (saves only on leave/shutdown unless
  `--verbose`); `SUMMARY saves loads= writes= periodic= change= leave= shutdown=
  failed= dropped_items= refused_parts=` (characters per reason).
- **Builds** (`World/Builds`, `BuildService`): `World._client_ready()` spawns the
  character chosen at login with its saved `CharacterBuild` (see "Accounts", "Saving"). Reliable RPCs: client → server `_request_mastery(weapon_id, nodes,
  slots)` (a whole tree allocation + Q/E/R ability ids: a free respec),
  `_request_wings(nodes, slots)` (the Wing tree allocation + Z/C ability ids) and
  `_request_weapons(weapons)`; server → client `_receive_build(build_dict, error)` after
  every request and on join. The server validates (class weapon list, mastery rules, not
  mid-attack/ability/swap) and puts what affects the sim (equipped weapon ids, slotted
  ability indices, Wing set and slots) into `PlayerState.set_loadout` / `set_wings`,
  server events, so it reaches the client through snapshots. Passive/upgrade nodes are
  server-only damage/stamina/damage-taken modifiers, never sim state.
- **Changing class in-game** (a test tool, `data/testing.cfg [class_change] enabled`;
  turn it off before playtests with other people): the K panel's Class picker sends
  `_request_class(class_id)`. The server refuses it unless enabled, a real other class,
  and `PlayerState.class_change_error()` is "" (alive, out of combat: `combat_ticks` 0,
  not mid-attack/ability/swap/gear change, roll, stagger or forced move), and
  `LootSystem.check_class_change` (bag room for the gear that must come off). Then a
  clean start: `PlayerState.reset_for_class_change` (full stamina, no statuses, Ember at
  resting, every cooldown and spare charge cleared, first weapon out; a server event),
  `Player.reset_class_state` (server-only counters, Ward, Phoenix Blessing), the new
  class's default `CharacterBuild` + `apply_to_state`, `LootSystem.class_changed`
  (`Equipment.slots_off_for_class`: other classes' weapons and Wing Enhancement back to
  the bag), full health, `_receive_build`. Zones and projectiles already out stay until
  they end. Counted in `BuildService.class_changes`.
- **On-floor is synced state**: `PlayerMovement` reads `PlayerState.on_floor` (set after
  each `move_and_slide`), never `body.is_on_floor()` directly, so a restored state
  carries it. The body's own flag (`is_on_floor()`, which the next `move_and_slide` snaps
  by) is set to the restored state's after a reconcile, both ways
  (`PlayerMovement.match_floor_flag`; a landed prediction's stale flag made a replay
  from the air snap early: the join-time corrections at seq 7–10, fixed 2026-12-16).
  Server-side teleports (respawn) should still land exactly on the ground.
- **Hair rewinds**: from identical states the two machines' physics can still settle a body
  up to 0.8 mm apart in height, which a slide along a crate's corner may grow to
  centimetres. So `Player._reconcile` takes the server's position whenever it isn't
  exactly equal; under `RECONCILE_TOLERANCE` (1 cm) it's uncounted (`hair=` on `net_feel`).
- **Remote players**: drawn `interpolation_delay` seconds in the past, interpolated
  between snapshots on a render clock synced to server ticks (`RenderClock`: the median
  arrival of the last 40 snapshots, delayed up to `interpolation_extra_max` s more when
  they come unevenly; it speeds up or slows down by at most 10%, never runs backwards, and
  jumps only past 0.25 s). A body that was drawn past a gap glides to where it really is
  (`RemoteGlide`, `[client] remote_smoothing`, `remote_snap_distance`). Roll and i-frame visuals
  come from the interpolated `PlayerState`. A teleport between two snapshots snaps
  instead of gliding (`PlayerState.ticks_since_teleport`). Past its newest sample (a
  rotated or lost snapshot) a remote player or enemy carries on at the last two samples'
  velocity for up to `[client] extrapolate_max` (0.1) s, unless faster than
  `extrapolate_max_speed` (`SnapshotGap`), so it neither freezes nor flips to idle.
  **View fades** (drawing only, `ViewFade` in core/view_fade.gd, pure, tested): one
  coming into view fades in over `[client] view_fade_in` s, one leaving fades out over
  `view_fade_out` as a ghost under `World/Ghosts` (out of Players/Enemies: no hits,
  snapshots or counters; `out_of_view=` unchanged; one coming back replaces its ghost
  from the same progress) (`World._fade_view`/`_step_view_fades`). Not on the first
  snapshot, after the local player moved over `view_fade_jump` m between two snapshots,
  or for a body nearer than `view_fade_near` × enter_radius (those pop). The fade
  multiplies alpha only: the veil's (`Player._show`), the enemy tint's
  (`EnemyLook.apply_tint(..., alpha)`), the nameplate's (`Player.fade_label`); a
  player's weapons, wings and tool (shared materials) hide below `CARRIED_FROM` 0.5.
  **No hitch** (session 103): `FadePrewarm` (game/world/fade_prewarm.gd, World/FadePrewarm,
  client) keeps a copy of every material in each transparency mode the fade uses
  (`keep(key, materials)`), draws them as specks for 3 frames and builds a hidden enemy of
  each kind once, so a fade never compiles a shader mid-play (tests/test_fade_prewarm.gd;
  measured spikes 15-16 of 20 → 0).
- **Hit display sync** (`HitDisplayQueue`, pure, tested): `_receive_hit` carries the
  server tick of the hit; a hit someone else landed (remote player, enemy, their
  bleed/zone; the local player as target too) shows its number/flash/label when
  `render_tick()` reaches that tick (`World._show_due_hits` in `_process`), at most
  `[client] hit_display_max_delay` s (`hit_display_sync` off = on arrival). Own hits,
  counters, bot reads and the respawn banner stay immediate; a target gone by then
  is skipped. Remote projectiles fly on the render clock, so their hit lands with the
  drawn projectile. `SUMMARY client=N hit_display hits_received= hits_shown= held=
  dropped_held= hit_delay_avg_ms=` (~105 ms on localhost; no check).
- **ENet's packet throttle is off** (`Net._disable_packet_throttle`, both directions).
  Left on, it drops unreliable packets (inputs, snapshots) in bursts whenever ping
  spikes, e.g. while several clients start at once; enough to defeat input
  redundancy, so the server skips inputs ("never arrived" in `--verbose`) and clients
  get corrections that feel like lag.
- **A silent peer is dropped after `[server] silence_timeout` s** (network.cfg, 20;
  `Net._allow_long_silence`, both directions). ENet's own 5 s threw clients out while
  Ashvale loaded (~7.5 s on Evan's PC, no packets answered meanwhile).
- Players don't collide with each other (layer 2, mask 1). The world is layer 1.
- **All simulated state lives in `PlayerState`** (plus position/velocity). If something
  affects the sim and isn't in `to_array()`, reconciliation will break. Anything that
  changes the sim goes in `PlayerState.step` or `PlayerMovement.step`, which both server
  and prediction run. Keep them deterministic: no randomness, no `Input`, durations in ticks.
- **`PlayerState.to_array()` layout**: indices 0–26 as listed in `to_array()`; 27 =
  `StatusEffects.to_packed()` (`PackedInt32Array`, 4 ints per status: index into
  `StatusDefs`, stacks, ticks left, ticks elapsed); 28–30 = forced movement (see below);
  31 = `dodge_cooldown` (ticks after a roll before the next, `[dodge] cooldown`);
  32 = `ember` (float); 33 = `wing_set` (class id, "" = no Wings); 34 = one
  `PackedInt32Array` (kept small for snapshot size): `[combat_ticks, rebirth_left,
  rebirth_cooldown, rebirth_charges, Z slot, C slot, equip_left, free_move_mask,
  charge_mask, spare_charges, decoy_active, beam_pitch, bonus_move_pm, bonus_dodge_cut_pm,
  bonus_ember_cut_pm (the level bonus, owner-only), air_jumps (owner-only), air_jumps_used,
  jump_held (owner-only; the jump bit on the last step, updated every step: a ground jump needs a fresh press unless movement.cfg `[jump] repeat_while_held`, and so does Second Wind's double jump, session 78), gear_stamina_milli,
  gear_regen_pm (gear's max stamina in thousandths of a point and stamina regen in
  thousandths, owner-only; `set_gear_stamina`), gather_anim (the gathering clip,
  `GATHER_ANIMS` index, kept in `view_array()`), gather_ticks (that gather's whole
  length, kept in `view_array()`: every machine fits the swings into it),
  light_step (the light combo step, kept in `view_array()`: which swing to draw),
  combo_ticks (the combo window, owner-only), Wing cooldowns by pool index
  without trailing zeros]`
  (before the Wing cooldowns also wing_level and gliding (both in `view_array()`), glide_spent and
  glide_cooldown and guard_regen_pm (owner-only; Steady Hands' extra stamina regen while blocking, in
  thousandths, `set_guard_regen`); `PACKED_WING_HEADER` = 29; new small ints can go in that header too; `beam_pitch` = the aim pitch in whole degrees while a beam runs, drawing-only: kept in `view_array()`, not compared in `matches()`); 35 =
  `attack_speed_carry` (float, Rampage: see "Attack speed" under Status effects); 36 =
  ammo, a `PackedInt32Array` `[spent slot0, spent slot1, timer slot0, timer slot1,
  attack_ammo]` (Throwing Knives magazine; `attack_ammo` = knives a partial heavy took;
  zeros in `view_array()`). `decoy_active` (owner-only) is set by the server while the
  player's decoy is out (`World.sync_decoy_flag`, a server event): Shadow Swap's
  `needs_decoy`.
  Append new fields at the end. **Snapshot size** (`SUMMARY net` on the server; the
  smoke test fails a snapshot over 1360 bytes, ENet's 1392-byte MTU less the RPC
  header): with the string table (session 84) own entry ~190–220 bytes, each other
  player ~140–160, each enemy ~30–45 (before it: ~200–240, ~145–175, ~40–45); smoke
  test with 2 bots: max 496–513 bytes (626 before; the 2-player entries the same run
  measured: own 224 → 202, other 166 → 145), `-Bots 6` on Linux: max 1,058 (1,228–1,277
  before; Godot's Variant encoding was ~1.4 KB for 2 players). About 7 players and 8
  enemies **in view** fit one packet; interest management keeps the rest out, and
  rotation (above) keeps a crowd in one spot under 1360 bytes.
  Enemy snapshots: `[id, kind, position, yaw, mode, attack_tick, health, dead,
  statuses (same packing)]`.
- **I-frames**: `PlayerState.is_invulnerable(params)`: a dodge's window, or an ability's
  `iframe_start`/`iframe_end` (Vault). Clients flash the body white while it's true.
- **Forced movement** is sim state too: `PlayerState.force` (a `ForcedMotion`: horizontal
  velocity, ticks left, pending launch speed) is entries 28 (velocity), 29 (ticks) and 30
  (launch) of `to_array()`. The server starts it (`start_force`, a server
  event); `PlayerMovement` applies it on both sides, so the client replays it exactly.
- **Projectiles are never in snapshots** (packet size). `World/Projectiles`
  (`ProjectileSystem`, both sides) sends reliable events to the clients picked at the
  throw (`_send_spawn`, see interest above; the thrower always): on a throw
  `_receive_spawn(id, kind, owner, origin, velocity, server_tick)`, then
  `_receive_event(id, type, age, position)`: `type` 0 = TURN (a returning one turned
  back: its timer, a wall or its pierce), else `Projectile.END_*` (1 hit, 2 wall, 3
  expired, 4 caught) with where it stopped; `age` = steps flown. Clients fly a copy with
  the same `Projectile.step` math and apply each event when their copy reaches that age.
  Other players' throws run on the render clock (age = render tick − spawn tick), so they
  leave the thrower as drawn. The local player's own throw shows at once: its predicted
  attack reaching the release tick emits `Player.projectile_released` (also on the server,
  which throws the real one) and the client makes a cosmetic copy on its own clock; the
  server's spawn confirms the oldest unconfirmed copy of that kind (unconfirmed after 0.5 s:
  removed), and late events rewind it to the event and re-fly the difference. Nothing
  about projectiles touches the thrower's predicted sim beyond the attack timeline, so they
  cause no corrections. **Server-steered** kinds (`bounces`: Ricochet, `homing_turn`:
  Seeker Spark) send `_receive_redirect(id, age, position, velocity, bounce)` (event type
  `EVENT_REDIRECT` 5) when the server changes their course (each bounce; homing every
  `HOMING_SYNC_ANGLE` of turn); clients rewind their copy to it like a TURN, and draw
  it gliding onto the new path (`CorrectionSmoothing`, `ProjectileSystem.smooth_redirect`,
  network.cfg `[client] redirect_smoothing`); bounces and jumps over
  `redirect_snap_distance` snap.
  **Impacts** (client only, cosmetic): `ProjectileSystem._impact` draws a
  `ProjectileImpactVisual` only when a copy reaches the server's END_* event (and
  for each bounce redirect), never on a copy's own end, so once per projectile;
  seeded by its server id (`ProjectileImpact.seed_for`), prewarmed with the looks.
  A copy whose flight ends on its own stays, hidden, up to `KEEP_TICKS` (2 s) for
  that event; an own copy unconfirmed past `UNCONFIRMED_TICKS` is hidden, not
  removed, until then, so a late spawn (ping spike, short lifetime) confirms it
  instead of drawing the throw a second time (`is_drawn`). `SUMMARY client=N ...
  impacts=`.
  **Embedded knives** (session 41): light/heavy knives (`embeds="embedded_knife"`) that
  damage a target stay in it (`EmbeddedKnives`, server; the `embedded_knife` status shows
  the count; at most 8 per thrower, 10 s; missed knives just drop). Recall
  (`recalls="embedded_knife"`) strikes each target once for its damage × that target's
  knives, then cosmetic `knife_recall` projectiles (`hits=false`) fly back.

## Player model (session 72)

- **Drawing only.** The capsule collision, `PlayerState`, `PlayerMovement` and
  snapshots don't know about the model; the server never builds it (`Player._ready`
  returns first). `CharacterModel` (under `RollPivot`, origin at the feet) instances
  the Y Bot, swaps its AnimationPlayer's libraries for one shared library built once
  from the clip FBXs (`CharacterModel.library()`: each file's `mixamo_com` take; the
  one-shot clips' hips pinned horizontally, `_pin_hips`, since Mixamo's attacks step
  2.6 m and its death falls 1.2 m back) and runs it in manual callback mode.
- **Class bodies** (2026-12-20, Astra's Fighter handoff v1): `CharacterModel.body` (a key
  `<class>_<male|female>`, set before it enters the tree) picks `data/graphics.cfg
  [body_<key>]` (`model`, `own_materials`, `y_offset` drawing-only lift, `wings`) when
  `[character] class_bodies` is true; anything else draws `[character] model` (the Y Bot:
  NPCs, the Ember Double, classes without a body). Models are loaded once per path in
  `preload_assets`. The character's body ("male"/"female", schema 5 `characters.body`,
  "" = before the choice = male) is picked on Create (`--body=` for bots); the server
  sends each playing peer's key with its name (`AccountService.bodies`, `body_of`,
  `body_key`), and `World._spawn_client_player` sets `Player.body`. The key is taken
  when entering the world (a class change keeps the old body until the next login).
  A body with `wings`: `Wing_Left`/`Wing_Right` meshes with "Flight" and "Arc" blend
  shapes, `show_wings(progress)` (Astra's driver: Flight = smoothstep, Arc = 4t(1-t));
  `Player._show_phoenix` drives them from its wing angle (0 = folded, always showing)
  and hides the code's box wings. `[character] sword_model`/`shield_model` replace the
  SwordPivot/ShieldPivot boxes with a model at the pivot's origin (its grip point).
  Ranger v1.9 (`assets/characters/ranger_v19`) shares the Fighter feet and wing helpers.
  The optional `ranger_pose` in graphics.cfg runs between clip blending and foot correction.
  `Player` supplies the drawn weapon and attack tick. The pose maps the authored draw,
  reload and cast to AttackParams.projectile_tick and total_ticks. ProjectileVisual takes
  over at release. The server still owns every trajectory. The local inventory supplies
  tier IDs. Other clients use base models for the replicated weapon type. The three wrap
  scenes per sex contain only the fitted surfaces and rig from the studio exports.
  See `tests/test_ranger_pose.gd` for gear changes, release, stride and cast checks.
  Tests: `test_class_bodies.gd` (every clip's tracks resolve on both Fighters).
  Handoff v2 (same day): files in `assets/characters/fighter_v2/` sharing one `Textures/`
  folder (weapons too); no `y_offset` (a "Ground" bone parents the Hips, 63 bones); the
  wings are the "Flight"/"Arc" blend shapes on the single body mesh `Firehawk` (every
  surface mesh with "Flight" is driven). Distance LOD: `lod1_model` (same skeleton,
  material order and shapes), `lod_distance`, `lod_hysteresis`; `update_lod(eye)` swaps
  each mesh's `mesh` keeping its override materials and wing weights, called from
  `show_pick` with the camera position.
  Handoff v3 (same day): `assets/characters/fighter_v3/`, the body `Firehawk` (8
  surfaces, no shapes) and a separate `Wings` mesh (Flight/Arc), both under Skeleton3D
  and both swapped by the LOD. `wing_helper` (Astra's `fighter_wings.gd`: collect,
  prepare = vertex tint on, also on the far wings when cached, pose) and `pose_helper`
  (`fighter_pose.gd`, one per body, `female` picks its points from
  `contact_points.json`, which must stay beside it and is in the export filter):
  `show_pick` calls `restore()` first (before any pose is read or held) and
  `finish(wing progress, grounded, 0.0)` last; grounded = `CharacterModel.contact`
  (Player: on the floor and alive) and `contact_clip(clip)` (not rolls, jumps, vault,
  dives, leap, death, kneels, herb picking) and no dive pitch.
  Handoff v4 (same day) replaces v3's files: `assets/characters/fighter_v4/` (same
  layout, plus `Textures/wood_albedo.jpg` for the shield's back); `finish` gets a fourth
  argument, the heavy wind-up weight (`heavy_weight(clip seconds)` while `attack_heavy`
  plays), which turns the sword hand clear of the folded wings; the leg fix now bends
  thigh and shin and keeps the foot's angle. Wing FX v1
  (`assets/characters/wing_fx/`: `fighter_enhancement.gd` + its shader, `[body_*]
  wing_fx`): `set_wing_tier(0-5)` puts the shader on the Wings surface (0 = the
  feathers' own copy back), `refresh(far)` after each LOD swap, `set_progress` from
  `show_wings`. Wing FX v2 (same day) replaced the helper and shader: `show_look`
  passes the body's alpha, tint and hit flash to `set_visuals`, so the effect stays on
  through fades and hits. Pose fix v4.1: Astra's `fighter_pose.gd` takes the wing
  roots' rest place and angle relative to the chest (they turned off the back in
  `attack_light`'s spin before); the fifth `finish` argument is ignored. Crest (female
  only, `[body_fighter_female] crest_helper` = `fighter_v4/crest.gd`): a head
  attachment kept at every distance; its material joins `_own` (tinted and faded with
  the body) or takes `set_materials`' override. Tiers 1-3 = Cinder/Gloaming/Kindled Plumes: LootSystem's
  `_receive_inventory` calls `Player.show_wing_enhancement` for the local player only
  (other clients don't get worn Wing Enhancements yet); `--wing-fx=N` shows tier N
  on every Fighter (4 and 5 are Astra's concepts, no item).
- **Astra's environment kits** (2026-12-20, branch `claude/astra-environment-v2`):
  `AstraArt.wanted(kit)` (`game/maps/astra_art.gd`; false headless and in the editor)
  reads `data/graphics.cfg [astra_art]` `hold`, `wilds`, `cragmaw`. Drawing only:
  colliders, heights and placement are the code-built ones on every machine. `hold`:
  `Palisade` draws Astra's stretch per wall segment (`stretch_transform`, one
  MultiMesh) and a gate model per gate (`gate_transform`, never mirrored; posts within
  1 cm of the collider posts); `MapProp.astra_model` maps brazier (bowl only, light
  kept) and stall (`metadata/model = "blue"` picks the blue awning) to
  `assets/environment/ashvale_hold/`. `wilds`: `MapDecor` draws each tree/rock variant
  with `WildsMeshes` keys (`assets/environment/wilds/Models/`, one shared
  `wilds.gdshader` material with the region leaf tint from INSTANCE_CUSTOM; sway follows
  `[tree_sway]`), far copies in the 128 m cells and a near MultiMesh per model swapped by
  `DecorLod` (`near_tree_distance`, `near_rock_distance`, `near_margin`,
  `near_interval`; far instances are zero-scaled while near). `leaf.res`/`spruce.res`
  come from `tools/bake_wilds_masks.gd` (Astra's bake, path changed). `cragmaw`:
  `looks/crag_look.gd` hides the code golem and plays
  `assets/enemies/cragmaw/cragmaw_visual.tscn` (Astra's script) with `slam_seconds`
  mapping the server's windup/active/recovery ticks onto the 1.2 s / 1.35 s clip
  marks; the code golem is `crag_stone_look.gd` (Cinderhide and Rime Warden extend it).
  `terrain`: Astra's Terrain v3 ground pass in `terrain.gdshader` (grass/dirt
  redistribution, pebbles, plaza setts from `sett_cell`, a small normal relief), drawn
  only inside `ashvale_area` = the "ashvale" region's rect from `data/regions.cfg`
  (fading in over `terrain_fade` m inside it) around `town_center` = the Plaza marker
  (`Terrain._set_ashvale_area` → `TerrainTextures.set_ashvale_area`); a zero rect
  (other maps, switch off) leaves the ground as before. Files now: Cragmaw v4, Hold v3.
  Creatures (2026-12-21): `husk`, `cinder_seer`, `emberhart`, `thornling` (and
  `cragmaw`) go through `looks/astra_creature.gd`: `attach()` hides the code parts and
  mounts `assets/enemies/<kind>/<kind>_visual.tscn` (Astra's wrapper script) at the
  feet, tints each of its materials, and `pose()` feeds `pose_seconds` with
  `phase_seconds()` (the kind's [attack] phases mapped onto the clip's own windup /
  active / recovery seconds), the drawn speed (signed for the Seer and Thornling, which
  back away) and walked distance. Animated glow (heat, eyes) is passed to
  `set_base_emission` after posing. Four-legged bodies (Emberhart,
  Thornling) call `tips_over()` instead: `looks/side_fall.gd` (SideFall, pure maths,
  `tests/test_side_fall.gd`) tips the model onto its side with its lowest hull point on
  the ground every frame, turns each leg as one rigid piece about its hip (Astra's leg
  pieces are siblings, not a chain: never turn one alone) and twists the head until
  the antlers rest on the ground. Flat ground assumed.
  `enemy_lod`: `assets/enemies/lod/enemy_lod.gd` (Astra's) swaps the Cragmaw, Emberhart
  and Thornling meshes for far ones by camera distance, keeping the material overrides.
  `enemy_merge` (`looks/merged_parts.gd`, 2026-12-22; not the two bosses): every part was a
  draw call per material and pass (12 Husks and Seers: 852 a frame on Forward+, now 144).
  The parts stay, hidden, posed by Astra's scripts and SideFall as before; `sync()` copies
  their places to the bones of one joined mesh (`Merged`, beside the model, never in it:
  SideFall walks the model's meshes). A script that hides or shows a part at run time only
  works for one that casts no shadow (the Seer's orb), which is left out. `EnemyLook.apply_tint`
  skips materials whose tint didn't change: set colours only through `set_base_*`.
  `tests/test_astra_art.gd`. Deaths (2026-12-21): `dead()` → `_collapse()` turns the
  body over `fall_curve()` (fall, small bounce) and lets parts two or more levels under
  the model sag toward the ground (no bones, so no real ragdoll); `pose()` revives.
  AstraCreature holds its look only through a WeakRef (`_look` is a getter): a strong
  reference both ways leaked every creature. `clock_override` drives `_now()` in renders.
- **Fighter wings and the floor** (2026-12-21): `game/player/wing_ground.gd` (`WingGround`),
  made by `CharacterModel` when `[body_*] wing_floor_margin` >= 0. After the pose helper
  each frame (not on DEATH) it swings each wing root just enough (bisection) that the
  wing's lowest feather point is above the floor (skeleton y 0) by the margin; in ROLL it
  first lifts the Hips so the body joints stay `ROLL_FLESH` up. Flat floor assumed.
- **Camera walls** (2026-12-21): `Player._clear_arm_length()` sphere-casts pivot →
  shoulder (shrinking `_spring_arm.position.x`) then back along the arm; `_place_camera`
  uses the shorter of that and the SpringArm's hit length. AimRay still uses the full
  shoulder offset.
- **Camera and trees** (2026-12-21): tree trunks collide in bodies of their own
  (`MapDecor/Trunks`, `World/Gathering/Trunks`, `CameraPass.body`, group
  `camera_passes`), still layer 1; only the camera's casts leave them out. Rocks and
  everything else still stop it. Trees near the line from the camera to the player's
  chest are dithered see-through (`see_through.gdshaderinc` in `wilds`, `harvest`,
  `model_sway` and `model_tree` shaders; global shader parameter `see_through_focus`,
  declared in project.godot, set by `Player._place_camera`; `camera.cfg [trees]
  see_through_radius`); shadows and the minimap picture don't fade. A new tree shader
  must include it, and new trunk colliders must go in a `CameraPass.body`.
- **Ground cover** (2026-12-21): a region with `forest_share` in `data/regions.cfg` gets a
  `GroundCover` (`game/maps/ground_cover.gd`, `RegionRules.Region.cover`): forest from a
  150 m noise, groves from a 45 m one, thresholds sampled so the shares are exact over
  the rectangle, `density_at` ramping over EDGE. `MapDecor` skips covered rectangles in
  the map scatter (`DecorScatter.skip_rects`) and fills them with `scatter_cover` (trees,
  rocks; seeded, collide as before; none in the editor). Client-only `_build_plants`:
  Wilds v4 grass/daisy/amber by `*_plants`, reeds round ponds, 32 m cells, no shadows.
  **Node clusters** (2026-12-22, `tools/gather_clusters.gd`): wood stands 2 to 4 and
  fiber 3 to 6 together (wood among trees, fiber in the open; ore alone), 366 nodes in all, plain
  markers written into the scene by the tool: `Godot --headless
  res://tools/gather_clusters.tscn -- --map=ashvale [--ore=<kind>:<region>:<count>]
  [--regrow=wood|fiber] [--write]` (safe to run again: only lone markers grow;
  `--regrow` rolls every cluster's size anew, after changing the tool's SIZES). Both maps draw one icon per
  cluster (`MapSource.node_icons`, data/minimap.cfg `[nodes] cluster_merge`). Trees don't
  glow (harvest.gdshader `glint` 0 on wood; no motes). `GatheringSystem._process` picks a
  few nodes' near or far model a frame; nodes aren't drawn past the `[decor]` view
  distances. `tests/test_gather_clusters.gd`.
  Ashvale's 36 extra nodes (Wood12-29, Ore11-18, Fiber11-20) were placed once by the
  cover and are plain markers now. `tests/test_ground_cover.gd`.
- **Drawing cost of the ground and trees** (2026-12-24, drawing only): the ground is one
  mesh per `[ground] cell_size` (128 m) cell (`GroundCells`, pure, tested;
  `Terrain._build_ground`), whole in the editor and headless. Astra's trees cast no shadow
  themselves: `MapDecor._place_shadows` draws their far models as SHADOWS_ONLY MultiMeshes
  in `[decor] tree_shadow_cell_size` (64 m) cells with `wilds_shadow.gdshader` (cut-out
  only; the breeze is shared, `wilds_sway.gdshaderinc`). 0 in either = the old way.
  Measure with `tools\fps_tour.ps1` (`-Compare` old against new, `-Detail` the cost of each
  part, `-Shots`; `tools/fps_tour.gd`: fixed spots, no server, drawn off screen at `-Size`).
  Its cloud numbers (lavapipe) are only good against each other, run alone.
- **Drawing-code cost per frame** (2026-12-24): on a fast graphics card the client's
  scripts can hold the frame rate back, so nothing walks all nodes, NPCs or quests every
  frame: F's prompt (`LootSystem.PROMPT_INTERVAL`), NPC quest marks (`NpcSystem.
  MARKS_INTERVAL`) and the bottom bar's fit (`Hud.FIT_INTERVAL`) run on short timers, the
  HUD's texts once per physics tick (`World._hud_tick`), and an NPC outside the camera's
  view holds its pose (`NpcVisual.in_view`; past 20 m it moves at 20 a second).
- **Exit cleanup** (2026-12-21): `Main._exit_tree` calls `StaticCaches.clear_all()`
  (`core/static_caches.gd`), which empties the static vars of loaded scripts under
  res://game, core and assets (read from source, so a no-op without it). New static
  caches of Objects need nothing more; avoid RefCounted cycles (use WeakRef).
- **Which model and its materials** (2026-12-20): `data/graphics.cfg [character]`
  `model` (default the Y Bot, `CharacterModel.MODEL_PATH`, also the fallback when the
  path doesn't load) and `own_materials`. False (default): `set_materials` paints
  every mesh with `material_override` (the player's flat colour, NPC tints). True (an
  artist's textured model, e.g. Astra's .glb): each body copies each surface's own
  `BaseMaterial3D` into a surface override (`_copy_own_materials`, per body: the
  imported ones are shared), and `Player._show` calls `show_look(tint, sheen)` every
  frame: the hit/parry/invulnerable/armour/death colours multiply the textures
  (`CharacterModel.tinted`; `_base_color` becomes white), the fade/veil alpha turns
  opaque surfaces to alpha blending (`EnemyLook.faded_transparency`; the copies are
  in `FadePrewarm.keep("player", ...)`), and hyper armour's metallic/roughness
  replace each surface's own. NPCs show the textures untinted; the Ember Double
  passes `own=false` and keeps its glow. Meshes are found anywhere under the model
  (a .glb may nest them). `tests/test_character_look.gd`.
- **Which clip:** `Player._animate_body` → `PlayerAnimation.pick` from the drawn state
  (predicted for the local player, interpolated for others; ground speed from velocity
  or the two snapshots), in this order: death (seeked; a Rebirth plays it backwards as
  the body rises; it ends before the clip's stutter step, and blends out over
  `[roll] blend_out`, `PlayerAnimation.blend_from`) > stagger or forced movement >
  the attack's move > in the air > guard standing still > idle/walk/run by speed (play
  rate = speed / the clip's own foot speed). **Attacks are seeked** through a
  `PlayerAnimation.Move` (a clip and its start, `hit_start`, `hit_end`, end marks):
  windup → start..`hit_start`, the hit windows (or the projectile/zone tick) →
  `hit_start..hit_end`, recovery → the rest up to end (`PlayerAnimation.attack_time`),
  so retuning an attack keeps the swing on its hit window. A new swing on the clip
  just shown (seeked time jumping back over `[attack_restart] min_jump`,
  `PlayerAnimation.restarted`; whole body `pick.swing`, or the overlay's
  `upper_seek`) blends from the last pose shown over `[attack_restart] blend`
  (`CharacterModel._hold_on_restart`/`_blend_from_held`: every bone, or the upper
  body's + hips; drawing only). Light and heavy are
  `[attack_light]`/`[attack_heavy]` (same keys as a move; the light is
  `gather_chop`'s flat cross-body swing, no pirouette; a light combo's step N
  plays `[attack_light_N]` (move `light_N`) if there is one, else the light:
  the Broadsword's step 2 the cross slash's rising backhand, step 3
  `gather_mine`'s overhead strike; `PlayerAnimation.move_of`; a move's
  `upper_only=true` plays it as the anchored overlay standing still too, over
  the idle (the guard when blocking), `PlayerAnimation.upper_only`, and its
  `hips_follow` replaces `[attack_moving]`'s (`pick.upper_follow`): step 2 has
  both (0), since `cross_slash` from 0.55 starts with the hips turned ~105° and
  the right foot stepped 0.73 m in, then steps back while the left foot slides
  0.34 m under the pinned hips); an ability or Wing ability plays the move
  `[ability_moves]` names (`[move_<id>]` sections; two moves can share a clip),
  else the heavy; `"guard"` = no move, the guard as if blocking (Twin Guard, Shield
  Charge's dash: running legs + the guard overlay); `"none"` (`NO_MOVE`) = no swing at
  all, the body as without the attack (nothing uses it now). A parry's window counts as
  its strike (`strike_ticks`: Riposte's `[move_parry]` sweeps up over it). A move's
  optional `recovery_clip` (`recovery_start`/`recovery_end`) plays another clip over the
  recovery (`PlayerAnimation.move_clip`: Tripwire's `[move_kneel]`, `kneel_down` then
  `kneel_up`, whole body). Lunge (`[move_lunge]`, `lunge`), Rising Cut
  (`[move_uppercut]`, `rising_cut`, whole body) have their own clips (2026-12-13).
  Lunge's 0.4 s windup (2026-12-16) shows the clip's draw-back first, with no travel;
  its dash (0.2-0.45 s, 18 m/s) starts as the clip's front foot lifts and ends just
  after the hit window opens (comments in `[move_lunge]`, `[ability_lunge]`).
  **Dives** (`dive=true`, `[move_dive]`: Diving Strike, `dive_strike`, hips capped) are seeked by how far through the
  dash the leap is (`dive_time`) and pitch the body forward about `RollPivot`
  (`dive_pitch` → `pick.pitch`, `[dive]`; the hilted weapons point ahead of the head,
  `Player._dive_lead`); its `leap_dive` comes down in a straight line (`leap_lift`). **Spins:** Whirlwind
  Edge and Spinning Staves (one heavy hit each) play `[move_spin]` (`spin_attack`, in
  `whole_body`); Vortex and Talon Spin (3 hits) play `[move_fast_spin]`: the heavy
  clip with the whole model turned in code (`spin_turns` over the hit windows after a
  `spin_windback`; `PlayerAnimation.model_spin`/`spin_for`, added to `_model`'s yaw in
  `Player._show`). **Stabs** (the Riposte
  counter, Perforate) play `[move_stab]`; its `per_window=true` stabs once per hit
  window (`PlayerAnimation.window_time`: each window plays `hit_start..hit_end`, the
  gap after it plays that back), and a spear or sword in a `LEVEL_THRUSTS` clip points
  straight ahead of the body, blade leading (`Player._hold_weapons`,
  `CharacterModel.point_toward`). In the throw clip the spear (Javelin Cast) points
  ahead and `[move_throw] spear_pitch` up, its point leading. **Vault** plays `[move_vault]`
  (`vault`, `HIPS_CAPPED`): the windup is the crouch and spring (start..hit_start);
  from the windup's end to the recovery a move with `air_top` is seeked by the drawn
  vertical speed, not ticks (`PlayerAnimation.flight_time`, like `jump_time`: the
  launch's take-off speed = hit_start, level = air_top, falling as fast = hit_end,
  held for a longer fall), so an early landing on a ledge still lands from the
  dive; landing skips to the recovery (hit_end..end, the combat landing). Always
  whole-body. Its spear still points down from the hand while rising
  (`Player._vault_plant`). **Jumps** (`[jump]`,
  `[jump_running]` from `run_from`): off the floor (`PlayerState.on_floor`, synced),
  shown at once when rising faster than half `jump_velocity`, else after `air_delay`
  (a step down shouldn't flash it); seeked by the drawn vertical speed (take-off →
  start, the top halfway, falling as fast → end, `PlayerAnimation.jump_time`). The jump
  and leap clips' hips never rise above their start (`HIPS_CAPPED`: the sim or
  `leap_height` lifts the body). **Weapon guards** (`[weapon_blocks]`: spear →
  `block_spear`, dual weapons → `block_dual`, else the shield `block`): held still at
  the clip's `hold`, standing or on the upper body (`upper_time`). The spear guard
  gets a code correction (`CharacterModel.straighten_spear_guard`, by the clip's
  weight, after the overlay): the chest turned upright and square (`[block_spear]
  chest_lean`), then two-bone IK puts the hands on a level shaft across the body
  (`hands_apart`/`hands_height`/`hands_ahead`; the shaft slides `shaft_slide` m toward
  its butt in `_hold_weapons`). **Upper-body overlay**
  (`PlayerAnimation.upper`): blocking while walking or running plays the walk/run on the
  legs and the block clip's rotations on `mixamorig_Spine1` and every bone under it
  (`CharacterModel._show_upper`, after the AnimationPlayer's advance; eased in and out
  over the blend; a new overlay clip crossfades from the one showing). **Attacking on
  the move** (`PlayerAnimation.swings_on_the_move`, `[attack_moving]`): from
  `move_from` m/s (back to the whole body below `move_below`: hysteresis, the last
  pick's `attack_on_move` goes back in via `Player._attack_on_move`) the legs walk/run
  the guard-move way (the body faces the aim while attacking) and the move's clip (an
  ability's own move too) is the overlay, seeked by the same rule
  (`upper_seek`/`upper_time`), eased over `upper_blend`. A seeked overlay is **anchored**: Spine1 turns so the chest faces as
  in the whole-body clip whatever the legs' hips do (`CharacterModel._upper_pose`;
  Mixamo's swings turn the hips and the chest back). Abilities that move their user
  (`AbilityParams.moves_user`: dashes, leaps, teleports) and clips in `whole_body`
  (they spin the body round: the heavy) always swing the whole body. The anchored
  swing's hips (and legs) take `hips_follow` of the clip's own hips turn since the
  move's start, less whole turns spread over the move (`CharacterModel._follow_swing`,
  `swing_turn`; `upper_span` = the move's span). A dashing guard ability (Shield
  Charge) runs its legs up to `dash_max_play_speed`.
  Standing still stays whole-body. **Hold the Line pokes** (`[line_poke]`,
  `PlayerAnimation.poke_time`/`_poke_over_guard`): while the guard shows (standing,
  moving or in the air; an attack, roll, stagger, death or gathering wins), a poke
  puts `stab_one_hand` on the upper body in the guard's place (thrust start..reach,
  a short hold, back_from..end; `upper_ease` = its quick ease in), then the guard
  again; `CharacterModel.clip_weight` counts the overlay's crossfade, so the spear
  turns from the two-handed guard to level with it. **Gathering** (`PlayerState.gather_anim`, after
  attacks, below death/roll/stagger, standing only: walking in range plays the walk):
  `[gather_<name>]`'s `clip` (default `gather_<name>`) loops start..end at `speed` from
  when the drawn gather began (`PlayerAnimation.gather_loop_time`, `gather_pose`; an
  optional `in_clip` part plays first), crossfading `[gather] blend`; with `swings` (chop, mine: 3, in a 4.5 s gather; pick 1.5 s) the
  speed fits that many whole loops into the gather's synced length
  (`PlayerState.gather_ticks`, `gather_speed`; the owner starts the clip where its
  predicted lock is, `gather_started_ago`); the hands' weapons are hidden meanwhile
  (`PlayerAnimation.gathering`) and the right hand holds the clip's tool
  (`ToolMeshes.kind_for_gather_anim`, `Player._tool_hand`; drawing only). The recall
  cast is one (`GATHER_ANIMS` "recall", no tool): `recall_kneel_down` (in), then
  `recall_kneel_loop`; when gather_anim goes back to 0 the `out_clip` (`recall_kneel_up`)
  plays from that moment on every machine (`Player._stand_anim`/`_stand_since` →
  `PlayerAnimation.stand_up`, `pick.standing_up`; drawing only, no synced state), cut
  short by moving, a guard, an attack or death. The three are `HIPS_CENTRED` (hips
  pinned at x/z 0: their opening and loop stand apart). **In the air** the jump clip (above) is the legs
  under any swing or guard, even standing still; landing blends out of it over
  `[jump] land_blend`. The overlay's `upper_time` >= 0 shows that time (a swing,
  anchored when `upper_seek`; a weapon guard's hold), -1 loops on.
  **Guard moves:** while blocking, the body faces the aim, so the legs play the walk/run
  (or a backward/sideways clip) by the drawn velocity relative to the facing
  (`PlayerAnimation.facing_velocity`, `guard_mix`; `[guard_moves]` in animations.cfg:
  each clip's measured foot speed). Between two ways (ahead, right, back, left) the
  two clips blend by the angle (`legs_blend`/`legs_weight`, only that way within
  `pure_within` degrees): `CharacterModel._show_legs_blend` slerps the second clip over
  every bone below Spine1, at the same point of the stride (`PlayerAnimation.in_step`,
  `[foot_phases]`: where each stride clip's left foot is mid-swing, measured); a new
  stride clip also starts in step. Not
  without block: the body turns toward where it moves, and a strafe would flash while
  it turns.
- **Weapons:** each code-built weapon/shield pivot is reparented into a hand follower
  (`Player._attach_to_body`'s list: which hand and grip kind) that takes the hand bone's
  whole frame every frame (`CharacterModel.hand_transform`: +Y along the fingers, +Z out
  of the palm, +X toward the right thumb / left little finger). The pivot sits at
  `CharacterModel.grip(kind, right)` (pure, `tests/test_weapon_grips.gd`): HILT through
  the fist out of the thumb side, FIST over the knuckles (talons, wraps, gauntlet,
  crossbow), BOW the limb through the fist, SHIELD on the back of the hand; every
  weapon is built with its grip at the pivot, pointing along -Z, its top along +Y. So
  the clips swing the weapons; the old code-made poses that `_show_*` still set are
  overwritten each frame (`Player._hold_weapons`) until per-weapon clips replace them.
  In a clip that holds one long weapon in both hands (`PlayerAnimation.TWO_HANDED`:
  the spear's thrust and guard) the spear turns to point from the right hand through
  the left (`CharacterModel.two_hand_aim`, by `two_hand_weight()`: the overlay's
  weight while it's on the upper body).
- **Checking poses by eye:** a gitignored scene in `build/` that places
  `CharacterModel`s in a grid, shows a seeked `PlayerAnimation` pick on each (sticks
  at the hands for weapons) and saves one PNG, launched like `screenshot_run.ps1`'s
  client (`override.cfg` with `no_focus`). Bot screenshot runs rarely catch a given
  move. Clip markers were measured headless from hand paths, hips and feet
  (`Skeleton3D.get_bone_global_pose` while seeking).
  The wings hang on a `CharacterModel.mount("mixamorig_Spine2")` frame. The body
  material (tint, i-frame white, hit flash, veil fade, dead grey) is mirrored on the
  joints' darker material. The Ember Double decoy (`ZoneVisual`, "decoy") is a
  `CharacterModel` too, standing idle in the zone's glowing colour.
- **Preload:** `World` calls `CharacterModel.preload_assets()` before `_client_ready`:
  loading the FBXs at the first spawn stalled the client long enough to cost a
  prediction correction.
- **Another character:** any Mixamo auto-rigged model works as is (`MODEL_PATH`); a
  model with another rig needs Godot's BoneMap / SkeletonProfileHumanoid retarget on
  import (not set up).

## Sound (client only)

- **The sim never knows.** `AudioDirector` exists only on a client with a screen (or with
  `--audio`), never on a server; `Sfx` does nothing without it. It reads what is drawn
  (predicted/interpolated `PlayerState`, `Enemy.drawn_mode`, hits as `World._show_hit`
  shows them), so a sound comes with its picture; nothing is sent, nothing returned.
- **Everything is named in `data/audio.cfg`**: volumes, `[sounds]` (how one plays, only
  where it differs), `[weapons]`, `[abilities]`, `[projectiles]`, `[zones]`, `[enemies]`,
  `[npcs]`, `[feet]`, `[gathering]`, `[music]`, `[ambience]`. **A new weapon, ability, zone
  or enemy kind needs a line there** (`{}` = silent on purpose): `tests/test_audio.gd`
  fails without one, and for a name with no file. A sound's versions are
  `assets/audio/sfx/<id>_1.ogg`, `_2`, ... picked at random, never twice in a row.
- From game code: `Sfx.play(id)` (flat), `Sfx.play_at(id, position)`, `Sfx.sting(id)` (a
  fanfare; the music dips). Loops: `AudioDirector.hold_loop(key, ...)` every frame while
  it lasts.
- **Buttons, tabs, sliders and `modal_ui` panels are heard by themselves**; a button's
  metadata `sfx` names another sound, "" = none. A conversation opens silently: every
  character's lines will be voiced (Evan, 2026-12-23).
- **Music** (`MusicRules`, pure): a place's piece plays once, then rests `gap_min..gap_max`
  s. **Ordinary fights have no music** (Evan); a kind with `"music": "miniboss"` or
  `"boss"` in `[enemies]` brings that piece at once within `boss_range`.
- **No chimes** (Evan): world sounds have no clear note in them. Struck things are `ring()`
  (many quickly damped partials), magic is `breath()` and `flames()`; only quests,
  level-ups and invitations play notes, short and low.
- Only water of `[ambience] lake_min_radius` (40 m) or more laps like a lake; ponds are quiet.
- Buses Music, Ambience, Effects, Menus into Master (limiter), made in code; the O
  panel's Sound tab (`PlayerSettings.volumes`, `[sound]` in user://settings.cfg).
- **Making sounds:** `tools/audio/` (Python, numpy; `fetch_packs.sh` once) writes every
  file, the same each time: `python3 tools/audio/make_sfx.py hit_blade`. The repo is
  public: only code-made or redistributable audio, recorded in `SOURCES.md`.
- The dedicated server's export leaves `assets/audio` out.
- `SUMMARY client=N audio played= kinds= stolen= missing=` (no check; the smoke test's
  headless bots have no director). Measuring corrections with sound on: cap the bots'
  frame rate (Godot's `--max-fps 60` before `--`), else several uncapped clients starve
  the server on a small machine and it drops inputs, sound or not.

## Zones and summons (AREA, SUMMON)

- Clients prewarm every zone look's materials once a camera exists
  (`ZoneSystem._prewarm_step`: one alpha-0 copy per visual type for 3 frames), so a first
  cast doesn't compile shaders mid-fight (Shield Wall froze on first use). Godot caches
  compiled shaders in `user://shader_cache`, which hides first-use hitches: to test one,
  use an empty user dir (an `override.cfg` with `application/config/use_custom_user_dir`).

- `data/zones.cfg` `[zone_<id>]` (every key explained there): radius/height, duration,
  `trigger` "pulse" (every `interval`, first after `first_pulse`), "trap" (armed after
  `arm_time`, the first hostile inside sets it off, then `rearms` or ends) or "none";
  `affects` "hostile"/"ally"; per pulse `damage` (like damage over time: no block,
  crit or armor), `heal`, a status; `decoy`; `wall` with width/depth; `visual`, color.
- **Server state only**, never in snapshots or the predicted sim. `World/Zones`
  (`ZoneSystem`, both sides) sends reliable `_receive_zone(id, kind, position, yaw,
  ticks_left, size, age, armed_at, zone_scale)` (the last three for a late copy: a
  trap's arming, Conflagration's growth), `_receive_zone_moved`, `_receive_zone_scaled`,
  `_receive_zone_triggered`, `_receive_zone_end` to `Zone.recipients` (at placement:
  the owner, whoever sees it or is near; then anyone who joins or comes within range
  while it lives, once: `server_catch_up`, see interest under "Networking model";
  `late_sent=` on `SUMMARY zones`, no check); clients draw a `ZoneVisual` and count
  down their own copy (a second `_receive_zone` for a shown id is ignored).
- **Placing**: an attack/ability's `zone` (kind), `zone_time` (s from its start),
  `zone_distance` (the max range, m, horizontal) → `Player.zone_placed` (server) →
  `ZoneSystem.server_place_for_attack`: it lands at `World.aim_point` (the crosshair)
  clamped to that range (sky or farther = max range along the crosshair's line), unless
  `zone_aimed=false` (Shield Wall, Sheltering Wings, Tripwire: straight ahead); the
  local player sees a marker during the windup (`ZoneSystem._update_marker`);
  a projectile's `zone_on_impact` where it stops
  (hit, wall or expiry; `ProjectileSystem.server_step`); a roll while a status has
  `roll_zone` (`World._roll_zone`, uses a stack; a `strip` kind (Fire Trail) is laid
  from the roll's start to its end when it ends: `Player.roll_ended`/`roll_start`,
  per-placement `Zone.width`/`depth`, sent as `_receive_zone`'s last arg `size`).
  Always snapped to the ground below.
- **Effects**: `ZoneSystem.server_step` (each tick after projectiles) →
  `World.zone_effect(zone, target)` for every target of the zone's side inside
  (`Zone.contains`: circle + height band, or the wall's box); traps hit the first
  hostile (enemies first). `World.trap_rearms`: the Trapper capstone (`trap_rearm`).
- **Decoys** (`decoy=true`): `World._enemy_targets()` hands enemies the decoy's
  position as its owner's while it lives, so Husks chase and swing at it (swings test
  real positions, so they hit nobody there). `World.on_decoy_ended`: Mirror Image
  (`decoy_burst`). **Stealth** is visual only: a `veils` status draws the owner faint
  (`Player.VEILED_ALPHA`) and hides its nameplate from others; its position is still
  in snapshots.
- **Walls** (`wall=true`): a server `StaticBody3D` on `ZoneSystem.WALL_LAYER` (16) and cut
  out of the enemies' navmesh while it stands (`EnemyNavigation.add_wall`/`remove_wall`),
  which enemies mask (`enemy.tscn` mask 17) and players don't; `ZoneSystem.wall_hit`
  stops projectiles not from the owner's side (`ProjectileSystem._collide`). Client
  projectile copies fly on until the server's end event.
- **Teleports** (Shadow Swap, `swap_places`): `World._shadow_swap` at ability start
  moves the player (and the swapped enemy/player) and calls `PlayerState.note_teleport()`
  (a server event, so prediction takes it without counting a correction).
- Kinds: Arrow Rain (Longbow), Smoke Bolt's `smoke` (Smoked: `blind` 0.7), Tripwire
  (trap: 30 damage + Root 2 s), Fire Trail (Burn), Ember Double (decoy), Shield Wall;
  Mage: Meteor Fall, Flame Wall (a box that isn't `solid`), Renewal Pulse (ally
  heal), Life Spore (an ally trap), Binding Embers.
- `wall=true` makes the area a box; only `solid=true` stops projectiles, and collides
  with enemies unless `blocks_enemies=false` (Sheltering Wings). `affects="both"`:
  allies get its heal, hostiles its damage and status (Sanctified Ground).
  A wall's area counts any body overlapping the box (`Zone.contains(point, body_radius)`,
  player/enemy `BODY_RADIUS`; a thin Flame Wall missed Husks standing in it); discs test
  the feet.
  Traps hit the first target of their `affects` side (allies for Life Spore).
- `SUMMARY zones spawned= pulses= affected= trap_triggers= decoys= walls=
  projectiles_stopped=` and `SUMMARY summons decoy_bursts= shadow_swaps=` (no checks;
  the bot slots zone abilities first, `BuildService.bot_slot_status_abilities`).

## Combat model

- Tap left click = light (fires on release), hold left click `heavy_hold_time` = heavy
  (fires while held). Hold right click = block. Attacks: windup → active (hitbox live)
  → recovery, all in ticks from the weapon file. A dodge or weapon/Wing ability press during a light/heavy windup **cancels** it (no damage, nothing released, knife ammo refunded); during its recovery it skips the rest; during the protected part (hit windows, projectile release, zone placement) it stays buffered (`PlayerState.attack_cancel_phase` is the one rule). Abilities can only be dodged in recovery (or during their windows with `channel_dodge`), and abilities never cancel abilities.
  Presses during an attack or roll are buffered. **Light combo** (Broadsword only so
  far, the developer's hand check decides other weapons): a weapon file's `[light_2]`,
  `[light_3]` (same keys as `[light]`, `WeaponParams.light_chain`) and `[light_combo]
  window` make lights a chain: a light pressed during a step's recovery (buffered) or
  within `window` s after it ends is the next step; after the last, past the window,
  or on a dodge, heavy, ability, Wing ability, block, swap, stagger, forced move,
  death, gear change or loadout change it starts over. Sim state:
  `PlayerState.light_step` (the step running, else the next one) and `combo_ticks`
  (packed header, see `to_array()`); `attack_params` gives the step's params, so hits,
  modifiers ("light" in the trees), cancels and drawing all follow the step. A weapon
  without `[light_2]` is unchanged. `SUMMARY abilities ... light_chains=
  light_finishers=` (no check; the bot taps once in each of its lights' recovery on
  its fight turn, `World._bot_chain_input`). Facing starts at `aim_yaw` and tracks
  it at `turn_speed` (weapon file) for the whole attack; the facing aims at the
  crosshair's line at the attack's reach (`AimRay.attack_facing`, `AttackParams.aim_reach`,
  `camera.cfg [aim] melee_reach_fraction`/`melee_min_reach`; block still faces `aim_yaw`),
  so the hitbox sits under the crosshair. **Beams** (`aimed_beam`, default on for a box
  with `beam_color`) aim like projectiles: each live tick `World._beam_of` runs a capsule
  from `[beam] origin_height`/`origin_forward` (the projectile release point) toward
  `World.aim_point` (pitch included; `for_allies` lands on the ally under the crosshair
  for Mending Beam/Ward), `range` long, `width/2` thick (`MeleeHitbox.touches`); their
  facing heads for the crosshair line at the full range. **Aimed cones**
  (`aimed_cone=true` on a radial attack with an `arc`: Plumage Flash) use the same
  line as the cone's axis (`MeleeHitbox.cone_hits`: `range` long, `arc` wide all
  round it, 5 points up the target's capsule; `height` unused), so looking up reaches
  a hovering target. Movement is slowed by
  `move_multiplier`.
- **Block** (`[block]` in combat.cfg): `PlayerState.blocking` while the button is held
  and not attacking/dodging/staggered (attack or dodge drops the guard; it comes back if
  still held). Slower movement and stamina regen; facing tracks the aim. On the server,
  a hit on a blocker from within `arc` in front (`MeleeHitbox.is_in_front`) calls
  `take_blocked_hit`: costs the attack's `block_stamina_damage` instead of health
  (`damage_taken` fraction still applies). `breaks_block` attacks (heavy) or running out
  of stamina = guard break: `guard_break_stagger`. An attack's optional `guard_damage`
  is the fraction of its damage that still goes through a guard (Old Cinderhide: 0.5). Results `HIT_BLOCKED` /
  `HIT_GUARD_BROKEN`.
- **Hits are server-only.** After each server sim step with a live hitbox, `Player` emits
  `attack_stepped`; `World._on_attack_stepped` tests `MeleeHitbox.hits` against every
  other player's current server position. Each target is hit at most once per hit
  window (`Player.attack_results`, keyed by `attack_serial` + window). A target in
  i-frames "evades" (reported once) but can still be hit later in the same window.
  Damage is scaled by the attacker's mastery modifiers (`Player.damage_multiplier`).
  **No hits through walls** (`MeleeWalls`, combat.cfg `[melee_walls]`): a touch (player
  and enemy swings, radial/cone, beams and ally support beams, Hold the Line pokes, the
  Rebirth burst) counts only if a ray on layer 1 runs clear from the attacker's chest
  (a beam: its start, which the chest must see) to one of `target_heights` up the
  target (the lag-compensated position); `World._clear_of_walls`, rays only for
  touched targets, not for allies. Projectiles, zones, shock rings: their own rules.
  `SUMMARY melee_walls enabled= tests= rays= blocked=` (no check).
  `_strike_player` ignores allies (`World.are_allies`): no damage, stagger, block cost
  or label.
- **Weapons and swap.** A class (`data/class_<id>.cfg`) lists the only weapons it can
  equip. Two are equipped (`PlayerState.weapons`, `equipped`); attacks, abilities and
  `block_stamina_multiplier` come from the one that's out. X swaps (`[swap]` in
  combat.cfg): not mid-attack/ability/roll (buffered), and while `swap_tick` runs you
  can move but not attack, block, dodge or use abilities. The new weapon is out from
  the first swap tick. The Fighter has three (Broadsword, Spear, Dual Axes); the K
  panel's "Equipped weapons" pickers choose the two (`BuildService._request_weapons`;
  picking the other slot's weapon swaps them, `CharacterBuild.loadout_with`).
  **Cooldowns follow the weapon:** `set_loadout` keeps a staying weapon's cooldowns and
  ammo (even in the other slot); a weapon taken out is remembered server-side
  (`Player.stowed`, `StowedWeapons`, by weapon id, with the server tick it left) and,
  put back (K pickers, a weapon item), comes back with its cooldowns and ammo timer
  less the ticks since, floored at 0 (`BuildService.apply_build` → `apply_to_state`'s
  `restored` → `set_loadout`, inside its server event); never equipped = ready. A class
  change forgets it (`Player.reset_class_state`).
- **Abilities** (`[ability_<id>]` in the weapon file, pool order = `[weapon]
  abilities`): Q/E/R use the equipped weapon's slots (`ability_slots`, pool indices).
  `attack_type == ATTACK_ABILITY` and `ability` = pool index, so abilities share the
  attack timeline (windup → hit windows → recovery; dodge cancels recovery, and the
  windows too for `channel_dodge` abilities (default on when `windows` > 1: Frenzy, Talon
  Spin, Vortex, Searing Ray...); a teleport or `needs_decoy` ability can't start while
  rooted / without a decoy (the press stays buffered, nothing spent); presses are
  buffered by `[abilities] buffer`). Cooldown starts with the ability and counts down
  for both weapons (`cooldowns`, per weapon slot × pool index). Variants:
  `windows`/`window_interval` (Frenzy: a target can be hit once per window),
  `shape="radial"` (Whirlwind Edge, Crashing Leap slam; with `arc` (degrees) a cone in
  front, `AttackParams.hitbox_arc`: Seismic Slam; the F3 debug draws the full circle), dash (`dash_distance`, moved in
  `PlayerMovement` like a dodge: Shield Charge, Crashing Leap, Lunge;
  `dash_direction="back"` dashes away from the facing, `"input"` the way the movement input
  points, backward with none: Vault; `"input_forward"` the same but forward with none;
  `teleport=true` moves the whole `dash_distance` at once on `dash_start`
  (`PlayerMovement.teleport`: `move_and_collide` on the world, climbs walkable slopes,
  stops at the first wall, settles onto the floor if it was on one; root blocks it; not a
  velocity burst): Blink, Ashstep; `dash_ease="in"` speeds up over the dash, same
  distance, `AbilityParams.dash_speed_at`: Diving Strike; `dash_aim_pitch` with
  `aim_full_pitch`/`aim_zero_pitch` shortens it as the camera looks up, to 0 m:
  Crashing Leap, the fraction stored as the length of `PlayerState.ability_dir`, so
  `to_array()` didn't change; cosmetic `leap_height` peaks at `leap_peak` of the dash,
  `AbilityParams.leap_lift`), a real launch (`launch_height` on `launch_time`, predicted:
  Updraft; `launch_from_ground`: only from the floor and not rooted, a press in the air
  or rooted is held back in the buffer (`PlayerState._held_back`, no cooldown) and fires
  on landing; `ends_on_landing`:
  landing after it skips to the recovery, `AbilityParams.lands_into_recovery`, and the dash
  lasts the flight at `dash_distance` / `AbilityParams.flight_time`, no `dash_end`: Vault,
  a 3.6 m jump that clears 3 m walls, never the 6 m palisade), ability i-frames (`iframe_start`/`iframe_end`:
  Vault), `max_targets` (the server calls `end_active_window` once reached; everything the
  hitbox touches on that step is still hit, so Shield Charge stops at its first contact
  but hits the whole group there), on-hit statuses (one charge per hit window, given to
  every target that swing hits: `Player.on_hit_statuses_for_window`), and
  parry (`parry_arc` + `counter`: Riposte). **Parry**: a hit on a player in a parry
  window from within the arc in front is negated (`HIT_PARRIED`) and the server calls
  `start_counter`, which starts the internal counter ability facing the attacker.
- **Prerequisites** (session 41): a tree node may list `requires` (node ids, same or
  lower tier, any branch); learning needs them, unlearning cascades (`remove`/`prune`);
  `MasteryTree.check()` validates every tree at load and in a unit test (every upgrade or
  capstone aimed at one of its tree's abilities must require it); K shows "Requires X".
- **Mastery** (`data/mastery_<weapon>.cfg`, rules in `data/mastery.cfg`): two
  branches; a node of tier T needs `tier_requirements[T-1]` points in lower tiers of its
  branch; total ≤ `points` and the points the character's levels give (see
  "Progression"). Active nodes unlock abilities (a slot may only hold an
  unlocked one); passive/upgrade nodes are server-side modifiers (`effect` = damage,
  low_health_damage, block_stamina, execute_damage, hold_the_line, hook_stagger,
  crit_staggered, ability_range, ramp_on_hit, heavy_shockwave, heavy_breaks_block,
  none; Wing trees add damage_taken, mantle_heal, surge_stagger, force_distance,
  wall_stun, roar_guard; a node may name a `status`). `MasteryTree.covers(applies_to,
  kind, ability_id)` is the one "does this node apply to this attack" rule. Respecs are free any time except
  mid-attack/ability/swap. K opens the panel. A tree file may set its own `[tree] points`
  (the Wing tree does).
- **Execute damage** (Spear capstone **Finishing Thrust**, `effect="execute_damage"`,
  `amount` 0.6, `threshold` 0.3): the one per-*target* damage factor.
  `Player.execute_bonus()` = (amount, threshold) of the weapon that's out (zero for a
  Wing ability); `MasteryTree.execute_multiplier(bonus, target health fraction)` = 1 +
  amount × (1 − fraction / threshold) below the threshold. It's passed as the optional
  `execute` argument of `_strike_player` / `resolve_strike` / `strike_enemy`; a
  projectile captures it at release (`Projectile.execute`) like `damage_scale`. An
  attack can have its own (`execute_damage` / `execute_threshold` keys →
  `AttackParams.execute`: Executioner's Swing); `World._execute_scale` multiplies the two.
- **Hold the Line** (Spear Lancer capstone, `effect="hold_the_line"`, `applies_to` = the
  internal ability `line_poke` in `weapon_spear.cfg`: its box, damage 40, Slow 2 s, and
  its `cooldown` (2 s) is **per target**). Server only (`World._hold_the_line`, every
  tick after enemies move): while a player with the node and that weapon out is
  blocking, each hostile player or living enemy that *enters* the poke's box (outside
  last tick, inside now: `Player.line_inside` / `line_ready_at`) is struck once through
  `resolve_strike` / `strike_enemy` (allies skipped; blocks, i-frames, parries,
  statuses, Ember, execute as usual). Never touches the holder's `PlayerState`, so
  nothing to predict. **The poke is drawn** (session 82): once per holder and
  tick that pokes, `World._send_line_poke` sends every connected player the reliable
  `_receive_line_poke(holder_id)` (same recipients as hit events; blocked, parried or
  evaded pokes too) → `Player.show_line_poke` (others start it `interpolation_delay`
  later; the holder sees it a round trip late) → `PlayerAnimation.pick`'s
  `poke_elapsed`: the stab clip over the guard (`poke_time`, animations.cfg
  `[line_poke]`), never in `PlayerState`.
- **Shield Wall** (Broadsword Vanguard tier 2; redesigned in session 34): summons a
  wall of three tall shields 3 m ahead (`zone="shield_wall"`, see "Zones and summons"):
  4.5 × 0.5 × 2.5 m, 8 s, 18 s cooldown; enemies can't walk through, projectiles from
  outside the owner's party stop at it, the owner and party walk through. Not breakable
  yet. **Hostile players in PvP aren't blocked** (players' collision mask is shared).
  The old cover mechanic (`status_shield_wall`, `cover_depth`/`cover_width`,
  `World._shield_wall_holder` / `_covered_hit`, `shield_wall_covers=`) is still in the
  code but nothing applies that status any more.
- **Forced movement** (the `FORCE` tag: knockback, pull, launch). Per attack, optional
  `force_direction` ("away" / "toward" / "forward"), `force_distance` (m),
  `force_height` (launch peak, m), `force_duration` (s), `force_needs_stagger` (only
  moves a target already staggered: Rising Cut) in the weapon or enemy file; shared
  limits in `[force]` of combat.cfg (max distance/height, pull gap). `ForceParams`
  computes the displacement, launch speed and ticks (at least the launch's airtime).
  A launch (a push with height) draws the body tipped back, face up (`LaunchPose`):
  enemies get the height from a ray down under the drawn position while staggered,
  players from where the drawn model left the floor while forced (on `RollPivot`).
  Server only decides it: `World._force_player` / `_force_enemy`, after a hit that
  damaged or guard-broke (not evaded, blocked, parried or fatal), never between allies
  (`are_allies`). `PlayerState.start_force` refuses i-frames, death and
  `is_force_immune(params)` (the one immunity hook: a `force_immune` status, see
  "Status effects"). **Choice:** being moved interrupts like a stagger (attack, ability,
  dodge, swap, guard), and the target can't act until it ends; presses stay buffered.
  `PlayerMovement` sets the horizontal velocity from it (linear ease-out, so the
  distance is exact) and the launch speed on its first step; gravity and
  `move_and_slide` (walls) do the rest, and on-floor stays synced state. Enemies:
  `Enemy.start_force` (server) staggers the brain for the same ticks, so steering and
  swings pause. Players show the stagger tilt while moved.
- **Projectiles** (the `PROJ` tag). Kinds in `data/projectiles.cfg` (`[projectile_<id>]`:
  speed, gravity, pitch, lifetime, hit_radius, pierce, walls, stopped_by_guard, release
  point, optional `returns`/`return_after`/`return_speed`/`catch_radius`, and the look:
  `visual` "feather", "axe" or "wave", length, color, spin; `like="<kind>"` copies
  another kind and changes only the keys it lists: every ability that shares its
  weapon's projectile has its own colored copy, session 68, `ProjectileParams._source`,
  checked by `tests/test_projectile_kinds.gd`). An attack or ability throws with
  Every kind glows (a camera-facing halo and a short trail; optional `glow`, 0 = off;
  `ProjectileVisual.prewarm_looks` via `ProjectileSystem._prewarm_step`).
  `projectile` (kind id), `projectile_time` (s from its start), optional
  `projectile_count`/`projectile_spread` (degrees); usually `shape="none"`. Its damage,
  stagger, block cost, statuses and `force_*` are what the projectile's hit does,
  scaled by the thrower's modifiers at release (`damage_multiplier`, damage-dealt
  statuses). The release is the predicted attack timeline; the projectile is server
  state. **Server** (`ProjectileSystem.server_step`, once per tick after players and
  enemies): `Projectile.step` (gravity; a returning one turns at the start of a step and
  steers toward its thrower's current server position, or the throw origin if the
  thrower is gone/dead), then the step's segment: a ray against layer 1 (walls/ground;
  a returning one turns back there, and ignores the world on its way back), and a swept
  sphere vs every player/enemy capsule (`Projectile.sweep_capsule`, no tunnelling),
  nearest first. Each target is hit once per projectile, once **per leg** for a
  boomerang (`Projectile.results`; an evade doesn't count). Players go through
  `World.resolve_strike` (the rest of `_strike_player`, with the attacker position = 2 m
  back along the projectile's path): allies ignored (it flies on), i-frames evade (flies
  on), a guard facing where it came from blocks (stamina; stops it if
  `stopped_by_guard`), statuses (+ the thrower's on-hit statuses, taken once per
  projectile) and force on `HIT_DAMAGED`, Ember as usual. **A Riposte parries
  projectiles** from the front like melee (negated, stops a `stopped_by_guard` one; the
  counter turns toward where it came from). Enemies: `World.strike_enemy` (same as
  melee). `pierce` = targets it passes through (0 = stops at the first); a returning one
  that runs out turns back instead.
  **Aiming** (session 41): throws fly from the release point toward `World.aim_point`
  (the crosshair: `AimRay` from the last simulated input's `aim_yaw`/`aim_pitch`,
  `Player.last_aim_*`, rebuilt on the server, never sent by the client; it isn't sim
  state), pitch included (`ProjectileSystem.aimed_direction`, the same on the server and
  the local cosmetic copy). A kind's `pitch` is degrees above the aim line; spreads fan
  around the aim's heading; `aim_pitch=false` keeps a kind level (Shockwave); an aim point
  under `[aim] min_ahead` ahead goes along the ray. The camera is over the shoulder
  (`camera.cfg shoulder_offset`, read by the server too: restart both after editing).
  Fighter: Spear **Javelin Cast** (feather javelin, 28 m/s, ~22 m, slows 3 s) and Dual
  Axes **Boomerang Axe** (9 m out, back to the thrower, pierces, hits each target once
  each way; a guard doesn't stop it). Both are tier-1 nodes in their trees and in the
  default allocation, not in the default slots (slot them in K).
- Health is server-owned, outside `PlayerState` (clients don't predict damage), sent in
  snapshots. Base max health is the class file's `[class] base_health` (Juggernaut
  1200, Ranger and Mage 900, the rest 1000; `Player.base_max_health`, else
  combat.cfg `[health] max`), plus gear and the level bonus; clients take the max
  from snapshots. The smoke test tunes every class's to 150. Hit events go to clients via reliable `World._receive_hit` (`HIT_*`
  results) for damage numbers, labels and the red flash. **Out of combat**
  (`combat_ticks` 0 for `[health_regen] delay` s) health regenerates (`HealthRegen`,
  `World._regen_health`, after status heals; no Ember, threat or hit event; `SUMMARY
  ember ... regen_healed=`).
- **Stagger**: a hit with `stagger > 0` (weapon file; heavy only by default) calls
  `PlayerState.apply_stagger`: interrupts the target's attack/dodge, and it can't act
  until it ends (presses stay buffered).
- **Death**: at 0 health the server calls `PlayerState.kill()`; dead players can't act,
  can't be hit, and lie grey on the ground. Then a Rebirth if eligible (see "Ember,
  Wings and Rebirth"); otherwise after `[death] respawn_time` the server
  `_respawn`s them at a random point 3 m around the map's spawn point nearest where
  they fell (`GameMap.player_spawns`) with full health and stamina
  (`revive()`, Ember back to resting). The client shows a countdown banner from the
  `HIT_DEFEATED` event.
- **Lag compensation** (see "Networking model"): a player's melee and beam hits test
  targets where its screen showed them; projectiles and enemy swings use current
  server positions.

## Classes

The Fighter's mechanics are in "Combat model" above. The other five classes'
implementation notes (Juggernaut: hyper armor, crits, Brace, Iron Hide, hooks;
Assassin: backstabs, Feint/Primed, Marked, knife magazine; Ranger: Running Shot,
charges, Loaded Chamber, Ignite; Mage: Ember-cost abilities, heals, Ward shields,
silence; Paladin: support keys, deflection, Guardian Link, Rebirth grants; plus each
class's Wings, `World` helper blocks, `SUMMARY` counters and models) are in
`design/classes.md` → "Implementation notes". **Read a class's section there before
changing its weapons, Wings or the shared rules it names** (crits, heals and shields,
charges are cross-class).

## Wing level and gliding

- **Wing level** = the tier of the worn Wing Enhancement (0-5), at least `testing.cfg [wings]
  min_level` (`LootRules.wing_level`, set in `LootSystem._apply_gear`, a server event; synced to
  everyone, so all players see each other's wing effect, `Player._show_wing_level`). **Level 3
  first comes in Act 3:** loot.cfg `[unlock] wings_cap` (2) holds dropped Wing Enhancements at tier
  2 until a quest with `unlocks_wing_tier` (quests.cfg; meant for 3.4) is completed.
- **Glide** (`data/movement.cfg [glide]`; `PlayerState.can_glide`/`step_glide`,
  `PlayerMovement.glide_fall`; predicted): from `min_wing_level` 3, holding jump while falling
  sinks at `fall_speed` and steers at up to `speed`, for `duration` s per time in the air, then
  `cooldown` s after landing. No Ember. Attacks, abilities, block, dodge, stagger, stun, root,
  forced movement and death end it. `in_combat` allows it in a fight. Wings spread meanwhile.
  Tests: tests/test_glide.gd.
- **Try both** on `game/maps/wing_trial.tscn` (box-built like the test map):
  `tools\try_wings.ps1` (its own database; an easier Matriarch unless `-Full`).

## Status effects

- `data/status_effects.cfg`, one `[status_<id>]` each: `category` = **debuff** (never
  from an ally; removed by a cleanse) or **buff**; `affects` = **sim** (changes
  movement/actions, predicted: slow, root, stun, rampage) or **damage** (server-only
  numbers: bleed, exposed, damage_up, damage_reduction, bloodlust, pyre_heart's healing,
  shield_wall's cover; also the server-decided immunities and taunt).
  Duration, max_stacks, then
  only the keys for what it does. Reapplying adds stacks (capped) and resets the time to
  full (never shortens). `StatusDefs.validate()` checks the file (a unit test runs it).
- **Players**: `PlayerState.statuses` (synced in `to_array()`), ticked down at the top of
  `PlayerState.step`. Sim keys besides slow/root/stun/attack speed: hastes
  (`move_multiplier` > 1, times the strongest slow), `dodge_speed_multiplier`,
  `dodge_cost_multiplier`, `fall_gravity_multiplier`, `max_fall_speed` (a hover:
  Updraft) (Ranger Wings). `blind` (0..1) is
  a HUD haze for players and a per-swing miss chance for enemies
  (`StatusEffects.blind_amount`, `Enemy.swing_misses`). Slow scales walking speed and root stops walking/dodging/jumping/
  dashing in `PlayerMovement`/`can_dodge`. **Stun = stagger**: applying a stun staggers
  for its duration (same interrupt and "can't act"); the status entry is the name/timer
  and what a cleanse removes (`cleanse()` also ends the stagger). Enemies: stun =
  `brain.stagger`.
- **Attack speed** (`attack_speed` 1–2, `attack_speed_min_stamina` fraction; Rampage
  1.25 at ≥ 50% stamina; each stack adds `attack_speed - 1`, at most 2: Talon Storm):
  `StatusEffects.attack_speed(defs, stamina fraction)`. In
  `PlayerState._step_attack_speed`, a light or heavy attack (not abilities) adds
  (speed − 1) per tick to `attack_speed_carry` (synced, index 35); each whole tick
  skips the tick just reached, but only a windup or recovery tick (never from the first
  hit window to the last, never a projectile release), else it waits for the next one.
  So hit windows keep every tick; the carry resets when the attack ends.
- **Server events vs prediction**: the server applying a status (`apply_status`), using
  up an on-hit stack (`take_on_hit_statuses`) or cleansing (`cleanse`) bumps
  `server_events`. A self-buff from your own attack/ability (`self_status`) starts inside
  `step()` (`_apply_self_status`), so it's predicted.
- **Applying**: attack/ability keys `applies_status`, `status_stacks`, `status_duration`
  (target, server, on `HIT_DAMAGED` only: not blocked/evaded/parried/killing hits), a
  second one for the same targets with `applies_status_2`, `status_stacks_2`,
  `status_duration_2` (Challenger's Roar; `AttackParams.target_statuses()`), and
  `self_status`, `self_status_stacks` (self, in the sim). Owner statuses with
  `on_hit_status` (Bloodlust) add that status to each damaging hit and, with
  `consume_on_hit`, use up a stack per hit. All in `World._give_hit_statuses` /
  `_give_status`, which refuses debuffs between allies (`are_allies`). Death and respawn
  clear statuses.
- **Damage** (server, `World`): attacker `damage_dealt_multiplier` × target
  `damage_taken_multiplier` (per-stack bonuses add up, then multiply) in
  `_on_attack_stepped`, `_on_enemy_attack_stepped` and `_strike_player`. Damage over time:
  `StatusEffects.tick()` returns what's due (`PlayerState.status_damage`,
  `Enemy.status_damage`); `World._apply_player_status_damage` /
  `_apply_enemy_status_damage` apply it (× damage taken) after the tick's steps, through
  the normal death path (`_kill_player`, `_damage_enemy`), reported as
  `HIT_STATUS_DAMAGE` (or `HIT_DEFEATED`) with the status's source as attacker.
  Healing over time (`heal_per_second`, Pyre Heart): `StatusEffects.heal_due` →
  `PlayerState.status_heal` → `Player.status_heal_pending` → `World._heal_player`.
- **Healing**: every heal goes through `World._heal_player(target, amount, healer_id)`:
  capped at max health, gives the healer Ember (`per_heal`), reported as `HIT_HEALED`
  (green "+N"). Use it for future ally heals too.
- **UI**: HUD status row (local player, predicted: name, stacks, seconds; green edge =
  buff, red = debuff); a status line under remote players' and Husks' health.
- Fighter status abilities: Broadsword **Opening Strike** (Exposed), Dual Axes
  **Bloodlust** (self-buff: next 4 hits bleed) and **Hamstring** (Slow, default axes R
  slot), Spear **Skewer** (Root 1.5 s, Lancer tier 2) and **Perforate** (5 thrusts, each
  its own hit window adding a bleed stack; Impaler tier 2; both in the default
  allocation, not the default slots), Dual Axes **Rampage** (self-buff, attack speed;
  Berserker tier 2) and Broadsword **Shield Wall** (self-buff, cover; Vanguard tier 2),
  both in the default allocation, not the default slots. The Fighter Wings apply damage_reduction (Ember
  Mantle), damage_up (Wingbeat Surge) and pyre_heart. Juggernaut: War Hammer **Clout**
  (Stun 1.5 s), **Shatter** (Shattered: +15% damage taken per stack, 2 stacks, 8 s),
  **Steadfast** (self); Wings **Challenger's Roar** (Taunted + Slow 3 s), **Unbowed**
  (self); the Anchor capstone's **Defiant** (−6% damage taken per stack, up to 5).
- **Immunities** (server-decided keys; they refuse what would be applied, never remove
  what's there): `force_immune` (`PlayerState.is_force_immune` / `Enemy.is_force_immune`
  refuse knockback, pull, launch), `stagger_immune` (`PlayerState.apply_stagger(ticks,
  params)` refuses hit staggers and guard-break staggers (the stamina is still taken);
  enemies skip `brain.stagger` in `take_hit`; stuns are refused), `cc_immune` (refuses
  crowd-control debuffs, `StatusDef.is_crowd_control`: slow, root, stun, taunt).
  `StatusEffects.apply` checks `refuses()` itself, so players and enemies both respect
  it. Prediction is safe: the statuses are synced, and stagger, force and applied
  statuses only ever come from the server. Juggernaut buffs: **Braced** (force immune,
  3 s; Halberd Brace, see `design/classes.md`), **Steadfast** (force + stagger, 4 s; War
  Hammer), **Unbowed** (all three, 4 s; Wings).
- **Taunt**: `forces_target=true` (debuff only, `validate()` checks), status
  **Taunted** (4 s; Challenger's Roar applies it). On an enemy,
  `Enemy.apply_status` calls `brain.taunt(source)` (threat to the top) and
  `server_step` sets `brain.forced_target` from `StatusEffects.forced_target()` (the
  entry's server-only `source`) while it lasts. No effect on players.

## Ember, Wings and Rebirth

- **Ember** (`data/ember.cfg [ember]`, every class): `PlayerState.ember`, 0..cap
  (`ember_cap(params)` is the one place that reads the cap, for later upgrades). It's
  sim state because it decides whether a predicted Wing ability can start. **Gains are
  server events** (`gain_ember`): `World._ember_from_damage` gives the target
  `per_damage_taken` and the attacking player `per_damage_dealt` for every hit and
  damage-over-time tick (players and Husks; before a fatal hit kills, so it counts
  toward a Rebirth), `_heal_player` gives the healer `per_heal`. **Spending** (a Wing
  ability's `ember_cost`) and **settling** happen in `step()`, so they're predicted.
- **In combat**: `PlayerState.combat_ticks` (synced) is set to `combat_time` by any
  damage gain (dealt or taken, even a fully blocked hit; healing doesn't count) and
  counted down in `step()`. At 0, Ember moves toward `resting` (50) by
  `settle_per_second`, refilling or draining. Frozen while dead. Spawn and respawn
  start at resting.
- **Wing slots** (Z / C, `BUTTON_WING_1/2`): `PlayerState.wing_set` (class id; pool =
  `PlayerParams.wing_set(id)`, from `data/wings_<class>.cfg`, same ability format as
  weapon files + `ember_cost`), `wing_slots` (pool indices), `wing_cooldowns` (per pool
  index). A Wing ability is `attack_type == ATTACK_WING`, `ability` = pool index, on the
  same attack timeline as weapon abilities (dashes, i-frames, statuses, force, hit
  windows, `is_using_ability()`/`current_ability()` cover both; `is_using_wing()` tells
  them apart). It needs its cooldown at 0 and `can_afford` (Ember ≥ cost); an
  unaffordable press stays buffered for `[abilities] buffer`. Weapon swaps don't touch
  Wings (a queued Wing press survives a swap). Weapon abilities could cost Ember too
  (`ember_cost`, 0 for all so far; the Mage will use it).
- **Wing tree** (`data/mastery_wings_<class>.cfg`, `MasteryTree.for_wings`, 2 slots,
  `[tree] points` = 22 = the whole tree (every branch 11); the character level gives
  them: 3 at level 1 + 1 a level, so it's full at level 20, and levels 21-30 give a
  class bonus stat instead, see "Progression"): Fighter branches Bulwark and Fury. Same rules and free
  respecs; K panel "Wings" tab. Its passives apply to every attack
  (`CharacterBuild.damage_multiplier`); a Wing ability gets only the Wing tree's.
  Capstones (server, `World`): **Mantle of Renewal** (`mantle_heal`: while Ember
  Mantle's Warded is on, heal half the damage it prevented, `_mantle_heal`) and
  **Crushing Wingbeat** (`surge_stagger`: while Wingbeat Surge's Empowered is on, hits
  stagger ≥ 0.3 s, `_with_surge_stagger`).
- **Fighter Wings** (`data/wings_fighter.cfg`): Ember Mantle (25 Ember, Warded −40% 4 s),
  Wingbeat Surge (25, Empowered +20% 6 s), Pyre Heart (30, heals 200 over 5 s), Diving
  Strike (20, 5 m dive: steep rise, then an eased-in swoop whose 2.5 m radial hit
  window covers the second half and the landing; height cosmetic, a straight head-first
  dive after the peak: `leap_dive`, animations.cfg `[dive]`). Defaults: Z Ember Mantle,
  C Wingbeat Surge.
- **Juggernaut Wings** (`data/wings_juggernaut.cfg`, tree branches Tempest Wings and
  Anchor, 22 points): Gale Burst (20 Ember, 12 s: 4 m radial, 60 damage, knockback
  3.5 m), Challenger's Roar (25, 15 s: 8 m radial, no damage, Taunted + Slow 3 s; a guard
  facing you blocks it), Meteor Drop (30, 16 s: 6 m eased-in leap, 4 m cosmetic height,
  3 m radial crash at the landing, 160 damage, launch 1.8 m), Unbowed (25, 20 s: self
  Unbowed). Defaults: Z Gale Burst, C Challenger's Roar. Passives: `force_distance`
  (Strong Gusts / Hurricane +20% each: your "away"/"forward" pushes go farther,
  `ForceParams.scaled`, capped at `[force] max_distance`; `World._force_displacement`),
  damage_taken, block_stamina. Capstones (server, `World`): **Tempest Wings**
  (`wall_stun`: a target your knockback drives into a wall gets `status` (stun) for
  `amount` s, once per knockback, players and enemies: `_force_player`/`_force_enemy`
  set `wall_stun_source`, `_check_wall_stun` runs after each player/enemy moves,
  `ForcedMotion.pushed_into_wall` on `is_on_wall()`/`get_wall_normal()`) and **Anchor**
  (`roar_guard`: each enemy Challenger's Roar taunts gives you a Defiant stack,
  `_roar_guard` from `_give_status`).
- **Rebirth** (`[rebirth]`, every class, server-decided): in `_kill_player`,
  `PlayerState.start_rebirth` runs if `can_rebirth` (Ember ≥ `rebirth_ember_needed()`
  and `rebirth_cooldown` 0, or an extra charge). It spends `cost` Ember, sets
  `rebirth_left` (ticks, counted down in `step()`) and starts the cooldown (which only
  counts down once they've risen). When `rebirth_left` reaches 0, `World._rebirth`
  raises them where they fell with `health_fraction` of max health (`finish_rebirth`:
  like `revive` but keeps the Ember left) and `_rebirth_burst` hits every hostile player
  and living enemy within `burst_radius` (horizontal, `REBIRTH_BURST_HEIGHT` up/down)
  for `burst_max_health_fraction` of its max health × damage-taken statuses (no block,
  i-frames, armor or crit; kills, loot and XP as usual; `SUMMARY ember ...
  rebirth_bursts= rebirth_burst_hits=`); clients draw an orange ring as the body rises
  (`Player._rebirth_burst_ring`). Otherwise the normal respawn runs unchanged.
  All of it is synced state (index 34), so the HUD banner and cooldown come from the
  predicted state. **Paladin hooks**: `rebirth_ember_needed()` (threshold modifiers),
  `rebirth_charges` + `grant_rebirth_charge()` (extra Rebirths that ignore the
  cooldown), `reduce_rebirth_cooldown()`.
- **UI**: Ember bar under stamina with a white marker at the Rebirth threshold and a
  line ("Ember 63   Rebirth ready" / "Rebirth in 4:32" / "Rebirth needs 50 Ember");
  Wing slots right of Q/E/R (cost in the corner, red when unaffordable); "Rebirth /
  Rising from the ashes in N" banner; placeholder orange wings during Wing abilities and
  Rebirth, and a fire column rising under a rebirthing body (also seen by others).

## Enemies

- A dead enemy's label (name, GS, "Defeated") fades out `data/hud.cfg [enemy_label]
  defeated_seconds` (3) after it falls, and never shows on a body already dead when it
  comes into view (`Enemy.defeated_label_alpha`; client only). Any enemy's label shows only
  within `show_distance` (10) m of the local player, fading in over `distance_fade`
  (`Enemy.near_label_alpha`, `viewer_distance` set by `World._process`); the training
  dummy's also while its damage readout is running. Hit numbers show at any distance.
- Placed by `Marker3D`s under `World/Map/EnemySpawns` (level data; `metadata/kind` picks
  `data/enemy_<kind>.cfg`). The server spawns one `Enemy` per marker at startup with a
  negative id (`-1`, `-2`, ...), which is also its node name under `World/Enemies` and
  how hit events address it (peer ids are always positive). New markers go last, so
  existing ids don't move.
- **Kinds** (session 62, `design/enemies.md`; positions here are the test map's, see
  "Maps" for Ashvale's): Husk (2, near (0, -15)), training dummy,
  and three camps far from the spawn, the Husks, the gather nodes and the Forge:
  **Thornling** (`thorn`, 2 east at (24, 0)), **Cinder Seer** (`seer`, 2 west at
  (-24, -6)), **Cragmaw** (`crag`, 1 north-east at (21, -23)), and a **Gloamwarden**
  (`warden`, session 92, in the Thornling camp at (27, 3.5): a camp support that backs
  off, rings campmates in a Gloamward zone (−30% damage taken) and bursts a frost ring
  (Chilled, a slow) when its target is within 3.5 m; its casts are `EnemyCasts`;
  `SUMMARY enemy_kinds ... enemy_zone_casts=`, no check). Each has its own loot
  table and `[progression]` XP. `[stats] name` is the label's name (default: the kind
  capitalized), shown with its gear score ("Cinder Seer  GS 150"; not the dummy's).
- **Gear score scaling** (session 62, developer's direction: ~10–12 kinds for the
  whole game, reused in every zone tier): a kind file's stats are at its `[stats]
  gear_score`; a marker's `metadata/gear_score` places it stronger or weaker
  (`World.placed_gear_score(enemy_id)`, the marker by id, so clients know it without
  snapshots; camps: Thornlings 140, Seers 150, Cragmaw 180; Husks their own 120).
  `Enemy._ready` swaps in `EnemyParams.scaled_to(gs)` (`scaled_by` is the pure part):
  max health, hit damage and block stamina damage, kill/mastery XP × (1 + rate) per 5
  GS (`data/scaling.cfg`); speeds, timings, ranges and AI never scale. Armor
  piercing uses the same gear score. **Drops follow it:** enemy loot tables give
  `gear_score_below`/`gear_score_above` (relative to the killed enemy's GS,
  `LootTable.roll_gear_score`, clamped to loot.cfg `[drops] min_gear_score` /
  `max_gear_score`) instead of absolute `gear_score_min/max` (still supported).
  `tools\roll_loot.ps1 -GearScore N` (default 120) passes `--gear-score=` for relative
  tables and the item tier (200 = a tier 2 kill).
  Drop chances were halved in session 62 (Husk 30%, Thornling 22.5%, Seer 30%,
  Cragmaw 50% × 2 items), rarity weights unchanged. Only enemies within a client's view radius are in
  its snapshots (interest management, session 63): a map can hold many camps as long
  as about 8 are near any one spot (`-Bots 6` with all 8 in view: 1277 of 1360 bytes, 1,058 with the string table); past that they rotate (see "Networking model").
- **Camps**: a marker's `metadata/camp` (a name). When an enemy starts fighting
  (IDLE → CHASE: `EnemyBrain.pulled`, cleared by `take_pulled`), `World._alert_camp`
  has its idle campmates `alert` (proximity threat on the same player, then chase).
  Husks have no camp. `SUMMARY enemy_kinds spawned=<kind:n,...> kills=<kind:n,...>
  camp_alerts= enemy_projectiles= enemy_projectile_hits=` (the smoke test checks
  every kind spawned).
- **Keep distance** (`[ai] keep_distance` m, `retreat_speed` m/s; optional): while its
  attack cooldown runs, an enemy nearer its target than that backs straight away,
  facing it (`EnemyBrain._back_away`): the Thornling's hit-and-run, the Seer's spacing.
  Past it a melee kind walks back in, so it circles the edge until its next swing.
- **Flee** (`[ai] flee_range` m > 0, with `flee_speed`, `flee_radius`, `corner_range`,
  `corner_time`/`corner_progress`, `calm_range`; optional, the Emberhart only): where
  another kind would chase, it switches to `EnemyBrain.Mode.FLEE` (appended last: the
  snapshot's `mode` 5; the maps draw it as not fighting) and runs straight away (no
  path) from the nearest player it has threat on until cornered (`is_cornered`: that
  player within `corner_range`, `flee_radius` from home, or less than
  `corner_progress` m gained over `corner_time`: a slope, a wall, a root), then
  `cornered` = it chases and kicks like any kind until it's home again; every threat
  past `calm_range`: RETURN (threat wiped). Camp alerts scatter the herd together.
  `SUMMARY enemy_kinds ... flees= cornered=` (no check). The herd: Ashvale
  `Emberhart1-4` (camp `emberhart_meadow`, ~(−72, 150), south-west meadows between
  Willow Pond and the south hills; GS 120 from the region), markers after the Rime
  Warden's.
- **Enemy projectiles**: an `[attack]` with `projectile` (and `shape="none"`): on its
  release tick `Enemy.projectile_released` → `World._on_enemy_projectile` →
  `ProjectileSystem.server_fire_enemy`, aimed at where the target stands as enemies
  see it (a decoy counts) + `[ai] aim_height`. Owned by the enemy id (< 0): hits
  players only, through `resolve_strike` (block, parry, i-frames, statuses), counted
  apart from players' throws (`enemy_projectiles=`). A blinded swing throws nothing.
- **Looks** (client): `EnemyLook.for_kind(kind)` loads `game/enemy/looks/<kind>_look.gd`
  (`build()` adds parts, `base_color()`, `pose(attack_tick)`, `label_height()`; helpers
  `windup_fraction`/`strike_fraction`/`recovery_fraction`, `add_box`, `material`).
  **Tint** (session 84): every part shows the windup telegraph (red), hit flash
  (white) and dead grey: `material()`/`add_box()` (instance methods) register each
  material, `Enemy` registers the capsule's and its own copies of the eyes' and club's
  (`tint_material`) and calls `EnemyLook.apply_tint(telegraph, flash, dead)` each
  frame after `pose()` (colours: `EnemyLook.TELEGRAPH_COLOR`/`HIT_COLOR`/`DEAD_COLOR`;
  pure mix `tinted_albedo`/`tinted_emission`, `tests/test_enemy_tint.gd`; dead parts
  stop glowing). A look animating a part's own colour (Cragmaw fists, Seer orb) sets
  it with `set_base_color`/`set_base_emission`, never on the material, so the tint
  goes on top; an emissive part keeps `emission_enabled` on (no shader switch).
  `Enemy` tilts/lays the body.
  `dead_pose()` lays it down (the Thornling rolls on its side). The F3 box and hit
  numbers follow a scaled model. Cosmetic only: every kind hits and is hit with the
  same capsule (`BODY_RADIUS`, `BODY_HEIGHT`), even the bigger Cragmaw.
- **Named enemies** (session 107): an EnemySpawns marker's optional `metadata/name`
  ("Bram's Husk") replaces the kind's name on its label (`World.placed_name(enemy_id)`,
  read from the map on every machine like `placed_gear_score`; `Enemy.title`; nothing in
  snapshots). The server keeps each enemy's marker node name (`Enemy.marker_name`), which
  quests' kill/quest_drop `marker` filter matches. Ashvale's `BramsHusk` (GS 130, east
  Husk camp) is the last marker. `tests/test_side_quests.gd`.
- A stagger after a swing has come down (its hit window or projectile release)
  starts the attack cooldown, so staggering a recovery gives no free recast; one in
  the windup cancels with no cooldown (`EnemyBrain._interrupt_cooldown`).
- Enemy snapshot entries send yaw as a 32-bit float and health rounded up (drawing only).
  Clients only have the enemies in view (interest management, see "Networking model").
- **Boss phases and adds** (session 107, `BossPhases`): a kind's `[phase_<n>]` sections
  fire once each as its health first drops to or below `at_health` (`World._damage_enemy`
  → `Enemy.phases.step`, not on the killing blow; re-armed by `respawn`, `_reset` and
  walking home healed). A phase calls `add_count` `add_kind` adds (`World._call_adds`) on
  a circle of `add_radius` m (pulled in where a wall is between), at `add_gear_score`,
  `camp` = the boss's, alerted on the boss's target plus everyone on its threat table;
  `text` goes to its contributors' feeds. Adds are ordinary `Enemy` nodes with
  `boss_id` set and ids `BossPhases.add_id` (-(100000 + marker index × 1000 + phase ×
  100 + slot)), so a client reads the boss marker → kind → phase → gear score in
  `placed_gear_score` with nothing new in snapshots (an id costs ~2 bytes more).
  They never respawn: `_step_boss_adds` removes them when the boss dies, is gone, is
  IDLE or walking home, after `add_lifetime` s, and a dead add after `add_corpse_time`.
  `add_rewards=false` (Cinderhide's): no loot, XP or quest credit from adds.
  `SUMMARY enemy_kinds ... boss_phases= boss_adds= boss_adds_removed=` (no check).
  **Old Cinderhide** (`cinderhide`, GS 195, 9500 health, a 110° 4.4 m guard-breaking,
  launching slam that half goes through a guard, `[heat]` so an ungeared player can't solo it, 3 Thornlings (GS 185) at half health, `table_cinderhide` always 2 items) stands on
  its own flat (`CinderhideCrown`) at (4, −152), ~23 m from the ridge Cragmaw, the last
  `EnemySpawns` marker of `ashvale.tscn`. It also casts `cinder_eruption` (everyone) and
  `cinder_stomp` (around itself, target near), and has `[group] health_per_player` 0.9:
  each player past the first in `damaged_by` adds that share of max health
  (`Enemy.join_group`; health grows with it, back in `heal_full`). **Read a boss's max from
  `Enemy.max_health`, not `params.max_health`**; the snapshot entry carries it as a 10th
  value only once it has grown.
- **Uninterruptible swings** (`[ai] uninterruptible`: Cinderhide, Rime Warden, Matriarch;
  server): from a swing's windup to the end of its recovery (`Enemy.is_swing_protected`)
  staggers, stuns and pushes are refused; damage and other statuses land, and between swings
  everything works. A player's stagger on an enemy goes through `Enemy.stagger`, never
  `brain.stagger`. `tests/test_boss_swings.gd`.
- **Warning circles on slopes:** the "meteor" and "burst" zone looks (burst = no falling
  stone) are tilted along the ground and raised over bumps (`ZoneSystem.lying_on`, drawing only).
- **Wing gates** (`BossWingGates`, an enemy file's `[wing_gates]`; server; Act 3's Ashwing
  Matriarch, `enemy_ashwing_matriarch.cfg`, a placeholder look, no loot table, only on the trial
  map `wing_trial`): `World._step_wing_gates` (after the boss shields). ALOFT: circles
  untouchable until every `WingLights` marker of its `camp` burns, then lands. GROUNDED:
  warded (`Enemy.warded`: hits only give threat and Ember) until any Wing ability started
  within `reach` by a player of `wing_level` tears it for `open_time`; at `gap_at_health` it
  flies to the `BossPerches` marker of its camp, warded again; weapons can't take it below
  the next gate (`capped_damage`). FINISHING at `finish_at_health`: one more Wing ability
  kills it. One player opens a gate for all. It stays within `roam_radius` of its perch and
  waits in the middle while its target can't be reached from there (`reaches`); nobody left
  within `abandon_range` for `abandon_time` = it starts over and its lights go out. Each point
  is a status (`aloft`, `stolen_fire`, `fire_torn`, `cores_loose`), so nothing new in
  snapshots. `SUMMARY wing_gates landed= torn= closed= gaps= last_cores= finished=`.
  **Wing lights** (`World/Map/WingLights`: `metadata/id`, `name`, `camp`, `look` "brazier" or
  "mirror"; data/wing_lights.cfg): lit by a Wing ability started beside them, out again after
  `burn_time` unless their boss is down (`hold`). `WingLightSystem.lit(peer, id)` is for quests.
  `SUMMARY wing_lights lights= lit= went_out=`. Map builders: gaps to glide, ~12-15 m with the
  landing ~3 m lower (test `test_the_gaps_need_a_glide`), lights more than 2 x `reach` apart.
- **Boss shield tied to living adds** (`BossShield`, an enemy file's `[shield]`; server):
  `World._step_boss_shields` (every tick after the enemies) counts the living enemies of
  `warder_kind` in the boss's camp; `BossShield.step` → `Enemy.warded`: warded while one
  lives; once all fall while it fights (not IDLE) it stays broken that fight even as they
  respawn; IDLE again (walked home after a leash, respawned) re-arms it. While warded,
  `strike_enemy` and `_damage_enemy` hand every hit, damage over time, zone pulse or
  burst to `_shielded_hit`: no damage, stagger, statuses or push, no kill credit; the
  attacker gains threat as if it landed; result `HIT_SHIELDED` ("Shielded"). Clients see
  it as the server-kept status `status` (`rime_shield`: a buff with force/stagger/cc
  immunity and a `marker_color` ring; refreshed at half its time, removed as it breaks,
  so the ring pops), nothing new in snapshots. `break_text` goes to everyone on its
  threat table. `SUMMARY enemy_kinds ... boss_shield_blocked= boss_shields_broken=`
  (no check). **The Rime Warden** (`rime_warden`, GS 299, 10000 health, a 120° 4.6 m
  guard-breaking slam, frost rings at its target's feet every 6 s (`[cast_ring]`,
  `zone_rime_ring`: a 1.3 s "meteor" warning, 180 damage + Chilled) and a 5.5 m frost nova
  when crowded (`[cast_nova]`), `table_rime_warden` always 2 items, 900 XP) stands on its
  shelf (flat `RimeWardenShelf`) at (−296, −514) west of Rime Hollow, ~42 m from the
  hollow's two Cragmaws (more than its leash + their aggro), shielded by two Gloamwardens
  (`RimeWardenWarden1/2`, GS 290, camp `rime_warden`): the last three `EnemySpawns`
  markers of `ashvale.tscn`.
- Optional `[ai] always_aware` (true on the training dummy): the enemy is never
  "unaware" for backstabs, so only rear-arc hits backstab it
  (`EnemyBrain.is_unaware_of`, used by `World._is_backstab`).
- **Server only**: each tick after the players, `Enemy.server_step` runs its
  `EnemyBrain` (IDLE wander → CHASE its threat target → ATTACK when within
  `attack_range` and off cooldown → back to CHASE; STAGGERED when hit by a staggering
  attack; RETURN home past `leash_range` or when nobody has threat, healing on
  arrival). Movement follows the navmesh (`EnemyPath` via `World/EnemyNav`, re-path every
  0.5 s, when the goal moves 1 m or the map changes; `[navigation]` in the enemy file,
  `data/navigation.cfg`); a swing only starts on a direct path (never through a wall:
  `EnemyPath.is_direct`, every corner left within `[paths] straight_tolerance` of the
  straight line, since Godot's paths carry extra points on straight stretches; without
  it Seers walked into melee before casting, session 80); `SUMMARY nav`. The dummy never paths. Not predicted, so no
  PlayerState-style rules.
- **Threat** (`ThreatTable` in `EnemyBrain.threat`, pure, unit tested; tuning in
  `[threat]` of `data/enemy_<kind>.cfg`): threat per peer id from damage it takes
  (`per_damage`; hits, projectiles, bleed: `Enemy.take_hit`), healing someone it has
  threat on (`per_heal` to the healer: `World._heal_player` → `Enemy.on_heal`), and
  coming within `aggro_range` the first time (`proximity`, nearest first so ties go to
  the nearest). Optional `decay_per_second`. The target is the highest threat, but it
  only switches when a challenger has more than `switch_ratio` × the current target's;
  a swing keeps its target, CHASE/IDLE/end of stagger retarget every tick. Dead or
  departed players drop out (`keep_only(targets)`): the next with threat is chased;
  an empty table means RETURN. Leashing wipes the table, and threat is ignored while
  walking home. A taunt (status `forces_target`, see Status effects) forces the
  target and lifts the taunter to `switch_ratio` × the top. `SUMMARY enemies` adds
  `target_switches`, `taunts` (on enemies) and `heal_threat` (enemies that gained
  threat from a heal).
- Enemy swings go through the same `World._strike_player` as player attacks (evade,
  block, guard break, stagger, death). Player attacks on enemies: damage, threat for
  the attacker, stagger × `stagger_multiplier`; death → respawn at home after
  `respawn_time`.
- Snapshots carry `Enemy.get_snapshot()` per enemy; clients interpolate like remote
  players. The windup is telegraphed by the body glowing red.
- Enemies don't collide with players (layer 4; players and enemies only mask the world).
- The test map (60 × 60 m) has walls around its edge (`WallNorth`/`South`/`East`/`West`,
  layer 1, 3 m high: a Seer backing away fell off it); an enemy below
  `data/navigation.cfg [enemies] fall_reset_height` is respawned at its camp
  (`fall_resets=` on `SUMMARY enemy_kinds`).
- The smoke test tunes the Seers' aggro to 45 m (leash 60) so they come to the bots
  and throw (checks `enemy_projectiles` ≥ 1); the other camps stay out of its fights.
- **Training dummy** (`data/enemy_dummy.cfg`, marker `TrainingDummy` at z = +18, the far
  side from the Husks): `[ai] stationary=true` makes `EnemyBrain.step` only count down
  staggers (never moves, turns, swings or keeps threat); hits, statuses and forced movement
  still work. `[stats] reset_time` (any enemy; 0 for the Husk): that long without damage
  → `Enemy._reset` heals to full and puts it back home. Clients show the local player's
  damage on it (`DamageMeter`, fed by `Enemy.record_my_damage` from `_receive_hit`):
  "You: N dmg  N DPS  N s", a pause of `reset_time` ends the fight. Bots ignore it
  (`World._nearest_enemy`). Iron Hide counts it as a hostile nearby. No loot
  (`[loot] table=""`); a reset also forgets who hit it (`damaged_by`).
- Abilities hit enemies through the same path (`max_targets` and modifiers apply); a
  Husk swing into a Riposte is parried like a player's.
- Forced movement works on enemies too (server only, `Enemy.start_force`, same
  `force_*` params; `Enemy.is_force_immune()` is the hook: a `force_immune` status). An enemy's own attack can
  have `force_*` keys: the Husk's `force_distance` is 0 (off); the smoke test turns it
  on (0.4 m: a longer shove pushed the bots out of their fights and broke the guard
  check) with `--tune` so predicted players get knocked back in most runs.

## Maps

- **`World/Map`** (`GameMap`, `game/maps/<id>.tscn`): `data/world.cfg [map] id` picks it
  (default `ashvale`; the smoke test passes `--tune=world/map/id=test_map`). The
  server's tuning reaches clients before their World is made, so both load the same map
  (and map scenes are code: a changed map changes `CodeVersion`). `World._add_map` adds
  it first, at the origin; an unknown id falls back to the test map (logged).
- A map holds its ground/walls (static bodies, layer 1), light and sky, and marker
  groups: `EnemySpawns`, `GatherNodes`, `Stations` (ids = indices: add new ones last),
  `PlayerSpawns` (a new arrival appears around the first; a respawn around the one
  nearest where they fell; each on level ground ≥ `GameMap.SPAWN_CLEARANCE` m around, a
  test checks Ashvale's), `Towns` (where Recall goes: the nearest by distance;
  `metadata/name`; level ground like a spawn point, same test; Ashvale's one is "Ashvale
  Hold" at the town spawn (0, 105), the test map's "the Test Yard" at (10, 12); spawn
  shrines aren't towns), `Npcs` (`metadata/npc`, ids are strings; see "NPCs" under
  "Networking model"; decor keeps off them like other markers), `Interactables` (`metadata/id`, quest
  objects; see "Quest interactables") and `Props` (houses,
  palisade, MapProps).
- **Regions** (F7, `data/regions.cfg`, `RegionRules`; "region", never "zone", in code:
  a zone is an area ability): rectangles per map id (`[region_<id>] map=`), each with a
  name, tier, GS band (`gs_min`/`gs_max`), `default_gear_score`, recommended levels
  (`recommended_level_min`/`_max`, required in the real file: Ashvale 1-15, Coldmarch and
  Sunfall Vale 15-30; `Region.level_text`) and a map colour; min
  edges in, max edges out, so a shared border belongs to one; first match wins,
  `validate()` refuses overlaps (a test runs `validate_file()` on the real file).
  Ashvale's: Ashvale (tier 1, GS 100-199, x -400..400, z -200..200), Coldmarch (tier 2,
  200-299, x -400..100, z -600..-200), Sunfall Vale (tier 2, 200-299, x 100..400, z
  -600..-200; F9: Emberwaste, tier 3, moves north-east past today's map); the test
  map has none. Read-only map data on both sides (the server's
  tuning), nothing sent. Server: an `EnemySpawns` marker without `metadata/gear_score`
  takes its region's `default_gear_score` (`World.placed_gear_score`; a stationary kind,
  the training dummy, keeps its own; Ashvale's 120 = the Husks' own, so nothing moved);
  Client: `RegionBanner` ("ENTERING / <name> / Recommended level N+", no line without one; `[banner]` hold/fade,
  once on joining with `show_on_join`, and on each crossing, staying in a region until
  `border_margin` m past its edge, `region_with_margin`; nothing on leaving every
  region; logs `[client] region: <name>`); the full map draws each region's tint,
  dashed border and name with tier and band near the top of its shown part, a "Region
  border" legend entry, and the title adds the region you're in when it isn't the
  map's name. **Palettes** (F8, visual only): a region's optional `ground_tint` (sRGB)
  / `ground_tint_amount`, `tree_tint` (leaves), `trunk_tint` (trunks and branches,
  G1b2: Sunfall's gold is on the leaves only), `rock_tint` and `pine_share` recolour the
  ground (`Terrain._mesh` → `RegionRules.ground_color`), tint the decor's instance
  colours (trunk tint; the leaves' extra in the MultiMesh custom data,
  `MapDecor.leaf_extra`, multiplied on leaf faces in `model.gdshaderinc`; the plain
  material tints the whole tree by the leaves') and set its pine mix (`MapDecor`,
  `decor_tint`/`trunk_tint`/`pine_chance`,
  `DecorMeshes.tree_variant(x, z, pine_share)`), fading in over `[palette] blend` m
  across the border (`palette_weight`; edges on the map's bounds don't fade). Heights,
  collision and decor positions never change; skipped in the editor (no tuning).
  Coldmarch has one (frosty blue-grey ground, blue firs, silvery rocks, 97% pines; T4),
  Sunfall Vale too (straw-gold ground greyed with ash, gold-tinted trees, 15% pines,
  ash-pale rocks; F9).
  **Moods** (G1f, client drawing only): a region's optional `sun_color`/`sun_energy`,
  sky colours (`sky_top_color`, `sky_horizon_color`, `ground_bottom_color`,
  `ground_horizon_color`), `sky_energy` and fog (`fog_color`, `fog_density`,
  `fog_begin`/`fog_end`, `fog_sky_affect`): the `GraphicsQuality` keys they replace
  (left out = `data/graphics.cfg [look]`'s; Ashvale has none, so it looks as before).
  `RegionMood.target` (pure, `tests/test_region_mood.gd`): a weighted average of the
  base and each moody region by `palette_weight` over `[mood] blend` m (80); then
  `ease_toward` (`[mood] ease` s, exponential). `RegionMoodDriver` (added by `World`'s
  client branch under `World/Map` as "RegionMood"; never on the server) reads the
  camera's position every `[mood] interval` s and sets only those environment/sun
  properties, only when changed past `[mood] epsilon`. `GraphicsQuality.apply` runs its
  values through `RegionMoodDriver.over` (sets the driver's base, keeps the shown mood),
  so a preset change or the server's tuning never wipes the mood and the mood never
  touches the preset. `MapImage` calls `RegionMoodDriver.suspend` around its render
  (the picture shares the sun). Coldmarch: cooler paler sun, bluer sky, silver horizon,
  more blue-grey fog; Sunfall Vale: warm gold sun, ash-grey sky top, gold-grey haze.
- **Terrain** (`Terrain`, `TerrainShape`): a 4 m grid of heights from seeded noise
  (`size` m square around `center`, an x/z in the scene: the map needn't be centred on
  the origin; `TerrainShape.origin()`/`bounds()`),
  `Hills` markers (y = height, `metadata/radius`), edge mountains (`edge_start` m from
  `center`, `edge_height`), `Ridges` (F6: a line of markers per ridge node,
  `metadata/height`/`width`; the edge mountains' profile and variation; the higher of
  two wins) cut by `Passes` markers (`metadata/radius` clear, `blend` back; ridges
  only, not hills or noise) and `Flats` markers (level areas: town, camps, spawn shrines;
  `metadata/radius`/`blend`/`ground`, height = the ground's own at the centre unless
  `metadata/fixed_height`), `Waters` markers (ponds, see "Water"), `Streams` (see
  "Streams"), plus `Roads` (colour only). One flat-shaded mesh and one
  `ConcavePolygonShape3D` from the same triangles; invisible walls on the edge (top at
  least 6 m over the highest edge ground, `TerrainShape.edge_height_range`).
  **Gather nodes collide** (session 78): ore and wood are hex prisms on layer 1
  (`gathering.cfg` `collider_radius`/`collider_height`; 0 = none: fiber), built by
  `GatheringSystem` on every machine before the navmesh bakes, depleted or not.
  **Same on every machine:** no trig in heights, every vertex height a multiple of 1/64
  m (1/256 on a fine cell's side against a coarse one), decor seeded with
  positions/sizes only (hex prism colliders, no rotation), the
  palisade's corners rounded to 1/4096: prediction depends on identical collision.
  `GameMap` snaps every marker and `Props` child onto the ground at load (their y in the
  scene is ignored; `metadata/keep_y` keeps a prop's). `@tool`: the editor shows the
  terrain, decor, water, buildings and palisade; press Rebuild on Terrain, then
  Decor and Water, after moving a marker.
- **Decor** (`MapDecor`, `DecorScatter`): ~520 trees (forests from noise, denser around
  wood nodes) and ~160 rocks, kept off roads, flats, waters (to `water_margin` past the
  bank), markers and props
  (`metadata/clearance`); trunks and rocks collide (hex prisms: a `CylinderShape3D`
  parses into hundreds of navmesh triangles). Drawn with one MultiMesh per model
  (session 71, `DecorMeshes`): 3 pines, 2 broadleaf, 1 autumn (`tree_variant`: pines
  more to the north), 4 rocks; flat-shaded ArrayMeshes coloured per face, one shared
  vertex-colour material, seeded per variant. **Culling** (G1a, session 92): each
  model's instances are split into `data/graphics.cfg [decor] cell_size` (128 m) cells
  (`DecorCells`), one MultiMeshInstance3D per model per cell at the cell's centre with
  `visibility_range_end` (`tree_view_distance` 320, `rock_view_distance` 200,
  `fade_margin` 30); in the editor or with cell_size 0, one per model, always drawn.
  `MapImage` sets every map node's `visibility_range_end` to 0 while it renders the
  minimap picture and puts it back after. **Visual only:** a model may use trig;
  the colliders never come from it (a test keeps trunks inside their prism near the
  ground and rocks fitted to theirs). **Art is made in code** (developer, session 71),
  one family per session, in this style (palette constants at the top of the file),
  built with `MeshBuilder`. **Vertex colours are linear** (Godot's default): a
  palette constant is a linear value; a colour from the editor or a scene export is
  sRGB, so convert it (`srgb_to_linear()`) or it renders washed out. (Compatibility,
  the xvfb `opengl3` checks, draws vertex colours darker than Forward+ relative to a
  `StandardMaterial3D` albedo: judge colours under Forward+, lavapipe below.)
- **Lighting and quality presets** (G1b, `GraphicsQuality`, `game/maps/graphics_quality.gd`,
  client only, drawing only): `data/graphics.cfg [look]` (tonemap AgX, exposure,
  saturation, sky colours, sun, depth fog, SSAO/glow strengths) + `[preset_low|medium|high]`
  (SSAO on/quality, glow on, MSAA, `screen_aa` none/fxaa/smaa, sun shadow distance,
  cascades, atlas size, softness; a preset may override a `[look]` key). `resolve`
  (pure, `tests/test_graphics_quality.gd`): fallback (neutral/off) → look → preset,
  wrong types ignored, clamped, then the renderer's limits (`unsupported`: SSAO is
  Forward+ only; Compatibility has no FXAA/SMAA → none; logged once). `apply` puts it on the
  map's `WorldEnvironment` and `DirectionalLight3D` children and the window viewport
  (+ `RenderingServer` shadow atlas/soft quality, SSAO quality): from `World._ready`
  (client branch), `Main._on_server_tuning` and the O panel (`apply_in(tree)`, live).
  So the maps' own Environment/sun/sky values are editor-only now. The preset =
  `PlayerSettings.graphics_preset` (`[graphics] preset`, null = `[quality] default`,
  medium since G1b2, `GraphicsQuality.preset_for`; `DEFAULT_PRESET` medium if the data has none). Nothing cached. `MapImage` has its own camera Environment (no SSAO, fog, glow);
  only the sun's shadow settings reach its picture. The project is Forward+; xvfb
  checks with `--rendering-driver opengl3` run Compatibility (no SSAO); Vulkan through
  lavapipe (`VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json`) runs Forward+ (~3 fps).
  **SDFGI** (G1g, a trial: kept only if it fits 60 fps at 1440p on the target PC):
  `data/graphics.cfg [sdfgi]` (`enabled` false, cascades, min cell size, y scale,
  occlusion, bounce, energy, biases, read sky light, and the global ray count /
  frames to converge / frames to update light) comes into `resolve` as `sdfgi` /
  `sdfgi_<key>`; it runs only on a preset with `sdfgi_allowed=true` (High) and on
  Forward+ (`unsupported` lists "sdfgi" elsewhere, dropped and logged). The choice:
  a run's `--sdfgi=on|off` (not saved; clicking the O checkbox clears it), else
  `PlayerSettings.sdfgi` (`[graphics] sdfgi`), else `enabled`
  (`GraphicsQuality.sdfgi_choice`). It reads the sky and sun, which
  `RegionMoodDriver` eases: the probes take that in over a few frames
  (`frames_to_update_light`/`frames_to_converge`); the driver never touches SDFGI
  keys and `MapImage`'s own Environment has none. Measure with `--perf-log
  --sdfgi=on` vs `off` (and Godot's `--disable-vsync` before `--`, else frames
  cap at the refresh rate).
- **Terrain textures** (G1c, drawing only, client only): `Terrain._mesh` on a client
  with a screen (`TerrainTextures.wanted()`: not the server, the editor or a headless
  client; `data/graphics.cfg [terrain_textures] enabled`) puts six weights per vertex in
  the mesh (CUSTOM0/CUSTOM1, RGBA8, summing to 255: `TerrainWeights.encode`/`pack`):
  grass, dirt (roads with a 1 m soft edge, dirt flats), sand (waterlines, half of
  gravel), mud (pond/stream beds, a little on damp banks), rock (slopes from normal.y
  0.9 to 0.74, high ground over ~18 m, stone flats), frost (a region's `frost` in
  regions.cfg, Coldmarch 0.6, fading like its palette: `RegionRules.frost_at`), from
  `TerrainShape.ground_kind` (the same classification `triangle_color` uses; colours
  unchanged) and `TerrainWeights.weights` (pure, `tests/test_terrain_weights.gd`).
  `game/maps/terrain.gdshader` blends the layers' textures: world-space UVs
  (`<layer>_scale` m per repeat), triplanar on slopes, a second rotated sample over
  noise patches (`detile_strength`), `macro_tint` of the vertex colour kept (texture ×
  vertex colour ÷ the texture's average colour); textures decoded from sRGB in the
  shader (no `source_color`: Compatibility left them sRGB). A missing file (none ship:
  `assets/textures/terrain/SOURCES.md`, `tools/fetch_terrain_textures.ps1`, ids
  unverified) leaves its layer on the vertex colour, logged once; with none the ground
  renders exactly as the plain material (checked pixel for pixel). Orthographic camera
  (MapImage) = plain vertex colours. The preset's `terrain_textures` (off on Low)
  → `Terrain.set_textures_enabled` from `GraphicsQuality.apply`. Collision, heights
  and colours untouched; `TerrainShape.flat_at` got a grid (same result, faster).
  Weights add ~1.1 s to a client's Ashvale load here (94k triangles; the flat grid
  saved ~0.4 s of it).
- **Model textures and tree sway** (G1e, drawing only, client only): every
  `MeshBuilder` face carries a texture slot in UV.x (`ModelTextures.Slot`: none, bark,
  leaves, stone, wood, plaster, shingles, metal; `slot`, or `palette_slots` = exact
  palette colour → slot first; no UVs when all none): trees bark/leaves, rocks stone,
  houses by palette (plaster walls, timber wood, stone plinth, glass none, roof =
  default shingles), props `PropMeshes.palette_slots()` (cloth, goods, jars, fire
  none), palisade `Palisade.palette_slots()` (logs = default bark). On a client with a
  screen (`ModelTextures.wanted()`: `[model_textures]` or `[tree_sway] enabled`)
  `MapDecor`, `BlockoutBuilding.model_material()` (houses, palisade) and `MapProp._lit`
  use the two shared `ShaderMaterial`s (`ModelTextures.material(sways)`; else the old
  plain `StandardMaterial3D`): `model.gdshader` box-projects the slot's texture in model
  space along the face's main axis (`<slot>_scale` m), tinted like the terrain's
  (`tint`); sRGB decoded in the shader; ortho camera (MapImage) = plain. Trees use
  `model_sway.gdshader` while sway is on (a separate shader: even an unused sway branch
  moved edge pixels): model-space vertices pushed along the grass's wind (`[grass]
  wind_speed`/`wind_scale`, same direction, the gust read at the tree's root) ×
  `strength` × `sway_weight` (0 below `start_height`, squared to 1 at `full_height`,
  leaves × `leaf_factor`, + `flutter`); hex-prism colliders never move; shadows sway
  too. Presets: `model_textures`, `tree_sway` (off on Low) → `ModelTextures.set_quality`
  from `GraphicsQuality.apply` (swaps the trees' shader). Uniforms re-set on the same
  two materials when `Tuning.version` moves. Missing files (none ship:
  `assets/textures/models/SOURCES.md`, `tools/fetch_model_textures.ps1`, ids
  unverified; `TerrainTextures.load_texture` shared) keep that slot plain, logged once;
  with none and sway off the models render as before (checked by screenshot: identical
  but one pixel off by 2/255 on a stall). `tests/test_model_textures.gd`.
- **Grass** (G1d, drawing only, client only): `GameMap._ready` adds `World/Map/Grass`
  (`MapGrass`) when `MapGrass.wanted()` (a client with a screen, not the editor,
  `data/graphics.cfg [grass] enabled`) and the map has a Terrain. Square chunks
  (`chunk_size` 16 m) within `radius` (50 m, on x/z) of the camera, nearest first, at most
  `chunks_per_frame` started a frame and 4 at once on `WorkerThreadPool` (they only
  read the TerrainShape, regions and keep-out boxes built at setup), each one
  MultiMesh of a code-built 5-blade tuft (`MapGrass.tuft_mesh`, 45 vertices, vertex
  colour = a root-to-tip shade, UV.y = height) with instance colours from the
  `GRASS_LUSH`/`GRASS_DRY` palette tinted by `RegionRules.ground_color` at the chunk's
  centre; freed a chunk past the radius. Where (`GrassScatter`, pure,
  `tests/test_grass_scatter.gd`): `candidates()` = chunk area × `tufts_per_m2` × the
  preset's `grass_density`, each drawing the same 7 numbers from a
  `RandomNumberGenerator` seeded by `chunk_seed(seed, chunk)` and kept where its roll is
  under the density (bilinear over a `sample_step` grid): `density_from_weights` = the
  ground's `TerrainShape.ground_weights` grass + `frost_share` × frost, 0 below
  `min_normal_y`; so none on roads, stone/dirt flats (the plaza), sand, mud, under
  water or rock, and none inside a `BlockoutBuilding`/`MapProp` box. `grass.gdshader`
  (`world_vertex_coords`): wind sway × height², tufts shrink into the ground over the
  last `fade` m; lit with an up normal on both sides; no shadows cast. Chunks draw on
  render layer 20 (`MapGrass.RENDER_LAYER`), which `MapImage`'s camera and
  `map_bounds` leave out. Presets: `grass`/`grass_density` (Low off, Medium 0.6, High 1)
  → `MapGrass.set_quality` from `GraphicsQuality.apply` (a change rebuilds). No
  colliders, navmesh, sim or network. `--perf-log` prints `[client] grass at (x, z):
  chunks= tufts= built= build_ms_avg= build_ms_max=` every 5 s. Measured (Compatibility,
  xvfb, High): ~30k tufts with the camera on the plaza, ~35-37k in the meadows and at
  Mirror Lake, ~18k in Coldmarch, ~10 ms per chunk on a worker thread.
- **Houses** (session 73, `BuildingMeshes`): a `BlockoutBuilding` with `roof_height`
  > 0 is drawn as a timber-frame house on its collider box (walls exactly on the box's
  sides, trim a few cm proud, door and step on −Z, ridge along X); `wall_color` /
  `roof_color` from the scene; shutter colour and chimney from `style_seed()` (its
  position). `BuildingMeshes.wall_layout` picks door/window/brace per ~2 m bay. The
  front step has an invisible ramp collider (`BuildingMeshes.step_ramp`, 1/64 m).
- **Props** (session 75, `MapProp` + `PropMeshes`): every smaller prop under `Props`
  is a `MapProp`: `kind` (brazier, standing_stone, ruin_wall, ruin_pillar, crate,
  barrel, fence, stall, sundial, head_gate) and `size`, the box it collides as (origin at its base, front
  −Z); the model stands in that box, reaching `PropMeshes.BURY` m below it for slopes
  and at most `OUTSIDE` m past its sides (awnings, fallen blocks), seeded by position.
  A brazier adds its fire (unshaded vertex colours, a flicker in `_process`) and an
  OmniLight. Give small ones `metadata/clearance` ~1.5 (decor keep-out).
  **Ruin walls collide as their broken top** (`MapProp.colliders`): which blocks
  stand is `PropMeshes.ruin_wall_layout` (integers in 1/64 m from `size` and the
  position seed, its own RNG stream via `randi_range` only), drawn by the model and
  turned into colliders by `ruin_wall_blocks`: the length cut where the standing
  stone's height changes, each piece a box from the ground to 1/64 m under the
  highest block over it (unit tested: inside the footprint, whole 1/64 m, no gap at
  the base, never above the drawn top). **Ruin pillars collide as their column** (session 89):
  `PropMeshes.ruin_pillar_layout` (integers in 1/64 m: plinth, drum
  radius, column top, the fallen drum's direction of 8 (odd seeds), distance and
  height), drawn by the model; `MapProp.colliders` = the plinth's box,
  `MapProp.hulls` = `ruin_pillar_hulls`: hex prisms (`ConvexPolygonShape3D`, corners
  rounded to 1/64 m, no trig) for the moulding, the drums up to `PILLAR_BREAK` under
  the top (the slanted break is above) and the fallen drum lying on its side, each
  inside the octagon drawn there (unit tested by rays against the model). Every
  other kind is one box of `size`.
- **Palisade** (session 74; even gates 2026-12-16): wall segments (box colliders between
  corners rounded to 1/4096, `WALL_COLLIDER_HEIGHT` 6 m tall over the ~3.2 m stakes: never
  vaulted over) round the ring, and one left-out segment per gate (`Palisade.openings`,
  `corner_angles`): its two posts stand on the ring at the gate's direction ±
  `gate_half_angle` (asin of `gate_width` / 2 / radius), so every gate is `gate_width`
  (8 m) between post centres and centred on its direction (Ashvale: 7.998 m each, was
  6 m east, 9 m west/north); each stretch of wall between two gates is cut into equal
  segments about `segment` (3 m) long. A gate touching another is left out (warned).
  Each gap gets a gatehouse with **colliders** for its two posts and two
  leaves (open 90° into the town; `gate_colliders`, built in `gate_frame`, square by
  construction, from the rounded corners with + − × ÷ and sqrt only, so every machine
  builds the same). Everything else (stakes, rails, lintel, roof) is one visual mesh.
  Tests (`tests/test_maps.gd`): gates the same width and centred, Ashvale's roads through
  the gates clear of the posts (WestRoad's P1 moved to (−40, 105) so it runs straight
  west through its gate).
- **Water** (session 76): `Terrain/Waters` markers (`metadata/radius` = the shoreline on
  average, `depth` of water at the deepest (≤ 1.3 m: wadeable, no swimming), `bank`,
  `blend`, `wobble`; `fixed_height` as for flats). `TerrainShape._water_bed` levels the
  ground out to radius + bank (level = the lowest ground at the centre and 8 points
  around the bank, so it sits low), the bank falls `WATER_DROP` (0.5 m) to the
  shoreline, the bed sinks to `depth` over `WATER_SHELF` × radius (polynomials, no
  smooth step at the waterline: a clean shoreline); the shoreline wobbles by a seeded
  noise of the point (`shore_offset`). Heights are quantized like the rest, so
  collision stays identical. Ground colours: muddy `BED` under water, `SAND` along the
  waterline, damp grass on the bank. **The surface is visual only** (`MapWater`, a
  `Water` node beside `Decor`): `WaterMeshes.surface` puts a flat triangle at
  `water_surface(i)` over every ground triangle near it that dips below (each split in
  four), coloured by the depth under each corner (foamy and clear at the shore, dark
  and opaque in the middle); `water.gdshader` ripples it (three crossing sine waves)
  and shades it flat (normals from `dFdx`/`dFdy`, a little fresnel; under an
  orthographic camera, the minimap's picture, it draws `map_shallow`/`map_deep` blue).
  **Depth per pixel** (`data/graphics.cfg [water]`, client drawing only): the shader
  reads the ground under each pixel from `hint_depth_texture` (Forward+ and
  Compatibility both checked) and colours by that vertical depth with the vertex
  curve (`foam_depth`, `full_depth`; colours from `WaterMeshes`, sent as Vector4s:
  Forward+ converts a Color uniform as sRGB, a vertex colour not), a soft waterline
  (`edge_fade`) and a foam line off the shore (`foam_line_width`/`strength`), so the
  shore and deep tint no longer zig-zag on the 4 m triangles; `enabled=false` = the
  vertex colours; `MapWater.shader_params` (pure, tested) sets the uniforms when
  `Tuning.version` moves. The terrain's own sand ring is still per triangle. Reeds with
  cattails along the shoreline and lily pads (some with a bud), seeded. No collider:
  players and enemies wade, enemies path over the beds (layer 1 ground). On a client
  `MapWater` draws one invisible triangle in front of the camera for 3 frames
  (prewarm). A test keeps Ashvale's waters off markers, props, flats and roads,
  walkable (< 40°) and never drawn over a dry hollow past the bank (a pond on a slope
  needs a wider `blend`; a stream's channel through the bank is allowed).
  **Drawn at the surface** (client only, drawing only): a loot drop's look on a bed
  floats there (`LootDropVisual.floating`, half sunk, rocking) and zone looks are
  drawn at the surface (`ZoneSystem.drawn_at`; walls and decoys stay on the bed);
  server positions, areas and pickup reach unchanged (`WaterLevel.lift_point`,
  `TerrainShape.water_height_at`). **Wading** (`WadingSplashes`, World/Wading, made
  by `World`'s client branch when the map has water and a screen): ripple rings
  round each drawn player and enemy in water ≥ `min_depth` (more often when faster,
  now and then standing; none when the feet are over the surface: jumps, Vault) and
  droplet spray from `spray_speed` (run, roll); two pooled MultiMeshes, unshaded,
  after the water (`render_priority` 1), on `MapGrass.RENDER_LAYER`; data/graphics.cfg
  `[wading]`. No sound, slowdown or swimming.
- **Streams** (2026-12-13): `Terrain/Streams/<Node3D>/<Marker3D>...`, the centre line
  from the source down to the mouth (like a road; on the stream node `metadata/width`
  3, `depth` 0.45 (wadeable, no swimming), `bank` 2, `blend` 5, `wobble` 0.3).
  `TerrainShape._build_stream` samples the surface every ≤ `STREAM_SAMPLE` m: the ground
  (flats + ponds) on the line less `STREAM_DROP` (0.375), a running minimum from the
  source (never rises downstream; it digs through rises), quantized, and never below the
  surface of the pond its mouth is in (it ends exactly there; inside a pond's shoreline
  + bank it only digs). `_stream_bed`: level ground (surface + drop) blended in over
  `blend`, widened to `STREAM_CUT_BLEND` (4) × the cut or fill on the line, a blend out
  to either side and round the source (hillsides stay < 40°); the bank falls the drop
  to a waterline wobbled by noise (`STREAM_EDGE_WAVELENGTH`); the bed a parabola to
  `depth`. Where along the line a point is (`stream_nearest`) blends the parts of the
  line within `STREAM_BEND_BLEND` m of the nearest, so nothing jumps inside a bend.
  **Fine cells:** every grid cell the channel + bank (+ `FINE_MARGIN`) may reach is
  split `FINE_SPLIT` × `FINE_SPLIT` (1 m), heights quantized like the rest; a fine
  cell's side against a coarse cell lies on that side's line (heights interpolated,
  multiples of 1/256 m) and the coarse triangle owning the side is cut into a coplanar
  fan through those points (`cell_triangles`, `_fan`): no T-junctions, `surface_height`
  unchanged there, the collider is the same triangles (a test checks every inner edge
  has two triangles). `water_height_at` (camera clamp) covers streams; decor keeps
  `water_margin` past their banks; colours: bed, gravel at the waterline, damp banks.
  The surface (`WaterMeshes.stream_triangles`, visual only) sits at the stream's own
  surface at each vertex (slopes downstream), over fine triangles within its bank that
  dip below it (a pond's shoreline + bank is the pond's); its UV is (m along it, 1)
  and `water.gdshader` runs a wave downstream (`flow_wavelength`, `flow_speed`); reed
  clumps along the banks a noise picks (`STREAM_REEDS_PER_METER`,
  `STREAM_REED_PATCHES`), never at a road (fords). Enemies wade (navmesh from the
  ground; Ashvale's bake unchanged, ~1.0 s). Tests: `tests/test_streams.gd`.
- **The world** (F6, `ashvale.tscn`; 800 × 800 m, `size` 800, `center` (0, −200):
  x −400..400, z −600..200; for Evan to confirm): Ashvale (below) is the south, its
  ground and markers unchanged (`test_ashvale_keeps_its_ground`); its old edge
  mountains are ridges now (`OldNorthEdge` z −200 across the whole width,
  `OldWestEdge`/`OldEastEdge` x ±200, 40 m, 35 m wide: the same shape) with passes on
  the roads: `NorthPass` (20, −200, NorthRoad), `NorthWestPass` (−110, −200,
  NorthWestRoad from the Seer circle), `WestPass` (−200, 5), `EastPass` (200, 40);
  each road runs ~60 m past its pass. Planned regions (F7-F9): Ashvale z > −200,
  Coldmarch (tier 2) x −400..100 and Sunfall Vale (tier 2, F9) x 100..400, z −600..−200,
  split by `NorthDivide` (x 100, 24 m, a pass at (100, −420)). The new ground is empty
  (no markers yet) apart from decor; minimap picture `[image] size` 2048.
  Measured (Linux, headless): map load ~1.7–2.2 s (0.8 s at 400 m; terrain ~88k
  triangles, was ~28k; decor 2000 trees and 620 rocks, was 520 and 160), navmesh startup bake ~3.7 s (676 tiles of 32 m, ~70k
  polygons; was 0.68 s, 169 tiles). `test_every_marker_is_inside_the_map_and_off_steep_ground`
  keeps markers and props inside `edge_start`, off ridges and under 40°;
  `test_the_old_edge_is_a_ridge_with_walkable_passes`. `road_distance(x, z, within)`
  has a quick grid path for big maps (colours, decor).
- **Ashvale** (session 64, blockout, `ashvale.tscn`; north = −Z gets harder): town at
  (0, 105) (palisade r 34 with east/west/north gates, 6 houses, the Forge at (9, 95),
  the training dummy at (−13, 95), a spawn brazier on the plaza); spawn shrines west
  (−115, 5), north (25, −85), east (120, 45); Husks ×3 at (−55, 72) and (55, 66) (GS
  120); Thornlings ×3 west (−105, 51, GS 140) and east (95, 8, GS 145); Cinder Seers ×3
  in a stone circle (−75, −48, GS 150) and ×2 at ruins (123, −72, GS 155); Cragmaws ×1 on
  the north ridge (12, −130, GS 180) and ×2 in a hollow (−116, −121, GS 185); 21 enemies (+ Bram's Husk, GS 130, at the east Husk camp, and 4 Emberharts in the
  south-west meadows: 67 on the map);
  40 gather nodes at first (now clusters, see "Node clusters"; 10 fiber in meadows, 11 wood in forests, 10 ore in the rocky north
  and on hills; session 69 added the last 9; then 3 each of tier 2 gloomsteel,
  frostbark and silkreed near the Cragmaw camps, z -100..-148, F3); 4 waters (session 76): Mirror Lake
  (−32, −16, r 16) in the middle, ponds east (76, −80), under the north-east
  mountains (128, −128) and south-west (−108, 132); 3 streams (2026-12-13): LakeBrook
  from the north ridge's foot (−18, −116) south into Mirror Lake (89 m), EastBrook from
  the east rise (140, −36) across the east road (a ford) into the east pond (78 m),
  WillowBrook from the south-west mountains' foot (−153, 159) into Willow Pond (53 m,
  2.6 m wide). Roads from the town's gates to the shrines and camps. The
  enemies' navmesh took ~0.65 s to bake at startup at 400 m (169 tiles; the 800 m world: ~3.7 s, 676); an enemy-blocking
  wall rebakes its 1–4 tiles in ~15–30 ms and is live on the map ~0.1 s after it goes up
  (it was a ~1 s whole-map rebake). Paths over ~290 m can stop short (Godot's
  default 4096-polygon search limit), far past any leash.
- **Coldmarch** (F8, tier 2, the same `ashvale.tscn`, north of the old north ridge,
  x −360..70, z −235..−560; through NorthPass (20, −200) and NorthWestPass (−110,
  −200)): outpost **Coldmarch Watch** at (−45, −285) (`Towns` + a `PlayerSpawns`
  point + a brazier at its centre, like Ashvale Hold; flats WatchYard r 9 stone and
  ColdmarchWatch r 24; 3 houses; the Forge `WatchForge` at (−36, −295)); camps (marker
  `metadata/gear_score`, harder north): Husks ×3 Frostgate (−165, −262, GS 200) with a Gloamwarden,
  Thornlings ×3 by the pass (50, −295, 205) and Rimewood (−250, −315, 215, with a Gloamwarden), Seers ×3
  at the Hoarstone circle (−150, −395, 235, 4 stones; + a Gloamwarden, `HoarstoneWarden`,
  the last EnemySpawns marker, for quest 2.2) and ×2 at the Divide ruins (40,
  −455, 250), Husks ×3 north (−130, −505, 260), a Cragmaw on North Knoll (−60, −475,
  275) and ×2 in Rime Hollow (−250, −520, 295), and the boss, the Rime Warden (−296, −514,
  299) with 2 Gloamwardens (290) on its shelf west of the hollow (see "Enemies"): 25
  enemies (later markers than Sunfall's); 18 tier 2
  nodes (6 each of gloomsteel, frostbark, silkreed; frostbark draws forests like wood,
  `MapDecor.FOREST_KINDS`); waters Rimewater (−110, −335, r 13) and Frostmere (−210,
  −455, r 16); the landmark, the Frostfang Stones (3 standing stones 11/8.5/6.5 m) on
  Frostfang Hill (5, −335, 14 m), seen from NorthPass; hills WestFells, NorthKnoll,
  RimeHollow (a hollow); roads: NorthRoad and NorthWestRoad on to the Watch,
  WatchNorthRoad, HoarstoneRoad, DivideRoad (east through DividePass (100, −420)),
  WestFellsRoad, RimeRoad. `tests/test_coldmarch.gd`: the outpost and Recall to it,
  markers on level ground clear of water, props, trees and rocks, camps' GS in the
  band and their leash + reach + 15 m clear of every town/spawn/station, roads from
  both passes, the landmark's line of sight, and every marker on one enemy navmesh
  piece with the Watch (a real Recast bake of the region at 0.5 m cells, ~6 s). The
  checks live in `tests/region_test_case.gd` (`RegionTestCase`, no tests of its own),
  shared with Sunfall Vale.
  `TerrainShape` skips hills/flats past their reach with a box test (same heights,
  quicker with many flats).
- **Sunfall Vale** (F9, tier 2, `ashvale.tscn`, north-east of the old north ridge, east
  of NorthDivide: x 125..360, z −235..−565, flat river farmland; through `SunfallPass`
  (290, −200, `SunfallRoad` from the east pass road's end (255, 40)) and DividePass
  (`DivideRoad` on to the outpost)): outpost **Lanternford** at (240, −310) (`Towns` +
  `PlayerSpawns` + a brazier at its centre; flats LanternfordYard r 9 stone and
  Lanternford r 24; 3 houses in straw and cream; the Forge `LanternfordForge` at (228,
  −303); two lantern braziers (2.2 m) at the ford, (268, −266) and (281, −266));
  camps (harder north): Husks ×3 Sunfall Fields (172, −334, GS 205), Thornlings ×3
  Hedgerow (330, −330, 215), Seers ×3 Granary ruins (175, −405, 235), Thornlings ×3
  Ashfield (335, −440, 245), Husks ×3 + a Gloamwarden Millrace (190, −488, 260),
  Cragmaws ×2 Barrowfield (320, −520, 285), a Cragmaw on Stubble Knoll (245, −550, 295):
  19 enemies (62 on the map); 18 tier 2 nodes (6 each, ids after Silkreed9: Gloomsteel10-15,
  Frostbark10-15, Silkreed10-15); the Sunfall River (`Terrain/Streams/SunfallRiver`,
  3.6 m wide, from (345, −245) west past Lanternford's ford into Goldmere (172, −273,
  r 14)); the landmark, **the Harvest Sundial** at (255, −392): a `sundial` MapProp
  (3.2 × 15 × 3.2 m: stepped plinth, tapering ash-stone shaft with gilded bands, a gilded
  cap and sun disc; collides as `PropMeshes.sundial_blocks`, the plinth step and one box
  per shaft stretch inside the drawn stone, 1/64 m) on a stone dial flat (r 12) ringed by
  8 hour stones, seen from SunfallPass and DividePass; roads SundialRoad, ValeNorthRoad,
  MillRoad, EastFieldRoad. `tests/test_sunfall_vale.gd` (`RegionTestCase`, like Coldmarch;
  both pass roads see the Sundial). The session-90 tier 3 node kinds stay unplaced.
- **Drowsmere** (Act 3's first zone, tier 3, first layout in simple shapes, `ashvale.tscn`,
  north of Coldmarch: x -400..100, z -1000..-600, 500 x 400 m (a default, not confirmed by
  Evan); one way in, `ThawPass` (-100, -600)): the world is now 800 x 1200 m (`Terrain`
  `size` 800 along x, `size_z` 1200 along z, `center` (0, -400); `size_z` 0 = square);
  x 100..400, z -1000..-600 is closed empty land kept for Emberwaste (behind `EmberDivide`,
  a rockfall on `AshRoad`). Older ground, trees and rocks haven't moved
  (`MapDecor.scatter_area` keeps the old scatter to the old square; new land uses
  regions.cfg's ground cover). Outpost **Reedhollow** (-40, -680) (`Towns`, `PlayerSpawns`,
  brazier, Forge, 3 houses); the reed causeway through the drowned grove, then a boardwalk
  waded in its gaps, to the landmark, **the Sunken Aerie** in the mere (-150, -850, r 80):
  courtyard, a level waist-deep hall 42 x 42 m, and a tower with a three-flight stair to a
  room at 12.5 m and walls to 30 m; east of it a glide course (`GlideLedge0-2`,
  `GlideLanding`: 13 m gaps, each 4 m lower; a plain jump falls short, the stair is the way
  round). Camps GS 305-375 (Gloamwardens stand in for the unbuilt Gloomwisps in
  `aerie_courtyard` and `hidden_pool`), 26 tier 3 nodes. For quests and wings to use, no code
  behind them yet: `Interactables` `marker_pole_1..4` and `flooded_ledger`, `WingLights`
  (`drowned_brazier_1..3`, camp `drowned_hall`), `StorySpots` (Nessa, Oren, Vesk; plain
  markers). `metadata/wading = true` marks what stands in water, on a bank or indoors on
  purpose (the map tests skip it); a marker with `metadata/keep_y` isn't snapped to the
  ground (`GameMap`; the tower-top Seers). A flat's `metadata/strength` under 1 only softens
  the ground toward its height (`FenFloor`), and decor still grows there. Blockout
  `MapProp` kinds: `block`, `ramp`, `plank_ramp`, `planks`, `pole`, `snag` (each collides as
  drawn). `tests/test_drowsmere.gd`. The server's navmesh bake at start went from ~4.9 to
  ~7.0 s in the cloud (676 to 988 tiles).
- **Minimap and full map (M)** (build order 5.2.3, client only: never sends anything, no
  `PlayerState`, not built on the server): `MapImage` renders `World/Map` once, 2
  frames after it loads, from straight above (orthographic, square around every
  `GeometryInstance3D` in the map + `[image] margin`, its own Environment: no fog,
  flat sky light, a little darker than the game), so any map (and anything a later
  map adds, e.g. water) is drawn with no per-map work; outer pixels cleared so past
  the edge is blank. Icons come from what the client already has (`MapSource`):
  players and enemies in its snapshots (interest radius; party members anywhere),
  `GatheringSystem.nodes` (dimmed while depleted), `CraftingSystem.stations`,
  and the quest targets. **Quest targets** (`QuestTargets.find`, `MapSource.quest_targets`,
  recomputed every 250 ms): the open objectives of the quests the tracker shows, and always
  the main story quest's (`main=true` in quests.cfg, `QuestLogView.map_ids`; its marks 1.3x,
  `MapIcons.MAIN_QUEST_SCALE`, its name right under its mark); with no story quest under way,
  the NPC who gives the next one, whatever your level ("The Last Signal (level 15)",
  `QuestRules.next_main`; the tracker says "Next: ..." on top): talk,
  deliver and hand-in = the NPC; interact = the object, or the one that gives its missing
  item; defend = its spot; reach = the place and its radius; kill and quest_drop = the
  spawn groups that count in the nearest one's region (`MinimapMath.group_spawns`: by
  `metadata/camp`, else same kind within `[quest_targets] spawn_merge` m); gather = the
  nearest node with something left (skinning: the animals); craft = the nearest station;
  ember and rebirth = the objective's `place` in quests.cfg ({"enemy"}, {"npc"} or {"x", "z",
  "radius"}: `Objective.place`; none without one: give such a step one). A test checks every real quest step
  has one on Ashvale. On the minimap enemies fighting
  (CHASE/ATTACK/STAGGERED: `MapIcons.enemy_fighting` on `Enemy.drawn_mode`, the
  interpolated snapshot's mode, client only) are drawn bigger, bright and rimmed on top of
  idle/returning ones (muted red); `[enemies]`, `MapIcons.EnemyStyle`. Tuning: `data/minimap.cfg`. **Zoom** (full map only): the mouse wheel or `=`/`-`
  (`map_zoom_in`/`map_zoom_out`, handled in `MapPanel._input` while it's open) step
  by `zoom_step` from 1× to `zoom_max`; the map frees the mouse while open (a cursor;
  World sends no attack or block while the mouse isn't captured, and the map takes
  every mouse button press so Player doesn't recapture it; WASD, jump, dodge and the
  ability keys still work), so the wheel zooms toward the point under the cursor
  (`MinimapMath.zoom_focus`) and left-drag pans (`pan_focus`); it opens centred on
  you and follows you until moved, Home (`map_center`) or a middle click centres it
  again; the shown square always stays inside the map's (`MinimapMath.zoomed_square`,
  `clamp_focus`, `to_panel`); icons × `icon_scale` (zoom ^
  `icon_growth`, ≤ `icon_max_scale`), names × its square root; the zoom is kept
  between openings unless `reset_zoom_on_open`. The loot prompt, feed and equip bar
  hide while the full map is open (`LootHud._process`). Only checked under the Compatibility renderer (xvfb):
  `MapImage`'s `AMBIENT_ENERGY`/`EXPOSURE`/`SATURATION` set the picture's light.
- To redo the overview image: load the map under an orthographic camera at y 200,
  size 400 (session 64 did it with a throwaway scene; no tool yet). Session 71 checked
  decor the same way: a gitignored scene in `build/` that instances `ashvale.tscn`,
  moves a `Camera3D` to a few spots (e.g. the densest trees in a region) and saves
  `get_viewport().get_texture().get_image()` PNGs, launched like
  `screenshot_run.ps1`'s client (`override.cfg` with `no_focus`, deleted once it's up).

## Controls

WASD move, Space jump, Shift dodge, left click tap = light / hold = heavy, hold right
click = block, Q/E/R abilities, Z/C Wing abilities, X swap weapon, K mastery panel (K
or Esc closes it), T/Y/N/L/Delete party (see below), F interact (pick up your loot in
reach, else talk to an NPC (within `[talk] range` and `aim_angle` of the crosshair, so the
Forge's smith doesn't take F from the Forge), else gather a node, else use a station:
nearest the crosshair within each; `GatherNode.interact_choice`; F also closes the
dialogue or Forge panel it opened), P
tradeskills, H journal (H or Esc closes it), J quest log (J or Esc closes it; the quest tracker on the right is always on), G trade with the player at the crosshair (Y/N answer a request while no
party invite waits; the trade panel's Cancel or Esc ends it), I
inventory (I or Esc closes it), O settings (O or Esc closes it), M full map (M or Esc closes it; it frees the mouse: left-drag pans, the wheel or = / - zoom it, Home re-centres; the minimap is always
on, bottom right), B recall to the nearest town (stand still for the cast), F3 hitboxes, F1 shows/hides the keybinds list (bottom
left, `KeybindsPanel`: keys read from `InputActions`), Esc frees the mouse. Aimed area abilities
(their zone lands at the crosshair) cast when their key is **released**; holding shows
the marker; right click or Esc cancels (`AimHold`).
A panel that uses the interact key reads it in its own `_input`: it may be bound to a
mouse button, which a full-screen panel keeps from `_unhandled_input`.
Panels that need the mouse join the `modal_ui` group: while one is visible, clicks and
wheel scrolls don't recapture the mouse. I and K close each other
(`InventoryPanel.hide_other_modals`); a closing panel recaptures the mouse only if no
other `modal_ui` panel is visible. 1–9 are reserved for later (consumables):
don't bind them to anything else.
**Every key above can be rebound** (O, Keys tab; saved per machine, `InputActions`),
except Esc and left/right click (Mouse 4 and 5 can be bound too); 1–9 are refused. The client reads keys only through
InputMap actions (`World` polls them; bots never do), and on-screen hints name the bound
key (`InputActions.key_label`); server notices that name a key carry a
`{key:<action>}` token the client fills in (`InputActions.key_token`/`fill_keys`; only
"Discard something (I)" so far). Still hard-coded: the docs.

## Loot and gear (milestone 2)

- `data/loot.cfg`: rarity tiers (affix count, color) and loot tables (`[table_<id>]`:
  drop chance, rolls, gear score range, item and rarity weights). `data/items.cfg`: item
  definitions (slot, weapon type for weapons, primary stat per gear score).
  `data/affixes.cfg`: bonus stats, their slots and value ranges per 100 gear score.
- **No attributes** (STR/DEX...): `design/classes.md` decided against them. Gear stats
  modify combat numbers directly (damage_pct, crit_chance, max_health, ...).
- Weapon items only name a weapon type (`data/weapon_<type>.cfg` holds the attacks) and
  are class-locked. `weapon_power` is a percent of the weapon file's damage.
- `LootRoller` is server only and seeded by a `RandomNumberGenerator`.
- **Personal loot** (`LootSystem`, server): an enemy's `[loot] table` (enemy file; ""
  = none) is rolled once per player in `Enemy.damaged_by` (anyone whose hit, projectile
  or damage over time took health since it (re)spawned or healed at home) when it dies
  (`World._damage_enemy` → `on_enemy_killed`), `LootRoller.roll_kill`. Each roll that
  drops something becomes its own `GroundLoot.Drop`, `[drops] scatter` m from the body
  (each player's roll leans to their class: `LootRoller.class_item_weights`, loot.cfg
  `[drops] own_class_weight` 3 for weapons/Wing Enhancements their class can use,
  `other_class_weight` 0.1 for other classes', armor unchanged),
  (snapped to the ground), seen only by its owner, gone after `[drops] lifetime`. No
  party loot rules needed. **Its spot** (`LootSystem._drop_spot`, `DropSpot`: pure,
  unit tested): `[drops] spot_attempts` directions from a random start at `scatter` m,
  then at half; the first whose snapped spot has no layer-1 collider in a
  `spot_probe_radius` sphere resting on it and a clear line from the body at that height
  wins (never in/on a crate, house, tree, rock, node or past a wall), else the body's
  own spot. `SUMMARY loot ... drop_spots_moved= drop_spots_fallback=` (no checks).
- **Pickup** (F): the server moves the sender's drops within `[drops] pickup_range`
  (horizontal, its own positions; not while dead) into their `Inventory`, nearest
  first; a full inventory (`[inventory] slots`) leaves the rest on the ground with a
  notice. Items get a `uid` in the inventory (requests name items by it). Discard (two
  clicks in the I panel) deletes an item. Inventories live on the server and are saved
  with the character (see "Saving"); ground drops aren't saved.
- **Client**: `LootDropVisual` (sack, a beam in the best item's rarity color, its name
  drawn on top), the "[F] Pick up" prompt and a feed of pickups/notices (`LootHud`,
  canvas layer 2, above the HUD), `InventoryPanel` (I: newest first, rarity color, kind,
  gear score, `Item.stat_lines`). A `--bot` picks up its drops when within 80% of reach.
  Counted in `SUMMARY loot` (server) and `SUMMARY client=N loot` lines; the smoke test
  checks drops and a pickup (with `drop_chance` 1).
- **Salvage** (`SalvageRules`, `data/recipes.cfg [salvage]`, `RecipeDefs.salvage_*`):
  the I panel's Salvage... menu on a bag gear card (Salvage into <yield> / Discard)
  sends `_request_salvage(uid)` (LootSystem). The server refuses while defeated, for
  the item being equipped, and through `SalvageRules.check` (not in the bag:
  equipped gear can't; resources; no yield; no room); else on a bag copy first
  (the item out, then the stacks in, so its slot counts as room) the item becomes
  floor(input × `return_fraction` × `rarity_multipliers[rarity]`) of each input of
  the first gear recipe that outputs it, the largest input at least `min_main`; gear
  with no recipe (Wing Enhancements) uses `fallback_tier_<tier>` as its inputs.
  Anywhere (no station), no tradeskill or character XP. Then `_send_inventory`
  (saved; an offered trade item leaves the offer via `on_bag_changed`) and one notice
  "Salvaged X: +3 Rustvein Ingot, +1 Pine Plank". The panel computes the same yield
  for display only. `SUMMARY loot ... salvaged= salvage_refused=` (no smoke check).
- `ItemDatabase.validate()` checks the three files against each other; a unit test runs
  it on the real data. `tools\roll_loot.ps1 [-Table husk] [-Kills 50000]` prints what a
  table really drops.
- **Item tiers** (F5, design/progression.md): items.cfg `tier` (default 1; resources
  too). Each tier has a family per kind of gear: a line (`ItemDef.line()`) = the weapon
  type, the Wing Enhancement's class, else the armor slot. Tier 2: Gloomsteel (metal
  weapons, gauntlet), Frostbark (bows, crossbow, staves), Silkreed Wraps, Ringmail and
  Wayfarer armor, Gloaming <word> Wings; tier 3: Cinderglass, Embercedar, Ashbloom
  Wraps, Ashplate and Ashbloom armor, Kindled <word>. Tables keep naming tier 1 items;
  `LootRoller.roll_table` swaps each pick for its line's item of the drop's tier
  (`ItemDatabase.roll_drop_tier`: the killed enemy's GS against loot.cfg `[tiers]
  min_enemy_gear_score` [0, 200, 300], then `lower_tier_share` 0.2 one tier lower;
  `tier_item`, evenly among a tier's two armor families). Tier 1 kills draw nothing
  extra from the RNG. `validate()` checks tiers, thresholds and that every tier 1 line
  has an item at every tier. **Bands** (T1/T6): loot.cfg `[tiers] gear_score_min`/`max`
  = 100-199 / 200-299 / 300-399 / 400-499 / 500-599; a drop's or craft's gear score
  never leaves its tier's band (`ItemDatabase.tier_band`, `clamp_to_tier`). **Tier
  unlock** (T3 → Q6, `LootRules`, pure, `tests/test_loot_unlock.gd`): each player's
  roll takes the enemy's tier capped at `LootRules.player_tiers` (per kind: weapon,
  armor, wings): tier 1 always; completing a quest with quests.cfg `unlocks_loot_tier`
  N opens up to N for every kind (`quest_tier`, the feed line "Tier N gear can now drop
  for you.", the J log's "Tier N loot: complete <quest>", `next_unlock_text`); a save
  from before this keeps the old crafting rule's tiers once at load
  (`QuestRules.settle_loot_tiers` → `LootRules.kept_tiers` from the saved tradeskills,
  saved as the quests dict's `kept_loot_tiers`, its presence the marker; new
  characters `{}`); `loot.cfg [unlock] crafting_path=true` brings back the crafting
  path (a skill at a tier's start level, 20 / 45; weapon/armor skill, the higher for
  Wing Enhancements; default false). `LootSystem._unlocked_tiers` reads
  `QuestSystem`; `roll_loot.ps1 -UnlockedTier N`. **Affix lean**: items.cfg `affix_weights` (affix id →
  relative weight, missing 1; only affixes the slot can roll): Ringmail/Ashplate lean
  to Hearth/Scorch at 1.3× Padded's armor, Wayfarer/Ashbloom to Ferocity/Rage at
  0.75×. Shown as "Tier N" in `Item.kind_text` (tooltips, trade, craft result) and
  "T2" on bag cards. Tests: `tests/test_item_tiers.gd`.
- An affix may set `min_rarity` (a rarity id): lower rarities never roll it (and roll
  fewer affixes if the slot's pool runs short); `validate()` checks the id. Kindle is
  Epic/Legendary only (about +20–30% Ember gain).
- **Gear score** (`data/gear.cfg`, `GearScore`, New World's community-datamined
  curves): an item's main stat = `primary_base` (items.cfg, its value at GS 100) ×
  `factor(GS)`: ×1.0112 per whole 5 GS up to 500, then ×(1 + 0.0112 × 0.6667) per 5.
  Weapon/wing power 100 = the weapon file's damage, so an empty weapon slot (the
  class's plain weapon) is GS 100 and nothing is weaker without gear. **Armor**
  reduces hit damage by `armor / (armor + attacker_gs ^ 1.2)`, attacker_gs = the
  attacking player's weapon item GS (Wing Enhancement during a Wing ability; 100 with
  no item) or the enemy's `[stats] gear_score` (Husk 120). Affix values scale
  linearly (× GS/100).
- **Equip slots** (`Equipment.SLOTS`): Weapon 1, Weapon 2, Head, Chest, Legs, Wing
  Enhancement (item slot "wings"). Armor fits any class; weapons need the class's
  weapon list, Wing Enhancements their `class` (`Equipment.check`). A weapon item
  sits in the loadout slot of its type: equipping one sets that slot's weapon type
  (`BuildService.apply_weapons`; a type already in the other slot goes there,
  `Equipment.weapon_target`), and when the K panel changes the types, weapon items
  follow them or return to the bag (`check_weapon_change` / `weapons_changed`,
  `Equipment.sync_weapons`).
- **Item icons** (`ui/item_icon.gd`, `ItemIcon`, drawn in code, rarity-tinted): bag and
  equipped cards, feed lines. Resources name theirs (`icon` in items.cfg,
  `ItemDatabase.ICONS`, checked by `validate()`; optional `icon_color`, a tier's colour,
  `ItemIcon.resource_color`); gear gets one from its slot, weapons
  crossed swords or a bow (`[weapon] ranged=true`: Longbow, Crossbow, Firebolts, Throwing
  Knives, Great Staff, Gauntlet). **Crafted gear** carries `Item.crafted` (set by
  `CraftingRules.roll_gear`): a gold "Crafted" and an anvil badge in the bag.
- **Resources** (`slot="resource"` in items.cfg, `max_stack`): stackable (`Item.count`;
  `Inventory.add_stack` fills stacks then new slots, `room_for`, `count_of`, `remove_count`);
  no rarity, no equip; loot tables can't name them. Raw tier 1: Rustvein Ore, Pine
  Log, Thistle Fiber (from Rustvein Deposit, Windbent Pine, Thistlebrush nodes); tier 2:
  Gloomsteel Ore, Frostbark Log, Silkreed Fiber (Gloomsteel Vein, Frostbark Fir, Silkreed
  Clump); tier 3: Cinderglass Ore, Embercedar Log, Ashbloom Fiber (Cinderglass Outcrop,
  Scorched Cedar, Ashbloom Patch). Refined: Rustvein/Gloomsteel/Cinderglass Ingot,
  Pine/Frostbark/Embercedar Plank, Thistle Linen/Silkreed Weave/Ashbloom Silk.
- **Equipping takes `[equip] time` (1 s)**: `_request_equip` → server checks →
  `PlayerState.start_equip` (`equip_left`, synced; refused mid-attack, mid-ability or
  mid-swap (`can_change_loadout`) or dead): walking only (no attack,
  block, dodge, swap, abilities; presses stay buffered), and no K panel changes
  meanwhile. `equip_left` counts down *after* the step's inputs, so on the step it
  ends nothing has started; `Player.equip_finished` (server) then makes the change
  (`LootSystem.finish_equip`). Dying cancels it ("Gear change interrupted").
- **Stats** (`Equipment.stats` → `Player.gear`, server; `bonus_max_health` reaches
  clients in snapshots): `Player.damage_multiplier` × weapon power of the weapon out
  (wing power for Wing abilities) × (1 + damage_pct); `World._crit_multiplier` rolls
  `crit_chance` when the tree doesn't crit; `World._after_armor` in `resolve_strike` /
  `_covered_hit` (not damage over time); `Player.block_stamina_multiplier` ×
  (1 − block_stamina_reduction); `_heal_player` × (1 + healing_pct); `_give_ember` ×
  (1 + ember_gain_pct); `Player.max_health()` = base + max_health (health is capped
  when it drops). **Stamina stats are sim state**: `LootSystem._apply_gear` →
  `PlayerState.set_gear_stamina(Stats.stamina_milli(), Stats.stamina_regen_pm())`
  (max_stamina (Ferocity) and stamina_regen_pct (Rage) affixes, in thousandths; a
  server event; stamina drops to a lower cap). Every stamina read goes through
  `PlayerState.max_stamina(params)` / `stamina_regen_per_tick(params)` /
  `stamina_fraction(params)` (regen, revive, class change, Rampage's threshold, the
  HUD bar, a join starts full), never `params.max_stamina` directly. Average gear score (inventory title):
  weighted by `[average] weights`, every empty slot = GS 100 (the base), so gear only raises it.
- `SUMMARY gear equips= unequips=` (LootSystem) and `SUMMARY gear_combat gear_crits=
  armored_hits= armor_stopped=` (World); the smoke test checks an equip (its Husks
  drop only armor there, so any class can wear it).
- **Perks** (session 96, `data/perks.cfg`, `PerkDefs`; design/progression.md "Perk
  ideas"): effects, not stats; at most one per item (`Item.perk`, an id; in `to_dict`
  only when set, so older dicts load and compare the same), rolled last in
  `LootRoller.roll_item` (so crafted gear too) with `[roll] <rarity>` chance (Common 0,
  Rare 0.5, Epic 0.75, Legendary 1) from the built perks of the item's slot by `weight`;
  no draw without a chance or a pool (hand-built test databases have no perks).
  `Equipment.stats` → `Stats.perks` (head, chest, legs, Wing Enhancement: on while worn)
  and `Stats.weapon_perks` (weapon type → perk); `Player.perk(id)` (server) = the
  definition if it works now: **a weapon perk only while its weapon is out and not
  during a Wing ability** (a projectile's at the hit, by the weapon out then).
  **Server only, none touches `PlayerState` beyond existing server events**: Kindling
  (wings: Ember per enemy kill to everyone with kill credit, `World._kill_perks`),
  Splinters (chest: on `HIT_BLOCKED` the attacker, enemy or hostile player, takes
  `amount` of the hit's unblocked damage like damage over time, `_splinters`; an enemy
  killed mid-swing stops swinging), Ashen Step (legs: an evade heals `amount` of max
  health through `_heal_player`, once per hit, `_ashen_step`), Hamstringer (weapon: a
  damaging melee heavy gives `status` for `duration`, `_hamstringer`; projectile heavies
  don't), Executioner (weapon: × (1 + amount) under `threshold` health, folded into
  `_execute_scale` by attacker id), Ember Ward (head: added to `start_rebirth`'s server
  discount; the HUD shows the lower threshold from the client's equipment copy),
  Forager's Eye (head: `_gather_time_multiplier`). **Twelve more**
  (2026-12-27): conditional ones show as an ordinary status (status_effects.cfg `status_<perk>`,
  `World._perk_status`, a server event), so the owner sees them on the HUD row: Changeover
  (weapon: damage after swapping to it), Stoked (weapon: a stack per hit on one target,
  `PerkClock.stoke`; another target restarts it only after `cooldown` s, so a sweep doesn't),
  Banked Fire (chest: falling below `threshold`), Slipstream (legs: an evade), Ashrunner (legs:
  kill credit, the one that is sim state: speed), Rising Heat (wings: a Wing ability). Others:
  Second Breath (chest: a guard younger than `duration` gives the hit's stamina back,
  `PlayerState.refund_stamina`), Steady Hands (legs: `guard_regen_pm`, set by
  `LootSystem._apply_gear`), Quickened (weapon: a crit → `cut_longest_cooldown`), Backdraft
  (wings: a Wing ability → `cut_ability_cooldowns`), Hearthlight (head: a Wing ability heals the
  party near), Far Sight (head: `_far_sight_scale`). Descriptions fill `{amount_pct}`,
  `{duration}`, `{cooldown}`, `{distance}`. A built perk must be in `PerkDefs.IMPLEMENTED` (`validate()`). Unknown
  perk ids do nothing and are cleared on load (`CharacterSave.drop_unknown_perks`, item
  kept, logged). UI: the perk's name in the perk colour (`[roll] color`) on bag and
  equipped cards, "Perk · Name: text" last in `Item.stat_lines` (tooltips, trade, the
  craft result window, coloured there). `SUMMARY
  perks <id>=... splinter_damage= ashen_healed= kindling_ember=` (World; no checks;
  the smoke test tunes every rarity's chance to 1 so the bots wear perks).
- **Seals, cinders and tempering** (2026-12-27, `data/augments.cfg`, `AugmentDefs`, `TemperRules`,
  held as `ItemDatabase.augments`; ordinary tradeable resources, generated in code, so items.cfg
  doesn't list them). A **seal** (`seal_<perk id>`, one per built perk) comes only from salvaging
  gear with that perk (1/2/3 by rarity); `[seals] per_craft` of them guarantee the perk on a craft. A
  **cinder** (`cinder_<affix id>`) is a rare find while gathering, skinning or fishing
  (`[finds] chance`, `skills` = which skill finds which, `CraftingSystem.on_gathered`);
  one guarantees that bonus stat. Either makes the piece at least `min_rarity` (Rare). The craft
  runs on a copy of the recipe with the extra inputs (`Recipe.copy`, `with_perk`, `with_affix`),
  so checks, room and cancels are the ordinary ones: `_request_craft(station, recipe, quantity,
  perk_id, affix_id)`. **Tempering** (a station with `tempers=true`: the Forge; `_request_temper(
  station, uid)`): a bag item's gear score +`step`, up to the best your crafting level could roll
  at its tier, for a share of its recipe's inputs × rarity; affixes scale with it; rarity, perk and
  maker stay. The server rechecks everything as the lock ends. Crafted gear keeps its maker's
  name (`Item.maker`, "Crafted by X"). `SUMMARY crafting ... sealed= cindered= tempered=
  cinders_found=` (no checks). UI: two pickers on each gear row, a Temper tab.

## Parties and allies

- **`World.are_allies(a, b)` is the one place that answers "same side?"** (peer ids; a
  player is its own ally, members of one party are allies, enemies (ids ≤ 0) never are).
  Use it for anything that targets friends or foes (heals, shields, buffs). It's
  authoritative on the server; a client only knows its own party. PvE-first: party
  members never damage each other.
- **No PvP in towns** (Evan, 2026-12-15; `data/towns.cfg [pvp]`, `TownSafety`, server
  rule): with `pvp_in_towns=false` two players who aren't allies can't harm each other
  while either stands in a town's safe area (horizontal radius round each `Towns` marker:
  its `metadata/safe_radius`, else `default_radius` 40 m; Ashvale Hold 40 (palisade r 34),
  Coldmarch Watch and Lanternford 30). `World.town_blocks_pvp(a, b)` (current server
  positions; never true for allies, enemies or oneself) is a separate check from
  `are_allies`, which stays "same party" (heals and buffs ignore towns). Refused:
  `resolve_strike` (melee, beams, projectiles fly on, Recall knives; like an ally, once
  per attack), `_give_status` debuffs (taunts included), `_force_player`, Splinters,
  Hold the Line pokes, the Rebirth burst, hostile/"both" zones (`ZoneSystem._targets_in`:
  traps aren't set off; `zone_effect` too) and the zone-capstone burst, homing
  candidates. Hits on and from enemies unchanged. `SUMMARY party ... town_pvp_refused=`
  (no check). Client: `TownHint` ("Ashvale Hold: no PvP" above the minimap while inside,
  `RecallSystem.safe_town_at`). The smoke test tunes `towns/pvp/pvp_in_towns=true` (its
  duel is beside the test map's Test Yard).
- `PartyRules` (pure, unit tested) holds parties and invites: only a leader (or a
  player not in a party) invites; one pending invite per target; pending invites count
  toward `max_size`; the party is created on the first accepted invite; invites expire
  and die if the inviter stops leading the party they were sent from; leader leaves →
  earliest-joined member leads; a party of 1 dissolves; disconnect = leave. Tuning in
  `data/party.cfg`.
- `PartySystem` is `World/Party` on both sides (created in `World._add_party_system`).
  Not part of the predicted sim: it never touches `PlayerState` or the input bits.
  **Client → server**, reliable: `_request_invite(target_id)`, `_request_answer(accept)`,
  `_request_leave()`, `_request_kick(target_id)`. The server checks the sender has a
  player, the target exists and (for invites) is within `invite_range` by server
  positions, then applies `PartyRules`. **Server → client**, reliable:
  `_receive_view(PartyRules.view_for(peer))` to every peer whose view changed (members,
  leader, pending invite and its time left, outgoing invites, max size), and
  `_receive_notice(text)` to a requester whose request failed. Clients draw the view:
  `PartyHud` frames (health from snapshots), the invite prompt, and party members'
  nameplates in `Player.PARTY_NAME_COLOR`.
- Keys: **T** invite the player nearest the crosshair (within `invite_range`), **Y** join,
  **N** decline, **L** leave, **Delete** kick the party member nearest the crosshair
  (leader). Q, E, R, X, K, Z, C and 1–9 are taken or reserved (abilities, weapon swap,
  the tree panel, Wing abilities, later).

## Running

Godot was installed with winget; there is no `godot` on PATH. `tools/find_godot.ps1`
locates it (override with the `GODOT` env var). PowerShell blocks scripts by default, so
run them with `-ExecutionPolicy Bypass`:
(In a Linux cloud container: download the Godot 4.7 Linux build and PowerShell 7
(`pwsh`), set `GODOT` to the Godot binary, run `$GODOT --headless --import` once, then
`pwsh -File tools/run_tests.ps1` and `pwsh -File tools/smoke_test.ps1` work as below.)

```
powershell -ExecutionPolicy Bypass -File tools\run_local_test.ps1          # server + you + a bot window
powershell -ExecutionPolicy Bypass -File tools\run_local_test.ps1 -NoBot   # server + 2 player windows
powershell -ExecutionPolicy Bypass -File tools\run_local_test.ps1 -Party   # the bot parties with you
powershell -ExecutionPolicy Bypass -File tools\run_local_test.ps1 -Tune 'loot/table_husk/drop_chance=1','recall/recall/cooldown=5'   # --tune values for the server and both windows (also host_playtest.ps1; tools/tune_args.ps1 checks them: no spaces or quotes inside one)
powershell -ExecutionPolicy Bypass -File tools\try_wings.ps1 -Class mage   # the glide and the Ashwing Matriarch on their trial map
powershell -ExecutionPolicy Bypass -File tools\run_server.ps1            # headless server only
powershell -ExecutionPolicy Bypass -File tools\try_combined.ps1 -Wings 3  # server + your window on their own database, level 3 wings for all
powershell -ExecutionPolicy Bypass -File tools\host_playtest.ps1         # server + your window for friends over Tailscale (HOSTING.md)
powershell -ExecutionPolicy Bypass -File tools\export_client.ps1         # build\export\NewerWorld.zip for friends (needs export templates)
powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1             # unit tests
powershell -ExecutionPolicy Bypass -File tools\roll_loot.ps1             # what a loot table drops over 50,000 kills
powershell -ExecutionPolicy Bypass -File tools\fps_tour.ps1 -Compare     # FPS at eight fixed spots on this PC, the old drawing against the new
powershell -ExecutionPolicy Bypass -File tools\pacing_report.ps1         # the level each quest leaves a player at, and quests they reach under level (run it after changing XP)
powershell -ExecutionPolicy Bypass -File tools\smoke_test.ps1            # 2 bots, 48 s, then ~10 s of restart: make an account and character and log in (a fresh database file), move, dodge, fight each other and Husks, block (the bots' duel), die, respawn, abilities, swap, respec, statuses (on a Husk), a bleed tick, Spear, knockback on players (the duel, Husks) and enemies (Husks, the training dummy), Ember gained and spent, Wing abilities, a Rebirth, projectiles thrown and one hitting, Husk loot dropped, picked up and equipped, characters saved (periodic, after changes, on leaving), snapshots under one packet; then a second server on the same database file: the first bot (account smoke_keeper, character Keeper) logs in again and must come back exactly as last saved (fingerprint), and is saved as that server shuts down; that bot also recalls to town (`--bot-recall`) without a correction and goes to Character select and back in (`--bot-reselect=2`)
powershell -ExecutionPolicy Bypass -File tools\smoke_test.ps1 -Class assassin   # same, as Assassins (or -Class juggernaut / ranger / mage / paladin)
powershell -ExecutionPolicy Bypass -File tools\smoke_test.ps1 -Party     # same bots in a party: 0 hits, debuffs, forced moves or projectile hits on each other, Husk fights (and Ember, Wings, a Rebirth, projectile hits) still happen
powershell -ExecutionPolicy Bypass -File tools\smoke_test.ps1 -Bots 6    # more bots (not with -Party): same checks for each, and snapshots must still fit one packet
```

Run `run_tests.ps1`, `smoke_test.ps1` and `smoke_test.ps1 -Party` before committing.

**On a Mac** (Godot 4.7 in /Applications, or `GODOT` set): `sh tools/run_local_mac.sh
[--no-bot] [--party] [--class=ID]` runs the server, your window and a bot on the Mac
(logs in `build/local/`; `--tune=...` repeatable, passed to all three); closing your window stops the rest. As a client of another
server: `Godot --path . -- --address=HOST:24565`. Unit tests: `Godot --path . --headless
res://tests/framework/run_tests.tscn`. Never run on a real Mac yet (session 62).

**Linux cloud sessions** (no PowerShell, no Godot installed): download
`Godot_v4.7.2-stable_linux.x86_64.zip` from the godotengine GitHub releases into the
scratchpad, run `--headless --import` once, then the same commands the scripts run:
`--headless res://tests/framework/run_tests.tscn` for tests, and for the smoke test a
headless server plus two `--bot` clients with the `--tune` list from `smoke_test.ps1`
(grep it out of the file so it stays in one place), then read the `SUMMARY` lines. For
frames, run a client with `xvfb-run -a <godot> --rendering-driver opengl3 -- --bot
--screenshot-dir=...` (an ALSA audio error there is harmless). Two bots quitting at
the same instant sometimes print `party_members=0` for one of them; that's quit
timing, not a party bug.
Alternatively, PowerShell 7 for Linux (`powershell-7.x-linux-x64.tar.gz` from the
PowerShell GitHub releases) runs the real `smoke_test.ps1`/`run_tests.ps1` with
`GODOT` set, after swapping the `find_godot.ps1` line for `$ProjectRoot`/`$Godot`
and `\` for `/` in the `build\smoke`, `build\tests`, `data\class_$Class.cfg` and
`data\weapon_$_.cfg` paths.
That also exercises the script's own argument quoting (a bare quote or space inside
one `--tune` breaks under `Start-Process`; Tuning now logs an error for it).
`-Bots 4`/`-Bots 6` pass on Linux (4 cores): the server waits up to 25 s past its
`--quit-after` for late clients to leave (`--quit-grace=S`, `Main._wait_for_players_to_leave`);
a duel starts when its partner is in view (clocks differ by seconds) and the guard
stays up until the partner has hit it; errand walks sidestep colliders (`BotUnstick`).
Both smoke scripts take `-Port N` (default 24599) so parallel runs (e.g. two worktrees)
don't collide. Within one checkout, run them one after the other: they share the
`build\smoke` log folder.

Game flags (after `--`): `--server`, `--port=N`, `--connect`, `--address=host[:port]`,
`--fake-version=X` (claim code version X: tests the version check),
`--data-dir=PATH` (a folder of `*.cfg` files that win over `res://data/` file by
file, any run; relative = to the launch folder on Linux/Mac; see "Export and hosting"),
`--db=PATH` (server: the database, default `user://newer_world.db`; `:memory:` = fresh,
gone at exit), `--class=ID` (client: the class the create-character screen offers first;
a `--bot`'s class when it makes its character; default `fighter`, unknown = default),
`--account=NAME` / `--character=NAME` (`--bot`: who it logs in as; see "Accounts"),
`--menu-preview=login|new-account|account-created|characters|create|rename` (show that start screen with sample data and
never connect; with `--screenshot-dir` the start screens save as `menu_<N>.png`),
`--bot` (auto-connect; repeats every 8 s: take turns attacking and blocking (the nearest
Husk within 15 m, else the nearest player in view (its turn order uses its duel
partner, `BotPairs`: every playing peer id sorted, 1st with 2nd, 3rd with 4th, from
`AccountService.names`; else the last other player it saw, `_bot_other_peer`); the heavy starts once within 2.2 m or 0.7 s
into the turn, `World._bot_attack_turn`; after the duel, against a Husk the guard stays
down until a Husk's hit has knocked it back and a bleed has ticked on it, `_bot_invites_husk_hit`), then both use abilities (guard up between; a
knockback ability first), then circle with weapon swap/jump/air dodge/ground dodge, a free
respec (odd cycles also learn new abilities like Rising Cut, or the capstones when there's
nothing new, as for the War Hammer; even cycles learn the built
capstones that fit, i.e. the Spear's Hold the Line and Finishing Thrust,
`BuildService._bot_learn_capstones`) and the next cycle's weapons
(the default loadout in the first cycle; then a different focus weapon each cycle:
Spear, Dual Axes, Broadsword; `BuildService.bot_weapons_for_cycle`); see
`World._bot_input`; it aims like a player, with the crosshair line (shoulder offset) through its target, so attack facing points at it. On joining it slots its status abilities first, self-buffs before
`applies_status` ones, keeping one slot for a projectile ability
(`BuildService.bot_slot_status_abilities`: Broadsword Shield Wall + Opening Strike, Dual
Axes Bloodlust + Rampage, Spear Vault (in Skewer's place) + Perforate); with Vault
slotted, the ability phase's second press is a jump and Vault pressed while falling
(held in the buffer, it fires on landing: `World._bot_vault_input`, once a run;
`SUMMARY client=N vaults pressed_in_air= started=`, no check); it uses a self-buff (the first
ready one) as soon as its target is
within 2 m on its own turn or in the ability phase, then a hitting ability; the ability
phase's first press prefers a knockback ability, then a self-buff, then a status ability.
Wings (`World._bot_wing_input`, by role, `_bot_wing_role`, so any class works): a damage
buff (Wingbeat Surge) as its attack turn starts, a burst around it (Gale Burst,
Challenger's Roar) 1–2 s into that turn (after its heavy), a guard (Ember Mantle, Unbowed;
or a heal, Pyre Heart, when below 80% health) as its block turn starts, a dive (Diving
Strike, Meteor Drop) when the target is 3–7 m away; while a Rebirth is ready it only
spends Ember above the 50 threshold. At 7.6 s it also respecs its Wing tree: default
slots on even cycles, the other actives in Z on odd ones, plus the built Wing capstones
that fit (first in file order on even cycles, last on odd: Tempest Wings / Anchor,
Mantle of Renewal / Crushing Wingbeat), `BuildService.bot_respec_wings`.
Projectiles: it slots projectile abilities right after status ones (every class weapon)
and throws a ready one whenever its target is 3 m to 75% of the projectile's reach away
before the circling phase; see `World._bot_projectile_button`.
The bot's schedule runs on `World.bot_time()`: seconds since its player appeared, not
since launch (loading takes 2-15 s, and that time used to swallow the first fights).
No guard hit in the duel (Husks got there first): the pair retries at the start of each cycle
from 16 s (`BOT_GUARD_RETRY_*`); a missing ground or air dodge is retried from 12 s.
With `--bot-party` each bot, once in the party, first swings two heavies at its ally
(`World._bot_ally_swing`), so the ally check is reached every run. A bot also walks to its first loot drop
(`LootSystem.bot_fetch_move`) and puts its first gear on right away.
Scheduled so the smoke checks never hang on luck: **the duel** (from 3 s after joining,
instead of the first ability phase and circling: the bots have just joined at full
health and the Husks are still on their way; not with `--bot-party`; `World.BOT_DUEL_*`):
the bots target each other, nothing else pressed; the lower peer id heavies (once in
reach) and taps lights into the other's raised guard (a guard break and a knocked-back
player every run), then from 5.8 s the other lowers its guard and is killed twice (a
Rebirth, its first death, then a respawn: `_bot_execute_input`); over after two kills /
the respawn, at 10 s at the latest; **the first
gather** right after joining, the nearest node however far
(`GatheringSystem.bot_first_move`); **Forge trips** from cycle 1's circling (14 s), the
higher peer id's a cycle later (`CraftingSystem.bot_first_trip_cycle`), so both never
miss the same fight, nor the first Husk fights; after its first craft **it pushes the training dummy** 7 m from the Forge
(a pushing heavy, else a knockback ability, else it swaps; `World._bot_dummy_input`)),
`--bot-recall` (with `--bot`: right after joining, before anything else, it stands
still and recalls to town once; `RecallSystem.bot_step`; the smoke test's restart
phase), `--bot-interact` (with `--bot`: uses a quest interactable its quests want once
it's within range, standing still; see "Quest interactables"), `--bot-reselect[=S]` (with `--bot`: S s (default 4) after joining it goes to
Character select and plays the same character again; the smoke test's restart phase),
`--bot-party` (with `--bot`: the lower peer id invites the nearest player, and the bot
accepts any invite; it doesn't attack or use abilities (Wings included) until it's in a party, then
still swings at its ally when no Husk is near, which the server ignores; see
`PartySystem._bot_step`), `--verbose` (log positions every 2 s, server logs hits and
refused build changes), `--hitboxes` (start with hitboxes shown; F3 toggles),
`--mastery-panel` (open the K panel at start, for screenshot checks; `--mastery-panel=wings`
opens it on the Wings tab), `--inventory-panel` (open the I panel at start, same use), `--settings-panel` (the O panel; `=sound` or `=keys` on that tab), `--audio` (client: sound without a screen, and lists what was heard at the end; with `--verbose` each sound as it plays), `--audio-record=PATH` (client: everything heard, saved as a .wav at the end),
`--ui-scale=F` (client: this UI scale for the run, not saved; e.g. 1.5 with Godot's
`--resolution 1280x720` before `--` to check panels fit), `--tradeskills-panel` (the P panel), `--quest-log-panel` (the J panel), `--journal-panel` (the H panel), `--map-panel` (the full map, M; `--map-zoom=N` opens it at that zoom), `--trade-panel` (the trade panel once with sample offers from your own bag; nothing is sent), `--crafting-panel` (the nearest station's panel),
`--bot-aim-pitch=DEG` (the bot's aim pitch, up = positive; default 0),
`--perf-log` (print every frame slower than 50 ms with the time since launch, plus a
`SUMMARY perf` line with the worst frame and worst physics step, and `PerfStats` over
the frames (wall time: Godot clamps `delta` at 133 ms) from `--perf-warmup=S` (default 3) s after the World appears: `frames=
avg_ms= avg_fps= worst_counted_ms= over_16_7ms=`; a client adds `preset= sdfgi=
renderer= resolution= vsync=`; printed at `--quit-after` or on closing the window;
for chasing lag and comparing settings),
`--sdfgi=on|off` (client: SDFGI for this run, over the O panel's saved choice; only on
High and Forward+; not saved),
`--screenshot-dir=PATH` (save the game window every 0.25 s as `frame_<N>.png`, for
checking visuals; a relative path avoids trouble with the space in the project path; a
bot's camera then turns to where it aims, and with `--verbose` it prints
`[client] throws <kind> (frame N)` to find its throws),
`--quit-after=SECONDS` (prints `SUMMARY` lines, used by the smoke test; a server with
`--quit-grace=S` first waits up to S s for connected players to leave; with
`--quit-from-join` a client counts it from when its player appears, so a slow start
doesn't shorten a bot's run),
`--tune=file/section/key=value` (repeatable; overrides a `data/` value for that run;
give the server and every client the same overrides; only keys that exist in the file
can be overridden, strings need no quotes). The smoke test uses `--tune` for low health
and a fast respawn so deaths happen within the run, and to switch on effects that are off
in the real data (Husk swings bleed, Broadsword, War Hammer and Dual Talons heavies push) so its
status and force checks don't depend on bot luck, a 1 s Rebirth (`ember/rebirth/duration`)
so a reborn bot is back in the fight quickly, 400-health Husks (they die, for loot
and gear, but most heavies land on a live one), every class's heavy pushing (0 m knockback keys in the
real data; Mage and Paladin heavies too), the Paladin's Shortstaffs heavy applying
Exposed (an empty `applies_status` in the real data), a 1.5 s Shield Wall (a long one kept Husks off the bots), 2 s Javelin Cast / Boomerang Axe /
Shockwave cooldowns for more throws, Earthshaker on every heavy (`aftershocks=` on the
`SUMMARY juggernaut` line, no check), Skewer applying Taunted instead of Root so Husks get taunted
(counted, not checked), and a 6 m Hold the Line reach so pokes (`line_pokes=` on the
`SUMMARY abilities` line, no check) happen in most runs.

To check visuals without a person, use `tools\screenshot_run.ps1 -Dir <relative dir>
[-Seconds N] [-Port N] [-Class ID] [-Resolution WxH] [-ClientArgs ...] [-Tune ...]` and
read the saved frames. **Never let a launch take the developer's focus** (they work in
other apps meanwhile): the script runs the server headless with its log in a file (no
console window) and the windowed `--bot` client with a temporary `override.cfg`
(`display/window/size/no_focus=true`, gitignored, deleted once the client is up), so
it still renders but can't be focused. Don't start windowed or console processes any
other way. **Agents' shells have no console**, so any console program they start
(`powershell -File ...`, Godot's `_console.exe`) opens a new, focused console window
(it minimized the developer's fullscreen game). So: run the tool scripts **in-process**
from the PowerShell tool (`Set-ExecutionPolicy -Scope Process Bypass -Force;
& .\tools\smoke_test.ps1 -Port N`), never `powershell -File`/`Start-Job`; the scripts
start every console Godot with `Start-Process -WindowStyle Hidden` (a hidden console
can't take focus). `run_local_test.ps1` and `run_server.ps1` are the developer's and
still open visible windows on purpose. (Verified 2026-10-13: tests, a screenshot run and
a smoke run in-process opened no visible console and never took focus.) Never screenshot the desktop: it captures the developer's screen.

Every script that dot-sources `tools\find_godot.ps1` (run, smoke, tests, screenshots,
roll_loot) first runs `--headless --import` (~3 s), which registers new `class_name`
scripts after a pull, merge or fresh worktree; without it scripts that use them fail to
parse ("Could not find type ..."). Run it by hand only when launching Godot another way.
`--check-only --script` gives false "Tuning not found" errors because it skips autoloads;
use the smoke test instead.

## Export and hosting

- `export_presets.cfg` has a "Windows Desktop" preset (one exe with the pack embedded,
  `include_filter="data/*, code_version.txt"`: `data/*.cfg` aren't Godot resources;
  tests/tools/design excluded; `export_filter="all_resources"` takes the imported
  `assets/` FBX files, so the model and clips ship). `assets/` is outside the
  CodeVersion hash (like data/): a changed model or clip doesn't refuse friends'
  builds, which is fine while it's drawing only. `tools\export_client.ps1` writes `code_version.txt`
  (see "Code version check"), exports to `build\export\` and zips it; it
  needs Godot's export templates (installed from the editor). The zip holds the exe
  and the godot-sqlite DLL exported beside it (session 55: the exe ran as a headless
  server).
- Playtests with friends: `HOSTING.md` (Tailscale node sharing, firewall rule,
  `tools\host_playtest.ps1`: a visible server console + the developer's window, prints
  the Tailscale address; `-NoClassChange`). The developer's script: never run it from
  an agent.
- **Dedicated server**: the "Dedicated Server" preset (`platform="Linux"`,
  x86_64, `dedicated_server=true`, `export_filter="customized"` with
  `customized_files={"res://": "strip"}`: every resource's visuals stripped (textures,
  meshes as placeholders); same include/exclude filters as the Windows preset, pack
  embedded). `tools\export_server.ps1` (Windows, cross-exports; `tar.exe`) and
  `tools/export_server.sh` (Linux/Mac, `GODOT` set) write `code_version.txt` like
  `export_client.ps1`, export to `build/export_server/NewerWorldServer.x86_64` with
  `libgdsqlite.linux.template_release.x86_64.so` beside it (Godot copies the
  GDExtension's library; the scripts check it) and a copy of `data/*.cfg` in
  `build/export_server/data/`, and pack all three into
  `NewerWorldServer.tar.gz` (~33 MB). `main.gd` treats the `dedicated_server`
  feature tag like `--server`, and the export starts headless by itself (`--headless`
  harmless). Run: `./NewerWorldServer.x86_64 --headless -- --port=24565`; the default
  database is `~/.local/share/godot/app_userdata/Newer World/newer_world.db`.
  **Tuning beside the binary** (session 89): an exported build run as a server
  (`OS.has_feature("template")` and `--server`/`dedicated_server`) reads
  `<executable folder>/data/*.cfg` first; a file missing there, or failing to load
  (logged), comes from the pack (`Tuning.data_paths`: per file, outside wins).
  `--data-dir=PATH` names such a folder for any run (a source run, a test).
  Logged: `[tuning] data from <path> (N files), packed for M` (or `no data files in
  <path>: all N packed`). Clients never look beside their executable (the server's
  tuning replaces theirs on connect; a stray folder shouldn't change their menus),
  and CodeVersion skips data/, so tuning edits on the VM refuse nobody: edit, restart
  the server, clients get it as they connect. `--tune` still applies on top.
  Playtests on the VM stay on Tailscale (developer, 2026-12-13). HOSTING.md
  "Rented server".
  Verified on Linux (official 4.7.2 templates): the export ran Ashvale and
  the test map with a `--bot` from the editor (same code version accepted, login,
  gathering, a craft, 0 corrections). The release template prints "Attempt to
  disconnect a nonexistent connection ... tree_exited" once per RPC node at quit,
  after the SUMMARY lines: engine shutdown noise, harmless.
