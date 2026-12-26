shader_type spatial;
// Hot air over a fire or a fresh blast: what lies behind it wavers. A flat
// piece that faces the eye and shows the view behind it a little out of place,
// most in its middle and not at all at its rim. It is drawn before smoke and
// flames, which the copy of the view it reads does not hold.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D view : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D wobble : filter_linear, repeat_enable;
instance uniform float strength = 1.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	// The air rises: the pattern runs up the piece.
	float a = texture(wobble, UV * vec2(2.6, 1.8) + vec2(0.0, TIME * 0.8)).r - 0.5;
	float b = texture(wobble, UV * vec2(1.8, 2.6) + vec2(0.37, TIME * 0.6)).r - 0.5;
	float rim = 1.0 - smoothstep(0.12, 0.5, length(UV - 0.5));
	// Less from afar, where a few dots out of place are all of the thing.
	float near = 1.0 / (1.0 + length(VERTEX) * 0.06);
	ALBEDO = texture(view, SCREEN_UV + vec2(a, b) * 0.005 * strength * rim * near).rgb;
	ALPHA = clamp(rim * strength * 4.0, 0.0, 1.0);
}
