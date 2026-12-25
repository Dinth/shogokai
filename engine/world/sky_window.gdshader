shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, depth_draw_always;
stencil_mode read, compare_not_equal, 1; // buildings that slide past a tram stay in view
// A surface through which the level's own sky is seen. It hides what lies behind
// it, as in the original: other rooms, or places where the level simply ends.
uniform sampler2D sky_view : filter_linear, repeat_disable;
uniform vec4 veil = vec4(0.0); // fog over the whole sky, in screen colours

vec3 to_light(vec3 screen) { // the same as in sky.gdshader
	vec3 y = pow(clamp(screen, 0.0, 0.99), vec3(2.2));
	vec3 k = 1.0 - y;
	return 8.0 * (sqrt(k * k + y / 4.0) - k);
}

void vertex() { // a hair further away than glass in the same place
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	POSITION.z -= 0.00002 * POSITION.w;
}

void fragment() {
	ALPHA = 1.0;
	ALBEDO = to_light(mix(texture(sky_view, SCREEN_UV).rgb, veil.rgb, veil.a));
}
