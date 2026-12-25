shader_type canvas_item;
// The view under water.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform vec3 tint = vec3(0.5, 0.7, 0.9);

void fragment() {
	vec2 sway = vec2(sin(SCREEN_UV.y * 11.0 + TIME * 1.7), cos(SCREEN_UV.x * 9.0 + TIME * 1.3)) * 0.0028;
	COLOR = vec4(texture(screen, SCREEN_UV + sway).rgb * tint, 1.0);
}
