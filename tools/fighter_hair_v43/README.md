# Female Fighter hair v4.3 review

Preview only, based on main 634e6b3. The game continues to load v4.2.
The preview generator uses Node.js (tested with v24) and the two v4.2 female GLBs.
It relies on their specific primitive order, packed accessors and final bun topology.

## Reproduce outside the game

From the game root in PowerShell, choose a fresh folder. Set $Godot to a Godot 4.7.2 console executable.

```powershell
$review = Join-Path (Split-Path (Get-Location).Path) 'Fighter43-review'
node tools/fighter_hair_v43/build.mjs $review
if ($LASTEXITCODE) { throw 'Preview generation failed' }
& $Godot --path $review --headless --import
& $Godot --path $review --resolution 1280x1280 --rendering-method forward_plus --script review.gd
pwsh -File tools/fighter_hair_v43/sheets.ps1 $review
```

The renderer uses identical cameras, lights and rest poses across versions. The crest toggles independently of the model. Crest sheets compare the front, three-quarter and side views. Angles sheets add the crown, rear, low angle and full figure. Distance sheets compare both v4.3 meshes at equal magnification. These are static checks. Motion, in-game shading, the live LOD transition and the crest during a hit flash still need a game playtest after visual approval.

## Scope

- The new head-weighted hair surface sweeps from the hairline to the original twisted bun. Hair triangles drop from 21,730 to 16,864 near and 4,110 to 3,688 far.
- The top of the hair sits 34.54 mm above the highest Skin vertex near and 34.30 mm far. This excludes the accessory.
- Only the Hair accessors and Trim and Metal index lists change in each GLB. The latter omit the head-mounted ornaments. The generator checks all other accessor payloads byte for byte.
- The standalone After/crest.gd retains the removable feather fan, with a closer-fitting gold band. The two GLBs and this helper form one proposed revision.
- The .txt templates become Godot scripts only in the standalone review. No gameplay or runtime asset changes are required to view the results.
