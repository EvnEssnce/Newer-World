// The shadows of Astra's trees (MapDecor._place_shadows): only the shape of
// wilds.gdshader's trees, for a mesh that is drawn into the sun's shadows and
// nowhere else. The same breeze and the same cut-out leaves, without the
// colours, so the shadow maps cost a fraction of the full material's.
shader_type spatial;
render_mode cull_disabled, unshaded;
#include "res://game/maps/wilds_sway.gdshaderinc"
uniform sampler2D spruce_map : filter_linear_mipmap, repeat_disable;
uniform sampler2D leaf_map : filter_linear_mipmap, repeat_disable;

void vertex() {
	VERTEX.xz += sway((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, UV.x, UV.y, TIME);
}

void fragment() {
	if (UV.y > 0.38 && UV.y < 0.75) {
		float alpha = UV.y < 0.56 ? texture(spruce_map, UV2).a : texture(leaf_map, UV2).a;
		if (alpha < 0.28) {
			discard;
		}
	}
}
