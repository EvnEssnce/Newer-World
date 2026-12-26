# The world of Infernus (long-term plan)

Evan's long-term plan for the whole world (2026-12-14), and a first layout for it. This
is a design target, not a build item: nothing here changes the build order in
PROGRESS.md §3 until Evan accepts it, and the map doesn't grow past 800 × 800 m before
the graphics work (§3 G1). The story is in `design/story.md`, example quests in
`design/quests.md`. **Every name, size and position below that Evan didn't give is a
default for him to change**; the open choices are listed at the end and in
PROGRESS.md §4 "Decisions needed from Evan (world and story plan)".

## Evan's targets (his words, 2026-12-14)

- **Map:** "we should aim for 4.5x4.5 as the total map size eventually" (km).
- **Tiers:** "I want to have 5 tiers / bands of gameplay, each one fitting into a linear
  band of 100 GS, a scaling level of tradeskill (E.g. 0-20, 20-45, 45-80, 80-130,
  130-200), and each tier having designated zones (1 zone, 2 zones, 2 zones, 3 zones, 5
  zones). This way late game content takes longer and is more exploratory."
- **Enemies:** "between 10-12 types of mobs, with an additional 5-6 bosses is a good goal
  for this."
- Earlier the same day: the Gloamwarden (build it), flying or hovering enemies in tier 3
  ("close enough to the ground that melee attacks can reach them"), Mixamo animations
  for enemies, enemy difficulty shown as a level later, and graphics quality before the
  map grows.

**Size check:** 4.5 × 4.5 km is 20.25 km². PROGRESS.md §3 notes New World's launch map at
about 55 km², so this is about 37% of it: close to the third Evan first had in mind
(his first guess, 10 × 10 km, would have been nearly twice New World). After a border
of mountains and sea, about 16 km² is playable: about 50 times today's Ashvale region
(800 × 400 m) and 25 times today's whole map. Crossing it from Ashvale to the far north
is about 4 km, 11 minutes at today's run speed (6 m/s), so fast travel or mounts (the
design research's suggestions 12 and later, PROGRESS.md §4) become needed rather than
nice.

## The five tiers

| | Tier 1 | Tier 2 | Tier 3 | Tier 4 | Tier 5 |
|---|---|---|---|---|---|
| Zones | 1 | 2 | 2 | 3 | 5 |
| Gear score band (default) | 100-199 (enemies from 120, as built) | 200-299 | 300-399 | 400-499 | 500-599 |
| Tradeskill levels (Evan's example) | 0-20 | 20-45 | 45-80 | 80-130 | 130-200 |
| Gathering and crafting unlock (default: the band's start) | 0 | 20 | 45 | 80 | 130 |
| Node XP multiplier (default; 1 / 2 / 3.5 as built) | 1 | 2 | 3.5 | 5.5 | 8 |
| Playable area (layout below) | ~0.8 km² | ~2.0 km² | ~3.0 km² | ~4.6 km² | ~5.4 km² |
| Story act (`design/story.md`) | The last free town | The thaw | The ash skies | The stopped seasons | The Pyre Throne |
| Boss (roster below) | Old Cinderhide | The Rime Warden | The Ashwing Matriarch | The Stillkeeper | The Corewright, then Ashbane |

Each tier's gear score band holds both what its enemies are placed at and what its
crafted gear rolls (as T1 already does for tiers 1-3). Inside a tier, a crafter's level
moves the roll up the band across that tier's tradeskill levels (default; see the
decisions), and the loot tier a player can get stays capped by what they've unlocked
(T3), later by a zone's final quest (`design/quests.md` has an example).

### Materials (tiers 4 and 5 are new defaults)

| Tier | Ore → refined | Wood → refined | Fiber → refined |
|---|---|---|---|
| 1 | Rustvein Ore → Ingot (built) | Pine Log → Plank (built) | Thistle Fiber → Linen (built) |
| 2 | Gloomsteel Ore → Ingot | Frostbark Log → Plank | Silkreed Fiber → Weave |
| 3 | Cinderglass Ore → Ingot | Embercedar Log → Plank | Ashbloom Fiber → Silk |
| 4 | Stormiron Ore → Ingot (Skyreach) | Stillbough Log → Plank (Stillwood) | Saltreed Fiber → Cloth (Saltglass) |
| 5 | Dawnshard Ore → Ingot (sunlight caught in crystal) | Ashenyew Log → Plank | Plumegrass Fiber → Silk |

Hides (the gathering line that waited for animals) come from the Emberhart, a passive
animal kind in every tier (roster below).

## Layout (north = −Z, as in the code)

The continent is shaped like a spread wing: narrow at the southern tail, where Ashvale
sits on the coast, and widening to the north, where Ashbane holds the heart of it. Each
tier is a row of zones a step farther north. Coordinates keep today's origin, so
Ashvale's markers stay where they are; the map would run x −2250..2250, z +250..−4250.
Rectangles are rough: real borders follow ridges, rivers and roads, with passes between
zones as Ashvale and Coldmarch have now.

```
 z -4250  ~~~~~~~~~~~~~~~~~~~~~ northern sea and ash peaks ~~~~~~~~~~~~~~~~~~~~
 z -4100 | Hollowsun | Feather-  |  The Pyre   |  Molten-  |  Eclipse  |   T5
         |  Barrens  |  grave    |   Throne    |   reach   |  Steppe   |
 z -2850 +-----------+---+-------+-----+-------+---+-------+-----------+
         |  Skyreach Crags   |     Stillwood     |  Saltglass Shore  |   T4
 z -1750 +---+---------------+---------+---------+---------------+---+
             |       Drowsmere         |       Emberwaste        |       T3
 z  -950     +------+------------------+------------------+------+
                    |      Coldmarch   |   Sunfall Vale   |              T2
 z  -250            +--------+---------+--------+---------+
                             |      Ashvale     |                        T1
 z  +250  ~~~~~~~~~~~~~~~~~~~+~~ southern sea ~~+~~~~~~~~~~~~~~~~~~~~~~~~~~~
        x -2250            -800      0        800                    2250
```

### The 13 zones

| Zone | Tier | Rough bounds (x; z) | Look | Landmark | Outpost | Role in the story |
|---|---|---|---|---|---|---|
| **Ashvale** (built) | 1 | −800..800; +250..−250 | green meadows, pine, the southern coast | the town brazier, Mirror Lake | Ashvale Hold | the last free town; the player's start |
| **Coldmarch** (built in part) | 2 | −1400..0; −250..−950 | blue and silver highlands, firs (T4) | Frostfang Stones | Coldmarch Watch | a winter Ashbane made permanent; the Gloamwardens' home |
| **Sunfall Vale** (built in part, F9) | 2 | 0..1400; −250..−950 | golden river farmland gone grey with ash | the Harvest Sundial, a stone dial taller than a house | Lanternford | the old harvest lands; Husks work the fields for Ashbane |
| **Drowsmere** | 3 | −1900..0; −950..−1750 | misty fens, drowned groves, pale water | the Sunken Aerie, a tower half under the mere | Reedhollow | where feathercores were first tested; Gloomwisps hover over the water |
| **Emberwaste** (not on today's map) | 3 | 0..1900; −950..−1750 | ash plains, scorched cedar, red rock | the Cinder Spire | Cinderfall Camp | the burnt lands; Ashwing Harriers hunt low over them |
| **Skyreach Crags** | 4 | −2100..−700; −1750..−2850 | wind-cut peaks, rope bridges, high meadows | the Eyrie of First Flight | Windward Perch | where firehawks learned to fly; Wing lore |
| **Stillwood** | 4 | −700..700; −1750..−2850 | a forest stuck in late autumn: leaves hang in the air and never fall | the Stopped Clock-Tree | Hushwater | Ashbane stopped the seasons here; the Stillkeeper |
| **Saltglass Shore** | 4 | 700..2100; −1750..−2850 | the east coast, dunes fused into glass | the Glass Lighthouse | Brinewatch | his fire turned the coast to glass; Corethieves |
| **Hollowsun Barrens** | 5 | −2150..−1300; −2850..−4100 | a cracked plain under a dim sun | the Hollow Sun, a ring of stone where the sun was greeted | Last Light | the old sun rites; where the cycle can be restored |
| **Feathergrave** | 5 | −1300..−430; −2850..−4100 | ash-white valleys of rebirth shrines, cages of stolen cores | the Grave of Plumes | none (a held shrine) | where Ashbane keeps the stolen feathercores |
| **The Pyre Throne** | 5 | −430..430; −2850..−4100 | Ashbane's citadel on a volcanic plateau | the Throne's pyre, seen from Stillwood | none | the final zone and Ashbane |
| **Moltenreach** | 5 | 430..1300; −2850..−4100 | lava forges, iron causeways | the Great Bellows | none (a raid camp) | where his creations are made; the Corewright |
| **Eclipse Steppe** | 5 | 1300..2150; −2850..−4100 | grass plains under a sun half covered by ash | the Shadowed Dial | Duskfold | his reach eastward; the last free tribes |

Notes:
- **Today's map.** Ashvale and Coldmarch keep their places and grow. The old Emberwaste
  strip (x 100..400, z −200..−600) is now **Sunfall Vale** (F9, built: outpost
  Lanternford at (240, −310), the Harvest Sundial at (255, −392), the Sunfall River into
  Goldmere, 7 tier 2 camps and 18 tier 2 nodes; `design/enemies.md`), and the name
  Emberwaste moves north-east to a full tier 3 zone when the map grows (decision 5).
- **Drowsmere, first part (2026-12-22):** a first layout stands north of today's Coldmarch at
  x -400..100, z -1000..-600 (500 x 400 m, a default Evan hasn't confirmed), not yet the
  table's bounds. The land east of it (x 100..400) is kept for Emberwaste.
- **Two landmarks per zone at least:** one tall enough to be seen from the zone's
  outpost and the pass into it (the design research's rule), and the Pyre Throne's fire
  visible from all of tier 4, so the goal is always on the horizon.
- **Outposts** have a Forge and a `Towns` marker (Recall); tier 5's held zones have none
  until a quest takes a shrine back (`design/quests.md`).
- **Passes** between rows are the tier gates on the ground: a zone's final quest is
  where the story sends you through the next pass, though nothing blocks walking.

## Ground cover: grassland, groves and forests (Evan, 2026-12-21)

Evan's direction: far more trees, foliage and rocks; Ashvale had too much open space.
**The rule for every zone:** the same three kinds of ground, with each zone setting how
much of each and how thick (data/regions.cfg, `GroundCover`):

- **Open grassland** in patches: few trees, the most small plants (grass clumps, flowers);
  **fiber nodes** live here.
- **Groves** (patches of trees) cover most of a zone: **wood nodes** are common and
  spread through them.
- **A few forests**: thick stands with more rocks; **wood and ore nodes** both, ore more
  than elsewhere.
- Roads, towns, camps, quest spots, waters and the nodes stay clear; reeds ring the ponds.

| Zone | Forest | Groves | Open | Trees per ha (open / grove / forest) | Status |
|---|---|---|---|---|---|
| **Ashvale** | 17% | 50% | 33% | 3 / 110 / 260 | built 2026-12-21: 938 → 2,875 trees, 311 → 394 rocks; 36 new nodes (18 wood, 8 ore, 10 fiber); 2026-12-22: wood and fiber in clusters of 2 to 4 everywhere, 112 → 292 nodes on the map; 2026-12-26: fiber in clusters of 3 to 6, 366 nodes with Drowsmere's |
| **Coldmarch** (proposed) | 35% | 45% | 20% | 3 / 120 / 300, mostly pine | more forest: frostbark and gloomsteel in the forests, silkreed in the few clearings |
| **Sunfall Vale** (proposed) | 8% | 32% | 60% | 4 / 80 / 220, mostly broadleaf | more open: wide fields along the river for silkreed, groves along the banks, one or two woods |
| Later zones | per zone | | | | Drowsmere: drowned groves and open water; Stillwood: nearly all forest; Emberwaste and the steppe: mostly open |

Costs measured on Ashvale (cloud, software renderer, so relative only): +8 to +41 draw
calls per view, primitives +5 to +8%, map load +0.3 s, the server's navmesh bake
3.8 → 4.6 s (polygons 35k → 62k, because trunks cut the navmesh). Evan's 1440p check
decides how far the other zones can go.

## Enemies: 11 kinds and 6 bosses

Kinds are reused across tiers at higher gear scores (the developer's rule, session 62),
so each new kind joins the tier where it first appears and stays.

| Kind | Role | First tier | Story | Status |
|---|---|---|---|---|
| Husk | slow melee club | 1 | a firehawk whose feathercore Ashbane took: it can't be reborn, and his ash moves it | built |
| Thornling | fast pack skirmisher, bleeds | 1 | briar beasts grown wild on spilled ember | built |
| Cinder Seer | ranged caster, keeps its distance | 1 | firehawks who serve Ashbane willingly, casting with stolen ember | built |
| Cragmaw | lone bruiser, guard breaks | 1 | a stone beast fed on ember until it grew huge | built |
| Gloamwarden | camp support: shields campmates, frost Slow | 2 | Ashbane's wardens, keepers of his winter | approved (§3 T5) |
| Emberhart | passive animal: flees, fights when cornered; hides | 1 | wild deer that still follow the seasons | new |
| Gloomwisp | **hovering** caster, drifts and kites over water | 3 | a soul-light left when a feathercore is torn out | new |
| Ashwing Harrier | **hovering** skirmisher, low swoops | 3 | a hawk-shaped creation stitched from stolen plumage | new |
| Forgebound | armoured construct, weak at the back | 4 | iron shells from Moltenreach, driven by a caged core | new |
| Corethief | drains Ember from players (cleansable) | 4 | Ashbane's experiment: a leech made to steal what rebirth needs | new |
| Ashbound Sentinel | shield knight: blocks and parries from the front | 4 | firehawk knights bound to him by their own taken cores | new |

That is 11; a twelfth can be kept for tier 5 or a zone that needs one.

**Hovering kinds** (Evan: "close enough to the ground that melee attacks can reach
them"): their body's lowest point stays at most about 1 m above the ground (to be checked
against the weapons' hitbox heights when built), they follow the ground's height
rather than flying freely, and a Harrier's swoop brings it lower still. They use the
same capsule hit rules as every enemy, lifted. A target over water stays over its
surface.

**Bosses** (one per tier, and Ashbane):

| Boss | Tier, zone | Fight idea (today's systems where possible) |
|---|---|---|
| Old Cinderhide | 1, Ashvale (its north ridge) | a giant Cragmaw: slow cone slams that break guards, Thornlings join at half health. Ashvale's final quest |
| The Rime Warden | 2, Coldmarch (Rime Hollow) | a giant Gloamwarden: frost rings to dodge (enemy zones), shields its wardens, which must fall first |
| The Ashwing Matriarch | 3, Emberwaste | a huge hovering Harrier: swoops across the arena, calls Harriers, lands to rest (the time to hit hardest) |
| The Stillkeeper | 4, Stillwood | Ashbane's lieutenant who stopped the seasons: freezes parts of the arena in place (roots, slows); reborn once with a stolen core |
| The Corewright | 5, Moltenreach | the maker of the feathercore theft: Forgebound adds, an Ember-draining beam, cores that must be freed mid-fight |
| **Ashbane** | 5, the Pyre Throne | rises again after each defeat, drawing on stolen feathercores held in vessels around the arena; breaking the vessels between his rebirths ends them, and the last phase is a fight he can't come back from |

New engine pieces bosses need (later): phases, enemy Rebirth, a larger capsule per kind
(today every enemy hits and is hit as one capsule), arena gates, and a party scale.

## What a 4.5 km map means for the engine (for later, after G1)

Not a plan to build now; notes so the graphics work (§3 G1) doesn't paint itself into
a corner.
- **Terrain:** today's 4 m grid over 4.5 km is 1.27 million cells. One mesh and one
  collision shape won't do: chunks (e.g. 256 m) with lower detail far away, and decor
  MultiMeshes per chunk.
- **Navmesh:** 32 m tiles over the whole map are about 20,000 tiles (today 676 take
  ~4 s), so bake only near camps and roads, or per region on demand.
- **Scenes:** one scene per region, all loaded on the server; a client could load only
  the regions near it.
- **Precision:** single-precision floats are fine within ±2.25 km of the origin.
- **Minimap:** one picture per region instead of one for the map.
- **Collision on every machine** stays identical (CLAUDE.md "Maps"): the same rules
  apply to every chunk.

## Decisions (answered)

**Evan, 2026-12-14: "Keep all defaults."** Every default below is now the plan
(PROGRESS.md §3 T6, T7 and F9 build the first ones).
1. **Gear score bands for five tiers.** This morning: 120-199 / 200-299 / 300-399. Now:
   five linear 100-wide bands. Default: tier 1 100-199 with enemies and crafts from 120
   (unchanged), then 200-299, 300-399, 400-499, 500-599; drops capped at 599 (loot.cfg
   allows 700). Or start tier 1 at 120 and make every band 120 + 100k.
2. **Tier 5 and the gear score curve.** `data/gear.cfg` slows main stats above 500 (New
   World's soft cap), so tier 5 (500-599) gains less per gear score. Default: keep it
   (tier 5 is about perks and bosses), or move the soft cap to 600.
3. **Tradeskill cap and unlocks.** Today the cap is 100 and tiers 2/3 unlock at 40/75
   (the open item 11). Evan's bands put the cap at 200 and the unlocks at 20 / 45 / 80 /
   130. Default: take his bands (they replace 40/75), stretch the XP curve so 200 takes
   about as long as you'd want, and move a tier's crafted gear score up its band across
   that tier's own levels (tier 1 crafts reach 199 at level 20).
4. **Character level cap.** Today 30 (Wing tree full at 20, bonus points to 30). Five
   tiers may want more. Default: keep 30 until tier 3 is built, then decide (e.g. 60,
   about 12 levels per tier).
   **Region recommended levels** (Evan, 2026-12-15): Ashvale 1-15, Coldmarch 15-30,
   Sunfall Vale 15-30 (within today's cap of 30). The region banner shows "Recommended
   level N+" in place of the tier and gear score line (built: `recommended_level_min`/
   `recommended_level_max` per region in data/regions.cfg; the tier and band stay on the
   full map). Ashvale (minimum level 1): hide the line (Evan, 2026-12-16); Coldmarch and
   Sunfall Vale keep "Recommended level 15+". Later tiers get theirs when the cap is raised.
5. **Emberwaste's place.** Default: it stays tier 3 and moves north-east (this layout);
   today's strip beside Coldmarch becomes part of Sunfall Vale, a new tier 2 zone. Built
   (F9).
6. **Zone names, layout and outposts** above (Sunfall Vale, Drowsmere, Skyreach Crags,
   Stillwood, Saltglass Shore, Hollowsun Barrens, Feathergrave, the Pyre Throne,
   Moltenreach, Eclipse Steppe; Lanternford, Reedhollow, Windward Perch, Hushwater,
   Brinewatch, Last Light, Duskfold). Keep or rename?
7. **The roster:** the six new kinds and the six bosses above. Keep, rename or swap?
8. **Tier 4 and 5 materials** (Stormiron, Stillbough, Saltreed; Dawnshard, Ashenyew,
   Plumegrass) and node XP ×5.5 / ×8. Keep?
9. **Which quest unlocks a tier's loot:** default, the final quest of any one zone in the
   tier below (Ashvale's for tier 2; Coldmarch's or Sunfall Vale's for tier 3; and so
   on), replacing the crafting-level placeholder in T3 once quests exist
   (`design/quests.md` has an example).
