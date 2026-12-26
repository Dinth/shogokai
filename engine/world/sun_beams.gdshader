shader_type spatial;
render_mode unshaded, blend_add, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Sun beams: a sheet over the whole view that adds the light the air catches
// between the eye and what it sees. Each dot looks towards the sun's place on
// the screen and counts how much open sky near the sun lies on the way: much
// of it, and the sun shines through to here; little, and something stands
// before it. So the light streams past roofs and through gaps.
uniform sampler2D open_sky : filter_linear, repeat_disable, hint_default_black; // white where the sky shows, see SunBeams
uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 toward = vec3(0.0, 1.0, 0.0); // the way to the sun, in the level
uniform vec3 tint : source_color = vec3(1.0);
uniform float strength = 1.0;
uniform float halo = 0.55; // how far from the sun the sky still shines, in heights of the view
uniform float reach = 0.6; // how far a dot looks towards the sun, in heights of the view
varying flat vec2 sun_at; // on the screen
varying flat float ahead; // 1 with the sun before the eye, 0 with it beside or behind

void vertex() {
	vec3 way = normalize((VIEW_MATRIX * vec4(toward, 0.0)).xyz);
	vec4 spot = PROJECTION_MATRIX * vec4(way, 0.0);
	sun_at = spot.xy / max(spot.w, 0.05) * 0.5 + 0.5;
	ahead = smoothstep(0.1, 0.4, -way.z);
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	ALBEDO = vec3(0.0);
	if (ahead > 0.0) {
		vec2 shape = vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
		vec2 to_sun = sun_at - SCREEN_UV;
		float far = length(to_sun * shape);
		const int STEPS = 24;
		vec2 pace = to_sun * min(1.0, reach / max(far, 0.0001)) / float(STEPS);
		// each dot starts a little differently, or the steps would show as rings
		float shift = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		vec2 at = SCREEN_UV + pace * shift;
		float found = 0.0;
		float weight = 1.0;
		float all = 0.0;
		for (int i = 0; i < STEPS; i++) {
			float near_sun = 1.0 - clamp(length((sun_at - at) * shape) / halo, 0.0, 1.0);
			found += texture(open_sky, at).r * near_sun * near_sun * weight;
			all += weight;
			weight *= 0.95;
			at += pace;
		}
		// Little air lies between the eye and what is close, the weapon in hand above all.
		vec4 place = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth, SCREEN_UV).r, 1.0);
		float air = smoothstep(0.3, 10.0, -place.z / place.w);
		// Over the open sky itself it would only be a veil on the sky's picture.
		float veil = mix(1.0, 0.3, texture(open_sky, SCREEN_UV).r);
		ALBEDO = tint * (found / all) * strength * ahead * mix(0.2, 1.0, air) * veil;
	}
}
