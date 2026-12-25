shader_type sky;
// Generated haze and cloud sky, tinted by the level's own fog colour.
uniform vec3 horizon : source_color = vec3(0.6);
uniform vec3 zenith : source_color = vec3(0.2);
uniform float cover = 0.5;
// The level's own sky, when it has one. Reflections still use the haze colours.
uniform bool use_view = false;
uniform sampler2D sky_view : filter_linear, repeat_disable;
uniform vec4 veil = vec4(0.0); // fog over the whole sky, in screen colours

// The diorama is blended in screen colours, as the original did. This turns them
// back into light and undoes the tone curve (Reinhard, white at 4).
vec3 to_light(vec3 screen) {
	vec3 y = pow(clamp(screen, 0.0, 0.99), vec3(2.2));
	vec3 k = 1.0 - y;
	return 8.0 * (sqrt(k * k + y / 4.0) - k);
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 45758.5); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float sum = 0.0, amp = 0.5;
	for (int i = 0; i < 6; i++) { sum += amp * noise(p); p = p * 2.03 + 17.0; amp *= 0.5; }
	return sum;
}
void sky() {
	float up = max(EYEDIR.y, 0.0);
	vec3 col = mix(horizon, zenith, pow(up, 0.45));
	vec2 uv = EYEDIR.xz / (up + 0.12) * 1.6;
	float shape = fbm(uv + fbm(uv * 0.6) * 1.5);
	float cloud = smoothstep(1.0 - cover - 0.1, 1.0 - cover + 0.3, shape) * smoothstep(0.02, 0.3, up);
	vec3 sun = LIGHT0_ENABLED ? LIGHT0_COLOR : vec3(1.0);
	float toward = LIGHT0_ENABLED ? max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0) : 0.0;
	vec3 lit = mix(horizon * 1.35, sun, 0.35) * mix(1.0, 0.55, smoothstep(0.5, 0.9, shape));
	col = mix(col, lit, cloud * 0.85);
	col += sun * (pow(toward, 12.0) * 0.25 + pow(toward, 900.0) * 6.0 * (1.0 - cloud * 0.7));
	if (use_view && !AT_CUBEMAP_PASS) { col = to_light(mix(texture(sky_view, SCREEN_UV).rgb, veil.rgb, veil.a)); }
	COLOR = col;
}
