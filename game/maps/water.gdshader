// Ponds, lakes and streams (MapWater): a flat-shaded low-poly surface that
// ripples. Visual only (nothing collides with it). Tint and opacity follow the
// water's depth: per pixel (`use_depth`: the ground's height read back from
// the depth texture under this pixel, so the shoreline, its foam and the deep
// tint follow the real shore, not the 4 m grid's triangles), else the vertex
// colours (linear, from WaterMeshes, the same curve per corner). Alpha 0 is
// the prewarm triangle (drawn invisible). A stream's UV is (meters along it
// from its source, 1): one more wave runs down it (ponds have UV 0).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

// Meters each of the three crossing waves lifts the surface (a pad floats
// WaterMeshes.PAD_LIFT above the still surface: keep the waves under it).
uniform float wave_height = 0.04;
// How fast the waves move (1 = their normal pace).
uniform float wave_speed = 1.0;
// A stream's downstream wave: meters between its crests, and how fast they
// run downstream (m/s).
uniform float flow_wavelength = 2.6;
uniform float flow_speed = 0.9;
// What the surface reflects at grazing angles (linear colour).
uniform vec3 sky_color = vec3(0.34, 0.48, 0.6);
// The water's colour in the minimap's top-down picture (linear), at the shore
// and in the deepest part.
uniform vec3 map_shallow = vec3(0.16, 0.36, 0.48);
uniform vec3 map_deep = vec3(0.05, 0.17, 0.34);
// Per-pixel depth (MapWater sets these from data/graphics.cfg [water] and
// WaterMeshes' colours; the defaults are the same). Off = the vertex colours.
uniform bool use_depth = true;
uniform vec4 foam_color = vec4(0.55, 0.66, 0.64, 0.75);
uniform vec4 shallow_color = vec4(0.13, 0.3, 0.29, 0.5);
uniform vec4 deep_color = vec4(0.025, 0.085, 0.11, 0.9);
// Meters of depth: the foam fades into shallow over foam_depth, shallow into
// deep by full_depth.
uniform float foam_depth = 0.12;
uniform float full_depth = 1.1;
// Meters of depth over which the surface fades in from nothing at the
// waterline (a soft edge instead of a hard cut).
uniform float edge_fade = 0.06;
// A brighter foam line just off the shore: its band (meters of depth) and
// how strongly it lightens the water there (0 = none).
uniform float foam_line_width = 0.3;
uniform float foam_line_strength = 0.55;

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;

varying vec3 world_pos;

// WaterMeshes.color_at_depth, with the uniforms.
vec4 color_at_depth(float d) {
	if (d < foam_depth) {
		return mix(foam_color, shallow_color, clamp(d / max(foam_depth, 0.0001), 0.0, 1.0));
	}
	return mix(shallow_color, deep_color,
			clamp((d - foam_depth) / max(full_depth - foam_depth, 0.0001), 0.0, 1.0));
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * wave_speed;
	float waves = sin(w.x * 0.8 + t * 1.1) + sin(w.z * 0.95 - t * 0.9)
			+ sin((w.x - w.z) * 1.6 + t * 1.7);
	if (UV.y > 0.5) {
		waves = waves * 0.6 + 1.6 * sin((UV.x - TIME * flow_speed) * 6.2831853 / flow_wavelength);
	}
	VERTEX.y += wave_height * waves / 3.0;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// One normal per triangle (from the screen-space slopes): the faceted look.
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	if (dot(n, VIEW) < 0.0) {
		n = -n;
	}
	NORMAL = n;
	float fresnel = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	vec4 col = COLOR;
	float edge = 1.0;
	bool ortho = PROJECTION_MATRIX[3][3] > 0.5;
	if (use_depth && !ortho && COLOR.a > 0.0) {
		// The opaque ground (or anything else) behind this pixel, in the world.
		float raw = texture(depth_texture, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec3 ndc = vec3(SCREEN_UV, raw) * 2.0 - 1.0;
#else
		vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw);
#endif
		vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
		vec3 behind = (INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0)).xyz;
		// Meters of water straight down from the surface to it.
		float d = max(world_pos.y - behind.y, 0.0);
		col = color_at_depth(d);
		float line = smoothstep(0.0, foam_line_width * 0.35, d)
				* (1.0 - smoothstep(foam_line_width * 0.35, foam_line_width, d));
		col = mix(col, vec4(foam_color.rgb * 1.25, max(col.a, foam_color.a)), line * foam_line_strength);
		edge = smoothstep(0.0, max(edge_fade, 0.0001), d);
	}
	ALBEDO = mix(col.rgb, sky_color, fresnel * 0.45);
	ALPHA = COLOR.a <= 0.0 ? 0.0 : mix(col.a, 1.0, fresnel * 0.6) * edge;
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
	METALLIC = 0.0;
	// An orthographic camera is only the minimap's top-down picture (MapImage):
	// seen straight down there's no sky to reflect and the deep tint reads as a
	// black hole, so draw map blue there (shallow to deep by the vertex alpha).
	if (ortho && COLOR.a > 0.0) {
		float deep = clamp((COLOR.a - 0.5) / 0.4, 0.0, 1.0);
		ALBEDO = mix(map_shallow, map_deep, deep);
		ALPHA = 0.92;
		SPECULAR = 0.0;
		ROUGHNESS = 1.0;
	}
}
