shader_type spatial;
// Characters, weapons and props. The light where they stand comes from
// body_light.gd. Of it a face shows half, and up to a quarter more or less by the
// way it points: the original shades every body alike, as if from above, in every
// level. Live light adds to their shape.
#include "res://engine/world/crisp.gdshaderinc"
uniform sampler2D image : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D glow_map : source_color, hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D chrome : filter_linear_mipmap, repeat_enable; // what shiny metal mirrors, in screen colours
uniform float glow = 2.0;
uniform float shaded = 1.3;
uniform float sunny = 1.7;
uniform float baked_glow = 0.0;
uniform vec4 veil = vec4(0.0);
// Weapons in view are drawn in front of the level, so they never poke into walls,
// and always at the original's angle of view, whatever the camera uses.
uniform bool in_hand = false;
uniform float hand_view = 1.5023; // 1 / tan(half of 67.3 degrees)
instance uniform vec4 tint = vec4(1.0); // the light here; a Color for one instance arrives as light, not as screen colours
instance uniform float flash = 0.0; // brief glow when hit or picked up
// Up to three shots that struck it: a point on the way of each in the mesh's
// own space with half the width of its mark, and the way with how much of the
// mark is left. Where the line of a shot leaves the body, it shows as well.
instance uniform vec4 hit_a = vec4(0.0);
instance uniform vec4 way_a = vec4(0.0);
instance uniform vec4 hit_b = vec4(0.0);
instance uniform vec4 way_b = vec4(0.0);
instance uniform vec4 hit_c = vec4(0.0);
instance uniform vec4 way_c = vec4(0.0);
instance uniform vec3 heat = vec3(0.0); // how hot each still is
instance uniform vec4 wound = vec4(0.0); // the colour of a mark; a: whether it glows while hot
const float SCREEN = 0.82; // so that a body is as bright beside the level's walls as in the original
const vec3 LIT_FROM = vec3(0.2, 0.87, -0.45); // measured on white mechs in three levels
varying vec3 facing;
varying vec3 own; // the place on the body, in the pose it is in

float struck(vec4 hit, vec4 way) {
	if (way.w <= 0.0) {
		return 0.0;
	}
	vec3 from = own - hit.xyz;
	float along = dot(from, way.xyz);
	return way.w * (1.0 - smoothstep(0.45, 1.0, length(from - way.xyz * along) / hit.w)) * step(-hit.w, along);
}

void vertex() {
	own = VERTEX;
	facing = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	if (in_hand) {
		POSITION.xy *= hand_view / abs(PROJECTION_MATRIX[1][1]);
		POSITION.z = mix(POSITION.z, POSITION.w, 0.9);
	}
}

void fragment() {
	vec4 texel = read_crisp(image, UV);
	vec3 way = facing / max(length(facing), 0.0001); // never a way without a length: see baked.gdshaderinc on MSAA
	vec3 light_here = tint.rgb * pow(SCREEN * (0.5 + 0.25 * dot(way, LIT_FROM)), 2.2);
	float polish = 1.0 - texel.a; // the skins' masks mark shiny metal
	vec3 mirrored = reflect(-VIEW, NORMAL);
	vec3 shine = texture(chrome, vec2(mirrored.x, -mirrored.y) * 0.5 + 0.5).rgb;
	ALBEDO = texel.rgb * light_here * pow(mix(vec3(1.0), shine, polish), vec3(2.2));
	vec3 marks = vec3(struck(hit_a, way_a), struck(hit_b, way_b), struck(hit_c, way_c));
	float mark = max(marks.x, max(marks.y, marks.z));
	vec3 ember = vec3(0.0);
	if (mark > 0.0) {
		mark = clamp(mark * (0.75 + 0.6 * texel.g), 0.0, 1.0); // ragged, like the picture under it
		ALBEDO = mix(ALBEDO, wound.rgb * light_here, mark * 0.92);
		ember = vec3(1.0, 0.35, 0.08) * wound.a * 1.6 * dot(pow(marks, vec3(6.0)), heat); // only the middle, and briefly
	}
	EMISSION = texture(glow_map, UV).rgb * glow + ALBEDO * baked_glow + texel.rgb * flash + ember;
	if (veil.a > 0.0) {
		vec3 lit = ALBEDO * (baked_glow > 0.0 ? baked_glow : (shaded + sunny) * 0.5);
		EMISSION += max(pow(mix(pow(lit, vec3(1.0 / 2.2)), veil.rgb, veil.a), vec3(2.2)) - lit, 0.0);
	}
	ROUGHNESS = mix(0.75, 0.32, polish);
	SPECULAR = mix(0.3, 0.8, polish);
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = 0.6;
}

void light() {
	float lit = max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += vec3(mix(shaded, sunny, lit));
	} else if (SPECULAR_AMOUNT < 0.1) { // a shot or a switched lamp reaches round the edges
		DIFFUSE_LIGHT += (0.35 + 0.65 * max(dot(NORMAL, LIGHT), 0.0)) * ATTENUATION * LIGHT_COLOR / PI * 0.7;
	} else {
		DIFFUSE_LIGHT += lit * LIGHT_COLOR / PI * 0.2; // counted in the tint already: this only adds relief
	}
}
