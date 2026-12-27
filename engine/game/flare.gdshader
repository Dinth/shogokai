shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Lamp flares and pictures that stand in a level.
uniform sampler2D image : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 size = vec2(1.0); // metres, or the share of the view's height when steady
uniform bool facing = true; // turns to the viewer
uniform bool steady = false; // as large on screen from any distance
uniform float shine = 1.0;

void vertex() {
	if (facing) {
		vec3 middle = MODELVIEW_MATRIX[3].xyz;
		// The engine's own view is drawn upside down inside, so this number is below zero there.
		vec2 half_size = steady ? size * -middle.z / abs(PROJECTION_MATRIX[1][1]) : size * 0.5;
		// A little nearer than its lamp, so the lamp itself does not cut it.
		vec3 nearer = normalize(middle) * min(0.3, length(middle) * 0.2);
		POSITION = PROJECTION_MATRIX * vec4(middle - nearer + vec3(VERTEX.xy * 2.0 * half_size, 0.0), 1.0);
	} else {
		POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX.xy * vec2(-size.x, size.y), 0.0, 1.0); // seen from ahead
	}
}

void fragment() {
	vec4 spot = texture(image, UV);
	ALBEDO = spot.rgb * tint.rgb * mix(1.0, shine, spot.a * spot.a); // only the core outshines the screen
	// Mixed in screen colours, as in the original: as light, a faint halo would be a solid disc.
	float cover = spot.a * tint.a;
	ALPHA = 1.0 - pow(1.0 - cover, 2.2);
	ALBEDO *= pow(cover, 2.2) / max(ALPHA, 0.0001);
}
