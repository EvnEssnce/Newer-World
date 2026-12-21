# Automated networking check: a headless server and two headless bot clients run
# for a few seconds: each client must see the other move, dodge, attack, use an
# ability and swap weapons; the server must resolve hits, a death and a respawn, a
# guarded hit, ability hits and a build change, and Husks and bots must hit each
# other; players and Husks must be moved by force (knockback) and the Spear's
# abilities used; projectiles thrown and hitting; Husks dropping personal loot
# that the bots pick up and equip; no unexpected prediction corrections;
# snapshots must fit in one packet; characters saved (periodically, after
# changes, as they leave), then a server restart on the same database file
# brings the first bot's character back exactly as last saved, and a client on
# other code (--fake-version) is refused with a message.
#   powershell -ExecutionPolicy Bypass -File tools\smoke_test.ps1 [-Port N] [-Party] [-Class ID] [-Bots N]
# -Class picks the bots' class (default fighter; e.g. juggernaut).
# -Bots runs more bot clients (default 2), e.g. to see snapshot sizes with more
# players ("SUMMARY net"); every client gets the per-client checks. Not with -Party.
# -Party runs the bots with --bot-party: they form a party, so instead of hits,
# deaths and blocks between the bots, the server must report a party formed,
# 0 bot-on-bot hits and at least one bot swing ignored because they're allies
# (both clients in a party of 2), while Husk fights still happen.
# Exits 0 on pass, 1 on fail. Logs go to build\smoke\.
# 32 s = four of the bot's 8 s cycles (see World._bot_input), counted from when
# its character appears in the world (--quit-from-join; loading takes 2-15 s
# depending on how busy the machine is): the default loadout
# (Broadsword out), then the Spear, the Dual Axes and the Broadsword as the focus
# weapon, so each weapon's abilities (knockback, statuses, bleed) get a turn.
param([int]$Port = 24599, [int]$Seconds = 32, [switch]$Party, [string]$Class = 'fighter', [int]$Bots = 2)
. "$PSScriptRoot\find_godot.ps1"
if ($Party -and $Bots -ne 2) { throw "-Party needs exactly 2 bots (it checks for a party of 2)." }
if ($Bots -lt 2) { throw "-Bots needs at least 2 (the bots fight each other)." }

$logDir = Join-Path $ProjectRoot 'build\smoke'
New-Item -ItemType Directory -Force $logDir | Out-Null
# A run with fewer -Bots than the last mustn't check the extra clients' old logs.
Remove-Item (Join-Path $logDir 'client*.log') -ErrorAction SilentlyContinue

function Start-Godot([string]$name, [string[]]$gameArgs) {
    Start-Process $Godot -WorkingDirectory $ProjectRoot -WindowStyle Hidden -PassThru `
        -ArgumentList (@('--headless', '--') + $gameArgs) `
        -RedirectStandardOutput (Join-Path $logDir "$name.log") `
        -RedirectStandardError (Join-Path $logDir "$name.err.log")
}

# Low health (two clean hits) and a quick respawn so the bots die and come back
# within the run, even though they block.
# Every process gets the same overrides, as prediction requires.
$tune = @('--tune=combat/health/max=150', '--tune=combat/death/respawn_time=0.5',
    # The 60 x 60 m test map (data/world.cfg picks the zone by default): the
    # bots' scheduled checks (Husks, the Forge, the dummy, the camps) are laid
    # out for it.
    '--tune=world/map/id=test_map',
    # PvP in towns on: the bots duel next to the test map's Towns marker (the
    # Test Yard, (10, 12)), whose safe area would refuse every hit between them
    # (data/towns.cfg; the rule itself is unit tested, tests/test_town_safety.gd).
    '--tune=towns/pvp/pvp_in_towns=true',
    # Interest management on a small radius, so the far camps are left out of the
    # bots' snapshots near the spawn, and players and Husks drop out of view and
    # come back as the bots walk to the Forge (checked: hidden_enemies).
    '--tune=network/interest/enter_radius=20', '--tune=network/interest/exit_radius=25',
    # The Cinder Seers (west camp) notice the bots from across the map and follow
    # them, so enemy projectiles are thrown every run (the bots never visit camps).
    '--tune=enemy_seer/ai/aggro_range=45', '--tune=enemy_seer/ai/leash_range=60',
    # Husks at 400 health: low enough that they die (loot), high enough that
    # most heavies land on a live one (a killing blow doesn't knock back).
    '--tune=enemy_husk/ai/aggro_range=40', '--tune=enemy_husk/stats/max_health=400',
    '--tune=enemy_husk/stats/respawn_time=2',
    # Bloodlust lasts the whole run, so any later hit proves bleed works.
    '--tune=status_effects/status_bloodlust/duration=30',
    # Husk swings knock players back a little (off in the real data), so forced
    # movement on predicted players happens in every run, party or not. Kept
    # short: a 1.5 m shove moved the bots out of their fights often enough to
    # fail the guard check.
    '--tune=enemy_husk/attack/force_distance=0.4',
    # Low Sweep ready again by the bot's second ability press, which then uses it
    # again (see World._bot_ability_button): more chances to knock a Husk back.
    '--tune=weapon_spear/ability_low_sweep/cooldown=0.6',
    # Bot fights are luck: these give the bleed and Husk-knockback checks a source
    # in every run (Husk swings bleed the bots; Broadsword heavies push Husks).
    '--tune=enemy_husk/attack/applies_status=bleed',
    '--tune=weapon_broadsword/heavy/force_distance=0.4',
    '--tune=weapon_war_hammer/heavy/force_distance=0.4',
    '--tune=weapon_dual_talons/heavy/force_distance=0.4',
    # Every Fighter weapon's heavy pushes, so the Husk check doesn't hang on
    # which weapon was out when a heavy landed on a Husk.
    '--tune=weapon_spear/heavy/force_distance=0.4',
    '--tune=weapon_dual_axes/heavy/force_distance=0.4',
    '--tune=weapon_throwing_knives/heavy/force_distance=0.4',
    '--tune=weapon_great_staff/heavy/force_distance=0.4',
    '--tune=weapon_gauntlet/heavy/force_distance=0.4',
    '--tune=weapon_dual_shortstaffs/heavy/force_distance=0.4',
    '--tune=weapon_longstaff/heavy/force_distance=0.4',
    # The Paladin's own statuses on Husks (Smite, Sanctified Ground) depend on
    # its focus cycle, so its Shortstaffs heavy marks Exposed in this test.
    '--tune=weapon_dual_shortstaffs/heavy/applies_status=exposed',
    '--tune=wings_fighter/ability_diving_strike/force_distance=0.5',
    # More throws per run (each weapon is out for about one cycle), so a
    # projectile hit doesn't hang on one or two throws.
    '--tune=weapon_spear/ability_javelin_cast/cooldown=2.0',
    '--tune=weapon_dual_axes/ability_boomerang_axe/cooldown=2.0',
    '--tune=weapon_war_hammer/ability_shockwave/cooldown=2.0',
    # Earthshaker (the bots learn the War Hammer capstones before its cycle)
    # sends its aftershock on every heavy instead of every 3rd: a bot swings
    # one heavy per attack turn. Counted in "SUMMARY juggernaut aftershocks=",
    # not checked.
    '--tune=mastery_war_hammer/node_earthshaker/amount=1',
    # Skewer taunts instead of rooting, so taunts on Husks happen (nothing
    # applies them in the real data yet). Counted in "SUMMARY enemies taunts=",
    # not checked: it depends on the bot's Spear turn landing on a Husk.
    '--tune=weapon_spear/ability_skewer/applies_status=taunted',
    # Hold the Line (the bots learn the Spear capstones on its cycle) pokes only
    # what steps into reach while they block; the bots already stand inside the
    # real 2.6 m reach when their guard goes up, so a long reach gives the poke
    # path (line_pokes= in the abilities summary) a chance to run. No check.
    '--tune=weapon_spear/ability_line_poke/range=6.0',
    # Mage: Sapped lasts 30 s instead of 6, so a bot's light or heavy usually
    # lands on a sapped Husk and heals it (counted in "SUMMARY mage mark_heals=",
    # not checked).
    '--tune=status_effects/status_sapped/duration=30.0',
    # A 1 s Rebirth (5 s in the real data) keeps a reborn bot in the fight, so
    # the other checks still get their hits, blocks and deaths.
    '--tune=ember/rebirth/duration=1.0',
    # A 1.5 s Shield Wall (8 s in the real data): the bots plant it between
    # themselves and the Husks, and a long one kept Husks off them often
    # enough to fail the force check. Still placed (SUMMARY zones walls=).
    '--tune=zones/zone_shield_wall/duration=1.5',
    # Every Husk kill drops something for each bot that damaged it (60% in the
    # real data), so the loot check doesn't hang on a few rolls.
    '--tune=loot/table_husk/drop_chance=1.0',
    # Short gathers (2.5 / 1.5 s in the real data): the bot gathers right after
    # joining (the nearest node), then once a cycle while circling, and must be
    # done before its swap, dodges and respec.
    '--tune=gathering/node_ore/gather_time=0.3',
    '--tune=gathering/node_wood/gather_time=0.3',
    '--tune=gathering/node_fiber/gather_time=0.3',
    # Cheap, short refining (3-4 raw -> 1 refined, 2 s in the real data): once
    # it has gathered, the bot walks to the Forge (far from the Husk camp) as its
    # circling starts (from the second cycle; the second bot a cycle after the
    # first), and refines all it can with the panel open
    # (CraftingSystem.bot_trip), then pushes the training dummy next to it.
    '--tune=recipes/recipe_rustvein_ingot/inputs={\"rustvein_ore\":1}',
    '--tune=recipes/recipe_pine_plank/inputs={\"pine_log\":1}',
    '--tune=recipes/recipe_thistle_linen/inputs={\"thistle_fiber\":1}',
    '--tune=recipes/recipe_rustvein_ingot/craft_time=0.15',
    '--tune=recipes/recipe_pine_plank/craft_time=0.15',
    '--tune=recipes/recipe_thistle_linen/craft_time=0.15',
    # ...and only armor, which every class can wear, so the gear check (the bots
    # equip what they pick up) doesn't hang on class-locked drops.
    # No spaces, and quotes escaped as \": Start-Process joins the arguments into
    # one command line, and a bare quote or space there turned this into {}.
    '--tune=loot/table_husk/items={\"padded_cap\":1,\"padded_jerkin\":1,\"padded_leggings\":1}')

# Gear perks (data/perks.cfg): every drop rolls one, so the bots wear perks
# (SUMMARY perks counts what goes off; no checks).
$tune += '--tune=perks/roll/common=1.0'
$tune += '--tune=perks/roll/rare=1.0'
$tune += '--tune=perks/roll/epic=1.0'
# Recall (World/Recall): a 0.5 s cast (8 s in the real data), so the restart
# phase's bot (--bot-recall: it recalls first thing after joining, standing
# still) reaches the test map's town before the Husks reach it.
$tune += '--tune=recall/recall/cast_time=0.5'
# Trade (World/Trade): the bots trade one resource each once both have
# gathered (the lower peer id asks). They fight all run and wander the map,
# so the range covers the whole test map and combat doesn't block it (6 m and
# out of combat only in the real data).
$tune += '--tune=trade/trade/range=100.0'
$tune += '--tune=trade/trade/out_of_combat=false'
# Saves (World/Saves): everyone online every 8 s (60 s in the real data), so
# periodic saves happen within the run too.
$tune += '--tune=saving/save/interval=8.0'
# Every class's own base health (data/class_<id>.cfg) at the low 150 above too.
foreach ($classFile in @('fighter', 'juggernaut', 'assassin', 'ranger', 'mage', 'paladin')) {
    $tune += "--tune=class_$classFile/class/base_health=150.0"
}
# Progression: every tree at its full points (the bots respec into capstones),
# and XP curves 20x cheaper so the bots level up within the run (kills and
# gathers) and the restart check covers a saved level.
$tune += '--tune=testing/progression/full_points=true'
$tune += '--tune=progression/character/xp_base=20.0'
$tune += '--tune=progression/weapon_mastery/xp_base=10.0'

$botFlags = @('--bot', '--verbose', '--quit-from-join', "--class=$Class")
if ($Party) { $botFlags += '--bot-party' }
# The first bot plays a fixed account and character, so the restart check below
# can log it in again; the others get their peer-id names.
$keeperFlags = @('--account=smoke_keeper', '--character=Keeper')

# A fresh database file (relative: no space in the argument): each bot makes
# its account and character by itself; the restart check reopens it.
$dbArg = '--db=build/smoke/restart.db'
Remove-Item (Join-Path $logDir 'restart.db*') -ErrorAction SilentlyContinue
# --quit-grace: a client that started late (more -Bots than cores: each one
# takes seconds to boot, and counts its --quit-after from joining) still quits on
# its own time, printing its summary and saved as it leaves, before the server
# stops (Main._wait_for_players_to_leave).
$server = Start-Godot 'server' (@('--server', '--verbose', "--port=$Port", $dbArg, "--quit-after=$($Seconds + 2)", '--quit-grace=25') + $tune)
Start-Sleep -Seconds 1
$clientNames = @(1..$Bots | ForEach-Object { "client$_" })
$clients = @($clientNames | ForEach-Object {
    $extra = if ($_ -eq 'client1') { $keeperFlags } else { @() }
    Start-Godot $_ ($botFlags + $extra + @("--address=127.0.0.1:$Port", "--quit-after=$Seconds") + $tune)
})
# A script that fails to parse leaves the game running without --quit-after, so
# don't wait forever: anything still running well past its time is stopped.
$clients | ForEach-Object {
    # /T: the console exe runs the game as a child process.
    if (-not $_.WaitForExit(($Seconds + 30) * 1000)) { taskkill /T /F /PID $_.Id | Out-Null }
}
# The server quits on its own once the clients have gone, printing its summary.
if (-not $server.WaitForExit(10000)) { taskkill /T /F /PID $server.Id | Out-Null }

# Restart: a new server on the same database file and the first bot logging in
# again as Keeper, which must come back exactly as it was last saved (~18 s).
# This server quits while Keeper still plays, so the shutdown save runs too.
$restartServer = Start-Godot 'server_restart' (@('--server', '--verbose', "--port=$Port", $dbArg, '--quit-after=14') + $tune)
Start-Sleep -Seconds 1
# It also recalls to town as soon as it has joined, then (2 s in, standing
# still) goes back to character select and plays Keeper again (both checked below).
$restartClient = Start-Godot 'client_restart' (@('--bot', '--bot-recall', '--bot-reselect=2', '--verbose', "--class=$Class") + $keeperFlags + @("--address=127.0.0.1:$Port", '--quit-after=16') + $tune)
# A client on other code (it claims another version): the server must refuse
# it with a message (VersionCheck) and never let it log in.
$mismatchClient = Start-Godot 'client_mismatch' (@('--bot', '--verbose', '--fake-version=smoke-old-build', '--account=smoke_mismatch') + @("--address=127.0.0.1:$Port", '--quit-after=4') + $tune)
if (-not $restartClient.WaitForExit(36000)) { taskkill /T /F /PID $restartClient.Id | Out-Null }
if (-not $mismatchClient.WaitForExit(20000)) { taskkill /T /F /PID $mismatchClient.Id | Out-Null }
if (-not $restartServer.WaitForExit(10000)) { taskkill /T /F /PID $restartServer.Id | Out-Null }

$failed = $false
# Code versions (VersionCheck): every bot on the server's code was let in, and
# the restart phase's client claiming another version was turned away with
# the message, before logging in.
$versionSummary = Select-String -Path (Join-Path $logDir 'server.log') -Pattern '^SUMMARY version code=\w+ accepted=(\d+) refused=(\d+) timed_out=(\d+)'
$restartVersion = Select-String -Path (Join-Path $logDir 'server_restart.log') -Pattern '^SUMMARY version code=\w+ accepted=(\d+) refused=(\d+) timed_out=(\d+)'
$mismatchRefused = Select-String -Path (Join-Path $logDir 'client_mismatch.log') -Pattern '^\[client\] refused by the server: version smoke-old-build' -Quiet
if (-not $versionSummary -or [int]$versionSummary.Matches[0].Groups[1].Value -lt $Bots `
        -or [int]$versionSummary.Matches[0].Groups[2].Value -ne 0 -or [int]$versionSummary.Matches[0].Groups[3].Value -ne 0) {
    Write-Host "FAIL version: not every bot was let in on the server's code ($($versionSummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif (-not $restartVersion -or [int]$restartVersion.Matches[0].Groups[1].Value -lt 1 `
        -or [int]$restartVersion.Matches[0].Groups[2].Value -ne 1 -or -not $mismatchRefused) {
    Write-Host "FAIL version: the client on other code wasn't refused with a message ($($restartVersion.Line); client message: $mismatchRefused)" -ForegroundColor Red
    $failed = $true
} else {
    Write-Host "PASS version: $($versionSummary.Line); restart: $($restartVersion.Line)" -ForegroundColor Green
}
# Every bot logged in: made its account (a hashed password), made a character
# and chose it (AccountService). refused= counts each bot's first login try,
# made before its account exists.
$accountSummary = Select-String -Path (Join-Path $logDir 'server.log') -Pattern '^SUMMARY accounts logins=(\d+) accounts_created=(\d+) characters_created=(\d+) plays=(\d+) refused=(\d+)'
if (-not $accountSummary -or [int]$accountSummary.Matches[0].Groups[4].Value -lt $Bots `
        -or [int]$accountSummary.Matches[0].Groups[2].Value -lt $Bots -or [int]$accountSummary.Matches[0].Groups[3].Value -lt $Bots) {
    Write-Host "FAIL accounts: not every bot made an account and a character and played ($($accountSummary.Line))" -ForegroundColor Red
    $failed = $true
} else {
    Write-Host "PASS accounts: $($accountSummary.Line)" -ForegroundColor Green
}
# The bots fight (Husks when near, else each other) for the first 4 s of every 8 (then use abilities for 2 s);
# the server must resolve real hits. A hit on a guard comes from the bots' duel
# (World.BOT_DUEL_START: 3-5.8 s after launch, before the Husks arrive, the
# first heavies, then taps lights, into the other's raised guard), and from
# Husk swings in the ability phase. Deaths: the duel ends with the first bot
# killing the other twice, a Rebirth (its first death) then a respawn.
$serverSummary = Select-String -Path (Join-Path $logDir 'server.log') -Pattern '^SUMMARY server .*hits=(\d+) deaths=(\d+) respawns=(\d+) blocks=(\d+) guard_breaks=(\d+)'
$enemySummary = Select-String -Path (Join-Path $logDir 'server.log') -Pattern '^SUMMARY enemies count=(\d+) enemy_hits=(\d+) enemy_damaged=(\d+) enemy_kills=(\d+)'
$partySummary = Select-String -Path (Join-Path $logDir 'server.log') -Pattern '^SUMMARY party formed=(\d+) parties=(\d+) pvp_hits=(\d+) ally_hits_ignored=(\d+)'
if ($Party) {
    # Party members can't hurt each other: no bot-on-bot hits at all (not even
    # evades or blocks), so the bots' deaths/blocks checks below don't apply.
    if (-not $partySummary -or [int]$partySummary.Matches[0].Groups[1].Value -lt 1) {
        Write-Host "FAIL party: no party formed on the server ($($partySummary.Line))" -ForegroundColor Red
        $failed = $true
    } elseif ([int]$partySummary.Matches[0].Groups[3].Value -ne 0) {
        Write-Host "FAIL party: party members hit each other ($($partySummary.Line))" -ForegroundColor Red
        $failed = $true
    } elseif ([int]$partySummary.Matches[0].Groups[4].Value -lt 1) {
        # The bots still swing at each other when no Husk is near; those swings
        # must reach the server's ally check (and be ignored there).
        Write-Host "FAIL party: no swing between allies reached the ally check ($($partySummary.Line))" -ForegroundColor Red
        $failed = $true
    } else {
        Write-Host "PASS party: $($partySummary.Line)" -ForegroundColor Green
    }
} elseif (-not $serverSummary -or [int]$serverSummary.Matches[0].Groups[1].Value -lt 1) {
    Write-Host "FAIL server: no hits resolved ($($serverSummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif ([int]$serverSummary.Matches[0].Groups[2].Value -lt 1 -or [int]$serverSummary.Matches[0].Groups[3].Value -lt 1) {
    Write-Host "FAIL server: no death and respawn ($($serverSummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif ([int]$serverSummary.Matches[0].Groups[4].Value + [int]$serverSummary.Matches[0].Groups[5].Value -lt 1) {
    Write-Host "FAIL server: no hit landed on a guard ($($serverSummary.Line))" -ForegroundColor Red
    $failed = $true
} else {
    Write-Host "PASS server: $($serverSummary.Line)" -ForegroundColor Green
}
# Husks notice the bots from 40 m (via --tune), so they must fight both ways.
if (-not $enemySummary -or [int]$enemySummary.Matches[0].Groups[1].Value -lt 1) {
    Write-Host "FAIL enemies: none spawned ($($enemySummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif ([int]$enemySummary.Matches[0].Groups[2].Value -lt 1 -or [int]$enemySummary.Matches[0].Groups[3].Value -lt 1) {
    Write-Host "FAIL enemies: Husks and bots didn't both land hits ($($enemySummary.Line))" -ForegroundColor Red
    $failed = $true
} else {
    Write-Host "PASS enemies: $($enemySummary.Line)" -ForegroundColor Green
}
# Every enemy kind placed on the map spawned (the camps: build order 5.1). The
# bots never visit the camps; the Seers come to them (aggro tuned up above), so
# enemy projectiles are checked too.
$kindSummary = Select-String -Path (Join-Path $logDir 'server.log') -Pattern '^SUMMARY enemy_kinds spawned=(\S+)'
$missingKinds = @('husk', 'dummy', 'thorn', 'seer', 'crag', 'warden') | Where-Object {
    -not ($kindSummary -and $kindSummary.Matches[0].Groups[1].Value -match "(^|,)${_}:[1-9]") }
if ($missingKinds) {
    Write-Host "FAIL enemy kinds: never spawned: $($missingKinds -join ', ') ($($kindSummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif ($kindSummary.Line -notmatch ' enemy_projectiles=([1-9]\d*)') {
    Write-Host "FAIL enemy kinds: no Cinder Seer threw a projectile ($($kindSummary.Line))" -ForegroundColor Red
    $failed = $true
} else {
    Write-Host "PASS enemy kinds: $($kindSummary.Line)" -ForegroundColor Green
}
# The bots use abilities (on each other or Husks), swap weapons and respec once a cycle.
$abilitySummary = Select-String -Path (Join-Path $logDir 'server.log') -Pattern '^SUMMARY abilities uses=(\d+) ability_hits=(\d+) parries=(\d+) swaps=(\d+) builds=(\d+)'
if (-not $abilitySummary) {
    Write-Host "FAIL abilities: no summary" -ForegroundColor Red
    $failed = $true
} elseif ([int]$abilitySummary.Matches[0].Groups[1].Value -lt 2 -or [int]$abilitySummary.Matches[0].Groups[2].Value -lt 1) {
    Write-Host "FAIL abilities: too few ability uses or no ability hits ($($abilitySummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif ([int]$abilitySummary.Matches[0].Groups[4].Value -lt 2) {
    Write-Host "FAIL abilities: too few weapon swaps ($($abilitySummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif ([int]$abilitySummary.Matches[0].Groups[5].Value -lt 1) {
    Write-Host "FAIL abilities: no build change accepted ($($abilitySummary.Line))" -ForegroundColor Red
    $failed = $true
} else {
    Write-Host "PASS abilities: $($abilitySummary.Line)" -ForegroundColor Green
}
# Statuses: the bots slot their status abilities (Opening Strike, Bloodlust,
# Rampage, Shield Wall, Skewer, Perforate; Javelin Cast slows),
# so the server must apply statuses (some on Husks) and deal bleed
# damage. Allies must never debuff each other.
$statusSummary = Select-String -Path (Join-Path $logDir 'server.log') -Pattern '^SUMMARY statuses applied=(\d+) on_enemies=(\d+) self_buffs=(\d+) dot_ticks=(\d+) dot_damage=(\d+) ally_refused=(\d+) ally_applied=(\d+)'
if (-not $statusSummary) {
    Write-Host "FAIL statuses: no summary" -ForegroundColor Red
    $failed = $true
} elseif ([int]$statusSummary.Matches[0].Groups[6].Value -ne 0 -or [int]$statusSummary.Matches[0].Groups[7].Value -ne 0) {
    Write-Host "FAIL statuses: a debuff was tried or applied between allies ($($statusSummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif (-not $Party -and [int]$statusSummary.Matches[0].Groups[1].Value -lt 1) {
    Write-Host "FAIL statuses: none applied ($($statusSummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif (-not $Party -and [int]$statusSummary.Matches[0].Groups[2].Value -lt 1) {
    Write-Host "FAIL statuses: none applied to a Husk ($($statusSummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif (-not $Party -and [int]$statusSummary.Matches[0].Groups[4].Value -lt 1) {
    Write-Host "FAIL statuses: no bleed damage ticked ($($statusSummary.Line))" -ForegroundColor Red
    $failed = $true
} else {
    Write-Host "PASS statuses: $($statusSummary.Line)" -ForegroundColor Green
}
# Forced movement and the Spear (the bots equip it after the first cycle and use
# its abilities). Players: the duel's guard break, and Husk swings (each bot keeps
# its guard down against Husks until a Husk's hit has moved it and a bleed has ticked on it,
# World._bot_invites_husk_hit). Enemies: heavies and Low Sweep on Husks, and each
# bot pushes the training dummy after its first craft (World._bot_dummy_input).
# In a party, no bot may move the other.
$forceSummary = Select-String -Path (Join-Path $logDir 'server.log') -Pattern '^SUMMARY force players=(\d+) pvp=(\d+) enemies=(\d+) launches=(\d+)'
$weaponSummary = Select-String -Path (Join-Path $logDir 'server.log') -Pattern '^SUMMARY ability_uses_by_weapon'
if (-not $forceSummary) {
    Write-Host "FAIL force: no summary" -ForegroundColor Red
    $failed = $true
} elseif ([int]$forceSummary.Matches[0].Groups[1].Value -lt 1) {
    Write-Host "FAIL force: no player was moved by force ($($forceSummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif ([int]$forceSummary.Matches[0].Groups[3].Value -lt 1) {
    Write-Host "FAIL force: no enemy (Husk or the training dummy) was moved by force ($($forceSummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif ($Party -and [int]$forceSummary.Matches[0].Groups[2].Value -ne 0) {
    Write-Host "FAIL force: party members moved each other ($($forceSummary.Line))" -ForegroundColor Red
    $failed = $true
} else {
    Write-Host "PASS force: $($forceSummary.Line)" -ForegroundColor Green
}
# Every weapon of the class gets a focus cycle, so each one's abilities must be
# used at least once (weapons from data/class_<Class>.cfg).
$classWeapons = [regex]::Matches(
    (Select-String -Path (Join-Path $ProjectRoot "data\class_$Class.cfg") -Pattern '^weapons=').Line,
    '"([^"]+)"') | ForEach-Object { $_.Groups[1].Value }
$unused = @($classWeapons | Where-Object {
    -not ($weaponSummary -and $weaponSummary.Line -match " $_=([1-9]\d*)") })
if (-not $weaponSummary -or $unused.Count -gt 0) {
    Write-Host "FAIL weapons: no ability used with $($unused -join ', ') ($($weaponSummary.Line))" -ForegroundColor Red
    $failed = $true
} else {
    Write-Host "PASS weapons: $($weaponSummary.Line)" -ForegroundColor Green
}
# Ember, Wings and Rebirth: the bots gain Ember by fighting, use Wing abilities
# (keeping 50 Ember for a Rebirth while one is ready), and their first death
# with 50+ Ember is a Rebirth, not a respawn.
$emberSummary = Select-String -Path (Join-Path $logDir 'server.log') -Pattern '^SUMMARY ember gained=(\d+) spent=(\d+) wing_uses=(\d+) rebirths_started=(\d+) rebirths=(\d+)'
if (-not $emberSummary) {
    Write-Host "FAIL ember: no summary" -ForegroundColor Red
    $failed = $true
} elseif ([int]$emberSummary.Matches[0].Groups[1].Value -lt 1) {
    Write-Host "FAIL ember: no Ember gained ($($emberSummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif ([int]$emberSummary.Matches[0].Groups[2].Value -lt 1 -or [int]$emberSummary.Matches[0].Groups[3].Value -lt 1) {
    Write-Host "FAIL ember: no Wing ability used / Ember spent ($($emberSummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif ([int]$emberSummary.Matches[0].Groups[5].Value -lt 1) {
    Write-Host "FAIL ember: no Rebirth ($($emberSummary.Line))" -ForegroundColor Red
    $failed = $true
} else {
    Write-Host "PASS ember: $($emberSummary.Line)" -ForegroundColor Green
}
# Projectiles: the bots throw Javelin Cast (Spear) and Boomerang Axe (Dual Axes)
# at range (and in the ability phase); at least one must hit a player or a
# Husk, and party members' projectiles must never hit each other.
$projSummary = Select-String -Path (Join-Path $logDir 'server.log') -Pattern '^SUMMARY projectiles fired=(\d+) hits=(\d+) on_players=(\d+) on_enemies=(\d+) ally_hits=(\d+) ally_ignored=(\d+)'
# A class whose weapons throw nothing (the Paladin) skips this check.
$throws = @($classWeapons | Where-Object {
    Select-String -Path (Join-Path $ProjectRoot "data\weapon_$_.cfg") -Pattern '^projectile=' -Quiet })
if ($throws.Count -eq 0) {
    Write-Host "SKIP projectiles: no $Class weapon throws anything" -ForegroundColor Yellow
} elseif (-not $projSummary) {
    Write-Host "FAIL projectiles: no summary" -ForegroundColor Red
    $failed = $true
} elseif ([int]$projSummary.Matches[0].Groups[1].Value -lt 1) {
    Write-Host "FAIL projectiles: none fired ($($projSummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif ([int]$projSummary.Matches[0].Groups[2].Value -lt 1) {
    Write-Host "FAIL projectiles: none hit a player or a Husk ($($projSummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif ([int]$projSummary.Matches[0].Groups[5].Value -ne 0) {
    Write-Host "FAIL projectiles: a projectile hit an ally ($($projSummary.Line))" -ForegroundColor Red
    $failed = $true
} else {
    Write-Host "PASS projectiles: $($projSummary.Line)" -ForegroundColor Green
}
# Loot: Husks die in every run (party or not) and each bot that damaged one gets
# its own drop; the bots fight next to their kills and pick up what lands in reach
# (LootSystem's bot), so at least one pickup must reach an inventory.
$lootSummary = Select-String -Path (Join-Path $logDir 'server.log') -Pattern '^SUMMARY loot kills_rolled=(\d+) drops=(\d+) items_dropped=(\d+) pickups=(\d+) items_picked=(\d+)'
if (-not $lootSummary) {
    Write-Host "FAIL loot: no summary" -ForegroundColor Red
    $failed = $true
} elseif ([int]$lootSummary.Matches[0].Groups[2].Value -lt 1) {
    Write-Host "FAIL loot: no Husk dropped loot ($($lootSummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif ([int]$lootSummary.Matches[0].Groups[5].Value -lt 1) {
    Write-Host "FAIL loot: nothing was picked up ($($lootSummary.Line))" -ForegroundColor Red
    $failed = $true
} else {
    Write-Host "PASS loot: $($lootSummary.Line)" -ForegroundColor Green
}
# Gear: the bots put on armor and Wing Enhancements they pick up (twice a cycle,
# see LootSystem._bot_equip), so at least one equip must finish on the server.
$gearSummary = Select-String -Path (Join-Path $logDir 'server.log') -Pattern '^SUMMARY gear equips=(\d+)'
if (-not $gearSummary -or [int]$gearSummary.Matches[0].Groups[1].Value -lt 1) {
    Write-Host "FAIL gear: nothing was equipped ($($gearSummary.Line))" -ForegroundColor Red
    $failed = $true
} else {
    Write-Host "PASS gear: $($gearSummary.Line)" -ForegroundColor Green
}
# Gathering: the bots walk to a node within 8 m as their circling starts and
# gather it (GatheringSystem.bot_move), so at least one gather must put
# resources in a bag.
$gatherSummary = Select-String -Path (Join-Path $logDir 'server.log') -Pattern '^SUMMARY gathering gathers=(\d+) resources=(\d+)'
if (-not $gatherSummary) {
    Write-Host "FAIL gathering: no summary" -ForegroundColor Red
    $failed = $true
} elseif ([int]$gatherSummary.Matches[0].Groups[1].Value -lt 1 -or [int]$gatherSummary.Matches[0].Groups[2].Value -lt 1) {
    Write-Host "FAIL gathering: nothing was gathered ($($gatherSummary.Line))" -ForegroundColor Red
    $failed = $true
} else {
    Write-Host "PASS gathering: $($gatherSummary.Line)" -ForegroundColor Green
}
# Tradeskills: every gather grants XP (World wires Gathering.gathered to
# TradeskillSystem.on_gathered), so a gather means XP was granted, and the
# owner was sent its "+N Mining XP" feed line (xp_lines=).
$skillSummary = Select-String -Path (Join-Path $logDir 'server.log') -Pattern '^SUMMARY tradeskills .*xp_granted=(\d+) .*xp_lines=(\d+)'
if ($gatherSummary -and [int]$gatherSummary.Matches[0].Groups[1].Value -ge 1) {
    if (-not $skillSummary -or [int]$skillSummary.Matches[0].Groups[1].Value -lt 1) {
        Write-Host "FAIL tradeskills: gathers but no XP ($($skillSummary.Line))" -ForegroundColor Red
        $failed = $true
    } elseif ([int]$skillSummary.Matches[0].Groups[2].Value -lt 1) {
        Write-Host "FAIL tradeskills: XP but no XP feed lines ($($skillSummary.Line))" -ForegroundColor Red
        $failed = $true
    } else {
        Write-Host "PASS tradeskills: $($skillSummary.Line)" -ForegroundColor Green
    }
}
# Crafting: after a gather, a bot walks to the Forge and refines with the panel
# open (CraftingSystem.bot_trip; 1 raw -> 1 refined with the tuning above), and
# every craft grants its refining skill XP (TradeskillSystem.on_crafted: craft_xp=).
# cancelled= / moved_cancels= / cancel_requests= aren't checked (a hit at the
# Forge can cancel; the bot asks again).
$craftSummary = Select-String -Path (Join-Path $logDir 'server.log') -Pattern '^SUMMARY crafting crafts=(\d+) items_made=(\d+)'
$craftXp = Select-String -Path (Join-Path $logDir 'server.log') -Pattern '^SUMMARY tradeskills .*crafts=(\d+) craft_xp=(\d+)'
if (-not $craftSummary) {
    Write-Host "FAIL crafting: no summary" -ForegroundColor Red
    $failed = $true
} elseif ([int]$craftSummary.Matches[0].Groups[1].Value -lt 1 -or [int]$craftSummary.Matches[0].Groups[2].Value -lt 1) {
    Write-Host "FAIL crafting: nothing was crafted ($($craftSummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif (-not $craftXp -or [int]$craftXp.Matches[0].Groups[2].Value -lt 1) {
    Write-Host "FAIL crafting: crafts but no refining XP ($($craftXp.Line))" -ForegroundColor Red
    $failed = $true
} else {
    Write-Host "PASS crafting: $($craftSummary.Line)" -ForegroundColor Green
}
# Saving (World/Saves): every bot's character was loaded on join, written soon
# after changes (pickups, gathers, respecs), periodically and as it left, and
# nothing failed.
$saveSummary = Select-String -Path (Join-Path $logDir 'server.log') -Pattern '^SUMMARY saves loads=(\d+) writes=(\d+) periodic=(\d+) change=(\d+) leave=(\d+) shutdown=(\d+) failed=(\d+)'
if (-not $saveSummary) {
    Write-Host "FAIL saves: no summary" -ForegroundColor Red
    $failed = $true
} elseif ([int]$saveSummary.Matches[0].Groups[1].Value -lt $Bots -or [int]$saveSummary.Matches[0].Groups[5].Value -lt $Bots) {
    Write-Host "FAIL saves: not every bot was loaded and saved as it left ($($saveSummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif ([int]$saveSummary.Matches[0].Groups[3].Value -lt 1 -or [int]$saveSummary.Matches[0].Groups[4].Value -lt 1) {
    Write-Host "FAIL saves: no periodic or no after-change save ($($saveSummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif ([int]$saveSummary.Matches[0].Groups[7].Value -ne 0) {
    Write-Host "FAIL saves: a save failed ($($saveSummary.Line))" -ForegroundColor Red
    $failed = $true
} else {
    Write-Host "PASS saves: $($saveSummary.Line)" -ForegroundColor Green
}
# Progression (World/Progression): Husk kills gave every contributor character
# and weapon mastery XP (kills_credited=, mastery_xp_granted=), gathers gave
# character XP, someone levelled up, and the owners were sent "+N XP" lines.
$progressSummary = Select-String -Path (Join-Path $logDir 'server.log') -Pattern '^SUMMARY progression .*kills_credited=(\d+) gathers=(\d+) xp_granted=(\d+) mastery_xp_granted=(\d+) level_ups=(\d+) mastery_level_ups=(\d+) xp_lines=(\d+)'
if (-not $progressSummary) {
    Write-Host "FAIL progression: no summary" -ForegroundColor Red
    $failed = $true
} elseif ([int]$progressSummary.Matches[0].Groups[1].Value -lt 1 -or [int]$progressSummary.Matches[0].Groups[4].Value -lt 1) {
    Write-Host "FAIL progression: no kill XP or no mastery XP ($($progressSummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif ([int]$progressSummary.Matches[0].Groups[5].Value -lt 1 -or [int]$progressSummary.Matches[0].Groups[7].Value -lt 1) {
    Write-Host "FAIL progression: nobody levelled up or no XP feed lines ($($progressSummary.Line))" -ForegroundColor Red
    $failed = $true
} else {
    Write-Host "PASS progression: $($progressSummary.Line)" -ForegroundColor Green
}
# Restart: Keeper's last save before the first server stopped (bag, gear,
# tradeskills, levels and build, as a fingerprint; a level above 1) is what it came back with after the
# restart, logged in to the stored account and character (none made anew).
$lastSave = Select-String -Path (Join-Path $logDir 'server.log') -Pattern '^\[server\] saved Keeper \((leave|shutdown)\): (bag=(\d+).*) fp=(\w+)' | Select-Object -Last 1
$reloaded = Select-String -Path (Join-Path $logDir 'server_restart.log') -Pattern '^\[server\] loaded Keeper: (.*) fp=(\w+)' | Select-Object -First 1
$restartAccounts = Select-String -Path (Join-Path $logDir 'server_restart.log') -Pattern '^SUMMARY accounts logins=(\d+) accounts_created=(\d+) characters_created=(\d+) plays=(\d+)'
if (-not $lastSave -or -not $reloaded) {
    Write-Host "FAIL restart: no last save ($($lastSave.Line)) or no load after the restart ($($reloaded.Line))" -ForegroundColor Red
    $failed = $true
} elseif ([int]$lastSave.Matches[0].Groups[3].Value -lt 1) {
    Write-Host "FAIL restart: Keeper's bag was empty when saved, nothing to check ($($lastSave.Line))" -ForegroundColor Red
    $failed = $true
} elseif ($lastSave.Line -notmatch ' level=([2-9]|\d\d)') {
    Write-Host "FAIL restart: Keeper was still level 1 when saved, no level to check ($($lastSave.Line))" -ForegroundColor Red
    $failed = $true
} elseif ($lastSave.Matches[0].Groups[4].Value -ne $reloaded.Matches[0].Groups[2].Value) {
    Write-Host "FAIL restart: Keeper came back different. Saved: $($lastSave.Matches[0].Groups[2].Value) fp=$($lastSave.Matches[0].Groups[4].Value); loaded: $($reloaded.Line)" -ForegroundColor Red
    $failed = $true
} elseif (-not $restartAccounts -or [int]$restartAccounts.Matches[0].Groups[2].Value -ne 0 `
        -or [int]$restartAccounts.Matches[0].Groups[3].Value -ne 0 -or [int]$restartAccounts.Matches[0].Groups[4].Value -lt 1) {
    Write-Host "FAIL restart: Keeper didn't log in to its stored account and character ($($restartAccounts.Line))" -ForegroundColor Red
    $failed = $true
} elseif (-not (Select-String -Path (Join-Path $logDir 'server_restart.log') -Pattern '^SUMMARY saves .*shutdown=[1-9]' -Quiet)) {
    Write-Host "FAIL restart: the second server didn't save Keeper as it shut down" -ForegroundColor Red
    $failed = $true
} else {
    Write-Host "PASS restart: Keeper came back with $($reloaded.Matches[0].Groups[1].Value) fp=$($reloaded.Matches[0].Groups[2].Value)" -ForegroundColor Green
}
# Character select (AccountService._request_leave_world): the restart bot left
# the world staying logged in (saved as it left), chose Keeper again without a
# new login, and came back exactly as that save.
$leaveSave = Select-String -Path (Join-Path $logDir 'server_restart.log') -Pattern '^\[server\] saved Keeper \(leave\): .* fp=(\w+)' | Select-Object -First 1
$reloadedAfter = Select-String -Path (Join-Path $logDir 'server_restart.log') -Pattern '^\[server\] loaded Keeper: (.*) fp=(\w+)' | Select-Object -Skip 1 -First 1
$leaveAccounts = Select-String -Path (Join-Path $logDir 'server_restart.log') -Pattern '^SUMMARY accounts logins=(\d+) .*plays=(\d+) .*world_leaves=(\d+)'
if (-not $leaveAccounts -or [int]$leaveAccounts.Matches[0].Groups[3].Value -lt 1 `
        -or [int]$leaveAccounts.Matches[0].Groups[1].Value -ne 1 -or [int]$leaveAccounts.Matches[0].Groups[2].Value -lt 2) {
    Write-Host "FAIL character select: the restart bot didn't leave the world and play again on one login ($($leaveAccounts.Line)); see build\smoke\client_restart.log" -ForegroundColor Red
    $failed = $true
} elseif (-not $leaveSave -or -not $reloadedAfter -or $leaveSave.Matches[0].Groups[1].Value -ne $reloadedAfter.Matches[0].Groups[2].Value) {
    Write-Host "FAIL character select: Keeper didn't come back as saved when it left ($($leaveSave.Line); $($reloadedAfter.Line))" -ForegroundColor Red
    $failed = $true
} else {
    Write-Host "PASS character select: $($leaveAccounts.Line)" -ForegroundColor Green
}
# Trade (World/Trade): the bots traded a resource with each other (both
# offered, both confirmed, the server swapped the bags).
$tradeSummary = Select-String -Path (Join-Path $logDir 'server.log') -Pattern '^SUMMARY trade requested=(\d+) completed=(\d+) cancelled=(\d+) items_moved=(\d+)'
if (-not $tradeSummary -or [int]$tradeSummary.Matches[0].Groups[2].Value -lt 1) {
    Write-Host "FAIL trade: no trade completed ($($tradeSummary.Line)); see '[server] trade' lines in build\smoke\server.log" -ForegroundColor Red
    $failed = $true
} else {
    Write-Host "PASS trade: $($tradeSummary.Line)" -ForegroundColor Green
}
# Recall (World/Recall): the restart phase's bot recalled to the test map's
# town once it had joined (out of combat, standing still for the cast), was
# moved there, and its prediction took the move without a correction. An input
# the server never simulated (a full queue after a hitch, or lost: it logs both)
# isn't a prediction error, so each one accounts for one correction.
$recallSummary = Select-String -Path (Join-Path $logDir 'server_restart.log') -Pattern '^SUMMARY recall requests=(\d+) started=(\d+) cancelled=(\d+) done=(\d+)'
$recallCorrections = Select-String -Path (Join-Path $logDir 'client_restart.log') -Pattern 'unexpected correction'
$droppedInputs = 0
Select-String -Path (Join-Path $logDir 'server_restart.log') -Pattern 'input queue full, dropped input|inputs (\d+)-(\d+) never arrived' | ForEach-Object {
    $lost = $_.Matches[0].Groups
    $droppedInputs += if ($lost[1].Success) { [int]$lost[2].Value - [int]$lost[1].Value + 1 } else { 1 }
}
if (-not $recallSummary -or [int]$recallSummary.Matches[0].Groups[4].Value -lt 1) {
    Write-Host "FAIL recall: the restart bot's recall didn't finish ($($recallSummary.Line)); see '[server] recall' lines in build\smoke\server_restart.log" -ForegroundColor Red
    $failed = $true
} elseif (@($recallCorrections).Count -gt $droppedInputs) {
    Write-Host "FAIL recall: the restart bot's prediction disagreed with the server ($(@($recallCorrections).Count) unexpected corrections, $droppedInputs inputs dropped, in build\smoke\client_restart.log)" -ForegroundColor Red
    $failed = $true
} else {
    Write-Host "PASS recall: $($recallSummary.Line)" -ForegroundColor Green
}
# Snapshots (World._broadcast_snapshot, NetCodec) must fit in one ENet packet
# (1392 bytes, less about 30 for the RPC's own header): a bigger unreliable
# packet is split, and losing any piece loses the whole snapshot.
$netSummary = Select-String -Path (Join-Path $logDir 'server.log') -Pattern '^SUMMARY net snapshots_sent=(\d+) bytes_avg=(\d+) bytes_max=(\d+)'
$snapshotBudget = 1360
if (-not $netSummary -or [int]$netSummary.Matches[0].Groups[1].Value -lt 1) {
    Write-Host "FAIL net: no snapshots sent ($($netSummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif ([int]$netSummary.Matches[0].Groups[3].Value -gt $snapshotBudget) {
    Write-Host "FAIL net: a snapshot was over $snapshotBudget bytes ($($netSummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif ($netSummary.Line -notmatch ' hidden_enemies=([1-9]\d*)') {
    # The far camps (24+ m from the spawn) are out of a bot's 20 m view there.
    Write-Host "FAIL net: interest management left no enemy out of a snapshot ($($netSummary.Line))" -ForegroundColor Red
    $failed = $true
} elseif ($netSummary.Line -notmatch ' events_sent=([1-9]\d*)') {
    # Hits, projectiles and zones go to the clients that can see them
    # (World.event_recipients); events_culled= counts what was left out.
    Write-Host "FAIL net: no reliable gameplay events sent ($($netSummary.Line))" -ForegroundColor Red
    $failed = $true
} else {
    Write-Host "PASS net: $($netSummary.Line)" -ForegroundColor Green
}
foreach ($name in $clientNames) {
    $summary = Select-String -Path (Join-Path $logDir "$name.log") -Pattern '^SUMMARY client=\d+ remote=\d+ moved=([\d.]+)'
    if (-not $summary) {
        Write-Host "FAIL ${name}: never saw another player" -ForegroundColor Red
        $failed = $true
    } elseif ([double]$summary.Matches[0].Groups[1].Value -lt 1.0) {
        Write-Host "FAIL ${name}: saw another player but it didn't move ($($summary.Line))" -ForegroundColor Red
        $failed = $true
    } else {
        Write-Host "PASS ${name}: $($summary.Line)" -ForegroundColor Green
    }
    # The bot dodges on the ground and in the air, and attacks. Prediction must match the server.
    $local = Select-String -Path (Join-Path $logDir "$name.log") -Pattern '^SUMMARY client=\d+ snapshots=\d+ corrections=(\d+) dodges=(\d+) air_dodges=(\d+) attacks=(\d+) hits_landed=\d+ abilities=(\d+) swaps=(\d+)'
    if (-not $local) {
        Write-Host "FAIL ${name}: no local player summary" -ForegroundColor Red
        $failed = $true
    } elseif ([int]$local.Matches[0].Groups[2].Value -lt 1 -or [int]$local.Matches[0].Groups[3].Value -lt 1) {
        Write-Host "FAIL ${name}: bot didn't dodge on the ground and in the air ($($local.Line))" -ForegroundColor Red
        $failed = $true
    } elseif ([int]$local.Matches[0].Groups[4].Value -lt 1) {
        Write-Host "FAIL ${name}: bot never attacked ($($local.Line))" -ForegroundColor Red
        $failed = $true
    } elseif ([int]$local.Matches[0].Groups[5].Value -lt 1 -or [int]$local.Matches[0].Groups[6].Value -lt 1) {
        Write-Host "FAIL ${name}: bot didn't use an ability and swap weapons ($($local.Line))" -ForegroundColor Red
        $failed = $true
    } elseif ([int]$local.Matches[0].Groups[1].Value -gt 5) {
        # Usually 0. About 1 run in 20 shows a few small ground corrections of unknown
        # cause (see PROGRESS.md); more than 5 means prediction is really broken.
        Write-Host "FAIL ${name}: prediction disagreed with the server ($($local.Line)); see 'unexpected correction' lines in build\smoke\$name.log" -ForegroundColor Red
        $failed = $true
    } else {
        Write-Host "PASS ${name}: $($local.Line)" -ForegroundColor Green
    }
    if ($Party) {
        $members = Select-String -Path (Join-Path $logDir "$name.log") -Pattern '^SUMMARY client=\d+ party_members=(\d+)'
        if (-not $members -or [int]$members.Matches[0].Groups[1].Value -ne 2) {
            Write-Host "FAIL ${name}: not in a party of 2 at the end ($($members.Line))" -ForegroundColor Red
            $failed = $true
        } else {
            Write-Host "PASS ${name}: $($members.Line)" -ForegroundColor Green
        }
    }
}
$errors = Get-ChildItem $logDir -Filter '*.err.log' | Select-String -Pattern 'ERROR|SCRIPT ERROR'
if ($errors) {
    Write-Host "Errors were logged:" -ForegroundColor Yellow
    $errors | ForEach-Object { Write-Host "  $($_.Filename): $($_.Line)" }
    $failed = $true
}
if ($failed) { exit 1 }
Write-Host "Smoke test passed." -ForegroundColor Green
