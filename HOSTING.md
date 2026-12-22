# Playtesting with friends over the internet

The server runs on your PC; friends connect over **Tailscale** (free), which gives
your PC a private address they can reach without opening ports on your router.
Nothing here costs money.

## Once

1. **Tailscale on your PC.** Install it from tailscale.com/download and sign in
   (a free Personal account).
2. **Export templates.** Open the project in the Godot editor:
   *Editor → Manage Export Templates → Download and Install* (Godot 4.7.2).
3. **Windows Firewall.** The first time the server starts, Windows asks whether
   Godot may use the network: allow it. If friends still can't connect, add a rule
   for the game's UDP port in an administrator PowerShell:

   ```powershell
   New-NetFirewallRule -DisplayName "Newer World server" -Direction Inbound -Protocol UDP -LocalPort 24565 -Action Allow
   ```

## For each friend

1. They install Tailscale and make a free account.
2. You share your PC with them: in the Tailscale admin console (login.tailscale.com),
   *Machines → your PC → ⋯ → Share…*, and send them the invite link. They accept it
   and see your PC in their Tailscale app. (Sharing only lets them reach your PC,
   not your other devices.)
3. You send them the game: run

   ```powershell
   powershell -ExecutionPolicy Bypass -File tools\export_client.ps1
   ```

   and send `build\export\NewerWorld.zip`. They unzip it anywhere and run
   `NewerWorld.exe` (Windows only for now).

**After any code change, export and send the zip again**: everyone must run the
same code as the server. Tuning edits (`data\*.cfg`) don't need a new export: the
server sends its values to every client when it connects.

## Each playtest

```powershell
powershell -ExecutionPolicy Bypass -File tools\host_playtest.ps1
```

It opens the server in a console window (close it to stop the server) and your own
game window, and prints your Tailscale address (`100.x.y.z`). Friends type that
address into the connect screen, then make an account (name + password) and a
character with the class they want. Accounts and characters are kept in the server's
`user://newer_world.db` (Godot's user data folder on your PC). Options: `-Class mage`
(the class your create-character screen offers first), `-NoClassChange` (turns off the
K panel's Class picker for everyone; `data\testing.cfg` has it off already).

Tuning comes from **your** `data\*.cfg` files: edit them, restart the server, and
everyone gets the new values when they reconnect.

## What to look at

- **Hits feel right at your friends' ping**: what you see your swing hit, hits.
  Melee and beam hits are tested where your screen showed the target
  (`[lag_compensation]` in `data/network.cfg`; set `enabled=false` to compare).
  Projectiles aren't rewound: lead moving targets a little.
- **No jerks when your position is corrected**: your model and camera glide to the
  server's position (`correction_smoothing` in `data/network.cfg`). The debug line
  (top left) shows ping and the correction count; a few per minute over the
  internet is expected, a steady climb isn't.
- Write down anything that felt laggy with roughly what you were doing; the server
  console prints joins and leaves.

## Rented server (a Linux VM)

To keep the server up without your PC, rent a small Linux x86_64 machine (e.g. a
Hetzner VM) and run the **dedicated server** export there: no graphics, ~80 MB.
Playtests stay on **Tailscale**: install it on the VM and share the VM with friends
the way you share your PC above. Don't open the game port to the internet.

1. Export it (needs the same export templates as above):
   `powershell -ExecutionPolicy Bypass -File tools\export_server.ps1`
   (on Linux or a Mac: `GODOT=/path/to/godot sh tools/export_server.sh`). It writes
   `build\export_server\NewerWorldServer.tar.gz`: the server binary, the
   godot-sqlite library (it must stay beside the binary) and a `data/` folder with
   a copy of your `data\*.cfg` files.
2. Tailscale on the VM, once:

   ```sh
   curl -fsSL https://tailscale.com/install.sh | sh
   sudo tailscale up        # open the link it prints and sign in
   tailscale ip -4          # the VM's 100.x.y.z address
   ```

   Then share the VM with each friend (Tailscale admin console, *Machines → the VM →
   ⋯ → Share…*), like your PC. Leave the provider's firewall closed to the game's
   port: Tailscale traffic gets through without an inbound rule.
3. Copy the export over and unpack it in a folder of its own:

   ```sh
   scp build/export_server/NewerWorldServer.tar.gz you@SERVER:
   ssh you@SERVER
   mkdir -p newer-world && tar -xzf NewerWorldServer.tar.gz -C newer-world
   cd newer-world && chmod +x NewerWorldServer.x86_64
   ./NewerWorldServer.x86_64 --headless -- --port=24565
   ```

   It always runs as a server (no `--server` needed). Run it inside `tmux` or
   `screen` so it keeps going after you log out; stop it with Ctrl+C (it saves
   everyone first).
4. Friends type the VM's Tailscale address, `100.x.y.z:24565`, into the connect
   screen (or start with `-- --address=100.x.y.z:24565`).

**Tuning on the VM:** the server reads `newer-world/data/*.cfg` (the folder beside
the binary) and prints `[tuning] data from .../data (N files), packed for M` as it
starts. Edit a file there (`nano data/combat.cfg`), restart the server, and everyone
gets the new values when they connect; no new export, and clients aren't refused
(tuning isn't part of the code version). A file missing from that folder (or one that
fails to load, logged) comes from the copy packed into the binary, so the folder may
hold only the files you change. Keep edits you like in the project's `data\` too:
unpacking a new export replaces the folder's files with the project's. A value the
new code reads that an old file there lacks is logged as missing, so re-copy that
file after a code update. `--tune=file/section/key=value` after `--` still overrides
single values for one run.

Accounts and characters live in
`~/.local/share/godot/app_userdata/Newer World/newer_world.db` on the VM (back
that file up; `--db=/path/file.db` puts it elsewhere). Its log is in `logs/` beside it.

After any code change, re-export **both** the server and the client zip.
