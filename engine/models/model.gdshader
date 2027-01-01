shader_type spatial;
// Characters, weapons and props. The light where they stand comes from
// body_light.gd. Of it a face shows half, and up to a quarter more or less by the
// way it points: the original shades every body alike, as if from above, in every
// level. Live light adds to their shape.
// With "Models shaped by light" that one shading gives way to a light of their
// own, the key: it stands where the lamps of the level near them are and has
// their colour, see Stage.key_at, and under a sun it is the sun. The side turned
// to it is bright, the other keeps the light of the place, a little less of it
// from below than from above; metal glints, and a thin bright edge parts the body
// from what lies behind it.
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
uniform bool formed = false; // "Models shaped by light"
// All of these are ShogoKai's own, for "Models shaped by light". They are set so
// that a body is about as bright as the original's one shading leaves it, see
// SCREEN and LIT_FROM below: as bright on the side turned to the light, and not
// as dark on the other.
const float ROOM = 0.09; // of the light of the place, what a body shows on every side before the key adds to it
const float UNDER = 0.68; // of that, what a face turned to the floor keeps
const float KEY = 2.2; // times that, what the key adds to a face turned full to it
const float OUTLINE = 0.45; // and to an edge seen from the side, on the lit half
const float FRONT = 0.5; // and what a face turned to the eye gets besides, so that the side in the shade is round too
const float SHADE_SIDE = 1.0; // under a sun: of the light in the shade, what the side turned from the sun keeps
const float SUN_SIDE = 3.4; // and how many times the sunny light the side turned to it gets
const float RELIEF = 0.6; // how deep the relief of a skin is taken to be
// Weapons in view are drawn in front of the level, so they never poke into walls,
// and always at the original's angle of view, whatever the camera uses.
uniform bool in_hand = false;
uniform float hand_view = 1.5023; // 1 / tan(half of 67.3 degrees)
instance uniform vec4 tint = vec4(1.0); // the light here; a Color for one instance arrives as light, not as screen colours
instance uniform vec4 key = vec4(0.0, 1.0, 0.0, 0.0); // the way towards the key in the scene, and how strong it is
instance uniform vec4 key_tint = vec4(1.0); // its colour, which arrives as light too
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
varying vec3 place;
varying vec3 facing;
varying vec3 own; // the place on the body, in the pose it is in

// How much of a light a face gets that is turned "facing" towards it, from 1 full
// on to -1 away. It reaches round to the far side and ends there softly: the
// bodies have few faces, and a hard line between light and dark would show each.
float turned(float facing_it) {
	float part = clamp(facing_it * 0.5 + 0.5, 0.0, 1.0);
	return part * part;
}

// The bright spot a light leaves on a face, small and strong on polished metal,
// wide and faint on cloth and skin. "half_way" lies between the light and the eye.
float glint(vec3 normal, vec3 half_way, float polish) {
	return pow(max(dot(normal, half_way), 0.0), mix(10.0, 44.0, polish)) * mix(0.05, 0.8, polish);
}

float struck(vec4 hit, vec4 way) {
	if (way.w <= 0.0) {
		return 0.0;
	}
	vec3 from = own - hit.xyz;
	float along = dot(from, way.xyz);
	return way.w * (1.0 - smoothstep(0.45, 1.0, length(from - way.xyz * along) / hit.w)) * step(-hit.w, along);
}

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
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
	vec3 pressed = texture(relief, UV).rgb;
	vec3 mirrored = reflect(-VIEW, NORMAL);
	vec3 shine = texture(chrome, vec2(mirrored.x, -mirrored.y) * 0.5 + 0.5).rgb;
	vec3 skin = texel.rgb * pow(mix(vec3(1.0), shine, polish), vec3(2.2));
	vec3 marks = vec3(struck(hit_a, way_a), struck(hit_b, way_b), struck(hit_c, way_c));
	float mark = max(marks.x, max(marks.y, marks.z));
	vec3 ember = vec3(0.0);
	if (mark > 0.0) {
		mark = clamp(mark * (0.75 + 0.6 * texel.g), 0.0, 1.0); // ragged, like the picture under it
		skin = mix(skin, wound.rgb, mark * 0.92);
		ember = vec3(1.0, 0.35, 0.08) * wound.a * 1.6 * dot(pow(marks, vec3(6.0)), heat); // only the middle, and briefly
	}
	vec3 keyed = vec3(0.0); // what the key adds
	if (formed) {
		// The way the face looks in the scene, with the relief of its skin.
		vec2 lean = pressed.xy * 2.0 - 1.0;
		vec3 normal = normalize(mix(NORMAL, TANGENT * lean.x + BINORMAL * lean.y + NORMAL * sqrt(max(1.0 - dot(lean, lean), 0.0)), RELIEF));
		normal = normalize(mat3(INV_VIEW_MATRIX) * normal);
		vec3 eye = normalize(CAMERA_POSITION_WORLD - place);
		vec3 room = tint.rgb * ROOM;
		light_here = room * mix(UNDER, 1.0, normal.y * 0.5 + 0.5);
		float toward = turned(dot(normal, key.xyz));
		float edge = pow(1.0 - clamp(dot(normal, eye), 0.0, 1.0), 4.0) * smoothstep(0.1, 0.6, toward);
		float spot = glint(normal, normalize(key.xyz + eye), polish) * step(0.0, dot(normal, key.xyz));
		// Metal gives the light back in its own colour, half of it.
		vec3 sheen = mix(vec3(1.0), skin / max(max(skin.r, skin.g), max(skin.b, 0.04)), 0.5);
		float seen = clamp(dot(normal, eye), 0.0, 1.0);
		// The key has a colour of its own, that of its lamps: of the room's light it takes only how bright that is.
		float bright = max(room.r, max(room.g, room.b));
		keyed = key_tint.rgb * key.w * bright * (skin * (KEY * toward + OUTLINE * edge) + sheen * spot) + room * skin * FRONT * seen * seen;
	}
	ALBEDO = skin * light_here;
	// Under a sun the room's light comes with the sun's, see light(); the key is then a lamp near by.
	vec3 lit = ALBEDO * baked_glow + keyed * (baked_glow > 0.0 ? baked_glow : shaded);
	EMISSION = texture(glow_map, UV).rgb * glow + lit + texel.rgb * flash + ember;
	if (veil.a > 0.0) {
		if (baked_glow <= 0.0) {
			lit += ALBEDO * (shaded + sunny) * 0.5;
		}
		EMISSION += max(pow(mix(pow(lit, vec3(1.0 / 2.2)), veil.rgb, veil.a), vec3(2.2)) - lit, 0.0);
	}
	ROUGHNESS = mix(0.75, 0.32, polish);
	SPECULAR = mix(0.3, 0.8, polish);
	NORMAL_MAP = pressed;
	NORMAL_MAP_DEPTH = RELIEF;
}

void light() {
	float facing_it = dot(NORMAL, LIGHT);
	float lit = max(facing_it, 0.0) * ATTENUATION;
	float polish = clamp((0.75 - ROUGHNESS) / 0.43, 0.0, 1.0);
	float spot = formed ? glint(NORMAL, normalize(LIGHT + VIEW), polish) * step(0.0, facing_it) * ATTENUATION : 0.0;
	if (LIGHT_IS_DIRECTIONAL) {
		if (formed) {
			DIFFUSE_LIGHT += vec3(shaded * SHADE_SIDE + (sunny * SUN_SIDE - shaded * SHADE_SIDE) * turned(facing_it) * ATTENUATION);
			SPECULAR_LIGHT += vec3(spot * sunny) * dot(tint.rgb, vec3(1.0 / 3.0)) * ROOM;
		} else {
			DIFFUSE_LIGHT += vec3(mix(shaded, sunny, lit));
		}
	} else if (SPECULAR_AMOUNT < 0.1) { // a shot or a switched lamp reaches round the edges
		DIFFUSE_LIGHT += (0.35 + 0.65 * max(dot(NORMAL, LIGHT), 0.0)) * ATTENUATION * LIGHT_COLOR / PI * 0.7;
		SPECULAR_LIGHT += spot * LIGHT_COLOR / PI * 0.7;
	} else {
		DIFFUSE_LIGHT += lit * LIGHT_COLOR / PI * 0.2; // counted in the tint already: this only adds relief
		SPECULAR_LIGHT += spot * LIGHT_COLOR / PI * 0.7;
	}
}
