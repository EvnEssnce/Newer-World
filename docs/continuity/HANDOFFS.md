# Delivery ledger | 2026-12-21

Source: HANDOFF-STATUS.md in the art workspace, reconciled with local game commit 6bd192f. The later dispatch note supersedes review-only holds for the listed deliveries. Keep all technical warnings. Delivery, branch integration and Evan's approval are separate events.

| Kit | Last reported delivery | Verify before closing |
|---|---|---|
| Husk v2 | Sent | Check exact face, hair, mantle and clothing revision against installed Husk. |
| Enemy LOD v2 | Sent | Check Husk and Cinder Seer distance meshes separately from the three already logged. |
| Gloamwarden v1 | Sent | Staff, ward, frost gestures and boss link. |
| Harvest v1 | Sent | Nine resources, full, distant and depleted. Preserve gameplay nodes. |
| Ashvale Wilds v3 | Sent | Superseded for combined testing by v4. |
| Old Cinderhide v1 | Dispatch underway | Warning, fist contact, actual damage tick and half-health summons. |
| Rime Warden v1 | Dispatch underway | Living Gloamwarden link and break, frost ring, nova and gauntlet slam. Demo crystal stands in for the warder. |
| Inventory-v4-Claude.zip | Dispatch underway | 116 icons including the prior 28. Three potion studies unassigned. |
| Ashvale Wilds v4 | Dispatch underway | Retain client placement and separate Harvest nodes. Test foliage transitions and frame time. |

## Separate work

Fighter-Handoff-v4 plus Wing-FX-v2 and Fighter-Pose-v4.1 form the baseline. The pose patch supersedes OptionalSpin. Fighter-Hair-v4.2 is separate with delivery unconfirmed. Sunforged and Ascendant Plumes are approved names. Definitions, stats and drops are open.

Review footage lives in Ridge-and-Rime-Review/index.html and Ashvale-Crossing-v7/Compare.html. Ashvale-Field-v1 is a preview project. Archive/manifest.csv maps relocated files. Use scratch copies for older build scripts.

## Append one row per change

| Date | Owner and scope | Branch and commit | Kit version | Tests and manual evidence | Evan's decision and next action |
|---|---|---|---|---|---|
| 2026-12-21 | Astra, quest markers and tracker | `astra/quest-guidance` from main `634e6b3` | Game code | 2,088 unit tests passed. Waking Core marker sequence and rendered tracker checked. Smoke details in PROGRESS §6. | Evan assigned development. Claude review and Evan's §4 playtest pending. |
| 2026-12-21 | Astra, female Fighter hair study | `astra/fighter-hair-v4.3` at `81214a7` | Hair v4.3 preview | 42 Godot frames, near and far, crest on and off. Rebuild with `tools/fighter_hair_v43`. | Evan approved integration. |
| 2026-12-21 | Astra, female Fighter hair integration | `astra/fighter-hair-v4.3` against `3bcac71` | Hair v4.3 and refitted crest | Both GLBs and helper match the approved files. Runtime poses, LOD and tint checked. See PROGRESS §4 and §6. | Claude reviewed, Evan approved the look. Evan's in-game check pending. |
| 2026-12-21 | Claude, separate quest conversations at NPCs | `claude/project-thread-enb50g` from main `8605e78` | Game code | 2,109 unit tests, solo and party smoke passed. Tovin's topics checked in a rendered client. | Evan picked a list of topics. Evan's review and §4 playtest pending. |
| 2026-12-21 | Claude, bag sections, quieter maps, no HUD gear box | `claude/project-thread-3l69tz` from main `8605e78` | Game code | 2,118 unit tests and both smoke runs passed, zero corrections. Before and after pictures sent to Evan. | Evan asked for it and likes the look; locked nodes are now hidden on the maps at Evan's request. Merge pending. |
| 2026-12-23 | Astra, Ranger v1.9 | `astra/ranger-v1.9` from `cc16a79` | Both bodies, nine weapon looks, arm and hand poses, feather Firebolts | Studio approval from Evan. 2,126 unit tests, standard, party and Ranger smoke passed. Local sources in `Newer World - GPT Files/Ranger-v1.9/Studio`. | PR 21 follow-up includes roll grips, pose easing, 2K complexion imports and separate distance meshes. 2,128 tests and all three smoke runs passed. Pending re-review and in-game checks. |
| 2026-12-26 | Astra, Motion v5.5 | `astra/motion-v5.5` on PR 21 head `ab8cdbb` | Both Fighters and male Ranger, near and distance, crest, wing shader, full-size tuck and equipment poses | Approved studio source in `Newer World - GPT Files/Motion-55`. Verified all six GLBs and image contents after path changes. See PROGRESS �4 and �6. | Evan approved studio motion. PR 27 follow-up covers same-clip blending, bow cancellation and the lighter male Fighter. Re-review and live playtest pending. |
| 2026-12-22 | Claude, lag smoothing and creatures drawn as one mesh | `claude/project-thread-kjv7zp` from main `cc16a79` | Game code, no model changed | 2,142 unit tests, smoke default, party and 4 bots passed. Creature pictures compared with the change on and off. | Astra: new creature models work as before; `enemy_merge` in `data/graphics.cfg` switches it off. Evan's §4 playtest pending. |
| 2026-12-22 | Claude, gather node clusters, no glow on harvest trees | `claude/project-thread-185s8o` from main `cc16a79` | Harvest v1, edited: `harvest.gdshader` gained a `glint` uniform (0 on trees), `harvest.gd` a second material for them | Unit tests, solo and party smoke passed. Before and after pictures sent to Evan. | Evan asked for it. Keep the `glint` uniform in any new Harvest version. §4 playtest and merge pending. |
| 2026-12-22 | Claude, Drowsmere's first layout in simple shapes | `claude/project-thread-mduin0` from main `cc16a79` | Game code and map, no art | 2,136 unit tests, solo and party smoke passed. Route walked by a test capsule. | Evan's try after the 2026-12-23 playtest, then merge. Astra can replace the blockout props (`block`, `ramp`, `planks`, `pole`, `snag`) later; keep their colliders. |
| 2026-12-22 | Claude, story dialogue, dialogue window, NPC classes, bridge chapter | `claude/project-thread-irsobh` from main `cc16a79` | Game code, code-built head gate | 2,140 unit tests, solo and party smoke passed. Window, NPCs and gate rendered. | Evan asked for it. §4 playtest after 2026-12-23. For Astra: NPCs take a class body as soon as `[body_<class>_<male or female>]` exists in `data/graphics.cfg`. |
| 2026-12-22 | Claude, sound and music | `claude/project-thread-trmuu4` from main `cc16a79` | Game code and `assets/audio` | 2,143 unit tests, solo and party smoke passed. Loudness, clipping and timing measured; nobody has listened to it in the game yet. | Evan's §4 listen pending. New weapons, creatures or zones need a line in `data/audio.cfg`. |
| 2026-12-23 | Claude, PRs 14 to 20 combined for one test | `claude/project-thread-5wai0i` from main `cc16a79` | Everything those PRs hold | All unit tests, solo and party smoke passed on the combination. | Evan's try after the 2026-12-23 playtest. Fixes to one piece go on its own branch, then get merged here. |
| 2026-12-26 | Claude, PR 22 merged into main: PRs 14 to 20 and 23 to 26, plus fixes from Evan's playtest | `claude/project-thread-5wai0i` into main (was `cc16a79`) | Game code, map, sound, data | 2,286 unit tests, solo and party smoke passed, zero corrections. | Evan approved the merge. Not tried by hand yet: Rime Warden, Drowsmere, bridge chapter, play with a friend. Astra: bring main into open branches (PRs 21 and 27). In `LootSystem._receive_inventory` keep `show_ranger_equipment` and drop the `show_wing_enhancement` lines (that function is gone; wing level is synced). In PROGRESS.md and this file keep both sides. |
| 2026-12-26 | Astra, PR 27 branch sync | main at 2cec24d into `astra/motion-v5.5` | Ranger inventory notification retained, wing level synchronized by Player | 2,295 tests plus standard, party and Ranger smoke passed. | Ready for Claude. No weapon study assets included. |
| 2026-12-27 | Astra, Fighter Weapons v1.4 | `astra/fighter-weapons-v1.4` from main `587d296` | Both Fighters, 12 weapon scenes, grip and throw presentation | 2,300 tests passed. Standard and party smoke passed. Ranger smoke passed on retry. | Claude to review inventory tiers, pose blending and projectiles. Evan to playtest the contacts listed in PROGRESS section 4. Leave unmerged. |
| 2026-12-29 | Astra, PR 29 review fixes | `astra/fighter-weapons-v1.4` over `23377e5` | Claude login and loading patch, Fighter motion continuity | 2,303 tests and three multiplayer smokes passed. First-spawn check passed for both classes. | Claude to recheck movement and login. Remaining contact flags in PROGRESS section 4. No merge. |
| 2026-12-29 | Astra, PR 29 swing review | `astra/fighter-weapons-v1.4` over `8628ffd` | Adapted swing reach patch, spear timing, guarded axes and shield clearance | 2,304 tests, three smoke runs and 60 FPS measurements on both rigs. | Claude to recheck before merge. See PR body for ranges and remaining contacts. |
| 2026-12-29 | Astra, PR 29 ability reach | `astra/fighter-weapons-v1.4` over `bc2e678` | Claude patch and hit-window coverage for three abilities | 2,304 tests and three smoke runs passed. | Evan playtest pending. See section 4 for the remaining sword contact. Leave unmerged. |

Agree on one owner for overlapping files. Record the base before starting. Pass the branch and test results to the reviewer. Keep changes reversible and wait for playtest approval before merging.
