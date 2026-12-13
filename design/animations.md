# Player animations: the Mixamo clips to download next (build order 6)

The player model plays Mixamo clips from `assets/animations/mixamo/<clip>.fbx` (see
CLAUDE.md "Player model"). The developer approves each download (Mixamo needs an
Adobe login).

**Have (35 wired):** idle, walk, run, roll, attack_light, attack_heavy, block, stagger,
death; the guard's legs: walk_back, strafe_left/right, run_back,
run_strafe_left/right; round 3 (2026-12-02): jump, jump_running, leap_attack,
cross_slash, thrust_two_hand, thrust_slash, throw, block_spear, block_dual;
wired 2026-12-11: spin_attack, stab_one_hand, vault; wired 2026-12-13: lunge,
rising_cut, dive_strike, kneel_down, kneel_up, recall_kneel_down/loop/up. Which
ability plays which is `[ability_moves]` in `data/animations.cfg`.

**Downloaded in session 78 (2026-12-10), reviewed by the developer from preview
strips on 2026-12-11.** Mixamo's picks (none of these offered In Place;
`_pin_hips` pins them):

| File | Mixamo clip | State |
| --- | --- | --- |
| `spin_attack.fbx` | Standing Melee Attack 360 High (axe, 3.17 s; the spin is the first third, the rest recovers) | **Wired:** `[move_spin]`, Whirlwind Edge, Vortex, Talon Spin, Spinning Staves; in `[attack_moving] whole_body` (never over walking legs). Replaced the code-made spin (`Player._spin_offset`) |
| `stab_one_hand.fbx` | Stabbing ("knife stab, rear hand, fore grip", 2.13 s) | **Wired:** `[move_stab]`, the Riposte counter and Perforate (`per_window`: one stab per hit window); the spear stabs level (`PlayerAnimation.LEVEL_THRUSTS`) |
| `vault.fbx` | Jumping Over Into Combat (4.17 s: stands, walks in, crouches, dives, combat landing) | **Wired:** `[move_vault]`, Vault: the dive is seeked by the drawn vertical speed (`air_top`, `PlayerAnimation.flight_time`), hips capped; the spear plant kept |
| `gather_chop.fbx` | Standing Melee Attack Horizontal (axe, right to left) | **Wired:** Windbent Pine (`animation="chop"`), `[gather_chop]` loops the whole clip (0-2.4 s) at 1.2 |
| `gather_mine.fbx` | Standing Melee Attack Downward (axe) | **Wired:** Rustvein Deposit (`animation="mine"`), `[gather_mine]` loops the whole clip (0-2.27 s) at 1.2 |
| `gather_pick.fbx` | Pull Plant (kneels, pulls a plant up; 143 frames) | **Wired:** Thistlebrush (`animation="pick"`), `[gather_pick]` loops 0.3-4.5 s at 2.0 (kneels the whole clip) |

**Downloaded 2026-12-13, wired the same day** (picked by the developer from frame strips of
Mixamo's previews; FBX Binary, Without Skin, 30 fps, no keyframe reduction; none offered
In Place). Markers measured headless from hand, hips and feet paths; checked by eye:

| File | Mixamo clip | State |
| --- | --- | --- |
| `kneel_down.fbx` | Kneeling Down ("Standing To Kneeling Down") | **Wired:** Tripwire (`[move_kneel]`): kneels down over the windup (0.8-1.9 s), whole body |
| `kneel_up.fbx` | Standing ("Standing Up From A Kneeling Position") | **Wired:** Tripwire's recovery (`[move_kneel] recovery_clip`, 0.3-1.5 s) |
| `recall_kneel_down.fbx` | Praying ("Falling To Knees In Prayer", 201 frames) | **Wired:** recall cast's start (`[gather_recall] in_clip`, 0.6-2.0 s at 1.2); hips centred (`HIPS_CENTRED`) |
| `recall_kneel_loop.fbx` | Praying ("Kneeling In Prayer", 59 frames) | **Wired:** looped while the cast runs (`[gather_recall] clip`) |
| `recall_kneel_up.fbx` | Praying ("Kneeling In Prayer To Standing Up", 207 frames) | **Wired:** after the cast ends or is cancelled (`out_clip`, 2.3-6.3 s at 2.5; drawing-only timer, cut short by walking, a guard, an attack or death) |
| `lunge.fbx` | Bayonet Stab ("Advancing And Stabbing With Rifle Bayonet Or Spear", 99 frames) | **Wired:** `[move_lunge]`, Lunge, whole body (replaced the running legs, `dash_legs`); the spear two-handed |
| `dive_strike.fbx` | Sword And Shield Attack ("Sword And Shield Jump Attack", 71 frames) | **Wired:** `[move_dive]`, Diving Strike, hips capped; the code's body pitch and weapons leading kept (`[dive]`) |
| `rising_cut.fbx` | Standing Melee Attack Backhand ("Backhanded Upward Attack With Axe", 96 frames) | **Wired:** `[move_uppercut]`, Rising Cut, whole body (replaced cross_slash + the spine bend) |

Shield bash: nothing on Mixamo fits (searched shield, bash, shove, push, shoulder; the
Sword And Shield pack's attacks are sword swings); the developer's call is a code pose.

**Rejected 2026-12-11 (files deleted; keep looking):**

- `shield_bash.fbx` (Sword And Shield Kick, "Sparta Kick"): a kick behind the
  shield didn't read as a bash. For Shield Charge's hit and Shield Wall. Mixamo
  search terms to try: "Shield Bash", "Shield Push", "Sword And Shield Attack"
  (the pack's attacks: look for one that leads with the shield arm), "Shield
  Block Push", "Shoulder Bash" / "Shoulder Charge", "Shove", "Push".
- `kneel.fbx` (Plant A Plant): starts and ends kneeling, no stand → kneel →
  stand. Replaced by `kneel_down` + `kneel_up` (2026-12-13).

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
| `shield_bash.fbx` | see "Rejected" above | Shield Charge's hit, Shield Wall |

Done: `spin_attack`, `stab_one_hand` (also the Riposte counter, instead of the
shield bash), `vault` (2026-12-11); Tripwire's kneel (`kneel_down` + `kneel_up`,
2026-12-13).

## 2. Gathering (session 77)

| File | Mixamo search / clip | For |
| --- | --- | --- |
| `gather_chop.fbx` | "Chopping" / "Axe Chop" | Windbent Pine (wood) |
| `gather_mine.fbx` | "Mining" | Rustvein Deposit (ore) |
| `gather_pick.fbx` | "Picking Up" / "Gathering" / "Plant" | Thistlebrush (fiber) |

Looped while the gather lock runs, facing the node; others see it (`PlayerState.gather_anim`,
synced). The weapons are hidden meanwhile; tools aren't built yet (the developer decides
the tool art).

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
