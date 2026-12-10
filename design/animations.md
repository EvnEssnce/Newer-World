# Player animations: the Mixamo clips to download next (build order 6)

The player model plays Mixamo clips from `assets/animations/mixamo/<clip>.fbx` (see
CLAUDE.md "Player model"). Today's 15 are sword-and-shield ones; every ability plays
the heavy swing, the air pose is a held frame of the run, and the spear, dual weapons,
two-handers, bow and staffs borrow the sword-and-shield swings and guard. The clips
below would fill those gaps. The developer approves each download (Mixamo needs an
Adobe login).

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

The names are Mixamo search terms with the clip to pick; Mixamo renames and reorders
its library now and then, so take the closest match and say which one in the session
log.

## 1. Jump (replaces the held run frame, `[air]`)

| File | Mixamo search / clip | Notes |
| --- | --- | --- |
| `jump_start.fbx` | "Sword And Shield Jump" (or "Jumping Up") | In Place. Played from the jump press to the top of the arc. |
| `jump_loop.fbx` | "Falling Idle" | Looped while airborne past `[air] after`. |
| `jump_land.fbx` | "Falling To Landing" (or "Sword And Shield Land") | Played once on touching down, over the legs' clip. |

The jump's height comes from the sim, so the clips' hips height has to be pinned too
(a `_pin_hips` variant that also holds y), since Mixamo's jumps lift the hips themselves.

## 2. Ability clips (each ability names its clip in its weapon file later)

| File | Mixamo search / clip | For |
| --- | --- | --- |
| `ability_thrust.fbx` | "Stabbing" or "Sword And Shield Slash" (the forward thrust one) | Lunge, Skewer, Perforate, Javelin's wind-up, Finishing Thrust |
| `ability_uppercut.fbx` | "Sword And Shield Slash" (the rising one) or "Standing Melee Attack Backhand" | Rising Cut, Opening Strike |
| `ability_throw.fbx` | "Throw" (one-handed overhand) | Javelin Cast, Boomerang Axe, Throwing Knives, Firebolts |
| `ability_bash.fbx` | "Sword And Shield Kick" or "Shield Bash" | Shield Charge, Riposte's counter, Shield Wall |
| `ability_spin.fbx` | "Standing Melee Attack 360 High" | Whirlwind Edge, Vortex, Talon Spin (replaces the code's spin of the whole model) |
| `ability_slam.fbx` | "Great Sword Jump Attack" or "Standing Melee Attack Downward" | Crashing Leap, Diving Strike, Meteor Drop, Seismic Slam |

## 3. Per-weapon sets

Each set: idle, light, heavy, block (same seeking markers as `[attack_light]` /
`[attack_heavy]`). Prefix = the weapon's `model` id.

| Files | Mixamo pack / search | For |
| --- | --- | --- |
| `spear_idle`, `spear_light`, `spear_heavy`, `spear_block` | "Standing Melee" set ("Standing Melee Attack Horizontal", "... Downward"), a two-handed "Block" with the shaft held level | Spear, Halberd, Longstaff |
| `dual_idle`, `dual_light`, `dual_heavy`, `dual_block` | "Standing Melee Combo Attack", a crossed-arms "Block" | Dual Axes, Dual Talons, Dual Shortstaffs |
| `greataxe_idle`, `greataxe_light`, `greataxe_heavy`, `greataxe_block` | "Great Sword" pack ("Great Sword Idle", "Great Sword Slash", "Great Sword High Spin Attack", "Great Sword Blocking") | Greataxe, War Hammer, Halberd heavies |
| `bow_idle`, `bow_draw`, `bow_release`, `bow_aim_walk` | "Pro Longbow" pack ("Standing Draw Arrow", "Standing Aim Recoil", "Standing Aim Walk Forward") | Longbow, Crossbow (draw = the windup, release = the shot) |
| `staff_idle`, `staff_cast`, `staff_cast_heavy`, `staff_channel` | "Pro Magic" pack ("Standing 1H Magic Attack 01", "Standing 2H Magic Attack 01", "Standing 2H Cast Spell 01") | Great Staff, Gauntlet, Firebolts' wraps, Mage beams |

Strafes and back walks/runs for the non-sword sets aren't needed at first: the legs'
guard-move clips already play under any upper-body clip (the overlay), so only the
arms change per weapon.
