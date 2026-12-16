// The ground (Terrain, client only): today's flat-shaded vertex colours as a
// macro tint, with up to six tiling textures blended on top by the weights
// TerrainWeights puts in the mesh (CUSTOM0 = grass, dirt, sand, mud; CUSTOM1
// = rock, frost). World-space UVs: seen from above on level ground, mixed
// with side projections on slopes (triplanar), and a second sample at
// another angle and scale fading in and out to hide the repeat. A layer
// with no texture (use_* false) draws the vertex colour itself, so with no
// textures at all, or textures_on false, the ground looks exactly as it did
// with the plain vertex-colour material. Tuning: data/graphics.cfg
// [terrain_textures] (TerrainTextures sets these uniforms).
// A pond's shore is painted per pixel, textures or not: each vertex carries
// its height over the nearest pond's surface and that shore's sand colour
// (CUSTOM2, Terrain._shore_vertex; TerrainShape.pond_shore_height), linear
// over a flat triangle, so the muddy bed, the sand along the waterline and
// the damp bank follow the real waterline instead of the 4 m triangles (the
// mesh's own colours and weights leave them out there).
// Works on Forward+ and Compatibility: textureGrad with derivatives taken
// before any branch, no sampler arrays, and the textures' sRGB decoded here
// (the Compatibility renderer left `source_color` textures in sRGB on this
// path: twice as bright as on Forward+).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Master switch (the graphics preset's terrain_textures).
uniform bool textures_on = false;
// How much of the vertex colour each texture takes (0 = the texture's own
// colours, 1 = the vertex colour with the texture's light and dark detail).
uniform float macro_tint : hint_range(0.0, 1.0) = 0.75;
// Triplanar: higher = sharper switch between the top and side projections.
uniform float triplanar_sharpness = 6.0;
// 0 = plain tiling; up to 1 = a second, rotated sample fades in over patches.
uniform float detile_strength : hint_range(0.0, 1.0) = 0.5;

uniform bool use_grass = false;
uniform bool use_dirt = false;
uniform bool use_sand = false;
uniform bool use_mud = false;
uniform bool use_rock = false;
uniform bool use_frost = false;
uniform sampler2D tex_grass : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_dirt : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_sand : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_mud : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rock : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_frost : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
// Meters per repeat of each texture.
uniform float scale_grass = 4.0;
uniform float scale_dirt = 3.0;
uniform float scale_sand = 3.0;
uniform float scale_mud = 3.0;
uniform float scale_rock = 6.0;
uniform float scale_frost = 4.0;
// Each texture's average colour (linear): the macro tint divides by it, so
// the vertex colour stays the average and the texture adds only detail.
uniform vec3 avg_grass = vec3(1.0);
uniform vec3 avg_dirt = vec3(1.0);
uniform vec3 avg_sand = vec3(1.0);
uniform vec3 avg_mud = vec3(1.0);
uniform vec3 avg_rock = vec3(1.0);
uniform vec3 avg_frost = vec3(1.0);

// The pond shore's bands, in meters over the pond's surface: all bed below
// shore_bed_below, sand up to shore_sand_above, the damp bank darkening the
// land up to shore_damp_above; each band edge fades over shore_soften m and
// wanders by up to shore_jitter m (a noise). Tuning: graphics.cfg
// [terrain_textures] shore_*.
uniform float shore_bed_below = -0.3;
uniform float shore_sand_above = 0.2;
uniform float shore_damp_above = 0.5;
uniform float shore_soften = 0.08;
uniform float shore_jitter = 0.04;
// The bed's colour as a multiple of the sand's (TerrainShape BED / SAND), the
// damp bank's as a multiple of the grass's and how far it goes there (0..1),
// and the share of the damp bank's land that turns to mud (TerrainWeights).
uniform vec3 shore_bed_ratio = vec3(0.48, 0.53, 0.47);
uniform vec3 shore_damp_ratio = vec3(0.77, 0.67, 0.66);
uniform float shore_damp = 0.35;
uniform float shore_damp_mud = 0.5;

varying vec4 weights_a;
varying vec2 weights_b;
varying vec3 world_pos;
varying vec3 world_normal;
varying float shore_height;
varying vec3 shore_sand;

void vertex() {
	shore_height = CUSTOM2.x;
	shore_sand = CUSTOM2.yzw;
	weights_a = CUSTOM0;
	weights_b = CUSTOM1.xy;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Smooth value noise, 0..1.
float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// An sRGB texel to linear (the textures are sRGB images).
vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

// One projection of a texture (uv in repeats), with light detiling.
vec3 plane_sample(sampler2D tex, vec2 uv, vec2 dx, vec2 dy) {
	vec3 a = textureGrad(tex, uv, dx, dy).rgb;
	if (detile_strength <= 0.0) {
		return a;
	}
	float m = detile_strength * smoothstep(0.3, 0.7, value_noise(uv * 0.23 + vec2(5.3, 1.7)));
	if (m <= 0.002) {
		return a;
	}
	// ~37 degrees round, 0.73 the size, shifted: its repeat never lines up
	// with the first's.
	mat2 r = mat2(vec2(0.583, 0.439), vec2(-0.439, 0.583));
	vec2 uv2 = r * uv + vec2(0.37, 0.71);
	vec3 b = textureGrad(tex, uv2, r * dx, r * dy).rgb;
	return mix(a, b, m);
}

// A texture projected in world space (scale = meters per repeat), triplanar
// by `blend` (x, y, z: the side, top and front projections' shares).
vec3 world_sample(sampler2D tex, float scale, vec3 blend, vec3 dpx, vec3 dpy) {
	vec3 p = world_pos / scale;
	vec3 dx = dpx / scale;
	vec3 dy = dpy / scale;
	vec3 c = vec3(0.0);
	if (blend.y > 0.0) {
		c += blend.y * plane_sample(tex, p.xz, dx.xz, dy.xz);
	}
	if (blend.x > 0.0) {
		c += blend.x * plane_sample(tex, p.zy, dx.zy, dy.zy);
	}
	if (blend.z > 0.0) {
		c += blend.z * plane_sample(tex, p.xy, dx.xy, dy.xy);
	}
	return c;
}

// One layer's contribution: its weight times its colour (the vertex colour
// alone without a texture).
vec3 layer(bool used, float w, sampler2D tex, float scale, vec3 avg, vec3 tint, vec3 blend,
		vec3 dpx, vec3 dpy) {
	if (w <= 0.002) {
		return vec3(0.0);
	}
	if (!used) {
		return w * tint;
	}
	vec3 t = to_linear(world_sample(tex, scale, blend, dpx, dpy));
	vec3 tinted = min(tint * t / max(avg, vec3(0.02)), vec3(1.0));
	return w * mix(t, tinted, macro_tint);
}

void fragment() {
	// Derivatives before any branch (textureGrad needs them; a branch on a
	// varying would make the implicit ones undefined).
	vec3 dpx = dFdx(world_pos);
	vec3 dpy = dFdy(world_pos);
	// The pond shore: shares of bed, sand and land at this pixel, and how damp
	// the land is.
	float h = shore_height + shore_jitter * (2.0 * value_noise(world_pos.xz * 0.6) - 1.0);
	float soft = max(shore_soften, 0.001);
	float bed = 1.0 - smoothstep(shore_bed_below - soft, shore_bed_below + soft, h);
	float sand = (1.0 - bed) * (1.0 - smoothstep(shore_sand_above - soft, shore_sand_above + soft, h));
	float land = 1.0 - bed - sand;
	float damp = shore_damp * (1.0 - smoothstep(shore_sand_above, max(shore_damp_above, shore_sand_above + 0.01), h));
	vec3 tint = COLOR.rgb * mix(vec3(1.0), shore_damp_ratio, damp);
	vec3 bed_tint = shore_sand * shore_bed_ratio;
	vec3 albedo = land * tint + sand * shore_sand + bed * bed_tint;
	float total = weights_a.x + weights_a.y + weights_a.z + weights_a.w + weights_b.x + weights_b.y;
	// An orthographic camera is only the minimap's top-down picture (MapImage):
	// it keeps the plain vertex colours.
	bool ortho = PROJECTION_MATRIX[3][3] > 0.5;
	if (textures_on && !ortho && total > 0.001) {
		vec3 n = abs(normalize(world_normal));
		vec3 blend = pow(n, vec3(triplanar_sharpness));
		blend /= max(blend.x + blend.y + blend.z, 0.0001);
		blend = max(blend - vec3(0.02), vec3(0.0));
		blend /= max(blend.x + blend.y + blend.z, 0.0001);
		// The land's own weights (they sum to total) shrink to its share, a
		// damp bank turns some of it to mud, and the shore's sand and bed
		// come on top.
		float land_mud = damp * shore_damp_mud;
		float keep = land * (1.0 - land_mud) / total;
		vec4 wa = weights_a * keep;
		vec2 wb = weights_b * keep;
		float wet = land * land_mud;
		vec3 acc = layer(use_grass, wa.x, tex_grass, scale_grass, avg_grass, tint, blend, dpx, dpy);
		acc += layer(use_dirt, wa.y, tex_dirt, scale_dirt, avg_dirt, tint, blend, dpx, dpy);
		acc += layer(use_sand, wa.z, tex_sand, scale_sand, avg_sand, tint, blend, dpx, dpy);
		acc += layer(use_mud, wa.w + wet, tex_mud, scale_mud, avg_mud, tint, blend, dpx, dpy);
		acc += layer(use_rock, wb.x, tex_rock, scale_rock, avg_rock, tint, blend, dpx, dpy);
		acc += layer(use_frost, wb.y, tex_frost, scale_frost, avg_frost, tint, blend, dpx, dpy);
		acc += layer(use_sand, sand, tex_sand, scale_sand, avg_sand, shore_sand, blend, dpx, dpy);
		acc += layer(use_mud, bed, tex_mud, scale_mud, avg_mud, bed_tint, blend, dpx, dpy);
		// Weights under the skip threshold leave a sliver out: divide by
		// what was drawn.
		float drawn = 0.0;
		drawn += wa.x > 0.002 ? wa.x : 0.0;
		drawn += wa.y > 0.002 ? wa.y : 0.0;
		drawn += wa.z > 0.002 ? wa.z : 0.0;
		drawn += wa.w + wet > 0.002 ? wa.w + wet : 0.0;
		drawn += wb.x > 0.002 ? wb.x : 0.0;
		drawn += wb.y > 0.002 ? wb.y : 0.0;
		drawn += sand > 0.002 ? sand : 0.0;
		drawn += bed > 0.002 ? bed : 0.0;
		albedo = drawn > 0.0 ? acc / drawn : albedo;
	}
	ALBEDO = albedo;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}
