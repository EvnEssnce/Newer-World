# Implementation map

Godot 4.7, GDScript, one project for rendered clients and the headless dedicated server. Standalone art previews may specify 4.7.2 Forward+. Follow the checkout's CLAUDE.md Running section for setup.

| Change | Start here | Preserve |
|---|---|---|
| Boot and connections | game/main.tscn, game/main.gd, core/net.gd, core/launch_args.gd | ENet, 60 physics ticks/s, matching code versions |
| Simulation | game/player, game/combat, game/enemy | Clients submit inputs and predict their own movement. Server decides movement, hits and rewards. |
| Balance | core/tuning.gd, data/*.cfg | Tuning.get_value(file, section, key), documented units, server values sent to clients |
| Inventory and crafting | data/items.cfg, game/items, game/crafting, ui | Stable IDs, server-side validation, existing glyph fallback |
| Saves | game/persistence/persistence.gd | SQLite through Persistence only. Append migrations, preserve shipped entries. |
| Enemy rendering | game/enemy/looks/astra_creature.gd, data/graphics.cfg [astra_art] | Map server attack phases to clips. Keep colliders, AI, projectile timing and map geometry intact. Preserve fallback visuals. |

## Verification from the game root

Use the repo's TestCase in tests/test_*.gd with test_* methods and explicit parameters. Isolate logic from physics. Follow the local prerequisites in CLAUDE.md, then run:

```powershell
pwsh -File tools/run_tests.ps1
pwsh -File tools/smoke_test.ps1
pwsh -File tools/smoke_test.ps1 -Party
```

The standard smoke covers combat and a persistence restart. Party mode checks friendly interactions. A rendered client is essential for art checks because headless clients use fallback art. Compare near and far, bright and dark, idle and impact. Record build, graphics switches, resolution and measured frame time.
