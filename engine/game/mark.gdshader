shader_type spatial;
// A bullet mark for levels lit by their baked light alone. Laid over a wall as
// the engine lays marks, it darkens only what little the live lamps add and
// can hardly be seen; this is a flat piece just above the wall, as bright as
// the floor below it is lit.
render_mode unshaded, depth_draw_never, shadows_disabled;
uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable;
instance uniform vec3 lit = vec3(1.0);

void fragment() {
	vec4 texel = texture(picture, UV);
	ALBEDO = texel.rgb * lit;
	ALPHA = texel.a;
}
