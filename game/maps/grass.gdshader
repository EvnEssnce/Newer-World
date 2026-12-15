// Grass tufts near the camera (MapGrass, G1d): code-built low-poly blades
// (vertex colour = a shade, darker at the root; the MultiMesh instance colour
// = the grass colour there, region tint included), swaying in the wind and
// shrinking into the ground over the last `fade` meters of the grass radius.
// UV.y = how far up the tuft a vertex is (0 root, 1 tip of a 1 m tuft).
// Drawing only: nothing collides with it.
shader_type spatial;
render_mode cull_disabled, world_vertex_coords, specular_disabled;

// Meters the tips move in the wind at full strength.
uniform float wind_strength = 0.12;
// How fast the wind's gusts go by (radians/s of the sway).
uniform float wind_speed = 1.6;
// Gust size: radians of phase per meter across the ground (smaller = wider gusts).
uniform float wind_scale = 0.18;
// The wind's direction on the ground (x, z).
uniform vec2 wind_direction = vec2(0.8, 0.6);
// Meters from the camera (on the ground) where the tufts start to shrink, and
// where they're gone.
uniform float fade_start = 40.0;
uniform float fade_end = 50.0;

varying float tip;

void vertex() {
	// world_vertex_coords: VERTEX is already in world space here.
	float up = UV.y;
	tip = up;
	float height = length(MODEL_MATRIX[1].xyz);
	float d = distance(VERTEX.xz, CAMERA_POSITION_WORLD.xz);
	float grow = 1.0 - smoothstep(fade_start, fade_end, d);
	// Shrink toward the root (zero-height blades draw nothing).
	VERTEX.y -= up * height * (1.0 - grow);
	vec2 dir = normalize(wind_direction);
	float phase = dot(VERTEX.xz, dir) * wind_scale - TIME * wind_speed;
	float gust = sin(phase) * 0.7 + sin(phase * 2.3 + VERTEX.x * 0.37) * 0.3;
	float bend = up * up * grow;
	VERTEX.xz += dir * (gust * 0.6 + 0.4) * wind_strength * bend;
	VERTEX.y -= abs(gust) * wind_strength * bend * 0.3;
	// Lit like the ground under it (both sides alike).
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	// A touch of light through the blades toward their tips.
	BACKLIGHT = COLOR.rgb * 0.25 * tip;
}
