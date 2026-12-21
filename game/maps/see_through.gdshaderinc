// Trees between the camera and the player are drawn see-through (dithered),
// since the camera passes trunks instead of stopping at them (Player,
// CameraPass). see_through_focus is a global shader parameter the local
// player sets every frame (Player._place_camera): xyz = the player's
// chest (world meters), w = the radius (m) around the line from the
// camera to it that fades, 0 = off (data/camera.cfg [trees]).
global uniform vec4 see_through_focus;

// How much of a faded tree is still drawn, in the middle of the line.
const float SEE_THROUGH_LEAST = 0.12;

// True if this pixel should be discarded. `at` = the pixel's world
// position, `eye` = the camera's. Orthographic views (the sun's shadow maps,
// the minimap's picture) never fade: the shadows stay whole.
bool see_through(vec3 at, vec3 eye, mat4 projection, vec2 pixel) {
	float radius = see_through_focus.w;
	if (radius <= 0.0 || projection[3][3] > 0.5) {
		return false;
	}
	vec3 line = see_through_focus.xyz - eye;
	float len = max(length(line), 0.001);
	vec3 dir = line / len;
	float along = dot(at - eye, dir);
	if (along > len) {
		return false;
	}
	float away = length(at - eye - dir * max(along, 0.0));
	float shown = mix(SEE_THROUGH_LEAST, 1.0, smoothstep(radius * 0.6, radius, away));
	// Interleaved gradient noise: an even dither without a texture.
	float noise = fract(52.9829189 * fract(dot(floor(pixel), vec2(0.06711056, 0.00583715))));
	return shown < 1.0 && noise >= shown;
}
