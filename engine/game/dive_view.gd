class_name DiveView
extends ColorRect
## What the player sees with their eyes under water: colour, haze and a slow sway.

var _env: Environment
var _before := {}
var _in: Medium

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var look := ShaderMaterial.new()
	look.shader = preload("res://engine/game/dive_view.gdshader")
	material = look
	visible = false

func dip(into: Medium, env: Environment) -> void:
	if into == _in:
		return
	if _in:
		for name_of: String in _before:
			_env.set(name_of, _before[name_of])
	_in = into
	visible = into != null
	if into == null or env == null:
		_before = {}
		return
	_env = env
	material.set_shader_parameter("tint", into.tint)
	var now := {"fog_enabled": true, "fog_mode": Environment.FOG_MODE_EXPONENTIAL, "fog_density": 2.0 / into.sight, "fog_height_density": 0.0,
		"fog_light_color": into.tint, "fog_light_energy": 0.05, "fog_sky_affect": 1.0, "fog_sun_scatter": 0.0}
	for name_of: String in now:
		_before[name_of] = env.get(name_of)
		env.set(name_of, now[name_of])
