// Ponds and lakes (MapWater): a flat-shaded low-poly surface that ripples.
// Visual only (nothing collides with it). The vertex colours (linear, from
// WaterMeshes) carry the tint and opacity by depth; alpha 0 is the prewarm
// triangle (drawn invisible).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

// Meters each of the three crossing waves lifts the surface (a pad floats
// WaterMeshes.PAD_LIFT above the still surface: keep the waves under it).
uniform float wave_height = 0.04;
// How fast the waves move (1 = their normal pace).
uniform float wave_speed = 1.0;
// What the surface reflects at grazing angles (linear colour).
uniform vec3 sky_color = vec3(0.34, 0.48, 0.6);

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * wave_speed;
	VERTEX.y += wave_height * (sin(w.x * 0.8 + t * 1.1) + sin(w.z * 0.95 - t * 0.9)
			+ sin((w.x - w.z) * 1.6 + t * 1.7)) / 3.0;
}

void fragment() {
	// One normal per triangle (from the screen-space slopes): the faceted look.
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	if (dot(n, VIEW) < 0.0) {
		n = -n;
	}
	NORMAL = n;
	float fresnel = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(COLOR.rgb, sky_color, fresnel * 0.45);
	ALPHA = COLOR.a <= 0.0 ? 0.0 : mix(COLOR.a, 1.0, fresnel * 0.6);
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
	METALLIC = 0.0;
}
