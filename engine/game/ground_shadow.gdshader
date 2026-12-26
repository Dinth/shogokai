shader_type spatial;
// A soft shadow on the ground, for levels lit by their baked light alone. That
// light reaches the eye as a glow of the surface, which nothing laid over the
// surface can dim; this patch lies just above it and takes light away from
// what shows through.
render_mode blend_mul, unshaded, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D shape : filter_linear_mipmap, repeat_disable;
instance uniform float strength = 0.5;

void fragment() {
	ALBEDO = vec3(1.0 - texture(shape, UV).a * strength);
}
