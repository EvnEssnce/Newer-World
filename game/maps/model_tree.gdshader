// The trees' material while they stand still (ModelTextures, [tree_sway] off
// or the preset's): model.gdshader, see-through between the camera and the
// player (SEE_THROUGH, see_through.gdshaderinc).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#define SEE_THROUGH
#include "res://game/maps/model.gdshaderinc"
