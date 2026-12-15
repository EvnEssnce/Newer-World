// The code-built models (G1e, client only): trees and rocks (MapDecor),
// houses (BlockoutBuilding), props (MapProp) and the palisade. Today's
// flat-shaded vertex colours (the MultiMesh instance colour already
// multiplied in) stay as the tint, with a small set of tiling textures on
// top: each face names its slot in UV.x (MeshBuilder; ModelTextures.Slot:
// 0 none, 1 bark, 2 leaves, 3 stone, 4 wood, 5 plaster, 6 shingles, 7
// metal), projected from the side its face looks at in the model's own space
// (box projection: one sample, the texture stays on a swaying or turned
// model). A slot with no texture (use_* false), textures_on false, or an
// orthographic camera (the minimap's picture, MapImage) draws the vertex
// colour itself: with no texture files the models look exactly as with the
// plain vertex-colour material.
// Trees sway (model_sway.gdshader: the same with SWAY defined, the trees'
// material while [tree_sway] is on): the model's vertices move
// along the wind by a weight growing with their height in the model (still
// below sway_start, full at sway_full, squared), leaves more and with a
// little flutter; the gusts are the grass's (the same direction, speed and
// size, read at the tree's root), so trees and grass lean together. Drawing
// only: colliders never move. Tuning: data/graphics.cfg [model_textures],
// [tree_sway] (ModelTextures sets these uniforms). ModelTextures.sway_weight
// is this weight in GDScript (unit tested).
// Works on Forward+ and Compatibility: textureGrad with derivatives taken
// before any branch, and the textures' sRGB decoded here (as terrain.gdshader).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://game/maps/model.gdshaderinc"
