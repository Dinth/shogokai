class_name Flare
extends MeshInstance3D
## The glow around a lamp, or a flat picture in the level. Sizes were measured
## in the original.

const STEADY := 32 ## this part of the flags keeps the size on screen the same
const ACROSS := 2.0 ## level units for each dot of the picture at scale 1
const SHARE := 0.76 / 128.0 ## of the view's height for each dot, when steady

var _frames: Array[Texture2D] = []
var _fps := 1.0
var _clock := 0.0
var _look := ShaderMaterial.new()

func setup(o: Dictionary, stage: Stage) -> bool:
	var strip := stage.strip(Repairs.picture(o.get("Filename", "")))
	_frames.assign(strip.frames)
	if _frames.is_empty():
		return false
	_fps = maxf(strip.fps, 1.0)
	var dots := Vector2(_frames[0].get_size())
	var scaled := Vector2(o["ScaleX"], o["ScaleY"]) if o.has("ScaleX") else Vector2(o["Scale"].x, o["Scale"].y)
	# A sign belongs to its wall, whatever its flags say.
	var fixed: bool = o.get("Rotatable", false) or String(o.get("Filename", "")).to_lower().contains("signs")
	var steady: bool = int(o.get("AdditionalFlags", o.get("Flags", 0.0))) & STEADY != 0 and not fixed
	_look.shader = preload("res://engine/game/flare.gdshader")
	_look.set_shader_parameter("image", _frames[0])
	_look.set_shader_parameter("tint", Color(LevelBuilder._color(o["Color"]), o["Alpha"]))
	_look.set_shader_parameter("facing", not fixed)
	_look.set_shader_parameter("steady", steady)
	_look.set_shader_parameter("shine", 1.0 if fixed else 3.0)
	_look.set_shader_parameter("size", dots * scaled * (SHARE if steady else ACROSS * LevelBuilder.UNIT))
	var quad := QuadMesh.new()
	quad.material = _look
	mesh = quad
	var reach: float = 200.0 * SHARE * dots.y * scaled.y if steady else maxf((dots * scaled).length() * LevelBuilder.UNIT, 0.1)
	custom_aabb = AABB(Vector3.ONE * -reach, Vector3.ONE * reach * 2.0)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	set_process(_frames.size() > 1)
	return true

func receive(message: String, _from: Node3D) -> void:
	for order in Events.orders(message):
		match order[0]:
			"on", "show": visible = true
			"off", "hide": visible = false
			"destroy", "remove": queue_free()

func _process(delta: float) -> void:
	_clock += delta
	_look.set_shader_parameter("image", _frames[int(_clock * _fps) % _frames.size()])
