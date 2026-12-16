// The long-Recall transition veil (RecallVeil): a warm radial glow over the
// whole screen with embers drifting up through it. Colours are plain 2D
// (sRGB) values from data/recall.cfg [transition]; `veil_alpha` is the eased
// RecallTransition alpha.
shader_type canvas_item;

uniform float veil_alpha = 0.0;
uniform vec4 glow_color = vec4(1.0, 0.55, 0.2, 1.0);
uniform vec4 edge_color = vec4(0.16, 0.04, 0.02, 1.0);
uniform vec4 ember_color = vec4(1.0, 0.8, 0.4, 1.0);
uniform float ember_amount = 0.22;
// Width / height of the screen, so the glow and embers stay round.
uniform float aspect = 1.7778;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0);
	float r = length(p);
	// Bright core, a slow breathing, dark warm edges.
	float breathe = 1.0 + 0.05 * sin(TIME * 2.2);
	float glow = exp(-r * r * 2.6 / breathe);
	vec3 col = mix(edge_color.rgb, glow_color.rgb, glow);
	col += glow_color.rgb * 0.25 * exp(-r * r * 14.0);
	// Embers: three layers of cells scrolling up at different speeds, each
	// cell holding a spark (by its hash) that sways and flickers.
	float sparks = 0.0;
	for (int layer = 0; layer < 3; layer++) {
		float fl = float(layer);
		float scale = 9.0 + fl * 7.0;
		vec2 q = vec2(p.x, p.y + TIME * (0.07 + 0.045 * fl)) * scale;
		vec2 cell = floor(q);
		float h = hash(cell + fl * 19.3);
		if (h < ember_amount) {
			vec2 f = fract(q) - 0.5;
			vec2 at = vec2(hash(cell + 3.7) - 0.5, hash(cell + 9.1) - 0.5) * 0.6;
			at.x += 0.12 * sin(TIME * 1.7 + h * 50.0);
			float d = length(f - at);
			float flicker = 0.55 + 0.45 * sin(TIME * (3.0 + 4.0 * h) + h * 80.0);
			sparks += smoothstep(0.11 - fl * 0.02, 0.0, d) * flicker * (1.0 - fl * 0.25);
		}
	}
	// Fewer sparks right over the name in the middle.
	sparks *= smoothstep(0.08, 0.35, abs(p.y) + abs(p.x) * 0.35);
	col += ember_color.rgb * sparks;
	COLOR = vec4(col, veil_alpha);
}
