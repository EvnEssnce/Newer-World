// The shared part of model.gdshader and model_sway.gdshader (G1e): see
// model.gdshader. SWAY (defined by model_sway.gdshader only) adds the trees'
// wind sway to vertex(): a separate shader, since even an unused sway branch
// moved a few edge pixels on the still models.

#ifdef SEE_THROUGH
#include "res://game/maps/see_through.gdshaderinc"
#endif

// Master switch (the graphics preset's model_textures).
uniform bool textures_on = false;
// 0..1: how much of the vertex colour the textures take (1 = the vertex
// colour with only the texture's light and dark detail, 0 = the texture's
// own colours).
uniform float tint_strength : hint_range(0.0, 1.0) = 0.8;

uniform bool use_bark = false;
uniform bool use_leaves = false;
uniform bool use_stone = false;
uniform bool use_wood = false;
uniform bool use_plaster = false;
uniform bool use_shingles = false;
uniform bool use_metal = false;
uniform sampler2D tex_bark : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_leaves : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_stone : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_wood : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_plaster : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_shingles : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_metal : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
// Model meters per repeat.
uniform float scale_bark = 1.5;
uniform float scale_leaves = 1.5;
uniform float scale_stone = 2.0;
uniform float scale_wood = 1.5;
uniform float scale_plaster = 2.0;
uniform float scale_shingles = 2.0;
uniform float scale_metal = 1.0;
// Each texture's average colour (linear): the tint divides by it, so the
// vertex colour stays the average and the texture adds only detail.
uniform vec3 avg_bark = vec3(1.0);
uniform vec3 avg_leaves = vec3(1.0);
uniform vec3 avg_stone = vec3(1.0);
uniform vec3 avg_wood = vec3(1.0);
uniform vec3 avg_plaster = vec3(1.0);
uniform vec3 avg_shingles = vec3(1.0);
uniform vec3 avg_metal = vec3(1.0);

// Sway: meters the top of the tree moves at full strength, model meters
// where it starts and where it is full, the leaves' share (x this), the
// leaves' flutter (meters) and the grass's wind.
uniform float sway_strength = 0.2;
uniform float sway_start = 1.0;
uniform float sway_full = 8.0;
uniform float leaf_factor = 1.3;
uniform float flutter = 0.03;
// A stalk's faces (UV.y = 1, MeshBuilder.stalk: the fiber node's wheat) sway
// as if this many times taller, so a 1.2 m stalk bends like a crown.
uniform float stalk_height_scale = 4.5;
uniform float wind_speed = 1.6;
uniform float wind_scale = 0.18;
uniform vec2 wind_direction = vec2(0.8, 0.6);

varying vec3 model_pos;
varying vec3 model_normal;
varying flat int slot;

void vertex() {
	slot = int(UV.x + 0.5);
	model_pos = VERTEX;
	model_normal = NORMAL;
	// A tree's leaves' own tint (MapDecor.leaf_extra: a region's tree_tint
	// over the trunk_tint the instance colour carries) in the MultiMesh's
	// custom data. Without custom data it reads zero: nothing changes.
	if (slot == 2 && dot(INSTANCE_CUSTOM.rgb, vec3(1.0)) > 0.001) {
		COLOR.rgb *= INSTANCE_CUSTOM.rgb;
	}
#ifdef SWAY
	{
		float span = max(sway_full - sway_start, 0.001);
		float h = UV.y > 0.5 ? VERTEX.y * stalk_height_scale : VERTEX.y;
		float w = clamp((h - sway_start) / span, 0.0, 1.0);
		w *= w;
		if (slot == 2) {
			w *= leaf_factor;
		}
		if (w > 0.0) {
			vec3 root = MODEL_MATRIX[3].xyz;
			vec2 dir = normalize(wind_direction);
			float phase = dot(root.xz, dir) * wind_scale - TIME * wind_speed;
			float gust = sin(phase) * 0.7 + sin(phase * 2.3 + root.x * 0.37) * 0.3;
			vec3 offset = vec3(dir.x, 0.0, dir.y) * (gust * 0.6 + 0.4) * sway_strength * w;
			if (slot == 2) {
				float f = sin(TIME * wind_speed * 3.1 + dot(VERTEX, vec3(1.7, 2.3, 1.1)));
				offset += vec3(f, f * 0.5, -f) * flutter * w;
			}
			// World offset to model space (the basis is a turn times a scale).
			mat3 m = mat3(MODEL_MATRIX);
			vec3 local = transpose(m) * offset;
			local /= vec3(dot(m[0], m[0]), dot(m[1], m[1]), dot(m[2], m[2]));
			VERTEX += local;
		}
	}
#endif
}

// An sRGB texel to linear (the textures are sRGB images).
vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

vec3 tinted(sampler2D tex, vec2 uv, vec2 dx, vec2 dy, vec3 avg, vec3 tint) {
	vec3 t = to_linear(textureGrad(tex, uv, dx, dy).rgb);
	vec3 mixed = min(tint * t / max(avg, vec3(0.02)), vec3(1.0));
	return mix(t, mixed, tint_strength);
}

void fragment() {
#ifdef SEE_THROUGH
	if (see_through((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD,
			PROJECTION_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
#endif
	vec3 tint = COLOR.rgb;
	vec3 albedo = tint;
	vec3 dpx = dFdx(model_pos);
	vec3 dpy = dFdy(model_pos);
	bool ortho = PROJECTION_MATRIX[3][3] > 0.5;
	if (textures_on && !ortho && slot > 0) {
		// Box projection along the face's main axis.
		vec3 n = abs(model_normal);
		vec2 p;
		vec2 dx;
		vec2 dy;
		if (n.y >= n.x && n.y >= n.z) {
			p = model_pos.xz; dx = dpx.xz; dy = dpy.xz;
		} else if (n.x >= n.z) {
			p = model_pos.zy; dx = dpx.zy; dy = dpy.zy;
		} else {
			p = model_pos.xy; dx = dpx.xy; dy = dpy.xy;
		}
		if (slot == 1 && use_bark) {
			albedo = tinted(tex_bark, p / scale_bark, dx / scale_bark, dy / scale_bark, avg_bark, tint);
		} else if (slot == 2 && use_leaves) {
			albedo = tinted(tex_leaves, p / scale_leaves, dx / scale_leaves, dy / scale_leaves, avg_leaves, tint);
		} else if (slot == 3 && use_stone) {
			albedo = tinted(tex_stone, p / scale_stone, dx / scale_stone, dy / scale_stone, avg_stone, tint);
		} else if (slot == 4 && use_wood) {
			albedo = tinted(tex_wood, p / scale_wood, dx / scale_wood, dy / scale_wood, avg_wood, tint);
		} else if (slot == 5 && use_plaster) {
			albedo = tinted(tex_plaster, p / scale_plaster, dx / scale_plaster, dy / scale_plaster, avg_plaster, tint);
		} else if (slot == 6 && use_shingles) {
			albedo = tinted(tex_shingles, p / scale_shingles, dx / scale_shingles, dy / scale_shingles, avg_shingles, tint);
		} else if (slot == 7 && use_metal) {
			albedo = tinted(tex_metal, p / scale_metal, dx / scale_metal, dy / scale_metal, avg_metal, tint);
		}
	}
	ALBEDO = albedo;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}
