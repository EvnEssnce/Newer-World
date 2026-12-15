# Model textures (G1e)

The tiling colour textures `game/maps/model.gdshader` puts on the code-built models: trees,
rocks, houses, props and the palisade. Each face of a model picks one of seven slots in the
model's code (`MeshBuilder.slot` / `palette_slots`, `ModelTextures.Slot`); `data/graphics.cfg
[model_textures]` names the files and their scales. **None are in the repo yet**: the cloud
container that built G1e couldn't reach the texture sites, and no texture here is AI-made.
Until a file is here its slot draws the plain vertex colours, so the game looks as before.

Placeholders from CC0 sources until Evan paints his own set (G1h). CC0 = public domain:
free to use, change and ship, no credit needed (credited here anyway).

| Slot (what uses it) | File here | Suggested source (ambientCG, 1K-JPG, Color map only) | Licence |
|---------------------|-----------|-------------------------------------------------------|---------|
| bark (tree trunks and branches, palisade logs) | `bark_albedo.jpg` | Bark007 (alternative: Bark012) | CC0 |
| leaves (pine skirts, broadleaf crowns) | `leaves_albedo.jpg` | any dense leaf/hedge surface (search `leaves`, `hedge`, `moss`; e.g. Moss002) | CC0 |
| stone (rocks, ruins, standing stones, plinths, chimneys, braziers' pedestals) | `stone_albedo.jpg` | Rock023 (alternative: Rock035) | CC0 |
| wood (timber frames, doors, shutters, crates, barrels, fences, stalls, gate planks) | `wood_albedo.jpg` | Planks021 (alternative: Wood049) | CC0 |
| plaster (house walls and gables) | `plaster_albedo.jpg` | Plaster001 (alternative: Plaster003) | CC0 |
| shingles (house roofs) | `shingles_albedo.jpg` | RoofingTiles006 (any wooden shingles or slate) | CC0 |
| metal (iron bands, brackets, hinges, the sundial's gilding) | `metal_albedo.jpg` | Metal032 (any worn, darkish iron) | CC0 |

**The asset ids above were not verified** (written from memory in a container that can't
reach ambientcg.com). Check each on its page, `https://ambientcg.com/view?id=<AssetId>`,
before relying on it; search with `https://ambientcg.com/list?q=bark` (or `planks`,
`plaster`, `roofing`, ...) for others. Poly Haven (polyhaven.com/textures, also CC0) works
the same way: take the 1K diffuse/albedo JPG.

## Getting them

On the PC, from the project folder (PowerShell, downloads about 7 x 2-5 MB):

```
powershell -ExecutionPolicy Bypass -File tools\fetch_model_textures.ps1
```

It downloads each `https://ambientcg.com/get?file=<AssetId>_1K-JPG.zip`, keeps only the
`*_Color.jpg` as `<slot>_albedo.jpg` here, and runs Godot's import once. Edit the ids at the
top of the script to try others (`-Force` replaces files already here). Or download by hand
and save the colour map under the file name in the table.

When a file is replaced, update its row (source, id, licence). The shader keeps the vertex
colours as the tint (`[model_textures] tint`, 0.8), so mostly a texture's light and dark
detail shows: pick ones with clear grain (bark furrows, plank lines, shingle rows), not
strong colour. They're projected in each model's own meters (`<slot>_scale`), from the side a
face looks at.
