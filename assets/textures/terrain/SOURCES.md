# Terrain textures (G1c)

The ground's tiling colour textures, one per layer that `game/maps/terrain.gdshader`
blends (`TerrainWeights`: grass, dirt, sand, mud, rock, frost). `data/graphics.cfg
[terrain_textures]` names the files and their scales. **None are in the repo yet**: the
cloud container that built G1c couldn't reach the texture sites, and no texture here is
AI-made. Until a file is here its layer draws the plain vertex colours, so the game looks
as before.

Placeholders from CC0 sources until Evan paints his own set (G1h). CC0 = public domain:
free to use, change and ship, no credit needed (credited here anyway).

| Layer | File here | Suggested source (ambientCG, 1K-JPG, Color map only) | Licence |
|-------|-----------|-------------------------------------------------------|---------|
| grass | `grass_albedo.jpg` | Grass004 (alternative: Grass001) | CC0 |
| dirt (roads, dirt flats) | `dirt_albedo.jpg` | Ground037 (alternative: Ground048) | CC0 |
| sand (waterlines, gravel) | `sand_albedo.jpg` | Ground033 (any sand from the search below) | CC0 |
| mud (pond and stream beds, damp banks) | `mud_albedo.jpg` | Ground049 (any wet ground / mud) | CC0 |
| rock (steep slopes, high ground, stone flats) | `rock_albedo.jpg` | Rock030 (alternative: Rock035) | CC0 |
| frost (Coldmarch, regions.cfg `frost`) | `frost_albedo.jpg` | Snow006 (any light snow / frost) | CC0 |

**The asset ids and URLs above were not verified** (written from memory in a container
that can't reach ambientcg.com). Check each on its page,
`https://ambientcg.com/view?id=<AssetId>`, before relying on it; search with
`https://ambientcg.com/list?q=grass` (or `sand`, `mud`, `snow`, ...) for others.
Poly Haven (polyhaven.com/textures, also CC0) works the same way: take the 1K
diffuse/albedo JPG.

## Getting them

On the PC, from the project folder (PowerShell, downloads about 6 x 2-5 MB):

```
powershell -ExecutionPolicy Bypass -File tools\fetch_terrain_textures.ps1
```

It downloads each `https://ambientcg.com/get?file=<AssetId>_1K-JPG.zip`, keeps only the
`*_Color.jpg` as `<layer>_albedo.jpg` here, and runs Godot's import once. Edit the ids at
the top of the script to try others (`-Force` replaces files already here). Or download by
hand and save the colour map under the file name in the table.

When a file is replaced, update its row (source, id, licence). Textures look best
colour-graded toward the ground's own colours: the shader keeps the vertex colours as a
macro tint (`macro_tint`, 0.75), so mostly their light and dark detail shows.

The models (trees, rocks, houses, props, palisade) have their own set: `assets/textures/models/SOURCES.md`
(G1e, `tools/fetch_model_textures.ps1`).
