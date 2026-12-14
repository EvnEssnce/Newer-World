# Progression tiers (build order F1)

The plan the "Next focus" items (PROGRESS.md §3, F2-F9) follow. **Every name, band and
level here is a default for Evan to confirm or change** (PROGRESS.md §4 "Decisions
needed from Evan (session 90)"); the data files hold them, so a rename or a new band is
a data edit, not a code change. Mechanics may borrow from New World; every name here is
our own.

Code word: map areas are **regions** (`Regions`, `RegionRules`, `data/regions.cfg`),
because "zone" already means an area ability.

## The tiers

| | Tier 1 | Tier 2 | Tier 3 |
|---|---|---|---|
| Region | **Ashvale** (today's map, the south) | **Coldmarch** (north of Ashvale: cold highlands, fir forest, grey stone) | **Emberwaste** (north-east: ash plains, scorched cedar, red rock; the phoenix theme's home) |
| Town / outpost | Ashvale Hold | Coldmarch Watch | Cinderfall Camp |
| Enemy gear score | 120-185 (as built) | 190-300 | 300-450 |
| Gathering level needed (Mining, Logging, Harvesting) | 1 | 40 | 75 |
| Node XP multiplier (`node_xp`) | 1.0 | 2.0 | 3.5 |
| Node respawn | ore/wood 60 s, fiber 45 s (as built) | 90 s / 70 s | 120 s / 90 s |
| Ore node → raw → refined | Rustvein Deposit → Rustvein Ore → Rustvein Ingot | Gloomsteel Vein → Gloomsteel Ore → Gloomsteel Ingot | Cinderglass Outcrop → Cinderglass Ore → Cinderglass Ingot |
| Wood node → raw → refined | Windbent Pine → Pine Log → Pine Plank | Frostbark Fir → Frostbark Log → Frostbark Plank | Scorched Cedar → Embercedar Log → Embercedar Plank |
| Fiber node → raw → refined | Thistlebrush → Thistle Fiber → Thistle Linen | Silkreed Clump → Silkreed Fiber → Silkreed Weave | Ashbloom Patch → Ashbloom Fiber → Ashbloom Silk |
| Refining recipe | 3 ore → 1 ingot (as built) | 3 raw + 1 tier 1 refined → 1 (level 40) | 3 raw + 1 tier 2 refined → 1 (level 75) |
| Crafted gear score (the crafter's level moves within it) | 100-150 | 175-300 (recipe level 40-55) | 300-450 (recipe level 75-90) |
| Weapon family | Iron / Ashwood / Emberwood ... (as built) | Gloomsteel (metal weapons), Frostbark (bows, staves) | Cinderglass (metal), Embercedar (bows, staves) |
| Armor families | Padded (as built: balanced) | **Ringmail** (heavy lean: about 1.3× Padded's armor, affixes lean to block stamina and max health) and **Wayfarer** (light lean: about 0.75× armor, affixes lean to stamina and stamina regen) | Ashplate (heavy) and Ashbloom (light) |
| Wing Enhancements | today's six | one per class, "Gloaming" + the class's word (e.g. Gloaming Pinions) | one per class, "Kindled" + the class's word |
| Drops | tier 1 families | tier 2 families; 20% of drops a tier 1 family | tier 3 families; 20% tier 2 |

The crafted band of a tier overlaps the top of the drop band below it, so a crafter
moving up a tier always has something better to make than what drops behind them, and
the best drops of a tier (Epic/Legendary at its top GS) stay worth chasing.

Item families are picked by the killed enemy's gear score: an enemy at or above a
tier's lowest enemy GS rolls that tier's families (F5).

## Perk ideas (later, after Evan's answers)

Perks are effects, not stats; one per Rare+ item at most, from a pool by slot:

- **Kindling** (Wing Enhancement): a kill gives 5 Ember.
- **Second Breath** (chest): a perfect-timed block (in its first 0.2 s) refunds its stamina.
- **Ashen Step** (legs): a dodge through an enemy's swing heals 2% max health.
- **Splinters** (chest): an attacker that hits your guard takes 10% of the blocked damage.
- **Quickened** (weapon): a crit takes 1 s off that weapon's longest cooldown.
- **Hamstringer** (weapon): heavies Slow for 1 s.
- **Ember Ward** (head): Rebirth needs 5 less Ember.
- **Forager's Eye** (head): gathering takes 10% less time.
- **Executioner** (weapon): +10% damage to targets under 30% health.
- **Steady Hands** (legs): stamina regen +15% while blocking.

Salvage (gear back into materials, a fraction of its recipe by tier) comes with the perks.
