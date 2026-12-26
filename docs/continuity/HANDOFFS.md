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

Agree on one owner for overlapping files. Record the base before starting. Pass the branch and test results to the reviewer. Keep changes reversible and wait for playtest approval before merging.
