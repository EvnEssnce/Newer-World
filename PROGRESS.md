# Progress and plan

The one planning document: what we're building, where it stands, **the build order**,
and what's outstanding. `CLAUDE.md` describes the architecture; `design/classes.md`
holds the class design and per-class implementation notes; `HOSTING.md` is how to
host a playtest with friends. Read this file and `CLAUDE.md` at the start of every
session.

**At the end of every session:** add a one-line entry to the session log (what was
done, tests/smoke results, what needs a playtest), update the build order, and update
the outstanding lists. Keep it short; details belong in commits and `CLAUDE.md`.

---

## 1. The brief

**Newer World** (working title) is a small online action RPG with combat, gathering,
crafting, loot and movement modeled on New World: Aeternum, with low-poly graphics. The
target is 10–50 players per server instance with persistent characters. It is
deliberately not a true MMO: no territory wars, no server-wide trading post economy, no
housing, no large-scale open-world events. PvE is the main focus; PvP is minor.

### Decisions that stand

- **Engine:** Godot 4.7, GDScript. Client and headless dedicated server from one project.
- **Networking:** server-authoritative. The server decides hits, loot, inventory and
  crafting; clients predict only their own movement.
- **Persistence:** SQLite in development behind one persistence module, Postgres before
  launch. Nothing else touches the database.
- **Art:** CC0 placeholder packs (Kenney, Quaternius) and Mixamo animations. Paid art
  waits until the game is fun with ugly art.
- **IP:** mechanics can be borrowed; names, art, UI layouts and item names are original.
- **Budget:** the developer's Claude Pro subscription. No paid services until an
  always-on server is needed (§7).
- **Classes** (fixed per character, no shared weapons) own their weapons and **Wing**
  abilities, fuelled by **Ember**; Mages spend Ember instead of mana. **Rebirth** is
  automatic (5 s, back at 30% health, 50 Ember, 5 min cooldown). Respecs are free.
- **No attributes** (STR/DEX/...): builds come from mastery trees and gear; gear stats
  change combat numbers directly. Phoenix-themed attributes may come later.
- **Gear score follows New World's curves**: main stats ×1.0112 per 5 GS (slower above
  500), armor mitigation = armor / (armor + attacker GS^1.2). Equip slots: Weapon 1,
  Weapon 2, Head, Chest, Legs, Wing Enhancement; weapons and Wing Enhancements are
  class-locked.
- **Tests** use a small in-repo runner (`tests/framework/`), not GUT.

### Systems in scope

| System | What it means | Status |
|---|---|---|
| Combat | Light/heavy, block, dodge with i-frames, stamina, hitboxes, animation canceling | Built |
| Weapons | Two equipped, swap key, abilities on cooldowns, mastery trees | Built (15 weapons) |
| Classes & Wings | Class-locked weapons, Wing abilities, Ember, Rebirth | All six classes built (stealth is visual only) |
| Loot | Loot tables, rarity tiers, rolled stats, gear score ranges | Built |
| Inventory | Equipment slots, item weight, durability | Slots and resource stacks built; durability skipped, weight later (session 45) |
| Networking | Prediction, snapshots, lag compensation, server tuning on connect | Built; not yet tested over the internet |
| Gathering | Ore, wood, fiber, hide nodes; tool requirements; respawn timers | Built (Milestone 3): ore, wood and fiber nodes with charges and respawn timers; no tool items; hide waits for animals |
| Crafting | Tradeskill XP curves, refining chains, recipes, stations | Built (Milestone 3): 8 tradeskills, one refining step per resource, the Forge, 21 gear recipes |
| Persistence | Accounts, character saves | Built: database module (session 49), accounts and character select (50), saving (51) |
| Progression | Character level, weapon mastery levels (1 point per level, cap 20) | On main (sessions 54, 57, 58, 60): levels (character cap 30) and saving, XP from kills and gathering, mastery XP per weapon, an XP bar, tree points from levels; needs a hand playtest |
| Zone | Mob camps, node spawns, a town with crafting stations | Ashvale blockout (session 64): 400 × 400 m, town, 8 enemy groups, 22 nodes, 4 spawn points; art packs later. Test map kept for the smoke test |

---

## 2. Where we are

| Milestone (original build order) | Status |
|---|---|
| 1. Networked combat slice | **Done** (session 9) |
| 2. Loot loop | **Done** (sessions 10–41; playtested) |
| 3. Gathering and crafting | **Done** (sessions 45–48: built, playtested, two rounds of feedback; on main since session 52) |
| 4. Second weapon and weapon swap | **Done**, and far past it: six classes, 15 weapons, Wings, statuses, forced movement, projectiles, zones, parties, enemy threat (sessions 11–37) |
| 5. Persistence | **Done** (session 49: the database module; 50: accounts and character select; 51: saving; hand checked and on main since session 52) |
| 6. One zone, then playtest with real people | Playtests with friends done (item 1); Ashvale blockout approved; procedural trees and rocks (71), houses (73), palisade (74), props (75), water and the minimap (76); the rest is items 5.2 (art) and 6 |

All six classes are built and have had a hand playtest; four rounds of playtest feedback
(sessions 26, 41, 41, 42) are built and approved. Gathering, tradeskills, refining and
crafted gear (Milestone 3), accounts with saved characters (Milestone 5) and
progression (levels, mastery, points from levels; hand playtested in session 67) are on main.
846 unit tests on main; the smoke tests pass for every class with 0 prediction corrections.
Session 62 added three camp enemy kinds, gear score scaling and class-leaning drops
(894 tests; playtested on a Mac and on main since session 63).

---

## 3. Build order

Rule from the brief: **don't start an item until the one before it works** (built,
tested and playtested). Each sub-item is roughly one session with one testable goal.
(Session log entries before session 44 use the old step letters A–G.)

**PR 29 ability reach (Dec 29).** Applied Claude's remaining wrist correction for Opening Strike, Frenzy and Crashing Leap. The hit-window regression checks both bodies at rest and running. It measures tip reach and, for Frenzy, the sweep of the shaft across four chops. Combat timing is unchanged.

**PR 29 swing revision (Dec 29).** Adapted Claude's reach patch on top of `8628ffd`. The attacking wrist now turns faster during strikes with a separate ceiling for Whirlwind Edge. The spear light extends through the hit along the player's heading. The right hatchet guards forward, and defensive casts carry the sword outside the shield. No changes to simulation timing or damage.

**PR 29 revision (Dec 29).** Claude's login patch restores worn weapons on the first local spawn for Fighters and Rangers. The world preloads all 12 Fighter scenes. Fighter wrist corrections now limit rotation, spear rolls carry across the chest, and interrupted thrusts blend grip and arms together. The spear light uses its hit window. Interrupted Diving Strike keeps cosmetic height and pitch continuous. Remote weapon tiers are still out of scope.

**Fighter Weapons v1.4 (Dec 27).** PR 27 merged at `587d296`. On `astra/fighter-weapons-v1.4`, both Fighters use the approved sword and shield, spear and dual hatchets in iron, gloomsteel and cinderglass. The private inventory drives local tiers. Other clients see iron for the public family. The pose pass runs after CharacterMotion and before hand attachment. Javelin and the returning axe have dedicated visuals. Combat timing, hitboxes and replication are unchanged.

**Motion v5.5 (Dec 26).** Synced with PR 22 on main at `2cec24d`. Evan approved the studio motion for both Fighters and the male Ranger. Astra integrated it on `astra/motion-v5.5` above the two open PR 21 commits. Keep the female Ranger on v1.9. Claude requested transition fixes and a lighter male Fighter. The revision blends cancelled shots, projectile interruptions and both running and standing swaps. It is ready for re-review and �4 live checks.

**Character art alongside quests (Dec 23).** Evan approved the Ranger v1.9 studio look for both bodies. Astra integrated it on `astra/ranger-v1.9` for Claude's review. PR 21 now includes pose blending, roll equipment and separate distance meshes. Check the live client before using this motion pass as the reference for other classes. See §4.

### Current focus (Evan, Dec 16): story, quests, their systems and NPCs

**Story and dialogue in the game (2026-12-22, `claude/project-thread-irsobh`).** Built: the story document's Act 1 and 2 dialogue, a new dialogue window, NPC classes and weapons, and the three-quest bridge chapter between Acts 2 and 3. Next: Act 3 from Drowsmere. Needs its §4 hand check.

**Act 3 wing abilities, first version (`claude/project-thread-efuf1u`, 2026-12-22).** Level 3
wings, the glide and a boss that only Wing abilities beat are built and playable on a trial map.
Left: put the Matriarch in Emberwaste with quest 3.5 (loot table, balance for a geared group),
quests 3.3 to 3.5 (`WingLightSystem.lit`, `unlocks_wing_tier=3` on 3.4), Astra's art (§4).

**Quest guidance follow-up (Astra, `astra/quest-guidance` from `634e6b3`).** Q3–Q4 intermediate NPC markers and wrapped tracker rows built. PR #6 review raised the limit to 16 wrapped rows and retained the title with a count when only one row remains below it. Awaiting the §4 hand check.

**Female Fighter hair v4.3.** Evan approved the comparison. Both female models and the fitted removable crest are integrated (PR #7). Claude reviewed it and Evan approved the look on 2026-12-21. The §4 in-game check is pending.

**Evan, 2026-12-16, 5:12 PM:** "Can you also have the next few runs focus on storyline,
quests, those systems, and some NPCs?" **Dev runs: take this list first**, before the
Dec 13 list below, while the hand checks in §4 wait (stacking on the newest unmerged
branch, as below). Mixamo clips, Blender work and G1w/G1h still wait for his PC. Anything
only Evan can choose (names, rewards, dialogue tone, pacing): build a sensible default in
`data/` and list it under §4's "Decisions needed from Evan" for that session.

Background: `design/story.md` (firehawks, feathercores, Ashbane, the five acts and their
characters) and `design/quests.md` (the main story as 6 chains of 5 quests, side,
tradeskill and zone final quests; each quest ends with the systems it needs). Story pacing
Evan set on 2026-12-16 (passed on from another conversation, not yet in the design docs):
**5 acts of about 1, 2, 3, 4 and 5 hours**, act 1 short, filler quests growing in the later
acts, a twist in the middle of act 5. **Open point:** lining the 30 main quests (6 chains)
up with the 5 acts; propose it in `design/quests.md` and ask in §4.

Rough order (one item a run or a few in parallel worktrees; names are defaults):
- **Built (session 105, `claude/scheduled-2026-12-17-0009`, needs its hand check).** **Q1 Story pacing:** write the 5-act pacing into `design/story.md`, map the 30 main
  quests onto it (which act the finale chain joins, where the act 5 twist falls, how much
  filler each act needs to reach its hours) in `design/quests.md`; list the choices in §4.
- **Built (session 105, `claude/scheduled-2026-12-17-0009`, needs its hand check).** **Q2 Quest system core (server-authoritative):** quest definitions in `data/quests.cfg`
  (steps, objectives, rewards, prerequisites), a pure `QuestRules` (accept, objective
  progress, complete, rewards; unit tested), per-character quest state saved through
  `Persistence` (a new migration) and `CharacterSave`; the server alone advances
  objectives from what it already sees (kills, gathers, crafts, reaching a place,
  interacting); owner-only RPCs like loot/XP; `SUMMARY quests`.
- **Built (session 105, `claude/scheduled-2026-12-17-0009`, needs its hand check); Act 1 cast placed, quest offers/turn-ins wired.** **Q3 NPCs and dialogue:** NPCs placed as `Marker3D`s (a new `Npcs` group: name, role,
  facing), drawn with `CharacterModel` (firehawk NPCs have wings once G1w exists), F to
  talk (nearest the crosshair, like gathering), a dialogue panel (`modal_ui`) with quest
  offers and turn-ins; dialogue lines in data. A quest-giver mark over an NPC with
  something to give or turn in, and on the minimap/full map.
- **Built (session 105, `claude/scheduled-2026-12-17-0009`, needs its hand check).** **Q4 Quest log and tracker:** a quest log panel (a free key, rebindable; not 1-9) and
  a small on-screen tracker of the current objectives; feed lines on progress.
- **Built (session 106, `claude/scheduled-2026-12-17-0609`, needs its hand check); NPCs who move or escort, Old Cinderhide and "finish the fight while your core cools" not built.** **Q5 Act 1's chain playable:** the five Act 1 quests from `design/quests.md` (Maera
  Dawnplume, Tovin Coalhand, Sergeant Corra Flintwing, Archivist Oren Quillsong) in
  Ashvale, with the new objective kinds they name (an interact step with a busy lock, an
  objective reading the Ember level, a carried quest item handed in), ending where "The
  Ash on the Ridge" would start. Old Cinderhide (the boss) can wait for boss phases.
- **Side and tradeskill quests built (session 109, `claude/scheduled-2026-12-20-1210`, needs its hand check): "Iron Under Ice" and "Bark That Won't Burn" (quests gated by tradeskill level, tradeskill XP rewards `skill_xp`, a class-weapon reward), "The Sundial's Long Shadow" (defend events with waves, items lost on death/Recall, quest-only recipes, item sources at interactables), "Follow the Red Stag" (the Emberhart with a flee state, Skinning bodies, the Skinning and Tanning tradeskills, Cured Leather, Strapped Padded recipes taught by the quest). Still next: escorts and world changes (wait on Evan's answers in §4), then Act 3 (Drowsmere and Emberwaste need the map to grow).**
- **Act 2 built (session 108, `claude/scheduled-2026-12-20-0610`, needs its hand check): quests 2.1-2.4 and The Thaw (2.5 merged with Coldmarch's zone final, opens tier 3 loot), Act 2 NPCs (Sela, Hollis, Oren north, Tamsin, Wyn), the minimap sense arcs, reach-holding-an-item, boss shields tied to living adds, the Rime Warden, carried statuses (Heavy Cold). Not built: escorts/NPCs who walk with you, dusk timing, world changes (the relit fire, the running ford), Sunfall's side quests ("The Sundial's Long Shadow"), "Iron Under Ice". Still next: those, then Act 3.**
- **Partly built (session 107, `claude/scheduled-2026-12-17-1210`, needs its hand check): Ashvale side quests "The Lantern for Bram" and "First Iron", boss phases + Old Cinderhide + "The Ash on the Ridge" (Ashvale's zone final quest), loot tiers opened by quests (`unlocks_loot_tier`, crafting-level placeholder off by default). Still next: "Follow the Red Stag" (needs a new animal kind and Skinning), Act 2 and "The Thaw".** **Q6 After that:** Ashvale's side quests, then Act 2 (Coldmarch Watch, Lanternford) and
  the zone final quest that replaces the loot tier unlock placeholder (`LootRules`, §3 T3).

### Next focus (Evan, Dec 13): a larger world and more progression

**Evan, 2026-12-13:** "focus on developing a larger map, new zones, resource node tiers,
and designing more progression items." **Scheduled runs: build this list while the hand
checks in §4 wait.** These items may stack on the newest unmerged branch between
playtests (Evan, 2026-12-12: working on more than one item at a time between tests is
fine), so the §3 rule above doesn't hold them back. Take them roughly in order; the two
tracks (world: F6-F9, progression: F2-F5) don't depend on each other and can go to
parallel agents. Anything only Evan can choose (names he may dislike, sizes, level caps,
art direction): build a sensible default, keep it in `data/`, and list it under §4
"Decisions needed from Evan (session N)". Don't stop the run for it. Every item keeps the
usual rules: original names, tuning in `data/*.cfg` with comments, unit tests for the
rules, both smoke tests before committing, and a hand-check entry in §4. The hand-check
lists, feedback lists and rules elsewhere in this file still stand; playtest feedback
Evan writes up goes before this list.

Watch-outs: "zone" in the code already means an area ability (`World/Zones`,
`ZoneSystem`, `data/zones.cfg`), so call map areas **regions** in code and data
(`Regions`, `RegionRules`, `data/regions.cfg`) and "zones" only in player-facing text if
at all. Maps are code (a map change changes `CodeVersion`). Collision must stay identical
on every machine (heights in 1/64 m, hex prism and box colliders, rounded corners: see
CLAUDE.md "Maps"). The smoke test runs the test map, so check Ashvale-size changes with
bot runs on the real map (load time, `SUMMARY nav`, `SUMMARY perf`, corrections).

**Evan's answers on the tier plan (2026-12-14): build these first.** His answers to the
session 90 and 91 questions are in §4 under each question. These items change what
sessions 90 and 91 built (on the newest branch, not main yet); keep their tests and hand
checks, and update `design/progression.md`, `design/enemies.md` and CLAUDE.md's values.
- **Built (session 92, needs its hand check).** **T1. Gear score bands by hundreds.** Evan: "can we make it a bit more clear based on
  the numbers? So 120-199, 200-299, 300-399? Crafted gear should follow the same bands."
  Tier 1/2/3 enemy bands become **120-199 / 200-299 / 300-399** (`data/regions.cfg`
  `gs_min`/`gs_max`, `default_gear_score` inside them; `loot.cfg [tiers]
  min_enemy_gear_score` = [0, 200, 300]). Coldmarch camps move into 200-299 (Frostgate's
  195 to 200 or more; keep the rise to the north, `ashvale.tscn` markers and the table in
  `design/enemies.md`); Emberwaste's default fits 300-399. Crafted gear uses the same
  bands (`tradeskills.cfg [crafting] tier_gear_score_min` = [120, 200, 300],
  `tier_gear_score_max` = [199, 299, 399]), the crafter's level still moving the roll up
  its tier's band, so a level 100 tier 1 craft reaches about 190-199. A drop's or craft's
  gear score never leaves its tier's band (clamp it: a 20% lower-tier drop from a GS 250
  enemy is a tier 1 item at 199 at most). Check `loot.cfg [drops] max_gear_score` and the
  relative enemy loot bands still fit. Unit tests on the bands and the clamp.
- **Built (session 92, needs its hand check).** **T2. Tier 2 and 3 nodes gather like tier 1.** Evan: "Let's make the gather speed the
  same for these, and only have them locked behind level." `data/gathering.cfg`: tier 2/3
  ore and wood nodes 3.0 s, fiber 1.5 s, and the same respawn as tier 1 (ore/wood 60 s,
  fiber 45 s), since only the level should differ. Yields, charges and node XP (×2 / ×3.5)
  stay. (If keeping the slower respawns seems closer to what he meant, build the same
  respawn and list it for him.)
- **Built (session 92, needs its hand check).** **T3. Loot tier capped by what the player can get.** Evan: "The tier of loot that an
  enemy drops should be dependent both on their gear score, but also if the player is
  able to craft that type of gear. For example, a tier 1 enemy should never drop tier 2
  loot, but a tier 2 enemy should not drop tier 2 loot if the user is not able to acquire
  tier 2 loot (eventually we will benchmark this by a certain mission progress / final
  quest from a certain zone)." Each player's roll (loot is personal, `roll_kill`) takes
  the enemy's tier capped at that player's highest unlocked tier; a capped drop is the
  highest unlocked tier's family, gear score clamped to that tier's band (T1). Placeholder
  unlock until missions exist (default; list it under "Decisions needed"): tier N is
  unlocked for a drop kind once the player's crafting skill for it reaches tier N's start
  level (40 / 75): Weaponforging for weapon items, Armorcraft for armor, the higher of the
  two for Wing Enhancements. Keep the unlock rule in one pure place (e.g.
  `LootRules.unlocked_tier`) so a quest gate can replace it later. Unit tested (a tier 1
  enemy never drops tier 2; a tier 2 enemy drops tier 1 for a player without the unlock).
  `tools\roll_loot.ps1` takes the unlocked tier.
- **Built (session 92, needs its hand check).** **T4. Coldmarch palette toward blue and silver.** Evan: "lets make the color pallet more
  blue / silver to match the name." `data/regions.cfg [region_coldmarch]` ground, tree
  and rock tints shift from grey-green to frosty blue-grey and silver (keep the pines);
  check it with an orthographic picture and a ground-level screenshot.
- **Built (session 92, needs its hand check).** **T5. The Gloamwarden (fifth enemy kind).** Evan: "I like this idea." Build it as
  `design/enemies.md` proposes: `data/enemy_warden.cfg`, a look, enemies placing zones
  (its campmate buff ring and the frost Slow pulse), a camp or two in Coldmarch at tier 2
  gear scores. Unit tests for the new rules; the smoke test checks it spawns.

**Evan kept every default of the world and story plan (2026-12-14, "Keep all
defaults"; `design/world.md`, §4 "world and story plan"). Build these with the T items;
they change T1 and T3 where they differ:**
- **Built (session 92, needs its hand check).** **T6. Five gear score bands.** Tier bands are 100-199 / 200-299 / 300-399 / 400-499 /
  500-599 (tier 1's enemies and crafts still start at 120, as T1 says; tiers 4 and 5
  have no content yet, so only the band tables and validation need them). Region
  `gs_min`/`gs_max` follow (Ashvale 100-199), `loot.cfg [drops] max_gear_score` = 599,
  and `gear.cfg soft_cap` stays 500. T1's tier 1 band 120-199 becomes 100-199 for the
  region; everything else in T1 stands.
- **Built (session 92, needs its hand check).** **T7. Tradeskill cap 200, tier unlocks 20 / 45 / 80 / 130.** This answers the session
  91 crafted-bands question (40 / 75 is replaced). `tradeskills.cfg level_cap` = 200;
  `tier_start_level` = [1, 20, 45] for the built tiers (80 and 130 for tiers 4 and 5
  later); tier 2/3 node `level`s (gathering.cfg) and recipe levels move with them
  (tier 2 recipes about 20-30, tier 3 about 45-55, keeping their spacing). A tier's
  crafted gear score rises across that tier's own level band and stays at its top
  past it (tier 1 crafts reach 199 at level 20, tier 2 299 at 45, tier 3 399 at 80),
  in place of rising to level 100. Stretch the XP curve so level 200 takes about as
  long as you'd want (list the curve for Evan). T3's placeholder unlock uses 20 / 45.
  Character level cap stays 30 for now. Unit tests on the new ranges.

**Design first (one short step):**
- **Built (session 90, needs its hand check).** **F1. A tier plan, `design/progression.md`** (no code): one table that the rest of this
  list follows. Per tier (1 = today's Ashvale, 2, 3): the region it lives in, enemy gear
  score band (today 120-185), node level requirement per gathering skill, the raw and
  refined material names (original; tier 1 = Rustvein Ore, Pine Log, Thistle Fiber and
  their ingot/plank/linen), crafted gear score band, and which item families drop or are
  crafted there. Suggested starting bands: tier 1 GS 100-180, tier 2 180-300, tier 3
  300-450 (loot.cfg already allows up to 700). Also a short list of gear perk ideas
  (perks with effects, not just stats) for later. Every name and band goes under "Decisions
  needed from Evan"; build on the defaults meanwhile.

**Progression track:**
- **Built (session 90, needs its hand check).** **F2. Node tiers in the rules.** Node kinds (`data/gathering.cfg [node_<kind>]`) get
  `tier` and `level` (the gathering skill level needed). The server refuses a gather below
  it ("Needs Mining 40.", feed notice); the F prompt and the node's minimap/full map icon
  show it greyed with the level; `node_xp` in `data/tradeskills.cfg` already scales XP per
  node kind (set it per tier); `respawn_time` and `charges` per tier in data. A node's
  look takes a tier tint or size (`gather_node_visual.gd`). Pure checks unit tested
  (`GatherNode`/`TradeskillDefs`); the bot skips nodes it can't gather.
- **Built (session 90, needs its hand check).** **F3. Tier 2 and 3 materials.** Per gathering skill, a tier 2 and tier 3 raw resource
  and node kind (items.cfg resources with icons; gathering.cfg nodes with levels from F1),
  their refining recipes at the Forge (e.g. tier 2 ingot = tier 2 ore + a tier 1 ingot,
  higher recipe `level`), and tier 2 nodes placed on Ashvale's harder north (near the
  Cragmaw camps) until the new regions exist. `ItemDatabase.validate()` and the recipe
  checks cover the new entries.
- **Built (session 91, needs its hand check).** **F4. Crafting past GS 140.** Gear recipes get a tier: the recipe's tier sets its gear
  score band (F1's bands) and the crafter's level moves within it, in place of today's
  one band for everyone (`tradeskills.cfg [crafting]`, `TradeskillDefs.gear_score_range`).
  Tier 2/3 gear recipes for every weapon item and the armor pieces, needing tier 2/3
  refined materials and higher recipe levels. Unit tests on the ranges and on
  `CraftingRules`.
- **Built (session 91, needs its hand check).** **F5. Tiered gear items and loot.** New item families per tier (items.cfg: each weapon
  type and the head/chest/legs pieces, plus at least one new armor family with a
  different stat lean than Padded; Wing Enhancements per class), loot tables that pick
  item families by the killed enemy's gear score band, and the bag and tooltips showing
  the tier. `tools\roll_loot.ps1` shows what a tier 2 kill drops. Original names, listed
  for Evan.

**World track:**
- **Built (session 90, needs its hand check).** **F6. A larger map.** Grow the world past 400 × 400 m (default **800 × 800 m**, for
  Evan to confirm) with Ashvale kept where it is (its markers don't move) as the southern
  starting region, and new ground around it (`Terrain.size`, `edge_start`; the edge
  mountains move to the new edge, and Ashvale's old edge becomes a ridge with passes on
  its roads so regions read as separate places). Measure and record in the session log:
  map load time, terrain triangles, navmesh bake time with 32 m tiles, decor count and
  frame rate in the densest spot, the minimap picture (raise `[image] size` if 800 m at
  1024 px is too coarse). A test keeps every marker inside the map and off steep ground.
- **Built (session 90, needs its hand check).** **F7. Regions.** A `Regions` marker group or `data/regions.cfg` (name, bounds, gear score
  band, map colour); a pure `RegionRules.region_at(position)` (unit tested); the client
  shows "Entering <region>" with its GS band when you cross a border; the full map draws
  region names and borders. Server side: a marker without `metadata/gear_score` takes its
  region's band. Recall already goes to the nearest `Towns` marker, so each region's
  outpost gets one.
- **Built (session 91, needs its hand check).** **F8. Region 2 (tier 2).** North of Ashvale: an outpost with a Forge and a `Towns`
  marker, a spawn shrine (`PlayerSpawns`), camps of today's kinds scaled to tier 2 gear
  scores (developer: ~10-12 kinds reused across tiers; one new kind may be proposed in
  `design/enemies.md` for Evan), tier 2 nodes from F3, roads, water and decor in its own
  colour palette, and at least one tall landmark seen from the pass. **Placement tests:**
  every node, spawn, station and town marker on level, walkable ground, outside colliders,
  reachable on the enemy navmesh from the region's shrine; camps' leash never reaches the
  outpost.
- **Built (session 93, needs its hand check).** **F9. Region 3 (tier 3).** **Changed (Evan kept `design/world.md` decision 5,
  2026-12-14):** Emberwaste stays tier 3 but moves north-east, outside today's map, so
  it waits for the map to grow (after G1). Today's north-east strip
  (`[region_emberwaste]`, x 100..400, z −200..−600) becomes **Sunfall Vale**, tier 2
  (band 200-299, golden river farmland gone grey with ash; outpost Lanternford, landmark
  the Harvest Sundial; `design/world.md`): rename the region, its tier and band, a
  palette, and tier 2 camps and nodes in the same pattern as F8. (Session 93: no tier 3 nodes were actually placed; their kinds wait for Emberwaste.) The tier 3 nodes placed
  in session 90 stay where they are for now.

**After Evan's answers on F1:** **built (session 96, needs its hand check):** salvage (gear back into materials, from the Later list)
and gear perks with effects (7 of the 10 perk ideas in `design/progression.md`; the 3 that touch predicted stamina/cooldowns wait on Evan, §4). Fast travel between shrines,
node sharing rules and the other design-research suggestions in §4 stay suggestions until
Evan accepts them.

**Evan's direction for what comes after (2026-12-14), in this order:**
- **G1. Graphics quality and better textures, before the map grows any further.** Evan:
  "I think the next step before expanding the map further is starting to develop more of
  the better looking textures, which I'll need your help figuring out the best way to go
  about that", and "before we expand the map further, we should start to level up the
  overall graphics quality." He wants help choosing the approach (art style, texture
  sources, what Godot handles well). Don't grow the map past 800 × 800 m before G1a-G1f
  are built. F9 (Emberwaste, inside today's map) isn't held by it.
  **Research (2026-12-14):** Claude Doc "Newer World: raising the graphics quality"
  (https://claude.ai/artifact/24ucBWieT7cFZoA17GiNBQ): approach, alternatives,
  sources and licences.
  **Evan's decision (2026-12-14): textured stylized.** Keep the code-built low-poly world
  and its collision; add painted tiling textures, grass near the camera and a lighting and
  post pass. All client-side drawing (the server never builds visuals; collision stays
  from `TerrainShape` and the code-built colliders). Not chosen: cel shading, realistic
  scanned PBR, the Terrain3D addon.
  **Evan (2026-12-14, on a voice call): wings always visible.** "I want the wings on the
  characters to be always visible, not just appearing when wing abilities are used ...
  that is something that we should make sure is an essential part of this, 'cause all
  the characters in the game should have wings if they are a Firehawk." Built as G1w.
  **Evan's decision (2026-12-14, voice call): the wings are made in Blender.** "I think it
  just makes sense to do it straight from Blender. I can make sure that we're set up on a
  local PC session to do that when it's the right time." G1w needs a local session on
  EVPC2025 with Evan there; cloud dev runs skip it.
  **Scheduled runs: build G1a-G1h in this order, one per run (G1w and G1h only in a local
  session with Evan: cloud runs skip them), ahead of F9 and the T items
  only if those are done or waiting on Evan** (they may stack on the newest unmerged
  branch like the F items). Every step: before/after screenshots at the same spots (an
  orthographic map picture and two or three ground-level views: town plaza, densest
  forest, Mirror Lake; `screenshot_run.ps1` or a gitignored `build/` scene), `--perf-log`
  numbers in the session log, tuning in `data/*.cfg` with comments, unit tests for the
  pure parts, both smoke tests, and a §4 hand-check entry. Defaults for what Evan hasn't
  chosen go under §4 "Decisions needed from Evan": textures start from CC0 sources
  (ambientCG, Poly Haven; CC0, no credit needed) at 1K, colour-graded toward each
  region's palette, kept in `assets/textures/<set>/` with a `SOURCES.md` naming each
  file's source and licence, until Evan paints his own.
  - **Built (session 92, needs its hand check).** **G1a. Decor culling (first).** Today every decor model is one MultiMesh over the
    whole map (`decor.gd` `_multimesh`): no frustum culling or LOD, every tree drawn
    all the time. Split each model's instances into cells (~64 m, `data/graphics.cfg`)
    with `visibility_range_end` + fade; the cell assignment a pure function, unit tested
    (every instance in exactly one cell, counts unchanged). Colliders untouched. Measure
    frame time and draw calls in the densest forest and on the plaza before and after.
  - **G1w. Always-visible wings (Blender, local session with Evan; cloud runs skip it).**
    Every firehawk (every player
    character now; firehawk NPCs when NPCs exist; Ashbane's creations aren't firehawks)
    wears its wings all the time. Today `Player` builds placeholder wings and shows them
    only during a Wing ability, a Rebirth or a flap (`_wing_pivots`, `wings_out`). Mixamo
    rigs are humanoid only, so the wings are their own model with their own bones
    (shoulder, elbow, wrist per wing at least), made in Blender in a local session on
    EVPC2025 (Evan sets it up when it's time; Blender MCP only after his yes), exported
    as glTF into `assets/` (outside CodeVersion) and attached on `CharacterModel.mount`
    ("mixamorig_Spine2", the frame the wings use today). Poses, as Blender clips:
    folded at rest along the back (no clipping through the body or
    two-handed weapons on the back), a slow idle sway, trailing and lifted while running,
    half open on a jump and open on a fall, fully open during a Wing ability (today's
    timing) and the Rebirth, tucked tight during a roll. Which clip plays and its blend a
    pure function of the drawn state (`WingPose`, unit tested: speed, on_floor, vertical
    speed, attack phase, Rebirth; blend times in `data/animations.cfg [wings]`), like
    `PlayerAnimation` for the body. Drawing only:
    nothing in `PlayerState`, snapshots or collision changes, the server never builds
    them, remote players' wings follow their interpolated state. Check by eye with the pose-grid scene in
    `build/` (folded, idle, run, jump, fall, ability, roll) and a screenshot run.
  - **Built (session 93, needs its hand check).** **G1b. Lighting pass and quality presets.** `data/graphics.cfg`: AgX tonemap, SSAO,
    glow, SMAA or MSAA 2x, fog, sun shadow distance, sky colours; Low/Medium/High in the
    O panel's General tab (`PlayerSettings`, `user://settings.cfg`), applied to the
    map's WorldEnvironment and viewport on the client only.
  - **Built (session 94, needs its hand check; no texture files yet: this container can't reach ambientCG, run `tools/fetch_terrain_textures.ps1` on the PC).** **G1c. Terrain texture shader.** 4-6 tiling textures (grass, dirt/road, sand, mud
    bed, slope rock, frost for Coldmarch) blended by per-vertex weights from
    `TerrainShape`'s ground kinds (weights pure and unit tested), world-space UVs
    (triplanar on slopes) with light detiling, region colours kept as a macro tint;
    `MapImage`'s orthographic picture still reads. Collision untouched.
  - **Built (session 94, needs its hand check).** **G1d. Grass and ground cover.** Chunked client-only MultiMesh grass near the camera
    (~40-60 m), wind shader, visibility-range fade, density from the terrain weights (none
    on roads, flats' plazas or under water); off on Low.
  - **Built (session 97, `claude/scheduled-2026-12-15-1809`, needs its hand check).** **G1b2. Evan's graphics answers (2026-12-15), small build items:** the default graphics
    preset becomes Medium (`PlayerSettings` default and Defaults in O; his PC keeps the
    one he picks); Sunfall Vale's golden tint applies to tree leaves only, not trunks.
    Unit test both. Every other session 93/94 choice stays as built (§4).
  - **Built (session 95, needs its hand check; no texture files yet: run `tools/fetch_model_textures.ps1` on the PC).** **G1e. Textures on rocks, trees, houses and props** (a small shared set or trim
    sheet, vertex colour kept as tint; shapes stay code-built).
  - **Built (session 94, needs its hand check).** **G1f. Region moods** (sun colour, sky, fog per region in `data/regions.cfg`;
    Coldmarch blue and silver, Emberwaste warm).
  - **Built (session 95, off by default; Evan measures it on his PC, §4).** **G1g. SDFGI trial** on High only, measured; kept only if it fits 60 fps at 1440p
    on Evan's PC (RTX 5070).
  - **G1h. Local Blender session on EVPC2025** (hero assets, enemy models for Mixamo,
    Evan's own texture set; can share a session with G1w).
    Needs Evan at his PC; Blender MCP only after his yes.
- **Mixamo animations for enemies.** Evan: "We should start thinking about using mixamo
  animations for enemies as well." Enemies are code-built models today
  (`game/enemy/looks/`); this means rigged enemy models with clips, like the players'
  `CharacterModel`. Clips are downloaded with his Mixamo login (a session on his PC).
- **Enemy difficulty as a level, later.** Evan: "In the future, I think we'll want to
  shift the enemies visible difficulty to be shown as a level, rather than a gear score.
  I believe this is what New World did, and it was easier to understand if I can take on
  an enemy." Not now; the nameplates show GS until then.
- **Tier 3 flying or hovering enemies.** Evan: "once we get to building the tier 3 zone,
  we will want to create flying / hovering enemies. They will need to be close enough to
  the ground that melee attacks can reach them though." For F9 or after it.
- **One large world, long term.** Evan imagines the whole world as one giant map. His
  first guess was 10,000 × 10,000 m as about a third of New World's size; New World's
  launch map was measured at about 55 km², so 10 km square is nearly twice it. The
  full-scale target is still to be decided.

### Build order so far

**Next up (developer, session 77): build the playtest feedback before new items.** The
list with each fix is §4 "Playtest feedback to build (session 77)". Order, one session
each, a hand check after each. **First, a short hand check of player model round 3**
(merged after the playtest: §4 "Still open"), since it may already fix Lunge and Shield
Charge.
1. **Built (session 78), hand checked (2026-12-13, §4):** **Collision:** gather node colliders (pines, ore), the house steps' ramps, the
   palisade's 6 m colliders, the map edge walls' height.
2. **Built (session 78), hand checked (2026-12-13, §4):** **Camera:** the drop under the map from under water; stop at the water surface.
3. **Built (session 78), hand checked (2026-12-13, §4):** **Small fixes:** FPS on the HUD, Tripwire's leftover arm, lily pads, grass, F3 Vortex
   at 7 m, spare-charge pips, bigger gathering icons.
4. **Built (session 78), hand checked (2026-12-13, §4):** **Combat text** (no overlaps, 20% smaller) and **Seeker Spark** smoothing.
5. **Built (session 79), hand checked (2026-12-13, §4):** **Attacks on the move:** spinning
   clips whole-body, hips following the light, Shield Charge's running legs (round 3
   had them, but sliding: now at the dash's speed), the guard diagonals' blend.
6. **Built (session 78), hand checked (2026-12-13, §4):** **Second Wind double jump** (Ranger Wings).
7. **Built (session 79), hand checked (2026-12-13, §4):** **Vault as a real launch** (needs 1's palisade colliders).
(Session 80, scheduled: jump on a fresh press, stamina gear stats, the Seer cast-range fix and the `-Party` quit timing; then the spin, stab and vault clips wired; shield bash and kneel rejected, still to find; hand checks in §4.)
Then the Mixamo downloads (`design/animations.md`: shield bash, spin, vault, kneel, gathering clips; the
developer approves each), gathering animations, and back to item 5.2 / 6 below.
**Built (session 81), hand checked (2026-12-13, §4):** gathering animations (chop, mine, pick;
no tool models yet: the developer decides tool art), plus two Later items: full map zoom
and a settings panel (O: UI scale, minimap turning). **Built (session 82), hand checked
(2026-12-13, §4):** rebindable keys (O → Keys), a Hold the Line poke animation, and reliable
events culled by interest. **Built (session 83), hand checked (2026-12-13, §4):** recall to
town (B), a failed-login limit and login timeout, a square minimap option, the rebinding
key leak and key names in server notices. **Built (session 84), needs its hand check
(§4):** a trade window between players (G), a snapshot string table, and enemy telegraph,
hit flash and dead grey on every part of a look. **Built (session 85), needs its hand check
(§4):** zones already out sent to late arrivals, drops kept out of props, and a cap on
entities per snapshot. **Merged (2026-12-13):** after the developer's hand check of main and every scheduled
branch, all of them (sessions 78–85, stacked) went to main as a fast-forward; new work
branches from main again. What wasn't checked by hand is in §4's max-points and
multiplayer lists. **Next up (developer, 2026-12-13): the playtest
feedback** (§4 "Playtest feedback to build (2026-12-13, main)": Lunge, Vault on the
ground only, Rising Cut, Javelin Cast, Diving Strike, the spear guard, the light; and
"(2026-12-13, session 80 branch)": the two spin speeds and hit counts, the Riposte stab's
blade angle; "(2026-12-13, sessions 81-82 branch)": two full gather swings, the wood icon,
mouse buttons 4 and 5 in the Keys tab; "(2026-12-13, session 83 branch)": a recall cast
pose), then
what the developer decided (2026-12-13, §4 "Decided by the developer"): simple
gathering tools built in code, a 3-hit light combo on the Broadsword only, shallow
wadeable streams on Ashvale, and rotation in crowded snapshots in place of the entity
cap. A shield bash / kneel replacement waits for a session on the developer's PC (his
Mixamo login) to find candidates for him to approve: scheduled runs don't download clips.
**Built (session 87, branch `claude/project-thread-5mij1k` from main `af83bf6`), needs
its hand check (§4):** every item of the four 2026-12-13 feedback lists, the code-built
gathering tools and rotation in crowded snapshots; also a fix for the flaky smoke trade
check. **Then (session 87 cont.), same branch:** the clips downloaded on 2026-12-13
(`af83bf6`) wired in place of those code versions, the Broadsword 3-hit light combo and
three shallow streams on Ashvale. Still open from the decisions: shield bash / kneel
candidates (needs the developer's PC).
**Built (session 88, scheduled, branch `claude/scheduled-2026-12-13-1803` on top of
session 87's branch), needs its hand check (§4):** three items from Known issues and
"Later": the enemy navmesh baked in 32 m tiles (a summoned wall rebakes only its tiles),
ruin walls colliding as their broken tops, and a "Dedicated Server" export preset.
**Built (session 89, scheduled, branch `claude/scheduled-2026-12-14-0010` on top of session
88's answers, `claude/project-thread-avo29h`), needs its hand check (§4):** the developer's
two decided items: ruin pillars colliding as their drawn column, and the dedicated server
reading a `data/` folder beside its binary. Nothing else in §4 could be built without the
developer (clips, design choices, art, or items waiting on his hand checks).
**Built (session 90, scheduled, branch `claude/scheduled-2026-12-14-0609` on top of `claude/project-thread-rx52hq`),
needs its hand check (§4):** "Next focus" F1 (`design/progression.md`, the tier plan),
F2 (node tiers: a gathering level per node kind), F3 (tier 2/3 materials, nodes, refining;
9 tier 2 nodes on Ashvale's north), F6 (an 800 × 800 m world: Ashvale kept, ridges with
passes, new empty ground north/west/east) and F7 (regions: Ashvale, Coldmarch, Emberwaste;
an "Entering" banner, borders on the full map). Next: F4 (crafting past GS 140), F5 (tiered
gear items and loot), F8 (region 2's outpost and camps), F9 (region 3).
The rest of the
"Later" part of that list waits.

1. **Done: playtest with real people** (developer, session 71: both playtests' feedback
   is built and tested; the session 43 checklist below is covered).
   - **Developer's setup** (`HOSTING.md`): install Tailscale, share the PC with a
     friend. Export templates are installed and `tools\export_client.ps1` works
     (session 55).
   - **First playtest done (session 56):** one friend over Tailscale at ~104 ms ping;
     not laggy or rough, performed very well. Their correction count wasn't checked.
   - **Second playtest done (session 68):** 3 players, ~26 minutes; about 2–3
     prediction corrections per player (roughly one per 10 minutes: fine over the
     internet, nothing changed). Its feedback was built in session 68 (Plumage Flash
     aimed with pitch, class base health, projectile colors per ability), and the
     developer's follow-up list in session 69 (health regen, Rebirth burst, F3
     projectile spheres, Forge tabs/pins/result window, class gathering passives,
     unspent points line, +9 gather nodes on Ashvale).
   - Still a candidate if it ever feels bad: projectile lag compensation for leading
     shots. (The build check is done, session 61: a friend on another build is refused
     with a message naming both versions; re-send the zip after code changes.)
2. **Done: Milestone 3, gathering and crafting** (sessions 45–48; on main since
   session 52). Brief: two or three node types, one refining step, one crafting station,
   tradeskill XP. Decided (§4): F gathers, no durability, no item weight yet, no tool
   items.
   1. **Done (session 45).** **Resources and nodes:** Rustvein Ore, Pine Log and Thistle
      Fiber in stacks of 100; 9 nodes on the test map with charges and respawn timers;
      F = interact; a gather is a walk-only lock (the equip lock); `data/gathering.cfg`.
      Hide waits for animals.
   2. **Done (session 45).** **Tradeskills:** 8 skills, cap 100, XP = 100 × level^1.5;
      each gathering level is −0.4% gather time and +0.5% bonus chance; P panel;
      `data/tradeskills.cfg`.
   3. **Done (session 46).** **Refining and a station:** Rustvein Ingot, Pine Plank,
      Thistle Linen (3 raw → 1, fiber 4 → 1; 2 s; 30 XP); the Forge; crafting panel with
      1/5/Max; the server checks materials, range and skill; `data/recipes.cfg`,
      `data/stations.cfg`.
   4. **Done (session 46).** **Crafted gear** through `LootRoller`: 21 recipes (every
      class weapon at Weaponforging 1/4/8, Padded armor at Armorcraft 1/3/6); GS 100–110
      at level 1 to 130–140 at 100; Rare/Epic odds grow with level; no Legendaries.
      Wing Enhancement recipes and durability/repairs deferred.
   5. **Done (sessions 47–48).** **Playtest and feedback:** gathering feel and speed and
      the P panel approved. Built from the feedback: "+25 Mining XP" feed lines, a
      progress bar in the Forge panel, crafting only while the panel is open (moving
      closes it; a cancelled batch keeps its finished pieces), one Forge at (-7, 0, 17)
      away from the Husks (the bot walks to it), crafted gear marked, and an icon per
      item.
3. **Done: Milestone 5, persistence** (sessions 49–51; hand checked, on main since
   session 52).
   1. **Done (session 49, branch `persistence` off `milestone-3`).** **Persistence module:**
      godot-sqlite v4.9 (built for 4.7.1; runs on 4.7.2) in `addons/godot-sqlite`
      (Windows + Linux binaries); `Persistence` (`game/persistence/`): schema v1
      (accounts, characters with JSON columns), migrations by `user_version`, account and
      character create/find/list/load/save/delete, saving everyone in one transaction;
      `CharacterSave` captures and rebuilds `CharacterBuild` (through the mastery rules),
      `Inventory` (stacks, uids), `Equipment` and tradeskills. Nothing calls it yet.
   2. **Done (session 50, agent; hand checked).** **Accounts and character select:**
      (`game/accounts/`: PBKDF2-SHA256 hashes on a worker thread, 310,000 iterations;
      name/password rules in `data/accounts.cfg`; `AccountService` at `/root/Main/Accounts`;
      login, character list and create screens with a class picker; the server spawns the
      chosen character's class; `--db=`; bots log in by themselves) name + password hash
      login, create a character (class picker instead of `--class`), choose it on connect.
   3. **Done (session 51, agent; hand checked).** **Saving:** (`World/Saves`,
      `SaveSchedule`, `data/saving.cfg`: everyone every 60 s, a character 3 s after its
      first unsaved change, on disconnect and at shutdown; an equip or craft under way
      isn't saved: the save is the state before it) on change and periodically; load on
      join; survive a server restart (the smoke test restarts the server on the same
      database file and checks the first bot comes back exactly as saved).
4. **Progression:** character level and XP (kills, gathering), Wing tree points from
   level, weapon mastery XP per weapon (1 point per level, cap 20, as in
   `design/classes.md`). Pure logic + tests; saved through the persistence module.
   1. **Done (session 54, branch `progression`).** **Levels and saving:**
      `ProgressionDefs` + `Progression` (`game/progression/`, `data/progression.cfg`):
      character level (cap 20, XP 400 × L^1.5) and a mastery level per weapon type (cap
      20, XP 200 × L^1.5), 1 Wing point per character level and 1 tree point per mastery
      level after the first; saved with the character (schema 2: a `progression`
      column; old databases migrate on open); `World/Progression` holds them on the
      server. Nothing grants XP and the trees still get full points.
   2. **Done (session 57, branch `progression`).** **XP sources:** a kill gives every
      contributor the enemy's `[progression] kill_xp` (Husk 50) and `mastery_xp` (40)
      split over the weapons that dealt their damage (`Enemy.damaged_by` now holds
      damage per weapon; Wing abilities count for none); each gather gives 15
      (`[sources] gather_xp`). The owner gets its progression, "+50 XP  +40 Spear"
      feed lines and level-up lines; an XP bar along the bottom edge with "Level N
      X / Y XP" left of the health bar. Smoke checks XP, a level-up and Keeper's saved
      level surviving the restart (with 20x cheaper curves).
   3. **Done (session 57, branch `progression`).** **Points from levels:** a weapon tree
      gets 3 points at mastery level 1 + 1 per level (full 19 at 17), the Wing tree 2 +
      1 per character level (full 12 at 11). A build over that is cut when the
      character joins (`MasteryTree.fit`: slotted abilities kept first; logged);
      level-ups raise the limits at once. K shows "Points: 3 / 3 (of 19)", greys out
      what doesn't fit, and Default sends as much of the default as fits.
      `data/testing.cfg [progression] full_points` (off; the smoke test turns it on).
      (Session 58 tried one shared pool from the character level instead; reverted the
      same day: per-weapon mastery points were intended.)
   4. **Done (session 67, developer).** **Hand playtest** of 4.2–4.3: XP feed lines, the
      XP bar, a level-up adding a point in K, the level kept after leaving and
      rejoining. Session 60's leftovers (class bonus line, Mage heals) are still in §4.
5. **Content for a zone (Milestone 6).**
   1. **Done (session 62; playtested on the developer's Mac, on main since session 63).** **More
      enemies and camps:** Thornling (fast pack skirmisher, bleeding bites, hit-and-run),
      Cinder Seer (ranged caster, a dodgeable ember orb, keeps its distance) and Cragmaw
      (lone bruiser, a slow guard-breaking cone slam with knockback); loot GS 110–150,
      120–160 and 135–175 (2 items); XP 40/70/220 per kill; camps east, west and
      north-east of the test map (`design/enemies.md`). Shared: per-kind looks, camp
      alerts, keep distance, enemy projectiles.
   1b. **Done (session 62, same playtest).** **Enemy scaling by
      gear score** (developer's direction): about 10–12 kinds for the whole game,
      reused in every zone tier; each placement sets the enemy's GS (camp markers:
      Thornlings 140, Seers 150, Cragmaw 180), which scales its health, damage and XP
      (`data/scaling.cfg`) and its drops (loot bands relative to the enemy's GS).
      Every drop chance halved (Husk 60% → 30%), rarity weights unchanged.
   1c. **Done (session 62, playtest feedback on the Mac; approved).** Walls around the test
      map (Seers backed off its edge) and a fall reset for enemies; drops lean to the
      killer's class (×3 its weapons/Wing Enhancements, ×0.1 other classes', armor
      unchanged); every tradeskill XP gain also gives character XP (0.6×; crafting gave
      none before). macOS: godot-sqlite binaries and `tools/run_local_mac.sh`.
   2. **The zone:** a small map from CC0 packs: mob camps, gathering node spawns, a
      town with crafting stations, spawn points. Decided (session 64): **400 × 400 m**,
      a **blockout now** (shapes built in code; CC0 packs replace them later: this
      container can't download them), the **test map kept** for the smoke test
      (`data/world.cfg [map] id` picks the map; the zone is the default).
      1. **Built (session 64; playtested in session 65: approved, two fixes made).** Maps as scenes (`World/Map`, `GameMap`), player spawn points
         (respawn at the nearest), generated low-poly terrain with hills, flats, roads
         and edge mountains, seeded trees and rocks, blockout town (palisade, houses,
         Forge, dummy) and **Ashvale**: 21 enemies in 8 groups (GS 120 near town to
         185 in the north), 22 gather nodes, 4 spawn points (`CLAUDE.md` "Maps").
      2. **Art, made in code** (developer, session 71: procedural low-poly models
         instead of CC0 packs, one family per session; flat-shaded, vertex colours,
         visual only: collision stays the deterministic hex prisms and terrain).
         **Built (session 71): trees and rocks** (`DecorMeshes`: 3 pines, 2 broadleaf, 1
         autumn, 4 rock shapes). **Built (session 73): the town houses**
         (`BuildingMeshes`: timber frame, shuttered windows, door and step, shingle
         roof, chimney). **Built (session 74): the palisade and its gates** (sharpened
         stakes, inner rails; gatehouses with posts, lintel, plank roof and two door
         leaves open into the town). **Built (session 75): props** (`PropMeshes` and
         `MapProp`: braziers with fire, standing stones, ruin walls and pillars,
         crates, barrels, fences, market stalls; new stalls, crates, barrels and a pen
         in town). **Built (session 76): water** (`MapWater`, `WaterMeshes`,
         `water.gdshader`: four ponds carved into the terrain, wadeable, reeds and lily
         pads). Next (developer, 2026-12-13): **shallow streams**, wadeable like the ponds and
         crossed anywhere on foot (no bridges; a finer ground mesh along each stream). More stations in town when more station kinds exist.
      3. **Built (session 76): the minimap** (bottom right, turns with the camera) and a
         full map on M (camps with GS, nodes, stations, shrines; `ui/minimap.gd`,
         `map_panel.gd`, `MapImage`, `data/minimap.cfg`). **Larger view radius measured,
         not changed** (`network.cfg [interest]`): 6 bots on Ashvale max 1125 bytes at
         60/70, 1201 at 80/100 (limit 1360, ~160 bytes spare); developer decides.
         Distances and difficulty get retuned once quests and larger objectives exist.
6. **Art pass basics:** a CC0 character with Mixamo idle/run/roll/attack animations in
   place of the capsule (the developer downloads the packs; Mixamo needs an Adobe
   login). Then the Milestone 6 playtest with real people.
   **Started (session 72; hand checked and merged into main 2026-12-01):** Mixamo's Y
   Bot (a placeholder: original art later) with 15 Mixamo clips replaces the player
   capsule; drawing only (CLAUDE.md "Player model"). Round 3 (session 72, 2026-12-02,
   needs its hand check in §4) adds jumps, ability moves (thrust, rising slash, cross
   slash, throw, leap) and the spear and dual-wield guards: 24 clips. Session 76 added
   attacking while moving (legs walk/run, the move on the upper body); session 77 merged
   round 3 into it (jump clips replace 76's placeholder leap pose; ability moves and
   weapon guards also play on the move and in the air). Next: the session 77 feedback,
   a shield bash, per-weapon clips (bow, staff, two-handers), enemies, then original art.

**Network headroom.** **Done (session 63): interest management**: each client's
snapshots carry only the players and enemies within 60 m of it (kept to 70 m), plus
itself and its party (`core/interest.gd`, network.cfg `[interest]`). Next if a crowd in
one spot overflows a packet: **built (session 84): a string table** (`NetStrings`: weapon,
class/Wing set and enemy kind ids as 2-byte indices; ~21 bytes less per other player,
max snapshot 626 → 496 bytes in the smoke test), **built (session 85): a cap on entities in view**, **replaced (session 87) by rotation**
(developer: never hide anyone in range; `Interest.pick`, CLAUDE.md "Networking model");
smaller entries (only what changed) or delta compression later.

**Later / unscheduled**
- **Built (session 81), hand checked (2026-12-13, §4):** UI scale setting (session 62, Mac
  feedback), in the new O settings panel.
- **Built (session 80), hand checked (2026-12-13, §4):** stamina gear stats (Ferocity,
  Rage) as synced `PlayerState` values, affixes back on.
- Light attack combo chain (New World-style 3-hit string): **decided (developer,
  2026-12-13): yes, on the Broadsword only first**, then his hand check before any other
  weapon gets one.
- **Built (session 96, needs its hand check):** salvage and perks with effects; item levels beyond GS 140 came with F4/T1.
- **Built (session 88), needs its hand check (§4):** a "Dedicated Server" export preset
  (`main.gd` already treats the feature tag like `--server`), for hosting on a rented
  machine (§7): `tools/export_server.sh` / `.ps1`, HOSTING.md "Rented server".
- **Built (session 84, trade window), hand checked (2026-12-13, §4):** **Dropping and trading items between players** (developer, session 69): without it
  there's no reason to craft weapons for other classes. Today drops are personal and
  only their owner sees them; a trade window (both confirm) or droppable bag items.
- **Built (session 83), hand checked (2026-12-13, §4):** **Recall to the nearest town** (developer, session 69): a key that takes you to the
  nearest town centre by distance, chosen automatically (may become a choice later).
  On Ashvale that's only the town at (0, 105): the three shrines are respawn points,
  not towns. Needs a town marker group on maps (like `PlayerSpawns`), and a cast time
  / cooldown / out-of-combat rule to decide.

**Done so far** (details in the session log and git): Milestones 1, 2 and 4; the
Fighter (sessions 12–24), Juggernaut (25), Assassin (32), Ranger (33), zones and summons
(34), Mage (35), Paladin (36) and their leftovers (37); snapshot compression (38); the
in-game class picker (40); four rounds of playtest feedback (sessions 26–42: panels,
HUD, crosshair aiming, aimed zones and beams, teleports, knife ammo, animation
canceling, tree prerequisites, Juggernaut hyper armor, Shield Wall redesign, the
training dummy); Husk navmesh pathing (42); internet readiness and hosting setup (43);
Milestone 3, gathering and crafting (45–48); Milestone 5, persistence (49–51).

---

## 4. Outstanding work

### Needs a hand playtest

**PR 29 playtest (Dec 29).** On both Fighters compare Opening Strike to the displayed hits, watch all four Frenzy chops and check the Crashing Leap landing. The three-tier replay still flagged one frame of sword contact with a wing per tier on the running male at Opening Strike tick 31. Check it from behind and from the side.

**PR 29 swing recheck (Dec 29).** Try sword light, Whirlwind Edge, hatchet light, roll into hatchet heavy and moving spear light on both rigs. Compare contact timing to the hit display. Hold guard for a full stride then release. Review brief hatchet proximity on release and wing contact flags on Whirlwind Edge, left hatchet light, Pyre Heart and Shield Wall. No sword/shield contacts in the new sampled heavy, Shield Wall, Pyre Heart or roll into stagger.

**PR 29 recheck (Dec 29).** Log in with two upgraded weapons already equipped on both classes. On both Fighters try sword lights and heavies, Riposte, rolls from idle, run, Frenzy and Boomerang Axe, guard to run and light, and mid-attack interrupts of Perforate, Lunge, Skewer and Diving Strike. Check the spear light and running Perforate against the wings. The new 60 fps sweep flagged brief wing contacts on Riposte and its cancellation, cancelled Lunge and the left hatchet during a roll. Inspect sword and shield proximity on heavies and rapid attacks too.

**Fighter Weapons v1.4 (Dec 27, Astra).** On both Fighters, equip each tier and swap at rest and on the run. Check the off hand on Lunge and Skewer, guard into Line Poke, five Perforate thrusts, head-first Diving Strike and standing recovery. Throw Javelin and recall the axe. Check spear lights, running attacks and rolls around the wings, plus shield clearance on heavies and wing actions. The broader automated sweep still flags intermittent contact here. Check slopes, the detail switch and a second client (iron).

**Motion v5.5 (Dec 26, Astra).** Confirm Ranger equipment updates from inventory while wing cosmetics follow the synced wing level on both clients. While running, start and cancel longbow, crossbow and Firebolts shots on both Rangers. Swap from longbow to Firebolts mid-stride and standing. Interrupt a running shot with a projectile ability and watch the planted feet and hands. Swap sword and shield to axes on both Fighters. Check the male Fighter hair and armour at close range. Compare both Fighters and the male Ranger locally and on a second client in Ashvale. Roll on flat ground, slopes and stairs. Watch the feather tips and shield edge through recovery, especially during an interrupted roll. Check the raised hip path for floating. Cross the 15 m detail boundary mid-roll. Run, strafe both ways and fire with the longbow. Switch to crossbow and wraps. Check sword and shield swings, then swap to axes and spear. Confirm the female Ranger still uses v1.9.

**Ranger v1.9 (Dec 23, Astra).** Use matching builds. Select each Ranger body and check the following in Ashvale.

- Hold a heavy longbow shot and fire repeatedly while strafing. Check the armpit contour, shoulder trim, string contact and release at normal camera distance.
- Swap to the crossbow and Firebolts. Watch the reload, the hand-to-projectile transition on a quick cast, and the equipped item tier after changing gear. Other clients see the weapon type's base art.
- Check rolls, wing spread and refold, landing, gathering, guard, recall and death. Check frame pacing with multiple Rangers. Watch for pose pops on idle/run, guard, stagger and roll transitions. Confirm the equipped weapon stays in hand. Move the camera through 16.5 m and back inside 13.5 m to check both distance meshes, wing spread and tint.
**After Evan's own playtest of the combined version (2026-12-26, `claude/project-thread-5wai0i`).** Everything Evan ticked in the playtest list works; three changes from the comments, everyone needs the same new build.
1. **Interact key in conversations:** it now moves the dialogue on and closes it whatever it is bound to (a mouse button used to stop at the panel; the Forge panel's F too).
2. **Fiber** stands 3 to 6 together (113 → 161 fiber nodes on the map). Two Ashbloom clusters in Drowsmere only had room for 3.
3. **Old Cinderhide's heat:** 30% weaker alone (19 → 13.3 a second before armor), and 15% stronger on everyone for each extra player fighting within 45 m, so four players take about what one took before. The 15% is Claude's pick: `[heat] growth_per_player` in `data/enemy_cinderhide.cfg`.

Not tried yet: The Last Signal line after Ashvale, the Sound sliders after a restart, the Rime Warden, Drowsmere, the bridge chapter, everything with a friend.

**The four playtest fixes together (2026-12-24, PRs 23 to 26 on the combined test version, `claude/project-thread-5wai0i`).** Run `tools\try_combined.ps1`. The next four lists are the four pieces; each is one commit on this branch, so one that doesn't please can be reverted alone. What only the combination can show: the boss's fire, warning circles, your own attack area and the gathering lines at the crosshair on screen at once. Too much?

**Tougher, clearer boss fights (friends' playtest, 2026-12-23; branch `claude/project-thread-lruam1`, on top of the combined test version).** Scripts changed, so everyone needs the same new build.
1. **Bosses can't be cancelled:** heavy attacks, stuns, knockbacks and pulls no longer stop a swing of Old Cinderhide, the Rime Warden or the Matriarch. They still work between swings. The Cragmaw and ordinary enemies can still be interrupted.
2. **Old Cinderhide** (taken to be "the first boss"): fire bursts under every player fighting it about every 8 s, a wide burst around its feet when you stay close, and 90% more health for each extra player. Try it alone in good gear (still beatable?) and with friends (does it last?). Tune `[group] health_per_player` and the two cooldowns in `data/enemy_cinderhide.cfg`, the damage in `data/zones.cfg` (`zone_cinder_eruption`, `zone_cinder_stomp`). The balance is an estimate.
3. **Your own attack area:** a pale shape on the ground while you swing, bright while it can hit; only you see yours. Too strong, or distracting on light attacks? `[attack_area]` in `data/combat.cfg`; on/off in O.
4. **Warning circles** (the Rime Warden's frost rings too) now lie along slopes.

**Inventory and on-screen feedback (friends' playtest, 2026-12-23; branch `claude/project-thread-pj9z6o`, on top of the combined test version).** Scripts changed, so everyone needs the same new build.
1. **Bag (I):** double-click a bag item to equip it, an equipped one to take it off. Or drag it across: the slot it goes in turns green, wherever on the left you drop it. A weapon outside your loadout goes in the weapon slot you drop it on; with a double-click, in an empty weapon slot, else in place of the weapon in your hand.
2. **Comparison:** hover a bag item: a solid box with the item, what you wear now, and what changes. Worn gear says "Equipped"; the slot shows a bar while the change runs, then flashes, and the bag's top right says what happened.
3. **New account:** "New here? Create an account" opens its own page (password twice), then "Account created", then making a character.
4. **Gathering:** what you gather or pick up, its tradeskill XP and refusals ("Needs Mining 20") show beside the crosshair for 2.5 s. Is that the right place, size and time? `data/hud.cfg [action_feed]` (`enabled=false` puts them back on the right). Character XP, quests and kills stay on the right.

**Quest objectives easier to follow (2026-12-24, `claude/project-thread-qoqfot`, on top of the combined test version).** From the friends' playtest. Everyone needs the same new build.
1. **The Waking Core:** a gold diamond stands over the training dummy and over the great brazier while a step wants them, on the maps too.
2. **The Husks at the West Gate:** kneel (F) beside any Husk you killed, or at the body by the west road where no Husk reaches you. It takes 1.5 s (was 3): right speed? (`cast_time` in `data/interactables.cfg`, the pose's speed in `data/animations.cfg` `[gather_kneel]`.)
3. **After Ashvale:** with no story quest under way the tracker says "Next: The Last Signal" and both maps mark who gives it, even below level 15. Unticking the story quest in J hides it from the tracker, never from the maps.
4. **Claude's picks to confirm:** the story mark is bigger than other quests'; the west shrine is marked as the place to rest until Ember settles; the split pull in The Pull at Frostfang is now marked on the maps too.

**Frame rate in Ashvale (2026-12-24, branch `claude/project-thread-jslh50`, on top of the combined test version).** Scripts changed, so everyone needs the same new build.
1. **Before and after on your PC:** `tools\fps_tour.ps1 -Compare -Size 2560x1440` (about 2 minutes, no server or login; a tiny window shows meanwhile). It lists the FPS at eight fixed spots, first drawn the old way, then the new.
2. **The look:** walk the west forest, Mirror Lake and the town. The trees, their shadows and the ground should look as before. If shadows under trees look wrong, compare with `-Tune 'graphics/decor/tree_shadow_cell_size=0'` on any run script.
3. If a spot is still slow, `tools\fps_tour.ps1 -Detail -Spots <spot>` lists what each part of it costs.

**The combined test version (PRs 14 to 20 together, 2026-12-23, `claude/project-thread-5wai0i`).** For Evan to try after the 2026-12-23 playtest, before anything merges; everyone needs the same new build. `tools\try_combined.ps1` keeps its characters in their own database; `-Wings 3` lets you glide. Each piece's own list is below. What only the combination can show:
1. **From a new character:** the story with the new XP, journal finds, fishing and gathering clusters. Does Act 1 end near level 10 to 15, and does it feel right?
2. **Drowsmere with wings** (`-Wings 3`): the tower's glide course east (let go of jump over a ledge, or you fly past it), and the three drowned braziers in the hall, each lit by a Wing ability (Z or C) beside it.
3. **The Sunfall River** is dry and silent until The River Comes Home, and can't be fished until then.
4. **Sound:** campfires crackle and have no anvil; the Matriarch and her feathers borrow other creatures' sounds; Drowsmere borrows Coldmarch's music and wind.
5. **Fish in Drowsmere** (Claude's pick): Mudwhisker, Silverfin and, more often than elsewhere, Lanternjaw. The mere's shore is shallow: wade a few steps in to cast.

**Still missing between the pieces:** the journal has no places or lore pages in Drowsmere and no first-defeat bonus for the Matriarch; the glide has no sound of its own.

**Smoother online fights and frame rate with many creatures (2026-12-22, branch `claude/project-thread-kjv7zp`).** Scripts changed, so everyone needs the same new build.
1. **Frame rate:** stand where Cinder Seers and Husks are in view together and compare. On: `tools\run_local_test.ps1`. Off: add `-Tune 'graphics/astra_art/enemy_merge=false'`. Note the FPS in the same spot, looking the same way. The cloud has no graphics card: it counted 852 draw calls down to 144 for 6 Husks and 6 Seers, but the FPS gain is unmeasured.
2. **Creatures look the same:** Husk, Seer, Thornling, Emberhart, Cragmaw and Gloamwarden walking, attacking, hit, dying and swapping to their far model. If one looks wrong, set `enemy_merge=false` in `data/graphics.cfg`.
3. **Online with a friend:** other players and enemies should not jerk or jump back when the connection hiccups, and an enemy's wind-up should not freeze.

**More gathering nodes, in clusters (Evan's playtest, 2026-12-21; branch `claude/project-thread-185s8o`).** The map scene and scripts changed, so everyone needs the same new build. (a) Wood stands 2 to 4 together among trees, fiber 3 to 6 together in open meadows, ore alone but more of it. (b) Harvestable trees have no motes and no glowing resin, and are still easy to spot. (c) Both maps show one icon per cluster, dimmed only once all of it is used up. (d) Is it too much? One player can nearly stay at a cluster of 4 (54 s of chopping against a 60 s regrowth): `respawn_time` in `data/gathering.cfg`. (e) Frame rate in the woods.

**Drowsmere's first layout (Act 3, 2026-12-22, `claude/project-thread-mduin0`; the scripts and the map changed, so everyone needs the same new build).** Simple shapes only, for Astra to replace later. Not to merge before Evan has tried it.
1. **Walk in:** from Coldmarch Watch take the road to the new pass at (-100, -600), then the road to Reedhollow. Recall works there. Say if the zone feels too big, too small or too empty (500 x 400 m is a default).
2. **The causeway:** Reedhollow through the drowned grove to the mere, over the boards and through the waded gaps to the Aerie. The tower should be in sight from the last marker pole.
3. **The Aerie:** the flooded hall (room for the three brazier fight), the stair to the top, the camera on the stair, and the drop back down.
4. **Glide course:** east from the tower top. A plain jump should fall short; it only works once gliding is built.
5. **Camps** (GS 305 to 375) and the 26 tier 3 nodes: spacing, and enemies in the water. The Gloamwardens in the courtyard and at the hidden pool stand in for Gloomwisps.
6. **Frame rate and load time** on the bigger world.

**Decisions needed from Evan (defaults built):** the size (500 x 400 m); recommended level 30 to 40 on the banner; the mist's colour and strength (`data/regions.cfg [region_drowsmere]`).

**The new dialogue and the bridge chapter (2026-12-22, branch `claude/project-thread-irsobh`; everyone needs the same new build).**
1. **Dialogue window:** talk to anyone in Ashvale. Lines type out a few sentences at a time; F or a click goes on, a second press finishes a line early. A new quest is told first, then "I'll do it" or "Not now", with the job and reward shown. Speed, text size and width: `data/hud.cfg [dialogue]`.
2. **Voices:** every Act 1 and 2 line is the story document's. Greetings take turns and change after key quests. After The Ash on the Ridge, below level 15, Oren says the north is too much for you yet and the window shows the level.
3. **NPC looks:** each NPC holds its class's weapon and turns to you. Corra, Hesta and Sela use the Fighter's finished body; the others stay tinted placeholders until Astra's bodies are in.
4. **The River Comes Home** (after The Thaw, from Tamsin): the Sunfall River is dry until you hold the open head gate for 60 s, then it runs. Per player: a friend who hasn't done it still sees it dry.
5. **Names on the Wall** (Sela): three named Husks in any order, then all three badges to Hollis at once.
6. **Not Among Them** (Oren at the Watch, after the river): marks at the Frostfang Stones, the brazier, Maera, Tovin; Oren's letter opens as you close Tovin's window.

**Decisions for Evan from it:** the wording; each NPC's class, weapon and body (`data/npcs.cfg`); the bridge's rewards (Epic GS 285 weapon, Rare GS 275 legs, the half-clasp) and 4,000 XP each (the pacing thread's suggestion); that the brazier comes before Maera's line in Not Among Them; the found notes (the gate, the cores, Oren's letter: Claude's words, not in the story document). A shrine return costs nothing for now (Evan, 2026-12-22); later it should take a share of raw materials, and possibly money once there is an economy. Maera's warning is held back until then (Evan's wording is in a comment above her line in `data/quests.cfg`).

**Fishing, campfires and meals (2026-12-22, same branch and PR as the journal below).** Scripts changed: every player needs the new build. (a) Stand on the bank of Mirror Lake facing the water: "[F] Fish". Cast, wait for the splash and "A bite!", press F: a Silverfin, Fishing XP and character XP. Is the 1.4 s to react fair (`hook_window`), and the 5 to 11 s wait (`bite_min`/`bite_max`, data/fishing.cfg)? (b) Press F before the bite, let one get away, walk off, get hit: each ends the cast and says why. (c) The rod, line and float: from behind, from the side, and on another player's screen. Judge the pose: it's borrowed (the throw, then standing). (d) Campfires: by Ashvale Hold's plaza, Mirror Lake, Willow Pond, Coldmarch Watch, Rimewater, Lanternford and Goldmere; the flame mark on both maps. Two Silverfin make a Grilled Silverfin. (e) Eat it from the bag (I): its effect shows by the status row for 15 min; a second meal replaces the first; not in combat. (f) Are the meals worth it (`status_meal_*` in data/status_effects.cfg)? Decisions to confirm: fish and meal names; meals end on defeat and on leaving the game; no bait or rod to buy. Later: frozen Coldmarch water would turn its fishing into ice fishing.

**The journal: places, lore pages and first-time bonuses (2026-12-22, same branch and PR as the level retune below).** Scripts changed: every player needs the new build. (a) Walk into Mirror Lake or the West Shrine: a "Discovered" banner and 250 XP, once. (b) Lore pages are glowing papers on posts (eight in Ashvale, ten in the north): F reads one (1 s), the page opens, and the glow goes out. (c) H opens the journal: what you've found, what's left. (d) The first Husk, first ore, first craft of each recipe pay extra, with a feed line. (e) Relog: finds stay found. (f) **Read the 18 pages (`text` in `data/journal.cfg`): drafts for Evan to change.** (g) With the side quests and most finds you should reach level 15 about when The Last Signal opens. Existing characters start with an empty journal and get everything they pass.

**Levels keep pace with the story (2026-12-22, branch `claude/project-thread-y80pjv`; data only, plus `tools/pacing_report.ps1`).** Restart the server; best with a new character. (a) The Waking Core takes you to level 2, and each Act 1 story quest gives about a level; note your level as you finish The Ash on the Ridge (expect 10 to 12). (b) Do Ashvale's five side quests: expect 14 to 15, with Logging about level with Mining and Harvesting (since 2026-12-26 Husks on the Road gives no Logging XP and The Lantern for Bram 200, not 1,600; the difference is character XP). (c) Cut pines until Logging 20: does it drag? (d) A gather's character XP now equals its tradeskill XP (25 for a usual ore). Old characters keep their levels; XP into the current level is cut to fit the new curve.

**Act 3 wing abilities (2026-12-22, `claude/project-thread-efuf1u`, after Wednesday's playtest).** Run `powershell -ExecutionPolicy Bypass -File tools\try_wings.ps1` (add `-Class mage` and so on).
1. **Glide:** jump off the first ledge and hold Space while falling. You should reach the second ledge easily, then the big one. Judge the speed, the sinking and how it ends when you let go or dodge.
2. **Mirrors:** use any Wing ability (Z or C) beside each of the three mirrors. The bird circling above comes down when all three burn.
3. **The fight:** hits show "Shielded" until a Wing ability tears her fire (20 s). At half health she flies to the far ledge: glide after her. At a tenth one more Wing ability ends it.
4. Try a second class, then `-Level 2`: no glide, and her fire doesn't tear.
5. With another player: you see each other's wing effect and spread wings.

**What Astra needs to supply for it:** (1) wing effect tiers for the other five classes' bodies (only the Fighters have them; the rest glow in the placeholder wings), (2) a glide pose or clip and a wing trail, (3) the Ashwing Matriarch: model with circling, landing, sweep, take-off and death, and her looks with the stolen fire on, torn and with the last cores shaking loose, (4) Brenna's mirror and the drowned brazier, cold and lit, (5) effects for tearing the fire and the finish, (6) her ledge breaking away as she leaves it.

**Sound and music (2026-12-22, `claude/project-thread-trmuu4`; scripts changed, so everyone needs the same new build).** Levels were only measured, never listened to, so ears decide everything here. Every number is in `data/audio.cfg`.
1. **Start screens:** music at once; buttons click. O, Sound tab: five sliders heard as they move, kept after a restart, and "Mute while the game isn't in front".
2. **Walking:** steps differ on grass, road, stone, snow and in water; jump, land, roll, wingbeat in the air.
3. **Fighting:** each weapon's swing and hit, block, parry, guard break, being hit, Rebirth. Does the swing come with the blade? (`AttackSounds.LEAD`, 4 ticks early.) Is a group fight clear or a mess (`[mix] others`)?
4. **Creatures:** a call when they notice you, a sound before each attack that warns you, hurt, death. Both bosses: their own music (Old Cinderhide the old battle piece), roar and a fanfare when they fall.
5. **Music:** a place's piece plays once, then about a minute of wind and birds. Ordinary fights have none. Too much, too little, wrong mood?
6. **Dialogue and quests:** conversations open silently (voices come later); accept, step and complete sounds, all short.
7. **Gathering and the Forge:** axe and pick in time with the swing (`[gathering] at`), the tree or vein breaking, the anvil while crafting.

**Separate quest conversations (Evan's playtest, 2026-12-21, branch `claude/project-thread-enb50g`).** Every player needs the new build. (a) In The Waking Core, carry the brand to Tovin: he lists "Continue: The Waking Core" beside his own quests, and the brand stays in your bag until you pick it. Each quest then shows its own name and text, and "Something else" goes back to the list. (b) When an NPC only has your current quest (Oren with the Ember-thorns), talking goes straight into it. (c) Read the 18 new mid-quest lines as you meet them (`says` in `data/quests.cfg`, drafts for Evan to change).

**Less clutter on the bag, maps and HUD (2026-12-21, `claude/project-thread-3l69tz`; no save or network change, but the scripts changed, so everyone needs the same new build):**
1. **Bag (I):** rows about 50% taller with 60 px icons, two columns, in sections: Resources,
   Weapons, Armor (Wing Enhancements too), Other (quest items). The limit is still 40 in all.
   A full bag now scrolls. Equip, Salvage, Discard, the filters and Sort work as before.
2. **Full map (M):** only nodes you have the gathering level for (tier 2 nodes appear at Mining, Logging or Harvesting 20, on the minimap too), Forges, quest marks, your party, you and the region names.
   A gold mark is where a tracked quest sends you, with the quest's name; an area to clear or
   reach has a ring. Take a quest, do a step and check the mark moves on. Untick Track in the
   quest log (J) and its marks go.
3. **Minimap:** the same marks; one out of range sits on the rim. The red dots of nearby
   enemies and dots of nearby players stay: `show_nearby=false` in `data/minimap.cfg` hides them.
   NPCs with a new quest show "!" over their heads only.
4. **HUD:** no gear box at the top right; pinned recipes and the quest tracker move up there.

**Female Fighter hair v4.3.** Check the band and temple locks through the roll, Recall kneel and heavy wind-up. Watch another Fighter cross the 15 m swap in both directions and check hit flash. Partial transparency at 75% opacity exposes the scalp and face interiors in both v4.2 and v4.3. Review the view fade separately in motion.

**Emberhart and Thornling deaths, dead enemies' labels (Evan's playtest, 2026-12-21, branch `claude/project-thread-td4a74`).** Restart the server and client. (a) Kill an Emberhart standing and one running: it tips onto its side in one piece, antlers resting on the ground, head above it. (b) Kill a Thornling: it tips over without hovering first. (c) Any enemy's name, gear score and "Defeated" are gone about 3 s after it dies (`data/hud.cfg [enemy_label]`) and back when it respawns. (d) Walk toward any enemy: its text appears at about 10 m (`show_distance`), not before; the damage numbers still show from afar. Still open, after Wednesday: legs hovering over slopes (the fall assumes flat ground).
**PR #6 three-quest check.** Track The Ash on the Ridge step 3, The Lantern for Bram step 4 and Follow the Red Stag step 4. With enough vertical space all three should show in full. When the last title fits with only one row below it, expect "+1 more".

**Quest guidance on `astra/quest-guidance` (replaces check 26 below).** In The Waking Core, check that Tovin shows a gold ? above his head and the corresponding gold mark on both maps once you have the brand. Picking "Continue: The Waking Core" delivers it (or just talking, when Tovin has nothing else). Check that the mark moves to Maera and Tovin can show an offer again. Check a long objective and a defend timer with pinned recipes visible. Text should wrap inside the panel, stay clear of the minimap and leave the whole objective available in J when space runs out.

**Full playtest list for `claude/astra-environment-v2` (2026-12-21, after Inventory v4).** One pass over everything still open on this branch, shortest form; the details are in the blocks below. Left out: what Evan approved this morning (Husk reach, Seer orb, near/far swap, collision, ground, walk/run, wing spread, sword and shield, colours, sessions 103-104) and every 1440p check (skipped).
- **Today's fixes:** (1) enemy deaths on flat ground and a slope, nothing sinking; (2) wings in the Recall kneel and the roll, both bodies, flat and slope; (3) camera against the palisade, in a gate and a corner, crosshair drift; (3b) walk past and through trees and wood nodes: the camera passes the trunks without jumping, a tree between you and the camera goes see-through (too much, too little, grainy? `camera.cfg [trees] see_through_radius`), rocks still stop it; (4) Cragmaw slam ring lines up with the fists; (5) quit client and server: no leak list.
- **Fighters:** (6) hair v4.2 from behind and below in roll, block, heavy wind-up and kneel; (7) hair across the 15 m swap; (8) female crest and braid in run, roll and the light attack; (9) wing glow with `--wing-fx=3` and `=5`, or Cinder/Gloaming/Kindled Plumes; (10) wings during the light attack's spin and the heavy wind-up.
- **World:** (11) walk a forest and a grove: passable, camera, too open or too thick; (12) new wood, ore and fiber nodes easy to reach; (13) enemies chasing through trees without sticking; (14) flowers fading in, reeds at the ponds; (15) Wilds v4 straw drifts, pine density, flowers at the far swap; (16) stall awnings and the brazier bowl against their colliders.
- **Harvest nodes:** (17) every tier of wood, ore and fiber: prompt, cut look and return, far swap at 26 m (fiber 15 m), motes on wood; (18) walking into the ore rock's edges.
- **Creatures:** (19) Husk v2 face, clothes and nameplate; (20) Husk and Seer far models at 18 m and 22 m; (21) Gloamwarden staff timing, raised hand on ward and frost, nameplate; (22) done: Old Cinderhide's look approved by Evan 2026-12-21 (the fight was too easy: harder version below); (23) Rime Warden cone and fists, shard into the frost ring, nova charge, shield dome and beam, dome shattering, far swap at 28 m; (24) frame rate in both boss fights.
- **Icons:** (25) all 116 in the bag, equipment, loot, trade, forge and quest rewards; silver staves on light tiles; wing tiers at the forge's 22 px.
- **Quests:** (26) session 105's two bugs: the "?" missing on mid-quest turn-ins, the tracker cutting text; (27) session 106, Act 1's chain 1.1-1.5; (28) session 107, The Lantern for Bram, First Iron, Old Cinderhide and The Ash on the Ridge, loot tiers; (29) session 108, Act 2 (2.1-2.4 and The Thaw); (30) session 109, Iron Under Ice, Bark That Won't Burn, the Sundial, the Red Stag.

**Evan's hand playtest of `claude/astra-environment-v2` (2026-12-21) and the fix pass after it (same branch).** Results: 1440p checks skipped for now (he can't run 1440p), so every "1440p frame time" item below stays open. Approved: fights overall, the Husk's reach, the Seer's orb, the near/far mesh swap (no popping or texture glitches), collision and object clipping, the ground (for now), walking and running, the wing spread, sword and shield, texture colours (for now), session 103 (all of it) and session 104's note. Sessions 105-109's notes are assumed fine until he checks them; session 105's two items stay open (the "?" sometimes missing on mid-quest turn-in steps; the tracker sidebar should wrap text). Later (his wish, not built): the wing abilities (e.g. Pyre Heart) should move only the wings, with little or no body motion. For Astra: the Fighter hair looks bad from the back and below (separate hard strips with gaps showing the scalp; the materials are already double-sided, so it's the mesh). The Cragmaw slam's ground effect he asked about isn't in any of Astra's Cragmaw files; we added our own.
1. **Deaths** (Astra's five creatures): the body now drops over 0.42 s like a fall, bounces a little on landing, and the arms, legs and neck go slack toward the ground from 0.25 to 0.8 s (`game/enemy/looks/astra_creature.gd`). Kill each kind on flat ground and a slope: say if it still reads too stiff, or if a limb sinks into the ground. A real physics ragdoll would need Astra to rig the creatures with bones.
2. **Wings in the Recall kneel and the combat roll** (`game/player/wing_ground.gd`): each frame the wing is swung up just enough to stay 4 cm above the floor (`[body_fighter_*] wing_floor_margin`, -1 = off), and in the roll the body is lifted so the hips don't dip under. Recall and roll on flat ground, on both bodies, from the side and behind; the fix assumes a flat floor, so try a slope too.
3. **Camera at the palisade** (`game/player/player.gd`): the camera's shoulder offset now shrinks when a wall is beside you, and the arm stops before a wall behind you. Stand against the palisade, in a gate and in a corner and turn the camera all the way round. The crosshair aim still uses the full shoulder offset, so say if it drifts when you hug a wall.
4. **Cragmaw slam**: dust and a hot ring now spread on the ground 1.7 m ahead of it at the strike (1.25 s), `[astra_art] cragmaw_slam_ring` switches it off. Check it lines up with the fists and the hit.
5. **Exit errors**: quit a client and stop the server: the shutdown should no longer list leaked meshes, materials, textures or ObjectDB instances. Two causes: Astra's creature controller and its enemy look held each other, so every creature ever spawned stayed in memory with its model (a real leak during play, now fixed), and static caches are now emptied on exit (`core/static_caches.gd`).

**Old Cinderhide harder (2026-12-21, Evan: "a bit too easy", soloed "with basically nothing equipped"; needs its hand check).** All numbers in `data/enemy_cinderhide.cfg` (server restart only), kept under the Rime Warden's.
1. **Slam**: 340 damage (was 300), half of it goes through a raised guard (`guard_damage`), 1.2 s stun and a 1.6 m launch, guarding or not. Dodge, get behind it or parry (Riposte). Say if being launched every time feels unfair.
2. **Heat** (new, `[heat]`): it burns everyone fighting it once a second, at any range; no dodge or block. 19 a second alone, twice that after 50 s, armor stops part (about 40% with a full good tier 1 set), 67% each for two players, 40% for four. Health 9500 (was 7000).
3. **Solo check**: with no armor and basic weapons it should win; with good tier 1 armor and weapons a clean solo should be possible, and a small group should win. By estimate (not played) an ungeared player lasts about 45 s and needs over 200 damage a second to finish, and a geared one about 70 s. Too hard or easy: `[heat] damage` first, then `max_health`.

**Inventory v4 (Astra, 2026-12-21, same branch):** 116 painted icons in `assets/icons/items` (the 28 from v3 unchanged, 88 new: every weapon, armour piece, wing tier, trinket, material and quest item in `data/items.cfg`), 128 px, drawn in their own colours with the rarity on the tile's frame; items without one keep the drawn glyph. Astra's 512 px masters, sheets and the three unnamed potion studies are left out. `[astra_art] item_icons` switches them off.
1. **Every tile**: bag, equipment, loot, trade, forge and quest rewards; Astra asks to check the silver staves on light backgrounds and the wing tiers at small sizes (the forge's 22 px resource tiles).

**Astra's bosses and Wilds v4 (2026-12-21, same branch):** Old Cinderhide v1 (`assets/enemies/cinderhide`) and the Rime Warden v1 (`assets/enemies/rime_warden`) replace their code-built Cragmaw looks; Ashvale Wilds v4 replaces the tree, grass, flower and reed models (lighter close pines and broadleaves; granite near models unchanged) and adds Astra's straw drifts in the grass and calmer grass tips to `game/maps/wilds.gdshader`. Drawing only: hitboxes, attack timing (Cinderhide 1.3/0.15/1.0 s, Rime 1.4/0.15/1.0 s, both match Astra's clips), AI, zones, shields and phases are the server's as before. Client-side cues: Cinderhide's ember trails start when its health first drops to half in a fight and land on the three nearest Thornlings; the Rime Warden raises its hand and drops its ice shard for the frost ring (the game's own ring and nova circles still draw; Astra's copies are hidden), and shows a dome and a beam to the nearest Gloamwarden while the Rime Shield status is on. `[astra_art] cinderhide` / `rime_warden` switch them off. Not added: Astra's optional verge and harvest-clearing grass sizing (`verge.gd`). Inventory v4 came later as a smaller zip (block above). 2085 tests pass.
1. **Both bosses' slam**: the floor warning (Cinderhide's cracked plate, Rime's red cone) and the fists landing line up with the hit; both are new ground warnings beside the red tint. Say if they read as too much.
2. **Cinderhide at half health**: the ember trails toward its Thornlings, and the pine and hands during the wind-up.
3. **Rime Warden**: the shard falling into the frost ring, the nova charge, the shield dome and beam while a Gloamwarden lives, and the dome shattering when the last one dies.
4. **Nameplates and far swaps**: nameplates above both (5.2 m and 5.3 m); far models past 33 m (Cinderhide) and 28 m (Rime); frame rate in the fight with effects.
5. **Wilds v4**: the straw-coloured drifts in the grass, pine density, flowers lost on the far swap.

**Astra's six packages for the playtest (2026-12-21, same branch):** Husk v2 (new face and clothes, `assets/enemies/husk/Husk.glb`), Enemy LOD v2 (Husk and Cinder Seer far models, `assets/enemies/lod/`), Gloamwarden v1 (the existing `warden` enemy now drawn with Astra's model, `assets/enemies/gloamwarden/`), Harvest v1 (all nine wood/ore/fiber nodes, tiers 1-3, with cut and far models, `assets/environment/harvest/`), Ashvale Wilds v3 (trees, grass and flowers; rocks unchanged) and Inventory v3 (28 item icons, `assets/icons/items/`, 128 px; Astra's 512 px masters left out). Drawing only: colliders, hit boxes, damage timing, server behaviour, the denser Ashvale layout and every node position are unchanged. Each switches off in `[astra_art]` (`husk`, `enemy_lod`, `gloamwarden`, `harvest`, `wilds`, `item_icons`). 2085 tests pass.
1. **Husk v2**: face and clothes up close, the club's reach still matching the hit, the nameplate clearing the head.
2. **Far models**: walk away from a Husk (swaps at 18 m, back at 15 m) and a Cinder Seer (22 m, back at 19 m); watch for a pop or a colour jump.
3. **Gloamwarden** (Coldmarch camps): the staff swing lining up with the hit (wind-up 0.7 s), the raised hand when it casts its ward and frost (driven by the zone it casts, on the client), the nameplate above the ice crown. It has no far model yet.
4. **Harvest nodes**: every tier of wood, ore and fiber in Ashvale and beyond: the gather prompt, the cut look once a node is used up and its return, the far swap (26 m, fiber 15 m) and the motes on wood. The ore rock is about 2 m wide against a 0.85 m collider, so say if you can walk into its edges; trees are 4.8 m tall.
5. **Wilds v3**: trees, grass and flowers in the denser forests: shimmer, the far swap, and frame rate in the thickest stands.
6. **Icons**: bag, loot, trade, forge and quest tiles for the 28 items with art; the other items keep the drawn glyphs.

**Fighter hair v4.2 (Astra, 2026-12-21, same branch):** Astra's answer to the hair from the back and below. Only the Hair surface changed in the four `assets/characters/fighter_v4/Fighter_*.glb` (rear caps and the female's bun are now closed shells weighted to the head bone; front locks unchanged; skeleton, animations, materials, wings and textures unchanged; triangles female 82,964 → 83,318, male 79,236 → 79,300, LODs within 103). Rendered from behind, below and the side: the scalp no longer shows through on either body. The new rear reads darker than the copper front locks on the female (Astra's own renders show the same).
1. **Both bodies from behind and below**: in the roll, block, heavy wind-up and Recall kneel, look for the front locks lifting off the new rear cap or the cap passing through the crest or collar, and say if the female's dark back and copper front look like one hairstyle.
2. **The 15 m near/far swap**: walk away from another player; the far model's hair should not pop or change shape.

**Denser Ashvale (Evan, 2026-12-21, same branch): open grassland, groves and a few forests from `GroundCover` (`data/regions.cfg [region_ashvale]` forest_share 0.17, grove_share 0.5, trees/rocks/plants per hectare), 938 → 2,875 trees and 311 → 394 rocks in Ashvale; Astra's Wilds v2 grass clumps, daisies and amber flowers (thickest in the open) and reeds round the ponds (`[astra_art] plants`, `[decor] plant_*`); 36 new tier 1 nodes in `ashvale.tscn` (Wood12-29 in groves and forests, Ore11-18 in forests, Fiber11-20 in grassland). The zone rule and the plan for Coldmarch and Sunfall Vale are in `design/world.md`.**
1. **1440p frame time**: in a forest, a grove and the plaza with `--perf-log`, once as is and once with `--tune=regions/region_ashvale/forest_share=` removed (or compare with the previous build) and once with `--tune=graphics/astra_art/plants=false`. Astra warns that dense stands of its leaf cutouts cost more on the GPU. In the cloud: +8 to +41 draw calls per view, primitives +5 to +8%.
2. **Walk it**: through a forest and a grove: can you get through, does the camera fight the trunks, and do the open patches read as grassland? Say if it's still too open or now too thick (the numbers are per hectare in regions.cfg).
3. **New nodes**: the 18 wood nodes among trees, 8 ore in the forests, 10 fiber in the grassland: easy to find, none on a slope or blocked by trunks.
4. **Enemies**: chases and returns through the new trees (server navmesh polygons 35k → 62k, bake 3.8 → 4.6 s at startup); watch for enemies getting stuck or giving up on long paths.
5. **Plants**: the flowers and clumps from 55 m in (they fade in), and the reeds at Mirror Lake and the ponds.

**Astra's Ashvale environment, first pass (thread, 2026-12-20, branch `claude/astra-environment-v2` from `claude/astra-fighters`): Ashvale Hold v2 (palisade, gates, stalls, braziers in `assets/environment/ashvale_hold/`), Wilds v2 trees and rocks (`assets/environment/wilds/`, shader `game/maps/wilds.gdshader`) and Cragmaw v3 (`assets/enemies/cragmaw/`). Drawing only: every collider is the code-built one as before. Each kit switches off in `data/graphics.cfg [astra_art]` (`hold`, `wilds`, `cragmaw`). Same day, second pass: Cragmaw v4 and Hold v3 (phoenix plaques, gables, braces) replace those files (same fit and script), and Astra's Terrain v3 ground pass is in `game/maps/terrain.gdshader` (ragged roads, pebbles, plaza setts with moss; only inside the Ashvale region of `data/regions.cfg`, fading in over `[astra_art] terrain_fade` = 35 m; `[astra_art] terrain` switches it off).**
1. **1440p frame time, before and after**: on High, stand on the plaza, at the west thicket and at Crag Ridge with `--perf-log`, once as is and once with `--tune=graphics/astra_art/hold=false --tune=graphics/astra_art/wilds=false --tune=graphics/astra_art/cragmaw=false` (server and client). In the cloud (software GL, 1600x900) draw calls stayed within +3 to +19 per view and triangles went from -18% (thicket) to +19% (market).
2. **Palisade and gates**: walk all three gates and along the wall: the model's posts should sit on the collider (measured within 1 cm), nothing to snag on that you can't see, and no gap you can see through but not walk through.
3. **Stalls and braziers**: walk under and around both stalls (west green, east blue) and the town brazier; the collider is the old box, so say if a corner of the new awning or bowl pokes outside where you stop.
4. **Trees and rocks near/far**: trees swap to the detailed model inside 45 m, rocks inside 23 m (3 m margin so they don't flicker). Run through a forest and say if the swap pops, and whether the region colours (Sunfall, Frostfang, Rimewood) still read on the leaves.
6. **Ground (Terrain v3)**: the plaza setts and their mossy edge, the roads' ragged edges and pebbles, bare patches in the meadows. Pan the camera over the plaza from a distance (Astra flags possible shimmer in the stone joints), check where grass tufts stand on the new bare patches, and that the pass fades out toward Coldmarch at the region's north edge. Compare 1440p frame time with `--tune=graphics/astra_art/terrain=false` on the meadow, where it samples extra soil.
5. **Cragmaw**: idle, walk, chase, return and the slam (wind-up 1.2 s glows in the fists, strike at 1.2 to 1.35 s, recovery), over the network from another player's view, the hit flash and the death. Its name label sits higher (4.2 m). Cinderhide and the Rime Warden still use the code-built golem.

**Astra's Ashvale VI creatures (thread, 2026-12-21, same branch `claude/astra-environment-v2`): the Husk (Lost Firehawk), Cinder Seer, Emberhart v2 and Thornling in `assets/enemies/<kind>/`, and far meshes for the Cragmaw, Emberhart and Thornling in `assets/enemies/lod/`. Drawing only: hit boxes, AI, movement, damage timing and the Seer's real orb are the server's as before. Switches in `data/graphics.cfg [astra_art]`: `husk`, `cinder_seer`, `emberhart`, `thornling`, `enemy_lod`, `seer_orb_light`.**
1. **1440p frame time, before and after**: on the plaza with a mixed pack in view (all five kinds), with `--perf-log`, once as is and once with `--tune=graphics/astra_art/husk=false --tune=graphics/astra_art/cinder_seer=false --tune=graphics/astra_art/emberhart=false --tune=graphics/astra_art/thornling=false --tune=graphics/astra_art/cragmaw=false --tune=graphics/astra_art/enemy_lod=false` (server and client). Also once with only `enemy_lod=false`, from about 30 m. Note VRAM in your GPU overlay too: the far meshes carry their own copies of the textures.
2. **Fight each kind with a Fighter, blocking, dodging and moving across the far-mesh lines** (Cragmaw 26/23 m, Emberhart 22/19 m, Thornling 16/13 m, from the camera): say if the swap pops, and whether the red wind-up, hit flash, fade, shadows and attack still read on both sides of the line. Astra wanted a normal-speed clip of this from your PC; the cloud clip (`creatures_distance_sweep.mp4`) is slowed by the software renderer.
3. **Husk's reach**: stand at the very edge of its 2 m swing. The club reaches 2.00 m forward at 0.73 to 0.80 s, but the hit can land from 0.60 s while the club is still coming down (same as the old club). Say if a hit at the edge looks unfair, including while it turns.
4. **Cinder Seer's orb**: the real orb leaves at 0.8 s from 1.4 m up and 0.6 m ahead; the held orb shrinks out by 0.9 s, so for about 0.1 s both show, the held one 0.2 to 0.5 m behind. Watch two Seers cast, get interrupted and back away, and try `--tune=graphics/astra_art/seer_orb_light=false` (the lamp off).
5. **Emberhart and Thornling deaths**: both now lie on their side around the chest. Check nothing sinks into slopes. The Emberhart's name label is higher (3.7 m) because the rear pose reaches 3.5 m.

**Astra's Fighters, handoff v4, pose fix v4.1, Wing FX v1-v2 and the crest (thread, 2026-12-20, same branch `claude/astra-fighters`). v4 replaces v3's files (`assets/characters/fighter_v4/`), the wing effect is in `assets/characters/wing_fx/`. v3's checks below still apply except where these replace them:**
1. **Feet and knees**: walk, run and the light attack, close up. The fix now bends the knee and keeps the foot flat instead of tipping it: watch for knees snapping or the foot sliding at push-off, and on slopes or stairs (the fix assumes a flat floor).
2. **Heavy attack**: the sword hand turns up during the wind-up (0.43 to 1.55 s of the clip) so the blade clears the folded wings. Check the swing still lines up with when the hit lands, with lock-on, and with wings partly or fully out.
3. **Wing effect**: start a client with `--wing-fx=3`, then `--wing-fx=5`: every Fighter's wings glow (tier 5 pulses toward the tips while spread). Without the flag, wear Cinder, Gloaming or Kindled Plumes: your own wings show tier 1, 2 or 3 (other players still see plain wings). Check the glow in Forward+ at day and night, past 15 m (no pulse there), during a fade and a hit (Wing FX v2: the glow fades and flashes with the body) and the cost with six Fighters spread.
4. **Wings on the light attack's spin**: Astra's v4 wing steadying held the wing roots at the skeleton's rest angle, so as the torso spins (up to 165 degrees) the wings came up to 130 degrees and 16 cm off the back. Astra's pose fix v4.1 now takes that angle and place relative to the chest (the same change we had made; Wing FX v2's OptionalSpin was not used, it only helped when a spin weight was passed); check light attacks, rolls and turns from behind.
6. **Crest (female)**: the head crest Evan picked: check it from the front and side in run, rolls and the heavy attack, through a hit flash and a fade, and past 15 m (it stays on).
5. **Shield back and braid**: block from behind (wood back with fittings now); the light attack from behind on the female (the braid is pinned high).

**Astra's Fighters, handoff v3 (thread, 2026-12-20, same branch `claude/astra-fighters`). v3 replaces v2's files (`assets/characters/fighter_v3/`, one shared `Textures/`): 8 body surfaces plus a separate `Wings` mesh, revised silhouettes, and Astra's two scripts, `fighter_wings.gd` (finds, prepares and poses the wings) and `fighter_pose.gd` (each frame: wing roots follow the back, and on grounded clips the feet are turned up to 33 degrees and lifted up to 12 cm so they never sink; `contact_points.json` beside it, now in the export). New `[body_fighter_*]` keys `wing_helper`, `pose_helper`, `female`. Body and wings swap to the far model together at 15 m. v2's checks 2 and 4 and v1's 1, 2, 5 and 7 still apply; these replace v2's 1 and 3:**
1. **Feet and ankles:** the talons no longer sink on any frame (measured every frame at 120 Hz on walk, run, strafes, both attacks, block, mining). Watch the feet at walk push-off and the light attack's back foot: the ankle turns up to 33 degrees and the foot lifts up to 7 cm there. Say whether it reads as a natural tiptoe or a bent, stretched ankle, and whether anything pops when an attack starts while running.
2. **Rolls, jumps, death, Recall kneel and herb picking** get no foot fix: the feet should look as before there.
3. **Wings:** folded on the back, they stay on through attacks, blocks and rolls; spread (a Wing ability, Rebirth, the air-jump flap) they open level and even on both sides. Watch fast turns and rolls for wings twisting off the back, and the sword's wind-up on the heavy attack (in the renders the blade passes through the folded wing).
4. **Braid:** on the Female Fighter, the braid lies over the folded wings; in the light attack its end seems to sink into the feathers. Say if it shows from the normal camera.
5. **1440p performance** (as v2's check 4): in the cloud, each close Fighter now costs about 70 draw calls (v2: 115, Y Bot: 35) and Astra's per-frame script about 0.05 ms per Fighter on this CPU.

**Astra's Fighters, handoff v2 (thread, 2026-12-20, same branch `claude/astra-fighters`). v2 replaces v1's files: bodies, LOD1 bodies and weapons in `assets/characters/fighter_v2/` with one shared `Textures/` folder (13 PNGs, no copies); the 18 mm `y_offset` is gone (a "Ground" bone in the skeleton does it); the wings are blend shapes on the one body mesh `Firehawk`; `[body_fighter_*]` gains `lod1_model`, `lod_distance` (15 m) and `lod_hysteresis` (1.5 m). v1's checks 1, 2, 4, 5 and 7 below still apply on v2; these replace 3, 6 and 8:**
1. **Feet:** standing, blocking and idling, the talons touch the ground (measured within 6 mm of it). Walking, running and during the light attack chain they dip up to 4-9 cm below it at push-off (the Y Bot doesn't). Say how visible that is from the normal camera.
2. **LOD switch:** have a second player (or bot) walk away from you: at about 16.5 m their body swaps to the lighter model and back at about 13.5 m. Look for a pop in the silhouette, wings or colours at the swap, and whether 15 m feels right (`--tune=graphics/body_fighter_male/lod_distance=20`).
3. **Wings:** folded on the back at rest; a Wing ability, Rebirth and the air-jump flap spread them (they lift in an arc first, then open) and fold back. From behind at full spread the left wing rises steeply while the right lies closer to flat: say whether that matches Astra's pose or looks off.
4. **1440p performance:** fullscreen 2560×1440, your usual settings, 4+ Fighters in view on the plaza (`run_local_test.ps1` plus bots, or friends), client launched with `--disable-vsync -- --connect --perf-log`; read `SUMMARY perf` (target `avg_ms` under 16.7) and compare with the same scene with `--tune=graphics/character/class_bodies=false` (all Y Bots). Then the same with the Fighters 20+ m away (LOD1). In the cloud (software OpenGL, not comparable to your GPU) six near Fighters drew 1044 draw calls and 3.1M primitives against 564 and 1.4M for six Y Bots; at 27 m (LOD1) 768 and 1.2M.

**Astra's Fighters, handoff v1 (thread, 2026-12-20, branch `claude/astra-fighters`, on `claude/astra-own-materials`). Male and female Fighter bodies with their own textures and wings, the Iron Broadsword and Iron Shield; switches in `data/graphics.cfg [character]` (`class_bodies`, `sword_model`, `shield_model`) and `[body_fighter_male]`/`[body_fighter_female]`:**
1. **Pick a body:** Create shows a new Body picker (Male/Female). Make one Fighter of each: each is drawn with Astra's model and textures; the list shows "Male"/"Female". Characters made before today show as Male Fighters. A Mage (or any class without a body yet) still shows the Y Bot. NPCs and the Ember Double stay the Y Bot.
2. **Two players:** `run_local_test.ps1` and a second window (or a friend) with one Male and one Female: each sees the other's body.
3. **Feet:** at idle, run and block the talons touch the ground (`y_offset=-0.018`; say "floating" or "sinking" and how much).
4. **Every move on both bodies:** walk, run, strafe, roll, jumps, light and heavy chains, each ability, block, stagger, death, Recall kneel, gathering. Look for twisted limbs, hair, wings or cloth passing through the body.
5. **Sword and shield:** the blade comes straight out of the fist, the shield sits on the left forearm facing out and covers the front when blocking; thrusts point the blade ahead. All classes that hold the sword and shield now use Astra's models, the Y Bot too.
6. **Wings:** always on the back, folded; spread during a Wing ability, Rebirth and the air-jump flap, then fold back. The old orange box wings no longer appear on Fighters (they still do on the Y Bot).
7. **Colours:** hit flash, parry, i-frames, armour shine, death grey and the distance fade tint Astra's textures (as with own_materials above).
8. **1440p performance:** fullscreen at 2560×1440 on your usual settings, with 2-4 Fighters in view on the plaza: launch the client with `--disable-vsync -- --connect --perf-log` and read the `SUMMARY perf` line (Astra's target: `avg_ms` under 16.7). Also try a Fighter-free run for comparison.

- **Decisions needed from Evan (Fighters)** (`data/graphics.cfg`; say "keep" or what to change):
  - **Body choice per character** (stored in the database, picked on Create, can't be changed later): keep, or allow changing it?
  - **Class change mid-session** keeps the body picked when you entered the world (it updates on the next login): fine for the playtest?
  - **Iron sword and shield for every class and body** that holds a sword and shield (Y Bot included): keep, or Fighters only?
  - **Wings fold flat to 0 at rest** (Astra's "V6 folded"); Astra's 0.68 s Deploy timing isn't used, the wings follow the game's own Wing timing. Keep?

**Astra models keep their own textures (thread, 2026-12-20, branch `claude/astra-own-materials`, one commit on session 109's `claude/scheduled-2026-12-20-1210`). New switch `data/graphics.cfg [character] own_materials` (default false) and `model` (the body's file):**
1. **Off (default):** nothing looks different from session 109: you blue, the other player red, NPCs in their tints, the Ember Double glowing.
2. **On with the Y Bot** (`run_local_test.ps1 -Tune 'graphics/character/own_materials=true'`): both players show Mixamo's own light blue-grey with darker joints (no blue/red). Get hit (red flash), parry (parry colour), dodge (invulnerable colour), a hyper-armour attack (tint and shine), die (grey) and Rebirth (glow): each tints the body. Walk ~25 m away and back: the other player fades out and in with no hitch. As Assassin, Veiled: faint. Mage's Ember Double still glows see-through. NPCs show the plain textures.
3. **Astra's first model, once you have it:** put the .glb in `assets/characters/<name>/`, set `model="res://assets/characters/<name>/<file>.glb"` and `own_materials=true`. Check it faces the way you move (it must face +Z like Mixamo's; if backwards, tell me and I'll add a turn setting), its height next to an NPC, that every clip plays (bones named like Mixamo's), and that weapons sit in its hands. If the path is wrong the game logs an error and draws the Y Bot.

- **Decisions needed from Evan (Astra textures)** (`data/graphics.cfg [character]`, `game/player/character_model.gd`; say "keep" or what to change):
  - **Hit and status colours on textures** multiply the texture (a red flash on dark armour is a darker red). Keep, or a glow added on top instead?
  - **You vs other players:** with textures you're no longer blue and others red (name plates still show). Keep, or a coloured ring under each player?
  - **NPCs** show the model's textures untinted (all look alike until they get their own models). Keep, or tint them by their `npcs.cfg` colour?

**Session 109 (branch `claude/scheduled-2026-12-20-1210`, stacked on session 108's `claude/scheduled-2026-12-20-0610`; §3 Q6, side and tradeskill quests). On Ashvale (raise skills quickly with `--tune=testing/tradeskills/join_xp=...` or by gathering):**
1. **Iron Under Ice (Tovin → Sela):** below Mining 20 Tovin shows no "!" and says a new Coldmarch hint line; at Mining 20 and level 15 the "!" appears without a relog. Taking it gives "Tovin's Letter to Sela" (letter icon, can't be discarded; abandoning removes it). Talk to Sela: the letter goes, a sense arc points at Frostgate (−165, −262). Kill Frostgate's Gloamwarden and 3 Husks (other camps' don't count); mine 12 Gloomsteel; smelt 4 ingots at any Forge; hand in with fewer than 4 ingots (refused, "needs 4 ...") then with 4: the ingots go, feed "+600 Mining XP", "+400 Smelting XP" (each with character XP), a Rare tier 2 weapon at GS 215 of the weapon you hold. J lists both skill XP lines and the weapon line.
2. **Bark That Won't Burn (Tovin → Hollis):** the same with Logging 20, "Tovin's Note to Hollis", the Rimewood camp (−250, −315: its Gloamwarden and 3 Thornlings), 12 Frostbark, 4 Frostbark Planks. With The Last Signal active too, talking to Hollis handles both cleanly. Bonus: First Iron now also gives 150 Smelting + 300 Weaponforging XP, The Last Signal 300 Logging, The Stopped Harvest 150 Harvesting.
3. **The Sundial's Long Shadow (Elder Wyn, level 15, Harvesting 20 for Silkreed):** reach the Harvest Sundial (within 12 m); kill 5 Husks at Sunfall Fields (172, −334) and 3 at the Millrace (190, −488); gather 10 Silkreed; the "Harvest Sheaf" recipe shows at Lanternford's Forge only while the quest is under way; at step 4 "[F] Light a Harvest Flame at Lanternford's brazier" (north side). Die or Recall carrying the flame: feed "The Harvest Flame went out...", the brazier works again. At the dial's north foot "[F] Lay the harvest offering ..." takes both and starts the defence: Cinder Seers GS 250 (2 at 0 s, 2 at 25 s, 1 at 45 s), the tracker counts "52 s to hold". Step past ~12 m: "return within N s!", fails after 5 s; restart at the foot. Win: the Seers vanish, no loot or XP from them; hand in to Wyn: 1200 XP, 300 Harvesting XP, a Rare tier 2 weapon of the kind you hold, GS 240. Corrections stay 0; the Seers' labels read GS 250.
4. **Follow the Red Stag (Tovin, after The Waking Core):** walk out of the west gate to the meadow south-west of town (−72, 150, east of Willow Pond): a sense arc, four red deer ("Emberhart"). Within ~12 m the herd bolts; you can't catch one on open ground. Chase one toward the south hills or ~30 m: it turns, rears glowing red (the windup), charge-kicks with a short knockback (try block and dodge). Run off past ~28 m: it calms and walks home. Kill one, F on the body: "[F] Skin Emberhart", a kneel lock, Emberhart Hide, "+Skinning XP"; F again doesn't offer it; moving or a hit cancels; in a party both can skin the same body once. After 3 kills + 3 hides, craft Cured Leather (Tanning, 3 hides) at the Forge; hand in to Tovin: 300 XP, 200 Skinning XP, 3 Cured Leather. The Strapped Padded rows are greyed ("Learned in the quest Follow the Red Stag.") before, craftable after. Watch for deer stuck on slopes or in the pond, and how fleeing harts look on the minimap. The P panel shows 10 skills (Skinning, Tanning).

- **Decisions needed from Evan (session 109)** (values in `data/quests.cfg`, `data/npcs.cfg`, `data/items.cfg`, `data/recipes.cfg`, `data/interactables.cfg`, `data/enemy_hart.cfg`, `data/tradeskills.cfg`; say "keep" or what to change):
  - **Class weapon rewards** follow the weapon held at the hand-in (a Ranger holding a longbow gets the Frostbark Longbow, not Gloomsteel). Keep, use the class's first weapon, or prefer the quest's material where the class has one?
  - **Bark That Won't Burn:** offered by Tovin with a note for Hollis (default), or by Hollis at the Watch with no letter (design 2.1)?
  - **Iron Under Ice / Bark:** level 15 needed besides the skill 20 (or 10, or none)? "Clear the camp" = its Gloamwarden + 3 campmates (or the Gloamwarden alone)? Any Forge counts for smelting (or only the Watch's, a new station filter)? The design's "gather lock that reads a quest flag" is not built (you said tier 2 nodes are locked by level only): keep it out?
  - **Tradeskill XP on earlier quests:** First Iron, The Last Signal and The Stopped Harvest now give their design's tradeskill XP (plus 0.6× character XP). Keep?
  - **Sundial:** needs only level 15 (or The Stopped Harvest first)? Hand in to Wyn (or complete at the dial when won)? 8 Husks split 5 Fields (GS 205) + 3 Millrace (GS 260), or all at Fields, or a new camp by the dial? Waves 2/2/1 Seers at GS 250 over 60 s, 12 m radius, 5 s leave grace (or lighter)? Everyone inside at the end gets credit, defeated ones too? The flame goes out on any defeat, even one followed by a Rebirth? The lit brazier at the dial as a spawn shrine isn't built (a world change): build it?
  - **Red Stag:** flee radius 30 m, flee speed 7.5 m/s (players 6), cornered after 2 m gained in 1 s or within 3 m: keep, easier (20 m) or harder (40 m)? Strapped Padded locked until the quest is done (or open to all)? Kill 3 and skin 3 in one step (or two steps)? 4 Emberharts at (−72, 150)? Tanning as its own skill (or Cured Leather under Spinning)? Requires The Waking Core (or First Iron, or nothing)? No Skinning Knife (no tool items: anyone can skin): keep?

**Session 108 (branch `claude/scheduled-2026-12-20-0610`, stacked on session 107's `claude/scheduled-2026-12-17-1210`; §3 Q6, Act 2). Finish The Ash on the Ridge first (or use a character that has), reach level 15 (Act 2 quests need it), on Ashvale:**
1. **2.1 The Last Signal (Oren at the west shrine):** reach the North Pass (20, -200); kill 5 Thornlings of the pass camp (50, -295; only 3 there, so you fight through a 12 s respawn); talk to Sela at Coldmarch Watch (-50, -290), then Hollis at the brazier; gather 10 Frostbark (needs Logging 20); talk to Hollis holding them (he takes them); hand in to Sela: 900 XP, 200 mastery. Oren doesn't walk with you (no escort).
2. **2.2 Shards of the Ward (Sela):** kill 4 Gloamwardens anywhere (Frostgate, Rimewood, a new one in the Hoarstone circle (-150, -395), Millrace); each drops a Ward Shard; talk to Oren at the Watch (-40, -281) with 4 (he keeps them); hand in to Oren: 1200 XP, 400 mastery, Rare Ringmail Coif GS 225.
3. **2.3 The Pull at Frostfang (Oren at the Watch):** taking it puts 1 Ward Shard in the bag. Stand inside the Frostfang Stones (5, -335) holding it. Then look at the minimap rim: two arcs, one toward the Divide ruins (40, -455), one toward Rime Hollow; each goes cold blue → warm orange, wider and pulsing faster as you face it and walk closer (also round your arrow on the M map). Does it read as "warmer/colder"? Reach the ruins, kill the 2 Seers, F on "the Seers' cart" (a crate and a barrel stand in for it; 3 s kneel) for an Ash-grey Sheaf, deliver it to Sela, hand in: 1400 XP, 450 mastery.
4. **2.4 The Stopped Harvest (Tamsin at Lanternford's ford, (274.5, -270)):** kill 6 Sunfall Fields Husks (172, -334), Ember Sheaves drop (75%, need 4); F on the Harvest Sundial's calendar (south of the dial); talk to Elder Wyn (246, -303); deliver the sheaves to Tamsin; hand in: 1600 XP, 550 mastery, Rare Wayfarer Breeches GS 240.
5. **The Thaw (Sela; the Rime Warden boss):** talk to Oren; follow the sense arc down the Rime Road to Rime Hollow; the Rime Warden stands on a shelf west of the hollow (-296, -514) with two Gloamwardens (GS 290). Hit it first: every hit reads "Shielded", health doesn't move, "Rime Shield" under its health and a pale blue ring, no stagger or knockback. Kill both Gloamwardens: the ring pops, feed "The Rime Warden's shield shatters!". Then: a filling circle under you every ~6 s (step out or 180 damage + Chilled), a nova if you crowd it, a guard-breaking cone slam. Kill it: 2 drops + a Frozen Heartcore: "Heavy Cold" in your status row, you walk at 75%, corrections stay 0, relog keeps it. F at the Frostfang Stones ("Lay the heartcore in"): Heavy Cold goes, a Thawed Coal arrives; deliver it to Hollis; hand in to Sela: 3000 XP, 800 mastery, Epic Ringmail Hauberk GS 290, feed "Tier 3 gear can now drop for you." Also: leash it (run 22 m+) after killing the wardens; once they respawn (20 s) it's shielded again.
6. **Every quest:** "!"/"?" marks move along the chain, J and the tracker follow each step, a relog mid-quest keeps the step and the quest items.

- **Decisions needed from Evan (session 108)** (values in `data/quests.cfg`, `data/npcs.cfg`, `data/items.cfg`, `data/enemy_rime_warden.cfg`, `data/minimap.cfg [sense]`, `data/zones.cfg`, `data/status_effects.cfg`; say "keep" or what to change):
  - **Act 2's minimum level:** 15 on every Act 2 quest (Coldmarch's recommended level), or 1 like Act 1?
  - **Escorts:** Oren following you (2.1, 2.3) and Tamsin walking the fields at dusk (2.4) aren't built; Oren just stands at the Watch. Build NPCs who walk with you next, or keep them standing?
  - **2.1:** turn-in Sela (or Hollis/Oren)? 5 Thornling kills from a 3-Thornling camp (or 3, or add 2 markers)? Feeding the fire = handing 10 Frostbark Logs to Hollis (or an interact at the brazier)? Frostbark needs Logging 20 (or any logging gather)?
  - **2.2:** any 4 Gloamwardens count, Millrace in Sunfall too (or only Coldmarch's camps)? The new Hoarstone Gloamwarden at GS 235 (or 240)?
  - **2.3:** Oren gives the Ward Shard as you take 2.3 and it stays in the bag after (or 2.2 leaves one, or the hand-in takes it)? "At the Divide ruins" = within 18 m? Crate + barrel for the cart, or a cart prop kind later?
  - **Sense arcs:** cold at 150° off, fully warm within 25 m, cold past 450 m, 60% facing / 40% distance; one look for both pulls. Keep, or should the "cold trap" pull look different?
  - **2.4:** sheaves drop from the Husks at 75% (or cart interactables as in the design)?
  - **The Thaw:** named "The Thaw" (or "What the Winter Hides")? 3000 XP (design: 2400 for 2.5, 6000 for The Thaw)? The 3-ward-camp step is left to 2.2. A coal handed to Hollis (or an interact at the brazier)?
  - **Boss shield:** stays broken for the rest of a fight even when the wardens respawn, re-arms once the boss is idle again; hitting a shielded boss gives threat but no damage, kill credit, Ember or statuses. Keep?
  - **Rime Warden:** 10,000 health, 380 slam (120° × 4.6 m), frost rings every 6 s at the target (180 + Chilled), nova at 3.5 m, 240 s respawn, 900 XP / 500 mastery, 2 drops, on a shelf ~42 m west of the hollow's Cragmaws (or in the hollow, replacing them)?
  - **Heavy Cold:** 75% walking speed while carrying the heartcore. Keep? Should Recall be refused while carrying it (allowed now)?
  - **Rewards and names:** generic items stand in for the design's named ones (Watch Ringmail Helm = Rare Ringmail Coif GS 225, Fordwell's Wading Leggings = Rare Wayfarer Breeches GS 240, Rimebright's Coat = Epic Ringmail Hauberk GS 290); no tradeskill XP rewards (2.1's Logging, 2.4's Harvesting). Add named items / a tradeskill XP reward key? Tamsin, Wyn, Sela, Hollis lines and every quest text OK?

**Session 107 (branch `claude/scheduled-2026-12-17-1210`, stacked on session 106's `claude/scheduled-2026-12-17-0609`; §3 Q6). On Ashvale:**
1. **The Lantern for Bram (side):** after "The Waking Core", Hesta Furrowell (new NPC, inside the
   east gate at (29, 100)) shows "!". Accept; talk to Maera; reach the east Husk camp (55, 66).
   An extra Husk there is labelled "Bram's Husk  GS 130" (the others still "Husk"); ordinary Husks
   don't count. Killing it gives Bram's Lantern (a quest item). At the plaza brazier the prompt
   reads "[F] Light Bram's Lantern at the great brazier" (kneel). Talk to Hesta: the lantern
   leaves the bag; "Complete" gives 400 XP and a Rare Padded Jerkin GS 130. In a party, a partner
   who hit Bram's Husk gets credit and a lantern too.
2. **First Iron (tradeskill):** Tovin offers it; accepting ticks "Talk to Tovin" at once and puts
   2 Pine Planks + 1 Thistle Linen in the bag. Mine 18 ore, smelt 6 Rustvein Ingots (one batch or
   several), forge any tier 1 weapon (armor or a refine doesn't count), hand in to Tovin: 300 XP,
   Rare Padded Jerkin GS 120. With "Ore for the Forge" active too, both count the same work.
3. **Old Cinderhide (boss) and The Ash on the Ridge (zone final):** after "The Cold Clasp" Maera
   offers it. Kill Cragmaws in the hollow (-116, -121) for an Ember Shard (75%), show it to Oren.
   Old Cinderhide stands at (4, -152) on the north ridge on its own flat: bigger than a Cragmaw,
   ash-dark with glowing seams, "Old Cinderhide GS 195". Its slam (110° cone, 4.4 m) breaks a
   raised guard and knocks you back. At half health 3 Thornlings (GS 185) appear round it with a
   feed line; they give no loot or XP. Run 24 m away: it leashes home healed and the adds vanish;
   pull it again and they come back at 50%. Kill it: 2 drops, Dimmed Feathercores in the bag (each
   party member with credit), live adds vanish. Kneel at the plaza brazier (the cores go), hand in
   to Maera: 2500 XP, 400 mastery, Epic Padded Jerkin GS 195, and the feed line "Tier 2 gear can
   now drop for you."
4. **Loot tiers by quest:** before finishing it, J shows "Tier 2 loot: complete The Ash on the
   Ridge" under the completed list. Kill tier 2 enemies in Coldmarch/Sunfall before (tier 1 gear,
   GS ≤ 199) and after (mostly tier 2). An older character with Weaponforging or Armorcraft 20+
   keeps tier 2 for that kind (server log "keeps loot tiers ..."); a new character with crafting
   20 no longer gets tier 2 drops until the quest (`--tune=loot/unlock/crafting_path=true` brings
   the old path back). Relog: nothing changes.

- **Decisions needed from Evan (session 107)** (values in `data/quests.cfg`, `data/npcs.cfg`, `data/items.cfg`, `data/enemy_cinderhide.cfg`, `data/loot.cfg`; say "keep" or what to change):
  - **Loot unlock path:** quests only (default, `[unlock] crafting_path=false`), or also crafting
    level as before? One quest opens weapons, armor and Wing Enhancements together. Older
    characters keep the tiers their crafting levels gave when this loads. Keep?
  - **Zone final quest placement:** "The Ash on the Ridge" is built as its own quest right after
    1.5 (session 105 asked whether to merge it into 1.5). Keep separate, or merge?
  - **Old Cinderhide:** (made harder 2026-12-21, see the top of §4) 7000 health, 300-damage slam, 110° × 4.4 m cone, 180 s respawn, 600 XP /
    400 mastery, always 2 drops (Common 20 / Rare 50 / Epic 25 / Legendary 5), phase at 50%:
    3 Thornlings GS 185 for 90 s with no rewards; placed 23 m from the ridge Cragmaw (a long
    chase can pull it in). Keep?
  - **Rewards and names:** Lantern for Bram Rare jerkin GS 130 (the design allows Common), First
    Iron Rare jerkin GS 120 and no mastery XP, Ash on the Ridge Epic jerkin GS 195 (existing items
    stand in for "Furrowell Cloak", "Tovin's Leather Apron" and "Cinderhide Mantle": new named
    items need a gear line at every tier). Hesta Furrowell, "Farmer of the East Fields". Keep, or
    add named reward items (and how: a new line per tier, or a one-off item outside the tier rules)?
  - **Quests and tradeskill XP:** First Iron's 150 Smelting / 300 Weaponforging XP rewards were
    skipped (quests give no tradeskill XP, a session 105 rule). Add a tradeskill XP reward key?
  - **First Iron's weapon step:** any tier 1 weapon (default) or only your class's level 1 weapon?
  - **Accepting a quest counts as talking to its giver** for that quest's own talk step. Keep?

**Session 106 (branch `claude/scheduled-2026-12-17-0609`, stacked on session 105's `claude/scheduled-2026-12-17-0009`; §3 Q5, Act 1's main chain). Start a new character on Ashvale:**
1. **1.1 The Waking Core (Maera at the plaza brazier):** take it in her dialogue. Walk to the
   great brazier: "[F] Kneel at the great brazier" shows only while the quest wants it (aim at it
   within 3 m); the kneel takes 3 s with a busy bar and the Recall kneel pose; moving, being hit
   or a dodge cancels it (a notice). Then hit the training dummy until Ember reaches 75 (the
   tracker shows the step); a Brazier Brand lands in the bag (a quest item: "Quest item" on its
   card, can't be discarded, traded or salvaged). Talk to Tovin at the Forge: the brand leaves
   the bag. Hand in to Maera: 150 XP, 50 mastery, Common Padded Leggings GS 105.
2. **1.2 Ember and Ash (Maera):** reach the west thicket (-105, 51), fight until Ember is 80, then
   step away and rest until it settles back to 50 (out of combat); then kill Thornlings for 3
   Ember-thorns (60% a kill); talk to Oren at the west shrine (the thorns go); hand in to Maera.
3. **1.3 The Husks at the West Gate (Corra at the west gate):** kill 6 Husks (any Husk: Husks have
   no camp names), kneel beside the fallen Husk at the west Husks' edge (-48, 70), kill 2 Cinder
   Seers at the stone circle; hand in to Corra (a Rare Padded Jerkin GS 120).
4. **1.4 Fall and Rise (Maera):** fall with Ember at 50+ so the Rebirth fires; once risen, Husks
   drop a Cold Feather Clasp (50% a kill); hand in to Maera (the clasp stays in the bag).
5. **1.5 The Cold Clasp (Maera):** talk to Tovin (he keeps the clasp), talk to Maera, then reach
   the north spawn shrine (25, -85); hand in to Maera (a Rare Padded Cap GS 130). Check each
   quest only appears once the one before is done, the "!"/"?" marks move along, the log (J)
   and tracker follow every step, and a relog mid-chain keeps the step, counters and the quest
   items.
6. **Gone:** the placeholder quests "First Ember" and "The West Shrine" (the chain replaces
   them); "Husks on the Road" and "Ore for the Forge" stay as side quests.

- **Decisions needed from Evan (session 106)** (values in `data/quests.cfg`, `data/interactables.cfg`, `data/items.cfg`; say "keep" or what to change):
  - **Interactables:** 3 m reach (+1 m server slack), 45° of the crosshair, a 3 s kneel in the
    Recall pose; combat doesn't block a use (being hit, moving or a stagger cancels it); no
    visual cue on the object, only the prompt while a quest wants it. Keep?
  - **Quest items:** Ember-thorn (stacks 10), Brazier Brand and Cold Feather Clasp (1 each);
    they always fit (past the bag's slots), can't be traded, salvaged or discarded while an
    unfinished quest names them, and leave the bag when that quest is abandoned. Keep?
  - **Drop chances:** Ember-thorns 60% per Thornling kill, the clasp 50% per Husk kill after the
    Rebirth. Keep?
  - **Ember objectives:** "settled" = out of combat and within 1 Ember of 50. Keep?
  - **Act 1's rewards:** "Uncommon" in the design is Rare here (the game has Common/Rare/Epic/
    Legendary): Rare Padded Jerkin GS 120 (1.3) and Rare Padded Cap GS 130 (1.5), each with a
    50% perk roll. Keep Rare, or Common?
  - **Skipped parts of the design:** 1.2's Oren walking back with you, 1.3's Oren waiting at
    the camp, 1.4's "finish the fight while your core cools" step, 1.5's lookout as a plain
    reach of the north shrine (no cut to the ridge), Old Cinderhide (waits for boss phases).
    Build NPCs that move on a quest step (see session 105's question) next, or Act 2 first?

**Session 105 (branch `claude/scheduled-2026-12-17-0009`, stacked on session 104's `claude/project-thread-atdlkw`; §3 Q1-Q4, the story and quest systems). Start a new character on Ashvale (the save gets a new `quests` column; old characters load with none):**
1. **NPCs in Ashvale Hold (Q3):** Maera Dawnplume stands by the plaza brazier (-3, 101),
   Tovin Coalhand beside the Forge (6.4, 93.2), Sergeant Corra Flintwing inside the west gate
   (-29, 110), Archivist Oren Quillsong on the west shrine's flat (-110, 8.5). Each is the Y Bot
   standing idle in its own tint with a name and role plate; they have no collider (you walk
   through them), can't be hit (off the maps since 2026-12-21; a tracked quest's NPC gets a quest mark).
   Walk up and aim at one within 4 m: "[F] Talk to <name>". At the Forge, F still opens the Forge
   unless you aim at Tovin (NPCs only count within 45° of the crosshair). The dialogue card
   (bottom centre) shows the name, role and lines; Goodbye, X, Esc, F or walking away closes it.
2. **Quest offers and hand-ins (Q3 + Q2):** an NPC with a quest to give shows an ember "!"
   over its head, one with a quest to hand in a
   gold "?". Corra offers "Husks on the Road" (kill 3 Husks) and "The West Shrine" (needs
   the first; hand it in to Oren), Tovin "Ore for the Forge" (dig 4 ore, craft an ingot, hand in
   to him), Maera "First Ember" (kill a Husk, hand in to her; NPC only). Choose "Quest: ..." to
   accept, "Complete: ..." to hand in: feed lines "Quest accepted", the counters
   ("Husks slain 2/3") and "Quest complete" with the XP and item rewards. With a full bag the
   reward waits (one notice) and completes when room frees up. These four quests are
   placeholders to try the systems; the real Act 1 chain is Q5.
3. **Quest log (J) and tracker (Q4):** J opens the log (rebindable in O → Keys, listed in F1):
   quests under way and a collapsible Completed list; the selected quest's summary, giver and
   hand-in NPC, steps (done ticked, the current one with counters, later ones "..."), rewards,
   Track, and Abandon (two clicks). The tracker at the top right shows up to 3
   tracked quests' current objectives and glows when a counter moves; untick Track to hide one
   (remembered on this PC). Check at 720p with UI scale 1.5 that it doesn't cover the minimap
   or loot feed.
4. **Saved:** leave mid-quest and log in again (and restart the server): the same quests, steps
   and counters; completed ones stay completed.
5. **Story pacing (Q1, reading only):** `design/story.md` "Pacing" and `design/quests.md`
   "Main quests by act": the five acts at 1/2/3/4/5 h, the 30 main quests placed on them, the
   act 5 twist and how many more side quests each act needs. The choices are in "Decisions
   needed from Evan (session 105)" below.

**Session 104 (branch `claude/scheduled-2026-12-16-1809`, stacked on session 103's `claude/project-thread-atdlkw`; two Known issues):**
1. **Town gates all one width:** walk out of Ashvale Hold through the east, west and north
   gates: each opening is the same width (~8 m between the posts, was 6 m east and 9 m west and
   north), centred on its road; the gate leaves still open into the town and you can't walk
   through a post. The west road now runs straight west out of the gate (its first bend moved
   6 m out). Enemies still path in and out of town through every gate.
2. **No stray corrections after joining:** join a few times (and respawn a few times) with the
   HUD's "Corrections" in view: it stays 0 right after you appear (the camera/model no longer
   glides a few cm a moment after spawning). Movement, jumping off ledges and landings feel as
   before.

- **Decisions needed from Evan (session 104)** (say "keep" or what to change):
  - Gates: every gate exactly `gate_width` (8 m, the value already in the scene) between post
    centres; the wall between gates is cut into equal ~3 m segments. Keep 8 m, or wider/narrower?
  - WestRoad's first point moved from (−34, 105) to (−40, 105) so the 4 m road clears the narrower
    west gate's posts (colour only; no heights changed). Keep?
  - **Evan's answers (2026-12-16, 5:11 PM):** "8m is good, and west road is fine": both kept as
    built (gates 8 m, WestRoad's first point at (−40, 105)).

**Session 103 (branch `claude/project-thread-atdlkw`, from main; the 2026-12-16 feedback list):**
1. **Ore veins:** Rustvein and Gloomsteel nodes show seams of ore along the stone, with a few
   glinting flecks; they read as ore from 10 m.
2. **Fiber wheat:** Thistlebrush and Silkreed nodes are a wheat-like clump of stalks that sway
   in the wind (High and Medium; still on Low).
3. **Forge tabs:** every tab of the Forge panel has the same width; long rows wrap.
4. **Forge is solid:** walk into the Forge from each side in Ashvale Hold, Coldmarch Watch and
   Lanternford: you stop at it, and F still opens it from any side.
5. **Inventory layout** at 1080p and at 720p × 1.5 UI scale: equipped cards in a left column
   with the gear totals under them, the bag on the right in up to 3 columns, no type line on
   bag cards, nothing cut off (the "Gear score" title by the filters at 720p × 1.5 was cut
   before this session too).
6. **Full map (M):** left-drag pans, right-drag does nothing, Home re-centres; the legend is
   its own window right of the map ("Party member", "Other player", "Enemy fighting",
   "Tier 2 node").
7. **Minimap drag:** Esc, zoom the minimap, left-drag it: it pans, a re-centre mark shows;
   it comes back to you after 5 s, on a click on the mark, or when you click back into the game.
8. **UI crisp at 125% and 150%** (O panel): text and checkboxes not blurry.
9. **Frenzy:** each of its 4 strikes swings (light, light 2, light, light 3), not one long pose.
10. **Juggernaut two-handed:** Halberd, Greataxe and War Hammer held in both hands in idle,
    walk and swings; hands on the handle, not through it.
11. **Pounce:** a small dust puff on landing; Backstep none.
12. **Loot feed:** kill several enemies fast: lines stay on the right, older first, the rest
    wait and show as older ones fade; nothing at the top centre.
13. **Region banner:** no "Recommended level" line in Ashvale; "15+" in Coldmarch and Sunfall
    Vale. **Recall line:** hidden while Recall is ready, "[B] Recall 3:12" during the cooldown.
14. **Mirror Lake:** the south-east shore follows the water's edge smoothly (no 4 m steps of
    sand/mud), and the foam line is softer.
15. **Wading:** the dry strip west of Mirror Lake gives no splashes or ripples.
16. **View fade:** with an empty user dir, walk toward a camp: no FPS drop as enemies fade in.
17. **Character select** (O panel footer): out of combat it goes to the character list; play
    the same character, then another; in combat it says no. With `-NoBot`, the other window
    sees you leave and come back.
18. **Rename cooldown:** rename a character, then try again: greyed with the time left
    (`--tune=accounts/rename/cooldown_days=0.001` for about 90 s); a change of case alone is
    allowed any time.

- **Decisions needed from Evan (session 103)** (values in `data/`; say "keep" or what to change):
  - Loot feed: up to 12 lines wait for room (`loot.cfg [loot_feed] max_waiting`); older ones
    show first.
  - Inventory: the equipped column is 25% of the panel, at least 240 px; the bag at most 3
    columns.
  - Forge: panel 480-960 px wide depending on the window; it collides as 4 boxes (hearth,
    anvil, trough, rack); you can still use it from 2.2 m of any side (range 3 m).
  - Minimap: back to you 5 s after the last drag (`minimap.cfg [minimap] pan_return`);
    dragging needs the mouse freed (Esc).
  - Character select: out of combat only, instant (no cast like Recall).
  - Rename: once every 7 days per character (`accounts.cfg [rename] cooldown_days`); a change
    of case alone doesn't start the wait; naming a new character doesn't either.
  - Water: foam line 0.55 (`graphics.cfg [water] foam_line_strength`); the shore's sand and
    damp bands from `[terrain_textures] shore_*`.
  - Frenzy keeps 4 strikes, swinging light, light 2, light, light 3 until a flurry clip.
  - Juggernaut grips: hand spacing per weapon in `animations.cfg [two_hand_<weapon>]`.
  - Pounce dust at 0.45 of a slam's size (`animations.cfg [landing_dust] sizes`).

**Session 97 (branch `claude/scheduled-2026-12-15-1809`, from main; Evan's 2026-12-15 feedback list):**
1. **No PvP in towns:** two players not in a party (`-NoBot`), both inside Ashvale Hold: light,
   heavy, a projectile, a debuff or knockback ability and a zone (Arrow Rain) on each other do
   nothing (no numbers, no push); "Ashvale Hold: no PvP" shows above the minimap. Past ~40 m
   from the plaza the hint goes and PvP works again. One player just outside hitting one just
   inside (and the reverse) is refused. Husks and Seers are still hit normally in town; party
   heals/buffs (Pyre Heart, Mending Beam, Sanctified Ground) still work there. Coldmarch Watch
   and Lanternford: 30 m. (`data/towns.cfg`; the smoke test turns it off for its duel.)
2. **Chop and mine:** about 4.5 s with three whole swings, the last ending as the gather
   finishes; fiber still 1.5 s; the swing speed looks as before.
3. **Recall cooldown:** recall (B), then "[B] Recall 5:00" counts down above the Z/C slots;
   log out and in: still counting (not checked by the agent); a dim "[B] Recall ready" after;
   the key follows a rebind.
4. **Bag grid:** I with a mixed bag: equal column widths; discarding or salvaging a middle item
   changes no card's width; long names end in "…" (the tooltip shows everything). The item type
   moved to the card's second line.
5. **Forge materials window:** open the Forge: "Your materials" to the right of the panel,
   Raw then Refined with counts, updating within a moment after a craft or gather; no overlap
   at your resolution.
6. **Minimap Forges:** walking north from Ashvale Hold, the Coldmarch Watch and Lanternford
   Forge icons appear only within ~150 m (pinned to the rim until within the minimap's 70 m);
   M still shows every Forge.
7. **Node icons:** M and the minimap near the Cragmaw camps or in Coldmarch: tier 2 nodes
   bigger, a blue-tinted badge, a thick ring and two pips on top; tier 1 as before; locked (grey
   "20") and depleted nodes still readable; a "Tier 2" legend entry.
8. **Region banner:** "Recommended level 1+" in Ashvale, "Recommended level 15+" entering
   Coldmarch or Sunfall Vale; no tier/GS on the banner (M still shows them).
9. **Full map pan and zoom:** M frees the mouse (a cursor); right-drag pans and stops at the
   edges; the wheel zooms toward the spot under the cursor; Home or middle click re-centres;
   right click never raises the guard while it's open; WASD still moves; M/Esc closes and the
   mouse is captured again. Left click does nothing and the camera doesn't turn while it's open.
10. **Gather node textures:** wood and ore nodes carry the same bark, leaf and stone textures as
    the nearby trees and rocks, the pine sways, resin/veins/motes still shimmer; Frostbark Firs
    (Coldmarch, Sunfall) blue-green with no snow; stump and rubble textured.
11. **The Forge:** at all three Forges (Ashvale (9, 95), Coldmarch Watch, Lanternford): a
    textured stone hearth with flickering coals under a hood and chimney, bellows, an anvil on
    a stump, a trough and a tool rack; no clipping with nearby crates/barrels/houses; F opens
    the panel from the same distance.
12. **G1b2:** on a machine with no saved setting O shows Medium (pick High, restart: stays
    High); in Sunfall Vale tree trunks are bark-brown with gold leaves; Coldmarch's firs look
    unchanged.

**Session 77 (developer's hand playtest, 2026-12-10, branch `claude/hopeful-goldberg-ipyzo6`):**
passed: water (banks, reeds, frame rate, enemies wade through: tested with the Seers'
leash raised for the run), minimap and full map (turning with the camera, 70 m range and
size, dimmed depleted nodes, labels, colours and brightness, M/Esc and I/K/P closing it),
attacking on the move (starting/stopping mid-swing, chest faces the aim, the airborne leap
pose, Crashing Leap, Diving Strike), the props in town, the gate colliders, the houses'
walls, trees and rocks (collision and colours), F1 keybinds, deleting a character, a
blocked name, the class bonus line (all six classes), progression pacing (8 Husks per
level, start points), Sapping Pulse (heal, number and rings), Mending Beam healing you
(confirmed in an earlier playtest with friends), Plumage Flash on an Updraft Ranger, and
the never-reported list: Breaker, Headsman's Verdict (512 vs 341: × 1.5), Maelstrom,
Tempest Wings' wall stun, Pyre Heart's aggro, Second Step, Ricochet, Seeker Spark's
homing, Tripwire, Smoke Bolt, Mirror Aegis. What to change: "Playtest feedback to build"
below.

**Main hand checked (developer, 2026-12-13, `0f04a1c`):** passed: standing and running
jumps, walking off a ledge, Skewer's thrust, Boomerang Axe, Crashing Leap and Meteor Drop,
the dual weapons' guard, gather node and house step collision, the camera in water, FPS,
Tripwire, lily pads, grass, combat text, Seeker Spark, the heavy on the move, Shield
Charge, the guard diagonals (good for now; may be tuned later). Still to check on main:
the rest of the small fixes (F3 Vortex at 7 m, Second Step pips, node icons; the
developer will do these in another session), Second Wind. Needs work: §4 "Playtest
feedback to build (2026-12-13, main)" below. The session 80 branch's vault clip
(crouch in the windup) wasn't on main; the developer passed it on that branch (below).

**Session 80 branch hand checked (developer, 2026-12-13, `claude/scheduled-2026-12-11-1305`):**
passed: the jump on a fresh press (as intended), the Cinder Seers' casting and movement,
the vault clip ("WAY better": the main-branch "Vault start" feedback is dropped),
Whirlwind Edge and Spinning Staves on the new spin clip. Still to check on that branch:
the stamina gear (Ferocity, Rage), Perforate's five stabs. Needs work: §4 "Playtest
feedback to build (2026-12-13, session 80 branch)" below.

**Sessions 81-82 branch hand checked (developer, 2026-12-13, `claude/scheduled-2026-12-11-1803`):**
passed: the fiber gathering clip, full map zoom, the settings panel, rebindable keys (they
hold). The chop and mine clips cut off mid swing (feedback below). Moved, not yet checked:
the Hold the Line poke (to the max-points check) and events only to who can see them (to
the next multiplayer playtest), both listed just below. Needs work: §4 "Playtest feedback
to build (2026-12-13, sessions 81-82 branch)" below.

**Session 83 branch hand checked (developer, 2026-12-13, `claude/scheduled-2026-12-12-0610`):**
passed: the square minimap, key names in notices, the rebinding leak fix, the failed-login
limit. Recall played: it needs a cast pose (feedback below); its defaults and how it looks
to a second window weren't judged. Moved, not yet checked: the login timeout (to the next
multiplayer playtest, a friend over Tailscale).

**Session 84 branch hand checked (developer, 2026-12-13, `claude/scheduled-2026-12-12-1810`):**
passed: the trade window (looks and works well), enemy tint on every part (better than
before; the developer expects to remove it eventually), the snapshot string table (nothing
looks different).

**Session 85 (`claude/scheduled-2026-12-13-1324`):** all three checks moved to the next
multiplayer playtest (below).

**For the developer's max-points session** (`data/testing.cfg [progression] full_points`
on): F3 Vortex at 7 m with Maelstrom, Second Step's pips, Second Wind (session 78 checks
below), the Hold the Line poke (session 82, below); node icons in the same session.

**For the next multiplayer playtest (with friends):** events only to who can see them
(session 82, below: players 80+ m apart, walking into a fight, a party split far apart);
the login timeout with a friend over Tailscale (session 83, below: a normal login never
trips it); session 85's three checks (below): zones seen late, drops out of props, the cap on
players and enemies per snapshot (replaced by session 87's rotation: check that instead).

**Session 96 (scheduled run, branch `claude/scheduled-2026-12-15-1210`, on top of session 95's `claude/scheduled-2026-12-15-0610`):**
- **Salvage** (I panel): open Salvage... on a gear card in the bag; the yield it shows should match what arrives (feed notice, stack counts). A Rare then a Legendary of the same item: the Legendary gives more, sometimes a second material. A Wing Enhancement gives its tier's fallback (tier 1: Thistle Linen + Rustvein Ingot). Bag at 40/40 and a Legendary weapon (two materials): "Your inventory is full.", nothing lost. Salvaging an item mid-equip (the 1 s bar) is refused. In a trade, offer a gear item then salvage it: it leaves the offer and both confirmations clear. Relog: the bag kept the result. Check weapon names on the cards aren't clipped worse (gear cards now have one "Salvage..." menu holding Salvage and Discard).
- **Gear perks**: for perk gear quickly, start the server with `--tune=perks/roll/common=1.0 --tune=perks/roll/rare=1.0 --tune=perks/roll/epic=1.0 --tune=loot/table_husk/drop_chance=1.0` and kill Husks (crafted gear rolls perks too). Look for the gold perk name on bag/equipped cards, "Perk · Name: ..." at the end of tooltips, the trade panel and the craft result window, and "Perk: ..." in the HUD gear box. Effects: Ember Ward (head) puts the Rebirth marker at 45; Forager's Eye (head) gathers ~10% faster; Splinters (chest) puts a small number on a Husk whose swing you block; Ashen Step (legs) shows a green "+N" when you dodge through a swing; Hamstringer (weapon) Slows on a melee heavy; Executioner (weapon) hits ~10% harder under 30% health; Kindling (Wing Enhancement) +5 Ember per kill. Weapon perks only while that weapon is out. Corrections must stay 0. Restart the server: perks survive in the bag and on worn gear.

**Session 95 (scheduled run, branch `claude/scheduled-2026-12-15-0610`, on top of session 94's `claude/scheduled-2026-12-15-0010`):**
- **Model textures (G1e):** no texture files yet (same as G1c). First, without them: town, forests, rocks,
  props and the palisade look exactly as before; the client log shows seven "model textures: no ..." lines once.
  Then run `tools\fetch_model_textures.ps1` (suggested ambientCG ids, unverified: Bark007, Moss002 for leaves,
  Rock023, Planks021, Plaster001, RoofingTiles006, Metal032; `assets/textures/models/SOURCES.md`) and look:
  bark on trunks and palisade logs, plank grain on timber, crates and stalls, plaster on walls, shingles on
  roofs, stone on rocks, ruins and plinths, iron on hoops and brazier bowls, all still in their region colours
  (`[model_textures] tint` 0.8); no stretching on slanted faces. Cloth, goods and fire stay plain. O → Low: plain.
- **Tree sway:** trees lean gently with the grass's gusts (same wind), trunk bases still, crowns and shadows
  moving; you still can't walk through a trunk (colliders unchanged). O → Low: still trees; Medium/High sway.
  FPS on High at 1440p in the densest forest (−357, 125) with sway and textures on. Values: `data/graphics.cfg
  [tree_sway]`.
- **SDFGI trial (G1g), the measurement only you can make:** two runs at 2560x1440 on High with Godot's
  `--disable-vsync` before `--` and `--perf-log --sdfgi=off`, then `--sdfgi=on`; stand on the town plaza
  about a minute each and close the window; compare the `SUMMARY perf` line's `avg_ms`, `avg_fps` and
  `over_16_7ms`. Keep it if "on" stays under 16.7 ms with margin. With it on, look at shade under eaves,
  house walls facing away from the sun, the palisade's shadow side: bounced colour and softer shade are good;
  light leaking through walls (try `[sdfgi] use_occlusion=true`), blotches or a flickering ground are bad. Walk
  into Coldmarch or Sunfall: the shade follows the mood smoothly. O → General: the "Global illumination
  (SDFGI)" checkbox works live on High, greyed with a hint on Medium/Low; Defaults resets it. (Here it only
  ran under software Vulkan: it built its distance field but the picture didn't visibly change, ~39% slower.)
- **Projectile impacts:** as a Ranger or Assassin against Husks at normal frame rate: a white-hot flash and
  sparks in the projectile's colour on a hit, a dust puff (plus a few sparks) on walls and ground, a small spark
  at each Ricochet bounce, nothing when Boomerang Axe or Recall knives are caught or a shot runs out. Do hits read
  at 10-25 m? Is the fireball burst too big? The first impact of a session shouldn't hitch. Shockwave into a
  wall: dust on the ground. Values: `data/projectiles.cfg [impact]`.
- **Own throw seen twice (fix):** with a high ping (a friend over Tailscale), your own short throws (Scatter
  Bolt) never appear twice. A mispredicted throw now waits hidden up to 2 s for the server instead of vanishing.

**Session 94 (scheduled run, branch `claude/scheduled-2026-12-15-0010`, on top of session 93's `claude/scheduled-2026-12-14-1810` + `claude/project-thread-v64jqy`):**
- **Terrain textures (G1c):** no texture files are in the repo yet (this container can't reach ambientCG or
  Poly Haven, and no images were generated). First, with none: the ground must look exactly as before
  (plaza, hills, Mirror Lake, Coldmarch), with six "terrain textures: no ..." lines once in the client log.
  Then run `tools\fetch_terrain_textures.ps1` (its ambientCG ids and URL format weren't verifiable from
  here: Grass004, Ground037, Ground033 sand, Ground049 mud, Rock030, Snow006 at 1K; swap any you dislike,
  `assets/textures/terrain/SOURCES.md`) and look again: grass outside, dirt on roads with a soft 1 m edge,
  rock on steep slopes and stone flats (no stretching on cliffs: triplanar), sand at the waterlines, mud in
  the pond and stream beds, frost over Coldmarch's ground past NorthPass; no obvious tiling repeat from a
  hill (detiling). The region colours should still show through as a tint (`[terrain_textures]
  macro_tint` 0.75). O → Low turns the textures off (plain colours), Medium/High on. The M map and minimap
  picture keep plain colours. Frame rate on High at 1440p with textures. A client's Ashvale load is ~0.6 s
  longer (the weights); the server's is ~0.4 s shorter (`flat_at` on a grid).
- **Region moods (G1f):** Ashvale looks as before. Walk through NorthPass into Coldmarch: over ~80 m the
  sun cools, the sky turns clear blue over a silver horizon and the fog thickens a little and starts nearer
  (blue-grey). Into Sunfall Vale (SunfallPass): a warm golden sun and a gold-grey ash haze on the horizon.
  Recall or die in another region: the change eases over ~2 s instead of snapping. Switch presets in O
  while in Coldmarch: the mood stays. The M map picture isn't tinted. Too strong, too weak, right? Values:
  `data/regions.cfg` mood keys per region, `[mood]` blend/ease.

- **Grass (G1d):** grass tufts on the meadows and the town's grass within ~50 m, swaying in the wind and
  shrinking into the ground over the last 10 m (no popping); none on the stone plaza, roads, sand, in water or
  on steep rock, none poking through houses, crates or stalls. Coldmarch grass frosty blue, Sunfall's golden.
  O → Low: no grass; Medium: about 60%; High: full. Walk and sprint across a big meadow with `--perf-log`:
  any new frame over 50 ms (chunks are built on worker threads, 2 a frame)? FPS on High at 1440p: about
  30-37k tufts (~0.5 M triangles) are drawn near you. The M map picture has no grass. Too tall, too dense,
  too bright, right? Values: `data/graphics.cfg [grass]`.

**Session 93 (scheduled run, branch `claude/scheduled-2026-12-14-1810`, on top of session 92's `claude/project-thread-e6wv6h` + `claude/project-thread-3afgow`):**
- **Lighting and quality presets (G1b):** O → General → "Graphics quality": switch Low / Medium / High on
  the town plaza: it changes at once, no restart. High: soft contact shadows (SSAO) under crates, houses and
  the palisade, a glow on the braziers, smooth edges (MSAA 2x + SMAA), crisp shadows to ~150 m. Low: no
  contact shadows or glow, shadows end ~60 m out. Medium between. FPS on the HUD for each at 1440p (High
  should hold 60; only software rendering could be measured here, ~133 ms a frame on every preset). Defaults
  resets to High. The look overall (AgX tonemap, bluer sky, warmer sun): too dark, too bright, right? The
  plaza ground still reads very pale. Minimap and M picture as before. Values: `data/graphics.cfg`
  `[look]`, `[preset_low/medium/high]`; the maps' own Environment values now only show in the editor.
- **Sunfall Vale (F9):** leave Ashvale by EastPass and go north over the new SunfallPass (290, −200): the
  banner reads "Sunfall Vale / Tier 2 GS 200-299", the ground turns straw-gold and the trees golden over
  ~40 m, and the 15 m Harvest Sundial (255, −392) with its gold sun disc shows ahead (also from DividePass).
  Cross the Sunfall River at the ford between two lantern braziers into Lanternford (240, −310): Forge at
  (228, −303), B recalls to "Lanternford" when nearest, dying nearby respawns you there. Camps (nameplate
  GS, harder north, no pull reaching Lanternford): Sunfall Fields Husks 205 (172, −334), Hedgerow Thornlings
  215 (330, −330), Granary ruins Seers 235 (175, −405), Ashfield Thornlings 245 (335, −440), Millrace Husks +
  a Gloamwarden 260 (190, −488), Barrowfield Cragmaws 285 (320, −520), Stubble Knoll Cragmaw 295 (245, −550).
  Walk round and bump the Sundial (you stop at the stone). Wade Goldmere (172, −273) and the river: any seam
  where they meet? 18 tier 2 nodes greyed below level 20. Frame rate at Lanternford (3 brazier lights).
  Measured here: server map load 2.7 s, startup nav bake 4.0 s (72.1k polygons), 0 corrections.

**Session 92 (dev run, branch `claude/project-thread-e6wv6h`, on top of `claude/project-thread-v64jqy`, which holds sessions 90-91 and the world plan; the tier plan T1-T7 from §3):**
- **Bands (T1, T6):** walk Ashvale → NorthPass → Coldmarch: the region banner reads "Ashvale / Tier 1 GS
  100-199", "Coldmarch / Tier 2 GS 200-299"; the full map's labels match. Frostgate's Husks are GS 200 now
  (were 195); every Coldmarch camp's nameplate is 200-299.
- **Loot tier unlock (T3):** with a fresh character (every crafting skill under 20), kill Coldmarch
  enemies: every drop is tier 1, GS 199 at most (bag cards "T1"). Then the same with
  `--tune=testing/tradeskills/join_xp=5000000` on a new character (skills well past 20): tier 2 drops
  (about 4 in 5) with "T2". `tools\roll_loot.ps1 -Table husk -GearScore 230 -UnlockedTier 1` and
  `-UnlockedTier 2` print the split.
- **Gathering (T2, T7):** tier 2 nodes (Gloomsteel Vein, Frostbark Fir, Silkreed Clump) take as long as
  tier 1 (3 s ore/wood, 1.5 s fiber) and respawn as fast; below level 20 the prompt reads "needs Mining
  20" and the node isn't on the maps until you have the level (2026-12-21).
- **Crafting (T7):** the P panel's levels go to 200. At the Forge with a fresh character: tier 1 rows
  "GS 120–130"; with the join_xp tune above (about level 100) tier 1 reads "GS 189–199", tier 2 "GS
  289–299", tier 3 recipes appear at 45/48/51 (weapons) and 48/51/55 (armor) with "GS 300–310" at level 45
  rising to the top by 80. Tier 2 refining needs level 20, tier 3 45.
- **Coldmarch colours (T4):** through NorthPass the ground turns frosty blue-grey, the firs blue, the
  rocks silvery, over ~40 m. Too blue, too grey, or right? (Screenshots here looked right, software
  rendering only.)
- **Gloamwarden (T5):** at Frostgate (−171, −264) and Rimewood (−260, −313): a tall robed figure in
  silver-blue with an ice-shard crown and a glowing frost-crystal staff ("Gloamwarden GS 200" / "GS
  215"). Pull its camp: it stays at the back (backs off to 6 m between staff swings), a pale blue ring
  (7 m) appears at its feet about 1 s in and every 8 s, and campmates standing in it take less damage
  (status "Gloamward" under their health). Step within 3.5 m: a white-blue ring bursts at its feet and
  you get "Chilled" (40% slower, 2.5 s). It dies fast (380 health at GS 200). Watch the windup: the
  staff rises and the crystal flares red. Does the staff swing read well? Frame rate with the rings.
- **Decor culling (G1a):** with `--perf-log`, stand on the plaza and in a dense forest (west of the
  town, around (-115, 115)) and turn round: no frame over 50 ms that wasn't there before, and no tree or
  rock popping in or out near you. Walk toward a far forest: trees fade in from ~320 m, rocks from
  ~200 m, under the fog. Open M: the full map still shows every forest (its picture draws all decor).
  The distances and the 128 m cells are in `data/graphics.cfg [decor]` (cell_size 0 = as before).

**Session 91 (scheduled run, branch `claude/scheduled-2026-12-14-1210`, on top of session 90's `claude/scheduled-2026-12-14-0609`):**
- **Tier 2/3 drops (F5):** give the server and clients `--tune=loot/tiers/min_enemy_gear_score=[0,100,300]`
  (no spaces; every enemy then rolls tier 2) and `--tune=loot/table_husk/drop_chance=1.0`. Kill Husks,
  pick up (F), open I: bag cards read "Head · T2 · GS 205", tooltips end "· Tier 2", about 1 drop in 5 is
  tier 1, a Ringmail piece has more armor than a Wayfarer one at the same GS (1.3× / 0.75× Padded) and
  their affixes lean (Ringmail: Hearth/Scorch, Wayfarer: Ferocity/Rage). Equip a Gloomsteel or Frostbark
  weapon and your class's Gloaming Wing Enhancement: class locks hold, K's weapon slots follow the item.
  `tools\roll_loot.ps1 -Table crag -GearScore 200` (and `-GearScore 320` for tier 3) prints the split.
- **Tier 2/3 crafting (F4):** a fresh character with `--tune=testing/tradeskills/join_xp=5000000` (every
  skill at 100): the Forge's Weaponforging and Armorcraft tabs list tier 2/3 rows ("Tier 2 · GS 290–300",
  tier 1 now "GS 140–150" at level 100); the list scrolls (30 weapon / 15 armor rows a tab) and the odds
  line fits. With a level-1 character the rows are greyed "Requires Weaponforging 40". Craft one tier 2
  piece (materials via tuned recipes or gathering): the result window says "Tier 2 · Crafted", GS in band.
  Not screenshotted here.
- **Coldmarch (F8):** walk the North Road through NorthPass (20, −200): the Frostfang Stones (11 / 8.5 /
  6.5 m) stand ahead on Frostfang Hill (5, −335); the ground fades to grey-green over ~40 m with no hard
  line and the trees turn to firs (too strong or too weak?). Coldmarch Watch (−45, −285): the Forge at
  (−36, −295), B recalls to "Coldmarch Watch" when it's nearest, dying nearby respawns you there. Camps:
  Husks (−165, −262) GS 195, Thornlings (50, −295) 205 and (−250, −315) 215, Seers at the Hoarstone
  circle (−150, −395) 235 and the Divide ruins (40, −455) 250, Husks (−130, −505) 260, Cragmaws North
  Knoll (−60, −475) 275 and Rime Hollow (−250, −520) 295: nameplate GS, harder up north, no leash pulls
  into the Watch. Ponds Rimewater (−110, −335) and Frostmere (−210, −455). 18 tier 2 nodes (greyed below
  level 40); Frostbark nodes now grow forests round them (Ashvale's north too). Region banner and the full
  map's Coldmarch tint. Frame rate at the Watch, Frostmere and the fir forests (software rendering only
  here; server map load ~3.5 s, startup nav bake ~6 s on this machine, 70.9k polygons).

**Session 90 (scheduled run, branch `claude/scheduled-2026-12-14-0609`, on top of `claude/project-thread-rx52hq`, which holds sessions 87-89):**
- **The bigger world (F6):** walk north out of Ashvale on the North Road (past the Cragmaw ridge at
  (12, −130)): the old north edge is now a 40 m ridge; the road goes through NorthPass (20, −200).
  Also try NorthWestPass (−110, −200, the road from the Seer circle), WestPass (−200, 5) and
  EastPass (200, 40) from the shrines' roads. Look for: ridges you can't walk over away from the
  passes, no gaps or seams in the ground, trees and rocks on the new ground (2000 / 620 now: is
  that too dense or too sparse?), the north divide at x = 100 with DividePass (100, −420), the
  edge mountains at the new edge. **Frame rate** in a forest on the new ground and in town (here
  only software rendering could be measured), load time (~1.7 s map, ~4 s server navmesh bake at
  start), and the full map (M) and minimap at the new size (picture now 2048 px).
- **Regions (F7):** on joining, "ENTERING / Ashvale / Tier 1 GS 100-185" fades in at the top;
  walk through NorthPass into Coldmarch (z < −200) and east past x = 100 into Emberwaste: the
  banner each time, not flickering when you walk along a border. The full map shows each
  region's tint, dashed border and name with its band, and a "Region border" legend entry.
- **Node tiers (F2/F3):** 9 tier 2 nodes on Ashvale's north (Gloomsteel Vein, Frostbark Fir,
  Silkreed Clump; around (−142, −116), (38, −124), (−66, −122), (−72, −108), (−126, −148),
  (30, −108), (−138, −100), (6, −100), (−82, −150)), drawn frost blue and a bit bigger. At
  level < 40: the F prompt reads "<node>: needs Mining 40" in grey, pressing F gives the feed
  notice "Needs Mining 40." (not reached by the bot: only checked by tests), and the minimap /
  full map icon is grey with the level and a tier ring. To gather one, give yourself the level
  (e.g. `--tune=gathering/node_gloomsteel/level=1` on server and client): the bag gets
  Gloomsteel Ore (blue-tinted icon), XP is ×2, and the Forge refines 3 ore + 1 Rustvein Ingot
  into a Gloomsteel Ingot at Smelting 40 (tune the recipe `level` to try it).

**Session 89 (scheduled run, branch `claude/scheduled-2026-12-14-0010`, on top of `claude/project-thread-avo29h`, which holds sessions 87-88):**
- **Ruin pillars (Ashvale, the Seer ruins at (123, −72)):** RuinPillar1 (118, −78; 3.4 m,
  no fallen drum) and RuinPillar2 (130, −67; 2.2 m, a fallen drum ~1 m south of it, lying
  east–west, ~0.6 m high). Walk and strafe round both columns: no invisible wall beside the
  stone (you may sink a few cm into it where a flat side of the hex collider faces you);
  stand on the 0.4 m plinth; walk into and jump onto the fallen drum; shoot past the
  columns' edges; Seers still path round them. The fallen drum now lies in one of 8
  directions (seeded), so it may sit differently than before.
- **Server `data/` beside its binary** (when you rent a server): on Windows run
  `tools\export_server.ps1` and check `build\export_server\NewerWorldServer.tar.gz` holds a
  `data/` folder (the Windows script's copy wasn't run here; the Linux one was). On the
  VM, the server's first lines say `[tuning] data from <folder>/data (84 files), packed for
  0`; edit a value there (e.g. `data/world.cfg` map id), restart the server: it takes it,
  and clients connect without a version refusal and play with it. HOSTING.md "Rented
  server" now has Tailscale on the VM (no open port): follow it once.

**Session 88 (scheduled run, branch `claude/scheduled-2026-12-13-1803`, on top of session 87's `claude/project-thread-5mij1k`):**
- **Navmesh tiles (Ashvale):** cast Shield Wall (or Sheltering Wings) in front of a Husk
  or Thornling camp while they chase you: they walk round it almost at once (was ~1 s
  late), and straight through again once it ends. Cast it a few times in different
  spots (tile lines sit every 32 m from the map's corner, not at round coordinates).
  Pull enemies across open ground and over the streams: no stalls, odd detours or
  enemies stuck at an invisible line. Startup is a little faster (~0.65 s bake).
- **Ruin walls:** at the north-east Seer ruins, RuinWall1 (117, −66; 6 m long, low point
  ~1.2 m) and RuinWall2 (129, −78; 5 m, low point ~0.4 m): jump onto the low parts,
  Vault over them, throw/shoot over the gaps, and check you never bump into air above
  the broken top (or fall into stone); Seers still path around them. The walls' block
  pattern looks a little different from before (new seeded layout).
- **Dedicated Server export** (when you want a rented server): on Windows run
  `tools\export_server.ps1` (needs the Linux export templates from the editor's
  template manager): it should leave `build\export_server\NewerWorldServer.tar.gz`.
  Verified on Linux only (exported, run on Ashvale and the test map, a bot logged in and
  played with 0 corrections). Then, if you rent a VM, follow HOSTING.md "Rented server".

**Session 87 (branch `claude/project-thread-5mij1k`, from main `af83bf6`; the 2026-12-13 feedback):**
- **Lunge:** the legs run with the dash under the thrust; no sliding.
- **Vault in the air:** press it while jumping or falling: nothing happens and no cooldown
  is spent; it fires as you land if that's within 0.3 s (`[abilities] buffer`). Rooted:
  the same, it fires once the root ends within the buffer. On the ground it's as before.
- **Built (session 87).** **Rising Cut:** an upward slash with the chest bending forward, then back over the
  strike. **Riposte's parry** now plays Rising Cut's old slash over the parry window.
- **Built (session 87).** **Javelin Cast:** the point leads through the throw (`[move_throw] spear_pitch`).
- **Diving Strike:** rises steeply, then dives head first in a straight line onto the
  target, weapons out ahead (`[dive]`, `[move_dive]`; height is drawing only).
- **Built (session 87).** **Spear guard:** standing upright, the shaft level across the body, standing still and
  walking with the guard up (`[block_spear]` `chest_lean`, `hands_*`, `shaft_slide`).
- **Light:** every weapon's light is now a cross-body cut (the chop clip's swing), no
  spin; check the ranged weapons' lights too (bows, staves, gauntlet: they cut as well).
- **Spins:** Vortex and Talon Spin turn fast again (one full code-made turn after a short
  wind back, 3 hits); Whirlwind Edge and Spinning Staves keep the slower spin clip, one
  hit each. Spinning Staves is one 120-damage hit and still deflects projectiles for as
  long as before.
- **Riposte counter and Perforate:** the blade points at the target and leads the stab.
- **Gathering:** a wood or ore gather plays exactly two whole swings (3.0 s at level 1);
  at a higher tradeskill level the gather is shorter and the swings speed up to fit;
  another player sees the same. The right hand holds an axe (wood), pickaxe (ore) or
  sickle (fiber) while gathering, weapons put away.
- **Built (session 87).** **Wood icon:** a bushy tree on the minimap and full map.
- **Mouse 4 and 5:** O → Keys accepts the side mouse buttons for any action; left and
  right click still can't be rebound.
- **Recall cast:** the character kneels with a slow rocking loop while the cast runs,
  weapons away; another player sees it.
- **Rotation** (for the next multiplayer playtest): nothing changes in normal play
  (`SUMMARY net rotated=0`). To see it, give the server and every client
  `--tune=network/interest/max_snapshot_bytes=420` and stand by a camp with 2+ other
  players: everyone in range stays drawn (none hidden or popping in and out), farther
  ones move a little less smoothly, party members stay smooth; corrections stay 0.
- Nothing to check by hand for the smoke test's trade bots.

**Session 87 cont. (same branch):**
- **Clips from 2026-12-13 wired** (replacing the code versions above): Lunge plays
  `lunge.fbx` whole body (does the step read as a lunge while the dash moves you?);
  Rising Cut plays `rising_cut.fbx` (its follow-through turns the body ~190° and back in
  the 0.4 s recovery: reads well?); Diving Strike plays `dive_strike.fbx` with the code's
  head-first pitch and weapons leading (the slam and landing crouch); Tripwire kneels
  down over the windup and up in the recovery (`[move_kneel]`, ~4× real speed to fit
  0.3 s: too fast?); the recall kneels down, loops the prayer, and stands up after the
  cast ends or is cancelled (moving cuts the stand-up short), seen by another player
  too. Rising Cut and Tripwire are whole-body, so feet may glide if cast while moving.
- **Broadsword light combo:** mash lights: three different swings (a cross-body cut, a
  rising backhand, an overhead), damage 80, 85, 120, then step 1 again; dodge, block,
  swap or a heavy mid-chain starts over at step 1; step 2 shouldn't look like Rising
  Cut; step 3's overhead with sword and shield, standing and moving; the move from step
  1's recovery into step 2 looks smooth. Spear and Dual Axes lights unchanged.
- **Streams on Ashvale:** wade across LakeBrook (north ridge into Mirror Lake) and
  EastBrook (east rise into the east pond): no stumbling or correction at the edges of
  the finer mesh; the EastBrook road ford reads as a ford; LakeBrook meets Mirror Lake
  cleanly; from above, the gravel edge is a jagged 1 m sawtooth (acceptable?); shallow
  stream water looks pale; pull a camp across a stream: enemies wade through.

**Session 85 (scheduled run, branch `claude/scheduled-2026-12-13-1324`, on top of session 84; hand checked 2026-12-13, see above):**
- **Zones seen late:** two windows (`-NoBot`). Cast a long zone (Tripwire 30 s, Shield Wall,
  Sanctified Ground) and start the second client right after: it appears with the time left
  (not a fresh full duration) and ends with the original. On Ashvale with the second player
  80+ m away, place a Tripwire, then walk over: it pops in as you come within range, armed if
  it has armed (dim while re-arming after a trigger); step on it: trigger and re-arm show. A
  Conflagration-grown Mage zone seen late at its grown size. Walking out and back: no
  duplicate or flicker. A far party member's zones still show as before.
- **Drops out of props:** kill a Husk/Thornling right beside a crate, barrel, stall, house
  wall, tree or gather node: the sack sits beside it, not inside, and F picks it up; an
  enemy against the palisade or a house: the drop stays on your side; open ground: drops
  still scatter ~1 m; wedged between obstacles: half a metre out or on the body, never
  missing. `data/loot.cfg [drops] spot_attempts` 8, `spot_probe_radius` 0.3 m; `SUMMARY loot
  drop_spots_moved= drop_spots_fallback=`.
- **Entity cap per snapshot:** in normal play nothing should change (`SUMMARY net
  capped_players=0 capped_enemies=0 trimmed=0`). To see it, give the server and every client
  `--tune=network/interest/max_enemies=2` and walk into a camp of 3: only the nearest 2 show,
  and walking across the cut-off doesn't make them blink (they swap once one is 5 m nearer,
  `cap_margin`); fighting a capped-out enemy (its hits on you, its projectiles). With
  `max_players=1` and 3+ players, a far party member always stays drawn. Corrections stay 0.
  Defaults to confirm: 5 other players and 7 enemies (worst case ~1,340 bytes), party members
  count first.

**Session 84 (scheduled run, branch `claude/scheduled-2026-12-12-1810`, on top of session 83; hand checked 2026-12-13, see above):**
- **Trade window (G):** two windows (`run_local_test.ps1 -NoBot`), stand within 6 m, aim at
  the other player, G: they see "X wants to trade with you, [Y] Trade [N] Decline" (with a
  party invite pending, the party prompt comes first). In the panel offer gear and
  resources (+1 / All on a stack, − / + / Remove, hover tooltips), the other side updates
  live; confirm on one side then change an offer on the other: both confirmations clear.
  Complete a trade: feed lines, gear keeps its rolls and "Crafted" mark, stacks merge, both
  characters come back right after a restart. Failures: receiver's bag full ("no room",
  nothing moves), walking past 8 m, a hit (combat), dying, Esc, opening I/K/P: each cancels
  with a notice; quitting one client mid-trade. Mouse free while open, recaptured after;
  Corrections stay 0. `--trade-panel` previews the layout alone. Defaults to confirm below.
- **Snapshot string table:** nothing should look different: remote players show the right
  weapons and wings, enemies the right looks, no "snapshot N didn't decode" errors in the
  logs. Changes CodeVersion: friends need a fresh export.
- **Enemy tint on every part:** on Ashvale, each kind's windup turns the whole model red
  (Thornling thorns, Seer hood/sleeves/orb, Cragmaw plates and arms; the Cragmaw's fists
  still heat through the slam), hits flash every part white, kills grey every part and the
  eyes, orb and fists stop glowing. Is the all-red windup on the Seer and Cragmaw too much
  (could tint parts only partway)? Any hitch on a first windup or death?

**Session 83 (scheduled run, branch `claude/scheduled-2026-12-12-0610`, on top of session 82; hand checked 2026-12-13, see above):**
- **Recall to town (B):** on Ashvale far out (the north Cragmaw ridge), out of combat, press
  B and stand still: "Recalling to Ashvale Hold" for 8 s, then you stand on the town plaza
  by the spawn brazier, on the ground, Corrections 0. Each cancel (walk, jump, dodge, a hit,
  a Seer orb) ends it with a feed line and no cooldown. Refusals: mid-fight or within 6 s of
  a hit, gathering/crafting, dead, right after a recall ("Recall ready in 4:52"). B shows in
  F1 and O → Keys and can be rebound. A second window watching the recaller: a snap, or a
  short glide to the edge of view? Defaults to confirm (`data/recall.cfg`): 8 s cast, 300 s
  cooldown (kept across relogs, reset by a server restart), out of combat only; the town is
  named "Ashvale Hold" (`metadata/name` on the `Towns` marker); no cast animation.
- **Failed-login limit:** 5 wrong passwords say "Wrong account name or password.", the 6th
  "Too many attempts. Try again in 60 s." (even the right one until it ends); reconnecting
  doesn't reset it; another account from the same machine only locks after 20 failures from
  that address. Defaults in `data/accounts.cfg [login]`.
- **Login timeout:** leave the login screen alone for 5 min (or give the server
  `--tune=accounts/login/timeout=20.0`): back on the address screen with "Disconnected: took
  too long to log in."; a normal login and play never trips it. A friend over Tailscale logs
  in as before.
- **Square minimap:** O → General → "Square minimap": the picture turns inside a fixed square,
  N rides the edge (into the corners at 45°), party/Forge pins on the square's edge; with
  turning off, north up; kept after a restart, Defaults = round; size at UI scale 150% on
  1280x720. The square shows 70 m to each side (≈99 m in the corners).
- **Rebinding leak:** O → Keys, bind Jump to Shift (they swap): no dodge or jump fires, and
  Space afterwards dodges once (no stuck jump); rebind onto Q's key: no ability fires; bind
  W elsewhere while holding it: no movement. Esc during a capture only cancels it.
- **Key names in notices:** rebind Inventory, fill the bag, press F on a drop: "Discard
  something (<your key>) to make room."

**Session 82 (developer-requested run, branch `claude/scheduled-2026-12-11-1803`, on top of session 81; hand checked 2026-12-13, see above):**
- **Rebindable keys (O → Keys):** rebind an ability (Q → G): the HUD slot, the K panel and
  F1 show G and G casts it; Jump → F swaps with Interact (Space picks up, "[Space] Pick
  up"); 1–9 refused, Esc cancels the capture; a restart keeps the keys, Reset keys
  restores them; right-click clears a second key (arrow keys); the list fits and scrolls at
  your UI scale. Mouse buttons and Esc stay fixed. Known: the key you press to bind also
  acts once in game.
- **Hold the Line poke:** a Spear player with the capstone, blocking as a Husk walks in:
  one quick stab over the guard, then the guard again (standing, walking back/sideways, in
  a jump); a second window sees it with the hit number; your own shows ~one round trip
  late; the left arm leaves the shaft at reach (`[line_poke]` in `data/animations.cfg`:
  `reach`, `hold_time`); several Husks at once = one stab; an attack or dodge right after
  takes over at once.
- **Events only to who can see them:** two windows 80+ m apart on Ashvale, one fighting a
  camp: the far one sees no hit numbers, rings or zones from it; walking into a fight:
  numbers, projectiles and new zones appear (an earlier zone stays unseen); a javelin or
  arrow at the edge of view flies and ends cleanly; a party split far apart keeps frames
  and hit flashes; the dummy's DPS readout; Ricochet/Seeker Spark at range.

**Session 81 (scheduled run, branch `claude/scheduled-2026-12-11-1803`, built on session 80's branch; hand checked 2026-12-13, see above):**
- **Gathering animations:** gather a Windbent Pine (chop), a Rustvein Deposit (mine) and a
  Thistlebrush (pick, kneels): the right clip, the body turned to the node, weapons hidden
  and back when the gather ends or is cancelled (no tool models yet: say what tools you
  want). Two windows (`-NoBot`): the other player's gather shows the same clip and facing.
  Into and out of the kneel (0.3 s blend, `[gather] blend`); swing speed (`[gather_*] speed`
  in `data/animations.cfg`). Walk in range: walk plays, the clip comes back when you stop;
  a hit cancels to stagger/idle; crafting at the Forge plays no clip. Corrections stay 0.
- **Full map zoom (M):** wheel or `=` / `-`: 1× to 4×, centred on you and stopping at the
  map's edges; icon and name sizes at 2× and 4× (1080p and 720p); the zoom is kept between
  openings (`[full_map] reset_zoom_on_open`); the picture gets blocky at 3–4× (`[image]
  size` 2048 would help, 16 MB VRAM). The loot prompt and feed hide while the map is open.
- **Settings panel (O):** on the Mac, UI scale 125–150%: fonts readable, HUD and the I/K/P/M
  and Forge panels fit (at 150% on 1280x720 the minimap covers a Wing slot: meant for big or
  high-DPI screens); restart: the scale already on the login screens; untick "Minimap turns
  with the camera" (north stays up), kept after a restart; Defaults; O/Esc close it, I/K
  close it and the other way round; aiming still lands on the crosshair at 75% and 150%.

**Session 80 (scheduled run, branch `claude/scheduled-2026-12-11-1305`, built from main; hand checked 2026-12-13, see above):**
- **Jump needs a fresh press:** hold Space and land: no second jump; release and press
  again: it jumps. Holding Space through a roll, an attack or a stun no longer jumps when
  it ends (press again). Ranger with Second Wind: the double jump as before. Want the old
  hold-to-hop back? `data/movement.cfg [jump] repeat_while_held=true`.
- **Stamina gear (Ferocity, Rage):** the affixes roll again (Ferocity +max stamina on
  chest/legs/Wing Enhancement, Rage +stamina regen on head/legs/Wing Enhancement; slots
  chosen this session, since they never had any: say if you want others). Equip one: the
  stamina bar's max grows, it fills faster, unequipping drops stamina to the new cap,
  the gear box lists "+N max stamina" / "+N% stamina regen"; dodge and block with it on:
  Corrections stay 0.
- **Cinder Seers cast from range:** enemies now count a navmesh path as direct when its
  points lie on a straight line (`data/navigation.cfg [paths] straight_tolerance` 0.25 m),
  so a Seer starts throwing at ~13 m instead of walking into melee first (the cause of
  the smoke flake). On Ashvale: Seers (stone circle, ruins) throw from range, stay at a
  distance, and still don't cast through a wall, house or crate corner; Husks and
  Thornlings may swing a little sooner. If Seers now feel too punishing, say so.

**Session 80 (cont.): three Mixamo clips wired (same branch; pose sheets checked by eye, not in play):**
- **Spin** (`spin_attack`): Whirlwind Edge, Vortex, Talon Spin and Spinning Staves play the
  axe 360° spin on the whole body, also while moving (the old code-made model spin is
  gone). Look for: the body turning once (not twice), the hits landing during the sweep,
  the quick settle afterwards (the recoveries are 0.3–0.45 s, so it plays sped up).
- **Stab** (`stab_one_hand`): the Riposte counter (Broadsword) and Perforate (Spear): one
  stab per thrust, the spear sliding out level each time. Look for: five distinct thrusts
  on the hits, the spear not flipping upright between them.
- **Vault** (`vault`): crouch in the windup, the dive in the air (seeked by vertical
  speed, so a ledge landing cuts it short), the combat landing on touch-down; the spear
  plant kept (it pokes into the ground for a moment at take-off). Look for: it reading as
  a vault, Corrections 0 (the bots never vault).
- **Rejected 2026-12-11:** `shield_bash` (a kick behind the shield) and `kneel` (starts and
  ends kneeling) deleted; search terms for alternatives in `design/animations.md`. Chop,
  mine and pick are approved, for the gathering animations session.

**Session 79 (feedback item 5, attacks on the move; hand checked 2026-12-13, see above):**
- **Heavy on the move:** plays on the whole body now (`[attack_moving] whole_body`): no
  spine twist; the feet step through the spin while the body moves, like a dash.
- **Light on the move:** the hips (and so the legs) take 40% of the swing's turn
  (`hips_follow`). The light is itself a 420° pirouette (measured), so the spine still
  twists some: if it looks wrong, try `hips_follow` 0.3–0.5 or add `"attack_light"` to
  `whole_body`.
- **Shield Charge:** running legs under the guard, now as fast as the 17 m/s dash
  (`dash_max_play_speed` 4.5; they were capped at 1.6× and slid). Lunge: round 3's
  two-handed thrust, unchanged (check it).
- **Guard diagonals:** W+A, W+D, S+A, S+D with block held (and attacking while moving):
  the two neighbouring clips blend by the angle, in step (`[guard_moves] pure_within`,
  `[foot_phases]`); also turning the camera with A/D held. Walk↔run and ahead↔sideways
  switches now start the new clip in step (no hitch in the stride).

**Session 78 (feedback items 1, 3, 4; built by three agents, hand checked 2026-12-13, see above):**
- **Collision:** walk around and gather from every side of ore and wood nodes (the ore
  prism is round-ish, the rock isn't); arrows now stop at them; Husks/Thornlings path
  around them; walk up a house's front step (feet sink a little at its front edge);
  jump or roll at the palisade (an invisible 6 m wall above the 3.2 m stakes).
- **Small fixes:** FPS beside ping; Tripwire plays the heavy swing with no extra arm;
  lily pads 75% size at Mirror Lake; grass ~12% darker (sunlit meadows); F3 with
  Maelstrom on a Greataxe: Vortex's circle 7 m; Second Step: two lit pips on the Wing
  slot, one after the first Ashstep, none, then both back (and the pips not crowding
  long names); bigger node icons on both maps, fiber a tuft of blades.
- **Combat text:** Frenzy/Perforate/bleeds on a Husk and the dummy: numbers never stack
  (wide "Guard broken! -123" lines may touch sideways: `[combat_text] slot_spacing_x`);
  size 0.004 at range (`pixel_size`).
- **Seeker Spark:** at moving targets, yours and another player's: a smooth curve that
  lands on the target (`network.cfg [client] redirect_smoothing` if floaty); Ricochet
  still bounces sharply. Never exercised by the bots (`redirects=0`).
- **Camera (item 2):** in Mirror Lake (−32, −16) wade to the deepest part and look all
  the way up while turning: the camera pulls in toward the shoulder and stays just above
  the water, never under the ground or the water; the same at the shoreline and the bank;
  fast mouse turns looking up (no one-frame dips); any pop when it pulls in (no smoothing
  yet); not too close to the head in deep water (`camera.cfg [clearance] water`).
- **Second Wind (item 6):** a Ranger with the capstone: the second jump as high as the
  first; holding Space never double-jumps (release and press again); a jump after walking
  off a ledge works (it counts as the one air jump); the wing flap and the jump clip
  restarting; another player's flap (from snapshots, may look a little late). Second Wind
  no longer gives a spare roll.
- **Vault (item 7, session 79):** a Spear Fighter with Vault
  slotted: the jump looks ~3.6 m high and lands ~5 m back (or the way you're moving); it
  feels too floaty or slow (~4 m/s across, 1.3 s in the air)? say so: the speed comes
  from the height (lower `launch_height` = quicker); over a 3 m wall or a house roof's
  edge, onto crates/stalls; never over the palisade (6 m) or the map edge; the jump clip
  in the air, the spear pointing straight down while rising and back in the hand at the
  top; the white i-frame flash on the rise only (`iframe_end` 0.45 s); rooted (Tripwire,
  Skewer): no jump; in the air (after a jump): just the 5 m drift, no second launch;
  Corrections on the HUD stay 0 while vaulting (the bots never slot Vault, so the smoke
  test doesn't cover it); another player's vault looks smooth.
- **Mixamo clips (session 78, downloaded, not wired):** preview the substitutes in
  Mixamo before they're wired (`design/animations.md`): the Sparta Kick as a shield
  bash, Jumping Over Into Combat as the vault, axe swings as chopping and mining.

Still open:
- **Player model round 3** (nine Mixamo clips, 2026-12-02, merged into this branch in
  session 77 after the playtest; markers in `data/animations.cfg`): standing and
  running jumps (legs tuck at the top, reach for the ground coming down; walking off a
  ledge shows it after `[jump] air_delay`), Lunge and Skewer a two-handed thrust (the
  spear from the right hand through the left), Rising Cut a rising slash, Opening
  Strike a cross slash, Javelin Cast and Boomerang Axe an overarm throw, Crashing Leap,
  Diving Strike and Meteor Drop arms overhead then a slam, Riposte and Shield Charge
  the shield guard (Shield Charge: on running legs), the spear's guard (shaft level,
  held still) and the dual weapons' (crossed X). Since the merge these moves and
  guards also play on the upper body while moving and in the air, over the jump clip
  (which replaced session 76's leap pose). Left as they were: the Riposte counter
  plays the light, Perforate the heavy.
- Enemies chasing you into town through the gates (skipped: Husks leash at 25 m, so raise
  `leash_range` in `data/enemy_husk.cfg` for the run, as the water test did for Seers).
- Kindle Life (Paladin Wings: needs a dead party member, `-NoBot` and a party).
- Guard moves: feet sliding, the strafes holding the guard, the switch while turning the
  camera with A/D held (the diagonal glide is already in the list below).
- Slow walking (0.5–0.8 m/s): keys only pass through it, covered by the start/stop check;
  look again if analog input arrives.
- Optional: the props outside town (Seer circle stones, north-east ruins, shrine braziers).

### Playtest feedback to build (2026-12-16, branch `claude/scheduled-2026-12-16-1209`)

Evan's hand playtest of sessions 97-102 (2026-12-16, on a voice call), from the 34-check list
posted in the task thread (grouped by area; the decisions are in each session's "Decisions
needed" list below).

**Merged to main on 2026-12-16 with Evan's yes** ("Consolidate the current branch into main"),
after this section and §4's answers were written. All 34 hand checks for sessions 97-102 are
done; the hand-check lists for those sessions in §4 stay for reference. Still open for a later
playtest: the multiplayer checks (hit timing over real ping, the view edge fade seen by
others, town PvP with friends) for the Dec 23 playtest. **For the next dev run:** every item
below marked "To build", "To change", "Bug" or "Not passed", in the order listed. Wait for
Evan's PC (Mixamo login, Blender): the real Frenzy flurry clip, two-handed Juggernaut swing
clips, the shield bash pose, the kneel replacements and the always-visible wing mesh (G1w);
their cloud stopgaps (Frenzy per-window swings, two-hand IK) are in scope.

**Built in session 103** (branch `claude/project-thread-atdlkw`, from the new main): every
"To build", "To change", "Bug" and "Not passed" item below, including the Frenzy and
two-hand stopgaps. Hand checks are in §4 under "Session 103". Still waiting for Evan's PC:
the Mixamo flurry and two-handed clips, the shield bash pose, the kneel replacements and G1w.

**Evan's decisions of 2026-12-16, in one place** (details under each item and in §4):
- Full map (M): pans with **left-drag only** (right-drag no longer pans); **Home** (and middle
  click) re-centres on you. No safe ring drawn for towns.
- Loot feed: never leaves the far right; lines with no room **queue underneath** and show as
  older ones fade (session 101's top-centre fallback goes).
- Landing dust: add **Pounce**, not Backstep Shot.
- Character rename: a **weekly cooldown** per character.
- Water: the foam line **a touch stronger**.
- Region banner: **hide "Recommended level"** where the minimum is 1 (Ashvale).
- HUD: **hide "[B] Recall ready"**; show the line only while the cooldown runs.
- Bag cards: **drop the item type line** (icons will carry it later).
- Kept: Coldmarch's **blue tint**, tier 2's **steel-blue crowns**, the 150 m minimap Forge
  range, every other session 97-102 value marked "keep" in §4.

- **Passed: Combat and moves (checks 1-7)** (Evan, 2026-12-16: "All 7 are good. I have no
  additional feedback. We can mark those as good to go."): Broadsword combo swing 2 (session 99),
  Lunge push-off (session 99), the Rising Cut launch pose (session 98), back-to-back swings blend
  (session 100), landing dust (session 100), hits stop at walls (session 100), weapon cooldowns
  follow the weapon (session 101). Nothing to change.
- **Passed: chop and mine (check 8)** (Evan, 2026-12-16: "number 8, Chop and Mine, um, looks
  good."): about 4.5 s with three whole swings. Nothing to change.
- **Passed: wood node textures (check 9, trees)** (Evan, 2026-12-16: "the textures on the tree
  also look good."). **Ore: the stone passed, the rust vein needs rework** (below).
- **To build: the ore node's rust vein should look like natural, textured stone** (Evan,
  2026-12-16: "the stone part of the texture is fine, but, like, the orange part of the texture
  for the rust vein is still just like a rectangle block. So I think we should try and change it
  so that it's like a multi-textured looking stone, so it looks a little bit more natural
  considering the other textures in the environment."). Today the veins are
  `GatherNodeMeshes.veins()` (`game/gathering/gather_node_meshes.gd`): thin flat slabs on the
  big rock's side, drawn by `GatherNodeVisual._build_ore` with one plain glinting
  `StandardMaterial3D` (orange, metallic, emissive), no texture. Fix to try: make the vein part
  of the rock rather than a box on it: irregular, branching seams or embedded lumps that follow
  the rock's faces (several widths, broken edges, some sunk below the surface), and give them a
  stone texture like the rock's (the same CC0 rock texture tinted rust/copper, or a second rust
  stone texture with mottling, triplanar like the rock) with only small metallic flecks glinting
  in it, so it reads as ore-bearing stone that matches the session 97 environment textures, not
  a flat orange plate. Keep the glint pulse subtle, the depleted rubble look, the collider and
  tier 2 ores' own tint. Code-made mesh and existing CC0 textures only, no new art files. Hand
  check: from 3 m and 10 m the vein looks like part of the rock, not a rectangle.
- **Passed: the Forge (check 10)** (Evan, 2026-12-16: "the forge looks a lot better.").
- **Passed: the bag grid (check 12)** (Evan, 2026-12-16: "the inventory looks way better with
  the 4 standardized columns.").
- **Passed: the Forge materials window (check 11)** (Evan, 2026-12-16: "the materials panel looks
  good.").
- **To build: every Forge tab the same width** (Evan, 2026-12-16: "I'm noticing that the refining
  and the armor craft window are not as wide as the weapon forging window. Can we make all 3 the
  same width?"). In `CraftingPanel` (`ui/crafting_panel.gd`) `PANEL_WIDTH` is only a
  `custom_minimum_size`, so a tab with wider rows (Weapons) widens the panel and Refining and
  Armor come out narrower. Fix: one fixed width
  for every tab (the widest tab's, or a set width from the viewport, kept within the screen at
  720p with UI scale 1.5), so switching tabs never changes the panel's size; the Pinned tab
  too. Hand check: switch between all tabs at the Forge and the panel stays the same width.
- **To build: inventory (I) layout, equipped on the left, bag on the right** (Evan, 2026-12-16:
  "instead of having the equipped at the top of the menu and then the bag below that, we should
  have the equipped be a like column on the left side of the menu that shows each one in much
  more detail. And then have the bag be the right, let's say 75% of the menu, and then have it
  stacked uh, in call it three columns or or two wide columns and have it go down from there.").
  So in `InventoryPanel` (`ui/inventory_panel.gd`): the equipped cards move from the top into a
  left column (~25% of the panel's width), one card per equip slot (Weapon 1, Weapon 2, Head,
  Chest, Legs, Wing Enhancement) with much more detail than today (e.g. gear score, rarity,
  primary stat, every affix, tier, crafted mark); the bag fills the right ~75%, scrolling down.
  **The bag: three columns** (Evan, 2026-12-16: "Let's do 3 columns, I think that might look
  better"; today's grid is the 4 columns he passed in check 12). Keep the filters, sort, comparisons, tooltips,
  discard and equip as they are, and the panel's size rules (sized to the viewport, max
  1560x840; check at 1080p and 720p with UI scale 1.5). Hand check: equipped gear reads at a
  glance on the left and the bag scrolls on the right.
- **Passed: the Recall cooldown indicator (check 19)** (Evan, 2026-12-16: "the recall indicator
  on the bottom right of the UI looks great. We can mark that as passing.").
- **Passed: minimap Forge icons within 150 m (check 13)** (Evan, 2026-12-16: "I am glad that
  the ... icons, uh range has been uh, adjusted, so that looks good too", then after walking up
  to one: "I think 150 meters is a good range."). Keep 150 m.
- **Passed: tier 2 node icons (check 14)** (Evan, 2026-12-16: "I also like the improvements to
  the nodes where the tier two ones have two dots above them", then on the badge, ring and the
  "Tier 2" legend entry: "that is great.").
- **To build: the full map's legend in its own window on the right** (Evan, 2026-12-16: "considering
  the legend looks a little um, condensed now, [we should] move it to be to the right side of the
  map and give it its own window."). Today `MapPanel._draw_legend` (`ui/map_panel.gd`) draws it
  in a strip under the map, as wide as the map. Fix: a separate panel to the right of the map
  square, one entry per line with its icon and room to read, the "Tier 2" entry included; the
  map and legend together fit the screen at 1080p and 720p with UI scale 1.5 (shrink the map
  square, not the legend's text). Hand check: press M, the legend sits in its own window on the
  right and reads easily.
- **To build: drag the minimap around while zoomed in** (Evan, 2026-12-16: "Can we also add the
  ability to like drag and click and hold on the mini map and move it around while zoomed in?").
  The full map (M) already pans by right-drag (`MinimapMath.pan_focus`, session 97); the
  minimap (bottom right, `ui/minimap.gd`) is always centred on you, and the mouse is captured
  during play, so a drag there needs the mouse free first. Defaults for the dev run to pick and
  list under "Decisions needed" (Evan didn't say): with the mouse freed (Esc), click and hold on
  the minimap and drag to pan it at its current zoom (`zoom_steps`), kept inside the map
  (`MinimapMath.zoomed_square`'s clamp); a small "re-centre" mark shows while panned; it snaps
  back to centring on you when the mouse is recaptured, on a click on that mark, or after
  `[minimap] pan_return` s (new, e.g. 5) without dragging. Clicks on the minimap never reach the
  game (no attack). Unit test the pan maths; hand check: zoom the minimap in, free the mouse,
  drag it around, then see it come back to you.
- **Passed: the bottom bar and the [F] prompt at 720p (checks 21 and 22)** (Evan, 2026-12-16:
  "for number, uh, 21 and 22, um, I'm gonna check that the mining prompt looks the way it should.
  Yeah, these, uh, these are both passing."). Nothing to change.
- **Passed: the loot feed at 720p (check 23)** (Evan, 2026-12-16: "You can mark item 23 also as
  passing."). Nothing to change.
- **Bug to fix: the UI is blurry at any UI scale but 100%** (Evan, 2026-12-16, at the 720p
  checks: "whenever the UI scale is set to a value other than 100, the UI looks blurry."). The
  scale is `Window.content_scale_factor` (`PlayerSettings`, `ui/player_settings.gd`, O panel);
  `project.godot` sets no `display/window/stretch` mode or font oversampling. Find what gets
  scaled as a bitmap instead of redrawn at the new size: fonts rasterized at 100% (font
  oversampling, or an MSDF default font), anything drawn into a texture or SubViewport and then
  scaled (item icons, the map picture), and texture filtering on UI textures. Fix so text and
  icons stay crisp at every scale the slider allows (e.g. 75%, 125%, 150%), with the 3D view
  still at full resolution. Hand check: set 150% and 125% at 1080p and 720p, and text and icons
  are as sharp as at 100%.
- **To build: Frenzy should look like a fast flurry of 4-5 attacks** (Evan, 2026-12-16: "we need
  to change the frenzy animation to be something different because right now it's just a slowed
  down version of the heavy animation. But really, it should be like a really fast series of
  like four to five attacks. So if there's a way we can create or find an animation that does
  that, that's what we should be doing."). Today Dual Axes Frenzy (`[ability_frenzy]` in
  `data/weapon_dual_axes.cfg`: 4 chops, each its own hit window, 0.16 s apart) isn't in
  `data/animations.cfg [ability_moves]`, so it plays the heavy clip seeked across all four
  windows. Two ways:
  1. **Cloud run, existing clips (a stopgap):** a `[move_frenzy]` with `per_window=true` (like
     `[move_stab]`: one swing per hit window), each window playing a fast existing swing and
     alternating hands/directions (e.g. the light's `gather_chop` cross-body swing, the cross
     slash, `stab_one_hand`, mirrored where the overlay allows), sped to fit 0.16 s. Code and
     existing clips only, no new art.
  2. **A real flurry clip:** pick a Mixamo multi-hit dual-weapon combo (4-5 strikes); needs
     Evan's PC and Mixamo login and his approval of the clip, so it goes with the shield bash
     and kneel replacements in a PC session.
  Whichever is used, each strike should land on its hit window. If the flurry should be 5
  strikes, that's a tuning change (`windows=5`) for Evan to confirm. Hand check: Frenzy reads
  as a fast flurry of separate strikes, not one slow swing.
- **To change: the loot feed never leaves the far right; newer lines wait for older ones to fade
  (check 24, the loot feed fallback).** Evan: "I think for number 24, we should never have the loot
  feed move away from the far right side of the screen. So um, we should wait for older lines to
  vanish before showing newer lines." Drop session 101's top-centre fallback
  (`LootFeedLayout.place_with_fallback`, `loot.cfg [loot_feed] fallback_lines` / `fallback_top`):
  a line with no room on the right stays queued until an older line there fades, then shows in
  order; its time counts from when it first shows (as session 101 already does). Not marked passed.
  Hand check: shrink the window or raise O → UI scale, pick up several items at once; every line
  shows on the right edge, in order, none at the top centre.
- **Not passed: Mirror Lake's south-east edge (check 25, smooth water edges, session 102).**
  Evan: "Okay, yeah, I see its feedback about not having um, saw teeth, uh, but on the southeast
  edge of the uh, the lake, the textures clash quite a bit, and and the saw teeth kind of effect
  still is there." For the next dev run: at Mirror Lake (−32, −16) the south-east shore still
  shows the sawtooth edge and the bank textures clash there. Likely leads: the sand/gravel ring
  painted on the ground is still per triangle (session 102 only smoothed the water's own tint in
  `water.gdshader`), so the ground colours and terrain textures along the waterline need the same
  smooth, per-pixel edge (by height above the water surface rather than per vertex); check that
  side's slope and bank width too. Hand check: walk the whole lake shore, south-east side first,
  and look from above and from standing height: no saw-tooth edge, no clashing bands.
- **Passed with a bug: view fade (check 27, session 100) hitches.** Evan: "the fade does work,
  but whenever a, an enemy fades in or out of the uh, the character's view, it does look like it
  skips a frame in the game. Like there's a there's a little small little hitch ... looking at the
  FPS counter, it looks like I drop about 30 to 40 FPS. in that one second or that one moment
  where the the husk appears or like disappears or reappears." For the next dev run: find and
  remove the hitch. Likely lead: the fade switches each opaque part's material to
  `TRANSPARENCY_ALPHA` and back (`EnemyLook.apply_tint` → `faded_transparency`,
  `game/enemy/enemy_look.gd`; players in `Player` around `_material.transparency`), which makes
  Godot compile a new shader variant (and re-sort) the first time; prewarm those variants like
  `ZoneSystem._prewarm_step`, or fade without switching modes (e.g. keep faded parts on an
  always-alpha or alpha-scissor/dither copy made at spawn). Also check the cost of spawning a
  fresh `Enemy` and its look, and freeing a `World/Ghosts` copy, at the view edge. Measure with
  `--perf-log` on an empty user dir (shader cache off). Hand check: walk in and out of the Husk
  camp's view edge with the FPS counter: no drop as they fade in or out.
- **Passed: graphics default Medium / Sunfall leaves (check 28) and the navmesh (check 29).**
  Evan: "28, 29, you can mark those as fine."
- **To build: leave a character and go back to the character select screen, in game.** Evan:
  "on the accounts and tools section, something that we should add, by the way, is the ability
  for me as a user, whether it's through the O panel or or something else, to sign out of a
  character and go back to the character select screen." Today there's no way out of the World
  but closing the game: "Log out" exists only on the character list (`ui/connect_menu.gd`,
  `logout_requested` → `Main._log_out`, which disconnects). Build a "Character select" button
  (in the O panel, or an Esc/game menu if one is added) that saves the character, leaves the
  World (server: the same path as a disconnect for that character, `Net.peer_leaving` order, so
  party, trade, crafting and saves end cleanly) and shows the character list again while staying
  logged in, without reconnecting or re-entering the password; the Recall-style out-of-combat
  rule (or a short cast) so it can't be used to escape a fight is a choice for the run to list.
  Hand check: in game, choose Character select: the list shows, pick another character or the
  same one, it loads as saved; the other player sees you leave and come back.
- **Passed: the optional `-Bots 6` smoke test on Windows (check 32).** Evan: "the item 32
  optional smoke test, uh, passed on the PC."
- **Passed: character rename (check 30); to build: a weekly rename cooldown.** Evan: "Renaming
  works as intended. Um, we should give it a weekly cooldown. Yeah, I agree." For the next dev
  run: one rename per character per week (`accounts.cfg`, e.g. `[rename] cooldown_days = 7`),
  the last rename time stored with the character (a new `Persistence.MIGRATIONS` entry, never an
  edit), checked by the server (`AccountRules.rename_error` / `_request_rename_character`), and
  the character list shows when the next rename is allowed (Rename greyed with the date). A change
  of case only and a character's first name (made at creation) don't start it unless the run
  lists otherwise. Old names stay free at once (he didn't ask to reserve them). Hand check:
  rename a character, then try again: refused with the date; with the cooldown tuned to a minute,
  it works again after it.
- **To build: the Juggernaut's weapons held two-handed.** Evan: "just looking at the weapons for
  the Juggernaut, is there a way for us to change the, like, default poses and animations to make
  them two-handed?" Asked whether to add it to the next dev run: "Yes, you should." Today only the
  spear's thrust, lunge and guard count as two-handed (`PlayerAnimation.TWO_HANDED`, where
  `CharacterModel.two_hand_aim` turns the spear from the right hand through the left); the
  Greataxe and War Hammer (and the Halberd, also a Juggernaut weapon: include it unless the run
  lists a reason not to) sit in the right hand (`Player._attach_to_body`, HILT grip) while the
  left hand follows the clip. Cloud run (code, no new art): with a Juggernaut weapon out, put the
  left hand on the handle below the right in idle, walk/run, guard, jumps and every swing
  (two-bone IK on the left arm to a point on the shaft, like `straighten_spear_guard`'s hands,
  run after the overlay; weighted so clips that need the left hand free, such as gathering and
  the recall kneel, keep it), and aim the weapon so its handle runs between the two hands; tune
  the grip spacing per weapon in `data/animations.cfg`. Proper two-handed swing clips from
  Mixamo need Evan's PC and login (with the shield bash pose and the kneel replacements, not a
  cloud run). Hand check: as a Juggernaut with each of the three weapons, stand, walk, run, block,
  jump, light, heavy and each ability: both hands stay on the handle, nothing bends through the
  body; check from behind and the side.
- **Passed: region banner, full map pan and zoom, minimap fighting enemies, minimap zoom
  (checks 15 to 18).** Evan: "We can mark 15 to 18 as completed." No other feedback (the full
  map legend and minimap drag requests above came from the same area).
- **Passed: the long recall veil (check 20, session 100).** Evan: "Item 20 is awesome. That is
  definitely passing."
- **Passed: no PvP in towns (check 33).** Evan: "33 is working." (Solo check; town PvP with
  friends is still on the Dec 23 list.)
- **Passed: the `-Tune` launch option (check 31), on Evan's word that it was tested in an
  earlier session.** Evan: "I think we tested in a previous session, so that should be good to
  go." Asked which check: "31."
- **Passed: hit numbers in time with the swing (check 34).** Evan: "I can confirm 34 is
  passing." **That completes all 34 hand checks for sessions 97 to 102 (2026-12-16).** For the
  next dev run, everything in this section marked "To build", "To change", "Bug" or "Not
  passed" (16 items); the Frenzy flurry and the Juggernaut's two-handed swings also have a
  Mixamo part that needs Evan's PC. Multiplayer checks (hit timing over real ping, the view edge
  fade, town PvP) wait for the Dec 23 playtest with friends.
- **Decisions answered 2026-12-16 (Evan, on the call):** "town PvP, those values look good to
  me ... Launch pose, I agree ... the idle red is not too dim ... loot feed ... I'd actually like
  the waiting lines to um, come underneath. I don't ever want to stray away from the right side
  ... the lunge, I like the way the animation looks now ... combo swing two also looks good ...
  HUD at 720 looks good ... hit stop at walls is fine ... view fade is good. We just need to fix
  the FPS issue. Hit numbers is fine. Minimap zoom is fine ... recall veil, it's good ... swing
  blend, that also looks fine. Landing dust is uh, good how it is. Um, I don't think we need to
  add it for backstep shot, but we should add it for pounce ... [wading] looks good. Nav mesh
  looks good. Weapon cooldowns look good ... the water look. Um, I think we should make that foam
  line a, a touch stronger." Each answer is marked under its session's "Decisions needed" list.
  The seven session 97 questions it missed were answered by text the same day (below).
- **To build: landing dust on Pounce** (Assassin), not on Backstep Shot (`animations.cfg
  [landing_dust]`, the same rule as the other leaps; size to fit a small leap). Hand check: as an
  Assassin, Pounce: dust where you land; Backstep Shot: none.
- **To change: the water's foam line a touch stronger** (`graphics.cfg [water] foam_line_strength`,
  0.45 today; try ~0.55-0.6, width unchanged unless it looks thin). Hand check: Mirror Lake's
  shore at Low/Medium/High: the foam line reads clearly but isn't a white band.
- **Session 97 decisions answered 2026-12-16 (Evan, typed):** "1. don't need to draw the safe
  ring on the full map 2. blue tint is good 3. steel-blue is good 4. can hide it for level 1 ...
  6. hide it 7. no lets hide it. eventually we will have better icons that make this more clear".
  To build for the next dev run:
  - Region banner: hide the "Recommended level" line where the region's minimum is 1 (Ashvale);
    Coldmarch and Sunfall Vale still show "15+".
  - Recall indicator: hide "[B] Recall" while Recall is ready; show it only while its cooldown
    counts down.
  - Bag cards: drop the weapon/armor type line (the name gets the room); later icons will carry
    the type. Hand check: open I with mixed gear: names, gear score and rarity still read; no
    type line on the cards.
  Kept: no safe ring on M, Coldmarch's blue trunks, steel-blue tier 2 crowns. Answered below:
  the full map pans with left-drag only, and Home (and middle click) stays the re-centre key.
- **To build: the full map pans with left-drag only** (Evan, 2026-12-16, on the session 97
  question: "oh lets do left-drag only, I didn't realize right-drag was a thing"). With the map
  open (M), holding the left mouse button and dragging pans it (`MinimapMath.pan_focus`, the
  same clamp); right-drag no longer pans. Home (and middle click) still re-centre on you. Hand
  check: open M, left-drag moves the map, right-drag does nothing, Home brings it back.
- **To build: the Forge should be solid** (Evan, 2026-12-16, asked: "is it intentional that I
  should be able to walk through the forge?"). Not intended: stations are `Marker3D`s under
  `World/Map/Stations` and `StationVisual._build_forge` (`game/crafting/station_visual.gd`) is a
  model only, with no collider (the crates and barrels beside it are solid `MapProp`s). Fix: give
  each station kind a collider sized to its model (a box or hex prism on layer 1, corners and
  sizes rounded to 1/4096 like the palisade so every machine builds the same collision), built on
  every machine before the navmesh bakes, like the gather node colliders (`GatheringSystem`,
  session 78). Keep F working: check `[crafting] range` + `range_tolerance` still reaches from
  where a player can stand beside the Forge (the distance is to the marker, now inside the
  collider), and that the bot's Forge trip (`CraftingSystem.bot_trip`) still gets in range; all
  three Forges (Ashvale Hold, Coldmarch Watch, Lanternford) and the test map's. Smoke checks
  crafting as before. Hand check: you bump into the Forge and can still use it from any side.
- **Passed with a bug: wading (check 26, session 100)** (Evan, 2026-12-16: "the water, like,
  walk-through effect. Um, looks looks really good."). **Bug to fix:** "there's a part of the
  map near the lake that is not in the lake ... between the lake and the encampment for the,
  uh, the cinder seers that even though I'm on dry grass, dry land, it's still giving me the
  water particle effect, so we should just check that the hitbox for the water is, uh, is
  scaled properly." So on dry ground between Mirror Lake (-32, -16) and the Cinder Seer stone
  circle (-75, -48) (heard on a voice call; the place may be another camp near the lake), the
  ripples and spray play. Where to look: `WadingSplashes._watch` wades when
  `WaterLevel.is_wading` finds the ground at least `[wading] min_depth` below
  `TerrainShape.water_height_at`, and `water_height_at` gives a pond's surface anywhere within
  its radius + bank (`water_index`), and a stream's within its bank. Check whether that reach,
  or the ground height it compares, disagrees with where water is drawn (`WaterMeshes.surface`,
  shoreline wobble `shore_offset`), e.g. a dip below the lake's level inside radius + bank that
  the surface mesh leaves dry, or LakeBrook's line near there. Fix so the splashes only play
  where the water surface is drawn (ideally one shared test for "is there water here" used by
  both), add a unit test for a dry point past the shoreline, and walk that strip in a hand
  check. Keep the effect as it is otherwise.
- **To build: the fiber node should look like a wheat stalk** (Evan, 2026-12-16: "I would like us
  to adjust the fiber texture as well to make it look more like, uh, a wheat stalk, for
  example."). Today `GatherNodeVisual._build_fiber` (`game/gathering/gather_node_visual.gd`) is
  five low leafy lumps (SphereMesh) with a thin stem and a round bloom on each, plain
  `StandardMaterial3D` colours, not textured (session 97 textured only wood and ore). Fix to try:
  build it with `MeshBuilder` like the wood and ore nodes: a clump of tall, thin stalks (slight
  random lean, seeded by position), each topped with a long grain head (a stack of small kernels
  or a tapered spindle with a few awns), a few narrow leaf blades low down; straw/gold colours
  for tier 1 Thistlebrush, and keep tier 2 fibers' own tint; sway with the grass/tree wind
  (`[tree_sway]`) if cheap. Keep the node's interaction size, the depleted (cut stubble) look and
  the collider (fiber has none). Code-made mesh only, no new art files. Hand check: the node
  reads as a wheat stalk clump from 10 m and on the minimap distance, not a bush.

### Playtest feedback to build (2026-12-15, branch `claude/scheduled-2026-12-15-1210`)

Evan's hand playtest of sessions 87-96 (2026-12-15, given item by item on a voice call;
more lines are added here as they come in).

**Merged to main on 2026-12-15 with Evan's yes.** What wasn't tested stays open for a later
playtest (Evan: "I think we can keep those items to test for later."): the other gear perks
(Hamstringer, Ember Ward, Kindling, Executioner, Forager's Eye) and perks surviving a server
restart; tier 2 enemy drops (check 15: Frostgate Husks mostly tier 2, Ringmail vs Wayfarer
armor, a Gloomsteel weapon and a Gloaming Wing Enhancement worn); check 1's other moves
(Diving Strike, the Tripwire kneel, Vault pressed in the air, the spins, the spear guard,
Riposte, Perforate); check 2's recall kneel and prayer loop and Mouse 4/5 binding; check 9's
FPS per preset; check 14's global illumination perf runs; check 17's salvage yield and
refusals (full bag, mid-equip, offered in a trade); check 18's P panel to 200 and the Forge's
gear score bands; the older max-points check; and the multiplayer checks (for a playtest
with friends).

**Next multiplayer playtest: Wednesday 2026-12-23 at 4 PM Toronto time, Evan and three
friends** (Evan: "I'm planning to do a playtest with three friends next Wednesday at four
o'clock."). The multiplayer checks are saved for it: snapshot rotation and event culling (event
range), the login timeout, the session 85/87 checks, session 95's own throw seen twice at
high ping, and Kindle Life with a party. Have `data/testing.cfg [class_change] enabled` off
and a fresh `NewerWorld.zip` export ready before then.

- **Built (session 97, `claude/scheduled-2026-12-15-1809`, needs its hand check).** **No PvP in towns by default** (Evan's design decision, 2026-12-15): players can't hurt
  each other inside a town (Ashvale Hold, Coldmarch Watch, Lanternford, and any later
  `Towns` outpost) unless a later option turns it on. Today any two players outside a
  party can damage each other anywhere (`World.are_allies`). Build: a town area (e.g. the
  palisade or a radius per `Towns` marker, in data/), and a server rule that refuses
  player-vs-player damage, statuses, forced movement and taunts when either player stands
  in it; hits on enemies unchanged. Keep the smoke test's duel working (it fights near
  the spawn: move it, or let the test map's yard allow PvP). Say where the town edge is
  on the map or HUD if it helps. Unit test the rule.
- **Built (session 99, `claude/scheduled-2026-12-16-0010`, needs its hand check).** **Broadsword combo, swing 2: the legs turn sideways and glide** (Evan, 2026-12-15). Step 2
  plays `cross_slash` 0.55-1.5 (`[attack_light_2]`). Likely cause, not yet measured: the clip
  turns the hips and steps the feet sideways for its backhand, while `_pin_hips` holds the hips
  in place, so the feet slide under a still body; on the move, `hips_follow` (0.4) also turns
  the walking legs sideways with the clip's hips. First measure the clip over 0.55-1.5 (hips yaw,
  feet positions, as session 72 measured markers). Fixes to try, cheapest first: play step 2 as
  an upper-body overlay even standing (the idle or guard stance on the legs, anchored like a
  swing on the move), and/or a lower `hips_follow` for this move only (a per-move key); or a
  window of the clip where the feet stay planted. Not built yet (he's still playtesting this
  build).
- **Built (session 99, `claude/scheduled-2026-12-16-0010`, needs its hand check).** **Lunge still looks like a slide** (Evan, 2026-12-15): it needs a push-off before the forward
  travel, so it reads as the player propelling themself. Today the dash starts 0.05 s into a
  0.25 s windup (4.5 m in 0.25 s) while the clip is still drawing the spear back; its left-foot
  step-in is at 0.7-1.0 s of `lunge`. Fix to try first, in data: a short anticipation (crouch
  or rear-foot push) before `dash_start`, the dash timed to the clip's step so the foot plants
  as the body goes, e.g. a slightly longer windup with the dash in its second half (a combat
  timing change: keep the thrust on the same hit window, and say the new windup in the hand
  check list). If no part of `lunge` reads as a push-off, a Mixamo step-in or lunge-start clip
  would need Evan's PC session and his OK.
- **Built (session 98, `claude/project-thread-fwx7t8`, needs its hand check).** **Rising Cut launch on a Shield Charged enemy** (Evan, 2026-12-15): the enemy going up should
  look knocked back, but vertically: a launch pose (body tipped back, face up, limbs trailing)
  while it rises and falls, instead of today's stagger lean (`Enemy._show`: `STAGGER_TILT`
  forward). Code-made pose, drawing only: pick it while a forced move with a launch is under
  way (clients need to know: e.g. a drawn flag from the server's force start, or read it from
  the height change), ease back to standing on landing. Same idea for players launched (they
  show the stagger tilt while moved).
  **Built** (`LaunchPose`, `game/combat/launch_pose.gd`, pure, 7 tests; drawing only, nothing
  synced): a body being pushed more than `start_height` (0.3 m) off the ground counts as
  launched; it tips back toward `max_tilt` (70°) by `full_height` (1.0 m), holds that while
  falling, and eases back to its usual lean over `ease_back` (0.35 s) on landing
  (`data/animations.cfg [launch_pose]`). Enemies read the height with a ray down under the
  drawn position while staggered; players from where the drawn model left the floor while
  forced (added to `RollPivot`). A push along the ground keeps today's lean; the dead pose wins.
  **Hand check:** Shield Charge an enemy, then Rising Cut it: in the air it should tip back,
  face up, and stay so while falling, then stand back up in about a third of a second on
  landing. A plain knockback should look as before; one killed mid-air falls into its dead
  pose. Same on a player hit by a launch (second window). Not yet seen on screen by anyone:
  the bots never launched in the agent's run.
- **Rising Cut's new animation: keep it** (Evan, 2026-12-15: "Rising cut looks way better ...
  I'm really glad we changed that animation").
- **Streams (check 3, session 87): passed** (Evan, 2026-12-15: "the streams look good. I think
  they're designed quite well."). Nothing to change.
- **Built (session 97, `claude/scheduled-2026-12-15-1809`, needs its hand check).** **Choppable trees have no textures** (Evan, 2026-12-15): the wood gather nodes didn't get
  session 95's bark and leaf textures, so they don't blend in with the scenery trees. Cause
  (checked in code): `GatherNodeVisual._build_wood` builds them from Godot's primitive meshes
  (CylinderMesh, SphereMesh) with a plain `StandardMaterial3D` per palette colour
  (`_material`), not with `MeshBuilder` and `ModelTextures.material()` like `DecorMeshes`' trees,
  so no face carries a texture slot. Fix: build the wood node's trunk and crown with
  `MeshBuilder` (bark and leaves slots, the node palette's tints per tier) and give it
  `ModelTextures.material(true)` (with sway) when `ModelTextures.wanted()`, keeping the
  depleted stump, resin glint and motes as they are; ideally reuse a `DecorMeshes` pine so it
  matches the forest. The ore nodes are built the same way (no stone texture): do them with
  the stone slot in the same pass. Fiber can stay. The colliders don't change.
- **Shield Wall pathing (check 4, session 88 navmesh): passed** (Evan, 2026-12-15: "the
  shield wall pathing with the husks uh, is great, so uh, no concerns there."). Nothing to change.
- **Ruin walls and pillars (check 5): passed** (Evan, 2026-12-15: "the walls look quite good.
  I don't have any concerns about them. Um, the textures also match everything else."). Nothing
  to change.
- **Built (session 97, `claude/scheduled-2026-12-15-1809`, needs its hand check).** **Full map: pan and zoom away from the player** (Evan, 2026-12-15: "when you have the full map
  open, you should be able to right click and navigate around and zoom on other places that
  aren't where the character is."). Today M keeps the mouse captured (an overlay, not
  `modal_ui`) and `MinimapMath.zoomed_square` centres the view on the player. Build: while the
  full map is open, right-click drag pans the shown square (kept inside the map), the wheel
  zooms toward the point under the cursor, and the view starts centred on the player as now
  (a key or button to snap back). This needs the mouse free while the map is open (a cursor),
  and right click must not reach the game as block meanwhile; keep the rest of the game's
  input as it is today. Pure parts (pan clamp, zoom about a point) in `MinimapMath`, unit tested.
- **Possible related idea, for Evan to decide** (not his words: noted while he looked for the
  ruins from coordinates in the hand check list): the full map shows no coordinates or place
  labels for zones and landmarks (ruins, ponds, streams, the north pass), so a spot given by
  coordinates is hard to find. Options: place names on the map, a cursor read-out of world
  coordinates, or both. Not to build until he says.
- **Built (session 97, `claude/scheduled-2026-12-15-1809`, needs its hand check).** **Region banner: recommended level instead of tier and gear score** (Evan's decision,
  2026-12-15). He likes the "Entering <region>" banner (check 6). Keep the region name; replace
  the "Tier N    <band>" line (`RegionBanner`, ui/region_banner.gd) with "Recommended level
  N+". **Recommended levels** (proposed on the call, Evan: "Yeah, that makes perfect sense."):
  Ashvale 1-15, Coldmarch 15-30, Sunfall Vale 15-30, so the tier 2 banners read
  "Recommended level 15+" (Ashvale "Recommended level 1+", or no line: his call when he sees
  it). Build: `recommended_level_min`/`_max` per `[region_<id>]` in data/regions.cfg (read by
  `RegionRules`, validated), the banner line from it; tier and band stay in the data (enemy
  placement uses them) and on the full map if useful. Recorded in design/world.md too.
- **North pass and region banners (check 6): passed** apart from the banner line above
  (Evan raised nothing else, 2026-12-15).
- **Coldmarch (check 7, sessions 91 and 92: Frostfang Stones, Coldmarch Watch, the frost-blue
  colours, the Gloamwarden): passed** (Evan, 2026-12-15: "all that looks great"). Nothing to
  change.
- **Graphics presets Low, Medium and High (session 93, G1b): passed** (Evan, 2026-12-15:
  "session 93 presets, uh, that looks great. We can mark that as good to go."). Nothing to
  change.
- **Culling (check 8, session 92 G1a): passed** (Evan, 2026-12-15: "I'm not seeing anything
  getting drawn or like added when it shouldn't be there or vice versa."). Nothing to change.
- **Region light shifts (check 11, session 94 G1f): passed for Coldmarch and Sunfall Vale**
  (Evan, 2026-12-15: "confirming it works for Cold March", then "Sunfall Veil also looks good
  from a, a color perspective and a lighting perspective.").
- **Sunfall Vale (check 10, session 93 F9): colours and lighting good** (same words). Nothing
  to change there.
  The sundial: keep it as it is (Evan: "The sundial looks really nice in uh, Sunfall Vale.").
- **Built (session 97, `claude/scheduled-2026-12-15-1809`, needs its hand check).** **Tier 2 choppable trees: a general blue tint, not winter** (Evan, 2026-12-15, low
  priority: "since Cold March and Sunfall Vale are both level two zones, and the trees and wood
  ... are sort of like cold winter related, they seem a little off in Sunfall Vale ... maybe we
  should just have them focus more on like a general blue tint. Rather than being like a winter
  theme."). Today tier 2's palette (`GatherNodeVisual.TIER_PALETTES[2]`) gives the Frostbark Fir
  a snowy white crown (`crown` 0.82, 0.9, 0.95), pale frost motes and a pale stump. Change: a
  blue-leaning tree that fits both zones (blue-green needles and crown, no snow white), keeping
  tier 2's blue resin glint so it still reads as tier 2. Do it with the texture rebuild of these
  nodes above. Fiber and ore nodes for tier 2 can be looked at the same way. Names (Frostbark,
  its log and gear) are unchanged unless Evan asks.
- **Lighting quality setting (check 14, session 96 SDFGI): passed** (Evan, 2026-12-15:
  "the lighting quality setting, uh, looks great as well. We can mark that as good to go.").
  Nothing to change.
- **Grass (check 11, session 94 region moods): passed** and **tree sway (check 12, session 95):
  passed** (Evan, 2026-12-15: "the trees sway with the grass um, quite well. Uh, they both look
  really nice. So I don't have any feedback there.").
- **Projectile impacts (check 12, session 96): passed, so check 12 has passed in full** (Evan,
  2026-12-15: "this looks awesome when it hits, like, the trees and stuff. It has the little,
  like, dust cloud ... that looks great. This is awesome."). Nothing to change.
- **Textures (check 13): passed** (Evan, 2026-12-15): terrain (G1c), rocks and trees (G1e)
  ("the rocks, the ground, the trees, the grass, all of that, um, everything looks great."), then
  buildings and props ("the buildings, barrels, crates, all that stuff, brazier, uh, looks
  good."). This closes launch 1 of the hand check list (checks 1 to 14).
- **Built (session 97, `claude/scheduled-2026-12-15-1809`, needs its hand check).** **The Forge looks bleak: textures and a working-forge shape** (Evan, 2026-12-15: "The the
  forge itself looks a little like bleak because there's not really a lot. It's just some polys
  put together. So we should try and add some textures as well to that. Maybe change up the
  shape a little bit to make it look a little bit more like a working forge."). Cause: like the
  gather nodes, `StationVisual._build_forge` (game/crafting/station_visual.gd) is Godot primitive
  meshes (BoxMesh, CylinderMesh, SphereMesh) with plain `StandardMaterial3D`s, so it gets none
  of G1e's textures. Build it with `MeshBuilder` and `ModelTextures.material(false)` (stone,
  metal, wood slots) in the code-made style of `PropMeshes`, keeping its collider and the
  embers' glow. Shape ideas (the coordinator's suggestion, not Evan's words): an anvil on a
  stump, a stone hearth with glowing coals, bellows, a chimney or hood, a rack of tools, a water
  trough. Code-made art only (no new art assets); Coldmarch Watch's and Lanternford's Forges
  use the same visual, so they change too.

- **Passed (launch 2): gear perks** (Evan, 2026-12-15): Husks drop gear with perks ("I can
  confirm that the husks did drop gear with uh, perks on them, so that's great."); Ashen Step
  heals on a dodged hit ("the Ashen Step perk does in fact correctly heal me uh, when I dodge a
  hit."); Splinters works ("Yep, the Splinters perk did work."). The other perks and the perk
  detail decisions (session 96's list) weren't covered yet.

- **Passed (launch 2): salvage** (Evan, 2026-12-15: "I'm gonna go uh, salvage gear, which I
  already tested once, has worked").
- **Passed (launch 2): tier 2 crafting** (Evan, 2026-12-15: "I have successfully crafted a
  tier two weapon, and uh, I'm gonna go test it out against some enemies."). One tier 2 weapon
  crafted. In combat it passed too: "Yeah, it feels great. Like it's definitely noticeable
  that it's easier to kill an enemy now while I have this equipped."

- **Built (session 97, `claude/scheduled-2026-12-15-1809`, needs its hand check).** **Map node icons: make tier 2 clearer than tier 1** (Evan, 2026-12-15, launch 2: "the icons
  on the map for the tier one nodes and the tier two nodes, the only way that they're different
  is the uh, the colored ring around them. We should try and make that a little bit more
  clear."). Now: `MapIcons.draw_node` (ui/map_icons.gd) draws the same badge and adds only a
  thin 1.5 px `TIER_RINGS` ring for tier 2/3. Options to try (not Evan's words, pick by eye on
  the minimap and the M map): a thicker ring or a filled badge in the tier's colour, a small
  tier number or pips beside the badge (like the locked level number), a different badge shape
  per tier, or a slightly larger icon. Keep depleted dimming and the locked-level number
  readable. Check by eye with `--map-panel` in Coldmarch.

- **Ongoing design check: does the main story keep pace with levels, gear and tradeskills?**
  (Evan, 2026-12-15, playtest call: he'd hate for a player to finish Act 1's main story, ready
  for the next area, with character and tradeskill levels "way lower than it should be".) Not
  a build item: a check to run whenever quests, XP curves, enemy gear scores, loot or crafting
  bands change, and at each playtest. What to check and how to record it is in
  `design/progression.md` "Pacing check". The first real check comes with quest XP and
  rewards.

- **Built (session 97, `claude/scheduled-2026-12-15-1809`, needs its hand check).** **Minimap: pin Forges only within 150 m** (Evan, 2026-12-15, launch 2: "the forge icons
  from the tier 2 zones are always visible on the minimap even when I'm nowhere near them.
  Let's cap those to a certain distance away from where I am. I would say probably 150
  meters."). Cause: `ui/minimap.gd` draws every station and pins any past the rim to it
  (`MinimapMath.clamp_to_frame`), whatever the distance. Fix: a new `data/minimap.cfg
  [minimap]` value (e.g. `station_pin_range = 150.0`, metres, horizontal from the player)
  past which a station isn't drawn or pinned on the minimap; within the minimap's radius it
  shows as now, between the radius and 150 m it stays pinned to the rim. The full map (M)
  keeps showing every station. Unit test the distance rule in `MinimapMath`.

- **Built (session 97, `claude/scheduled-2026-12-15-1809`, needs its hand check).** **Chopping and mining: three swings, 50% longer** (Evan, 2026-12-15, launch 2: "the
  gathering time for trees and pickaxes currently is two pickaxe swings or two axe swings. I'd
  like to adjust it so that the duration is actually three swings long. So we should extend
  the time it takes to harvest one node by 50%."). Data edits: `data/gathering.cfg`
  `gather_time` 3.0 → 4.5 for every chop and mine node (node_ore, node_wood,
  node_gloomsteel, node_frostbark, node_cinderglass, node_scorched_cedar; fiber-type "pick"
  nodes stay 1.5), and `data/animations.cfg` `[gather_chop]` and `[gather_mine]` `swings`
  2 → 3 (and their comments: three swings in a 4.5 s gather keeps the same play speed).
  Tradeskill levels and class passives still shorten it by the same fractions. Check that
  tests and the smoke test's gathering/Forge timing still pass (bot gathers take longer).

- **Built (session 97, `claude/scheduled-2026-12-15-1809`, needs its hand check).** **Show the Recall cooldown in the HUD** (Evan, 2026-12-15, launch 2: "We should also add an
  indicator somewhere in the UI that says how long is left. On my uh, recall timer, because
  right now it only tells me once I try and hit recall and it says what the timer is.").
  Cause: the cooldown lives only on the server (`RecallSystem._ready_at`, per character id),
  so the client learns it only from the refusal notice. Fix: the server tells the owner when
  their Recall is next ready (a new owner RPC on `World/Recall` with the seconds left, sent
  when the cooldown starts and when the character joins with one still running), and the HUD
  shows a small Recall indicator (the bound key via `InputActions.key_label("recall")`, a
  countdown "Recall 3:12", "Recall ready" or hidden once ready; placement by eye, e.g. near
  the ability bar or minimap). Drawing only: nothing in snapshots or `PlayerState`.

- **Built (session 97, `claude/scheduled-2026-12-15-1809`, needs its hand check).** **Forge panel: a side window with your resource counts** (Evan, 2026-12-15, launch 2: "when
  we're in the forge, we should have a little side window that exists that shows how many of
  each resource the user currently has. Because right now it's a little unclear."). Add a
  small panel beside `ui/crafting_panel.gd` while it's open: every resource in the bag
  (`slot="resource"` items, icon + name + total count via `Inventory.count_of`, grouped raw
  then refined, tier order), updated when the bag changes (after each craft too). Client
  view only, from the bag the client already gets; nothing new sent. Check it fits beside
  the Forge panel at 1080p and a smaller window (`--crafting-panel`).

- **Built (session 97, `claude/scheduled-2026-12-15-1809`, needs its hand check).** **Bag grid: four fixed, equal columns** (Evan, 2026-12-15, launch 2: "when I'm removing
  things from my inventory, it auto adjusts the width of every single item in the inventory.
  differently. And changes, like, where things are quite easily. We should make it so that, um,
  the 4 columns in the bag have a fixed width at all times and that they're even across, uh, the
  4 columns."). Likely cause (from the code, not measured): the bag is a `GridContainer`
  (`ui/inventory_panel.gd`, `_bag`), which sizes each column to its widest card's minimum
  width, and cards only set `CARD_MIN_WIDTH`, so a long item name or stat line widens its
  column and removing that card shifts every column. Fix: give every bag card the same exact
  width, (inner width − gaps) ÷ columns, computed where `_bag.columns` is set, and make the
  card's text clip or wrap inside it, so cards never resize or move when items are removed or
  added. Keep the column count as it is (4 at his size). Check by eye with
  `--inventory-panel` at 1080p and a smaller window.
- **Note:** `tools/run_local_test.ps1` on Evan's PC has a temporary, uncommitted `--tune` edit
  for this launch 2 playtest; his PC session will revert it. Don't commit or rely on it.

- **Built (session 101, `claude/scheduled-2026-12-16-0610`, needs its hand check).** **Pass --tune settings through the local run scripts** (Claude's suggestion from Evan's
  2026-12-15 playtest call, not his request). He runs the hand checks with
  `tools\run_local_test.ps1` ("Yeah, I'm using run local test."), which has no way to pass
  extra settings to the server or the clients (`param([switch]$NoBot, [switch]$Party,
  [string]$Class)`), so the launch 2 checklist's `--tune` lines needed a hand-edited server
  line. Suggested: add a `-Tune` parameter (a string array) to `run_local_test.ps1` and
  `host_playtest.ps1` that adds one `--tune=<value>` per entry to the server and every client
  it starts (the same values everywhere, as CLAUDE.md requires), so a checklist's tune lines
  can be pasted straight onto the command. Mind `Start-Process` argument quoting (no bare
  quote or space inside one `--tune`). Not built.

### Playtest feedback to build (2026-12-13, main)

From the developer's hand check of main (`0f04a1c`). Build these first, before new items.

- **Built (session 87).** **Lunge slides:** still reads as the body sliding across the ground (round 3's
  two-handed thrust over the dash). Needs feet that step or run with the dash, like
  Shield Charge's running legs, or a lunge clip.
- **Built (session 87).** **Vault in the air does nothing but uses the cooldown:** make Vault ground only: in the
  air the press doesn't start it (no cooldown spent) and stays buffered, so it fires on
  landing if still within the buffer (developer: "Maybe we allow the user to buffer
  it?"). Today it starts in the air as only the 5 m drift.
- **Rising Cut:** the current clip reads as a good parry (move it to Riposte) but needs
  more of an uppercut, an upward slash.
- **Javelin Cast:** the throw clip is good, but the spear faces the wrong way as it's
  thrown: turn it in the hand during the throw so the point leads.
- **Built (session 87).** **Diving Strike:** should look like an eagle diving at its prey (a steep, committed
  dive onto the target).
- **Spear guard:** the body leans too far back and the spear is too slanted: stand
  upright with the shaft level across the body, blocking with the shaft.
- **Built (session 87).** **Light attack:** replace the 420° pirouette with a cross-body swing (the developer
  expects the 3-hit combo to change it, but it's a bad movement now; the combo is only an
  idea in "Later").

### Playtest feedback to build (2026-12-13, session 80 branch)

From the developer's hand check of `claude/scheduled-2026-12-11-1305` (session 80).
Build these with the main-branch list above.

- **Built (session 87).** **Two kinds of spin:** Vortex (Greataxe) and Talon Spin (Dual Talons) are meant as a
  full multi-spin and should turn faster: give them back the old fast code-made spin
  (session 80 removed `Player._spin_offset`; the old one "worked well for it"), with
  several hits over a short span (both have 3 windows now: keep that or add more).
  Whirlwind Edge (Broadsword) and Spinning Staves (Dual Shortstaffs) keep the new slower
  `spin_attack` clip, which the developer likes, and should be **one high-damage hit**.
  Whirlwind Edge already is (1 window, 120 damage); Spinning Staves has 3 windows of 40:
  make it one hit (the damage is a tuning call for the developer; check its projectile
  deflection still covers the spin).
- **Built (session 87).** **Riposte stab:** the `stab_one_hand` counter reads as smashing the enemy with the hilt:
  angle the sword so the blade points at the target and leads the thrust.

### Playtest feedback to build (2026-12-13, sessions 81-82 branch)

From the developer's hand check of `claude/scheduled-2026-12-11-1803` (sessions 81 and 82).

- **Built (session 87).** **Two full swings per gather (wood and ore):** today a chop is 2.0 s and a mine strike
  1.9 s (`data/animations.cfg [gather_chop]`/`[gather_mine]` at `speed` 1.2) against a
  2.5 s gather (`data/gathering.cfg` `gather_time`), so it ends mid swing. Set the gather
  time and clip speed so each harvest plays exactly two whole swings; tradeskill levels
  shorten the gather, so the clip speed should follow the real gather time (the fiber
  clip looks great: leave it).
- **Wood icon:** on the minimap and full map, a bush shape in place of the triangle
  (`MapIcons`).
- **Built (session 87).** **Mouse buttons 4 and 5:** the Keys tab (O) should accept the side mouse buttons (MB4,
  MB5) for actions. Left and right click stay fixed to attack and block.

### Playtest feedback to build (2026-12-13, session 83 branch)

From the developer's hand check of `claude/scheduled-2026-12-12-0610` (session 83).

- **Built (session 87).** **Recall cast pose:** a crouching or sitting animation while the recall casts (there
  is no cast animation now). Needs a clip (Mixamo; `design/animations.md`, the developer
  approves it) or a code pose; seen by others too, like `gather_anim`.
- Later (once the world is bigger than one zone): a screen graphic when a recall covers a
  very long distance (see "Later"; built in session 100).

### To build (developer's decisions, 2026-12-13)

Answers to session 88's questions (decisions in "Decided by the developer (2026-12-13)").
Build these with the playtest feedback lists above.

- **Built (session 89).** **Ruin pillar colliders:** pillars collide as their full box today, but the drawn
  column is ~72% as wide, leaving a few cm of invisible wall at its sides. Give them a
  collider that fits the column (plinth, drums, the fallen drum where there is one), from
  the same layout the model draws, as session 88 did for ruin walls
  (`PropMeshes.ruin_wall_layout`/`ruin_wall_blocks`, `MapProp.colliders`); same rules:
  box or hex prism shapes only, sizes rounded so every machine builds the same, unit
  tested against the model.
- **Built (session 89).** **Rented server reads `data/` beside its binary:** the Dedicated Server export packs
  `data/*.cfg` inside; have the server load a `data/` folder next to the executable when
  one is there (falling back to the packed files), and have `tools/export_server.sh`/`.ps1`
  copy `data/` beside the export. Clients still get the server's tuning on connect as
  today. Update HOSTING.md "Rented server" (and keep it on Tailscale: see the decision).

### Playtest feedback to build (session 77)

Each with what the developer said and the fix agreed on the call.

**Bugs**
- **Built (session 78).** **Camera under the map:** while the camera is under the water (looking up at the sky
  in Mirror Lake) it sometimes drops below the terrain, at random. Find out why (the
  camera's `SpringArm3D` against the lake bed's trimesh?) and fix. Also stop the camera
  at the water surface; no underwater look for now.
- **Built (session 78).** **Gather nodes have no collision:** you walk through Windbent Pines. Give the pines and
  Rustvein Deposits hex-prism colliders like the decor's (enemies' navmesh too);
  Thistlebrush stays walk-through.
- **Built (session 78).** **Tripwire's extra arm:** placing it shows the capsule-era crouch, a code-built arm
  (`Player._reach_arm`, `_show_crouch`) and a squash. Remove it (the ability plays the
  normal swing until a kneel clip exists); check for other leftover code poses.

**Animation**
- **Built (session 79).** **Heavy on the move twists the spine 360°** (the spin plays on Spine1 and up over
  walking legs): clips that spin play whole-body, like dashes (a per-clip setting in
  `[attack_moving]`). Light: the pelvis is too still; let the hips take 30–50% of the
  swing's turn.
- **Built (session 79).** **Shield Charge slides:** run the legs at the dash's speed with the block clip on the
  upper body; a shield bash clip later. Round 3 (merged after the playtest) already
  does this (`[ability_moves]` "guard"): check it first.
- **Lunge plays the heavy's spin-slam:** should be a dash with a full-extension spear
  thrust. Round 3 (merged after the playtest) gives it the two-handed thrust: check it
  first.
- **Built (session 79).** **Guard diagonals glide** (W+A/W+D very visible, S+A/S+D less): blend the forward/back
  clip with the strafe by the movement angle instead of the 50°/130° cut-offs.

**Design changes**
- **Built (session 79).** **Vault clears obstacles:** a real launch in the sim (like knockback launches), peak
  about 3.6 m (two 1.8 m characters), the same 5 m forward/back; i-frames on its first
  part; the spear planted near vertical (a clip or a code pose). Never over the town
  palisade: give the palisade 6 m invisible colliders (stakes drawn as now; they're
  3.2 m) and check the map edge walls' height (both built in session 78). Other walls about that high can be cleared.
- **Built (session 78).** **Second Wind (Ranger Wings capstone) becomes a double jump:** as high as the first,
  free, once per time in the air (an air-jump count in `PlayerState`, reset on landing,
  like `air_dodges`), a wing flap. Today it only skips the roll's 0.3 s cooldown once.
- **Renewal Pulse doesn't heal you from outside it:** done in session 77
  (`data/zones.cfg` `owner_heal` 0).

**UI** (all built in session 78)
- FPS on the HUD debug line, next to ping (`World._update_hud`).
- Floating combat text: numbers over one target mustn't overlap (nudge a new one into a
  free spot, `hit_feedback.gd`), and all of it about 20% smaller.
- A spare-charge indicator on Wing slots ("2" or pips while a spare is ready: Second
  Step's second Ashstep, any extra charge).
- Bigger gathering icons on the minimap and full map (fiber reads only by its colour;
  redraw it if still unclear).
- F3 draws Vortex at 7 m when Maelstrom is learned (the server already uses 7 m).
- Seeker Spark's flight isn't smooth: ease the client copy onto each server redirect
  over a few frames instead of snapping.

**Art tuning** (all built in session 78)
- Lily pads about 75% of their size (reeds stay).
- Grass 10–15% darker (`TerrainShape`; roads, sand and snow unchanged; the map follows).
- House front steps: you walk through them. A thin ramp collider (a box would stop you:
  the body can't climb a step).

**Later**
- A player settings screen: **built (session 81)** with the UI scale and north-up (minimap
  turning) and rebindable keys (session 82); a square minimap **built (session 83)**.
- **Built (session 81):** zoom on the full map, icons growing with it.
- **Built (session 81, clips only; tool models not built):** gathering animations: chopping (axe), mining (pickaxe), picking/shearing (sickle) clips,
  the tools built in code, and a synced gather kind so others see it.
- **Built (session 100):** Diving Strike landing: a dust kick-up (art polish), also Meteor Drop,
  Crashing Leap, Pole Vault and Guardian's Leap.
- **Built (session 100):** a screen graphic (a transition) when a recall covers a very long distance, once the
  world is bigger than Ashvale (developer, 2026-12-13).
- Mixamo downloads (`design/animations.md`; the developer approves each; round 3
  already brought jumps, a thrust, rising and cross slashes, a throw, a leap attack and
  the spear and dual guards): a shield bash, per-weapon sets (two-handers, bow,
  staffs), and new from this playtest: a vault, a kneel (Tripwire), chopping, mining,
  picking.
- Kept as they are: water chest-high at its deepest, minimap rotating by default, view
  radius 60/70 m until a multiplayer playtest gives a reason (5.2.3).

### Decisions to confirm (defaults that were built)

Say "keep" or what to change.

- **Decisions needed from Evan (Act 3 wing abilities, 2026-12-22)** (defaults built; `data/movement.cfg [glide]`, `data/enemy_ashwing_matriarch.cfg [wing_gates]`, `data/loot.cfg [unlock]`):
  - **Level 3 wings** follow the Wing Enhancement you wear (tier 3, Kindled), or become a permanent unlock from quest 3.4?
  - **Gliding in a fight** is allowed (the boss's gap needs it). The story draft said only out of combat.
  - **Glide feel:** hold Space while falling, 8 m/s, up to 2 s, 1 s before the next, no Ember cost.
  - **Boss gates** open to any Wing ability of any class; tearing her fire and the finish need level 3 wings, the mirrors any wings. One player opens a gate for the whole group.
  - **Torn fire** lasts 20 s, so a player alone with slow Wing cooldowns (Mage) isn't locked out for long.
  - **Tier 3 wings don't drop** before quest 3.4, even with tier 3 loot unlocked by The Thaw.
  - **Power:** level 3 gives the glide and the boss gates; damage comes only from the item's own stats. Add more?

- **Decisions needed from Evan (session 105)** (quests and NPCs; values in `data/quests.cfg`, `data/npcs.cfg`, `data/hud.cfg`; story choices in `design/quests.md` "Choices for Evan (pacing)"):
  - **Finale chain:** (a) the second half of act 5, after chain 5 (default: act 5 has 10 main
    quests and less side time than act 4), (b) an epilogue of ~2 h after the five acts, or
    (c) regroup the 30 quests as 4/5/6/7/8 per act?
  - **Act 5 twist:** (a) 5.5 "The Grave of Plumes" with a new reveal, the ledger naming Ashbane
    as Maera's teacher and Ashvale's brazier-keeper before her (default), (b) 5.5 as written
    (his rebirth is borrowed), or (c) 5.3 "The Great Bellows"? If (a), what was Ashbane's name
    before, and is "Maera's teacher" right?
  - **Pacing numbers:** minutes per main quest ~7/13/15/18/19 by act (finale party quests ~25),
    main story 62/53/42/37/65% of each act. Keep, or other numbers / a flat share?
  - **Zone final quests:** merge into each act's last main quest (1.5, 2.5, 3.5, 4.5; default)
    or stay separate? One per zone in tiers 2-4 (default, 4 more to write) or one per tier?
  - **Level cap with this pacing:** level 15 in act 1's hour is ~4 min a level and the cap of 30
    arrives 3 h into 15. Decide the cap with tier 3 (default, e.g. 60) or now?
  - **Quest rules:** a full bag holds a finished quest's reward (one notice) until it fits;
    mastery XP goes to the weapon out at completion; gather objectives count resources, craft
    objectives items made; kill credit as loot (everyone who damaged it); progress counts only
    for the current step; a hand-in NPC adds a last step completed by choosing "Complete" in
    its dialogue; at most 10 quests at once; no tradeskill XP from quests. Keep?
  - **NPCs:** talk range 4 m within 45° of the crosshair; drawn up to 120 m; no collider; F's
    order loot > NPC > node > station; roles "Keeper of the Brazier", "Smith of Ashvale
    Hold", "Warden of the West Gate", "Scholar of Feathercores"; greeting lines and tints in
    `data/npcs.cfg`; Oren by the west shrine rather than in town. Keep?
  - **Quest log and tracker:** J; tracker shows 3 quests, 10 lines, 260 px wide, every active
    quest tracked until unticked. Keep?
  - **NPCs who move on a quest step** (design/quests.md 1.2: Oren walks back to town) need a
    second marker or a move rule; not built. Second marker per spot (simple), or a move rule?

- **Decisions from Evan (world and story plan, 2026-12-14). Answered 2026-12-14: "Keep
  all defaults"** (all nine below; built as §3 T6, T7 and the changed F9; the names,
  roster, materials and quest unlock wait until those tiers and quests are built): Evan's long-term
  plan (4.5 × 4.5 km map; 5 tiers of 100 GS with tradeskill bands 0-20 / 20-45 / 45-80 /
  80-130 / 130-200 and 1 / 2 / 2 / 3 / 5 zones; 10-12 mob kinds and 5-6 bosses; the
  Ashbane storyline) is written up in `design/world.md` (map layout of 13 zones, tiers,
  roster, engine notes), `design/story.md` and `design/quests.md` (the main story as six chains of five quests, one per act and the finale, plus 11 side, tradeskill and zone final quests). A
  target, not build items: nothing in §3 changes until he answers. Defaults to keep or
  change (details in `design/world.md`, "Decisions needed"):
  1. **Five GS bands:** tier 1 100-199 (enemies and crafts from 120, as T1 builds), then
     200-299, 300-399, 400-499, 500-599; drops capped at 599.
  2. **Tier 5 and the GS curve:** main stats slow above 500 (`gear.cfg soft_cap`); keep,
     or move the soft cap to 600.
  3. **Tradeskill cap 100 → 200, unlocks 20 / 45 / 80 / 130** (replaces 40 / 75, the open
     crafted-bands question in session 91); a tier's crafted GS rises across its own
     levels (tier 1 crafts reach 199 at level 20). Until he answers, T1-T3 build with
     40 / 75.
  4. **Character level cap:** keep 30 until tier 3 is built, then decide (e.g. 60).
  5. **Emberwaste:** stays tier 3 but moves north-east in the big map; today's strip
     north-east of Ashvale becomes part of Sunfall Vale (tier 2). F9 holds for this.
  6. **Zone, outpost and landmark names** (10 new zones, 7 outposts).
  7. **Roster:** 6 new kinds (Emberhart, Gloomwisp and Ashwing Harrier hovering within
     melee reach, Forgebound, Corethief, Ashbound Sentinel) and 6 bosses (Old Cinderhide,
     the Rime Warden, the Ashwing Matriarch, the Stillkeeper, the Corewright, Ashbane).
  8. **Tier 4/5 materials** and node XP ×5.5 / ×8.
  9. **Loot unlock by quest:** tier N+1 loot after any final quest of a tier N zone,
     replacing T3's crafting-level placeholder once quests exist (proposal at the end
     of `design/quests.md`).

- **Session 102 hand checks** (`claude/scheduled-2026-12-16-1209`, stacked on session 101's `claude/scheduled-2026-12-16-0610`; all from §4 Known issues):
  1. **Rename a character** (Known issue "no character rename"): log in, select a character,
     click Rename: a "New name" field opens with the current name selected (Rename greyed while
     open). Type another of your characters' names in other case: "The name ... is taken.", the
     field stays open; a 2-letter name or a filtered word is refused before anything is sent.
     A valid name + Enter: "<old> is now <new>.", the list shows it; play it: nameplate and
     party frames use the new name. Cancel or picking another character closes the field;
     Delete still needs two clicks. (`--menu-preview=rename` shows the field with a sample error.)
  2. **Smooth water edges** (Known issue "deep tint follows the grid's triangles"): stand on
     Mirror Lake's bank (−32, −16): the pale shallow strip follows the shoreline in a smooth
     band (no saw-tooth triangles), a faint foam line just off the shore, the water darkening
     gradually toward the middle. Walk LakeBrook and EastBrook: soft edges, the downstream wave
     still runs. Walk in: a light line where your legs enter the water. M: the lake is still
     flat map blue. Low/Medium/High in O: the same look, frame rate unchanged at the lake.
     `data/graphics.cfg [water] enabled=false` brings back the old look. The sand ring painted
     on the ground itself is still per triangle (not changed).
  3. **Navmesh tile borders** (Known issue, measured only, nothing changed): optional: on
     Ashvale pull Husks or Thornlings across a 32 m tile line (one runs at x = 15 just east of
     Ashvale Hold): they chase straight, no stalls or detours; a Shield Wall on the line still
     makes them go round.
- **Decisions needed from Evan (session 102)** (values in `data/`; say "keep" or what to change):
  - Character rename: free, any number of times, from the character list only (never while
    that character is playing), same rules as a new name (unique ignoring case, name filter);
    a change of case alone is allowed; the old name is free for anyone at once. Keep, or add a
    cooldown (e.g. once a week) or keep old names reserved for a while?
    **Answered 2026-12-16 (Evan): a weekly cooldown (see the 2026-12-16 playtest section).**
  - Water look (`graphics.cfg [water]`): pale shore over the first 0.12 m of depth, fully dark
    at 1.1 m, a soft 6 cm waterline, a foam line 0.3 m wide at strength 0.45. Keep, or a
    stronger/weaker foam line?
    **Answered 2026-12-16 (Evan): a touch stronger (see the 2026-12-16 playtest section).**
- **Session 101 hand checks** (`claude/scheduled-2026-12-16-0610`, stacked on session 100's `claude/project-thread-k3vt2h`):
  1. **Weapon cooldowns follow the weapon** (Known issue "newly equipped weapons start with
     cooldowns at 0"): as a Fighter, use a long-cooldown Q/E/R ability, then in K swap that
     weapon out for the third weapon and back within the cooldown: the ability shows the time
     left, not ready. Same through I: equip a weapon item of another type, then re-equip the
     first. Wait the cooldown out while it's off and put it back: ready. As an Assassin, empty
     the Throwing Knives magazine and swap them out and back quickly: still reloading. A class
     change (test tool) and back starts clean. The HUD corrections counter stays 0 throughout.
  2. **Loot feed fallback** (Known issue): shrink the window or raise O → UI scale until the
     right side has no room, then pick something up or gather: the newest feed line shows at the
     top centre, and goes back to the right when you enlarge the window. At 720p with UI scale
     1.5, get several notices at once (a kill with loot plus XP): older lines now wait and show
     once the newer ones expire instead of silently disappearing (their time starts when first
     shown, and not while M is open). Does the delay feel right? Does the top-centre line clash
     with the debug lines or the region banner?
  3. **`-Tune` on the run scripts** (your 2026-12-15 call, Claude's suggestion): run
     `tools\run_local_test.ps1 -Tune 'loot/table_husk/drop_chance=1','recall/recall/cooldown=5'`:
     Husks always drop and Recall is ready again after 5 s. `host_playtest.ps1` takes the same
     `-Tune`; `sh tools/run_local_mac.sh --tune=...` on the Mac. A value with a space is refused
     with a message. Revert the uncommitted `--tune` edit in your local `run_local_test.ps1` first.
- **Decisions needed from Evan (session 101)** (values in `data/`; say "keep" or what to change):
  - Loot feed fallback: when no gap on the right fits a line, show the newest **1** line at the
    **top centre**, 8 px down (`loot.cfg [loot_feed] fallback_lines`, `fallback_top`; 0 lines =
    off). Or put it above the bottom bar instead? Keep?
    **Answered 2026-12-16 (Evan): change. No top-centre fallback; lines wait on the right (see the
    2026-12-16 playtest section).**
  - Feed lines now wait unseen instead of expiring (time counts from first shown). Keep, or
    drop lines that waited longer than some limit?
    **Answered 2026-12-16 (Evan): keep: lines wait, on the right only.**
  - Cooldowns of a weapon taken off keep counting down while it's off (not frozen), and a
    weapon never equipped this session starts ready. Keep?
    **Answered 2026-12-16 (Evan): keep.**

- **Session 100 hand checks** (`claude/project-thread-k3vt2h`, Evan's on-demand run, stacked on
  session 99's `claude/scheduled-2026-12-16-0010`; all from §4 Known issues or the Later list):
  1. **"[F] Mine ..." prompt at UI scale 1.5** (Known issue): in a 1280x720 window with O → UI
     scale 1.5, walk up to an ore node: the "[F] ..." prompt and, once you press F, the gathering
     bar sit above the weapon line and the Q/E/R slots without touching them, and never above
     the crosshair. At 1080p, UI scale 1.0, both sit where they did. (Shrinking, for a very small
     window, was only unit tested.)
  2. **Wading and things in ponds** (Known issue): walk into Mirror Lake: ripple rings spread
     round your legs (more often when running), droplets fly up when you run or roll, nothing
     when you jump over the water. Kill a Husk standing in the shallows: its loot sack floats
     half sunk at the surface and rocks a little, and F still picks it up. Arrow Rain or Meteor
     Fall aimed at the water draws on the surface; Shield Wall still stands on the bottom.
     (`data/graphics.cfg [wading]`.)
  3. **Long recall veil** (Later list): from Coldmarch Watch or a Coldmarch camp, press B: in
     the last moment of the cast an ember glow with rising sparks covers the screen, the town's
     name shows ("Ashvale Hold"), and it fades as you arrive. A short recall (within 150 m of the
     town) shows nothing new; a recall cancelled by moving fades out without a name.
     (`data/recall.cfg [recall] transition_distance`, `[transition]`.)
  4. **Landing dust** (Later list): Diving Strike (Fighter Wings), Meteor Drop (Juggernaut
     Wings), Crashing Leap, Pole Vault and Guardian's Leap kick up a puff of dust and pebbles
     where they land, tinted like the ground, bigger for the bigger slams. Not on a jump or roll.
     (`data/animations.cfg [landing_dust]`.)
  5. **Hit numbers in time with the swing** (Known issue, needs a second player or the bot):
     watch the bot hit a Husk or you: the damage number and flash now show as its swing lands on
     your screen (about 0.1 s later than before), not before the weapon reaches the target. Your
     own hits still show at once. (`data/network.cfg [client] hit_display_sync`, `hit_display_max_delay`.)
  6. **Fade in and out at the view edge** (Known issue): walk out of Ashvale Hold's west gate
     toward the Husks (−55, 72) and on to the Thornlings (−105, 51). Each camp fades up over about
     half a second at ~60 m (nameplate too) instead of popping in. Walk back east until they're
     ~70 m behind and turn: they fade away where they stood. Recall (B): everything at the town
     appears at once. Anything within 30 m pops as before. Weapons pop at half fade (they share a
     material). (`data/network.cfg [client] view_fade_*`.)
  7. **Back-to-back swings blend** (Known issue): as a Fighter beside the training dummy, keep
     holding left click so a second heavy follows the first: no one-frame pop back to the windup.
     With the Spear or Dual Axes (no light combo), tap lights quickly, standing and walking: each
     light eases into its windup and the legs keep walking. Hold the Line pokes back to back flow
     too. (`data/animations.cfg [attack_restart] blend` 0.12 s.)
  8. **Minimap zoom** (Known issue): O → General → "Minimap zoom": right end (40 m) shows just the
     town, left end (160 m) most of south Ashvale with a faint ring at the 60 m view edge (players
     and enemies show only inside it). Defaults puts it back to 70 m. On the Keys tab, "Minimap
     zoom in/out" have no key: bind two free keys, step through the zoom, restart: it's kept;
     right-click a key button clears it.
  9. **Hits stop at walls** (Known issue, server rule): stand against a house wall in Ashvale
     Hold with the training dummy on the other side: a heavy (or, as a Juggernaut, Gale Burst on
     Z) does nothing. Over a
     waist-high crate or barrel, lights and heavies still land. Husks outside the palisade can't
     hit you through the stakes. A Husk coming round a corner into your Hold the Line guard is
     poked as it comes into view. The server's `SUMMARY melee_walls` line counts `blocked=`.
  10. **Navmesh without edge errors** (Known issue): start a server on Ashvale: no "Navigation
      region synchronization had ... edge error(s)" warning; `SUMMARY nav ... polygons=` about
      35k (was 72k). Pull the east Husks (55, 66) across EastBrook's ford and the Seers into
      LakeBrook's channel north of Mirror Lake: they walk straight down into the water to you,
      and still go round crates, gates and a Shield Wall.
  11. **Smoke test with more bots** (tooling, Windows): `tools\smoke_test.ps1 -Bots 6` once, then
      the usual run and `-Party`: all pass, all 6 clients print SUMMARY lines. Nothing to check
      in game.
- **Decisions needed from Evan (session 100)** (every value is in `data/`; say "keep" or what to change):
  - Hits stopped by walls is **on** (`combat.cfg [melee_walls] enabled`): the line goes from the
    attacker's chest (0.7 of its height) to 0.7, 0.95 or 0.4 of the target's (any clear one
    lets the hit through), so low crates are swung over. The Rebirth burst is stopped by walls
    too. Keep?
    **Answered 2026-12-16 (Evan): keep.**
  - View fade: 0.6 s in, 0.4 s out; bodies nearer than 30 m and everything after you move 20 m
    in one go (respawn, Recall) pop as before; weapons pop at half fade. Keep?
    **Answered 2026-12-16 (Evan): keep the values; fix the frame drop (see the 2026-12-16 playtest section).**
  - Hit display waits for the attacker's swing on your screen, at most 0.3 s. Keep?
    **Answered 2026-12-16 (Evan): keep.**
  - Minimap zoom steps 40 / 70 / 110 / 160 m, default 70, closer to the right on the slider,
    the view ring from 100 m, the zoom keys unbound by default. Keep?
    **Answered 2026-12-16 (Evan): keep.**
  - Long recall veil from 150 m away (0 = every recall, −1 = never), 0.4 s rise, 0.7 s hold,
    0.9 s fade. Keep?
    **Answered 2026-12-16 (Evan): keep.**
  - Back-to-back blend 0.12 s (`[attack_restart] blend`), counted as a new swing when the clip
    jumps back 0.15 s or more. Keep?
  - Landing dust on Diving Strike, Meteor Drop, Crashing Leap, Pole Vault and Guardian's Leap
    (not Pounce or Backstep Shot). Keep, or add those two?
    **Answered 2026-12-16 (Evan): add Pounce, not Backstep Shot (see the 2026-12-16 playtest section).**
  - Wading ripples from 0.15 m of water, spray from 4.5 m/s, no sound or slowdown. Keep?
    **Answered 2026-12-16 (Evan): keep.**
  - "[F]" prompt and gathering bar rise clear of the bottom bar first, then shrink to 70% at
    most (`hud.cfg [prompt]`). Keep?
    **Answered 2026-12-16 (Evan): keep.**
  - Navmesh baked without Recast's detail heights (`navigation.cfg [navmesh] detail_heights`
    false): half the polygons, faster path queries, no edge errors; the navmesh can sit up to
    ~4 m above the ground in hollows, so path ends are snapped up or down (`[paths]
    snap_height` 6 m). A few paths changed length (most shorter, the worst one 18% longer).
    Keep?
    **Answered 2026-12-16 (Evan): keep.**
- **Session 99 hand checks** (`claude/scheduled-2026-12-16-0010`, stacked on session 98's
  `claude/scheduled-2026-12-15-1809`):
  1. **Broadsword combo swing 2** (your 2026-12-15 feedback): as a Fighter with the Broadsword,
     stand still and tap light three times. On swing 2 the feet stay planted in the fighting
     stance (no sideways leg turn or glide); only the torso and arms do the rising backhand.
     Then walk and strafe while chaining: on swing 2 the legs keep walking the way you go.
     Watch swing 2 → 3 for a pop. Too stiff from the waist down? Try `[attack_light_2]
     hips_follow` 0.15-0.25 in `data/animations.cfg` (now 0).
  2. **Lunge push-off** (your 2026-12-15 feedback): Spear Lunge's windup is 0.4 s (was 0.25): about
     0.2 s drawing the spear back without moving, then the same 4.5 m dash over 0.25 s; the whole
     ability 0.95 s (was 0.8). Look for the front foot lifting as the dash starts and planting
     as the thrust lands: does it read as a push-off or still a slide? Does the extra 0.15 s make
     it sluggish or easy to dodge? (Middle ground: `windup=0.35`, `dash_start=0.15`,
     `dash_end=0.4`, `[move_lunge] start=0.3`.) The clip has no crouch; a real one needs a Mixamo
     lunge-start clip from your PC.
  3. **HUD at small windows and big UI scale** (Known issue): at 1920x1080, UI scale 1.0, the HUD
     looks exactly as before (full F1 list bottom left, bar centred). In a 1280x720 window with
     O → UI scale 1.5: Q/E/R and Z/C sit left of the minimap, a bit smaller, nothing under it; the
     F1 list sits between the party box and the weapon line, ending "Hide (+N more: Settings)";
     F1 still toggles it. At 1.25 the bar moves left at full size and the list shows more rows.
     Join a party or get a status: nothing jumps or overlaps.
- **Decisions needed from Evan (session 99)** (every value is in `data/`; say "keep" or what to change):
  - Lunge: 0.4 s windup with a still draw-back before the dash (keep, the middle ground above,
    or back to 0.25 s and get a Mixamo lunge-start clip on your PC)?
    **Answered 2026-12-16 (Evan): keep the 0.4 s windup.**
  - Combo swing 2: idle legs with no hip turn (`hips_follow` 0), or let the hips follow a little?
    **Answered 2026-12-16 (Evan): keep (hips still).**
  - HUD at UI scale 1.5 in 720p: the F1 list shows only its first rows plus "+N more"; fine, or
    drop it to a smaller font / two columns? The bottom bar may shrink to 60% (`data/hud.cfg
    [bottom_bar] min_scale`): fine?
    **Answered 2026-12-16 (Evan): keep both.**
- **Session 98 hand checks** (`claude/project-thread-fwx7t8`, built on session 97's
  `claude/scheduled-2026-12-15-1809`; the launch pose's check is under the Rising Cut item above):
  1. **Minimap: fighting enemies** (Known issue): walk toward a camp without attacking: its
     enemies are small, dull red diamonds. Pull one: every enemy chasing or swinging at you
     turns bigger and bright red with a pale edge, drawn on top; leave them past leash and they
     go dull again as they walk home. Press M mid-fight: the same on the full map, with a
     "Fighting" legend entry; also check the square minimap (O panel). Only the round minimap
     was checked by eye.
  2. **Loot feed clear of the minimap** (Known issue): at 1280x720 with a few recipes pinned,
     gather or loot fast so the feed fills: it never covers the minimap, the town "no PvP"
     line, the gear box or the pinned box; with no room it shows fewer lines, newest at the
     bottom. O → UI scale 1.5: still no overlap, fewer lines. At 1080p it looks as before.
- **Decisions needed from Evan (session 98)** (every value is in `data/`; say "keep" or what to change):
  - Launch pose: 70° back at 1 m up, 0.3 m before it counts, 0.35 s to stand back up
    (`animations.cfg [launch_pose]`; 90° would lie flat face up). A player pushed while already
    mid-jump gets the pose too: keep?
    **Answered 2026-12-16 (Evan): keep.**
  - Minimap fighting enemies: bright red 1.35× bigger with a pale rim, idle ones a muted red
    (`minimap.cfg [enemies]`); staggered counts as fighting, walking home doesn't. Is the idle
    red too dim on dark ground?
    **Answered 2026-12-16 (Evan): not too dim, keep.**
  - Loot feed: 5 s per line, 6 lines at most, 8 px clear of the boxes (`loot.cfg [loot_feed]`).
    When nothing fits it shows nothing: fine, or move it left of the boxes then?
    **Answered 2026-12-16 (Evan): keep 5 s and 6 lines; lines that don't fit wait underneath on the right, never elsewhere.**
- **Decisions needed from Evan (session 97)** (every value is in `data/`; say "keep" or what to change):
  - Town safe areas: 40 m around Ashvale Hold and 30 m around the outposts, or one radius for
    every town, or follow the palisade's shape?
    **Answered 2026-12-16 (Evan): keep.**
  - PvP is refused when either player is in town (outside can't hit in, inside can't hit out).
    Keep, or count only the target's position?
    **Answered 2026-12-16 (Evan): keep.**
  - Draw the town safe ring on the full map (M)? (Not built.)
    **Answered 2026-12-16 (Evan): no ring on the map.**
  - Region banner in Ashvale: keep "Recommended level 1+", or hide the line when the minimum is 1?
    **Answered 2026-12-16 (Evan): hide the line when the minimum is 1 (to build).**
  - Full map re-centre key: Home (+ middle click), or another key? With the map open left click
    does nothing and the camera doesn't turn: fine, or should left-drag pan too?
    **Answered 2026-12-16 (Evan): left-drag pans, right-drag doesn't (to build); Home stays the
    re-centre key (no objection).**
  - Recall indicator when ready: keep a dim "[B] Recall ready", or hide it until a cooldown runs?
    **Answered 2026-12-16 (Evan): hide it until a cooldown runs (to build).**
  - Bag cards: the weapon/armor type moved to the second line so long names fit; keep, or put it
    back on top and cut names shorter?
    **Answered 2026-12-16 (Evan): hide the type line; better icons will show it later (to build).**
  - Coldmarch trunks keep their blue tint (`trunk_tint` in regions.cfg); make them plain bark
    like Sunfall's now?
    **Answered 2026-12-16 (Evan): keep the blue tint.**
  - Tier 2 tree crown: steel-blue; bluer, greener, or keep?
    **Answered 2026-12-16 (Evan): keep steel-blue.**
- **Decisions needed from Evan (session 96)** (every value is in `data/`; say "keep" or what to change):
  1. **Salvage amount:** 30% of the item's recipe, rounded down (× 1.25 Rare, 1.5 Epic, 2 Legendary; the main material at least 1), so most Common gear returns 1 ingot (`recipes.cfg [salvage]`). Keep, raise to 40-50%, or round to nearest?
  2. **Salvage where:** anywhere from the bag (built), or only at a Forge?
  3. **Salvage XP:** none (built), or a little of the recipe skill's XP (which also gives character XP, by your rule)?
  4. **Wing Enhancements** have no recipe: they salvage into their tier's fallback (5 linen-type + 2 ingots); keep, refuse them, or give them their own inputs? Crafted gear salvages the same as dropped: keep, or a bonus/penalty?
  5. **Salvage UI:** Salvage and Discard share one "Salvage..." menu on gear cards (a third button crowded the 4-column grid); keep, or separate buttons with wider cards?
  6. **Perk chances:** Common 0, Rare 50%, Epic 75%, Legendary 100%, one perk at most (`perks.cfg [roll]`). Keep?
  7. **Perks not built:** Second Breath, Steady Hands and Quickened change stamina or cooldowns (predicted state); build them as server events, or pick other chest/legs/weapon perks?
  8. **Weapon perks** apply only while that weapon is out (built), or both equipped weapons always?
  9. **Perk details:** Kindling on enemy kills only (or player kills too?); Splinters on blocks from any attacker incl. projectiles, not guard breaks (keep?); Hamstringer melee heavies only (bow/crossbow heavies too?); Ashen Step heals on every evaded hit, each projectile too (add an internal cooldown?).
- **Decisions from Evan (session 95), answered 2026-12-15: keep all six as built** (every value is in `data/`; say "keep" or what to change):
  1. **Model textures (G1e):** fetch the suggested CC0 ambientCG sets with `tools\fetch_model_textures.ps1`,
     pick others, or wait for your own painted set? Tint strength 0.8 (palette dominant, texture grain shows):
     keep, or about 0.6 so the textures' own colour shows more?
    **Answered 2026-12-15: keep:** the CC0 ambientCG sets (fetched on the PC, commit c042cd7), tint 0.8.
  2. **Leaves:** a tiling texture on the low-poly crowns may read as noise: texture the leaves, or leave
     foliage plain (an empty `leaves=` path) and texture only trunks?
    **Answered 2026-12-15: keep** as built: leaves textured (Moss002). Plain leaves = an empty `leaves=`
    in `data/graphics.cfg` (look again in the playtest).
  3. **Stall awnings (cloth):** stay plain, or add a cloth texture slot later?
    **Answered 2026-12-15: keep** plain.
  4. **Tree sway:** 0.2 m at the top of an 8 m tree (subtle): keep, or 0.3 for more motion?
    **Answered 2026-12-15: keep** 0.2 m (look again in the playtest).
  5. **SDFGI (G1g):** if it fits 60 fps, (a) keep it off by default with the opt-in checkbox, or (b) on by
     default on High? High only, or allow it on Medium too? If it costs too much: try cheaper settings first
     (`cascades=3`, `y_scale=50`, `ray_count=8`) or drop it?
    **Answered 2026-12-15: keep** off by default with the opt-in, High only; Evan measures it on his PC.
  6. **Projectile impacts:** a shot that runs out shows nothing (or a faint fizzle?); a blocked projectile
     shows the same spark as a damaging hit (keep, or send the hit result so a block looks different?); the
     burst is 0.28 s with 8 sparks (keep, subtler or punchier?).
    **Answered 2026-12-15: keep** as built (look again in the playtest).
- **Decisions from Evan (session 94), answered 2026-12-15** (every value is in `data/`; say "keep" or what to change):
  1. **Terrain textures (G1c):** fetch the suggested CC0 ambientCG sets with `tools\fetch_terrain_textures.ps1`
     (grass, dirt, sand, mud, rock, frost at 1K), pick others, or wait for your own painted set? Scales
     (metres per repeat) grass 4, dirt/sand/mud 3, rock 6, frost 4; tint strength 0.75; off on Low.
    **Answered 2026-12-15: keep:** CC0 placeholders from ambientCG until Evan paints his own set (G1h);
    the files are fetched on the PC (the cloud can't reach ambientCG), scales and tint as built.
  2. **Coldmarch frost:** 60% of its grass shows the frost layer (rock half that): more, less?
    **Answered 2026-12-15: keep** 60% (look again in the playtest).
  3. **Region moods (G1f):** Coldmarch cool blue-silver sun and sky with a little more fog, Sunfall Vale a
     warm golden sun and ash haze, Ashvale unchanged; fading over 80 m at borders and 2 s after a Recall.
     Keep, stronger, subtler? Should Ashvale get its own mood too?
    **Answered 2026-12-15: keep** as built; Ashvale gets no mood of its own (look again in the playtest).
  4. **Grass (G1d):** 3 tufts of 5 blades per m², 0.25-0.55 m tall, out to 50 m, off on Low and 60% on
     Medium; colours green with a dry tint mix. Denser/sparser, taller/shorter, farther?
    **Answered 2026-12-15: keep** as built (look again in the playtest).
- **Decisions from Evan (session 93), answered 2026-12-15** (every value is in `data/`; say "keep" or what to change):
  1. **Default graphics preset (G1b):** High (built: your RTX 5070 at 1440p) or Medium (safer on friends'
     unknown PCs)?
    **Answered 2026-12-15: change (G1b2 in §3):** default Medium, safer on friends' PCs;
    Evan sets High once in O on his own PC.
  2. **Anti-aliasing on High:** MSAA 2x + SMAA (built), SMAA only (cheaper), or MSAA 4x (crisper edges)?
    **Answered 2026-12-15: keep** MSAA 2x + SMAA, unless the playtest shows High under 60 fps at 1440p.
  3. **Brightness:** the plaza ground reads very pale under AgX: lower `[look]` exposure 1.1 → 1.0, or leave
     it for G1c's terrain textures?
    **Answered 2026-12-15: keep** exposure 1.1 for now; look again once the terrain textures are in.
  4. **Sunfall Vale names (F9):** Lanternford, the Harvest Sundial, the Sunfall River, Goldmere, SunfallPass,
     and the camps Sunfall Fields, Hedgerow, Granary ruins, Ashfield, Millrace, Barrowfield, Stubble Knoll:
     keep or rename?
    **Answered 2026-12-15: keep** all.
  5. **Sunfall colours:** golden as built, more ash-grey, or greener farmland? (Tree trunks come out reddish:
     the tint covers trunks and leaves alike.)
    **Answered 2026-12-15: change (G1b2 in §3):** golden kept, but the tint goes on the leaves
    only, so trunks stay bark-coloured (look again in the playtest).
  6. **The Gloamwarden at Millrace:** keep it (a winter keeper in Coldmarch's story) or a fourth Husk until a
     Sunfall-themed kind exists?
    **Answered 2026-12-15: keep.**
  7. **Tier 2 node looks:** Sunfall's nodes keep Coldmarch's frost-blue look and names (Frostbark Fir,
     Silkreed): one look per tier, or per-region variants?
    **Answered 2026-12-15: keep:** one look per tier for now.
  8. **The Sundial:** a column with a sun disc (built) or a true slanted gnomon (stepped box colliders)?
    **Answered 2026-12-15: keep** the column with the sun disc.
  9. **Water:** one river and one pond (built), or a wider river / a second pond for "river farmland"?
    **Answered 2026-12-15: keep** one river and one pond.
- **Decisions needed from Evan (session 92)** (every value is in `data/`; say "keep" or what to change):
  1. **Loot tier unlock (T3, placeholder):** until zone quests exist, tier 2 loot unlocks once the
     matching crafting skill reaches 20 (Weaponforging for weapons, Armorcraft for armor, the higher one
     for Wing Enhancements), tier 3 at 45 (`loot.cfg [unlock]`; `LootRules.unlocked_tier` is the one
     place a quest gate replaces). A capped drop is the highest unlocked tier, GS clamped to its band.
  2. **Tier 1 drops start at 100:** the band is 100-199, so the weakest drops can be GS 100; enemies and
     crafts still start at 120. Raise drops' floor to 120?
  3. **Tradeskill XP to 200:** the curve kept its shape (base 100 × level^1.5), stretched to the new
     cap: about 38k XP total to level 20, 510k to 45, 2.2M to 80, 7.6M to 130 and 22M to 200. Faster or
     slower?
  4. **Gathering per-level effects halved** so level 200 matches what level 100 gave: −0.2% gather
     time and +0.25% bonus-yield chance per level (were 0.4% / 0.5%). Crafted rarity blends Common 85% →
     30% over 1-200 (was 1-100), never Legendary.
  5. **Recipe levels:** tier 2 weapons 20/23/25, armor 23/25/28, refining 20; tier 3 weapons 45/48/51,
     armor 48/51/55, refining 45. A tier's crafted GS reaches its band's top at the next tier's start
     (20 / 45 / 80).
  6. **Coldmarch palette:** ground Color(0.58, 0.62, 0.72) at 72%, firs tinted (0.55, 0.75, 1.25),
     rocks (0.98, 1.04, 1.18) (`regions.cfg [region_coldmarch]`).
  7. **Gloamwarden tuning (first guesses):** 380 health, staff 55 damage, keep distance 6 m; ward 7 m,
     −30% damage taken while inside, every 8 s; frost 3.5 m, 40% slow for 2.5 s, every 6 s. Placed with
     the Frostgate Husks and the Rimewood Thornlings (one each). Its own camp, more of them, or other
     camps?
- **Decisions needed from Evan (always-visible wings, G1w, 2026-12-14):**
  - **Who has wings:** default every player character (all firehawks) and firehawk NPCs
    later; no enemy kind (Ashbane's creations) unless a kind is said to be a firehawk.
  - **Look:** default one wing shape for every class, the feathers tinted by class colour
    (the Wing Enhancement item could change the tint later).

- **Decisions needed from Evan (session 91):**
  - **Item names (F5):** Gloomsteel (tier 2 metal weapons: Broadsword, Spear, Hatchets, Halberd, Greataxe,
    Maul, Talons, Knives, Gauntlet) and Frostbark (Longbow, Crossbow, Staff, Shortstaffs, Longstaff);
    tier 3 Cinderglass / Embercedar; Silkreed Wraps and Ashbloom Wraps for Firebolts; armor Ringmail
    Coif/Hauberk/Chausses, Wayfarer Hood/Coat/Breeches, Ashplate Helm/Cuirass/Greaves, Ashbloom
    Cowl/Robe/Trousers; Wing Enhancements "Gloaming"/"Kindled" + Plumes (Fighter), Pinions (Juggernaut),
    Vanes (Assassin), Quills (Ranger), Flares (Mage), Halos (Paladin). Keep or rename?
    **Answered 2026-12-14: keep.** Evan asked whether Gloomsteel and Frostbark were two tiers;
    told: both tier 2, metal weapons and wood weapons. He agreed to the names with item 1.
  - **Drop tiers:** an enemy at GS ≥ 190 drops tier 2, ≥ 300 tier 3, 20% of drops one tier lower
    (`loot.cfg [tiers]`); tables still list tier 1 items and the roller swaps each for the same kind at the
    drop's tier, picking between the two armor families evenly. Keep?
    **Answered 2026-12-14: change** (built as T3 in §3): "The tier of loot that an enemy drops
    should be dependent both on their gear score, but also if the player is able to craft that
    type of gear." Thresholds move to 200 / 300 (T1); the 20% lower-tier share stays.
  - **Armor lean:** heavy 1.3× / light 0.75× Padded's armor; leaned affixes 3× as likely (`affix_weights`). Keep?
    **Answered 2026-12-14: keep** ("Yeah I think this makes sense").
  - **Crafted bands:** tier 1/2/3 GS 100-150 / 175-300 / 300-450, moving linearly from the tier's start
    level (1/40/75) to level 100, a 10 GS spread; this raises a level-100 tier 1 craft to 140-150 (was
    130-140). Recipe levels tier 2 weapons 40/45/50, armor 45/50/55; tier 3 75/80/85 and 80/85/90; same
    material counts as tier 1 with that tier's refined materials. Keep?
    **Still open (2026-12-14).** Evan asked what this meant and was told: a craft's gear score
    rises with the crafting level, tier 1 from level 1 to 100, tier 2 recipes from level 40,
    tier 3 from 75. With his new bands (T1: crafted 120-199 / 200-299 / 300-399) a level 100
    tier 1 craft reaches about 190-199. He hasn't said yet whether to keep the unlock levels
    40 / 75 (and the recipe levels above); build T1 with them meanwhile.
  - **Coldmarch (F8):** names (Coldmarch Watch, Frostfang Stones/Hill, Rimewater, Frostmere, Hoarstone
    circle, Rime Hollow, North Knoll, West Fells), the camp gear scores 195-295, one spawn point at the
    Watch's centre instead of a separate shrine, and the palette (ground 45% toward grey-green, 97% pines,
    40 m blend; `data/regions.cfg`). Keep or change?
    **Answered 2026-12-14: change** (T1, T4): "Adjust gear score to match above, and lets make
    the color pallet more blue / silver to match the name." Names and the one spawn point kept.
  - **A fifth enemy kind?** `design/enemies.md` proposes the Gloamwarden (buffs campmates, slows players
    nearby; needs enemies that place zones). Build it, or keep reusing the four kinds?
    **Answered 2026-12-14: build it** (T5): "I like this idea, I also think once we get to building
    the tier 3 zone, we will want to create flying / hovering enemies. They will need to be close
    enough to the ground that melee attacks can reach them though." (Hovering enemies: §3 direction.)
- **Decisions needed from Evan (session 90)** (the tier plan is `design/progression.md`; every value is in `data/`):
  - **Names:** regions Coldmarch (tier 2) and Emberwaste (tier 3); outposts Coldmarch Watch and
    Cinderfall Camp; materials Gloomsteel / Frostbark / Silkreed (tier 2) and Cinderglass /
    Embercedar / Ashbloom (tier 3) with their nodes and refined names; armor families Ringmail
    (heavy) and Wayfarer (light) for tier 2, Ashplate / Ashbloom for tier 3. Keep, or rename?
    **Answered 2026-12-14: keep** ("those names look good!").
  - **Bands:** enemy GS 120-185 / 190-300 / 300-450; crafted GS 100-150 / 175-300 / 300-450;
    gathering level 1 / 40 / 75; node XP ×1 / ×2 / ×3.5. Keep?
    **Answered 2026-12-14: change** (T1): "can we make it a bit more clear based on the numbers?
    So 120-199, 200-299, 300-399? Crafted gear should follow the same bands." Gathering levels and
    node XP unchanged. Later: enemy difficulty shown as a level (§3 direction).
  - **Map size and layout:** 800 × 800 m (x −400..400, z −600..200), the old west/east edges
    kept as ridges (the side strips become valleys behind passes), ridges 40 m high and 35 m
    wide, passes 14 m clear; or open the side edges up? Decor 2000 trees / 620 rocks?
    **Answered 2026-12-14: keep.** Long term one large world; graphics quality before the map
    grows further (§3 direction).
  - **Region banner:** once on joining and on every crossing (3 s), or only on crossings?
    **Answered 2026-12-14: keep** ("Awesome, I love this").
  - **Locked nodes:** shown greyed with the level (now), or hidden until you have the level?
    **Answered 2026-12-14: keep** greyed with the level ("Perfect").
  - **Tier 2/3 nodes:** same charges and yields as tier 1, longer gathers (ore/wood 3.5 / 4.0 s,
    fiber 1.8 / 2.0 s), slower respawns (90/70 s, 120/90 s). Keep?
    **Answered 2026-12-14: change** (T2): "Let's make the gather speed the same for these, and only
    have them locked behind level."
  - **Startup navmesh bake** is now ~4 s on the server (676 tiles, mostly empty ground): fine,
    or bake only tiles near camps (a later item)?
    **Answered 2026-12-14: keep** the ~4 s bake ("Awesome").
- **Decisions needed from Evan (session 89):**
  - **Which server reads the outside `data/`:** only an exported build running as a server
    (or any run given `--data-dir=PATH`); clients never read a folder beside their own
    binary (the server's tuning replaces theirs on connect). Fallback is per file: a
    folder with only the edited files works. Keep?
  - **Pillar colliders:** hex prisms inside the drawn octagonal drums (a player can sink up
    to ~9 cm into the stone on a flat side, never bump air), or slightly larger hexes
    (no sinking, up to ~3 cm of invisible wall at the corners)?
- **Decisions needed from Evan (session 88):**
  - (Rented server tuning, rented server exposure and ruin pillars: answered 2026-12-13,
    see "Decided by the developer (2026-12-13)".)
  - **Navmesh tile size:** 32 m (`[navmesh] tile_size`; 0 = one tile as before). Keep.
- **Decisions needed from Evan (session 87):**
  - **Clips downloaded 2026-12-13** (`af83bf6`: Lunge, Rising Cut, Diving Strike, the
    recall kneel down/loop/up, Tripwire's kneel down/up) aren't wired: session 87 built
    code versions first (running legs, an uppercut with a spine bend, a head-first dive,
    a kneel from the plant clip). After the hand check, say which clips to swap in.
  - **Diving Strike:** the steep dive is drawing only, over the same path; a truly
    steeper dive needs the sim's dash timing changed (the body's real path).
  - **Light:** every weapon's light shares the chop clip's cross-body cut until the
    Broadsword combo / per-weapon clips; ranged lights cut too.
  - **Spinning Staves:** one hit of 120 damage, block stamina 36 (was 3 × 40 / 12).
  - **Vortex / Talon Spin:** one full turn (`[move_fast_spin] spin_turns` 1); more?
  - **Gather time:** ore and wood 2.5 → 3.0 s at level 1 so two swings aren't rushed
    (`data/gathering.cfg`).
  - **Combo (session 87 cont.):** window 0.35 s; step 2: 85 damage, no stagger, 20 block
    stamina, 0.15 / 0.12 / 0.3 s, 1.8 m; step 3: 120 damage, 0.2 s stagger, 30 block
    stamina, 0.25 / 0.15 / 0.45 s, 2.0 m, move ×0.3. The chain's damage per second is
    about the same as step 1 repeated (143 vs 140), so the finisher's stagger is the
    reward: keep, or more damage? Clips: step 2 = `cross_slash`'s second cut, step 3 =
    `gather_mine`'s overhead.
  - **Streams:** widths 3 / 3 / 2.6 m, depth 0.45 m, reeds, downstream wave 0.9 m/s;
    LakeBrook starts at the north ridge's foot (higher up its banks went over 40°) and
    runs nearly flat at lake level for its last ~70 m; should wading slow players?
  - **Clip speed:** Tripwire's kneel plays ~4× real speed (fits its 0.3 s windup).
  - **Test bots:** the smoke bot slots Vault in place of Skewer (to press Vault in the
    air); bots accept every trade request.

- **Loot and gear:** F takes every drop in reach at once (no loot window), not while
  defeated; a discarded item is deleted. Damage over time earns a loot roll; a Husk that
  walks home and heals forgets who hit it. Armor grows on the weapon gear score curve;
  affixes grow linearly. Armor doesn't reduce damage over time. While equipping you walk
  at full speed, a stagger doesn't interrupt it, and raising max health doesn't heal.
- **Assassin:** Feint reads blocks, guard breaks and dodges (players) or a Husk
  mid-swing; Primed lasts 4 s and is used even by a blocked hit. Marked's bonus needs a
  melee hit; Venom Coat's poison rides on Talon hits too. Festering Wounds cuts healing
  on players only; Endless Flurry's free fan uses no cooldown. Dazzled = −25% damage
  dealt + `blind` 0.6 (60% white haze on players, 60% misses for Husks) + a Slow.
- **Ranger:** no charged-shot mechanic (the Longbow heavy is the full draw); no crossbow
  magazine (the light bolt's long recovery is the reload); Loaded Chamber = 2 s since
  your previous shot. Overheat has no lockout; Quick Reload's slow rides on any weapon's
  next hit. Ignite uses up the stacks even if the hit is blocked. Running Shot covers the
  Longbow's lights and heavies only.
- **Zones:** zone damage works like damage over time (no block, crit, armor or backstab).
  Mirror Image became a burst as the decoy ends (decoys can't be hit). Since session 85
  a zone already out is sent to a client that joins or comes into range later.
- **Mage:** Clear Mind = an ability within 3 s of landing a heavy refunds its Ember (no
  charge meter); Wildfire Spread = your Burn zones grow 15% per pulse up to 2×. Mending
  Beam doesn't heal you; Ward shields you too. Ward absorbs hits only (not damage over
  time or zones), and a fully absorbed hit still staggers. Silence does nothing to Husks.
- **Paladin:** Rush to Aid and Guardian's Leap go straight ahead (no ally targeting);
  Guardian Wing links allies in a 12 m line. Spinning Staves and Staff Spin deflect
  projectiles from any direction. Phoenix Blessing's extra Rebirth is taken back after
  30 s if unused; Kindle Life raises at 30% health without using their Rebirth.
  Guardian Link moves 30% of hit damage (not damage over time or zones).
- **Charges and knives:** a spare charge lets you reuse something while its cooldown
  runs (a Wing spare doesn't restart it). Embedded knives have no visual.

- **Progression (sessions 54, 57, 58):** character level cap **30** (session 58; weapon
  mastery cap 20); XP curves 400 × L^1.5 (character, ~756,000 XP to 30: about 15,000
  Husks, so later enemies must give more) and 200 × L^1.5 (each weapon, ~135,000 to 20).
  A new character starts with **3 points per weapon tree and 3 Wing points**, then 1 a
  mastery level (that weapon's tree) and 1 a character level (Wings): at level 1 each
  weapon keeps at least one of its default abilities, usually two, and Wing abilities
  stay slotted. **The Wing tree costs 22 (every branch 11; session 60: capstones 4,
  tier-3 passives 3) and its budget is the whole tree, full at level 20.** Levels 21–30
  give a **class bonus** point each instead (10 at 30): Juggernaut +20 max health,
  Fighter +1% damage, Assassin +1% movement speed, Ranger −2% dodge stamina, Mage −2%
  Ember cost, Paladin +2% healing per point. A weapon tree is full at mastery 17. Husk: 50 character XP and
  40 mastery XP per kill (8 kills to level 2), 15 XP per gather; the training dummy
  gives none. Every contributor gets the whole kill XP (like loot); mastery XP is split
  by damage per weapon, and damage over time and projectiles count for the weapon out
  when they land. Only kills give mastery XP (not damage to players or the dummy). A
  build over its points is cut automatically on join (no message beyond the K panel);
  existing characters come back cut to their levels' points. Unknown weapon ids in a
  save are kept (a renamed weapon starts over).
- **Mage (session 60):** Mending Beam heals you 75% of each pulse (beam on an ally or not)
  and Renewal Pulse 75% when you're outside it; Ward (a shield) unchanged. **Sapping
  Pulse** replaces Life Spore (Siphon tier 2): 4 m pulse, 50 damage, Sapped 6 s; your
  next light or heavy on a sapped target (projectiles too, not abilities) deals +40%
  and heals you half of that hit. Lifeweaver now heals, Siphon damages and drains.
- **Ashvale (session 64):** the name; town in the south, difficulty rising north; a
  respawn goes to the spawn point nearest where you fell (town or one of 3 shrines),
  a new arrival always to the town; Husks have no camp (no group pulls); the training
  dummy is in town. Map edges are mountains plus invisible walls. Fog from 90 m.
- **Names (session 58):** a blocked-word list (`data/name_filter.cfg`) for account and
  character names: words refused anywhere, short ones only as the whole name, and an
  allowed list ("Peacock", "Dickens", "Annalise"). A refused name says only "That name
  isn't allowed." Deleting a character takes two clicks on Delete and can't be undone.

- **Enemy camps (session 62):** names Thornling, Cinder Seer, Cragmaw (ids `thorn`,
  `seer`, `crag`); 2 + 2 + 1 placed (snapshot room: `-Bots 6` max 1277 of 1360 bytes,
  so one or two more enemies at most before interest management). Kind GS 125 / 135 /
  160, camps placed at 140 / 150 / 180; loot bands around the enemy's GS −15/+25,
  −15/+25, −10/+20 (Husk −19/+20 = its old 101–140), within GS 100–700; same item pool
  as the Husk, the Seer leaning to casters and Wing Enhancements; drop chances
  (halved at your request) 22.5% / 30% / 50% ×2, Husk 30%; kill XP 40 / 70 / 220,
  mastery 30 / 55 / 160 at the kind's GS (scaled up at the camps); respawn 12 / 15 / 45 s.
  **Scaling rates** (`data/scaling.cfg`, per 5 GS): health +1.6%, damage and block
  stamina damage +1.12% (the gear curve), XP +1.6%; nothing else scales. Rarity odds
  don't rise with GS yet. Aggro 9 / 10 / 7 m so nobody
  walking by is pulled; a camp fights together (pulling one alerts the rest, not other
  camps or Husks). Seer orbs hit players only, blockable and parryable, never other
  enemies; a blinded Seer's cast fizzles. Every kind still hits and is hit with the
  Husk's capsule (the bigger Cragmaw too). A stagger during a swing's recovery now
  starts that enemy's cooldown (the Husk too).

- **Class-leaning drops and craft XP (session 62 feedback):** loot.cfg `[drops]`
  `own_class_weight` 3 and `other_class_weight` 0.1 (a Fighter's Husk drops: ~62%
  Fighter weapons/Wing Enhancements, ~30% armor, ~8% other classes'); character XP =
  0.6 × the tradeskill XP of every gather and craft (a gather still gives 15), even
  when that tradeskill is capped. The Thornling's death leaves some parts uncoloured
  (fine, you said).

- **Session 69 defaults:** health regen counts "out of combat" with the Ember's combat
  timer (any damage dealt or taken, even blocked; healing doesn't count), starts after
  10 s, 1% max health/s (`data/combat.cfg [health_regen]`), scaled by a
  `health_regen_pct` gear stat and statuses' `health_regen` (none use them yet);
  regen gives no Ember or threat. The **Rebirth burst** (`data/ember.cfg [rebirth]
  burst_*`) hits hostile players and enemies within 3 m (2 m up or down) for 20% of
  their max health, through damage-taken statuses but no block, i-frames, armor or
  crit; it can kill and earns loot/XP like any hit. **Gathering passives**
  (`[gathering]` in the class files): ore for Fighter (Steady Pick), Juggernaut
  (Stonebreaker) and Assassin (Vein Sense); wood for Ranger (Woodsman), Mage (Emberwood
  Sense) and Paladin (Grove Keeper), picked from what their weapon recipes use; nobody
  leans to fiber (only armor uses it). Each is 15% faster gathering and +10% chance of a
  bonus unit on that skill, so every node of that skill (future ore/wood/fiber kinds
  too). **Pins:** up to 6, per machine (not per character, not saved on the server).
  The result window shows only crafted gear (not refined materials); Discard deletes
  the item like the I panel.

- **Trade window (session 84):** a secure trade window (both confirm), not droppable bag
  items. Y/N answer a trade request only when no party invite is waiting (no separate
  keys). `data/trade.cfg`: range 6 m (cancelled past 8 m), requests time out after 20 s,
  up to 10 bag slots per side, out of combat only (combat cancels an open trade). Closing
  the panel any way (Esc, Cancel, opening I/K/P/the Forge) cancels the trade. A confirm
  counts only for the offer it saw (a change in between is refused: "The offer changed").
  A failed swap (item gone, no room) moves nothing and keeps the trade open; both
  characters are saved at once in one transaction after a trade. One-sided gifts allowed;
  an item mid-equip isn't locked (traded away, the equip just ends).

**Decided by the developer (2026-12-13)** (the scheduled runs skipped these until now):
- **Built (session 87).** **Gathering tools:** build a simple low-poly axe, pickaxe and sickle in code (like the
  weapons, `MeshBuilder`), held in the hand while the chop, mine and pick clips play.
  The developer's own models may replace them later.
- **Shield bash and kneel clips** (rejected 2026-12-11): a session on the developer's PC
  searches Mixamo with his login (`design/animations.md` search terms) and shows pose
  strips for him to approve, as on 2026-12-10/11. Scheduled runs don't download clips;
  until then Shield Charge keeps the guard and Tripwire the heavy.
- **Light attack combo:** a New World-style 3-hit light chain, **Broadsword only** first
  (timings in `data/weapon_broadsword.cfg`, the chain step as synced sim state); his hand
  check decides whether other weapons get one.
- **Streams on Ashvale:** shallow and wadeable like the ponds, crossed anywhere on foot,
  no bridges (needs a finer ground mesh along each stream).
- **Recall** (session 83): keep 8 s cast, 300 s cooldown, out of combat only.
- **Trade window** (session 84): keep as built (6 m, 10 slots a side, 20 s requests, out
  of combat only).
- **Login limits** (session 83): keep as built (5 failures in 60 s lock the name for 60 s,
  20 per address, 300 s to log in).
- **Rented server tuning** (session 88): the dedicated server reads a `data/` folder beside
  its binary, so tuning is edited in place with no new export (developer: better in the
  long run). To build: see "To build (developer's decisions, 2026-12-13)".
- **Rented server exposure** (session 88): keep playtests on **Tailscale**, installed on the
  VM; don't open the server to the internet for now.
- **Ruin pillars** (session 88): give them a **narrower collider** fitted to the drawn
  column, like the ruin walls got in session 88. To build: see "To build (developer's
  decisions, 2026-12-13)".
- **Built (session 87).** **Entity cap per snapshot** (session 85): **replace the cap with rotation** (developer:
  visibility by distance only, never hiding anyone, e.g. 20 players within a few metres).
  When a crowd doesn't fit one packet, each snapshot carries the nearest entries plus a
  turn for the rest, so everyone in `enter_radius` stays drawn and the farther ones update
  every 2nd or 3rd snapshot (interpolation covers the gaps; party members every snapshot;
  a client must keep an entity that skipped a snapshot, removing it only when the server
  says it left view).
  `max_players`/`max_enemies` stop hiding entities. Later: smaller entries (only what
  changed since the client's last acknowledged snapshot, tighter positions, ~30-50 bytes a
  player) so a crowd fits without rotating.

**Decided for Milestone 3 (session 45):**
- **Gathering key: F**, the same as loot pickup (one interact key; the prompt says
  which it will do).
- **Durability: skipped** for now (can come later as its own step if the economy
  needs a material sink).
- **Item weight: later**, once a town with storage exists (item 5), not in Milestone 3.
- **No tool items:** everyone can gather every node type; tradeskill level decides
  speed and yield (and later which tiers you can gather).

### Known issues

Gameplay:
- A heavy's hitbox can hit both Husks at once when they stand together. (Fixed in session 100: melee,
  beam, radial, Hold the Line and Rebirth-burst hits need a clear line through the world,
  `combat.cfg [melee_walls]`, so they no longer pass through crates or walls.)
- (Fixed in session 95: projectile impact bursts (`ProjectileImpact`, `projectiles.cfg [impact]`), and an own throw no longer drawn twice when the server's spawn arrives late.)
- Statuses only tick while a player's inputs arrive (keeps prediction exact; a lagging
  player's bleed pauses). Bloodlust survives a weapon swap.
- Blocked hits never push; bodies pass through each other when knocked back.
- Crashing Leap's height is cosmetic (can't reach ledges). F3 shows other players'
  ranges at their base (clients don't know others' builds). Hold the Line's poke
  (session 82) shows about one round trip late to the holder (it's a server event).
- (Fixed in session 101: a weapon taken out of the loadout and put back keeps its cooldowns and knife reload, less the time it was out: `StowedWeapons`. A weapon never equipped yet still starts ready.)
- The greataxe model is mostly hidden behind the body from the follow camera.
- (Fixed in session 85: drops no longer land inside crates or behind walls; `[drops] spot_*`.)
- (Fixed in session 87: the smoke test's trade check failed about one run in three: a bot
  with no resource left in its bag declined every request and never confirmed, and only
  the lower peer id asked. Bots now accept every request, confirm once either side has
  offered, and the higher id asks too after 6 s; 3 of 3 runs completed a trade.)
- (Fixed in session 80: holding Space no longer keeps jumping; `[jump] repeat_while_held`.)
- Saving (session 51): a killed server (Ctrl+C, a crash) loses up to `[save] interval`
  (60 s); closing it normally or `--quit-after` saves everyone. Leaving mid-craft loses
  that batch's finished pieces (inputs kept). Health, Ember, cooldowns, position and
  ground drops aren't saved. After the in-game class change (test tool) the other
  class's build is saved but refused on the next join (the stored class didn't change).
- Accounts (session 50): (a failed-login limit and a login timeout since session 83); the in-game class change (test tool) doesn't change the stored class. (Characters can be deleted and, since session 102, renamed on the character list.)
- Hostile players in PvP walk through Shield Wall (players share one collision mask).

Maps (session 64):
- (Fixed in session 88: the navmesh is baked in 32 m tiles, `data/navigation.cfg
  [navmesh] tile_size`; Ashvale startup ~0.65 s, a wall is cut out ~0.1 s after it goes
  up instead of ~1 s. Edge connections are off on the navigation map; paths over
  ~290 m can stop short at Godot's 4096-polygon search limit.) (Fixed in session 100:
  Ashvale's bake warned "2 edge error(s)" (Recast's detail mesh on steep banks); now baked
  without detail heights, path ends snapped onto the navmesh, `navigation.cfg`.) (Closed in
  session 102, measured: the ~227 unjoined tile-border edges are where the walkable area ends
  at a tile border, nothing on the other side to join; 0 short paths or detours in 3000
  border-crossing pairs vs a one-mesh bake, Shield Walls block 19 of 19. Edge connections
  joined 17 more and slowed map sync to ~5 s, so `navigation.cfg` stays as it is.)
- Interest management: enemies and players appear at 60 m, which an open map shows
  more than the walled test map did (the fog starts at 90 m). Since session 100 they fade
  in and out there (`network.cfg [client] view_fade_*`) instead of popping.
- (Fixed in session 88: ruin walls collide as stepped boxes under their broken tops.
  Since session 89 ruin pillars collide as their column: plinth box, hex prisms
  for the moulding, drums and a fallen drum.) The smoke test's gathering check failed once in
  session 75 (the bot's one gather cancelled, so nothing to craft; the test map has no
  props); the rerun passed.
- No ambient sounds; roads are colour only. Trees sway since session 95 (`[tree_sway]`). Houses have no interiors (solid boxes, as
  before). The gates are always open (no closing doors).
- (Fixed in session 104: every palisade gate is `gate_width` (8 m) between its posts and
  centred on its direction; it was 6 m east and 9 m west and north.)

Networking:
- Snapshots fit one packet up to about 6 players and 8 enemies **in view** (6 bots,
  everything in view: 1,277 of 1,360 bytes). Interest management (session 63) keeps
  far ones out; since session 85 a crowd is capped (5 other players, 7 enemies, nearest
  first, party always kept; then a 1360-byte trim). Since session 82 hits,
  projectiles, zones, shock rings and pokes go only to clients that see them or are near
  (`[interest] event_margin`); since session 85 a zone already out catches up a client.
  The smoke test's small map culls none (`events_culled=0`); gather node states still go
  to everyone.
- Lag compensation covers melee, beams and ally support only: projectiles, zones, shock
  rings and the beam's aim raycast use current positions. It favours the attacker: at
  high ping a target can be hit just after reaching cover (capped at `max_rewind`
  0.35 s). Untested with real latency (localhost rewinds ~8 ticks).
- The code version check (session 61) can't tell an old exe (from before it) apart
  from a silent connection: those get "Disconnected from server." after 10 s
  (`[server] version_timeout`), not the message. Exports from now on get the message.
- (Fixed in session 100: hits others land show when the render clock reaches their tick,
  `HitDisplayQueue`, `[client] hit_display_sync`.)
- (Fixed in session 104: the few small unexpected corrections at seq 7–10 right after
  spawning. A reconcile restored an in-air `PlayerState` but left the body's own floor flag
  set from the client's earlier landing, so the replay snapped to the floor ticks before the
  server landed; `PlayerMovement.match_floor_flag` now sets the flag both ways. A focused
  repro went from 32 of 50 client runs with a correction to 0 of 50. The smoke test still
  tolerates ≤5.)
- When 9 bots quit at once the server had one ~100 ms tick (disconnect handling).

Testing:
- (Fixed 2026-12-21, branch `claude/project-thread-45z0ln`.) The party smoke test failed on
  and off (3 of 21 runs on main `8605e78`, 3 at a time on 4 cores): all test-bot timing, no
  gameplay bug. (1) The bots' schedule and run length counted from launch, but they join
  7-16 s later on a busy machine, so the first fights were skipped (no gear, loot or air
  dodge); both count from joining now (`World.bot_time`, `--quit-from-join`). (2) Bots only
  swung at an ally when no enemy was near; it's scheduled now (`_bot_ally_swing`). (3) One bot
  quitting over 1 s before the other read as "not in a party" (`PartySystem.summary_members`).
  (4) The restart bot could start a gear change as it joined, which refused its Recall; and
  when the server also dropped an input at that moment (full queue after a loading hitch) the
  gear lock ended up one tick apart, a counted correction. The bot now waits for its
  Recall, and the check allows one correction per input the server logged as dropped.
  (5) A run with few or late kills could end with nothing picked up or put on: a bot walks to
  its first drop (`LootSystem.bot_fetch_move`) and puts its first piece on right away.
  Still there: about 1 bot in 40 gets one 1-6 cm correction (cause unknown, both seen
  right beside a gather node's collider; within the ≤5).
  In the 48 s runs of PRs 10-12 together: 4 of 56 bots, one each, 3-10 cm. (2026-12-22:
  put down to the two machines' physics settling a body under a millimetre apart, which a
  crate's corner grows; the client now takes over such tiny differences at once, see
  "Hair rewinds" in CLAUDE.md. 0 corrections in 16 bots since, not proven gone.)
- The smoke test's former luck checks (guard hit, player/enemy knockback, death +
  respawn, bleed tick, gather) are now scheduled by the bot (session 53): a failure there
  is real. (Session 100: `-Bots 4` and `-Bots 6` pass on Linux: duel partners paired by
  sorted peer id, `BotPairs`; the server waits for clients to leave, `--quit-grace`.) "An enemy was moved by force" can be met by the
  training-dummy push, not only a Husk.
- (Session 80: the client now takes its party size 1 s before `--quit-after` ends,
  so the following no longer fails `-Party`.) Linux only: two bots quitting at the same instant print `party_members=0` for one of
  them (session 76: in 3 of 4 `-Party` runs on 4 cores, on the unchanged base commit too;
  the party formed, the other bot's disconnect dissolved it before the summary);
  `-Bots 6` on 4 cores needs the server to quit later (seconds + 8) or late clients miss
  their summaries (fixed in session 100: `--quit-grace=25`).

Water and maps (session 76):
- (Streams since 2026-12-13.) The sand ring on the ground follows the grid's triangles (zig-zag
  edges; the water's own shallow/deep tint is per pixel since session 102, `graphics.cfg [water]`); no slowdown or swimming (wading ripples
  and spray, drops floating and zones drawn at the surface since session 100).
- Minimap: the picture is taken once at load. (The minimap zooms since session 100: O panel
  slider, optional unbound keys; the full map since session 81.)
  (Session 98 fixed the loot feed reaching it at 720p and the one-red enemies.)
- Loot feed (session 98): if no gap on the right fits even one line (a tiny window or a
  huge UI scale) it shows nothing until room frees up, so a notice can go unseen. (Fixed in session 101: the newest line falls back to the top centre, `[loot_feed] fallback_*`, and a line's time starts when first shown.) At UI
  scale 1.5 and 720p the keybinds list overlapped the debug text and the party box, and the
  Wing slots ran under the minimap (fixed in session 99: `HudLayout`, `data/hud.cfg`). (Session 100: the "[F]" prompt and gathering
  bar rise clear of the bottom bar too, `hud.cfg [prompt]`.)
- Spinning abilities walk the legs while they spin (feedback item 5); back-to-back
  swings of the same clip blend since session 100 (`[attack_restart]`).

Housekeeping:
- Placeholder swing/flash/damage-number constants live in `player.gd` (to be replaced
  by animation and VFX).
- This repo has a local git `user.name`/`user.email` (no global identity configured).

### Design research (2026-12-12)

Source: Claude Doc "Newer World: MMO world design research" (https://claude.ai/artifact/2mGSB14BU96TwDotYwjgmK).
Research across New World (dev ended Oct 2025, servers close 31 Jan 2027), WoW, GW2, ESO, FFXIV, Albion,
Valheim, Ghost of Tsushima, Breath of the Wild, Skyrim and Star Wars Galaxies.
This part does not change the build order in §3. Items below are suggestions for Evan to accept,
reorder or drop; once accepted, they join the build order one at a time under the §3 rule.

Key findings:
- New World's biggest world complaint was travel: long empty runs, no mounts, paid and capped fast travel.
  Mounts (Oct 2023) were its most praised fix.
- Several New World launch problems were spawn and node rules: duplicate mass spawns, last-hit or
  last-skin credit, and single-gatherer nodes that groups raced for. Fixed node routes fed bots.
- Stylized art ages better than realism; identity comes from colour, silhouette and landmarks.
- Successful large worlds are hybrid: hand-placed layout, roads, camps and nodes, with rule-based
  scatter for grass, trees and detail.
- Place something that pulls the player on every 30-40 s of travel; one tall landmark per region
  visible from town.

Suggested next steps (suggestions, not yet accepted):
Now:
1. Lock movement metrics: run speed, Second Wind, vault, wing reach. Test palisade, ruins and leash
   zones against the full movement kit before more world building.
2. Capped server spawners: per-spawner slot count and live cap; point test bots at the caps.
3. Leash never reaches town: camp-to-wall distance > leash radius + margin; leash measured from the
   spawn anchor; on evade, return invulnerable, full heal, no re-aggro.
4. Placement validation tests: every node and spawn point reachable on the navmesh, outside
   colliders and outside the palisade.
5. Node sharing and respawn pools: wood and fiber per-player or multi-tap, rare ore shared; respawn
   at a random point from a hand-placed pool with jittered timers.
6. Minimap node rules: show only discovered or nearby nodes, distinct icon per type and rarity.
Next:
7. Shared tagging and credit for everyone who contributed.
8. Danger gradient from the gate: Husks near town, Thornlings mid-ring, Cinder Seers at the Seer
   circle and north-east ruins, rare resources near elites.
9. Gameplay colour reserve: one glow colour per enemy family, outlined telegraphs matching hit areas,
   node glint; keep those hues out of environment art.
10. Landmarks on a 30-40 s rhythm; log time between points of interest with bot runs.
11. Colour script per place (Mirror Lake, meadows, ruins).
12. Free fast travel at shrine braziers, unlocked by discovery.
Later:
13. Modular town kit (grid pieces, centred pivots, one trim sheet, step height tied to the controller).
14. Hybrid terrain pipeline (hand layout + rule scatter with exclusion masks).
15. Instanced home behind a town door (teleport point, storage, trophy buffs).

Starting numbers to tune:
- Node respawn: New World 8-12 min (common) to 24-34 min (rare); Albion tier 2: 9 charges, 5-15 min.
- Mob respawn: WoW about 15 min standard, about 1 min when heavily farmed; about 5 s passive after spawn.
- Shared credit: WoW lets up to 5 ungrouped players share a mob; GW2 events scale to about 10 players.
- Kit grid: 3 m pieces, 1.5 m snap, 0.2 m step example.

---

## 5. How to work in this repo

- One testable goal per session ("dodge roll with i-frames, tunable from one config
  file", not "work on combat"). The developer is on Claude Pro: keep sessions focused,
  don't re-explore the codebase (read `CLAUDE.md` and this file instead).
- Every tuning value goes in `data/*.cfg` with a comment (what it does, units); the
  developer tunes feel by editing those files.
- Tests for anything that isn't feel; feel is playtested by hand. Run the unit tests and
  both smoke tests before committing (`CLAUDE.md` "Running"; Linux cloud sessions have
  their own notes there).
- Git from the first commit, private GitHub repo (`EvnEssnce/Newer-World`). Since
  session 65, **`main` is the only branch**: every older branch was already in it and
  was deleted. A session's branch merges into main once its work is playtested and approved.

---

## 6. Session log

Full entries: sessions 1–28 in `git show 5cc5148:PROGRESS.md`, 29–43 in
`git show 0b998f0:PROGRESS.md`.

| # | Date | What |
|---|---|---|
| 1 | 2026-10-07 | Project setup; dedicated server; networked movement with prediction |
| 2 | 2026-10-07 | Stamina and dodge roll with i-frames |
| 3 | 2026-10-07 | Dodge feedback; air dodge |
| 4 | 2026-10-07 | Neutral dodge rolls forward |
| 5 | 2026-10-07 | Light and heavy sword attacks, server hit detection, health |
| 6 | 2026-10-07 | Attack feedback: camera-tracked swings, shorter reach |
| 7 | 2026-10-07 | Death, respawn, stagger; `--tune` |
| 8 | 2026-10-07 | Block and guard break; on-floor synced |
| 9 | 2026-10-07 | First enemy (Husk); **Milestone 1 done** |
| 10 | 2026-10-07 | Items and loot rolls (Milestone 2, part 1) |
| 11 | 2026-10-07 | Parties and the ally rule |
| 12 | 2026-10-07 | Abilities, weapon swap, mastery trees, the Fighter; **Milestone 4 done** |
| 13 | 2026-10-08 | Fixes; startup lag (ENet throttle off); `--perf-log` |
| 14 | 2026-10-08 | Status effects |
| 15 | 2026-10-08 | Forced movement, Rising Cut, the Spear |
| 16 | 2026-10-08 | Dodge cooldown, Shield Charge groups, Vault |
| 17 | 2026-10-08 | Shield Charge impact radius; Vault facing |
| 18 | 2026-10-08 | Ember, Wings and Rebirth |
| 19 | 2026-10-08 | Feather projectiles |
| 20 | 2026-10-08 | Wave 2 feedback (plan) |
| 21 | 2026-10-08 | Broadsword stab, Boomerang Axe visuals |
| 22 | 2026-10-08 | Crashing Leap aimed by pitch; Diving Strike shape |
| 23 | 2026-10-09 | Spear Skewer and Perforate |
| 24 | 2026-10-09 | Finishing Thrust, Hold the Line, Rampage, Shield Wall; enemy threat |
| 25 | 2026-10-09 | The Juggernaut: Halberd, Greataxe, War Hammer, Wings, crits |
| 26 | 2026-10-09 | Wave 3 playtest feedback (plan) |
| 27 | 2026-10-09 | Loot drops, F pickup, I inventory |
| 28 | 2026-10-10 | Equipping gear: 6 slots, gear score, armor, equip time |
| 29 | 2026-10-10 | One planning file (docs only) |
| 30 | 2026-10-10 | Training dummy with DPS readout |
| 31 | 2026-10-10 | Merges; smoke tests on Linux with PowerShell 7; `--tune` quoting fix |
| 32 | 2026-10-10 | The Assassin |
| 33 | 2026-10-10 | The Ranger; `blind` |
| 34 | 2026-10-10 | Zones and summons; Shield Wall redesign; Ranger and Assassin zone abilities |
| 35 | 2026-10-10 | The Mage; Ember-cost weapon abilities |
| 36 | 2026-10-10 | The Paladin; class track complete |
| 37 | 2026-10-10 | Charges, Updraft hover, Ricochet, Seeker Spark, embedded knives and Recall |
| 38 | 2026-10-11 | `NetCodec` snapshots (~1.4 KB → ~0.5 KB for 2 players), `view_array()` |
| 39 | 2026-10-11 | Everything merged into main; 517 tests |
| 40 | 2026-10-11 | In-game class picker (test tool) |
| 41 | 2026-10-13 | Back on Windows; loot/gear/class playtests; feedback rounds A2 and A3 (panels, HUD, crosshair aiming, aimed zones, teleports, beams, knife ammo, Recall, tree prerequisites, Earthshaker ring, animation canceling); hidden-console tool scripts; 620 tests |
| 42 | 2026-10-14 | Playtest approved A3; round A4 (melee facing to the crosshair, hold-to-aim, projectile glow, channel dodge, hyper armor, Husk navmesh), bots aim with the crosshair, beams aim like projectiles; approved; 682 tests |
| 43 | 2026-10-14 | Internet readiness: server tuning on connect, lag compensation, correction smoothing; `HOSTING.md`, host and export scripts (export untested); 698 tests; smoke default, `-Party`, Mage pass, 0 corrections |
| 44 | 2026-10-14 | Docs: one build order here; class implementation notes moved from `CLAUDE.md` to `design/classes.md`; old `PLAYTEST.md` (Wave 3 checklist) removed |
| 45 | 2026-10-14 | Milestone 3 started on branch `milestone-3` (decided: F gathers, no durability, item weight later, no tool items). Two agents: 2.1 stackable resources + gathering nodes (`game/gathering/`, `data/gathering.cfg`, equip lock reused), 2.2 tradeskills (`game/tradeskills/`, `data/tradeskills.cfg`, P panel); merged (5 keep-both conflicts in `world.gd`), gathering wired to tradeskill XP/speed/bonus; smoke checks gathering and XP. 732 tests; smoke default, `-Party`, Juggernaut, Ranger, Mage pass, 0–1 corrections |
| 46 | 2026-10-15 | Milestone 3 session 2.3 by an agent: refining recipes (`data/recipes.cfg`, `data/stations.cfg`, `game/crafting/`), the Forge (two markers so the smoke bot reaches one), crafting panel, refining XP; smoke checks a craft. Merged clean into `milestone-3`; 747 tests; smoke default ×2, `-Party`, Mage pass. Then session 2.4 (crafted gear: 21 recipes, GS and rarity by Weaponforging/Armorcraft level, no Legendaries) merged clean: 757 tests; smoke default, `-Party`, Assassin, Ranger, Mage pass first time; Juggernaut and Paladin passed on rerun (known force and status luck checks, and one missed craft). Milestone 3 built on `milestone-3`, needs its playtest |
| 47 | 2026-10-15 | Milestone 3 playtest: gathering and the P panel approved. Feedback built by two agents and merged clean on `milestone-3`: XP feed lines, a progress bar in the Forge panel, crafting only with the panel open (moving cancels), one safe Forge at (-7, 0, 17) with the bot walking to it, crafted gear marked, and an icon per item (`ui/item_icon.gd`, `icon`/`ranged` keys). 768 tests; smoke all classes and `-Party` pass (default and Paladin on rerun: force and bleed luck checks) |
| 48 | 2026-10-15 | Milestone 3 feedback 2 (main session): any move/jump/dodge closes the Forge panel (after you've stood still with it open), and an interrupted batch keeps its finished pieces ("(1 of 4 made)"; `CraftingSystem._make` shared by finish and cancel). 770 tests; smoke default, `-Party`, Ranger pass (the Ranger run made 1 of 4, 1 of 3, 1 of 2 after hits) |
| 49 | 2026-10-15 | Persistence 3.1 on branch `persistence` (off `milestone-3`, so saves cover resources, tradeskills and crafted gear): godot-sqlite v4.9 added (Windows/Linux binaries), `Persistence` + `CharacterSave` (`game/persistence/`), `Inventory.to_dict/from_dict`, `CharacterBuild.apply_saved`. 785 tests (14 new, on temporary SQLite files); smoke default and `-Party` pass, 0 corrections. Nothing to playtest yet |
| 50 | 2026-10-15 | Persistence 3.2 by an agent on `persistence`: accounts and character select. `PasswordHash` (PBKDF2-HMAC-SHA256 over Godot's HMAC, RFC vectors in tests, salt + iterations in the stored string), `AccountRules` (`data/accounts.cfg`), `AccountService` (`/root/Main/Accounts`: login/create/play RPCs, hashes on worker threads, one login per account), start screens (address → login → characters → create with a class picker; `--menu-preview` for screenshots), `World._client_ready()` spawns the chosen character's class, `--db=` (smoke and screenshot servers use `:memory:`), bots log in alone (`--account=`/`--character=`). 801 tests; smoke default and `-Party` pass first time (new accounts check), 0 corrections. Needs a hand check of the login screens (§4) |
| 51 | 2026-10-15 | Persistence 3.3 by an agent on `persistence`: saving. `World/Saves` (`SaveService`) loads the chosen character on join through the normal rules (build, bag, gear back to the bag if unwearable, tradeskills; unknown items dropped and logged) and saves through `Persistence.save_characters`: every 60 s, 3 s after a character's first unsaved change (`SaveSchedule`, `data/saving.cfg`; `save_changed` signals from Builds/Loot/Tradeskills), on disconnect (new `Net.peer_leaving`) and at shutdown. Equips/crafts under way aren't saved (the state before them). Smoke test: a database file, `SUMMARY saves` check, then a restart phase (second server on the same file, Keeper logs in again: same `CharacterSave.fingerprint`, saved at that server's shutdown). 809 tests; smoke default ×2 pass, `-Party` passed on the third run (known luck checks: `party_members=0` quit timing, then "no Husk moved by force"), 0 corrections. Needs the saving hand check (§4) |
| 52 | 2026-10-16 | Main fast-forwarded to `milestone-3`, then (after the developer's hand checks of the login screens and saving passed) to `persistence`; both pushed. Docs: Milestones 3 and 5 marked done here |
| 53 | 2026-10-16 | Two parallel agent sessions, merged clean into main. **Character names:** a server-sent peer → name table (`PlayerNames` in `AccountService`, reliable RPCs on play/leave, never in snapshots) for nameplates, party frames and party notices, "Player N" until a name arrives; `Net.is_peer_connected` shared with PartySystem. **Deterministic smoke checks** (bot-only, the game unchanged): a duel 3 s after launch (guard break, knockback, a Rebirth and a respawn), a training-dummy push after the first craft, a first gather on joining, staggered Forge trips, guard down against Husks until knocked back and a bleed has ticked, heavies wait for reach; branch runs default ×5, `-Party` ×2, Juggernaut, Paladin all passed first time. On merged main: 815 tests; smoke default and `-Party` pass first time, 0 corrections. Nameplates/party frames with friends: check in the playtest |
| 54 | 2026-10-16 | Progression 4.1 on branch `progression`: `ProgressionDefs`/`Progression` (`game/progression/`, `data/progression.cfg`: character level and per-weapon mastery, caps 20, XP curves, tree points per level), saved with the character (`CharacterSave.progression`, migration 2 adds the `progression` column), `World/Progression` holds them on the server; no XP granted yet. 827 tests (12 new: curves, level-ups, caps, points, clamped saves, a schema-1 database migrating); smoke default and `-Party` pass first time, 0 corrections. Nothing to playtest yet |
| 55 | 2026-10-16 | Export: templates installed by the developer; `export_client.ps1` now also zips the godot-sqlite DLL (exported beside the exe, left out of the zip before). The exported exe ran as a headless server (database opened, port listening). `build\export\NewerWorld.zip` made for friends |
| 56 | 2026-10-16 | First playtest with a friend over Tailscale (~104 ms ping): no lag or roughness, performed very well; character names showed on nameplates. Corrections on their side not checked; next playtest with 2–3 friends |
| 57 | 2026-10-16 | Progression 4.2 and 4.3 on branch `progression`. **XP:** kills (`[progression] kill_xp`/`mastery_xp` in enemy files; `Enemy.damaged_by` holds damage per weapon, `Progression.mastery_split`) and gathers give XP through `ProgressionSystem.grant` (owner RPCs, feed lines, `save_changed`, `points_changed`); `Hud.setup_progression` draws the XP bar. **Points:** `MasteryTree` validate/can_add/prune take a points limit, `fit` cuts an allocation to it; `CharacterBuild.set_point_limits` (limits go to the owner with the build, not into saves); `BuildService.set_points` on join, class change and level-up; K panel shows the limit; `testing.cfg [progression] full_points`. 835 tests (8 new, one over every real class: abilities kept at level 1); smoke default and `-Party` pass first time (Keeper saved at level 3 and 4 and came back the same); one party run had 1 correction on one client, and a screenshot run had 1 (a rerun had 0). Checked the XP bar and K panel in screenshots |
| 58 | 2026-10-18 | Feedback on 4.2–4.3, branch `progression`. **One point pool:** the character level (cap 30) gives 12 + 2.5 a level (`[points]`), shared by the Wing tree and every weapon tree (`CharacterBuild.set_point_pool`, `point_limit` = spent + left; `MasteryTree.fit_order`); mastery levels give none; every node cost and tier gate doubled, weapon tree budget 30, Wing 24, so level 30 fills Wings + 1.5 branches in two weapons (developer chose this over per-class rates). **HUD:** a 10 px XP bar; the controls line became a keybinds list bottom left (`KeybindsPanel`, keys from `InputActions`, F1 hides). **Characters:** Delete on the character list (two clicks; `_request_delete_character`, ownership checked). **Names:** `data/name_filter.cfg` + `AccountRules.blocked_name` (look-alikes, squeezed repeats, whole-only short words, an allowed list). 838 tests (pool sharing, level 1 and 30 on the real data, the filter); smoke default and `-Party` pass first time, 0 corrections; HUD, K panel and character list checked in screenshots |
| 59 | 2026-10-18 | Reverted session 58's point pool at the developer's request (per-weapon mastery points were intended, not a bug): session 57's point rules, node costs and tree budgets are back (files restored from 69ffc3f); the character level cap stays 30. Kept from session 58: the XP bar, the keybinds list, character delete, the name filter. 837 tests; smoke default and `-Party` pass first time, 0 corrections |
| 60 | 2026-10-18 | Wing trees cost 22 (all branches 11) with 3 Wing points at level 1, so they fill exactly at level 20; levels 21–30 give class bonus points (`[level_bonus]` in class files, `ClassDef.level_bonus`, `Player.set_level_bonus`; move speed, dodge and Ember cost as owner-only synced ints in `PlayerState`, header 12 → 15). Mage: Mending Beam `self_heal` 22.5, Renewal Pulse zone `owner_heal` 120, Sapping Pulse replaces Life Spore (status `sapped`: `mark_attacks="light_heavy"`, `mark_heal` 0.5; `_marked_scale` + `_heal_from_mark`; `SUMMARY mage mark_heals=`). 841 tests (level bonus, synced fields, real Wing trees at 20); smoke default, `-Party` and `-Class mage` pass, 0 corrections; mark heals didn't happen in two Mage runs (bots didn't follow up on a sapped Husk), so that path needs a hand check |
| 61 | 2026-10-25 | Main fast-forwarded to `progression` (sessions 54–60) at the developer's request, before the progression hand playtest. **Code version check:** `CodeVersion` (a hash of the code files, not data/; an export packs `code_version.txt`, written by `tools/write_code_version.gd` in `export_client.ps1`) and `VersionCheck` (`/root/Main/VersionCheck`, two RPCs that never change): a client says its version on connect, the server sends the tuning only on a match (and only then allows login), else refuses with a message naming both versions; a silent connection (a pre-check build) is dropped after `[server] version_timeout` 10 s. The connect page shows "Game version X". 846 tests (5 new); on Linux with PowerShell 7: smoke default passes (version checks: 2 accepted, the `--fake-version` client refused), `-Party` passes everything but the known Linux `party_members=0` quit timing (also on the unchanged code, 2 of 2 runs); a pre-check build against the new server was dropped after 10 s with no errors; the refusal screen checked in a screenshot. Hand check: export, change a script, host, and connect the old exe (message) |

| 62 | 2026-10-25 | Build order 5.1 on branch `milestone-6` (from main d7768d1): **three camp enemy kinds**. Shared engine first (main session): `EnemyLook` (looks per kind in `game/enemy/looks/`, Husk and dummy moved there; `dead_pose`), camp alerts (`metadata/camp`, `EnemyBrain.pulled`/`alert`), `[ai] keep_distance`/`retreat_speed`, enemy projectiles (`ProjectileSystem.server_fire_enemy`, players only), `[stats] name`, a ~10-byte smaller enemy snapshot entry, `EnemyParams.validate`, `SUMMARY enemy_kinds`, loot tables. Then three parallel agents (worktrees), one kind each (cfg, look, tests), merged clean: **Thornling**, **Cinder Seer** (+ `projectile_cinder_orb`), **Cragmaw**; camps placed east/west/north-east, after the dummy (ids unchanged). From the agents' notes: a stagger after a swing came down starts the cooldown; F3 boxes and hit numbers fit scaled looks. 884 tests; on Linux with PowerShell 7 smoke default ×3 pass (new checks: every kind spawned; the Seers, tuned to 45 m aggro in the smoke test only, throw: 4–9 orbs a run), `-Party` passes everything but the known `party_members=0` quit timing (2 runs), `-Bots 6` passes (server quit 8 s later, the known 4-core issue) with max snapshot 1277 bytes. Then, at the developer's request, **gear score scaling** (marker `metadata/gear_score`, `data/scaling.cfg`, `EnemyParams.scaled_to`: health, damage, XP; loot bands relative to the enemy's GS, `LootTable.roll_gear_score`; nameplates show GS) and **every drop chance halved**: 891 tests; smoke default and `-Party` pass (the known party line aside; a GS 150 Seer dropped GS 164). Then the developer's Mac playtest feedback: macOS godot-sqlite binaries + `tools/run_local_mac.sh`; walls around the test map and an enemy fall reset; drops lean to the killer's class; every gather and craft gives character XP (0.6 × its tradeskill XP); 894 tests; smoke default and `-Party` pass (known party line aside; 3 gathers + 2 crafts gave 5 character XP grants). UI scale slider noted for later. Needs the camp hand playtest (§4) |

| 63 | 2026-10-31 | Developer's playtest of session 62 on a Mac approved (camps, scaling, walls, class drops, craft XP); a one-time shader error at launch didn't come back. Main fast-forwarded to `milestone-6`. Then **interest management** on `milestone-6`: `Interest` (`core/interest.gd`, network.cfg `[interest]` 60 m in / 70 m out, horizontal), each client's snapshot has only nearby players and enemies plus itself and its party; clients drop and respawn what leaves and enters view; `SUMMARY net hidden_players= hidden_enemies=`, client `out_of_view=`; the bot remembers the other bot's id for its turn order. 900 tests; smoke (run at a 20/25 m radius, checks the far camps are left out) default 5 runs, 4 passed and 1 failed a bot's air dodge (a Forge trip ate its last circling phase; not seen again), `-Party` passes but the known `party_members=0` line, `-Bots 6` passes with max 1,228 bytes (1,277 before). Hand checked by the developer (at a 20/25 m radius: camps vanish and come back); main fast-forwarded |
| 64 | 2026-10-31 | Build order 5.2 started (developer: 400 × 400 m, blockout now, test map kept). **Maps as scenes:** the test map moved out of `world.tscn` into `game/maps/test_map.tscn`; `World/Map` (`GameMap`) is the map `data/world.cfg [map] id` names (server's choice reaches clients with the tuning; smoke test tunes `test_map`); `PlayerSpawns` markers (join at the first, respawn at the nearest). **Ashvale** (`game/maps/ashvale.tscn`): `Terrain`/`TerrainShape` (4 m low-poly grid: noise, hills, edge mountains, flats, road colours; heights in 1/64 m so every machine builds the same collision), `MapDecor`/`DecorScatter` (520 seeded trees, 160 rocks, hex-prism colliders), `BlockoutBuilding`, `Palisade`; town, 4 spawn points, 21 enemies in 8 groups (GS 120–185), 22 gather nodes, the Forge. Navmesh copy uses `merge` (`set_indices` refused the big terrain). 916 tests (16 new); smoke default passes ×2, `-Party` passes but the known `party_members=0` line; two bots on Ashvale for 36 s: 0 corrections. Overview image and views checked; needs the developer's walk-through (§4) |
| 65 | 2026-10-31 | Developer's Ashvale playtest (session 64) approved: distances and difficulty fine for now, camps appear at a good distance (may raise interest to 80/100 later), slopes smooth for players and enemies, shrine respawns right, 1 correction in ~36k snapshots. Fixes: the crafting panel's bar and the gather/equip bar (`LootHud`) moved in 1% jumps (Godot `ProgressBar.step` defaults to 0.01: visible over a long batch); `step = 0` now. Choppable pines (`GatherNodeVisual._build_wood`) look different from decor pines: yellow-green canopy, gold crown, shimmering resin streaks, 7 rising light motes. Minimap noted for later (§3 5.2). Main fast-forwarded to this work at the developer's request; every other branch (all already in main) deleted, so main is the one branch. 916 tests pass; smoke run (bash, 2 bots) clean, gathering and crafting normal |
| 66 | 2026-11-05 | Before the 3-player playtest: `tools/export_client.ps1` failed to parse on Windows (`"... $version: ..."`: PowerShell reads `$version:` as a drive-qualified variable), so nothing had been exported since session 61 added that line; now `${version}`. Every `tools/*.ps1` parse-checked with PowerShell 7's parser (0 errors). Game code unchanged |
| 67 | 2026-11-06 | Developer confirmed by hand: progression (XP feed lines, XP bar, a level-up point in K, level kept on rejoin; build order 4.4 done) and the session 65 Ashvale fixes (smooth Forge batch bar, choppable pines stand out). Docs only |
| 68 | 2026-11-06 | Feedback from the 3-player playtest (~26 min; 2–3 corrections per player: fine, nothing changed). **Plumage Flash** follows the crosshair up and down (`aimed_cone`: `MeleeHitbox.cone_hits` along `World._beam_of`'s line; was a level cone 2.2 m tall, so an Updrafting Ranger was out of reach). **Class base health** (`[class] base_health`, `Player.base_max_health`; clients take the max from snapshots): Juggernaut 1200, Ranger and Mage 900, others 1000; the smoke test tunes every class to 150. **Projectile colors per ability**: `like="<kind>"` in projectiles.cfg (a kind that copies another, changing only what it lists); 11 new colored copies for abilities that shared their weapon's projectile, 6 near-identical kinds recolored. 923 tests (7 new: the aimed cone, projectile kinds against the data); smoke default, `-Party`, `-Class ranger` ×2 and `-Class assassin` ×2 pass (one Assassin run failed loot: no Husk died in time; one Ranger run had 1 correction at seq 7, a 2 cm join-time mismatch, not seen again). Needs the hand checks in §4 |
| 69 | 2026-11-06 | The developer's follow-up feedback list. **Health regen** out of combat (`HealthRegen`, `data/combat.cfg [health_regen]`: 1% max health/s after 10 s with no damage dealt or taken, `PlayerState.combat_ticks`; × `health_regen_pct` gear and statuses' `health_regen`; server only). **Rebirth burst** (`World._rebirth_burst`, `ember.cfg [rebirth] burst_*`: 20% of each hostile's max health within 3 m as you rise; an orange ring on clients). **F3 projectile spheres** (`ProjectileVisual._hit_sphere`, the kind's `hit_radius`). **Forge panel**: tabs per recipe skill plus Pinned, Pin buttons (`RecipePins`, up to 6, `user://pinned_recipes.cfg`), a pinned list on the HUD (`PinnedRecipesHud`: have/need), and a result window after a gear craft (`CraftResultDialog`, `_receive_crafted_gear`: stats, OK or Discard). **Class gathering passives** (`[gathering]` in the class files, `ClassDef.gather_*`, `World._gather_time_multiplier`/`_gather_bonus_yield`: ore for Fighter/Juggernaut/Assassin, wood for Ranger/Mage/Paladin; 15% faster, +10% bonus chance; shown in P). **Unspent points** line under the XP line (`CharacterBuild.unspent_points`, `Hud.points_text`). **Ashvale** 22 → 31 gather nodes (+41%). Dropping/trading items and recall to town noted under Later. 937 tests (14 new: regen, unspent points, gathering passives, pins, Forge tabs); smoke default and `-Party` pass (`rebirth_bursts=2`, hits 4/3; `regen_healed=0`: the bots never rest 10 s). Screenshot runs show ~25 corrections (gather-lock timing on a lone windowed bot); the committed code shows the same (26), so it isn't from this session and smoke runs stay at 0. Needs the hand checks in §4 |
| 70 | 2026-11-06 | Developer confirmed every session 68 and 69 hand check except Plumage Flash. **Sapping Pulse visuals** (developer: no sign it went off or that a target is sapped): attack key `pulse_color` (cosmetic, a radial attack's ground ring out to its range as its first hit window starts, `Player._pulse_ring`, two `ShockRingVisual`s) and status key `marker_color` (cosmetic, `StatusMarker` in `game/status/`: a turning ring of glowing segments around a player's or enemy's middle while it carries the status, popping outward when it ends with time left, i.e. used up or cleansed; fed from `Player._show` and `Enemy.set_statuses`); Sapping Pulse and Sapped use sap green. Any attack or mark can use them now (Marked doesn't yet). 939 tests (2 new: `StatusMarker.marked_index`/`ended_early`); smoke `-Class mage` passes, 0 corrections; checked in screenshot runs with a second hidden headless bot (a lone bot never fights; the second bot needs `--account`/`--character`: a random "Bot…" name can hit the name filter). Needs the hand check in §4 |
| 71 | 2026-11-30 | Developer: build order item 1 (playtests) is done. Art made in code instead of CC0 packs (developer's choice after discussing it). **Procedural trees and rocks** on Ashvale: `DecorMeshes` (`game/maps/decor_meshes.gd`: flat-shaded ArrayMeshes, colour per face, seeded per variant; 3 pines of stacked jagged tiers, 2 broadleaf with forked trunks and blob crowns, 1 autumn, 4 rocks fitted to the rock collider), `MapDecor` draws one MultiMesh per model (pines more to the north by `tree_variant`, ~12% of broadleaf autumn), colliders unchanged. 945 tests (6 new: seeded, rocks fit the collider, trunks inside theirs, normals match the winding, rocks face outward, variants by position); smoke default and `-Party` pass first time, 0 corrections. Checked with a throwaway preview scene (Ashvale with fixed cameras, launched with no focus like `screenshot_run.ps1`); pines and rocks darkened once. In parallel, session 72 (item 6, Mixamo) started in its own worktree. Needs the hand check in §4 |
| 72 | 2026-11-30 | Build order 6 started, on branch `claude/mixamo-character-0d8df1` (session 71, procedural trees and rocks, ran in parallel on main). **Rigged player:** Mixamo's Y Bot and 9 clips (idle, walk, run, roll, light/heavy attack, block, stagger, death; the developer approved the list and each download) in `assets/`; `CharacterModel` (one shared `AnimationLibrary` from the clips, one-shot clips' hips pinned, manual playback, hand positions, a spine mount for the wings) and `PlayerAnimation` (pure: the clip and time from the drawn state; attacks seeked so windup/hit windows/recovery land on the clip's swing; roll by dodge progress; death played backwards for a Rebirth) with `data/animations.cfg` (markers measured from hand speed, hips height and planted-foot speed). Capsule mesh and nose removed (collision unchanged); code-built weapons follow the hand bones; body tint, flashes and fades mirrored on the joints. A first-spawn load stall cost a prediction correction: the client now preloads the model before `_client_ready`. Export takes `assets/` (`all_resources`), and CodeVersion skips it. 957 tests (18 new); smoke default and `-Party` pass, 0 corrections; screenshot duels (a second hidden bot) show the model for all six classes. Needs the hand playtest in §4 |
| 72 (cont.) | 2026-12-01 | Developer's first hand playtest (Fighter, §4), then round 1 of its fixes, the ones that need no downloads. **Weapons in the hands:** each pivot follows its hand bone's whole frame (`CharacterModel.hand_transform`) at a grip per kind (`CharacterModel.grip`: hilt, fist, bow, shield; measured from the hand's finger bones); the code-made swing poses are overwritten (`Player._hold_weapons`). **Roll:** ends at 1.72 s, before the clip's stutter step (measured from the feet), and blends out over 0.25 s (`[roll] blend_out`). **Block while moving:** an upper-body overlay (`PlayerAnimation.upper`, `CharacterModel._show_upper`: the block clip on Spine1 and above, eased in and out). **Ember Double:** the character model. 965 tests (8 new: grips, block overlay, roll blend); smoke default passes, `-Party` passes on the second run (the first failed only the known `party_members=0` quit timing), 0 corrections; screenshot duels show the sword, shield, spear, axes, talons and knives in the hands. Round 2 (new clips) waits for the developer's download list |
| 72 (cont. 2) | 2026-12-01 | Round 1 hand checked: good, but blocking sideways or backward still walked forward. **Guard moves:** six Mixamo sword-and-shield clips (backward walk and run, left/right strafe walk and run, In Place; the developer approved them and signed in to Mixamo) in `assets/animations/mixamo/`. While blocking, the legs pick one by the drawn velocity relative to the facing (`PlayerAnimation.facing_velocity`, `guard_direction`: forward within 50°, back beyond 130°, so W+D/S+D keep forward/back), each played at its measured foot speed (`[guard_moves]` in animations.cfg); the block overlay stays on top. `Player._show` now passes the drawn ground velocity (local: velocity; remote: snapshot step), not its speed. 971 tests (6 new); smoke default and `-Party` pass, 0 corrections. Hand checked the same day: everything looks good |
| 72 (merge) | 2026-12-01 | Developer: merge the player model with the map art (sessions 71, 73 and 74; 74's palisade work was committed on main first). Only CLAUDE.md and PROGRESS.md overlapped; the maps never read the player's model, and its capsule and movement are unchanged, so the gates' 2 m clear way still holds. **Fix found in an Ashvale screenshot run:** ZoneSystem's prewarm drew the Ember Double before its `CharacterModel` was in the tree (a script error once per windowed client start); `show_pick` now waits for `_ready`. 985 tests; smoke default and `-Party` pass first time, 0 corrections; an Ashvale screenshot run shows the rigged player in the new town with no errors and 0 corrections |
| 72 (cont. 3) | 2026-12-02 | Round 3, the developer's list:
• **Downloads:** nine Mixamo clips the developer approved: jump, running jump, the sword-and-shield jump attack and cross slash, bayonet stab, thrust-and-slash, throw, rifle block, chest block. A tenth, the torch stab, was measured as left-handed and dropped. Markers were measured from hand paths and feet.
• **Moves:** `PlayerAnimation.Move` is a clip with start, hit and end marks, so one clip can hold two moves (thrust-and-slash). `[ability_moves]` maps ability ids to `[move_<id>]` sections, `"guard"` (Riposte, Shield Charge) or the light swing (Riposte counter). Unlisted abilities keep the heavy swing.
• **Jumps:** shown while off the floor (at once when rising; after `air_delay` when falling), seeked by vertical speed. The hips of the jump and leap clips are capped at their start height (`HIPS_CAPPED`).
• **Weapon guards:** `[weapon_blocks]` gives the spear and dual weapons their own guard clip, held still at `hold` (also on the upper body while moving: `upper_time`). In `TWO_HANDED` clips the spear points from the right hand through the left (`CharacterModel.two_hand_aim`).
• **Code:** `Tuning.get_keys`.
• **Checks:** 996 tests (11 new); smoke default and `-Party` pass, 0 corrections. A pose sheet (a throwaway scene in build/) was checked by eye, which is how the hold times were picked. Needs the hand check in §4 |
| 73 | 2026-11-30 | Art 5.2 continued: **procedural town houses**. `MeshBuilder` (`game/maps/mesh_builder.gd`: the flat-shaded triangle/quad/box builder, moved out of `DecorMeshes`, whose models are unchanged) and `BuildingMeshes` (`game/maps/building_meshes.gd`: plinth, plaster body on the collider box's sides, corner posts, sill/rail/top plate, studs per bay, chevron braces, windows with mullion, sill and shutters, plank door with frame and step, gabled roof of stepped shingle rows with gable/eave overhangs and a ridge cap, gables with a king post, chimney; `wall_layout` decides door/window/brace per bay, symmetric, door centred). `BlockoutBuilding` draws a house with it when `roof_height` > 0 (seeded by position: shutter colour, chimney); pillars, braziers and ruin walls stay boxes for the props session. Found while checking: vertex colours are linear in Godot, so the scene's sRGB wall/roof colours are converted (`srgb_to_linear`). 951 tests (6 new: layouts, fits its box, walls cover the collider, seeded, winding); smoke default and `-Party` pass first time, 0 corrections; checked in the preview scene (four houses, a back corner, the town from above). Needs the hand check in §4 |
| 74 | 2026-11-30 | Art 5.2 continued: **the palisade and gates** (`palisade.gd`, rewritten visuals). One procedural mesh: sharpened 6-sided stakes (height, lean, radius and shade varied; lighter cut points), two log rails along the inside; a gatehouse per gap: 8-sided posts, a lintel and lower beam, a pitched plank roof on short posts with a ridge, and two door leaves open 90° into the town (planks, battens, a Z-brace, iron straps). `MeshBuilder.cylinder`/`cone` added. Colliders: the wall segments unchanged, plus per gate two post boxes and two leaf boxes (`Palisade.gate_colliders`; frame from `gate_frame`, square by construction from the rounded corners). `Palisade.corners`/`segment_count`/`openings` (the gaps as built). 953 tests (2 new: openings match the left-out segments, the east gate wraps; gates' frame is square and leaves a 2 m clear way either side of the middle); smoke default and `-Party` pass first time, 0 corrections; an Ashvale bot run: no errors, 1 correction at join (as before). Checked in the preview scene (east, north and west gates, the wall from inside, the town from above). Needs the hand check in §4 |
| 75 | 2026-12-02 | Main (with the player model merged) pushed. Art 5.2 continued: **props**. `PropMeshes` (`game/maps/prop_meshes.gd`: brazier (stone pedestal, flared iron bowl, brackets) plus `brazier_fire` (coals and flame tongues, unshaded), standing stone (rough tapered monolith, lean, slanted mossy crown), ruin wall (stone courses with a V-shaped break, mortar core, moss, fallen blocks), ruin pillar (plinth, drums, broken slanted top, a fallen drum on odd seeds), crate (edge frame, braces), barrel (bulging staves, hoops, sunken lid), fence (pointed posts, rails), market stall (posts, planked counter, striped awning, baskets and jars, crates)) and `MapProp` (`game/maps/map_prop.gd`: a box collider of `size` + the model of `kind`, seeded by position; braziers flicker and keep their light). The 14 old placeholder props in Ashvale are MapProps with the same boxes; new in town: 2 stalls, 14 crates and barrels (by the stalls, the Forge and the three gates) and a 4-fence pen. `BlockoutBuilding` is houses only now (its placeholder pillars and glow are gone). 993 tests (8 new: every kind fits its box, buries for slopes, seeds, fence posts, the fire); smoke default passes on the second run (the first failed gathering/crafting: one gather cancelled, test map unchanged), `-Party` passes first time, 0 corrections; an Ashvale screenshot run: no errors, 0 corrections, nav bake 0.58 s. Checked in the preview scene (plaza, a stall, the brazier, the Forge yard, the pen, the Seer circle, the ruins); stone darkened and the ruin breaks deepened once. Needs the hand check in §4 |
| 76 | 2026-12-10 | Three parallel agents (worktrees), merged on `claude/hopeful-goldberg-ipyzo6`. **Water** (5.2): `Terrain/Waters` markers carve pond beds in `TerrainShape` (levelled to the lowest ground around, 0.5 m bank to a wobbling shoreline, wadeable bed ≤ 1.2 m; still 1/64 m heights), bed/sand/damp-bank colours, decor kept out; `MapWater` + `WaterMeshes` + `water.gdshader` (visual only: depth-tinted faceted surface, three crossing ripples, sky reflection, reeds, cattails, lily pads, shader prewarm); Ashvale: Mirror Lake (−32, −16) and ponds east, north-east, south-west. **Minimap** (5.2.3): bottom-right round minimap turning with the camera, full map on M (overlay, legend, camps with GS, view cone and radius ring) over one orthographic render (`MapImage`), `MinimapMath` (pure), `data/minimap.cfg`, `--map-panel`; interest 80/100 measured (Ashvale 6 bots: 1201 vs 1125 bytes), not changed. **Attacking on the move** (6, no new clips): swings over walking/running legs via the upper-body overlay (chest anchored to the whole-body facing, crossfades, hysteresis `[attack_moving]`; dashes stay whole-body), an airborne leap pose (`[air]`), `design/animations.md` (the Mixamo download list). After merging: the water shader draws map blue under the minimap's orthographic camera (ponds were black holes on the map). Linux with PowerShell 7: 1028 tests (35 new); smoke default passes, 0 corrections; `-Party` passes everything but the known `party_members=0` quit timing (3 runs; base commit too); Ashvale bot with the full map open: 0 corrections, no errors. Needs the three hand checks in §4 |
| 77 | 2026-12-10 | Developer's hand playtest of sessions 71–76 and the older open list, by voice, on `claude/hopeful-goldberg-ipyzo6`. Nearly everything passed (§4 lists it); still open: enemies through the gates, Kindle Life, guard moves. Feedback written into §4 "Playtest feedback to build": camera under the map from under water, gather nodes without collision, Tripwire's leftover arm, the heavy's spine twist on the move, Shield Charge/Lunge/guard diagonals, Vault as a real 3.6 m launch (palisade colliders to 6 m), Second Wind as a double jump, FPS, combat text overlap/size, charge pips, icons, lily pads, grass, steps. Changed: Renewal Pulse no longer heals its caster from outside (`zones.cfg` `owner_heal` 0). Temporary test tunings (Seer/Husk leash, Halberd stagger, `full_points`) were reverted. No code changed, no tests run |
| 77 (merge) | 2026-12-10 | Found unmerged and local-only: player model round 3 (`claude/mixamo-character-0d8df1`, 72 cont. 3); pushed, then merged into `claude/hopeful-goldberg-ipyzo6` (conflicts with session 76's attacking on the move). `PlayerAnimation.pick` takes both: the attack's move (light, heavy or an ability's `[move_<id>]`) plays whole-body standing and on the upper body moving or in the air (anchored, hysteresis as before); round 3's jump clips are the legs in the air (session 76's `air` leap pose, `SOURCES` and `[air]` removed; `land_blend` moved to `[jump]`); weapon guards held still on the upper body too (`upper_time` >= 0 shows that time, -1 loops; `upper_seek` = anchored swing). 1039 tests (merged attack-on-the-move/jump tests, 1 new: an ability's move on the move); smoke default passes, `-Party` passes on the second run (the first failed only the known `party_members=0` quit timing), 0 corrections. Needs round 3's hand check (§4) |
| 78 | 2026-12-10 | Feedback items 1, 3 and 4 by three parallel agents (worktrees; they started from `05a3b9e` and were rebased onto this branch), fast-forwarded onto `claude/hopeful-goldberg-ipyzo6`. **Collision:** ore and wood nodes are hex prisms on layer 1 on every machine, before the navmesh bakes (`gathering.cfg` `collider_radius`/`collider_height`; `GatherNodeParams.validate` keeps room to stand within range); house steps get a 1/64 m-rounded ramp (`BuildingMeshes.step_ramp`); palisade colliders 6 m (`Palisade.WALL_COLLIDER_HEIGHT`); edge walls reach 6 m over the highest edge ground (`TerrainShape.edge_height_range`). **Small fixes:** FPS on the HUD; Tripwire's crouch, squash and code arm removed (plays the heavy); lily pads 75%; grass × `GRASS_SHADE` 0.76 (linear); F3 uses the server's range rule (`Player.with_range_upgrade`); Wing slot charge pips (`PlayerState.wing_charges`); node icons 13/14 px, fiber a tuft. **Combat text:** `CombatTextLayout` (pure) places a new label in the first free of 7 slots over its target, `pixel_size` 0.004 (`combat.cfg [combat_text]`). **Seeker Spark:** `_receive_redirect` has a 5th `bounce` argument; client copies draw with a `CorrectionSmoothing` offset onto each redirect (bounces and jumps over `redirect_snap_distance` snap; `network.cfg [client] redirect_smoothing`). 1057 tests (18 new); smoke default passes, 0 corrections; `-Party` passes, 1 correction on one client (the known occasional one). One agent saw two smoke runs fail loot/gear ("nothing picked up") once each, reruns passing; not seen on the merge. Needs the hand checks in §4 |
| 78 (cont.) | 2026-12-10 | Main fast-forwarded to `ea2bda6` and pushed. Items 2 and 6 by two parallel agents, merged. **Camera:** a headless probe of the spring arm (3000 spots around Mirror Lake) found it touching the ground (the near plane cuts in, 240/3000), now and then missing the terrain's trimesh entirely (up to 0.85 m under), only updating on physics ticks, and under the water 343/3000; now `Player._place_camera` (every frame) pulls the camera in along the arm until it clears `TerrainShape`'s heights and any water (`CameraClamp`, pure; `camera.cfg [clearance] ground` 0.3, `water` 0.2): toward the shoulder, so the crosshair keeps the server's aim; 0/3000 after. **Second Wind** is a double jump (`effect="air_jump"`; synced `air_jumps`, `air_jumps_used`, `jump_held` in the packed header, `PACKED_WING_HEADER` 18; a fresh press only; reset on landing; wing flap; the roll spare is gone). **Mixamo:** 8 clips downloaded through the browser pane with the developer's login (shield bash, spin, stab, vault, kneel, chop, mine, pick; `design/animations.md` says which clip each is; not wired). 1078 tests (21 new); smoke default passes, 0 corrections; `-Party` failed once on "no Cinder Seer threw" (both Seers died; the rerun passed with 1 throw: watch it, the new node colliders block lines of sight on the test map); `-Class ranger` passes twice (bots made 1–2 air jumps; one run had 1 correction 2 cm off on the floor, the rerun 0). Needs the hand checks in §4 |
| 79 (item 5) | 2026-12-10 | Feedback item 5, **attacks on the move** (drawing only), on `claude/hopeful-goldberg-ipyzo6` (= main's head). Measured the clips headless (a throwaway scene in build/): the heavy turns the hips 360°, the light 420° (a pirouette), the others under 140°; every walk/run/strafe clip is one stride. **Whole-body clips:** `[attack_moving] whole_body` (the heavy) never plays on the upper body (`swings_on_the_move`). **Hips follow:** `CharacterModel._follow_swing` turns the hips by `hips_follow` (0.4) of the move's own hips turn since its start, less its whole turns spread over the move (`swing_turn`, pure; the clip's unwrapped hips yaw cached per clip), before the anchored chest (which still faces as in the clip). **Shield Charge:** a dashing guard ability's legs may play up to `dash_max_play_speed` (4.5). **Guard diagonals:** `PlayerAnimation.guard_mix` (four ways 90° apart, pure within `pure_within`, blended between) → `legs_blend`/`legs_weight`; `CharacterModel._show_legs_blend` slerps the second clip over the bones below Spine1 at the same point of the stride (`in_step`, `[foot_phases]`: the left foot's mid-swing, measured); a new legs clip also starts in step, and a diagonal's two clips trading places skip the crossfade. `forward_within`/`back_beyond`/`guard_direction` removed. 1084 tests (7 new, 1 rewritten); smoke default and `-Party` pass first time, 0 corrections; a pose sheet (light on walking legs with and without the hips following, six guard directions) checked by eye. Needs the hand check in §4 |
| 79 (item 7) | 2026-12-10 | Feedback item 7 on its own branch `claude/vault-launch` (from `e4d9223`; item 5 was built at the same time in another session). **Vault is a real launch:** `launch_height` 3.6 (Updraft's self-launch) with `launch_from_ground` (only from the floor, not rooted; in the air it's only the dash) and `ends_on_landing` (back on the floor after the launch, `PlayerState.step` skips to the recovery: `AbilityParams.lands_into_recovery`; the dash then runs to the recovery start at `dash_distance` / the flat-ground flight time, `AbilityParams.flight_time`, ~4 m/s for 5 m); active 2.0 s is the longest flight; i-frames 0.05–0.45 s; `leap_height` gone. No new synced state. Animation: `[ability_moves] vault="none"` (`PlayerAnimation.NO_MOVE`: no swing, the jump clip in the air); the spear points straight down from the hand while rising (`Player._vault_plant`, `VAULT_PLANT_FULL_SPEED`). 1090 tests (12 new, `tests/test_vault.gd`: flat flight, peak, clears 3 m, not 6 m, root, air); smoke default passes, 0 corrections; `-Party` failed twice on known flakes (`party_members=0` at quit, "no Cinder Seer threw"), the third run passed, 0 corrections. The bots never vault: prediction is part of the hand check (§4) |
| 79 (merge) | 2026-12-10 | Items 5 (`8587a8c`) and 7 (`2814686`) merged on `claude/vault-launch` (main checkout's `claude/hopeful-goldberg-ipyzo6` not touched: fast-forward it to this merge). Conflicts: `player_animation.gd` (both added a constant: `NO_MOVE` and `WAYS`, both kept) and these two log rows; the rest merged on its own. Vault's `"none"` move skips the swing before item 5's whole-body/on-the-move rules, so they don't meet. 1096 tests pass; smoke default passed (1 correction on one client: the known occasional one), a second run failed only on "no Cinder Seer threw" (the session 78 flake, getting common: both Seers die first), 0 corrections; `-Party` passed, 0 corrections |

| 80 | 2026-12-11 | Scheduled run on `claude/scheduled-2026-12-11-1305` (from main `0f04a1c`; no unmerged branch had newer work), three agents in worktrees, merged. All of the session 77 feedback was already built and the next items need the developer (Mixamo clips approval, gathering animations, the settings screen), so this run took known issues and the Later list. **Jump needs a fresh press** (Known issue "holding Space keeps jumping"; `data/movement.cfg [jump] repeat_while_held=false`, uses the synced `jump_held`; no new state). **Stamina gear stats:** owner-only `gear_stamina_milli`/`gear_regen_pm` in the packed header (`PACKED_WING_HEADER` 20), set by the server from `Equipment.Stats` (`set_gear_stamina`, a server event), every stamina read through `max_stamina`/`stamina_regen_per_tick`/`stamina_fraction`; Ferocity and Rage back on (`affixes.cfg` slots chosen). **Seer flake fixed at its cause:** Godot's nav paths add points at polygon edges on straight lines (more since session 78's node colliders), so `EnemyPath.is_direct` stayed false and Seers walked into melee before casting; now direct when every point is within `[paths] straight_tolerance` of the line (Seer throws per run 2–5 → 6–14). **Smoke `-Party`:** the client takes its party size 1 s before `--quit-after` ends (`World.sample_summary_party`), ending the Linux `party_members=0` quit-timing failure. 1120 tests (24 new); smoke default ×2 and `-Party` ×2 pass on the final merge (0 corrections; one default run had 1), earlier `-Party` runs failed only on the quit timing; agents' `-Class ranger` runs passed (one failed on loot luck). Needs the hand checks in §4 |
| 80 (cont.) | 2026-12-11 | Developer live after the scheduled run. Rendered the 8 session-78 clips as pose strips (a throwaway scene in build/preview); developer approved spin, stab, vault, chop, mine, pick and rejected shield bash and kneel (keep looking: deleted, `design/animations.md` has search terms). An agent wired the three ability clips (drawing only): `[move_spin]` (Whirlwind Edge, Vortex, Talon Spin, Spinning Staves; `whole_body`; `Player._spin_offset` removed), `[move_stab]` with `per_window` (Riposte counter, Perforate: one stab per hit window, `PlayerAnimation.window_time`; `LEVEL_THRUSTS` keeps the spear level), `[move_vault]` (windup crouch, flight seeked by vertical speed with `air_top`, `PlayerAnimation.flight_time`; landing in the recovery; spear plant kept). 1129 tests (9 new); smoke default and `-Party` pass first time, 0 corrections. Needs the hand check in §4 |
| 81 | 2026-12-11 | Scheduled run on `claude/scheduled-2026-12-11-1803` (from session 80's unmerged branch `claude/scheduled-2026-12-11-1305`, the newest work), three agents in worktrees, merged. **Gathering animations:** the approved chop/mine/pick clips loop while gathering (`data/gathering.cfg` `animation` per node kind; `data/animations.cfg [gather]`, `[gather_<clip>]` loop markers measured headless), the body faces the node (`start_gather` turns the sim yaw, a server event), weapons hidden meanwhile; a synced `PlayerState.gather_anim` (packed header index 20, `PACKED_WING_HEADER` 21, kept in `view_array()` so others see it, cleared in `step()` as the lock ends); no tool models (developer's art call). **Full map zoom:** wheel or `=`/`-`, 1×–4× centred on you (`MinimapMath.zoomed_square`, `to_panel`, `icon_scale`, `step_zoom`; `[full_map]` keys), LootHud hidden under the full map. **Settings panel (O):** UI scale 75–150% (`Window.content_scale_factor`, applied from the login screens on; `data/settings.cfg`) and minimap turning, per machine in `user://settings.cfg` (`PlayerSettings`); `--settings-panel`, `--ui-scale=`, `--map-zoom=`. 1146 tests (17 new); smoke default and `-Party` pass first time on the merge, 0 corrections. Rebindable keys left for later. Needs the hand checks in §4 |
| 82 | 2026-12-11 | Developer asked for the top three next items; three agents in worktrees on `claude/scheduled-2026-12-11-1803`, merged. **Rebindable keys:** a Keys tab in the O panel (`InputActions`: pure rules, conflicts swap, 1–9 and Esc refused, at least one key per action; overrides in `user://settings.cfg [keys]`, client only, applied before InputMap is read; every on-screen key name through `InputActions.key_label`; `--settings-panel=keys`). **Hold the Line poke:** a reliable `_receive_line_poke(holder)` per poking tick (drawing only), `PlayerAnimation.poke_time` plays a section of `stab_one_hand` over the guard (`[line_poke]` in animations.cfg); `CharacterModel.clip_weight` now counts the overlay's crossfade. **Event culling:** hits, shock rings, pokes, projectiles and zones go only to clients that see an id involved or are within `enter_radius` + `[interest] event_margin` + its reach (`Interest.event_recipients`); projectiles and zones keep their recipients for their whole life; `SUMMARY net events_sent= events_culled=` (smoke checks events_sent ≥ 1). 1168 tests (22 new); smoke default and `-Party` pass on the merge, 0 corrections, line_pokes=1 each; the agent's `-Bots 4` passed (one rerun) and margin-0 runs culled events with the checks still passing. Needs the hand checks in §4 |
| 83 | 2026-12-12 | Scheduled run on `claude/scheduled-2026-12-12-0610` (from session 82's unmerged `claude/scheduled-2026-12-11-1803`, the newest work), three agents in worktrees, merged clean. **Recall to town** (Later list): B (rebindable) asks the server, which picks the nearest `Towns` marker (new map group, `metadata/name`; Ashvale Hold at (0, 105), the test map's Test Yard), runs an 8 s stand-still cast on the busy lock (cancelled by moving, damage, stagger, death, combat), then teleports 3 m around it (`note_teleport`, predicted without a correction) and starts a 300 s cooldown per character (`data/recall.cfg`, `RecallRules` pure, `World/Recall`); `--bot-recall` on the smoke restart bot, `SUMMARY recall` checked. **Accounts:** `LoginThrottle` (pure; failures per connection, account name and IP; lockout before any hash) and a 300 s login timeout with a reason shown on the address screen (`_receive_disconnect_reason`; `data/accounts.cfg [login]`). **UI:** a square minimap option (O → General; `MinimapMath` square clamps), the key pressed to rebind no longer reaches the game (`InputActions.release_key`), `{key:<action>}` in server notices shows the bound key. 1203 tests (35 new); smoke default and `-Party` pass first time on the merge, 0 corrections, recall done=1. Needs the hand checks in §4 |
| 84 | 2026-12-12 | Scheduled run on `claude/scheduled-2026-12-12-1810` (from session 83's unmerged `claude/scheduled-2026-12-12-0610`), three agents in worktrees, merged clean. **Trade window** (Later list): `TradeRules` (pure: requests, offers by uid/count, confirms tied to the offer's version, room checks, atomic swap), `World/Trade` (`TradeSystem`, server-checked RPCs, cancels on range/combat/death/leave/panel close, both saved at once via `SaveService.save_now`), `ui/trade_panel.gd`, G (rebindable), `data/trade.cfg`; bots trade one ore, `SUMMARY trade` checked. **Snapshot string table** (network headroom): `NetStrings` from the shared tuning's file names (weapons, classes/Wing sets, enemy kinds), NetCodec tags `TABLE_STRING`/`TABLE_STRING_ARRAY`; other player entry 166 → 145 bytes, max snapshot 626 → 496. **Enemy tint on every look part** (known issue): `EnemyLook.apply_tint` over every material it made (telegraph, flash, dead), per-enemy copies of the scene's shared materials, the Cragmaw's fist heat combined. 1229 tests (26 new); smoke default and `-Party` pass first time on the merge, 0 corrections, trade completed=1. Needs the hand checks in §4 |
| 85 | 2026-12-13 | Scheduled run on `claude/scheduled-2026-12-13-1324` (from session 84's unmerged `claude/scheduled-2026-12-12-1810`), three agents in worktrees, merged (one conflict: comments in `core/interest.gd`/CLAUDE.md, both kept). **Zones seen late** (known issue): `ZoneSystem.server_catch_up()` after each snapshot sends every live zone to a client that would get it if placed now and hasn't (`Zone.catch_up`, `Interest.late_recipients`, pure), with its age, trap arming and growth (`_receive_zone` trailing default args); `SUMMARY zones late_sent=`. **Drops out of props** (known issue): `DropSpot` (pure) tries `spot_attempts` directions at the scatter distance then half, rejecting spots whose probe sphere touches layer 1 or whose line from the body is blocked, falling back to the body (`loot.cfg [drops]`); an Ashvale check by a crate: 60/400 inside before, 0 after. **Entity cap per snapshot** (network headroom): `Interest` keeps at most `max_players` 5 / `max_enemies` 7 nearest (party always, counted first; `cap_margin` 5 m hysteresis), then `trim` drops the farthest until under `max_snapshot_bytes` 1360; `SUMMARY net capped_players= capped_enemies= trimmed=`. 1251 tests (22 new); on the merge smoke default and `-Party` pass first time, 0 corrections; `-Class mage` passed 3 of 4 (one failed the session 84 trade check: the request was never answered; base passed 2 of 2, so watch it; a Mage run before the cap merge, with agents running alongside, failed a bot's dodge count); agents' capped runs (max_enemies 3, a 420-byte budget, `-Bots 3` with max_players 1) passed with capping and trimming happening; `-Bots 6` failed the known 4-core quit timing (not rerun on base). Needs the hand checks in §4 |
| 86 | 2026-12-13 | Developer's hand playtest of main (`0f04a1c`) and the five stacked scheduled branches (sessions 80–85), written up from his notes in a task thread. Most passed; feedback to build in §4 "Playtest feedback to build (2026-12-13, ...)" (main, session 80, sessions 81-82, session 83 lists); unchecked items moved to §4's max-points and multiplayer playtest lists. Then, at his ask, every branch merged to main as a fast-forward (they stack: `claude/scheduled-2026-12-13-1324` holds them all) after unit tests (1251 pass) and the smoke test on the tip on Linux (default: first run failed the session 84 trade check again, the bot declined three requests while busy and the fourth came as it quit; rerun passed; `-Party` passed; 0 corrections). Watch the trade check. No code changed |
| 86 (decisions) | 2026-12-13 | The developer's answers to the open design choices recorded in §4 "Decided by the developer (2026-12-13)": code-built gathering tools; a session on his PC finds shield bash / kneel clip candidates for him to approve; a 3-hit light combo on the Broadsword first; shallow wadeable streams; recall, trade and login limits kept as built; rotation in crowded snapshots in place of the entity cap (smaller entries later). No code changed, no tests run |
| 87 | 2026-12-13 | Developer-requested build of the 2026-12-13 feedback on `claude/project-thread-5mij1k` (from main `af83bf6`; main fast-forwarded `bb35435` → `0c4f001` first, on his yes), five agents in worktrees, merged (conflicts in `player_animation.gd`, `player.gd`, `character_model.gd`, `animations.cfg`, CLAUDE.md: both sides kept). **Attack moves** (drawing only): Lunge's legs run the dash (`dash_legs`), Riposte's parry plays the old Rising Cut span (`[move_parry]`, `strike_ticks`), Rising Cut an uppercut with a spine bend (`[move_uppercut]`, `bend_windup`/`bend_strike`, `CharacterModel._bend`), Diving Strike a head-first straight dive (`[move_dive]`, `[dive]`, `leap_dive`, `RollPivot` pitch, weapons leading), the light the chop clip's cross-body cut, Twin Guard the guard. **Weapon poses:** Javelin point leads (`spear_pitch`, `point_toward`), spear guard upright with IK hands on a level shaft (`straighten_spear_guard`), sword blade leads stabs, Vortex/Talon Spin the code spin again (`[move_fast_spin]`, `model_spin`), Spinning Staves one 120 hit. **Vault ground only** (`_held_back`, buffered to landing; bot vaults in the air, `SUMMARY client vaults`, unchecked). **Recall kneel** (`GATHER_ANIMS` "recall", `[gather_recall]`, gather `clip`/`bounce` keys). **Gathering:** synced `gather_ticks` (packed index 21, `PACKED_WING_HEADER` 22), two whole swings per chop/mine (`swings`, `gather_speed`), ore/wood 3.0 s; code-built axe/pickaxe/sickle (`ToolMeshes`); bushy wood icon; Mouse 4/5 bindable. **Rotation** replaces the entity cap (`Interest.pick`, `skipped` list, `SnapshotGap` extrapolation; capped runs at 420/600 bytes with 2–4 bots passed, longest wait 2–3). **Smoke trade check** fixed (bots always answer, confirm with nothing of their own, both ask). 1309 tests (58 new); on the merge smoke default ×4 and `-Party` pass, trade completed=1 each, corrections 0 or the known 1. Needs the hand checks in §4 |
| 87 (cont.) | 2026-12-13 | Same branch, three more agents in worktrees, merged clean. **Clips wired** (drawing only): the 8 clips Evan downloaded that morning (`af83bf6`) replace the code versions: `[move_lunge]` (whole body; `dash_legs` removed), `[move_uppercut]` = `rising_cut` (bend code removed), `[move_dive]` = `dive_strike` (code pitch and weapons leading kept), `[move_kneel]` for Tripwire (new move keys `recovery_clip`/`recovery_start`/`recovery_end`), recall kneel down → loop → stand-up (gather `in_*`/`out_*` keys, a draw-only stand-up timer in `Player`, `HIPS_CENTRED`; gather `bounce` removed). **Broadsword 3-hit light combo:** `[light_2]`, `[light_3]`, `[light_combo] window` in the weapon file (`WeaponParams.light_chain`), synced `light_step` and `combo_ticks` at the end of the packed header (`PACKED_WING_HEADER` 24; `light_step` in `view_array()`), reset on any other action or stagger; `[attack_light_2]`/`[attack_light_3]` moves from existing clips; bot chains, `SUMMARY abilities light_chains= light_finishers=` (no check). **Streams:** `Terrain/Streams` markers, a channel whose surface only falls along the flow and meets the pond's level, 1 m cells along each stream with crack-free fans to the 4 m grid (mesh and collider the same triangles), sloped depth-tinted surface with a downstream wave, reeds, decor kept off, `CameraClamp` covers them (`water_height_at`); LakeBrook, EastBrook (a road ford), WillowBrook; nav bake unchanged (~1 s), terrain +90 ms. 1337 tests (28 new); on the merge smoke default and `-Party` pass first time, 0 corrections, trade completed=1. Needs the hand checks in §4 |
| 88 | 2026-12-13 | Scheduled run on `claude/scheduled-2026-12-13-1803` (from session 87's unmerged `claude/project-thread-5mij1k`), three agents in worktrees (they branched from main `af83bf6`; merged onto session 87's work, one CLAUDE.md conflict: both kept). Every feedback and decided item was already built, so this run took Known issues and Later. **Navmesh tiles:** `NavTiles` (pure, 11 tests), one NavigationMesh + region per 32 m tile (`[navmesh] tile_size`), a wall rebakes only the tiles it touches (Ashvale: ~920 → 15–30 ms, live ~0.1 s after it goes up), edge connections off; `SUMMARY nav tiles= tile_bakes= max_wall_bake_ms=`. **Ruin walls** collide as stepped boxes from the same integer layout the model draws (`PropMeshes.ruin_wall_layout`/`ruin_wall_blocks`, `MapProp.colliders`, 6 tests). **Dedicated Server preset** (Linux x86_64, visuals stripped; `tools/export_server.sh`/`.ps1`, HOSTING.md "Rented server"), exported and run here with the official templates, a bot played on it. 1354 tests pass; smoke default and `-Party` passed on Linux (0 corrections). Skipped: shield bash / kneel (needs the developer's PC), the design-research suggestions (not accepted yet), everything awaiting his hand check |
| 89 | 2026-12-14 | Scheduled run on `claude/scheduled-2026-12-14-0010` (from `claude/project-thread-avo29h`: sessions 87-88 + the developer's answers), two agents in worktrees, merged clean. The two items he decided on 2026-12-13: **ruin pillar colliders** (`PropMeshes.ruin_pillar_layout`, shared by the model and the colliders, 1/64 m integers; `MapProp.hulls`: plinth box + hex prisms for the moulding, drums and fallen drum, which now lies in one of 8 directions; 8 tests against the model) and **server data beside its binary** (`Tuning.data_paths`, pure: per-file fallback to the pack; exported servers read `<exe dir>/data`, `--data-dir=PATH` for any run; export scripts copy `data/`; HOSTING.md "Rented server" on Tailscale; verified with a real Linux export; 6 tests). 1368 unit tests pass; smoke and smoke -Party pass on Linux with 0 corrections (a base-commit smoke run beforehand failed its recall check with 2 small corrections at seq 186/201: the known rare flake). Hand checks in §4 |
| 90 | 2026-12-14 | Scheduled run on `claude/scheduled-2026-12-14-0609` (from `claude/project-thread-rx52hq`: session 89 + Evan's "Next focus" list). **F1** `design/progression.md` (tier plan: regions, GS bands, node levels, material and family names, perk ideas). Three agents in worktrees: **F2+F3** node `tier`/`level` (server refuses "Needs Mining 40.", grey prompt and map icons, tier palettes, bot skips), 6 tier 2/3 resources + 6 refined + 6 node kinds + 6 refining recipes, 9 tier 2 nodes on Ashvale's north; **F6** 800 × 800 m world (`Terrain.center`, `Ridges`/`Passes` markers, Ashvale's ground unchanged to 1/64 m, roads through 4 passes, decor 2000/620, minimap picture 2048 px; map load ~1.7 s, startup nav bake ~4 s, 87.8k terrain triangles); **F7** regions (`data/regions.cfg`, `RegionRules`, `RegionBanner`, full map borders, region default GS for markers). Merge: two doc/UI conflicts (both kept); three tier 2 nodes moved off F6's new north-west road. 1393 unit tests pass; smoke default and `-Party` pass on Linux with 0 corrections; a merged Ashvale bot run 0 corrections, no errors. **G1a** decor culling: trees and rocks in 128 m cells (`DecorCells`, `data/graphics.cfg [decor]`), each a MultiMesh hidden past 320 m (rocks 200 m) with a 30 m fade; the minimap picture turns the ranges off while it renders. Measured headless under xvfb (Compatibility, camera 4 m up, far 1000 m, 4 directions each at the densest forest, the plaza and Coldmarch Watch): primitives drawn ~1.56-1.76 M → ~0.51-0.70 M; draw calls ~60-140 → ~63-255 (64 m cells: up to 377, so 128 m; decor nodes 10 → 407); frame time not measured there (software rendering). 1450 unit tests, smoke and `-Party` pass. Hand checks and decisions in §4 |
| 91 | 2026-12-14 | Scheduled run on `claude/scheduled-2026-12-14-1210` (from session 90's `claude/scheduled-2026-12-14-0609`), two agents in worktrees, merged clean. **F5** tiered gear: tier 2/3 weapon, armor (Ringmail/Wayfarer, Ashplate/Ashbloom) and Wing Enhancement families in items.cfg (`tier`, optional `affix_weights` lean), the roller swaps each picked item for the same kind at the drop's tier by enemy GS (`loot.cfg [tiers]`, 20% one tier lower; tier 1 kills draw nothing extra from the RNG), "T2"/"Tier 2" in bag and tooltips, `roll_loot.ps1 -GearScore`. **F4** crafting bands per tier (`tradeskills.cfg [crafting]` tier bands and start levels; a recipe's tier = its output's), 45 tier 2/3 gear recipes, Forge rows show tier and GS. **F8** Coldmarch: Coldmarch Watch outpost (−45, −285) with Forge, town and spawn, 8 camps (20 enemies, GS 195-295), 18 tier 2 nodes, 2 ponds, Frostfang Stones landmark, roads, a region palette (`regions.cfg` ground/decor tint, pine share, 40 m blend), placement tests incl. a real navmesh bake. 1424 unit tests pass; on the merge smoke default (0 corrections) and `-Party` (0/1) pass; each agent saw one failure that passed on rerun (a -Party ally hit, a client that never logged in: not investigated). Ashvale bot run: 0 corrections, no errors, nav bake ~6.2 s (676 tiles, 70.9k polygons). Skipped: F9 (would collide with F8's map edits; next run), salvage/perks (wait on Evan's F1 answers). Hand checks and decisions in §4 |
| 91 (decisions) | 2026-12-14 | Evan's answers to the session 90 and 91 tier questions recorded in §4 under each question, with build items T1-T5 in §3 (gear score bands 120-199 / 200-299 / 300-399 for enemies and crafting, tier 2/3 nodes gathering like tier 1, loot tier capped by what the player can get, a blue/silver Coldmarch, the Gloamwarden) and his direction after them (graphics quality before the map grows, Mixamo enemy animations, enemy levels later, hovering tier 3 enemies, one large world). The crafted unlock levels (40 / 75) are still open. No code changed, no tests run |
| 92 | 2026-12-14 | Dev run on `claude/project-thread-e6wv6h` (from `claude/project-thread-v64jqy`: sessions 90-91, the world plan), Evan's tier plan T1-T7 (§3). **T1/T6** five GS bands 100-199 … 500-599 (`ItemDatabase.tier_band`/`clamp_to_tier`: no drop or craft leaves its band), regions Ashvale 100-199 / Coldmarch 200-299 / Emberwaste 300-399, Frostgate Husks 195 → 200, loot `min_enemy_gear_score` [0, 200, 300], `max_gear_score` 599. **T2** tier 2/3 nodes gather and respawn like tier 1. **T3** loot tier capped per player by `LootRules.unlocked_tier` (placeholder: crafting skill 20 / 45), `roll_loot.ps1 -UnlockedTier`. **T7** tradeskill cap 200, tier starts [1, 20, 45, 80, 130], node and recipe levels moved, crafted GS climbs each tier's band over that tier's levels, per-level gathering effects halved. **T4** Coldmarch palette blue/silver (checked with screenshots). **T5** the Gloamwarden: enemy zone casts (`EnemyCasts`, `[cast_<id>]`), `ZoneSystem.reaches` for enemy-owned zones, Gloamward and Chilled statuses, look, loot table, placed at Frostgate and Rimewood (and the test map). 1446 unit tests pass; smoke default passes (0 corrections) and `-Party` passed 2 of 3 (one run's Seers died before throwing: the enemy projectile check is luck-dependent there); a smoke run with the Gloamwarden pulled to the bots: 6 casts, 44 statuses from its rings. Hand checks and decisions in §4 |
| 93 | 2026-12-14 | Scheduled run on `claude/scheduled-2026-12-14-1810` (from session 92's `claude/project-thread-e6wv6h`, with `claude/project-thread-3afgow`'s PROGRESS notes merged: one conflict, both kept), two agents in worktrees, merged clean. **G1b** lighting pass and quality presets: `GraphicsQuality` (pure `resolve`: fallbacks → `graphics.cfg [look]` → `[preset_<name>]`, type checks, clamps, drops what the renderer lacks; `apply` to the map's WorldEnvironment, sky, sun and the viewport, client only, again on the server's tuning), AgX, SSAO, glow, SMAA/MSAA, shadow distance per preset, Low/Medium/High in O → General (`PlayerSettings` `[graphics] preset`, default High); Compatibility has no SSAO or screen-space AA (turned off, logged). Software rendering only here (lavapipe, ~133 ms a frame on every preset: no real perf numbers). **F9** Sunfall Vale: `[region_emberwaste]` → `[region_sunfall_vale]` (tier 2, GS 200-299, golden palette), SunfallPass (290, −200), Lanternford outpost (240, −310: town, shrine, Forge, 3 houses, lantern braziers), the Harvest Sundial (new `sundial` prop kind, box colliders in 1/64 m), the Sunfall River and Goldmere, 7 camps (19 enemies, GS 205-295, a Gloamwarden at Millrace), 18 tier 2 nodes, shared `RegionTestCase` placement checks (Coldmarch's, now for both). Ashvale: server map load 2.7 s, nav bake 4.0 s, 0 corrections. No tier 3 nodes were on the map after all (session 90's note was wrong). 1465 unit tests pass; smoke and smoke `-Party` pass on Linux, 0 corrections. Hand checks and decisions in §4. Next: G1c (terrain texture shader) |
| 94 | 2026-12-15 | Scheduled run on `claude/scheduled-2026-12-15-0010` (from session 93's `claude/scheduled-2026-12-14-1810` + `claude/project-thread-v64jqy`'s Rime Warden design note), three agents in worktrees. **G1c** terrain texture pipeline: `TerrainWeights` (six layers per vertex: grass, dirt, sand, mud, rock, frost; from `TerrainShape.ground_kind`, now shared with the colours), weights in CUSTOM0/1, `terrain.gdshader` (world UVs, triplanar slopes, detiling, vertex colour as macro tint, plain colours under the map's ortho camera; sRGB converted in-shader so Compatibility matches Forward+), `TerrainTextures` loader, `graphics.cfg [terrain_textures]`, off on Low, Coldmarch `frost`; **no texture files** (ambientCG/Poly Haven blocked from this container; no images generated): `assets/textures/terrain/SOURCES.md` + `tools/fetch_terrain_textures.ps1` (ids unverified) for the PC; without files the ground is pixel-identical; collision byte-identical; `flat_at` on a grid (−0.4 s map build). **G1f** region moods: per-region sun/sky/fog keys in `regions.cfg`, `RegionMood` (pure border blend over 80 m, 2 s ease), `RegionMoodDriver` (client, on top of `GraphicsQuality` presets; MapImage unaffected); Coldmarch cool blue-silver, Sunfall warm gold, Ashvale unchanged. **G1d** grass: `GrassScatter` (pure, seeded per 16 m chunk, density from the G1c weights), `MapGrass` (client only, chunks within 50 m built on worker threads, wind shader, layer 20 kept out of the map picture), `graphics.cfg [grass]`, off on Low. Software rendering only (no GPU frame times). 1504 unit tests pass; smoke and smoke `-Party` pass on Linux, 0 corrections (one earlier `-Party` run had 1 on a client, still a pass). Hand checks and decisions in §4. Next: G1e (textures on rocks/trees/houses/props: needs texture files too), G1g (SDFGI trial) |
| 95 | 2026-12-15 | Scheduled run on `claude/scheduled-2026-12-15-0610` (from session 94's `claude/scheduled-2026-12-15-0010`), three agents in worktrees (one started from main: its commit cherry-picked clean), one merge conflict (`graphics.cfg`/`graphics_quality.gd` preset keys: both kept). **G1e** model textures: a texture slot per face from `MeshBuilder` (UV.x; bark, leaves, stone, wood, plaster, shingles, metal, by palette colour), `ModelTextures` + `model.gdshader`/`model_sway.gdshader` (box-projected, vertex colour as tint, plain under the map's ortho camera), `graphics.cfg [model_textures]`, off on Low; no files (`assets/textures/models/SOURCES.md`, `tools/fetch_model_textures.ps1`, ids unverified); without files the models match before (one pixel off by 2/255). **Tree sway** (Known issue) on the grass's wind, `[tree_sway]`, off on Low, colliders unchanged. **G1g** SDFGI trial: `graphics.cfg [sdfgi]`, only on High (`sdfgi_allowed`) and Forward+, default off; O → General checkbox (`PlayerSettings` `[graphics] sdfgi`), `--sdfgi=on|off`; `--perf-log`'s SUMMARY perf adds frames/avg_ms/avg_fps/over_16_7ms (`PerfStats`, `--perf-warmup`); software Vulkan only here (no visible change, ~39% slower: Evan measures on his GPU). **Projectile impacts** (Known issue): `ProjectileImpact` (pure) + `ProjectileImpactVisual` (client), flash and sparks on hits, dust on walls, sparks on bounces, `projectiles.cfg [impact]`, prewarmed; own throws no longer drawn twice on a late spawn. 1536 unit tests pass; smoke and smoke `-Party` pass on Linux (1 correction on one client in each, within the check; baseline before the merge had 0). Hand checks and decisions in §4. Next: G1w/G1h need Evan at his PC; Mixamo enemy animations need his login |
| 96 | 2026-12-15 | Scheduled run on `claude/scheduled-2026-12-15-1210` (from session 95's `claude/scheduled-2026-12-15-0610`), two agents in worktrees, merged clean. **Salvage**: `SalvageRules` (pure: the gear recipe making the item, `recipes.cfg [salvage]` return fraction 0.3 × rarity multiplier, floor, main material ≥ 1, per-tier fallback for Wing Enhancements, atomic apply on a bag copy), `LootSystem._request_salvage(uid)` (server checks, bag sent and saved, feed line, `salvaged=`/`salvage_refused=` on `SUMMARY loot`), the I panel's "Salvage..." menu with the yield. **Gear perks**: `data/perks.cfg` + `PerkDefs` (validated), one perk at most per Rare+ item rolled last in `roll_item` (drops and crafts), `Item.perk` (only written when set: old saves unchanged; unknown ids dropped on load), 7 server-only perks (Kindling, Splinters, Ashen Step, Hamstringer, Executioner, Ember Ward, Forager's Eye; weapon perks only while that weapon is out), shown on cards/tooltips/trade/craft result/HUD, `SUMMARY perks`; Second Breath, Steady Hands, Quickened not built (predicted state). The smoke test now rolls perks on every drop. 1568 unit tests pass; smoke `-Party` passes (0 corrections); smoke default passed on the third run (first: no pickup after 3 kills; second: one bot never dodged; third: all pass, 0 corrections; the agents' own runs passed, one after a rerun: looks like timing flakiness on 4 cores, not investigated). Hand checks and decisions in §4. Next: G1w/G1h need Evan at his PC; the perk/salvage decisions |
| 97 | 2026-12-15 | Scheduled run on `claude/scheduled-2026-12-15-1809` (from main after Evan's 2026-12-15 merge), four agents in worktrees, merged clean. Evan's 2026-12-15 feedback: **no PvP in towns** (`data/towns.cfg`, `TownSafety`, `World.town_blocks_pvp` refusing PvP damage, debuffs, force, zones, pokes, Rebirth burst and Splinters when either player is within 40 m of Ashvale Hold / 30 m of the outposts; `town_pvp_refused=`; "no PvP" hint; smoke tunes it off for its duel); **chop/mine 4.5 s, three swings**; **Recall cooldown on the HUD** (owner RPC `_receive_cooldown`); **bag grid fixed equal columns**; **Forge "Your materials" window**; **minimap Forges within 150 m**; **clearer tier 2/3 node icons** (bigger, tinted badge, thick ring, pips); **region banner "Recommended level N+"** (`regions.cfg recommended_level_min/max`); **full map pan and zoom** (cursor, right-drag, wheel about the cursor, Home re-centres); **textured gather nodes** (`GatherNodeMeshes`, tier 2 blue-green instead of snow); **a textured working Forge** (`StationMeshes`); **G1b2** (default preset Medium, Sunfall's gold on leaves only: `trunk_tint`). 1603 unit tests pass; smoke and smoke `-Party` pass on Linux, 0 corrections (agents saw one air-dodge and one loot-luck failure that passed on rerun). Skipped: Broadsword combo leg glide, Lunge push-off and the launch pose (feel/animation work for Evan's eye), the `-Tune` script parameter (a suggestion, not asked for). Hand checks and decisions in §4 |
| 98 | 2026-12-15 | Extra run before the 7 PM scheduled run (Evan asked for more work through subagents), on `claude/project-thread-fwx7t8` = session 97's `claude/scheduled-2026-12-15-1809` + this work (not merged to main; the next run should stack on this branch). Three agents in worktrees, merged clean. **Launch pose** (Evan's Rising Cut feedback): `LaunchPose` (pure), enemies and players launched upward tip back face up, held while falling, eased back on landing; drawing only (`animations.cfg [launch_pose]`). **Minimap fighting enemies** (Known issue): `Enemy.drawn_mode` from the snapshot's mode, `MapIcons.enemy_fighting` (CHASE/ATTACK/STAGGERED) drawn bigger, bright and rimmed over idle ones on the minimap and full map (`minimap.cfg [enemies]`, legend "Fighting"). **Loot feed clear of the minimap** (Known issue): `LootFeedLayout` (pure) places the feed in the free gap between the boxes in `LootHud.KEEP_CLEAR_GROUP` (minimap, town hint, gear box, pinned recipes) and shows only the newest lines that fit, at any window size and UI scale (`loot.cfg [loot_feed]`, replacing `FEED_MS`/`MAX_FEED_LINES`). 1625 unit tests pass; smoke default and `-Party` pass on Linux, 0 corrections (restart fingerprint, recall and version refusal checked). Still for Evan's eye: Broadsword combo leg glide, Lunge push-off; the `-Tune` script parameter (suggestion). Hand checks and decisions in §4 |
| 99 | 2026-12-16 | Scheduled run on `claude/scheduled-2026-12-16-0010` (stacked on session 98's `claude/scheduled-2026-12-15-1809`), three agents in worktrees (they started from main by mistake; their commits were cherry-picked clean onto the branch). **Broadsword combo swing 2** (Evan's feedback): measured `cross_slash` 0.55-1.5 (hips turn ~105°, a foot glides 0.34 m under pinned hips); new per-move keys `upper_only` (the move as the anchored upper-body overlay over idle/guard legs, even standing) and `hips_follow`, set on `[attack_light_2]` (true, 0). **Lunge push-off** (Evan's feedback, data only): windup 0.25 → 0.4 s, dash 0.2-0.45 s (same 4.5 m, 18 m/s, same hit window after it), `[move_lunge] start` 0.25 so the draw-back plays standing and the front foot lifts as the dash starts. **HUD at 720p / UI scale 1.5** (Known issue): `HudLayout` (pure) moves and if needed shrinks the bottom bar clear of the minimap and places the F1 list in the free gap (fewer rows + "+N more"), `data/hud.cfg`; 1080p unchanged. 1643 unit tests pass; smoke default and `-Party` pass on Linux, 0 corrections (a baseline run before merging had the known stray 1-correction recall flake). Skipped: the `-Tune` script parameter (a suggestion), map place names/coordinates (Evan to decide), G1w/G1h (Evan's PC). Hand checks and decisions in §4 |
| 100 | 2026-12-16 | Evan's on-demand run ("build more outstanding items from progress.md using subagents") on `claude/project-thread-k3vt2h`, stacked on session 99's `claude/scheduled-2026-12-16-0010` (`61024fa`); eleven agents in three rounds, each in its own git worktree, merged clean. Round 1: **"[F]" prompt and gathering bar clear of the bottom bar at UI scale 1.5** (`HudLayout.fit_stack`, `hud.cfg [prompt]`); **wading and water surface** (`WaterLevel`, `WadingSplashes` ripples and spray, drops float, zones drawn at the surface, `graphics.cfg [wading]`); **long recall veil** (`RecallTransition`, `RecallVeil`, `recall.cfg [transition]`); **landing dust** for leaping slams (`LandingDust`, `animations.cfg [landing_dust]`); **hit display in time with the drawn swing** (`HitDisplayQueue`, `_receive_hit` carries the server tick, `network.cfg [client] hit_display_*`). Round 2: **view fade** at the interest edge (`ViewFade`, `World/Ghosts`, `[client] view_fade_*`); **back-to-back same-clip swings blend** (`PlayerAnimation.restarted`, `[attack_restart]`); **minimap zoom** (O panel slider, optional unbound keys, view ring, `minimap.cfg zoom_steps`); **melee hits stop at walls** (`MeleeWalls`, `combat.cfg [melee_walls]`, `SUMMARY melee_walls`). Round 3: **`-Bots 4`/`-Bots 6` smoke on Linux** (`BotPairs`, `BotUnstick`, `--quit-grace`, bot names clear of the name filter); **navmesh edge errors** (Recast detail mesh off, `NavHeight` snaps path ends, `navigation.cfg`; 72k → 35k polygons). 1747 unit tests pass; smoke default and `-Party` pass on Linux, 0 corrections (one `-Party` run had a lone stray correction, the rerun 0); `-Bots 6` passes. Skipped (need Evan, an open decision or his PC): G1w wings, Mixamo clips, the loot-feed fallback, Shield Wall in PvP, the gates. Hand checks and decisions in §4 |
| 101 | 2026-12-16 | Scheduled run on `claude/scheduled-2026-12-16-0610`, stacked on session 100's `claude/project-thread-k3vt2h` (`7b470d7`); two agents in worktrees plus one item by hand, merged clean. **Weapon cooldowns follow the weapon** (Known issue): `StowedWeapons` (server, per player) remembers a weapon's ability cooldowns and knife ammo when it leaves the loadout and restores them less the ticks away (`PlayerState.set_loadout` optional `restored`, inside the existing server event; `BuildService.apply_build`; cleared on class change). **Loot feed fallback** (Known issue): `LootFeedLayout.place_with_fallback` shows the newest line at the top centre when no gap on the right fits one (`loot.cfg [loot_feed] fallback_lines`/`fallback_top`); lines' time starts when first shown. **`-Tune` on `run_local_test.ps1`/`host_playtest.ps1`** (`tools/tune_args.ps1`, checked with pwsh on Linux with stubbed launches) and `--tune=` on `run_local_mac.sh`. 1762 unit tests pass; smoke default and `-Party` pass on Linux, 0 corrections (an agent's earlier `-Party` run failed the luck-based ally-swing check once, the rerun passed). Skipped (need Evan, an open decision or his PC): G1w/G1h, Mixamo clips, Shield Wall in PvP, the gates, placeholder pose constants (to be replaced by clips). Hand checks and decisions in §4 |
| 102 | 2026-12-16 | Scheduled run on `claude/scheduled-2026-12-16-1209`, stacked on session 101's `claude/scheduled-2026-12-16-0610` (`ce09473`); three agents in worktrees, two merged clean. Everything in §3 is built or waits on Evan, so this run took §4 Known issues. **Character rename** on the character list (`Persistence.rename_character`, `AccountRules.rename_error`, `_request_rename_character`, `characters_renamed=` on `SUMMARY accounts`, `--menu-preview=rename`). **Smooth water edges:** `water.gdshader` reads the depth texture for per-pixel water depth (shallow/deep tint, opacity, soft waterline, foam line; ortho map picture unchanged; Compatibility and Forward+ checked by screenshot), colours as `Vector4` uniforms so Forward+ matches the vertex colours, `graphics.cfg [water]`, `MapWater.shader_params`. **Navmesh tile borders** (investigated, no code): the ~227 unjoined border edges are the walkable area's outline, 0 path failures in 3000 border-crossing pairs; edge connections cost ~5 s of map sync, so closed as is. 1767 unit tests pass; smoke default passes (first run had the known stray 1-correction recall flake, the rerun 0 corrections) and `-Party` passes, 0 corrections. A baseline smoke before merging, run while agents loaded the CPU, missed the loot pickup once. Skipped (need Evan, an open decision or his PC): G1w/G1h, Mixamo clips (players and enemies), Shield Wall in PvP, the gates, the spin legs, placeholder pose constants. Hand checks and decisions in §4 |
| 94 (decisions) | 2026-12-15 | Evan's answers to the session 93 and 94 graphics questions recorded in §4 under each question: keep all, except the default preset becomes Medium and Sunfall's tint covers leaves only (G1b2 in §3). Terrain textures: CC0 ambientCG placeholders, fetched on the PC. No code changed, no tests run |
| 95 (decisions) | 2026-12-15 | Evan's answers to the six session 95 graphics questions recorded in §4: keep all as built (model textures from ambientCG at tint 0.8, leaves textured, awnings plain, sway 0.2 m, SDFGI off by default on High only, impacts as built). |
| 102 (playtest) | 2026-12-16 | Evan's hand playtest of sessions 97-102 (all 34 checks) and his answers to the session 97-102 decisions recorded in §4 ("Playtest feedback to build (2026-12-16 ...)", with a summary of the decisions); `claude/scheduled-2026-12-16-1209` merged to main. No code changed |
| 103 | 2026-12-16 | Thread session on `claude/project-thread-atdlkw` from the new main (Evan's "start work on the next session"): every item of the 2026-12-16 feedback list built by ten agents in separate worktrees and merged without conflicts: ore veins, fiber wheat with sway, Forge tab width and Forge colliders, inventory layout, full map left-drag and legend window, minimap drag pan, crisp UI at 125%/150%, Frenzy per-window swings, Juggernaut two-handed holds, Pounce dust, loot feed queue (no top-centre fallback), banner and Recall line, bag cards without a type line, Mirror Lake per-pixel shore and softer foam, the wading strip bug, view fade prewarm (no hitch), Character select, rename cooldown (migration 3). Unit tests 1818 passed; smoke default and -Party pass (character select checked in the restart phase). Hand checks and decisions in §4. |
| 104 | 2026-12-16 | Scheduled run on `claude/scheduled-2026-12-16-1809`, stacked on session 103's `claude/project-thread-atdlkw` (`2d39917`); two agents in worktrees, merged clean. §3 and every feedback list are built or wait on Evan's PC (Mixamo, Blender, G1w/G1h), so this run took two §4 Known issues. **Post-spawn corrections fixed:** `Player._reconcile` now sets the body's floor flag to the restored state both ways (`PlayerMovement.match_floor_flag`; before, a landed client body replaying a server state still in the air snapped to the floor early), repro 32/50 → 0/50 client runs with a correction. **Palisade gates:** every gate's posts exactly `gate_width` apart and centred (`Palisade.gate_half_angle`, walls between gates in equal ~3 m segments, corners still 1/4096), Ashvale east 6 → 8 m, west/north 9 → 8 m; WestRoad's first point moved 6 m west to clear the posts. 1823 tests (5 new); smoke default and `-Party` pass (0 corrections); an Ashvale bot run 0 corrections, nav bake 676 tiles. Needs the hand checks in §4 |
| 105 | 2026-12-17 | Scheduled run on `claude/scheduled-2026-12-17-0009`, stacked on `claude/project-thread-atdlkw` (session 104 + Evan's Dec 16 story focus); five agents in worktrees (they started from main: commits cherry-picked; two conflicts resolved: the quests migration became schema 4 after the rename-cooldown's 3, and the map legend window). Evan's "Current focus" Q1-Q4: **Q1 story pacing** (`design/story.md` "Pacing", `design/quests.md` "Main quests by act" + choices). **Q2 quest core**: `QuestDefs`/`QuestRules` (pure: kill/gather/craft/reach/talk/interact objectives, steps, prerequisites, rewards all-or-none into the bag), `World/Quests` (server advances from kills, gathers, crafts, positions; owner RPCs and feed lines; `SUMMARY quests`), saved (migration 4 `quests` column, in the fingerprint), `data/quests.cfg` with 4 placeholder quests. **Q3 NPCs and dialogue**: `data/npcs.cfg`, `Npcs` marker group (Maera, Tovin, Corra, Oren on Ashvale; Maera by the test map's Forge), `NpcSystem` (talk/option RPCs, server-checked range and offered options), drawn with `CharacterModel` + plates + "!"/"?" marks, F order loot > NPC > node > station, dialogue panel, minimap/full map icons; then quests wired in (offers, hand-ins, marks; `QuestRules.npc_options`/`npc_mark`). **Q4** quest log (J) and tracker (`QuestLogView` pure, `hud.cfg [quest_tracker]`). 1880 unit tests pass; smoke default passes (one run missed the gear equip under agent CPU load, reruns clean) and `-Party` passes (one run missed the player-force check, two reruns clean), 0 corrections; bots accept quests, one took First Ember from Maera. Skipped: Q5 (the Act 1 chain, next), G1w/G1h and Mixamo (Evan's PC). Hand checks and decisions in §4 |
| 106 | 2026-12-17 | Scheduled run on `claude/scheduled-2026-12-17-0609`, stacked on session 105's `claude/scheduled-2026-12-17-0009`; two agents in worktrees (one CLAUDE.md conflict, both kept), the quest data by hand. §3 **Q5 Act 1's chain**: quest interactables (`Interactables` markers, `QuestInteractable` pure rules, `World/Interact` with `_request_interact`, the kneel lock, F order loot > NPC > interactable > node > station, `data/interactables.cfg`, `SUMMARY interact`, `--bot-interact`; `plaza_brazier`, `fallen_husk_west`); new objective kinds `ember` (at_least / settle_to), `rebirth`, `quest_drop`, `deliver`, step gives and `consume`; quest items (`quest=true`: Ember-thorn, Brazier Brand, Cold Feather Clasp; untradeable, unsalvageable, kept while a quest names them); quests 1.1-1.5 in `data/quests.cfg` (First Ember and West Shrine placeholders removed). 1912 tests pass; smoke and smoke -Party pass (Linux, pwsh), 0 corrections. Needs a hand playtest |
| 107 | 2026-12-17 | Scheduled run on `claude/scheduled-2026-12-17-1210`, stacked on session 106's `claude/scheduled-2026-12-17-0609`; three agents in worktrees, merged (conflicts in `items.cfg`, `quests.cfg`, `ashvale.tscn`: both sides kept). §3 **Q6**: Ashvale side quests **The Lantern for Bram** (Hesta Furrowell NPC, named enemies: marker `metadata/name` + objective `marker` filter, `World.placed_name`) and **First Iron** (craft objectives by `slot`/`tier`; accepting counts for the giver's talk step); **boss phases** (`BossPhases`, enemy `[phase_N]`: adds at a health fraction, despawned on death/reset/lifetime, ids from the boss marker, no rewards by default; `boss_phases=`/`boss_adds=` on `SUMMARY enemy_kinds`), **Old Cinderhide** (`cinderhide` kind, code-built look, GS 195 on the north ridge) and **The Ash on the Ridge** (interact objectives can lay in an `item`); **loot tiers opened by quests** (`unlocks_loot_tier`, on The Ash on the Ridge = tier 2; `LootRules` quest tier + kept tiers for older saves in the quests save part; crafting path behind `loot.cfg [unlock] crafting_path=false`; feed line, J hint, `loot_unlocks=`). 1950 tests pass; smoke and smoke -Party pass (Linux, pwsh), 0 corrections; Ashvale server loads the new markers clean. Needs a hand playtest |
| 108 | 2026-12-20 | Scheduled run on `claude/scheduled-2026-12-20-0610`, stacked on session 107's `claude/scheduled-2026-12-17-1210` (`3e82135`); three agents in worktrees, merged (conflicts in items/npcs/quests.cfg, ashvale.tscn, CLAUDE.md: both sides kept). §3 Q6 **Act 2 playable**: NPCs Sela, Hollis, Oren north (Coldmarch Watch), Tamsin, Wyn (Lanternford); quests **2.1 The Last Signal**, **2.2 Shards of the Ward** (a 4th tier 2 Gloamwarden at the Hoarstone circle), **2.4 The Stopped Harvest** (`sundial_calendar` interactable); **2.3 The Pull at Frostfang** with **sense arcs** (objective `sense` points, client-only minimap/full-map arcs, `SenseMath`, `minimap.cfg [sense]`) and **reach holding an item**, `seer_cart` interactable; **The Thaw** (2.5 merged with the zone final, `unlocks_loot_tier=3`) with **boss shields** tied to living adds (`BossShield`, `HIT_SHIELDED`, `rime_shield` status), the **Rime Warden** (GS 299, frost rings via a new enemy-cast `at="target"`, nova), **carried statuses** (items.cfg `carry_status`, Frozen Heartcore → Heavy Cold), `frostfang_ring`. 1990 tests pass; smoke and smoke -Party pass (Linux, pwsh), 0 corrections; Ashvale server loads clean (62+4 enemies, 10 NPCs, 6 interactables). Needs a hand playtest |
| 109 | 2026-12-20 | Scheduled run on `claude/scheduled-2026-12-20-1210`, stacked on session 108's `claude/scheduled-2026-12-20-0610` (`87709c5`); three agents in worktrees, merged (conflicts in quests/items/npcs/recipes.cfg, quest and crafting scripts, CLAUDE.md: both sides kept; Red Stag's `tradeskill_xp` folded into `skill_xp`, its completed-quest recipe check renamed `CraftingRules.learned_error`). §3 Q6 side and tradeskill quests: **Iron Under Ice** and **Bark That Won't Burn** (`requires_skills`, `skill_xp` rewards through `TradeskillSystem.grant_xp`, `class_weapon` rewards, Tovin's letters), **The Sundial's Long Shadow** (defend events: `DefendEvent`/World/Defend, `[defend_<id>]`, waves of no-reward enemies; items `lost_on_death`/`lost_on_recall`; `[source_<id>]` interactables; recipes with `quest`), **Follow the Red Stag** (the Emberhart: a flee state in `EnemyBrain`; Skinning bodies, `Skinning` pure; Skinning and Tanning tradeskills; Cured Leather, Strapped Padded with `requires_quest`). 2054 tests pass; smoke and smoke -Party pass (Linux, pwsh; one default run missed the gear equip under parallel agent load, rerun clean), 0 corrections; Ashvale server loads clean (hart:4, 8 interactables). Needs a hand playtest |
| — (thread) | 2026-12-20 | Thread session on `claude/astra-own-materials` from session 109's `claude/scheduled-2026-12-20-1210` (`be0484e`), Evan's "start integrating Astra's graphics": `CharacterModel` can keep a model's own materials (`graphics.cfg [character] own_materials`, `model`): per-body copies tinted and faded by `show_look`, the Ember Double keeps its glow, flat colours unchanged by default. 2058 tests pass (4 new, `test_character_look.gd`); smoke default, `-Party` and default with `own_materials=true` pass (Linux, pwsh), 0 corrections; a rendered bot run shows the Y Bot's own material. Needs the hand checks in §4 |
| — (thread) | 2026-12-20 | Thread session on `claude/astra-fighters` from `claude/astra-own-materials`, Evan's "integrate Astra's Fighter package v1": class bodies (`graphics.cfg [body_<class>_<sex>]`, `[character] class_bodies`), a Male/Female choice per character (schema 5 `characters.body`, Create's Body picker, `--body=` for bots, synced with names as a body key), Astra's wings driven by the Wing/Rebirth/flap pose (blend shapes; code wings hidden), the Iron Broadsword and Shield in place of the boxes (`[character] sword_model`, `shield_model`). 2063 tests pass (5 new, `test_class_bodies.gd`: all 38 clips resolve and stay finite on both Fighters); smoke default, `-Party` and one with a female bot pass (Linux, pwsh), 0 corrections, each client sees the other's body. Rendered frames of both bodies with weapons and wings. Needs the hand checks in §4, 1440p perf on Evan's PC |
| — (thread) | 2026-12-20 | Same thread, Astra's Fighter handoff v2 on `claude/astra-fighters`: v2 bodies, LOD1 bodies and weapons in `assets/characters/fighter_v2/` with one shared `Textures/`; no `y_offset` (Ground bone); wings from the `Firehawk` mesh's Flight/Arc shapes; distance LOD with hysteresis (`CharacterModel.update_lod`, called from `show_pick`; `lod1_model`, `lod_distance`, `lod_hysteresis`). 2064 tests pass (`test_lod_swaps_with_hysteresis` new); smoke default, `-Party` and female pass, 0 corrections (one default run had a bot that didn't dodge, passed on rerun). Measured talon contact per clip, draw calls with six Fighters near/far, and rendered 1440p front/rear shots on Ashvale. Needs the v2 hand checks in §4, 1440p perf on Evan's PC |
| — (thread) | 2026-12-20 | Same thread, Astra's Fighter handoff v3 on `claude/astra-fighters`: v3 files in `assets/characters/fighter_v3/` (body + separate `Wings`, 9 surfaces); Astra's `fighter_wings.gd` and `fighter_pose.gd` wired into `CharacterModel` (`wing_helper`, `pose_helper`, `female`; restore at the start of `show_pick`, finish at its end with `contact` from `Player` and `contact_clip`); far wings prepared and swapped with the body; `contact_points.json` in the export filter. 2066 tests pass (`test_pose_helper_keeps_feet_on_the_floor`, `test_contact_clips` new); smoke default, `-Party` and female pass, 0 corrections. Measured feet every frame (no sinking after the fix), draw calls (70 per close Fighter, was 115), and rendered 1440p front/rear, wing, ankle and combat sheets. Needs the v3 hand checks in §4 |
| — (thread) | 2026-12-20 | Same thread, Astra's Fighter handoff v4 and Wing FX v1 on `claude/astra-fighters`: v4 files in `assets/characters/fighter_v4/`, the heavy wind-up weight passed to `finish`, Wing FX tiers via `[body_*] wing_fx`, `CharacterModel.set_wing_tier`/`show_wing_enhancement`, `--wing-fx=N`, the local player's worn Plumes. 2068 unit tests pass; smoke default, female and `-Party` pass (0 corrections). Clips of tiers 3 and 5 and v4 check sheets in the project's `astra-textures/fighters_v4/`. Hand checks in §4 |
| — (thread) | 2026-12-20 | Thread session on `claude/astra-environment-v2` from `claude/astra-fighters`, Evan's "review Astra's Cragmaw v3, Ashvale Hold v2 and Wilds v2 and start integrating": all their scripts read (none run but the mask bake, copied as `tools/bake_wilds_masks.gd`), Hold textures CC0 (ambientCG); `AstraArt` (`[astra_art]` switches, client with screen only), palisade/gates/stalls/braziers drawn from Astra's meshes over unchanged colliders, Wilds trees and rocks per variant with a near/far swap (`DecorLod`, `WildsMeshes`, `wilds.gdshader` with the region leaf tint), Cragmaw v3 on the Crag look (`crag_look.gd`; old code golem now `crag_stone_look.gd` for Cinderhide and Rime Warden), slam clip timed to the server's attack. 2075 unit tests, both smoke runs pass. Hand checks in §4. Second pass the same day: Cragmaw v4, Hold v3 and Terrain v3's ground pass (bounded by the Ashvale region and the Plaza marker); 2075 tests pass again. |
| — (thread) | 2026-12-21 | Same thread, Astra's Ashvale VI: Husk, Cinder Seer, Emberhart v2 and Thornling models (`assets/enemies/<kind>/`) through a shared `looks/astra_creature.gd` (phase-mapped clips, drawn speed and distance, tint and flash, side deaths), the Cragmaw moved onto it, and Astra's far meshes for Cragmaw, Emberhart and Thornling (`assets/enemies/lod/`, `[astra_art] enemy_lod`). 2077 tests pass (2 new in `test_astra_art.gd`); rendered the pack on the plaza (idle, wind-up, strike, dead, 12 m and 30 m) and a distance sweep. Needs the Ashvale VI hand checks in §4 and 1440p perf on Evan's PC |
| — (thread) | 2026-12-21 | Same thread, fix pass after Evan's hand playtest: slack-limbed falling deaths for Astra's creatures, `WingGround` keeps the Fighter wings above the floor in the Recall kneel and roll (and lifts the body in the roll), the camera shoulder and arm stop at walls (palisade), dust and a ring on the Cragmaw slam, and the exit leaks fixed (Astra creature controller no longer holds its look strongly; `StaticCaches` empties static caches on exit). 2080 tests pass (3 new in `test_exit_cleanup.gd`); a server and bot client run now exits with no leak errors. Results and hand checks in §4 |
| — (thread) | 2026-12-21 | Evan's playtest: the camera caught on trees. Trunks (decor and wood nodes) sit in bodies of their own (`CameraPass`) that only the camera's casts skip; trees between the camera and the player are dithered see-through (`see_through.gdshaderinc`, `camera.cfg [trees]`). Measured walking past a trunk: the arm fell from 5.5 to 2.28 m before, stays at 5.5 m now; along the palisade it is the same as before. 2 new tests in `test_camera_pass.gd`. Hand check (3b) in §4 |
| — (thread) | 2026-12-21 | Same thread, denser Ashvale (Evan's direction): `GroundCover` (`game/maps/ground_cover.gd`, regions.cfg cover keys) fills a covered region's trees and rocks (`DecorScatter.scatter_cover`) and Astra's small plants (`Decor._build_plants`); 36 new tier 1 gather nodes placed by the cover; the zone rule in `design/world.md`. 2085 tests pass (5 new in `test_ground_cover.gd`); server and bot client run clean. Hand checks in §4 |
| Astra | 2026-12-21 | Female Fighter hair v4.3 standalone study on `astra/fighter-hair-v4.3`. Crown 34.5 mm near and 34.3 mm far, original bun and one removable crest. 42 Godot frames under Fighter-Hair-v4.3/Review. Main baseline 2,085 unit tests, standard and party smoke passed. One party client had one correction. Awaiting visual approval before integration. |
| Astra | 2026-12-21 | Integrated Evan's approved female Fighter v4.3 near and far hair and crest against main `3bcac71`. Added a crown height and LOD regression test. 2,101 unit tests and both smoke runs passed with zero corrections. Rendered CharacterModel samples of idle, LOD, crest off, hit tint, Recall, roll, heavy and run. Existing partial-fade artifact on both versions. See §4 for hand checks. |
| — (thread) | 2026-12-21 | Thread session on `claude/project-thread-td4a74` from main, two death bugs and a request from Evan's playtest: the Emberhart's legs came apart and its head went underground (Astra's leg pieces are siblings, the limp turned each alone), the Thornling floated before falling; both now tip over through `game/enemy/looks/side_fall.gd`. Every dead enemy's label fades out after 3 s, and any enemy's label shows only within 10 m (`data/hud.cfg [enemy_label]`). 2091 unit tests pass (6 new in `test_side_fall.gd`); party smoke passes, solo smoke failed once on a loot pickup (bot timing) and passed on the rerun. Rendered both deaths standing and running. Hand checks in §4 |
| Astra | 2026-12-21 | `astra/quest-guidance` from `634e6b3`. Intermediate talk and ready delivery marks, wrapped tracker including timers. 2,088 unit tests passed with user data access (sandbox blocked settings writes). Standard smoke passed. First party run missed the ally check, unchanged rerun passed with 7 ignored hits. Checked Waking Core with replicated bag data and rendered the tracker at 1280×720 with three available heights. §4 check 26 awaits Evan. |
| Astra | 2026-12-21 | PR #6 review follow-up on `astra/quest-guidance`. Reproduced the missing Red Stag title. Rendered all three quests at 16 rows and the third title with "+1 more" at 10. 2,089 unit tests and both smoke tests passed with zero prediction corrections. Hand check in §4. |

---
| — (thread) | 2026-12-21 | Thread session, Evan's "Old Cinderhide is a bit too easy": `guard_damage` (an attack's share of damage through a guard, `AttackParams.through_guard`), `BossHeat` (enemy `[heat]`, `World._step_boss_heat`: armor-reduced burn on everyone fighting it, grows with the fight, eases per extra fighter; `boss_heat_burns= boss_heat_damage=` on `SUMMARY enemy_kinds`), Cinderhide 9500 health, 340 slam, launch and longer stun. 2092 tests pass; smoke and smoke -Party pass (Linux). Bots fought it on the test map: guard breaks with damage, launches, burns, 0 corrections. Balance is an estimate: needs Evan's hand check |
| — (thread) | 2026-12-21 | Why the party smoke test failed on and off (Evan's request), `claude/project-thread-45z0ln` from main `8605e78`: test-bot timing, not the game (§4 Known issues, Testing). Bots' schedule and run length count from joining (`World.bot_time`, `--quit-from-join`); scheduled ally swings, a walk to the first drop, the first gear on as soon as possible, no gear change before `--bot-recall`; `PartyRules.size_at_end`. 2106 unit tests pass (1 new). Main: 3 of 21 party runs failed; with this, `-Party` 8 of 8, default 16 of 16, `-Bots 4` 2 of 2, three at a time. Combined with the quest conversations (PR 10) and the bag/map/HUD (PR 11) and tested together at Evan's request: 5 of 24 default runs still failed on bots (Husks interrupting the duel's guard hit, dodges missed, a crowded schedule), so the pair retries a guard hit (`BOT_GUARD_RETRY_FROM`), a bot its missed dodges (`BOT_DODGE_RETRY_FROM`), and the run is 48 s (was 32). Then default 16 of 16, `-Party` 8 of 8, `-Bots 4` 2 of 2, 2,123 unit tests; conversations, tracker, maps and bag checked together in a client on Ashvale. Nothing to playtest. |
| — (thread) | 2026-12-21 | Thread session on `claude/project-thread-enb50g` from main `8605e78`, Evan's playtest note that a new quest and a step of another quest at one NPC should be separate conversations (Evan picked a list of topics): `QuestRules.npc_options` per topic, `visits_to`, `on_visit`; `QuestSystem.visit` and pages; the quest's name as the dialogue's title; objective `says` with 18 lines written; a refused hand-in no longer shows the quest's thanks. 2109 unit tests pass (4 new), smoke and smoke -Party pass (Linux), 0 corrections. Walked Tovin's brand, list and First Iron offer in a running client. Hand check in §4 |
| — (thread) | 2026-12-21 | Thread session on `claude/project-thread-3l69tz` from main `8605e78`, Evan's playtest: the bag in four sections with bigger rows in two columns (`InventoryPanel.by_section`), the maps down to nodes, stations, party and quest marks (`QuestTargets`, pure; `[minimap] show_nearby`, `[quest_targets] spawn_merge`), the gear box (`equipment_summary`) removed. Evan's follow-up: nodes above your gathering level are off both maps (`MapSource.node_shown`). 2,118 unit tests pass; smoke default and `-Party` pass, 0 corrections. Hand check in §4. |
| Astra | 2026-12-23 | `astra/ranger-v1.9` from `cc16a79`. Integrated the approved male and female Rangers, three tiers each of longbows, crossbows and skinned wraps, and the feather visual. The pose follows existing projectile release ticks. No combat, save or packet changes. 2,126 unit tests passed. Standard smoke passed (one small vertical correction on client 2), party and Ranger smoke passed (zero corrections). Test Yard client capture after an Ashvale capture timeout. Claude review and Evan's §4 checks pending. |
| � (Astra) | 2026-12-23 | PR 21 review on `astra/ranger-v1.9`. Eased solved arms and legs with clip timing and kept weapons attached on rolls. Added Ranger LOD1 bodies and wings, capped both complexion maps at 2048 on import with mipmaps. 2,128 unit tests passed. Standard, party and Ranger smoke passed. Party client 2 reported two corrections. In-game checks in �4 remain open. |
| Astra | 2026-12-26 | Motion v5.5 on `astra/motion-v5.5` from PR 21 head `ab8cdbb`. Both Fighters and male Ranger at two detail levels. Six full-scale wing tuck shapes, equipment and stride corrections, Fighter crest and shader. 2,130 unit tests passed on Godot 4.7.2. Standard, party and Ranger smoke passed with zero corrections. Claude review and live checks in �4 pending. |
| Astra | 2026-12-26 | PR 27 follow-up. Blend same-clip stance changes and cancelled bow draws. Male Fighter near mesh reduced to 139,754 triangles with original face, wings and blend shapes retained. In 12 running phases at 60 Hz, worst first-frame hand travel was 3.56 cm on cancelled shots and 5.25 cm on shield-to-axes swaps. 2,132 unit tests and standard, party and Ranger smoke passed, zero corrections. Weapons v1.1 remain studio-only. |
| — (thread) | 2026-12-22 | Evan's "lag and frame rate" item on `claude/project-thread-kjv7zp` from main `cc16a79`. Bots played through a UDP proxy with delay, jitter, loss and stalls (clean; 50, 75 and 110 ms each way). Before: 7-10 corrections per bot on the two worst levels (the server dropped inputs arriving in a bunch), the drawing clock running backwards and bodies jumping up to 1.3 m after a gap. Now 0 corrections at every level, the clock never runs back, jumps after a gap at most 0.21 m: `max_input_buffer` 30, `input_redundancy` 6, `RenderClock`, `RemoteGlide`, swings carried through gaps, `NetFeel` counters. Frame rate: `MergedParts` draws each of Astra's creatures as one mesh (852 to 144 draw calls for 12 in view on Forward+, pictures match), `apply_tint` skips unchanged materials. 2,142 unit tests pass (19 new); smoke default, `-Party` and `-Bots 4` pass. FPS gain and look need Evan's PC (§4) |
| — (thread) | 2026-12-22 | Thread session on `claude/project-thread-185s8o` from main `cc16a79`, Evan's playtest: gather nodes 112 → 292 (`tools/gather_clusters.gd`: wood and fiber in clusters of 2 to 4, 23 markers moved to fitting ground, 23 more ore), no glow on harvestable trees, one map icon per cluster, node view distances and a staggered near/far check. Cloud renderer: draw calls down 5-25% at the spots checked, triangles +3 to 9%; navmesh bake 5.8 → 6.1 s. 2,127 unit tests, solo and party smoke pass, 0 corrections. Hand check in §4 |
| — (thread) | 2026-12-22 | Thread session on `claude/project-thread-mduin0` from main `cc16a79`, item 5 of Evan's "do all 6" list: **Drowsmere's first layout** (CLAUDE.md "Maps"): the world grown north to 800 x 1200 m (`Terrain.size_z`), Reedhollow, the causeway, the Sunken Aerie with its flooded hall, tower and glide course, 9 camps, 26 tier 3 nodes, spots for quests 3.1 to 3.4 and the wing braziers (no quest or wing code). New blockout prop kinds. 2136 unit tests, solo and party smoke pass (two bots had one 7-16 cm correction each, on the test map, which this branch's code doesn't touch); a test capsule walked the whole route from Coldmarch to the tower top. Hand checks in §4 |
| — (thread) | 2026-12-22 | Thread session on `claude/project-thread-irsobh` from main `cc16a79`, Evan's item 1: the rewritten dialogue, `DialoguePanel` rebuilt (`DialogueBeats`, signals for sound), offers told before they're taken, story-aware greetings and level hints, NPC classes and weapons (`NpcWeapons`), the bridge chapter's three quests, notes and letters, a river and head gate that follow each player's quest (`StoryWorld`). 2,140 unit tests pass (17 new), smoke and smoke -Party pass (Linux), 0 corrections. Rendered the window, all ten NPCs and the gate dry and running. The bridge quests were walked through the rules, not played in a client. Hand check in §4 |
| — (thread) | 2026-12-22 | Thread session on `claude/project-thread-y80pjv` from main `cc16a79`, Evan's ask that levels keep up with the story. Data only: character curve 300 x L (was 400 x L^1.5), tradeskill curve base 8 (was 100), 1.0 character XP per tradeskill XP (was 0.6), quest XP raised (rule of thumb in `design/progression.md`), Logging XP on Husks on the Road and The Lantern for Bram. New `tools/pacing_report.ps1` prints the level each quest leaves a player at. Act 2's level 15 kept. 2,123 unit tests, solo and party smoke passed (one party bot had 1 correction, the known one). Needs its hand check (§4). |
| — (thread) | 2026-12-22 | Same thread and branch, after Evan's "both, discoveries first" and "keep level 15": the journal (`game/journal/`, `data/journal.cfg`, H): 28 places, 18 lore pages, first-time bonuses for enemies, gathers and recipes, saved inside the progression part (no schema change). Ashvale's finds are worth 8,050 XP, so story + side quests + finds = level 15. 2,130 unit tests, solo and party smoke passed with 0 corrections. Needs its hand check (§4). |
| — (thread) | 2026-12-22 | Same thread and branch: fishing (`game/fishing/`, `data/fishing.cfg`), cooking at campfires and meals (`game/items/meals.gd`). 2,147 unit tests, solo and party smoke pass, 0 corrections. Caught, cooked and ate a Silverfin with a test player at Mirror Lake; bite times, XP per hour and meal strength not played by hand |
| — (thread) | 2026-12-22 | Thread session on `claude/project-thread-efuf1u` from main `cc16a79`: Act 3 wing abilities, first version. Wing level from the worn Wing Enhancement shown to everyone, the level 3 glide (predicted), wing lights, the Ashwing Matriarch's wing gates, trial map `wing_trial` and `tools/try_wings.ps1`. 2,156 unit tests pass; smoke default and `-Party` pass on Linux. A scripted client beat her (with lowered health and damage) as each of the six classes, 0 corrections. Hand check in §4. |
| — (thread) | 2026-12-22 | Thread session on `claude/project-thread-trmuu4` from main `cc16a79`, Evan's "Audio, which is something we haven't touched at all": the first sound and music. `game/audio/` (client only, reads what is drawn, sends nothing), `data/audio.cfg`, 279 sounds and loops, 7 music pieces, 7 fanfares (`assets/audio/`, made by `tools/audio/` from code and CC0 packs, `SOURCES.md`), a Sound tab in O. 2,143 unit tests, solo and party smoke passed; bots with sound on and capped at 60 fps had 0 corrections. Not heard by anyone yet: measured only. The dedicated server's export now leaves `assets/audio` out. Next: Evan's ear (§4), a louder/quieter pass. |
| — (thread) | 2026-12-23 | Evan's first listen (the page): no chimes in world sounds (about 50 kinds remade: `ring` has no clear note, `breath` for magic), no battle music (the piece is `miniboss`, Old Cinderhide's), quest complete and level up about 2 s, streams quieter and without pitched bubbles, lapping only from 40 m lakes, no character motifs (lines will be voiced). |
| — (thread) | 2026-12-23 | **PRs 14 to 20 combined into one test version** on `claude/project-thread-5wai0i` from main `cc16a79`, at Evan's request; not for merging before Evan's try. Conflicts were lists both sides added to; `ashvale.tscn` was checked node by node (gather nodes: PR 15's, then PR 17's). Fixed between the pieces: fish for Drowsmere; the drowned braziers' look; the Carter's Slate moved off a new fiber node; sounds for the Matriarch and her feathers, music and wind for Drowsmere; campfires no longer sound like forges; the dry Sunfall River is silent. New test flies the glide course with the real movement. Smoke default and `-Party` pass, 0 corrections; two bots on Ashvale 0 corrections. Known: a bot against the trial map's south wall can get one 2 cm correction, on PR 18 alone too. `tools/try_combined.ps1` not run on Windows. Hand check in §4 |
| Astra | 2026-12-26 | Merged main at 2cec24d into astra/motion-v5.5 for PR 27. Kept the inventory equipment notification for Rangers and the synchronized wing-level path from PR 22. Retained both sets of handoff and progress entries. All 2,295 unit tests passed. Standard, party and Ranger smoke passed, zero prediction corrections. Fighter weapon study remains separate. |
| Astra | 2026-12-26 | PR 27 follow-up. Reproduced crossbow and Firebolts cancellations and longbow-to-Firebolts running swap jumps. Blend from the last solved upper pose on either Ranger. Both hands under 8 cm on the first transition frame across 12 running phases at 60 Hz. All 2,295 tests and standard, party and Ranger smoke passed with zero corrections. Live checks pending. Fighter Weapons v1.2 stays in the studio. |
| Astra | 2026-12-27 | PR 27. Adapted Claude's cycle rewind and standing swap patch. Also blend the hips into a planted projectile ability. A local graphical Ranger client in Ashvale with scripted presentation inputs showed under 1 mm first-frame movement for the measured longbow interrupt and standing Firebolts swap. Manual input checks pending. Both Ranger rigs covered by regression tests. 2,296 tests passed plus standard, party and Ranger smoke with zero corrections. Fighter 1.4 remains a studio preview. |
| Astra | 2026-12-27 | Integrated Fighter Weapons v1.4 for review. 2,300 tests passed plus standard, party and Ranger smoke (Ranger retry after a no-kill run). No wing, paired weapon or floor flags in 2,484 focused spear samples. See section 4 for remaining checks from the broader sweep. |
| Astra | 2026-12-29 | PR 29 review fixes over 23377e5. Verified pre-spawn equipment on all four bodies and checked both Fighters at 60 fps across three tiers. 2,303 unit tests and standard, party and Ranger smoke passed. Manual recheck pending. |
| Astra | 2026-12-29 | PR 29 swing revision. New regression measures reach in the active window, running spear aim, roll into heavy and guarded axe clearance. 2,304 tests passed plus standard, party and Ranger smoke. Three-tier scan and manual checks in section 4. |
| Astra | 2026-12-29 | PR 29 ability reach over bc2e678. Opening Strike and Frenzy checks failed before the patch on both bodies and passed after. 2,304 tests and standard, party and Ranger smoke passed. Awaiting Evan playtest. |

## 7. Costs

| Stage | Cost |
|---|---|
| Building everything above locally | $0 beyond Claude Pro ($20/mo) |
| Playing with friends | $0: host on the developer's PC over Tailscale's free plan (`HOSTING.md`) |
| Always-on playtest server | Hetzner CX23, €5.49/mo, billed hourly; delete after a playtest |
| Live, 50 players at once | about $70–90/mo: Hetzner CCX13 (€42.99) + DigitalOcean managed Postgres ($15.15) + backups |
| Steam release | $100 one time, refunded after $1,000 in revenue |

Prices as of October 2026; Hetzner raised prices twice in 2026, so check before
ordering (OVH's Rise-1 at ~$64/mo is the alternative, with game-focused DDoS
protection). Bandwidth is an estimate: about 10–30 KB/s per player with interest
management. Paid anti-cheat can be skipped because the server decides every hit and
loot roll. Hold off paying for anything until the game is fun to play with friends.
