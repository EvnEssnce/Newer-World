// The trees' material while they sway (ModelTextures): model.gdshader with
// the wind sway in vertex() (SWAY, model.gdshaderinc).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#define SWAY
#define SEE_THROUGH
#include "res://game/maps/model.gdshaderinc"
