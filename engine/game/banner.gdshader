shader_type spatial;
render_mode cull_disabled;
// A hanging cloth. The original only moves it by a hair and lets light play over
// it between two colours; the slow swing is ShogoKai's own.
uniform sampler2D image : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 bright : source_color = vec4(1.0);
uniform vec4 dark : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec2 tile = vec2(1.0);
uniform float swing = 0.05; // metres at the free end
uniform float phase = 0.0;
varying float fold;

float wave(vec2 at, float t) {
	return sin(at.y * 5.0 - t * 1.7 + phase) * 0.6 + sin(at.x * 4.0 + at.y * 3.0 - t * 2.3 + phase * 1.7) * 0.4;
}

void vertex() {
	float loose = UV.y * UV.y; // it hangs from its top edge
	float here = wave(UV, TIME);
	VERTEX.y += here * swing * loose;
	float along = (wave(UV + vec2(0.0, 0.02), TIME) - here) / 0.02;
	NORMAL = normalize(vec3(0.0, 1.0, -along * swing * loose));
	fold = wave(UV * 1.6, TIME * 0.8);
}

void fragment() {
	vec3 cloth = texture(image, UV * tile).rgb * mix(dark.rgb, bright.rgb, 0.72 + 0.2 * fold);
	ALBEDO = cloth * 0.4;
	EMISSION = cloth * 0.55; // bright in itself, as in the original
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}
