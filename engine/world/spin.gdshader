shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
// Rotates a texture around its centre.
uniform sampler2D image : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float turns_per_second = 0.05;
uniform float opacity = 1.0;
uniform float glow = 0.0;
void fragment() {
	float a = TIME * turns_per_second * TAU;
	vec4 c = texture(image, mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * (UV - 0.5) + 0.5);
	ALBEDO = c.rgb;
	EMISSION = c.rgb * glow;
	ALPHA = c.a * opacity;
}
