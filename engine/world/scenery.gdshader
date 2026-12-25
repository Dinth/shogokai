shader_type spatial;
// Drawn over scenery that something carries along: it shows nothing itself, but
// marks the spots where a sky pane must not hide it, see sky_window.gdshader.
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled, cull_disabled;
stencil_mode write, 1;

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
