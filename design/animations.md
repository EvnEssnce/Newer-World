# Player animations: the Mixamo clips to download next (build order 6)

The player model plays Mixamo clips from `assets/animations/mixamo/<clip>.fbx` (see
CLAUDE.md "Player model"). The developer approves each download (Mixamo needs an
Adobe login).

**Have (24):** idle, walk, run, roll, attack_light, attack_heavy, block, stagger,
death; the guard's legs: walk_back, strafe_left/right, run_back,
run_strafe_left/right; round 3 (2026-12-02): jump, jump_running, leap_attack,
cross_slash, thrust_two_hand, thrust_slash, throw, block_spear, block_dual. Which
ability plays which is `[ability_moves]` in `data/animations.cfg`.

**Downloaded, not wired yet (8, session 78, 2026-12-10):** sections 1 and 2 below.
Not in `data/animations.cfg` yet; markers still to measure. Mixamo's picks (none of
these offered In Place; `_pin_hips` pins them):

| File | Mixamo clip | Notes |
| --- | --- | --- |
| `shield_bash.fbx` | Sword And Shield Kick ("Sparta Kick") | Mixamo has no shield bash; a front kick behind the shield |
| `spin_attack.fbx` | Standing Melee Attack 360 High (axe) | 96 frames |
| `stab_one_hand.fbx` | Stabbing ("knife stab, rear hand, fore grip") | right hand, blade forward |
| `vault.fbx` | Jumping Over Into Combat | no pole vault exists; the planted spear would be a code pose |
| `kneel.fbx` | Plant A Plant (kneels, sets something in the ground) | Tripwire's placing |
| `gather_chop.fbx` | Standing Melee Attack Horizontal (axe, right to left) | no chopping clip exists; loop the swing |
| `gather_mine.fbx` | Standing Melee Attack Downward (axe) | no mining clip exists; an overhead pickaxe strike |
| `gather_pick.fbx` | Pull Plant (kneels, pulls a plant up) | 143 frames |

## Download settings (every clip)

- Character: leave Mixamo's default (Y Bot). The clips only carry the skeleton.
- **Format:** FBX Binary (.fbx). **Skin:** Without Skin. **Frames per second:** 30.
  **Keyframe reduction:** none.
- **In Place:** tick it wherever Mixamo offers it (walks, runs, strafes, jumps, rolls).
  The game moves the body; `CharacterModel._pin_hips` also pins one-shot clips' hips
  horizontally, but a clip that travels forward still looks wrong while blending.
- Trim nothing in Mixamo. Markers (where the swing connects, where a jump leaves the
  ground) are measured afterwards and go in `data/animations.cfg`.
- Save as the file name given below (lower case, the code's clip name).

The names are Mixamo search terms; Mixamo renames and reorders its library now and
then, so take the closest match and say which one in the session log. The search
terms for the session 77 rows are guesses: check what Mixamo has first.

## 1. Abilities

| File | Mixamo search / clip | For |
| --- | --- | --- |
| `shield_bash.fbx` | "Sword And Shield Kick" or "Shield Bash" | Shield Charge's hit, Riposte's counter, Shield Wall |
| `spin_attack.fbx` | "Standing Melee Attack 360 High" | Whirlwind Edge, Vortex, Talon Spin (played whole-body even on the move: session 77) |
| `stab_one_hand.fbx` | a right-handed one-handed stab (the torch stab was left-handed; a mirrored one would do) | Riposte's counter, Perforate's thrusts |
| `vault.fbx` | "Jump Over" / a pole vault, if Mixamo has one (session 77: the spear planted near vertical, propelled up) | Vault |
| `kneel.fbx` | "Kneeling" / "Kneel Down" (session 77: Tripwire's placing, instead of the old code-built arm) | Tripwire |

## 2. Gathering (session 77)

| File | Mixamo search / clip | For |
| --- | --- | --- |
| `gather_chop.fbx` | "Chopping" / "Axe Chop" | Windbent Pine (wood) |
| `gather_mine.fbx` | "Mining" | Rustvein Deposit (ore) |
| `gather_pick.fbx` | "Picking Up" / "Gathering" / "Plant" | Thistlebrush (fiber) |

Looped while the gather lock runs, with the tool built in code; others need a synced
gather kind to see it (PROGRESS.md §4).

## 3. Per-weapon sets

Each set: idle, light, heavy, block (same seeking markers as `[attack_light]` /
`[attack_heavy]`). Prefix = the weapon's `model` id. The spear and dual guards are
done (`block_spear`, `block_dual`); their idle/light/heavy still borrow the sword's.

| Files | Mixamo pack / search | For |
| --- | --- | --- |
| `spear_idle`, `spear_light`, `spear_heavy` | "Standing Melee" set ("Standing Melee Attack Horizontal", "... Downward") | Spear, Halberd, Longstaff |
| `dual_idle`, `dual_light`, `dual_heavy` | "Standing Melee Combo Attack" | Dual Axes, Dual Talons, Dual Shortstaffs |
| `greataxe_idle`, `greataxe_light`, `greataxe_heavy`, `greataxe_block` | "Great Sword" pack ("Great Sword Idle", "Great Sword Slash", "Great Sword High Spin Attack", "Great Sword Blocking") | Greataxe, War Hammer, Halberd heavies |
| `bow_idle`, `bow_draw`, `bow_release`, `bow_aim_walk` | "Pro Longbow" pack ("Standing Draw Arrow", "Standing Aim Recoil", "Standing Aim Walk Forward") | Longbow, Crossbow (draw = the windup, release = the shot) |
| `staff_idle`, `staff_cast`, `staff_cast_heavy`, `staff_channel` | "Pro Magic" pack ("Standing 1H Magic Attack 01", "Standing 2H Magic Attack 01", "Standing 2H Cast Spell 01") | Great Staff, Gauntlet, Firebolts' wraps, Mage beams |

Strafes and back walks/runs for these sets aren't needed at first: the legs'
guard-move clips already play under any upper-body clip (the overlay), so only the
arms change per weapon.
