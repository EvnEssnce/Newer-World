# Example quests

Example quests for the world in `design/world.md` and the story in `design/story.md`,
drafted 2026-12-14 at Evan's request ("I want to have subagents start designing what some
example quests could look like"). They show the kinds of quests the game could have:
main story beats against Ashbane, side and exploration quests, tradeskill quests, and the
zone final quests that would replace today's crafting-level placeholder for unlocking a
tier's loot (PROGRESS.md §3 T3). **Every name, number and reward is a default for Evan to
change.** The game has no quest system yet; each quest ends with what it would need.

Notes for reading them:
- Two quests here end at the Rime Warden: the main story's "What the Winter Hides" and
  Coldmarch's zone final quest "The Thaw". They are two takes on one finale; the real
  game would merge them (a zone's final quest can be its act's main story quest).
- Tradeskill levels use Evan's new bands (tier 2 at 20, tier 3 at 45, tier 4 at 80),
  which are still a decision (`design/world.md` decision 3); today's data unlocks tiers
  2 and 3 at 40 and 75.
- Rewards: XP is scaled against today's kill and recipe XP; gear scores sit inside each
  tier's default band (100-199 ... 500-599, `design/world.md` decision 1).

What the quests would need, together: NPCs with dialogue, a quest log and objective
counters, quest items in the bag, discovery triggers at landmarks, a saved per-character
list of finished quests, boss phases and enemy Rebirth, and (for a few) escorts and
timed events.

## Main story

These six quests sketch the spine of the story in `design/story.md`: one quest per act, plus the finale. Each one pushes Ashbane back from one row of the map in `design/world.md`, and each teaches one more thing about the feathercore: how it brings a firehawk back, how it sharpens the senses, how it feeds the wings, how deep the bond goes, and why rebirth only works with the cycle. Every name, number and reward is a default for Evan to change. The game has no quest system yet, so each quest ends with what it reuses and what it would need.

### The First Kindling (Act 1, tier 1, Ashvale, main story)
- **Giver and where:** Maera Dawnplume, keeper of the great brazier on Ashvale Hold's plaza.
- **Story hook:** The player's feathercore has just woken, and Husks are walking the south road. Maera wants the player to fall once, rise once, and understand what the Husks have lost.
- **Goal:** Live through your first Rebirth and learn what a feathercore does.
- **Steps:**
  1. Talk to Maera at the brazier. She explains Ember, and the Ember bar's Rebirth marker.
  2. Walk to the Husk camp west of town (−55, 72) and kill 3 Husks.
  3. Fight on until you fall with 50 Ember or more and rise in your first Rebirth (the game's own automatic Rebirth).
  4. Take a cold feather clasp from a Husk: a keepsake from one of Ashvale's own lost folk.
  5. Bring the clasp back to Maera. She explains the cooling time, and that a Husk can never rise again.
- **Rewards:** 500 character XP; 200 mastery XP for the weapon out; Maera's Ember Hood (head, Uncommon, GS 130). Reveal: the Husks were people of Ashvale. Opens the next Ashvale quests on the road to Old Cinderhide.
- **Systems it uses:** the brazier and town plaza, Husk camps, Ember and Rebirth, personal loot (a quest item on the Husk's table). New: an NPC with dialogue, a quest log, an objective counter (kills), an objective that listens for a Rebirth event, and quest items in the bag.

### What the Winter Hides (Act 2, tier 2, Coldmarch, main story)
- **Giver and where:** Captain Sela Rimebright, at Coldmarch Watch.
- **Story hook:** Coldmarch's winter never ends, and the Watch's signal fire is dying. Near the Frostfang Stones the player feels something new: a stolen feathercore, calling out through the cold.
- **Goal:** Follow the pull of the stolen core and break the Rime Warden's hold on the winter.
- **Steps:**
  1. Gather 10 Frostbark Logs for the Watch's signal fire (needs Logging 20).
  2. Kill 4 Gloamwardens. Each one carries a shard of the winter's ward.
  3. Reach the Frostfang Stones and follow the pull of the stolen core: a sense ring on the minimap that grows warmer as you near it.
  4. Defeat the Rime Warden in Rime Hollow. Its shielding wardens must fall first.
  5. Carry the Warden's frozen core back to the signal fire, and watch it thaw.
- **Rewards:** 2,500 character XP; 800 mastery XP; 300 Logging XP; Rimebright's Ringmail Cuirass (chest, Rare, GS 270). Unlocks tier 3 loot drops (decision 9 in world.md). Reveal: the cores Ashbane took are still alive somewhere, and the player can feel them.
- **Systems it uses:** tier 2 gathering and Logging levels, the Gloamwarden camp, enemy zones (frost rings), the minimap. New: a sense marker on the minimap, a carried item that slows you or can't be dropped, boss phases, and a quest flag that raises the loot cap.

### The Drowned Aerie (Act 3, tier 3, Drowsmere, main story)
- **Giver and where:** Archivist Oren Quillsong, at Reedhollow.
- **Story hook:** Oren has traced Ashbane's first experiments to the Sunken Aerie, a tower half under the mere. The pale lights drifting over the water are Gloomwisps: what is left when a core is torn out.
- **Goal:** Search the Sunken Aerie and learn how a core feeds the wings.
- **Steps:**
  1. Wade out to the Sunken Aerie across the shallow mere.
  2. Kill 6 Gloomwisps. They hover low over the water and drift away, but stay within melee reach.
  3. Collect 6 wisp-lights from them.
  4. Use any Wing ability beside each of the tower's 3 drowned braziers to relight them with your own Ember.
  5. Read Ashbane's flooded ledger in the tower's top room, then bring it to Oren.
- **Rewards:** 6,000 character XP; 1,500 mastery XP; a tier 3 Wing Enhancement for your class (for example Kindled Pinions, Rare, GS 345). Unlocks Reedhollow's Recall point. Reveal: Wing abilities burn the core's own Ember, and a core can be made stronger.
- **Systems it uses:** water (wadeable beds), the hovering Gloomwisp, Wing abilities and Ember costs, Recall towns, Wing Enhancements. New: hovering enemy movement, interactable objects (braziers, a ledger), an objective that counts a Wing ability cast in a marked area, and a Recall point unlocked by a quest.

### The Season That Would Not Turn (Act 4, tier 4, Stillwood, main story)
- **Giver and where:** Oren Quillsong, at Hushwater.
- **Story hook:** In Stillwood the leaves hang in the air and never fall. The Stillkeeper, Ashbane's lieutenant, holds the season still, and carries a stolen core that lets him rise once.
- **Goal:** Free the Stopped Clock-Tree and bring down the Stillkeeper twice.
- **Steps:**
  1. Reach the Stopped Clock-Tree.
  2. Kill 4 Ashbound Sentinels guarding it. They block from the front, so flank them.
  3. Take a fading core from the last Sentinel and carry it to Hushwater's brazier before it goes dark (2 minutes).
  4. Defeat the Stillkeeper under the Clock-Tree. Dodge the frozen patches that root and slow.
  5. Defeat him again when he rises with the stolen core.
- **Rewards:** 12,000 character XP; 2,500 mastery XP; the Stillkeeper's Halted Edge (a weapon of your class, Epic, GS 465). Unlocks tier 5 loot drops. Reveal: a core grows with its owner, and one torn away slowly fades. Borrowed rebirth only works once.
- **Systems it uses:** the Ashbound Sentinel's block and parry, Root and Slow statuses, enemy zones, the enemy's own Rebirth. New: a timed carry objective, a boss that rises once (enemy Rebirth), boss phases, and an arena gate.

### Cages of the Grave (Act 5, tier 5, Feathergrave, main story)
- **Giver and where:** Maera Dawnplume, who has come north to Last Light in the Hollowsun Barrens.
- **Story hook:** In the valleys of Feathergrave, Ashbane keeps the cores he stole in iron cages around old rebirth shrines. Maera believes a freed core can still rise with the cycle.
- **Goal:** Free the caged feathercores at the Grave of Plumes and take the shrine back.
- **Steps:**
  1. Reach the Grave of Plumes.
  2. Kill the Corethieves around each cage. Cleanse the Ember drain they put on you.
  3. Break open 5 cages. Each takes a few seconds of standing still, and any hit stops it.
  4. Defend the shrine for 3 minutes while the freed cores rekindle, against waves of Husks and Corethieves.
  5. Light the shrine's brazier to claim it.
- **Rewards:** 20,000 character XP; 3,000 mastery XP; Dawnplume's Mantle (chest, Epic, GS 560). Unlocks the Grave of Plumes as an outpost with a Forge and a Recall point. Reveal: a core only rises with the cycle, so Ashbane's endless rebirth is borrowed from everyone he took from.
- **Systems it uses:** the Corethief and cleanses, the busy lock from gathering (cancelled by damage) for breaking cages, Forge stations and Recall towns. New: breakable objects, a defend-a-spot objective with timed waves, and an outpost that a quest turns on for everyone.

### The Last Rebirth (Finale, tier 5, the Pyre Throne, main story)
- **Giver and where:** Maera Dawnplume and Oren Quillsong, at the retaken Grave of Plumes.
- **Story hook:** Ashbane waits on his throne, ringed by vessels full of stolen feathercores. While one vessel stands, he will not stay down.
- **Goal:** Break every vessel and give Ashbane a death he can't come back from.
- **Steps:**
  1. Form a party (up to 5 suggested) and fight up the causeway through Forgebound and Ashbound Sentinels.
  2. Reach the Throne's pyre and bring Ashbane down for the first time.
  3. Each time he falls, he rises from a vessel. Break that vessel before he finishes rising.
  4. Break all 4 vessels, then defeat him in his last phase.
  5. Carry the freed cores to the Hollow Sun and greet the sun at its ring of stones.
- **Rewards:** 30,000 character XP; 4,000 mastery XP; a Legendary weapon of your class (GS 595); a cosmetic title. Ending: the sun brightens over the north, and the seasons begin to turn again.
- **Systems it uses:** parties and allies, Rebirth, every tier 4 and 5 kind. New: boss phases, enemy Rebirth tied to breakable objects, a larger boss capsule, arena gates, boss health scaled by party size, and a world-wide story ending.

## Side and exploration quests

Six example quests beside the main story, one or more per tier, to show the kinds of
side work Infernus could hold. Side quests come from a person with a problem; exploration
quests send the player to a landmark and reward them for looking around. Every name,
number and reward is a default for Evan to change. The game has no quest system yet, so
each quest ends with the existing systems it reuses and the new pieces it would need.

### The Lantern for Bram (tier 1, Ashvale, side)
- **Giver and where:** Hesta Furrowell, a farmer at the east gate of Ashvale Hold.
- **Story hook:** Hesta's brother Bram went out with the wood carts last spring and never
  came back. A herder has seen a Husk near the east camp that still carries Bram's lantern.
- **Goal:** Find the Husk that was Bram, lay him to rest, and bring his lantern home.
- **Steps:**
  1. Talk to Maera Dawnplume at the town brazier, who explains what a Husk is and why it can't be reborn.
  2. Reach the east Husk camp (55, 66) and find the Husk with the lantern (a named Husk, "Bram's Husk", GS 130).
  3. Defeat it. It drops Bram's Lantern, a quest item that can't be traded or discarded.
  4. Carry the lantern back and light it at the town brazier with Maera.
  5. Give it to Hesta. Maera tells her that a taken core is kept, not burned, so it may one day be freed.
- **Rewards:** 400 character XP, mastery XP for the weapon out, a Common or Uncommon
  "Furrowell Cloak" chest piece at GS 130, and Hesta's family name on the town's memorial
  stone (a small piece of set dressing for the player's later Feathergrave quest).
- **Systems it uses:** enemy camps, loot drops, the inventory, Ashvale's markers. New: an
  NPC dialogue, a quest log, a named enemy placed on a camp marker, a quest item (bound,
  no discard), and a "use item at a place" trigger at the brazier.

### Follow the Red Stag (tier 1, Ashvale, side)
- **Giver and where:** Tovin Coalhand at the Forge in Ashvale Hold.
- **Story hook:** Tovin's padded armor needs straps, and thistle linen tears. The
  Emberharts still follow the seasons, and an old hunter's rule says take one hide a
  season and no more.
- **Goal:** Hunt Emberharts, skin them, and learn the hide line from Tovin.
- **Steps:**
  1. Talk to Tovin, who gives you a Skinning Knife and starts the Skinning tradeskill.
  2. Find an Emberhart herd in the south-west meadows. They flee when you come near; corner one against the lake or the hills.
  3. Defeat 3 Emberharts (GS 120). A cornered one charges and kicks, so watch the windup.
  4. Skin each body with F (a short gather lock, like a node) for Emberhart Hide.
  5. Cure 3 hides at the Forge into Cured Leather (a refining recipe) and hand one to Tovin.
- **Rewards:** 300 character XP, 200 Skinning XP, 3 Cured Leather, and a recipe for
  "Strapped Padded" armor that makes gear at GS 120-199 like other tier 1 crafts.
- **Systems it uses:** gathering's busy lock and yields, tradeskills and their XP (with
  character XP from it), crafting and recipes, enemy AI (keep distance turned into a
  flee). New: the Emberhart kind (a flee state in `EnemyBrain`), a gather node made from
  a body (Skinning), the Skinning tradeskill, NPC dialogue and a quest log.

### The Sundial's Long Shadow (tier 2, Sunfall Vale, exploration)
- **Giver and where:** Elder Wyn Haybright at the Lanternford outpost.
- **Story hook:** Each autumn the vale's people met at the Harvest Sundial and laid the
  first sheaf at its foot, and the year turned. Since the ash came, no one has, and the
  fields stay grey.
- **Goal:** Restore the harvest rite at the Harvest Sundial.
- **Steps:**
  1. Reach the Harvest Sundial (a discovery trigger; it marks the landmark on the full map).
  2. Clear the Husks that work the fields around it (8 Husks, GS 220-240).
  3. Gather 10 Silkreed Fiber along the river and weave a Harvest Sheaf at the Lanternford Forge.
  4. Carry a flame from Lanternford's brazier to the dial. Dying or using Recall puts it out, and you light it again at the brazier.
  5. Lay the sheaf and the flame at the dial's foot, then defend it from a Cinder Seer pack (GS 250) for 60 seconds.
- **Rewards:** 1,200 character XP, 300 Harvesting XP, an Uncommon or Rare "Sunfall Reaper"
  weapon of the player's class at GS 240, and a lit brazier at the dial (a new spawn
  shrine for the zone).
- **Systems it uses:** regions and the full map, gathering, crafting, camps, Recall,
  respawn. New: a discovery trigger at a landmark, a carried item that ends on death or
  Recall, a "defend a spot" event with spawned waves, and quest-placed props (the sheaf,
  the brazier).

### Lights over the Mere (tier 3, Drowsmere, side)
- **Giver and where:** Archivist Oren Quillsong at the Reedhollow outpost.
- **Story hook:** The Gloomwisps over the mere are what is left when a feathercore is torn
  out. Oren believes their light still remembers who it came from, and he wants to read it.
- **Goal:** Gather wisp light from Gloomwisps and find where they gather most.
- **Steps:**
  1. Wade into the shallows north of Reedhollow (the mere is waist deep: no swimming needed).
  2. Defeat 6 Gloomwisps (GS 310-340). They hover about 1 m up and drift away, so close in with a dash or leap and strike low. Each drops a Wisp Mote.
  3. Follow the motes' glow (a trail on the ground while you carry them) to a hidden pool by the Sunken Aerie.
  4. Defeat the Gloomwisp swarm at the pool (5 together, GS 350); their bolts come from every side, so keep moving.
  5. Bring the motes to Oren, who reads one name from them: a firehawk of Ashvale.
- **Rewards:** 2,500 character XP, mastery XP, a Rare "Kindled" Wing Enhancement of the
  player's class at GS 330, and a lore page in the feathercore codex.
- **Systems it uses:** water (wadeable beds), dashes and leaps, Wing abilities and Ember,
  hovering enemy rules from `design/world.md`, loot. New: the Gloomwisp kind (hover
  height over ground or water), a quest drop that only the quest holder rolls, a
  "follow the trail" marker, and a codex for lore pages.

### Where the First Wings Opened (tier 4, Skyreach Crags, exploration)
- **Giver and where:** Wren Galecrest, a wind-reader at the Windward Perch outpost.
- **Story hook:** The first firehawks learned to fly at the Eyrie of First Flight. Their
  carvings say a core feels the wind before the wings do, and Wren wants someone to read
  the carvings before the Sentinels break them.
- **Goal:** Cross the crags to the Eyrie and read the four carvings of first flight.
- **Steps:**
  1. Cross the three rope bridges east of Windward Perch to the high meadows (Ashbound Sentinels, GS 420, hold the far ends).
  2. Find three wind stones hidden in the high meadows. At each, use any Wing ability while standing on it to wake its carving.
  3. Gather 5 Stormiron Ore on the way up (Mining 80 or more) to forge Wren a set of bridge pins.
  4. Reach the Eyrie of First Flight and clear the Forgebound guarding its ledge (GS 460). They are weak at the back, so flank them.
  5. Read the fourth carving at the ledge, then Recall to Wren with what it said.
- **Rewards:** 5,000 character XP, 400 Mining XP, an Epic chance "Eyrie Mantle" chest
  piece at GS 470, and four lore pages on how a core grows with its owner.
- **Systems it uses:** Wing abilities and Ember, gathering at a tier level, crafting,
  Recall, backstab-style rear hits on a kind built for it. New: discovery triggers that
  need an action (a Wing ability inside an area), rope bridges as map props, NPC
  dialogue, the codex.

### The Shrine of Unbound Plumes (tier 5, Feathergrave, side)
- **Giver and where:** Captain Ilsa Embermark, leading a small camp of freed firehawks
  at the edge of Feathergrave.
- **Story hook:** Ashbane holds every rebirth shrine in Feathergrave, so no one can Recall
  there and every fall means a long walk back. One shrine, the Shrine of Unbound Plumes,
  sits at the valley's mouth and could be taken back.
- **Goal:** Take back the shrine so Feathergrave has an outpost and a Recall point.
- **Steps:**
  1. Bring a party: the shrine is held by Ashbound Sentinels and Corethieves (GS 520-550).
  2. Break the 4 core cages around the shrine. Each breaks only when its guards are dead.
  3. Cleanse or dodge the Corethieves' Ember drain while you work; a Paladin or Mage cleanse removes it.
  4. Relight the shrine's brazier and hold it for 2 minutes against waves while it kindles.
  5. Talk to Ilsa, who sets up a Forge and a Recall point at the shrine.
- **Rewards:** 9,000 character XP, mastery XP, a Rare or better item of the player's
  choice from a small list at GS 560, the Unbound Plumes outpost (a `Towns` marker
  and a Forge), and a few freed feathercores for Oren's codex.
- **Systems it uses:** parties and allies, Recall and `Towns` markers, crafting stations,
  statuses and cleanse, Ember, camps. New: world state that changes the map (a held
  shrine becomes an outpost; per server, or per player in a shared world), breakable
  objects, a timed "hold the point" event, and a party quest that counts for every
  member nearby.

## Tradeskill and zone final quests

These are example quests for two jobs: teaching the tradeskills tier by tier, and the
zone final quests that open the next tier's loot. Every name, number and reward here is
a default for Evan to change. Skill names are the ones in `data/tradeskills.cfg`
(Mining, Logging, Harvesting, Smelting, Timbercraft, Spinning, Weaponforging,
Armorcraft), and all crafting happens at a Forge. Tradeskill levels follow Evan's bands
(0-20, 20-45, 45-80, 80-130, 130-200); today's data still unlocks tiers 2 and 3 at 40
and 75. The game has no quest system yet, so each quest names what it would need.

### First Iron (tier 1, Ashvale, tradeskill)
- **Giver and where:** Tovin Coalhand, at the Forge in Ashvale Hold (9, 95).
- **Story hook:** The Hold's racks are half empty, and Tovin has no apprentice since the
  Husks took the last one. He offers to teach you, if you bring your own ore.
- **Goal:** Gather Rustvein Ore, smelt it, and forge your first weapon.
- **Steps:**
  1. Talk to Tovin. He gives you 2 Pine Planks and 1 Thistle Linen to start.
  2. Mine 18 Rustvein Ore from the deposits on the northern hills (Mining).
  3. Smelt 6 Rustvein Ingots at the Forge (Smelting, 3 ore each).
  4. Forge your class's level 1 weapon, for example an Iron Broadsword (Weaponforging).
  5. Show Tovin the result window's piece (equip it or keep it in the bag).
- **Rewards:** 300 character XP; 150 Smelting XP and 300 Weaponforging XP (which also
  give character XP, as every tradeskill gain does). Tovin's Leather Apron, a chest piece
  at GS 120, Rare. The P panel opens on its own the first time.
- **Systems it uses:** gathering, the Forge's recipes and busy lock, crafted gear rolls,
  the loot feed. New: a quest system (a giver to talk to, steps that count gathers and
  crafts, a reward on turn-in) and a way for a quest to put items in the bag.

### Iron Under Ice (tier 2, Coldmarch, tradeskill)
- **Giver and where:** Tovin Coalhand starts it in Ashvale once your Mining reaches 20;
  Captain Sela Rimebright finishes it at Coldmarch Watch.
- **Story hook:** Sela's soldiers fight with blades that shatter in the cold. Tovin
  thinks the dark Gloomsteel under the Coldmarch snow could hold an edge, but no one
  has dared mine it under the Gloamwardens' eyes.
- **Goal:** Learn to mine Gloomsteel and bring Sela her first Gloomsteel Ingots.
- **Steps:**
  1. Carry Tovin's letter north to Sela at Coldmarch Watch (Recall works there too).
  2. Clear the Gloamwarden camp that guards the nearest Gloomsteel Vein.
  3. Mine 12 Gloomsteel Ore from the veins (Mining 20).
  4. Smelt 4 Gloomsteel Ingots at the Watch's Forge (3 ore and 1 Rustvein Ingot each).
  5. Hand the ingots to Sela.
- **Rewards:** 900 character XP; 600 Mining XP and 400 Smelting XP. A Gloomsteel weapon
  of your class at GS 215, Rare (Sela arms her best). Gloomsteel Veins can be mined from
  now on. A Logging copy, "Bark That Won't Burn", unlocks Frostbark the same way.
- **Systems it uses:** gathering, refining, regions, Recall, the Gloamwarden camps. New:
  the quest system, a delivery step (carry an item to another giver), and a gather lock
  that reads a quest flag beside the node's level.

### The Storm-Tempered Edge (tier 4, Skyreach Crags, tradeskill)
- **Giver and where:** Archivist Oren Quillsong at Windward Perch, with the Perch's
  forge-keeper (a new name for Evan, default Hessa Galeforge). Offered at Weaponforging
  or Armorcraft 90, for crafters around 80-100.
- **Story hook:** Oren has found an old Skyreach rite: Stormiron struck while lightning
  hits the Eyrie of First Flight takes a temper no forge can give. It was how the first
  fliers made their wing-guards.
- **Goal:** Forge a storm-tempered tier 4 piece at the Eyrie during a storm.
- **Steps:**
  1. Mine 24 Stormiron Ore on the high ridges (Mining 80), with Ashwing Harriers about.
  2. Smelt 8 Stormiron Ingots at Windward Perch.
  3. Take a Corethief's stolen ember from the camp below the Eyrie (a quest item drop).
  4. Carry everything to the Eyrie and use its storm anvil while the storm is up.
  5. Bring the piece back to Oren, who reads the core-script in its temper.
- **Rewards:** 4,000 character XP; 3,000 XP in the crafting skill you used and 1,000
  Smelting XP. The piece itself rolls at GS 470-490 with at least Rare, a little above
  what your level would craft. Opens the Stormiron recipe line one level early (default:
  80 instead of 85 for the next recipe).
- **Systems it uses:** gathering, refining, crafted gear rolls, enemy loot tables. New:
  the quest system, quest-only drops, a station that only works during a world event
  (a timed storm on the server), and a recipe that can raise a roll's floor.

### The Ash on the Ridge (tier 1, Ashvale, zone final)
- **Giver and where:** Maera Dawnplume, at the town brazier in Ashvale Hold.
- **Story hook:** Something on the north ridge is burning stolen ember, and the brazier
  gutters every night it does. Maera believes it is Old Cinderhide, a Cragmaw that has
  eaten the feathercores of Ashvale's lost.
- **Goal:** Bring down Old Cinderhide and return what it took to the brazier.
- **Steps:**
  1. Talk to Maera. Then show Oren Quillsong an ember shard from any Cragmaw in the
     hollow (-116, -121); he says the ember is not the beast's own.
  2. Climb the north ridge (12, -130) and fight Old Cinderhide. Dodge its cone slams
     (they break guards); at half health Thornlings join the fight.
  3. Take the dimmed feathercores from its body (one per player who helped).
  4. Lay them in the town brazier. Maera relights it.
- **Rewards:** 2,500 character XP. Cinderhide Mantle, a chest piece at GS 195, Epic.
  **Tier 2 loot unlocked**: tier 2 enemies can now drop tier 2 gear for you. Coldmarch
  is where Maera sends you next.
- **Systems it uses:** enemy camps, scaling, personal loot, the kill credit in
  `Enemy.damaged_by`. New: the quest system, a boss (a bigger Cragmaw with a phase at
  half health that calls adds), an interact step at a map object (the brazier), and a
  saved per-character flag "final quest done" (section below).

### The Thaw (tier 2, Coldmarch, zone final)
- **Giver and where:** Captain Sela Rimebright, at Coldmarch Watch.
- **Story hook:** The winter does not end because the Rime Warden holds it in place at
  the Frostfang Stones. While it stands, nothing in Coldmarch can turn toward spring.
- **Goal:** Break the Rime Warden's hold on Coldmarch.
- **Steps:**
  1. Talk to Sela. Then break the three frost wards that feed the Warden: each one is
     a Gloamwarden camp, and the ward falls with its last warden.
  2. Oren Quillsong explains the Warden's shield: it holds while its wardens live.
  3. Fight the Rime Warden at the Frostfang Stones. Kill its wardens first, and dodge
     the frost rings it lays on the ground.
  4. Take its heartcore of frost to the Stones. The first meltwater runs south.
  5. Report to Sela.
- **Rewards:** 6,000 character XP. Rimebright's Coat, a chest piece at GS 290, Epic.
  **Tier 3 loot unlocked**. Default: Sunfall Vale's final quest unlocks tier 3 too, so
  either tier 2 zone opens the next tier (world.md decision 9).
- **Systems it uses:** the Gloamwarden (T5), enemy zones (its rings), camps. New: the
  quest system, a boss with a shield tied to living adds, per-camp kill steps, and the
  same saved flag.

### How a final quest gates tier loot
A proposal for Evan; the default is in bold.
- **The flag.** Each character saves the set of zone final quests it has finished
  (a new save part in `CharacterSave`, added by a new entry in `Persistence.MIGRATIONS`).
- **The rule.** `LootRules.unlocked_tier` stays the one pure place. **Default: it reads
  only that set.** Tier 1 is always open; tier N + 1 opens once any final quest of a
  tier N zone is done. The crafting-level placeholder (T3) is removed then. Option: keep
  either path (quest or crafting level) so crafters aren't held back.
- **Existing characters.** **Default: on the migration, a character that already meets
  the placeholder keeps that tier**, so nobody loses drops they had.
- **What a player sees.** A feed line on completion ("Tier 2 gear can now drop for
  you"). On a capped drop, nothing changes in the drop; the quest log names the final
  quest as what opens the next tier.
- **A party member who hasn't done it.** Loot is personal, so each roll is capped by its
  own owner's flag: they still get XP and a drop capped to their tier. **Default: the
  boss kill counts for every party member with the quest active who is in
  `damaged_by`**, so a group can finish it together.
- **Crafting.** **Default: recipes stay gated by level only.** Evan's rule names both
  ("able to craft that type of gear"), so crafting stays the second way into a tier's
  gear, through materials and levels, not drops.
