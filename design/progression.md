# Progression tiers (build order F1)

The plan the "Next focus" items (PROGRESS.md §3, F2-F9) follow. **Every name, band and
level here is a default for Evan to confirm or change** (PROGRESS.md §4 "Decisions
needed from Evan (session 90)"); the data files hold them, so a rename or a new band is
a data edit, not a code change. Mechanics may borrow from New World; every name here is
our own.

**Evan's answers (2026-12-14):** names, map, banner and locked nodes kept; bands by
hundreds for enemies and crafting (120-199 / 200-299 / 300-399), tier 2/3 nodes gather
like tier 1 (only the level differs), and the loot tier capped by what the player can
get. These are the table below; the data files catch up in PROGRESS.md §3 items T1-T3.
Built in session 92 (PROGRESS.md §3 T1-T7), with the five bands and the 20 / 45 unlocks below.

**Long term (2026-12-14):** Evan's five-tier plan for a 4.5 km world is in
`design/world.md`; where it differs from this table (bands past tier 3, tradeskill cap
200 with unlocks at 20 / 45 / 80 / 130, Emberwaste's place) the choices wait for him
there. **He kept them all (2026-12-14)**: bands 100-199 ... 500-599, tradeskill cap
200 with unlocks 20 / 45 / 80 / 130 (replacing 40 / 75 below), and Emberwaste moving
north-east with Sunfall Vale (tier 2) in its place (PROGRESS.md §3 T6, T7, F9).

Code word: map areas are **regions** (`Regions`, `RegionRules`, `data/regions.cfg`),
because "zone" already means an area ability.

## The tiers

| | Tier 1 | Tier 2 | Tier 3 |
|---|---|---|---|
| Region | **Ashvale** (today's map, the south) | **Coldmarch** (north of Ashvale: cold highlands, fir forest, grey stone) and **Sunfall Vale** (north-east: golden river farmland gone grey with ash; F9) | **Emberwaste** (north-east past today's map, for when it grows: ash plains, scorched cedar, red rock; the phoenix theme's home), and Drowsmere (`design/world.md`) |
| Town / outpost | Ashvale Hold | Coldmarch Watch, Lanternford | Cinderfall Camp |
| Enemy gear score (region band) | 120-199 (band 100-199) | 200-299 | 300-399 |
| Gathering level needed (Mining, Logging, Harvesting) | 1 | 20 | 45 |
| Node XP multiplier (`node_xp`) | 1.0 | 2.0 | 3.5 |
| Gather time and respawn | ore/wood 3.0 s and 60 s, fiber 1.5 s and 45 s | same as tier 1 | same as tier 1 |
| Ore node → raw → refined | Rustvein Deposit → Rustvein Ore → Rustvein Ingot | Gloomsteel Vein → Gloomsteel Ore → Gloomsteel Ingot | Cinderglass Outcrop → Cinderglass Ore → Cinderglass Ingot |
| Wood node → raw → refined | Windbent Pine → Pine Log → Pine Plank | Frostbark Fir → Frostbark Log → Frostbark Plank | Scorched Cedar → Embercedar Log → Embercedar Plank |
| Fiber node → raw → refined | Thistlebrush → Thistle Fiber → Thistle Linen | Silkreed Clump → Silkreed Fiber → Silkreed Weave | Ashbloom Patch → Ashbloom Fiber → Ashbloom Silk |
| Refining recipe | 3 ore → 1 ingot (as built) | 3 raw + 1 tier 1 refined → 1 (level 20) | 3 raw + 1 tier 2 refined → 1 (level 45) |
| Crafted gear score (the crafter's level moves within it) | 120-199 (top at level 20) | 200-299 (recipe level 20-28, top at 45) | 300-399 (recipe level 45-55, top at 80) |
| Weapon family | Iron / Ashwood / Emberwood ... (as built) | Gloomsteel (metal weapons), Frostbark (bows, staves) | Cinderglass (metal), Embercedar (bows, staves) |
| Armor families | Padded (as built: balanced) | **Ringmail** (heavy lean: about 1.3× Padded's armor, affixes lean to block stamina and max health) and **Wayfarer** (light lean: about 0.75× armor, affixes lean to stamina and stamina regen) | Ashplate (heavy) and Ashbloom (light) |
| Wing Enhancements | today's six | one per class, "Gloaming" + the class's word (e.g. Gloaming Pinions) | one per class, "Kindled" + the class's word |
| Drops (capped at the highest tier the player has unlocked) | tier 1 families | tier 2 families; 20% of drops a tier 1 family | tier 3 families; 20% tier 2 |

The crafted band of a tier overlaps the top of the drop band below it, so a crafter
moving up a tier always has something better to make than what drops behind them, and
the best drops of a tier (Epic/Legendary at its top GS) stay worth chasing.

Item families are picked by the killed enemy's gear score: an enemy at or above a
tier's lowest enemy GS rolls that tier's families (F5), but never above the highest tier
the player has unlocked (T3: for now the crafting level that tier's recipes need; later a
mission or a zone's final quest). A drop's gear score stays inside its tier's band.

## Perk ideas

Perks are effects, not stats; one per Rare+ item at most, from a pool by slot
(session 96: built as `data/perks.cfg` / `PerkDefs`; see CLAUDE.md "Loot and gear").
All of them are in the game (the last twelve since 2026-12-27; values in `data/perks.cfg`):

- **Kindling** (Wing Enhancement): a kill gives 5 Ember. *Built* (every player with kill credit).
- **Second Breath** (chest): a perfect-timed block (in its first 0.3 s) refunds its stamina. *Built.*
- **Ashen Step** (legs): a dodge through an enemy's swing heals 2% max health. *Built* (any evade, once per hit).
- **Splinters** (chest): an attacker that hits your guard takes 10% of the blocked damage. *Built* (10% of the hit's damage before the block).
- **Quickened** (weapon): a crit takes 1.5 s off that weapon's longest cooldown. *Built.*
- **Hamstringer** (weapon): heavies Slow for 1 s. *Built* (melee heavies).
- **Ember Ward** (head): Rebirth needs 5 less Ember. *Built.*
- **Forager's Eye** (head): gathering takes 10% less time. *Built.*
- **Executioner** (weapon): +10% damage to targets under 30% health. *Built.*
- **Steady Hands** (legs): stamina regen +50% while blocking (blocking slows regen, so 15% was not felt). *Built.*
- **Changeover** (weapon): more damage for a few seconds after swapping to it.
- **Stoked** (weapon): more damage for each hit in a row on one target.
- **Hearthlight** (head): a Wing ability heals you and party members near you.
- **Far Sight** (head): more damage to far targets.
- **Banked Fire** (chest): falling below 30% health cuts damage taken for a few seconds.
- **Slipstream** (legs): dodging through a hit gives a short damage boost.
- **Ashrunner** (legs): a kill you helped with makes you faster.
- **Backdraft** (Wing Enhancement): a Wing ability shortens your weapon cooldowns.
- **Rising Heat** (Wing Enhancement): a Wing ability gives a short damage boost.

## Reasons to craft and trade (2026-12-27)

Drops stay the surprise; crafting is how you get exactly what you want. Salvaging a perk you
don't need gives seals of it, gathering now and then gives a cinder of one bonus stat, and the
Forge spends them to guarantee that perk or stat. Tempering keeps a loved piece useful and asks
for a skilled crafter, who may be somebody else: all of it can be traded.

## Pacing check: the main story against levels, gear and tradeskills (ongoing)

Evan (2026-12-15, playtest call): "One thing that we should add to the overall, like, design notes and and progress as
we're testing this is to check how the progression of the main storyline quest also matches
with the difficulty of enemies, the gear needed to approach those enemies. And then how much
trade skill level you get in needing to make all of those level, because I would hate to have
the the average gameplay experience be that someone finishes the main storyline for act 1, is
ready to enter the next area, but their their character level, trade skill level, all of that
stuff is just way lower than it should be considering where they are in the main storyline."

**A standing design check, not a build item.** Whenever quests, XP curves, enemy gear
scores, loot or crafting bands change, and at each playtest, check that a player who
finishes an act's main story chain (`design/quests.md`: Act 1 = 1.1-1.5 in Ashvale) arrives
at the next region's recommended level (Ashvale 1-15, Coldmarch and Sunfall Vale 15-30,
`design/world.md`) with gear and tradeskill levels that fit it:
- **Character level:** the XP from the act's quests, the kills and gathers they ask for, and
  the ordinary play between them reaches the next region's recommended level (not far below).
- **Gear:** the drops and crafts reachable during the act (enemy gear scores, loot bands,
  crafting gear score by tradeskill level) are enough for the next region's enemies.
- **Tradeskills:** the gathering and crafting the act leads the player into reaches the next
  tier's unlock (20 for tier 2 nodes and recipes) without a separate grind.
Write down the numbers each time (a short table: per act, expected level, gear score and
tradeskill levels at the end vs the next region's needs) and flag any gap in PROGRESS.md §4
for Evan. `tools/pacing_report.ps1` prints the levels part from data/ (quest rewards and only
the kills, gathers and crafts the steps ask for; enemies met on the way come on top).

**First real check (2026-12-22, a retune for Evan to try).** Before: Act 1's story left a
player at level 4 and every quest in the game together at 8, against the 15 Act 2 asks for.
The retune makes each character level cost 300 XP more than the last (31,500 to level 15, was
128,000), makes a tradeskill point worth a character XP point (was 0.6), makes tradeskill
levels cheaper (5,400 XP to 20, was 67,100) and raises quest XP:

| Before Act 2 (needs level 15, Logging 20) | Was | Now |
|---|---|---|
| Act 1's story only | level 4 | level 10 |
| Act 1's story and Ashvale's five side quests | level 5, Logging 1 | level 13, Logging 5 (was 14 until 2026-12-26) |
| After Act 2's story and side quests | level 8 | level 20 |

Logging was the outlier (Evan, 2026-12-26: 15 after 10-15 minutes, the others about 7): two side
quests handed out 2,400 Logging XP. Now 200; the rest is character XP, so character levels are
unchanged. Logging 20 takes about 90 more pines than it did.

Still short for a player who skips the side quests: about 16,000 XP. Evan (2026-12-22): Act 2
stays at level 15; side systems that also give character XP close the gap instead.

**Side systems (Evan, 2026-12-22: both, discoveries first).** Built first: the journal
(`data/journal.cfg`): places to discover, lore pages, and a bonus for the first of each enemy,
gather and craft. A find is worth about a tenth of a level where it lies; all of Ashvale's
together give 8,700 XP (650 of it first catches), so Act 1's story, its side quests and those finds reach level 15
exactly, and the story and the finds alone reach 12.

Built second: **fishing and cooking** (`data/fishing.cfg`, the cooking recipes). Six fish by
region and level; six meals of 15 minutes, one at a time, that help recovery and a little in
fights (at most +8% damage, -8% damage taken). Steady fishing is meant to match steady tier 1
chopping, about 5,500 to 6,500 XP an hour (worked out from the timings, not played), so it's a
choice, not the fastest way up.

**Rule of thumb for new quest XP:** a main story quest gives about one level at the level
it's played at (level x 300), a zone's final quest about two, a side quest half to one (Act
2's story gives a little less, so it ends near level 20 with the Wing tree full).

