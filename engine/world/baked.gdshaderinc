// Surfaces of the level, solid or (with CLEAR) see-through. The light baked into the level sets the brightness everywhere.
// Outdoors the live sun only moves each spot between a shaded and a sunny level,
// so nothing is lit twice and nothing falls to black.
#include "res://engine/world/crisp.gdshaderinc"
uniform sampler2D image : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D glow_map : source_color, hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D light_sheet : hint_default_white, filter_linear, repeat_disable;
global uniform float soft_light; // 1 when the baked light is read with a soft curve between its dots
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;
uniform float glow = 2.0;
uniform float shaded = 1.3; // matched to the original over four levels
uniform float sunny = 1.7;
uniform float baked_glow = 0.0; // baked light in levels without a sun
uniform vec4 veil = vec4(0.0); // thin fog over everything, in screen colours
uniform float lamp_share = 0.35; // lamps are baked in already; this adds their relief
uniform float cloud_strength = 0.0;
uniform float cloud_base = 0.25; // light left in the darkest shadow, measured
uniform float cloud_size = 25.6; // metres covered by one copy of the texture
uniform vec2 cloud_drift = vec2(0.0); // metres per second
uniform float metal = 0.0; // 1 when the picture is of bare or painted metal
instance uniform float moves = 0.0; // 1 for lifts, doors and fans: only their metal shines
uniform vec2 shift = vec2(0.0); // where a moving picture has got to
uniform vec2 stretch = vec2(1.0);
#ifdef CLEAR
uniform float opacity = 1.0;
uniform float polish = 0.0;
uniform float bright = 0.0; // glass that shines by itself
uniform float keep = 0.0; // for bars and grids: small copies of the picture would wash them out
#endif
varying vec3 place;
varying vec3 facing;
varying vec3 bare; // the surface without its baked light
varying float sheen;
varying vec3 baked; // that light, in screen colours
varying flat vec4 patch; // the dots of the light sheet that are this polygon's own

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = MODEL_NORMAL_MATRIX * NORMAL;
	patch = CUSTOM0;
}

// The baked light at a spot. The level stores a dot of it every half metre or
// so, and straight lines between the dots show the grid: a shadow's edge runs
// in steps. A soft curve through the neighbours rounds them. A polygon's light
// ends where its patch does, so towards the rim the plain reading takes over,
// which is also what keeps two polygons alike where they meet.
vec3 light_at(vec2 uv) {
	vec2 at = uv * vec2(textureSize(light_sheet, 0));
	vec2 first = patch.xy + 0.5;
	vec2 last = patch.zw + 0.5;
	if (patch.z + patch.w > 0.0) { // it has a picture of its own in the sheet
		// With MSAA a dot on a polygon's rim is worked out a little outside the
		// polygon, where the sheet holds some other polygon's light.
		at = clamp(at, first, last);
		uv = at / vec2(textureSize(light_sheet, 0));
	}
	vec3 plain = texture(light_sheet, uv).rgb;
	if (soft_light < 0.5) {
		return plain;
	}
	vec2 rim = min(at - first, last - at);
	float inside = smoothstep(0.0, 1.0, min(rim.x, rim.y));
	if (inside <= 0.0) {
		return plain;
	}
	vec2 base = floor(at - 0.5);
	vec2 f = at - 0.5 - base;
	vec2 w0 = (1.0 - f) * (1.0 - f) * (1.0 - f) / 6.0;
	vec2 w1 = (3.0 * f * f * f - 6.0 * f * f + 4.0) / 6.0;
	vec2 w3 = f * f * f / 6.0;
	vec2 w2 = 1.0 - w0 - w1 - w3;
	vec2 near = w0 + w1;
	vec2 far = w2 + w3;
	vec2 a = clamp(base - 0.5 + w1 / near, first, last) / vec2(textureSize(light_sheet, 0));
	vec2 b = clamp(base + 1.5 + w3 / far, first, last) / vec2(textureSize(light_sheet, 0));
	vec3 soft = near.y * (near.x * texture(light_sheet, vec2(a.x, a.y)).rgb + far.x * texture(light_sheet, vec2(b.x, a.y)).rgb)
		+ far.y * (near.x * texture(light_sheet, vec2(a.x, b.y)).rgb + far.x * texture(light_sheet, vec2(b.x, b.y)).rgb);
	return mix(plain, soft, inside);
}

void fragment() {
	vec2 spot = UV * stretch + shift;
	vec4 texel = read_crisp(image, spot);
#ifdef CLEAR
	ALPHA = clamp(texel.a * (1.0 + keep * max(textureQueryLod(image, spot).x, 0.0)), 0.0, 1.0) * opacity;
#endif
	vec3 a = abs(facing);
	vec2 at = a.y > 0.5 ? place.xz : (a.x > a.z ? place.zy : place.xy);
	vec3 base = texel.rgb * texture(grain, at * 0.6).rgb;
	// Close to, a second and finer grain keeps a wall from looking smooth as paint.
	float close = crisp * (1.0 - smoothstep(1.5, 7.0, length(VERTEX)));
	base *= 1.0 + (texture(grain, at * 3.1 + 0.37).r - 0.635) * 0.8 * close;
	// The picture lies in level axes, where north is the other way round.
	float cover = dot(texture(clouds, (vec2(place.x, -place.z) - cloud_drift * TIME) / cloud_size).rgb, vec3(0.2126, 0.7152, 0.0722));
	float shadow = mix(1.0, pow(cloud_base + cover, 2.2), cloud_strength);
	// A colour that runs from corner to corner comes out below nothing just
	// outside a polygon's dark side, and with MSAA a dot on the rim is worked out
	// there. A power of that is no number at all, and the lamp glow then spreads
	// the one dot over the view as a white bar.
	baked = max(COLOR.rgb, vec3(0.0)) * light_at(UV2);
	ALBEDO = base * pow(baked, vec3(2.2)) * shadow;
	bare = base / max(ALBEDO, 0.0005);
	EMISSION = texture(glow_map, spot).rgb * glow + ALBEDO * baked_glow;
	if (veil.a > 0.0) { // mixed in screen colours, like the original
		vec3 lit = ALBEDO * (baked_glow > 0.0 ? baked_glow : (shaded + sunny) * 0.5);
		EMISSION += max(pow(mix(pow(lit, vec3(1.0 / 2.2)), veil.rgb, veil.a), vec3(2.2)) - lit, 0.0);
	}
	ROUGHNESS = 0.9;
	SPECULAR = 0.25;
#ifdef CLEAR
	ROUGHNESS = mix(0.9, 0.2, polish);
#endif
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	// Bright, worn spots of the picture are smoother than dirt and seams.
	sheen = metal * moves * smoothstep(0.02, 0.35, dot(texel.rgb, vec3(0.2126, 0.7152, 0.0722)));
	ROUGHNESS = mix(ROUGHNESS, 0.3, sheen);
	SPECULAR = mix(SPECULAR, 0.7, sheen);
	NORMAL_MAP = texture(relief, spot).rgb;
#ifdef CLEAR
	// The original mixes glass with what lies behind it in screen colours. Mixed
	// as light, a faint pane would turn milky.
	if (bright > 0.0) {
		ALBEDO = vec3(0.0);
		EMISSION = texel.rgb * bright;
	}
	float cover_of = 1.0 - pow(1.0 - ALPHA, 2.2);
	float thin = pow(ALPHA, 2.2) / max(cover_of, 0.0001);
	ALBEDO *= thin;
	EMISSION *= thin;
	bare *= thin;
	ALPHA = cover_of;
#endif
}

void light() {
	float lit = max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += vec3(mix(shaded, sunny, lit));
	} else if (SPECULAR_AMOUNT < 0.1) { // a lamp that switches or pulses, see pulsing_lamp.gd
		vec3 lamp = pow(LIGHT_COLOR / PI / 5.0, vec3(1.0 / 2.2)) * ATTENUATION * smoothstep(0.0, 0.3, dot(NORMAL, LIGHT));
		vec3 both = min(baked + lamp, vec3(1.0));
		DIFFUSE_LIGHT += bare * max(pow(both, vec3(2.2)) - pow(baked, vec3(2.2)), 0.0) * max(baked_glow, shaded);
	} else {
		// Where the baked light is full already the lamp would light it a second
		// time, and a white floor would lose its pattern.
		float room = 1.0 - smoothstep(0.5, 1.0, max(baked.r, max(baked.g, baked.b)));
		DIFFUSE_LIGHT += lit * LIGHT_COLOR / PI * lamp_share * room;
		vec3 between = LIGHT + VIEW; // nothing at all with the lamp straight behind what is looked at
		float glint = pow(max(dot(NORMAL, between / max(length(between), 0.0001)), 0.0), 24.0);
		SPECULAR_LIGHT += sheen * glint * lit * LIGHT_COLOR / PI * 0.8 * max(baked.r, max(baked.g, baked.b));
	}
}
