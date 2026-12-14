# Enemies and camps

Build order 5.1 (Milestone 6, session 62): three camp enemy kinds beside the Husk,
each with its own loot table and a higher gear score band, placed as camps on the
test map. Names are original. Every number is in `data/enemy_<kind>.cfg` and
`data/loot.cfg`; this file is the intent.

| Kind (id) | Role | Health | Hits | Loot (GS, drop) | XP (kill / mastery) | Camp |
|---|---|---|---|---|---|---|
Stats below are at the kind's own gear score; the camps are placed higher (see
"Scaling by gear score"). Loot is a band around the killed enemy's gear score.

| Kind (id) | Role | Kind GS | Health | Hits | Loot band (drop) | XP (kill / mastery) | Camp (placed GS) |
|---|---|---|---|---|---|---|---|
| Husk (`husk`) | slow melee club | 120 | 600 | 120, 0.6 s windup | −19/+20 (30%) | 50 / 40 | 2 at (0, -15) (120) |
| Thornling (`thorn`) | fast pack skirmisher: lunging bites that bleed, backs off between bites | 125 | 320 | 55 + Bleed, 0.35 s windup | −15/+25 (22.5%) | 40 / 30 | 2 east at (24, 0) (140) |
| Cinder Seer (`seer`) | ranged caster: a slow, dodgeable ember orb; keeps its distance | 135 | 420 | 70 (+ Burn) at 13 m, 0.8 s windup | −15/+25 (30%) | 70 / 55 | 2 west at (-24, -6) (150) |
| Cragmaw (`crag`) | lone bruiser: a slow frontal slam that breaks guards and knocks back; barely staggers, turns slowly (flank it) | 160 | 2400 | 240 cone, 1.2 s windup | −10/+20 (50%, 2 items) | 220 / 160 | 1 north-east at (21, -23) (180) |

Shared engine work (session 62):
- **Looks** per kind: `game/enemy/looks/<kind>_look.gd` (extends `EnemyLook`),
  placeholder low-poly parts built in code; a kind without one looks like a Husk.
- **Camps:** an `EnemySpawns` marker's `metadata/camp`; when one member starts
  fighting, the idle rest join in against the same player (`EnemyBrain.alert`).
- **Keep distance** (`[ai] keep_distance`, `retreat_speed`): between swings the
  enemy backs away from a nearer target (Thornling hit-and-run, the Seer's spacing).
- **Enemy projectiles:** an enemy `[attack]` with `projectile` throws it at its
  target on the release tick (`ProjectileSystem.server_fire_enemy`); they hit
  players only, through the normal block/parry/i-frame rules.
- **Display names** (`[stats] name`) and a ~10-byte smaller enemy snapshot entry
  (yaw as a 32-bit float, health rounded up).

Snapshot budget: 8 enemies (with the dummy). `-Bots 6` measured 1111 bytes max with
3 enemies before; more camps need interest management (build order "network headroom").

## Scaling by gear score (developer's direction; built in session 62)

Few kinds, many strengths: about **10–12 enemy kinds across the whole game**, each
reused in every zone tier, with its **gear score** set by where it's placed. Drops
follow the enemy you fought, not a fixed band per kind.

- **Enemy gear score per placement**: a camp marker gives the enemy's GS
  (`metadata/gear_score`; later a zone's default), else the kind file's
  `[stats] gear_score`, which is also the GS its stats are written at.
- **Stats scale with it** (`data/scaling.cfg`): health and damage multipliers
  per GS (a curve like `GearScore.factor`, likely steeper, since players gain from gear
  and levels too); block stamina damage with damage; speeds, timings, ranges and AI
  don't scale (they're the kind's feel). Armor piercing already uses the enemy's GS.
  XP per kill scales too.
- **Loot GS from the enemy's GS**: a loot table gives a band *relative* to the enemy
  (e.g. −10 to +15), so the same Thornling drops 110–150 in a starting zone and
  250–290 later; a kind's table keeps its item weights and drop chance, and elites
  (the Cragmaw) get a higher offset and better rarity odds. Rarity odds may also rise
  with GS.
- Built: `data/scaling.cfg` (health 1.6%, damage 1.12%, XP 1.6% per 5 GS),
  `EnemyParams.scaled_to`, relative loot bands, nameplates "Name  GS N" (clients read
  the marker by enemy id, so snapshots stay the same size). Not yet: rarity odds
  rising with GS, zone-wide defaults (5.2).
- Drop chances halved (developer, session 62), rarity weights unchanged.

## Coldmarch camps (F8, tier 2; defaults for Evan)

Today's four kinds, placed at tier 2 gear scores (data/regions.cfg's band 190-300),
harder to the north. **Evan (2026-12-14):** the tier 2 band becomes 200-299, so these
move into it (PROGRESS.md §3 T1; Frostgate's 195 goes to 200 or more). Gear scores are marker `metadata/gear_score` on `ashvale.tscn`.

| Camp | Kind | Count | Where | GS |
|---|---|---|---|---|
| Frostgate | Husk | 3 | (−165, −262), by the north-west pass road | 200 |
| Pass thicket | Thornling | 3 | (50, −295), east of the North Pass road | 205 |
| Rimewood | Thornling | 3 | (−250, −315), the west fells' forest | 215 |
| Hoarstone circle | Cinder Seer | 3 | (−150, −395), a ring of 4 stones | 235 |
| Divide ruins | Cinder Seer | 2 | (40, −455), south of the Divide road | 250 |
| North Husks | Husk | 3 | (−130, −505) | 260 |
| North Knoll | Cragmaw | 1 | (−60, −475), on the knoll | 275 |
| Rime Hollow | Cragmaw | 2 | (−250, −520), in a hollow | 295 |

## Sunfall Vale camps (F9, tier 2; defaults for Evan)

Sunfall Vale (x 100..400, z −200..−600, east of the north divide) took Emberwaste's
place on today's map (Evan, 2026-12-14: Emberwaste stays tier 3 and moves north-east
when the map grows). Today's kinds at tier 2 gear scores, harder to the north, one
Gloamwarden with the Millrace Husks. Husks work the fields for Ashbane
(`design/world.md`). Marker `metadata/gear_score` on `ashvale.tscn`.

| Camp | Kind | Count | Where | GS |
|---|---|---|---|---|
| Sunfall Fields | Husk | 3 | (172, −334), by the Divide road west of Lanternford | 205 |
| Hedgerow | Thornling | 3 | (330, −330), the east field road's end | 215 |
| Granary ruins | Cinder Seer | 3 | (175, −405), a ruined wall and pillar on the Divide road | 235 |
| Ashfield | Thornling | 3 | (335, −440), on the east field road | 245 |
| Millrace | Husk + Gloamwarden | 3 + 1 | (190, −488), the mill road's end | 260 |
| Barrowfield | Cragmaw | 2 | (320, −520), the east field road's end | 285 |
| Stubble Knoll | Cragmaw | 1 | (245, −550), the north road's end | 295 |

**Approved by Evan (2026-12-14), to build (PROGRESS.md §3 T5):** the **Gloamwarden** (`warden`), a camp
support for tier 2 and up. It stays at the back of its camp, and every few seconds
gives the campmates near it a damage-reduction buff (a ring on the ground, like Ember
Mantle's Warded) and pulses a short frost Slow around itself when a player comes
close. Killing it first is the camp's puzzle; it has low health and no ranged attack.
Mostly today's parts (a `[ai] keep_distance` kind, statuses, a look); the one new
piece is an enemy placing a zone (data/zones.cfg; today only players do). It would be
kind 5 of the ~10-12.

**Built (2026-12-14, the tier plan dev run):** `data/enemy_warden.cfg`, look
`game/enemy/looks/warden_look.gd` (a tall robed keeper in silver-blue with a crown of
ice shards and a frost-crystal staff that flares in its windup). 380 health at GS 200
(a Husk there has ~770), a weak staff swing (55, 2.2 m), `keep_distance` 6 m: it backs
off between swings. Its casts (`EnemyCasts`, `[cast_<id>]` sections, new): **Gloamward
ring** (`warden_ward`, 7 m, 5 s, pulses each second: campmates inside take 30% less
damage for 1.5 s; every 8 s while it fights, the first 1 s in) and **frost ring**
(`warden_frost`, 3.5 m, one pulse 0.6 s after it's placed: Chilled, 40% slower for
2.5 s; whenever its target is within 3.5 m, every 6 s). Placed with the Frostgate
Husks (−171, −264, GS 200) and the Rimewood Thornlings (−260, −313, GS 215), and with
the test map's Thornlings (smoke test). Loot table `warden` (like the Seer's, staves
and Wing Enhancements more likely). All numbers are first guesses for Evan to tune.
