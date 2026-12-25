shader_type spatial;
// Seen from both sides, as in the original: a frame is often a single sheet.
render_mode depth_prepass_alpha, cull_disabled;
#define CLEAR
#include "res://engine/world/baked.gdshaderinc"
