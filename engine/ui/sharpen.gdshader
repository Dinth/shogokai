shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Sharpens the finished view a little. Each dot moves away from the average of
// its four neighbours, and less so where they already differ a lot: an edge
// that is firm gets no bright rim, a flat wall no noise.
uniform sampler2D view : hint_screen_texture, filter_nearest, repeat_disable;
uniform float amount : hint_range(0.0, 1.0) = 0.45;

void fragment() {
	vec2 step_of = SCREEN_PIXEL_SIZE;
	vec3 here = texture(view, SCREEN_UV).rgb;
	vec3 up = texture(view, SCREEN_UV - vec2(0.0, step_of.y)).rgb;
	vec3 down = texture(view, SCREEN_UV + vec2(0.0, step_of.y)).rgb;
	vec3 left = texture(view, SCREEN_UV - vec2(step_of.x, 0.0)).rgb;
	vec3 right = texture(view, SCREEN_UV + vec2(step_of.x, 0.0)).rgb;
	vec3 least = min(here, min(min(up, down), min(left, right)));
	vec3 most = max(here, max(max(up, down), max(left, right)));
	// Room left before a channel would leave its range, as a share of its size.
	vec3 room = sqrt(clamp(min(least, 1.0 - most) / max(most, vec3(0.0001)), 0.0, 1.0));
	vec3 weight = -room / mix(8.0, 5.0, amount);
	COLOR = vec4(clamp((here + (up + down + left + right) * weight) / (1.0 + 4.0 * weight), 0.0, 1.0), 1.0);
}
