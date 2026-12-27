shader_type spatial;
// A loose piece of something that broke, for levels lit by their baked light
// alone. No lamp of the scene reaches it there, and one flat colour would make
// it look cut out of paper: each side is as bright as the way it faces, under
// the light of the place where the thing broke.
render_mode unshaded, shadows_disabled;
uniform vec3 tone : source_color = vec3(0.4);
uniform float glow = 1.0;
varying vec3 facing;

void vertex() {
	facing = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	float lit = 0.58 + 0.42 * dot(facing / max(length(facing), 0.0001), normalize(vec3(0.35, 1.0, 0.25)));
	ALBEDO = tone * glow * lit;
}
