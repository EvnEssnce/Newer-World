# Example quests

Example quests for the world in `design/world.md` and the story in `design/story.md`,
drafted 2026-12-14 at Evan's request ("I want to have subagents start designing what some
example quests could look like"). They show the kinds of quests the game could have:
main story beats against Ashbane, side and exploration quests, tradeskill quests, and the
zone final quests that would replace today's crafting-level placeholder for unlocking a
tier's loot (PROGRESS.md §3 T3). **Every name, number and reward is a default for Evan to
change.** The game has no quest system yet; each quest ends with what it would need.

Notes for reading them:
- Acts 1 and 2 end at the zone final quests: Act 1's last quest leads into Ashvale's "The
  Ash on the Ridge" (Old Cinderhide), and Act 2's "What the Winter Hides" fights the Rime
  Warden like Coldmarch's "The Thaw". The game would merge each pair (a zone's final quest
  can be its act's last main story quest). Evan chose Rime Hollow for the Rime Warden
  fight (Dec 14), so both take it there; the frozen core still thaws at the Frostfang Stones.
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

The main story runs in six chains: one per act of `design/story.md`, plus the finale. Evan asked for this on 2026-12-14, after reading the first draft's one quest per act: "the main storyline should have like four to five quests ... split that up into like 4 to 5 subquests so that they do have to interact more with the different characters ... add a little bit more color and expand those core quests." Each chain grows its act's first-draft quest into five, keeps its concept, reveal, boss and reward (on the chain's last quest), and works with the act's characters across the act's zones. A chain's XP adds up to about three times the first-draft quest's. New characters are listed at the end of each chain and in `design/story.md`. Every name, number and reward is a default for Evan to change, and each quest ends with what it reuses and what the game would need.

### Act 1: The last free town (Ashvale)

This chain turns "The First Kindling" into five quests that take a new firehawk from the morning their feathercore wakes to the foot of the north ridge, where Old Cinderhide burns Ashvale's stolen ember. The player learns Ember and Rebirth from Maera Dawnplume, works the Forge and the gates beside Tovin Coalhand and Sergeant Corra Flintwing, and meets Archivist Oren Quillsong, who reads the Husks with them and then follows them north. The reveal comes in pieces: the Husks are empty, not dead, and then, through a cold feather clasp Tovin made himself, that they were Ashvale's own folk. The last quest leads straight into the zone final quest "The Ash on the Ridge" and would merge with it.

#### 1.1 The Waking Core (tier 1, Ashvale)
- **Giver and where:** Maera Dawnplume, keeper of the great brazier on Ashvale Hold's plaza (0, 105), where a new character first appears. This is the first act: the player starts here.
- **Story hook:** The player woke before dawn with a burning ache at the root of their wings: their first feather's core has kindled. Maera has been waiting at the fire. "Every firehawk in this town was kindled at this brazier. Kneel, and let yours learn its warmth."
- **Goal:** Let your feathercore take the brazier's fire, feel your first Ember, and meet the Hold's smith.
- **Steps:**
  1. Talk to Maera at the brazier.
  2. Kneel at the brazier (hold F and stand still for a few seconds). Your Ember bar lights, and Maera points out the white marker on it: "That line is the Ember you must carry to come back."
  3. Strike the training dummy (-13, 95) until your Ember reaches 75. Maera: "Ember is effort, stored. Every blow you give or take feeds it."
  4. Carry a brand from the brazier to Tovin Coalhand's Forge (9, 95). He lights the Forge from the town's fire every morning.
  5. Let Tovin look over your weapons. "Good balance. Swing it at Husks, not at my anvil." He tells you the west patrol never came home, and sends you back to Maera.
- **Rewards:** 150 character XP; 50 mastery XP for the weapon out; Tovin's Patched Leggings (legs, Common, GS 105).
- **Systems it uses:** the town plaza and its brazier, the training dummy and its damage readout, Ember gained from damage, the HUD's Ember bar and Rebirth marker, the recall kneel animation and the busy lock, the Forge. New: an NPC with dialogue, a quest log, an interact step that runs a short busy lock at a map object, an objective that reads the Ember level, and a carried quest item handed to another NPC.

#### 1.2 Ember and Ash (tier 1, Ashvale)
- **Giver and where:** Maera Dawnplume, at the great brazier.
- **Story hook:** Maera's first real lesson happens outside the walls. "Fight, and Ember fills. Rest, and it settles. Fall with enough of it, and it brings you back. Go and feel all three, then come back and I'll tell you the price."
- **Goal:** Learn how Ember rises in a fight and settles at rest, and meet Oren Quillsong, who has come to Ashvale to study feathercores.
- **Steps:**
  1. Leave by the west gate and fight the Thornlings in the west thicket (-105, 51) until your Ember reaches 80 or more. Their bites bleed, so keep moving.
  2. Step away and stay out of combat until your Ember settles back to 50, where a resting core sits.
  3. Take 3 ember-thorns from the Thornlings (a quest drop). Maera's words come back to you: the briars grew wild on spilled ember.
  4. Bring the thorns to Archivist Oren Quillsong, who is sketching the west spawn shrine (-115, 5). "This ember came from no core I can name. Something out there is shedding it." He walks back to the Hold with you.
  5. At the brazier Maera tells you the price: a Rebirth brings you back where you fell, then your core must cool before it can do it again. A shrine only brings you back with nothing.
- **Rewards:** 200 character XP; 75 mastery XP.
- **Systems it uses:** the Thornling camp and Bleed, Ember settling toward resting out of combat (`combat_ticks`), spawn shrines, personal loot. New: a quest drop only the quest holder rolls, an objective for "out of combat until Ember settles", and an NPC who moves to a new spot when a step finishes.

#### 1.3 The Husks at the West Gate (tier 1, Ashvale)
- **Giver and where:** Sergeant Corra Flintwing, who holds the west gate of Ashvale Hold's palisade.
- **Story hook:** Husks come up the west road at dusk and stand at the gate, and a Cinder Seer has been seen walking among them. "They don't attack. They just stand there, like they're waiting to be let in. I'd rather you see it than me tell it."
- **Goal:** Clear the Husk camp on the west road, see what a Husk is with Oren, and find who herds them.
- **Steps:**
  1. Talk to Corra at the west gate. Oren Quillsong asks to come along and waits at the camp's edge.
  2. Clear the west Husk camp (-55, 72): kill 6 Husks. Their slow clubs hit hard, so block or dodge the swing you see coming.
  3. Kneel with Oren beside a fallen Husk (interact). The root of its wings is a burnt, empty scar. Oren: "It isn't dead. It was emptied."
  4. Follow the Husks' trail north-west to the Cinder Seers' stone circle (-75, -48) and kill 2 Cinder Seers. They keep their distance and throw ember orbs, so close in or dodge sideways.
  5. Report to Corra. Oren tells her the Seers were firehawks with whole cores who chose to serve Ashbane. Corra mentions a lantern seen at the east camp (Hesta's side quest, "The Lantern for Bram").
- **Rewards:** 300 character XP; 125 mastery XP; Flintwing's Padded Coat (chest, Uncommon, GS 120).
- **Systems it uses:** Husk and Cinder Seer camps, camp alerts, keep distance, enemy projectiles, blocking and dodging, the full map's camp marks. New: an NPC placed at a quest spot, an interact step on an enemy's body, and kill counters per camp.

#### 1.4 Fall and Rise (tier 1, Ashvale)
- **Giver and where:** Maera Dawnplume, at the great brazier.
- **Story hook:** Maera knows nobody believes in Rebirth until they've done it. "Go out with your Ember high, and when you fall, don't fight the ash. Let the core do what it was made for."
- **Goal:** Fall with enough Ember, rise in your first Rebirth, and finish the fight while your core cools.
- **Steps:**
  1. Talk to Maera. Her one rule: keep your Ember at or above the white marker (50) before you fall.
  2. Return to the west Husk camp (or any Husk or Thornling camp) and fight until you fall with 50 Ember or more.
  3. Rise in your first Rebirth (the game's own automatic Rebirth) where you fell. The flame of your rising throws back the Husks around you.
  4. Finish the fight while your core cools (the HUD reads "Rebirth in ..."). Maera warned you: fall again now and you wake at a shrine.
  5. Take a cold feather clasp from the Husks of that camp (a quest drop, only after your Rebirth). It is the only cold thing you have touched since your core woke.
- **Rewards:** 350 character XP; 150 mastery XP.
- **Systems it uses:** Ember and Rebirth (threshold, cost, cooldown), the Rebirth burst, the HUD's Rebirth line and banner, respawn at shrines, Husk camps, personal loot. New: an objective that listens for a Rebirth event, and a quest drop that only opens after that event.

#### 1.5 The Cold Clasp (tier 1, Ashvale)
- **Giver and where:** Maera Dawnplume, at the great brazier; then Tovin Coalhand at the Forge and Oren Quillsong.
- **Story hook:** The clasp won't warm, not even in the brazier. "Fire won't take to it," Maera says. "Whatever wore this last had no core left to give." Tovin turns it over at the Forge and goes quiet: the mark on it is his own.
- **Goal:** Learn whose clasp it is, and find what is burning the stolen ember of Ashvale's lost.
- **Steps:**
  1. Show the clasp to Maera. She holds it over the fire, and it stays cold.
  2. Take it to Tovin. "I made this for Pell. My apprentice. He marched out with the west patrol." The Husks at the gate are Ashvale's own folk.
  3. Back at the brazier Maera tells you what a Husk is: its core was taken, not lost, so it can never rise again. Oren adds that taken ember has to go somewhere, and that the brazier has guttered every night this month.
  4. Climb with Oren to the north spawn shrine (25, -85) and look up at the north ridge (12, -130) from the lookout (a discovery trigger). A glow on the rocks, and a Cragmaw far larger than any in the hollow: Old Cinderhide. Don't climb yet.
  5. Report to Maera. Tovin keeps the clasp by his Forge "until Pell's core comes home".
- **Rewards:** 500 character XP; 200 mastery XP; Maera's Ember Hood (head, Uncommon, GS 130). Unlocks Ashvale's zone final quest on the road to Old Cinderhide. Reveal: the Husks were people of Ashvale, and their stolen ember feeds something on the ridge.
- **Merge:** this quest ends where the zone final quest "The Ash on the Ridge" begins, and in the real game the two would be one: its fight with Old Cinderhide (cone slams, Thornlings at half health, the dimmed cores laid in the brazier) is the chain's finale, unchanged. After it, Maera sends the player through the North Pass (20, -200) to Coldmarch Watch (-45, -285) and Captain Sela Rimebright, and Oren goes north with them.
- **Systems it uses:** the brazier, the Forge, spawn shrines, the north ridge and region map, quest items in the bag. New: dialogue that changes with a carried item, a discovery trigger at a lookout, and a quest that unlocks the zone final quest.

**New characters:** Sergeant Corra Flintwing, who holds Ashvale Hold's west gate and has watched the Husks come to it every dusk; Pell Wickfeather, Tovin's lost apprentice from the west patrol, met only through the cold feather clasp Tovin made for him.

### Act 2: The thaw (Coldmarch, Sunfall Vale)

The chain takes the player north from Ashvale after Old Cinderhide, with Archivist Oren Quillsong at their side, and keeps them working beside Captain Sela Rimebright and the people of Coldmarch Watch, then the folk of Lanternford in Sunfall Vale. Piece by piece the player learns that a feathercore feels the seasons, that the stolen cores are still alive and calling, and that Coldmarch's endless winter is fed by Sunfall's stopped harvest. It ends at the Rime Warden in Rime Hollow, with the first meltwater running south.

#### 2.1 The Last Signal (tier 2, Coldmarch)
- **Giver and where:** Archivist Oren Quillsong, at the north gate of Ashvale Hold, once the player has finished "The Ash on the Ridge".
- **Story hook:** Old Cinderhide is dead, but its dimmed cores still trouble Oren. "Those cores came from the north, and Coldmarch Watch has gone quiet. Its signal fire used to show over the ridge every night. Walk with me, and we'll see why it doesn't."
- **Goal:** Reach Coldmarch Watch with Oren and keep its signal fire from going out.
- **Steps:**
  1. Meet Oren at the north gate and take the North Road with Oren through the North Pass (20, -200). Oren follows you and stops to read the frost on the pass stones.
  2. Drive off the Thornlings of the pass thicket (50, -295) that ambush you on the road (5 Thornlings, GS 205). Keep them off Oren.
  3. Reach Coldmarch Watch (-45, -285) and report to Captain Sela Rimebright. Coldmarch's banner shows as you cross the pass.
  4. Talk to Hollis Brightbrand, the Watch's signal-keeper, at the dying signal fire. "Pine burns to nothing up here. Frostbark holds a flame, if anyone can still cut it."
  5. Gather 10 Frostbark Logs in the Rimewood forest (needs Logging 20) and feed them to the fire.
  6. Watch the fire flare and sink again, as if something far off were drinking its heat. Your core feels the cold pull for the first time, and Oren writes it down.
- **Rewards:** 900 character XP; 200 mastery XP for the weapon out; 300 Logging XP. Coldmarch Watch's Recall point is marked on the full map. "Bark That Won't Burn" (the Logging tradeskill quest) is offered here if you haven't done it.
- **Systems it uses:** regions and the entering banner, the Coldmarch camps, tier 2 gathering and Logging levels, Recall towns. New: an NPC who follows the player on a route (a light escort), NPC dialogue, a quest log, a "hand items to an object" step at the fire.

#### 2.2 Shards of the Ward (tier 2, Coldmarch)
- **Giver and where:** Captain Sela Rimebright, at the map table in Coldmarch Watch.
- **Story hook:** Sela has watched the winter for years and knows who keeps it. "The Gloamwardens stand at the back of every camp, and where they stand the frost never lifts. Bring me what they carry. Oren says it's the key to this cold."
- **Goal:** Take the ward shards from 4 Gloamwardens and learn what the winter is made of.
- **Steps:**
  1. Talk to Sela, who marks Frostgate (-165, -262) and the Hoarstone circle (-150, -395), where Gloamwardens stand with the Husks and the Cinder Seers.
  2. Kill 4 Gloamwardens (GS 200-240). Each shields its campmates with a warding ring and pulses a frost Slow when you close in, so kill it first.
  3. Take a ward shard from each one (a quest item only you roll).
  4. Bring the shards to Oren at the Watch. Oren holds one to the signal fire, and instead of melting it frosts the fire's edge.
  5. Hear Oren out: "This isn't snow. It's Ember, turned inside out. Someone is burning a feathercore cold, and the shards all lean the same way." Every shard points toward Frostfang Hill.
- **Rewards:** 1,200 character XP; 400 mastery XP. Sela gives you a Watch Ringmail Helm (head, Uncommon, GS 225).
- **Systems it uses:** the Gloamwarden (T5) and its ring and Slow, camps and camp alerts, personal loot, statuses. New: a quest drop only the quest holder rolls, an objective counter, NPC dialogue that changes once the shards are in hand.

#### 2.3 The Pull at Frostfang (tier 2, Coldmarch)
- **Giver and where:** Oren Quillsong, at the foot of Frostfang Hill (5, -335), the hill of the Frostfang Stones you saw from the North Pass.
- **Story hook:** Oren wants to test an old idea from Ashvale's records: that a core can feel another core the way it feels the turn of a season. "Stand in the ring with a shard in your hand and tell me what you feel. If I'm right, you won't like it."
- **Goal:** Feel the stolen core through the Frostfang Stones and follow its pull.
- **Steps:**
  1. Climb Frostfang Hill with Oren and stand inside the three Frostfang Stones holding a ward shard.
  2. Feel the first stolen core call out. A sense ring opens on your minimap: it grows warmer as you face the core and colder as you turn away.
  3. The pull splits in two. A strong, cold one lies north-west toward Rime Hollow; a faint, warm one runs east along the Divide road. Oren sends you east first: "The cold one is a trap. The warm one is a trail."
  4. Follow the warm pull to the Divide ruins (40, -455) and clear the Cinder Seers there (GS 250).
  5. Take a sheaf of grain from the Seers' cart. It is grey with ash, but it glows with sun ember, and it came from the south-east.
  6. Show the sheaf to Sela, who has not seen grain in Coldmarch for years. Sela sends you and Oren east through the Divide Pass (100, -420) to Sunfall Vale.
- **Rewards:** 1,400 character XP; 450 mastery XP. Reveal (first piece): a feathercore feels other cores, and the cores Ashbane took are still alive enough to call.
- **Systems it uses:** the minimap and full map, camps, regions. New: a sense marker on the minimap (warmer or colder with distance and facing), a "stand in an area with an item" trigger at a landmark, quest-placed props (the cart).

#### 2.4 The Stopped Harvest (tier 2, Sunfall Vale)
- **Giver and where:** Tamsin Fordwell, the ferrywarden at Lanternford, standing on the dry bed of the ford.
- **Story hook:** Lanternford's ford is a stony path now, and the fields around it stand half ripe and grey. "It's been late summer for three years. The grain never finishes, and every night the Husks come and cut it anyway. They don't eat it. They carry it north."
- **Goal:** Find out where Sunfall's harvest goes and why it never ripens.
- **Steps:**
  1. Cross the Divide Pass into Sunfall Vale and reach Lanternford (a discovery trigger; the outpost and its Forge show on the full map). Talk to Tamsin at the dry ford.
  2. Walk the fields east of the river with Tamsin at dusk and stop the Husk reapers on the cart track (6 Husks, GS 225-245). Some of them still wear Lanternford's lantern badges.
  3. Take 4 ember sheaves from their carts. Your core warms as you hold them, and the cold pull from Rime Hollow tugs harder.
  4. Meet Oren at the Harvest Sundial. Oren reads the dial's carved calendar: its shadow sits on the last week of summer and hasn't moved since Coldmarch froze. "The vale isn't dying. It's waiting. Its year can't turn while the winter upriver holds."
  5. Talk to Elder Wyn Haybright, who keeps the vale's harvest rite (that rite is the side quest "The Sundial's Long Shadow").
  6. Bring the sheaves back to Tamsin, who sees what they mean: the Husks feed Sunfall's sun ember to the winter, and the river can't run until the winter breaks.
- **Rewards:** 1,600 character XP; 550 mastery XP; 150 Harvesting XP. Fordwell's Wading Leggings (legs, Uncommon, GS 240). Reveal (second piece): a core feels the seasons, and Coldmarch's winter is kept alive by Sunfall's stopped harvest and a stolen core.
- **Systems it uses:** regions, camps, personal loot, Recall towns (Lanternford). New: a discovery trigger for an outpost, an NPC who walks with the player at a set time (dusk), interactable objects (the sundial's calendar, the carts).

#### 2.5 What the Winter Hides (tier 2, Coldmarch)
- **Giver and where:** Captain Sela Rimebright, at Coldmarch Watch, with Oren and Hollis at the signal fire.
- **Story hook:** Now everyone knows what sits in Rime Hollow. "A giant warden, a stolen core, and the south's harvest burning cold in it. You can feel where it is. Go and put it out." This quest would merge with Coldmarch's zone final quest "The Thaw": both end at the Rime Warden, so in the game they become one quest (its ward camps are covered by 2.2, and both fight in Rime Hollow, Evan's choice).
- **Goal:** Break the Rime Warden's hold on the winter and let the meltwater run south.
- **Steps:**
  1. Talk to Sela and Oren at the signal fire. Then take the Rime Road to Rime Hollow (-250, -520), following the cold pull on your sense ring past the Hollow's Cragmaws (GS 295).
  2. Kill the Gloamwardens shielding the Rime Warden. Its shield holds while they live.
  3. Defeat the Rime Warden. Dodge the frost rings it lays on the ground.
  4. Carry its frozen core to the Frostfang Stones. It slows you and can't be dropped. Lay it in the ring and watch it thaw: the core the Warden was burning was taken from a firehawk, and you feel it rest.
  5. Bring a coal from the thawed core to Hollis, who relights the signal fire gold. Meltwater runs down the streams and through the Divide Pass, and word comes that Tamsin's ford is running again.
  6. Report to Sela. Oren tells you the core carried marks no one in the north could make: "These were cut in the old fen-script of Drowsmere. Meet me at Reedhollow. The Sunken Aerie is where this began."
- **Rewards:** 2,400 character XP; 800 mastery XP; Rimebright's Ringmail Cuirass (chest, Rare, GS 270). Unlocks tier 3 loot drops (decision 9 in world.md). Reveal (whole): the cores Ashbane took are still alive somewhere, and the player can feel them. Next: Oren Quillsong at Reedhollow in Drowsmere (Act 3).
- **Systems it uses:** the Gloamwarden (T5), enemy zones (frost rings), camps, the minimap, streams and water. New: boss phases and a shield tied to living adds, a carried item that slows you and can't be dropped, a sense marker, a quest flag that raises the loot cap, and a world change seen by the player (the relit fire, the running ford).

**New characters:** Hollis Brightbrand, Coldmarch Watch's old signal-keeper, who has kept the fire alive through the long winter; Tamsin Fordwell, Lanternford's ferrywarden, who has watched the ford run dry and the Husks carry the harvest north.

### Act 3: The ash skies (Drowsmere, Emberwaste)

The chain follows Archivist Oren Quillsong into the fens of Drowsmere, where Ashbane first tore feathercores out, and then east over the ash plains of Emberwaste, where his finest creation rules the sky. The player works beside Oren, a reed-cutter who knows the mere's paths, a Cinder Seer who once kept Ashbane's tallies and has had enough, and the scout who holds Cinderfall Camp. Piece by piece the player learns that every Wing ability burns the core's own Ember, that a core can be made stronger, and the difference between Ashbane's way of doing it and their own.

#### 3.1 The Reed Road (tier 3, Drowsmere)
- **Giver and where:** Captain Sela Rimebright, at Coldmarch Watch; it ends with Oren Quillsong and Nessa Reedwhistle at Reedhollow.
- **Story hook:** With the Rime Warden gone, the snow that choked the north pass has melted, and a letter from Oren has come down it at last. "He says there's a tower in the fens where all of this began," Sela says. "The pass is open. Go before something else closes it."
- **Goal:** Cross into Drowsmere, find Reedhollow, and mark a safe way across the mere to the Sunken Aerie.
- **Steps:**
  1. Carry Oren's letter north through the thawed pass and follow the reed road down into the fens (a discovery trigger at Reedhollow's gate).
  2. Give the letter to Oren. He introduces Nessa Reedwhistle, who cuts the reeds and knows which paths the mere has drowned this week.
  3. Clear the Husks (GS 305-315) wading through the drowned grove on the causeway; Nessa says some of them were Reedhollow's own.
  4. Plant Nessa's 4 marker poles where the causeway still holds, each one in a spot she points out on the map.
  5. From the last pole, look out over the mere at the Sunken Aerie, then report back. Oren: "That tower is where he first opened a firehawk and took the core out. Everything since began there."
- **Rewards:** 2,400 character XP; 600 mastery XP; Reedwalker Leggings (legs, Uncommon, GS 315). Unlocks Reedhollow's Recall point (moved here from the chain's end, since the whole Drowsmere half of the chain works from Reedhollow).
- **Systems it uses:** regions and their banner, water (wadeable beds), the Husk at a tier 3 gear score, Recall towns. New: a delivery step to another giver, a discovery trigger, quest-placed props (the poles) set with an interact, and a Recall point unlocked by a quest.

#### 3.2 What the Wisps Remember (tier 3, Drowsmere)
- **Giver and where:** Oren Quillsong, at Reedhollow.
- **Story hook:** The pale lights that drift around the Aerie's flooded courtyard are Gloomwisps: what is left when a core is torn out. Oren has blown glass jars to hold their light. "Not to read them," he says. "Only to see which way they lean."
- **Goal:** Catch wisp-lights in the Aerie's courtyard and find what is hunting them there.
- **Steps:**
  1. Take Oren's 6 listening jars and wade out along Nessa's poles to the Aerie's outer courtyard.
  2. Defeat 6 Gloomwisps (GS 320-335) among the broken columns and catch each one's wisp-light in a jar. They hover low and drift away, so close in and strike low.
  3. Break up the Cinder Seer camp (GS 340) that has been gathering wisp-lights for Ashbane. When the others fall, the last Seer drops his orb and kneels: Vesk Duskember.
  4. Vesk walks back to Reedhollow ahead of you, under Nessa's eye. "I kept the tallies in that tower," he says. "I can tell you what they mean, if you let me live long enough."
  5. Set the jars on Oren's table. Every light leans the same way, toward the tower's heart. Oren: "They are cold. They want the fire they were torn from."
- **Rewards:** 3,000 character XP; 800 mastery XP. Opens Vesk as a speaker in Reedhollow.
- **Systems it uses:** the hovering Gloomwisp, the Cinder Seer camp and camp alerts, quest items in the bag. New: a quest drop only the holder gets (the wisp-light into a jar), an enemy that surrenders at low health and becomes an NPC, and an NPC who moves to a new place when a step ends. (The side quest "Lights over the Mere" uses the shallows north of Reedhollow and a name read from the light; this chain stays in the courtyard and never reads a name.)

#### 3.3 Fire Under the Water (tier 3, Drowsmere)
- **Giver and where:** Vesk Duskember, held at Nessa's reed store in Reedhollow, with Oren listening.
- **Story hook:** Vesk tells how the Aerie was drowned on purpose: Ashbane broke the dikes so the mere would cover his work, and the three braziers on its lower floor went under with it. "They won't take a torch. They only ever burned what a core gave them."
- **Goal:** Relight the Aerie's three drowned braziers with your own Ember and open the way up.
- **Steps:**
  1. Talk to Vesk, then to Nessa, who knows the one doorway the water has left open.
  2. Wade into the Aerie's drowned hall. Its braziers stand waist deep, cold and black.
  3. At each of the 3 braziers, use any Wing ability beside it. Watch your Ember bar: the brazier catches from what you just spent.
  4. Hold each lit brazier for 20 seconds while Gloomwisps (GS 345) rush the flame from the water.
  5. With all three lit, the drained stair to the upper floors shows. Tell Oren what you saw. Oren: "Your wings didn't light that fire. Your core did. Every time you use them, they burn its Ember."
- **Rewards:** 3,600 character XP; 900 mastery XP; Aerie Keeper's Cowl (head, Uncommon, GS 340). Reveal (first half): Wing abilities burn the core's own Ember.
- **Systems it uses:** Wing abilities and their Ember costs, the Ember bar, water, the hovering Gloomwisp. New: interactable braziers, an objective that counts a Wing ability cast in a marked area, a short "hold the spot" step, and a map change (the stair opening) for the quest holder.

#### 3.4 The Flooded Ledger (tier 3, Drowsmere to Emberwaste)
- **Giver and where:** Oren Quillsong, at Reedhollow; it ends with Scout-Captain Brenna Harrowflight at Cinderfall Camp in Emberwaste.
- **Story hook:** At the top of the stair is the room where Ashbane kept his ledger. Vesk knows its cipher. "He wrote everything down," Vesk says. "He was proud of it."
- **Goal:** Take Ashbane's flooded ledger, learn what it says about cores, and follow its last page east.
- **Steps:**
  1. Climb to the Aerie's top room and defeat the Cinder Seers (GS 355-360) who still keep it.
  2. Take the flooded ledger from its stand (a bound quest item) and bring it to Reedhollow.
  3. Watch Vesk read the cipher to Oren by the brazier. Reveal: Ashbane poured other firehawks' Ember into a core until it held more than any core should; "a core can be made stronger," the ledger says, and he did it with theft.
  4. The last pages tell of hawks stitched from stolen plumage, sent east to the Cinder Spire, led by "the Mother of the flock". Carry Oren's copy east along the old ash road to Cinderfall Camp.
  5. Hand it to Brenna, then hold the camp's lookout with her against a low swoop of 5 Ashwing Harriers (GS 365). She reads the stitch marks on their wings: "Same hand as your ledger. Welcome to the waste."
- **Rewards:** 4,200 character XP; 1,000 mastery XP. Reveal (second half): a core can be made stronger, and Ashbane's way was to feed it what he stole.
- **Systems it uses:** Cinder Seer camps, quest items in the bag, the hovering Ashwing Harrier, regions (the Emberwaste banner). New: an NPC scene (two speakers at one place), a delivery between zones, and a "defend a spot" step with one wave.

#### 3.5 The Ashwing Matriarch (tier 3, Emberwaste)
- **Giver and where:** Scout-Captain Brenna Harrowflight, at Cinderfall Camp, with Oren come east to join her.
- **Story hook:** The Ashwing Matriarch nests on the Cinder Spire, and the strengthened cores from the Aerie beat inside her. She never comes low enough to fight unless something draws her down. "Fire calls her," Brenna says. "So we give her fire she can't ignore."
- **Goal:** Bring the Matriarch down from the Cinder Spire, free the cores she carries, and grow your own core stronger the honest way.
- **Steps:**
  1. Mine 6 Cinderglass Ore from the red rock around the camp (Mining 45) and smelt 2 Cinderglass Ingots at Cinderfall Camp's Forge for Brenna's signal mirrors.
  2. Set 3 mirrors on the ledges below the Cinder Spire and light each with a Wing ability, so they flash the sky with your Ember.
  3. Fight the Ashwing Matriarch (GS 390). She swoops across the ledge and calls Harriers; when she lands to rest, hit her hardest.
  4. Take the stolen cores from her plumage (one set per player who helped) and give them to Oren to keep. "These go home one day," he says. "Not into anyone's wings."
  5. Bring her pinion feathers and a Cinderglass Ingot to Cinderfall's Forge, where Brenna and Oren help you temper them into a Wing Enhancement fed only by your own Ember.
  6. Climb the Spire's foot with Oren and look north at the leaves hanging still over Stillwood. He goes ahead to Hushwater; Brenna points out the peaks of Skyreach Crags to the north-west.
- **Rewards:** 4,800 character XP; 1,200 mastery XP; 400 Mining XP and 200 Smelting XP; Kindled Pinions (a tier 3 Wing Enhancement for your class, Rare, GS 345). Reveal (whole): a core can be made stronger by your own fire, without taking anyone else's. Next: Oren waits at Hushwater in Stillwood (Act 4).
- **Systems it uses:** tier 3 gathering at Mining 45, refining at a Forge, Wing abilities and Ember, the hovering Ashwing Harrier, personal loot and `Enemy.damaged_by` for the cores, Wing Enhancements. New: quest-placed props lit by a Wing ability, a boss with phases (swoops, summoned Harriers, a landed phase that takes more damage), a larger hovering capsule, and a story craft that makes a fixed reward item.

**New characters:** Nessa Reedwhistle, Reedhollow's reed-cutter, who knows which paths across the mere still hold; Vesk Duskember, a Cinder Seer who kept Ashbane's tallies in the Sunken Aerie and surrenders to the player; Scout-Captain Brenna Harrowflight, who holds Cinderfall Camp against the Ashwing Harriers.

### Act 4: The stopped seasons (Skyreach Crags, Stillwood, Saltglass Shore)

The chain follows a stolen feathercore across the whole tier 4 row: from the Roost of First Feathers in Skyreach, where a cold feather shows that its owner's core was torn away, to the Corethieves on Saltglass Shore who carry torn cores west, and on into Stillwood, where the Stillkeeper holds the season still. The player works beside Oren Quillsong the whole way, with Wren Galecrest at Windward Perch, the lighthouse keeper Nell Glasswing at Brinewatch, and Liane Leafhollow at Hushwater, whose brother became one of the Stillkeeper's Sentinels. The reveal comes in pieces: a core grows with its owner, one torn away fades, and borrowed rebirth works only once.

#### 4.1 The Roost of First Feathers (tier 4, Skyreach Crags)
- **Giver and where:** Wren Galecrest, the wind-reader at Windward Perch, with Oren Quillsong, who went ahead of the player. Players come north from Reedhollow in Drowsmere through the pass into Skyreach; those who finished at Cinderfall Camp in Emberwaste get Oren's letter there, naming the Perch.
- **Story hook:** Skyreach's firehawks kept each fledgling's first feather in the Roost of First Feathers, a cliff hall on the Eyrie of First Flight's lower terraces. Ashwing Harriers, stitched from stolen plumage, have been raiding it. Wren: "A core is grown from the first feather. Lose the feather and the Perch forgets you ever flew." (The Eyrie's ledge and its carvings are Wren's own exploration quest, "Where the First Wings Opened".)
- **Goal:** Take the first feathers back from the Harriers and learn what they remember.
- **Steps:**
  1. Talk to Oren and Wren at the Perch's wind-mast. From there the Pyre Throne's fire shows on the northern horizon, and Oren explains why he followed the stolen cores this far.
  2. Climb the Long Stair below the Eyrie to the Roost of First Feathers (a discovery trigger).
  3. Kill 8 Ashwing Harriers (GS 415-430) nesting in the Roost. Their swoops bring them low enough to hit.
  4. Take 5 first-feather bundles from their nests (quest drops, one per nest).
  5. Lay the bundles in the Roost's hearth. Four feel warm to your core's senses; the fifth stays cold. Its tag names Corvin Leafhollow of Hushwater.
  6. Bring the cold feather back to Oren and Wren at the Perch.
- **Rewards:** 4,000 character XP; 1,000 mastery XP; Fledgling's Plume Hood (head, Rare, GS 420). Reveal (first piece): a core grows with its owner from the first feather on, and a living owner's feather stays warm. Oren sends you east to Brinewatch, where the lighthouse keeper has written about thieves carrying lights.
- **Systems it uses:** the Ashwing Harrier (hovering, swoops), personal loot (quest drops), Recall towns, the feathercore senses. New: NPC dialogue, a quest log, a discovery trigger, quest items, and a "use items at a place" step at the hearth.

#### 4.2 The Lamp on the Glass (tier 4, Saltglass Shore)
- **Giver and where:** Nell Glasswing, keeper of the Glass Lighthouse, on the harbour wall at Brinewatch.
- **Story hook:** Ashbane's fire fused the dunes to glass, and the Corethieves come up out of them at night. They drained the lighthouse lamp, which burned on its keepers' Ember, and now they drain anyone who walks the shore. Nell: "They don't want us dead. They want us empty. A firehawk with no Ember is just a bird that won't get up."
- **Goal:** Relight the Glass Lighthouse and see where the Corethieves take what they steal.
- **Steps:**
  1. Talk to Nell at the harbour wall. She shows you the lamp room's cold glass from below.
  2. Walk the glass dunes south of the lighthouse and kill 6 Corethieves (GS 430-450). Their drain pulls Ember from you: cleanse it (a Paladin or Mage can) or break away before your bar runs empty.
  3. Gather 8 Saltreed Fiber in the tide marsh (Harvesting 80) and spin a new lamp wick at Brinewatch's Forge (Spinning).
  4. Climb the Glass Lighthouse and clear the Corethief nest in the lamp room (4 together).
  5. Fit the wick and spend 50 Ember into the lamp. Its beam sweeps the shore, and in it a line of Corethieves carries dim cores west along the Saltroad into Stillwood.
  6. Take the dim core the nest left behind to Nell. It is cooling in your hand: "It's going out, isn't it? Like a coal with nothing under it."
- **Rewards:** 5,500 character XP; 1,200 mastery XP; 200 Harvesting XP and 300 Spinning XP; Glasswing Greaves (legs, Rare, GS 440). Reveal (second piece): a core torn from its owner fades. Nell sends you west on the Saltroad to Oren at Hushwater.
- **Systems it uses:** the Corethief and cleanses, Ember, tier 4 gathering and Spinning at a Forge, camps. New: an interact step that spends Ember, a scripted view from the lamp (the beam shows the thieves' line), and the quest system.

#### 4.3 Where the Leaves Hang (tier 4, Stillwood)
- **Giver and where:** Oren Quillsong at Hushwater's brazier, with Liane Leafhollow, Hushwater's warden.
- **Story hook:** In Stillwood the leaves hang in the air and never fall; walking through them is like walking through a held breath. A year ago Liane's brother Corvin went to the Stopped Clock-Tree to face the Stillkeeper and never came back. The cold feather from the Roost was his. Liane: "Every leaf in this wood is waiting for leave to fall. So am I."
- **Goal:** Reach the Stopped Clock-Tree and break the Sentinels that guard it.
- **Steps:**
  1. Talk to Oren and Liane at Hushwater's brazier and give Liane Corvin's feather.
  2. Walk the Hushroad north with Liane through the hanging leaves to the Leafwall overlook, where she points out the Clock-Tree's frozen face.
  3. Reach the Stopped Clock-Tree (a discovery trigger; it marks the landmark on the full map).
  4. Kill the 4 Ashbound Sentinels (GS 450-465) that hold its roots. They block and parry from the front, so flank them, or let a friend hold their eye.
  5. The last Sentinel wears Hushwater's crest. When it falls, Liane knows the armour: it was Corvin, bound to Ashbane by his own taken core.
- **Rewards:** 7,000 character XP; 1,500 mastery XP. Opens the next quest at once, at the tree.
- **Systems it uses:** the Ashbound Sentinel's block and parry, backstab-style flanking, camps, the full map. New: an NPC who walks with the player to a spot, a discovery trigger, and a named enemy placed on a camp marker.

#### 4.4 A Light Going Dark (tier 4, Stillwood)
- **Giver and where:** Liane Leafhollow, kneeling at the Stopped Clock-Tree.
- **Story hook:** Corvin's own core rolls out of his armour, already dimming. Hushwater's brazier might hold it, but Liane can't outrun what will come for it. "You're faster than me. Don't stop for anything, and don't let it go out."
- **Goal:** Carry Corvin's fading core to Hushwater's brazier before it goes dark.
- **Steps:**
  1. Take Corvin's core. While you carry it you can't Recall, and it goes dark if you fall.
  2. Run it down the Hushroad to Hushwater's brazier within 2 minutes.
  3. At the Fallen Arch, 3 Corethieves drawn by the core waylay you. Each drain on you also costs the core a few seconds, so cleanse it or kill them fast.
  4. Lay the core in the brazier. If it went dark, Liane coaxes a last spark from it at the tree and you can try again.
  5. Watch the core with Oren and Liane. It steadies in the fire but stays small, and will never be more.
- **Rewards:** 8,500 character XP; 1,800 mastery XP; Corvin's Wingguard, a Wing Enhancement of your class (Rare, GS 455), from Liane. Reveal (third piece): a core grows with its owner and can't grow in anyone else, so one torn away fades. Oren adds that the Stillkeeper carries a core that was never his: "He has borrowed a rebirth he can't repay. It will lift him once, and no more."
- **Systems it uses:** the Corethief and cleanses, Ember, Hushwater's brazier as a place. New: a timed carry objective (a carried item that blocks Recall and ends on death), a timer that other events can shorten, and a retry step.

#### 4.5 The Season That Would Not Turn (tier 4, Stillwood)
- **Giver and where:** Oren Quillsong, at Hushwater's brazier.
- **Story hook:** With his Sentinels down, the Stillkeeper, Ashbane's lieutenant, walks the root hollow under the Clock-Tree himself. While he stands, the season stays held. Liane stays at the brazier with Corvin's core: "Bring the leaves down. He'd want to see them fall."
- **Goal:** Bring down the Stillkeeper twice and let Stillwood's season turn.
- **Steps:**
  1. Talk to Oren. Bring a party if you can (3 suggested).
  2. Enter the root hollow under the Stopped Clock-Tree. A wall of hanging leaves closes behind you (the arena gate).
  3. Defeat the Stillkeeper. He freezes parts of the arena in place: patches that root and slow, so keep moving and dodge out of them.
  4. He falls, then rises with the stolen core. Defeat him again; the frozen patches now spread faster.
  5. Take the stolen core from his body: dark and spent. The Clock-Tree's hands move, and the leaves fall for the first time in years.
  6. Report to Oren and Liane at Hushwater.
- **Rewards:** 11,000 character XP; 2,000 mastery XP; the Stillkeeper's Halted Edge (a weapon of your class, Epic, GS 465). **Tier 5 loot unlocked.** Reveal (last piece): borrowed rebirth works only once. Oren hands you a letter from Maera Dawnplume, who has come north to Last Light in the Hollowsun Barrens to relight the sun rite; you take the road north-west past the Skyreach foothills to meet her there.
- **Systems it uses:** parties and allies, the Ashbound Sentinel, Root and Slow statuses, enemy zones, the enemy's own Rebirth. New: a boss that rises once (enemy Rebirth), boss phases, an arena gate, and a saved per-character flag that raises the loot cap.

**New characters:** Nell Glasswing, keeper of the Glass Lighthouse at Brinewatch, who lost the lamp's Ember to the Corethieves; Liane Leafhollow, Hushwater's warden, who waits for Stillwood's leaves to fall; Corvin Leafhollow, Liane's brother, a knight of Hushwater bound to Ashbane as an Ashbound Sentinel by his own taken core.

### Act 5: The Pyre Throne (Hollowsun Barrens, Feathergrave, Moltenreach, Eclipse Steppe)

The last act before the finale crosses the whole northern row of Infernus with the Pyre Throne's fire always on the horizon. With Maera Dawnplume the player relights the old sun rite at the Hollow Sun; with Speaker Ione Duskmantle they rally the free tribes of the Eclipse Steppe; with Oren Quillsong and a runaway forge-hand, Brix Slagwing, they break the Corewright's engine at the Great Bellows; and with all of them they free the caged cores at the Grave of Plumes and hold it. The reveal comes in pieces along the way: a core draws its strength from the cycle, Ashbane rises far more often than any core can, his engine pipes stolen Ember to his throne, and a freed core will only rise in the sun's light. So his endless rebirth is borrowed, and it can be taken back.

#### 5.1 The Dimmed Sun (tier 5, Hollowsun Barrens)
- **Giver and where:** Maera Dawnplume, at the brazier of Last Light, with Odile Morrowcrest, the outpost's old sun-singer.
- **Story hook:** After the Stillkeeper falls, Oren hands the player a letter at Hushwater: Maera has come north. The player climbs from Stillwood through Windward Perch and over the high pass into the Barrens, where the sun hangs dim and small over cracked ground. "Odile is the last of us who ever greeted the sun at the Hollow Sun," Maera says. "If the cycle can be woken anywhere, it is there."
- **Goal:** Relight the sun rite at the Hollow Sun.
- **Steps:**
  1. Reach Last Light and talk to Maera, then to Odile, who sings you the first verse of the greeting and tells you the ring's four sun-lenses were smashed the year Ashbane came.
  2. Mine 8 Dawnshard Ore in the cracked plain north of Last Light (Mining 130) and smelt 4 Dawnshard Ingots at Last Light's Forge. Odile grinds them into sun-lenses.
  3. Walk with Maera and Odile to the Hollow Sun and drive off the Cinder Seers who keep a vigil of ash inside the ring (GS 510-525).
  4. Set a lens in each of the ring's 4 standing stones. Ashwing Harriers swoop low to knock them loose; strike them on the swoop, then set the lens again.
  5. Stand in the ring while Odile sings the greeting. The sun brightens for a moment, your Ember bar warms, and Maera lights a Sunfire Lantern (a bound quest item) from the ring.
- **Rewards:** 9,000 character XP; 1,200 mastery XP; 500 Mining XP and 300 Smelting XP; Sunsinger's Circlet (head, Rare, GS 520). Reveal, first piece: a core is renewed by the cycle itself. Odile remembers that Ashbane never came to the solstice, "and he never needed to cool".
- **Systems it uses:** tier 5 gathering and refining, Cinder Seer camps, the Ember bar, Forge stations. New: NPC dialogue and a quest log, NPCs that walk with the player, interactable sockets on map props, a scripted brightening of the sky, the Ashwing Harrier kind (hovering), and a bound quest item that lasts across quests.

#### 5.2 Riders of the Half Sun (tier 5, Eclipse Steppe)
- **Giver and where:** Speaker Ione Duskmantle, at the tribal moot of Duskfold.
- **Story hook:** Maera sends the player east with the Sunfire Lantern: no army of Ashvale could storm the Throne alone, but the free tribes of the Eclipse Steppe still ride. The player Recalls to Brinewatch and takes the north road up from Saltglass Shore onto grass under a sun half covered by ash. Ione listens, then shakes her head. "Three clans, three grudges. Show each of them you fight for the Steppe, and then show them the Dial."
- **Goal:** Win over the three clans of Duskfold and bring them to the Shadowed Dial.
- **Steps:**
  1. Talk to Ione at the Duskfold moot. She names the three clan camps on your map.
  2. The herders' clan: drive off the Thornling packs that run down their Emberhart herds in the long grass (10 Thornlings, GS 525-535).
  3. The smiths' clan: gather 10 Plumegrass Fiber (Harvesting 130) and spin it into 3 war pennants at Duskfold's Forge (Spinning). Each clan flies one.
  4. The scouts' clan: break the Ashbound Sentinel picket that blocks their road to the Dial (5 Sentinels, GS 540). They block from the front, so flank them.
  5. Ride to the Shadowed Dial with Ione and the clan elders. Hold the Sunfire Lantern up beside the Dial's gnomon, and its shadow moves for the first time in years.
- **Rewards:** 10,500 character XP; 1,500 mastery XP; 400 Harvesting XP and 300 Spinning XP; Duskmantle Riding Greaves (legs, Rare, GS 540). The tribes join the fight: their riders camp beside Oren in Moltenreach and later hold the Grave. Reveal, second piece: Ione's scouts have watched the Throne, and Ashbane rose three times in a single day, "faster than any core can cool. The Dial says that is not his own fire."
- **Systems it uses:** Thornling and Ashbound Sentinel camps, tier 5 gathering and Spinning, Recall towns, the full map. New: NPC dialogue with branching clan steps, quest map pins, a "use item at a landmark" trigger, and allied NPCs who appear at later quest sites.

#### 5.3 The Great Bellows (tier 5, Moltenreach)
- **Giver and where:** Oren Quillsong, at the riders' raid camp on Moltenreach's iron causeways, with Brix Slagwing.
- **Story hook:** Oren has followed the iron causeways west from the Steppe to the lava forges where Ashbane's creations are made. Brix, a firehawk who worked the forges in chains until the Duskfold riders cut him free, knows the engine at the Great Bellows. "It breathes in Ember from caged cores and breathes it out down a pipe as long as the valley," he says. "I never learned where the pipe ends."
- **Goal:** Break the Corewright's engine and bring down the Corewright.
- **Steps:**
  1. Reach the raid camp with the Duskfold riders and talk to Oren and Brix.
  2. Clear the causeway to the Bellows: destroy 6 Forgebound (GS 555-570). They are armoured in front and weak at the back.
  3. Follow Brix along the pipe to its first valve and read the stamp on it with Oren: it is marked for the Pyre Throne.
  4. Fight the Corewright at the Great Bellows. Kill his Forgebound adds, break line of sight with the Bellows' pillars when his Ember-draining beam starts, and break open the 3 caged cores in the engine as they glow to stop the beam coming back stronger.
  5. Take the Corewright's cage-key and his core ledger from the cooling engine, and bring both to Oren.
- **Rewards:** 12,500 character XP; 2,000 mastery XP; Bellows-forged weapon of your class (Epic, GS 570). Reveal, third piece: the engine sent the caged cores' Ember to the Throne, and the ledger lists the rest of them as held at the Grave of Plumes. Moltenreach stays a raid camp (no outpost).
- **Systems it uses:** parties and allies, enemy camps, statuses and Ember, cleanses, personal loot. New: the Forgebound kind (armoured front), the Corewright boss (phases, adds, an Ember-draining beam blocked by cover, breakable cores mid-fight), arena gates, and a quest item dropped for every party member.

#### 5.4 Cages of the Grave (tier 5, Feathergrave)
- **Giver and where:** Maera Dawnplume, at Last Light in the Hollowsun Barrens.
- **Story hook:** The player Recalls to Last Light with the cage-key and the ledger. Maera reads the ledger's list of names twice. "Every one of these is somebody's rebirth. We are going to open those cages ourselves." Captain Ilsa Embermark's camp at the mouth of Feathergrave is the way in (her shrine is a side quest); the Grave of Plumes lies far deeper, up the ash-white valleys.
- **Goal:** Reach the Grave of Plumes and open the cages that hold the stolen feathercores.
- **Steps:**
  1. Talk to Maera and give her the ledger. She comes with you, carrying the Sunfire Lantern.
  2. Climb the ash-white valleys past Ilsa's camp to the Grave of Plumes, through the Husks that wander between the old rebirth shrines (GS 560-575).
  3. Kill the Corethieves feeding at each cage (GS 570-580). Cleanse the Ember drain they put on you: opening a cage takes your own Ember.
  4. Open 5 cages with the Corewright's cage-key. Each takes a few seconds of standing still and pours 20 of your Ember into the lock, and any hit stops it.
  5. Carry the freed cores to the Grave's cold shrine bowl. They lie dark and do not stir, and Maera understands why: "Free is not the same as alive. They have to rise with the cycle."
- **Rewards:** 13,000 character XP; 1,800 mastery XP; Gravewalker's Hood (head, Epic, GS 575). Reveal, fourth piece: a freed core will not rekindle on its own, away from the sun.
- **Systems it uses:** Recall towns, Husk and Corethief camps, cleanses and the Ember bar, the busy lock from gathering (cancelled by damage) for opening cages. New: the Corethief kind (Ember drain), locked map objects opened with a quest item, an Ember cost paid to an object, and an NPC who follows the player into a zone.

#### 5.5 The Grave of Plumes (tier 5, Feathergrave)
- **Giver and where:** Maera Dawnplume, at the shrine bowl of the Grave of Plumes, with Oren, Ione and her riders, and Tovin Coalhand, who has come north with his tools.
- **Story hook:** Maera sets the Sunfire Lantern in the shrine bowl among the dark cores, and the Grave's old brazier answers with a thin flame. From the Throne's plateau, horns sound. "He feels it already," Oren says. "Every core that wakes here is one he can't borrow."
- **Goal:** Hold the Grave while the freed cores rekindle, and take the shrine back for good.
- **Steps:**
  1. Talk to Maera at the shrine bowl, and help Tovin and Ione's riders raise barricades at the Grave's two approaches (a short Timbercraft or Smelting craft at a field anvil).
  2. Defend the shrine for 3 minutes while the cores rekindle in the sun's light, against waves of Husks and Corethieves from the Pyre Throne, with Ashbound Sentinels in the last wave. A Corethief that reaches the bowl drinks the flame and adds 20 seconds.
  3. Watch the freed firehawks rise from their ashes beside the shrine. Oren reads their names from the ledger as they stand.
  4. Hear the truth from Maera and Oren together: the risen cores' Ember no longer flows to the Throne.
  5. Light the Grave's great brazier to claim it. Tovin sets up a Forge, and a Recall point opens.
- **Rewards:** 15,000 character XP; 2,500 mastery XP; Dawnplume's Mantle (chest, Epic, GS 560). Unlocks the Grave of Plumes as an outpost with a Forge and a Recall point. Reveal: a core only rises with the cycle, so Ashbane's endless rebirth is borrowed from everyone he took from, and every vessel of stolen cores around his throne is a rebirth he can lose. Next: Maera and Oren give the finale, "The Last Rebirth", here at the retaken Grave.
- **Systems it uses:** parties and allies, Corethief, Husk and Ashbound Sentinel camps, cleanses, crafting at a station, Forge stations and Recall towns. New: a defend-a-spot objective with timed waves and a penalty that adds time, scripted NPC rebirths, a field station placed by a quest, and an outpost that a quest turns on for everyone.

**New characters:** Odile Morrowcrest, the old sun-singer of Last Light, the last firehawk who remembers greeting the sun at the Hollow Sun; Ione Duskmantle, Speaker of the Duskfold tribes on the Eclipse Steppe; Brix Slagwing, a firehawk forge-hand who escaped Moltenreach and knows the Corewright's engine.

### Finale: The Last Rebirth (the Pyre Throne)

The finale turns "The Last Rebirth" into five quests, from the retaken Grave of Plumes, up the Pyre Throne's causeway, through Ashbane's four rebirths and his last fall, to the Hollow Sun, where the freed cores go home to the cycle. The player gathers everyone who stood with them across the acts (Maera Dawnplume, Oren Quillsong, Captain Sela Rimebright, Tovin Coalhand, Elder Wyn Haybright and Speaker Ione Duskmantle of the Duskfold tribes) and fights beside Ansel Halewing, a knight freed from Ashbane's hold. Quests F.2 to F.4 are party quests (up to 5 players suggested).

#### F.1 The Council at the Grave (tier 5, Feathergrave)
- **Giver and where:** Maera Dawnplume and Oren Quillsong, at the brazier of the retaken Grave of Plumes.
- **Story hook:** The player arrives straight from the end of Act 5: the Grave's brazier has just been lit, the Corewright's engine in Moltenreach lies broken, and the free tribes of the Eclipse Steppe have answered the call. Oren has sat all night with the freed cores. "They remember where the rest went. Four great vessels round his throne. Every time he falls, he drinks from them." Maera sends word to everyone who ever stood with the player, and they come north.
- **Goal:** Gather the allies, get the means to break a vessel, and form the party that will climb to the Throne.
- **Steps:**
  1. Talk to Maera and Oren at the Grave's brazier. Hold a freed core and feel the four vessels pulling from the east (a sense ring on the minimap pointing at the Pyre Throne).
  2. Meet Captain Sela Rimebright at the Grave's gate, come north with a company of Coldmarch Watch's soldiers, and clear the Corethieves shadowing her march (6, GS 520-540). Cleanse their Ember drain as you go.
  3. Bring Tovin Coalhand, who has hauled his anvil north to the Grave's Forge, 6 Dawnshard Ingots (Mining and Smelting 130, or traded from another player). He forges Dawnshard Wedges, the one thing that cracks a vessel. "Iron won't do it. It needs sunlight in it, and that's what Dawnshard is."
  4. Walk down to the ash flats below the Grave, where Speaker Ione Duskmantle of the Duskfold tribes has camped with the riders the player rallied, and carry them a flame from the Grave's brazier for their fire. The tribes will ride at the next dawn.
  5. Return to the brazier for the council. Maera, Oren, Sela, Tovin and Ione speak in turn, and Ansel Halewing, a knight of the Ashbound Sentinels who woke when his core came out of the Grave's cages, offers to lead the way up the causeway. Form a party (up to 5 suggested) before you leave.
- **Rewards:** 12,000 character XP; 1,500 mastery XP; 500 Smelting XP if you smelted the ingots yourself; Ione's gift, the Dusk-Rider Hood (head, Rare, GS 530). Reveal: a freed core remembers where it was kept, and Ashbane's endless rebirth is drawn from four vessels of stolen cores.
- **Systems it uses:** the Corethief and cleanses, the Grave's Forge and Recall point (from Act 5's last quest), refining, trade, parties. New: NPC dialogue with several speakers in one scene, the sense marker on the minimap (from Act 2), the tier 5 materials (Dawnshard), a quest item an NPC crafts from what you bring, an interact at a camp fire, and a step that checks the player is in a party.

#### F.2 The Iron Causeway (tier 5, the Pyre Throne)
- **Giver and where:** Captain Sela Rimebright, at her war camp where the causeway leaves Feathergrave, with Ansel Halewing beside her.
- **Story hook:** The only way onto the volcanic plateau is a causeway of black iron, three gates high, held by Forgebound shells and Ashbound Sentinels. Ansel stood at its second gate for years without knowing his own name. "The knights up there aren't his. Their cores are. Break the vessels and you'll see who they were."
- **Goal:** Fight up the causeway with your party, open its three gates, and raise Sela's banner at the top.
- **Steps:**
  1. Bring your party (up to 5 suggested) to Sela's war camp. The causeway's packs are mixed and placed at GS 560-580.
  2. Fight up through Forgebound (weak at the back: one player holds its attention while the others flank) and Ashbound Sentinels (they block and parry from the front). Ansel walks with the party and calls out each pack before it turns.
  3. Open each of the 3 gates by turning its winch: a few seconds of standing still that any hit stops, so the party guards whoever turns it.
  4. At the third gate, defeat the Gate-Captain, a named Ashbound Sentinel (GS 590) who once held the line beside Ansel. Ansel won't strike him; he calls him by his old name instead, and each time he does, the Gate-Captain's guard drops for a few seconds.
  5. Plant Sela's banner on the plateau at the top of the causeway. It becomes the party's respawn point for the rest of the finale.
- **Rewards:** 15,000 character XP; 2,000 mastery XP; Rimebright's Causeway Greaves (legs, Epic, GS 550). Reveal: the Ashbound Sentinels' cores sit in the same vessels as everyone else's, so breaking a vessel frees its knights too.
- **Systems it uses:** parties and allies, camps, the Forgebound's weak back and the Sentinel's block and parry, the gathering busy lock (cancelled by damage) for the winches, respawn. New: gates opened by a quest interaction, an NPC companion who walks with the party, a named enemy whose guard drops on a scripted cue, and a respawn point placed by a quest.

#### F.3 Four Vessels (tier 5, the Pyre Throne)
- **Giver and where:** Oren Quillsong, at Sela's banner on the plateau.
- **Story hook:** From the banner the throne room is in sight: a ring of black stone round the pyre, and four vessels of iron and glass at its points, each glowing with hundreds of stolen cores. Each vessel holds the cores of one land he emptied. "Every one of those lights belonged to someone. He'll pull himself back out of them, one vessel at a time. Don't let him finish."
- **Goal:** Bring Ashbane down, and break each vessel he rises from, until all four are broken.
- **Steps:**
  1. Take a Dawnshard Wedge from Oren (one for each party member) and enter the throne room with your party. The arena gate closes behind you.
  2. Bring Ashbane down for the first time. He fights with what he stole: frost rings like the Rime Warden's, swoops like the Ashwing Matriarch's, and patches of stillness that root and slow like the Stillkeeper's.
  3. When he falls, his ashes stream to the nearest glowing vessel and he begins to rise there. Drive a wedge into it and hold still to break it before he finishes rising. Any hit stops the breaker, so the rest of the party holds off the Forgebound and Sentinels the vessel wakes.
  4. Repeat until all 4 vessels are broken. A vessel broken in time takes its land's gift from him and he comes back weaker; one that isn't lets him rise at full strength, and it stands for his next fall. As each vessel breaks, the Sentinels whose cores were in it drop their shields and kneel.
  5. As the fourth vessel breaks, the freed cores spill across the floor. Gather them (each party member carries a share) while Ashbane, with nothing left to rise from, climbs into the crown of his own pyre.
- **Rewards:** 18,000 character XP; 2,500 mastery XP; Freed Pinions, a Wing Enhancement for your class (Epic, GS 570). Reveal: every rebirth Ashbane takes is borrowed from the cores in his vessels, and each one he loses takes a life and a stolen gift from him.
- **Systems it uses:** parties and allies, Root and Slow, enemy zones (frost rings, stillness), the busy lock for breaking, Forgebound and Ashbound Sentinels as adds, Wing Enhancements. New: boss phases, enemy Rebirth tied to breakable objects, an arena gate, a larger boss capsule, boss health scaled by party size, and a quest item shared out to a party.

#### F.4 No Ashes Left (tier 5, the Pyre Throne)
- **Giver and where:** Maera Dawnplume, who has come up through the broken gates to the throne room.
- **Story hook:** Ashbane stands in the crown of his pyre, burning the only core he has left: his own, which he has never let cool. Maera has kept a fire her whole life and knows what one like that does. "A core that never rests can't rise. Whatever comes down from that pyre won't come back."
- **Goal:** Climb to the pyre's crown and defeat Ashbane in his last phase.
- **Steps:**
  1. Talk to Maera, and leave the freed cores with her while you fight.
  2. Climb the stair to the pyre's crown with your party. The kneeling Sentinels take up their shields again, this time for you, and hold the stair's foot against the last Cinder Seers who still serve him willingly.
  3. Fight Ashbane's last phase. He spends his own Ember as fire: the crown's floor burns in widening rings, and he drains Ember from the nearest player like a Corethief. Cleanse it, or lose the Ember your own Rebirth needs.
  4. At a quarter of his health he reaches for a party member's feathercore: that player is held fast, and the others must hit him hard within a few seconds to break his grip.
  5. Defeat him. He falls and does not rise. His core cools to grey in the ashes, and Oren lifts it out. "There was a name on this once. The Hollow Sun can read it, if anyone can."
- **Rewards:** 21,000 character XP; 3,000 mastery XP; the Crown-Ash Cuirass (chest, Epic, GS 580). Reveal: a core only rises with the cycle; one that is never let cool can't rise at all, so Ashbane's last death is his own.
- **Systems it uses:** parties and allies, statuses and cleanse, Ember and the Rebirth threshold, Root, enemy zones, the Cinder Seer. New: boss phases, a timed grab broken by party damage (a damage check), boss health scaled by party size, and NPC allies holding a spot in a scripted scene.

#### F.5 Greet the Sun (tier 5, Hollowsun Barrens)
- **Giver and where:** Maera Dawnplume and Oren Quillsong, at the foot of the Pyre Throne; it ends at the Hollow Sun.
- **Story hook:** The freed cores are dim and cold, and nothing the Grave can do will warm them. A core rises with the cycle, and the cycle has to be greeted. "Every core we freed goes to the stones. Not to me, not to the Grave. To the sun."
- **Goal:** Carry the freed cores west to the Hollow Sun and greet the sun with them.
- **Steps:**
  1. Take back your share of the freed cores from Maera (a quest item that can't be dropped or traded).
  2. March with the procession west across Feathergrave into the Hollowsun Barrens, beside Sela's soldiers, the Steppe riders and Ansel's freed knights. On the way the Husks in the fields stand still and lie down: with Ashbane gone, nothing moves them. Drive off the Cinder Seers and Corethieves that try to take the cores back (3 ambushes).
  3. Stop at Last Light, where Tovin lights a torch from the outpost's brazier for the rite and Elder Wyn Haybright has brought the first sheaf of Sunfall Vale's new harvest to lay with the cores.
  4. At the Hollow Sun, lay a share of the cores on each standing stone of the ring (every party member places their own).
  5. Stand inside the ring at dawn and greet the sun: use a Wing ability as it rises. The cores brighten and rise into the light, and the sun over the north burns clear for the first time since the ash came.
- **Rewards:** 24,000 character XP; 3,000 mastery XP; a Legendary weapon of your class (GS 595); the cosmetic title "Sun-Greeter". Ending: the seasons begin to turn again. Coldmarch thaws, Stillwood's leaves fall, and the ash lifts from Emberwaste's sky and the Eclipse Steppe's sun. Maera gives the player the first flame from the Hollow Sun and sends them home to Ashvale Hold to light the great brazier with it, an epilogue scene that ends the story; the open world, side quests and tier 5 zones stay.
- **Systems it uses:** parties and allies, camps, Wing abilities, Recall towns, the outpost at Last Light. New: a procession escort with NPCs, a carried quest item, an interact at each stone, a dawn event (a server time of day or a scripted sunrise), titles, and a world-wide story ending (zone palettes that shift, story.md's "Healed zones").

**New characters:** Ansel Halewing, a knight of the Ashbound Sentinels who wakes when his core is freed at the Grave of Plumes and guides the party up the causeway he once guarded.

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
- **Story hook:** The winter does not end because the Rime Warden holds it in place from
  Rime Hollow (-250, -520). While it stands, nothing in Coldmarch can turn toward spring.
- **Goal:** Break the Rime Warden's hold on Coldmarch.
- **Steps:**
  1. Talk to Sela. Then break the three frost wards that feed the Warden: each one is
     a Gloamwarden camp, and the ward falls with its last warden.
  2. Oren Quillsong explains the Warden's shield: it holds while its wardens live.
  3. Fight the Rime Warden in Rime Hollow. Kill its wardens first, and dodge
     the frost rings it lays on the ground.
  4. Take its heartcore of frost to the Frostfang Stones. The first meltwater runs south.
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

## Main quests by act (proposal, 2026-12-17)

Evan's pacing (2026-12-16): five acts of about 1, 2, 3, 4 and 5 hours, filler growing in
the later acts, a twist in the middle of act 5. The acts' shares of main, side and free
play and the minutes-per-quest assumption are in `design/story.md` "Pacing". This lines
the 30 main quests up with the five acts. It changes no quest; merges and placements
are proposals.

**The finale chain (default): the second half of act 5.** Chain 5 (5.1-5.5) is act 5's
first half, the finale (F.1-F.5) its second, and the twist falls at the seam, in 5.5
"The Grave of Plumes" (story.md "Pacing"). Act 5 then has 10 main quests.

**Zone final quests merge into their act's main quests** (as the notes at the top
already suggest): "The Ash on the Ridge" into 1.5, "The Thaw" into 2.5. The same is
proposed for 3.5 (Emberwaste's final, the Matriarch) and 4.5 (Stillwood's final, the
Stillkeeper, which already unlocks tier 5 loot). They count as main quests below.

### The 30 main quests

Minutes are estimates for an average first run.

| Act | Quest | Zone | Min | Notes |
|---|---|---|---|---|
| 1 | 1.1 The Waking Core | Ashvale | 5 | in town |
| 1 | 1.2 Ember and Ash | Ashvale | 6 | |
| 1 | 1.3 The Husks at the West Gate | Ashvale | 8 | first camp |
| 1 | 1.4 Fall and Rise | Ashvale | 6 | first Rebirth |
| 1 | 1.5 The Cold Clasp (+ The Ash on the Ridge) | Ashvale | 12 | Old Cinderhide; tier 2 loot |
| 2 | 2.1 The Last Signal | Coldmarch | 12 | |
| 2 | 2.2 Shards of the Ward | Coldmarch | 12 | |
| 2 | 2.3 The Pull at Frostfang | Coldmarch | 10 | |
| 2 | 2.4 The Stopped Harvest | Sunfall Vale | 14 | |
| 2 | 2.5 What the Winter Hides (+ The Thaw) | Coldmarch | 16 | Rime Warden; tier 3 loot |
| 3 | 3.1 The Reed Road | Drowsmere | 14 | |
| 3 | 3.2 What the Wisps Remember | Drowsmere | 14 | |
| 3 | 3.3 Fire Under the Water | Drowsmere | 15 | |
| 3 | 3.4 The Flooded Ledger | Drowsmere to Emberwaste | 15 | |
| 3 | 3.5 The Ashwing Matriarch | Emberwaste | 18 | Emberwaste's final; tier 4 loot |
| 4 | 4.1 The Roost of First Feathers | Skyreach Crags | 17 | |
| 4 | 4.2 The Lamp on the Glass | Saltglass Shore | 18 | |
| 4 | 4.3 Where the Leaves Hang | Stillwood | 17 | |
| 4 | 4.4 A Light Going Dark | Stillwood | 14 | a run to Hushwater |
| 4 | 4.5 The Season That Would Not Turn | Stillwood | 22 | Stillwood's final; tier 5 loot |
| 5 | 5.1 The Dimmed Sun | Hollowsun Barrens | 18 | |
| 5 | 5.2 Riders of the Half Sun | Eclipse Steppe | 20 | |
| 5 | 5.3 The Great Bellows | Moltenreach | 22 | the Corewright |
| 5 | 5.4 Cages of the Grave | Feathergrave | 18 | |
| 5 | 5.5 The Grave of Plumes | Feathergrave | 18 | **the twist**; middle of act 5 |
| 5 | F.1 The Council at the Grave | Feathergrave | 18 | forms the party |
| 5 | F.2 The Iron Causeway | the Pyre Throne | 25 | party |
| 5 | F.3 Four Vessels | the Pyre Throne | 25 | party |
| 5 | F.4 No Ashes Left | the Pyre Throne | 20 | Ashbane's last phase |
| 5 | F.5 Greet the Sun | Hollowsun Barrens | 12 | the ending |

### Per act

"Side target" is what an average player plays (story.md "Pacing"). Offer about 1.5
times that, since players skip some. "Needed" is what the act lacks beyond the drafted
quests to reach that offer. Filler minutes: bounty (a camp or a named enemy) about 6,
delivery about 8, gathering about 10, exploration about 12, tradeskill about 15, zone
final about 18.

| Act | Hours | Main quests | Main min | Side target (offer) | Drafted side quests | Needed |
|---|---|---|---|---|---|---|
| 1 | 1 | 5 | 37 | 15 (23) | The Lantern for Bram, Follow the Red Stag, First Iron (~34) | none |
| 2 | 2 | 5 | 64 | 34 (50) | The Sundial's Long Shadow, Iron Under Ice, Bark That Won't Burn (~41) | ~1-3: Sunfall Vale's zone final (if both tier 2 zones keep one, world.md decision 9), 2 camp bounties (one per zone) |
| 3 | 3 | 5 | 76 | 62 (93) | Lights over the Mere (~15) | ~7: Drowsmere's zone final, a tier 3 tradeskill quest (Cinderglass or Embercedar), an exploration quest at the Cinder Spire, 2 bounties (Gloomwisps, Harriers), a delivery between Reedhollow and Cinderfall Camp, an Ashbloom gathering quest |
| 4 | 4 | 5 | 88 | 96 (144) | Where the First Wings Opened, The Storm-Tempered Edge (~38) | ~9: zone finals for Skyreach Crags and Saltglass Shore, 2 tier 4 tradeskill quests (Stillbough, Saltreed), 3 bounties (Forgebound, Corethieves, Sentinels), an exploration quest (the Stopped Clock-Tree or the glass dunes), a delivery across the three outposts |
| 5 | 5 | 10 | 196 | 64 (96) | The Shrine of Unbound Plumes (~20) | ~8: a tier 5 tradeskill quest (Ashenyew or Plumegrass), 2 exploration quests (the Hollowsun Barrens, Moltenreach), 3 bounties, a Duskfold gathering quest, a delivery; all open before the twist |
| All | 15 | 30 | 461 | 271 (406) | 9 drafted (~148) | ~25-27 |

So about 25 more side quests, almost all in acts 3-5. Follow the Red Stag needs new
systems (Emberharts, Skinning), so act 1 shouldn't count on it.

### Choices for Evan (pacing)

1. **Where does the finale chain sit?** (a) The second half of act 5, after chain 5
   (default; act 5 has 10 main quests and less side time than act 4). (b) After the
   five acts, as an epilogue of about 2 hours outside the 15 (act 5 is chain 5 plus
   about 3.5 hours of side and free play; the twist then falls at 5.3). (c) Regroup the
   30 quests so the acts hold 4, 5, 6, 7 and 8 (would move chain borders; more rewriting).
2. **Which beat is the act 5 twist?** (a) 5.5 "The Grave of Plumes" with a new reveal:
   the ledger's first page names Ashbane as Maera's teacher, Ashvale's brazier-keeper
   before her (default). (b) 5.5 as written: his rebirth is borrowed and can be lost (no
   new fact). (c) 5.3 "The Great Bellows": the pipe is marked for the Pyre Throne (fits
   option 1b).
3. **If the twist is Ashbane's past, what was his name before he took "Ashbane", and is
   "Maera's teacher" right?** Or another tie (an Ashvale elder, Oren's mentor, nobody
   the player has met).
4. **Are the minutes per main quest right?** Default: act 1 about 7, act 2 about 13,
   act 3 about 15, act 4 about 18, act 5 about 19 (the finale's party quests about 25).
   Shorter quests leave more room for side quests; longer ones need fewer.
5. **What share of each act is the main story?** Default: 62%, 53%, 42%, 37%, 65% (act
   5 with the finale); side 25-40%, free play 13-23%. Or a flat share per act.
6. **Do the zone final quests merge into the act's last main quest** (1.5, 2.5, 3.5,
   4.5, default) or stay separate quests beside them?
7. **Does every zone get a zone final quest**, or only one per tier (the one the main
   story runs through)? Default: one per zone in tiers 2-4 (4 more to write: Sunfall Vale, Drowsmere, Skyreach Crags, Saltglass Shore), none
   needed in tier 5.
8. **Raise the character level cap with this pacing?** Ashvale 1-15 in one hour is
   about 4 minutes a level, and the cap of 30 arrives at the end of act 2 (3 of 15
   hours). Default: decide the cap with tier 3 (world.md decision 4), e.g. 60 (acts 3-5
   about 10 levels each).
