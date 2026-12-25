class_name SkyView
extends SubViewport
## Draws the level's own sky diorama from a fixed point, following only the
## rotation of the player's camera. The main sky shader shows the result.

var follow: Camera3D
var layers := 0
var _camera := Camera3D.new()

func setup(haze: Color, props: Dictionary, level_fog: bool) -> void:
	own_world_3d = true
	use_hdr_2d = true
	size = Vector2i(1600, 900)
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	process_priority = 1000 # after the player has moved
	_camera.near = 0.01
	_camera.far = 500.0
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_camera)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = haze if level_fog and props.get("SkyFog", false) else Color.BLACK
	if level_fog and props.get("SkyFog", false):
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_light_color = haze.linear_to_srgb() # the view holds screen colours
		env.fog_density = 1.0
		env.fog_depth_begin = props.get("SkyFogNearZ", 0.0) * LevelBuilder.UNIT
		env.fog_depth_end = maxf(props.get("SkyFogFarZ", 500.0) * LevelBuilder.UNIT, env.fog_depth_begin + 0.1)
	var node := WorldEnvironment.new()
	node.environment = env
	add_child(node)

func add_layer(mesh: ArrayMesh) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	add_child(instance)
	layers += 1

func _process(_delta: float) -> void:
	if not is_instance_valid(follow) or not follow.is_inside_tree():
		return
	_camera.basis = follow.get_global_transform_interpolated().basis.orthonormalized()
	_camera.fov = follow.fov
	var wanted := Vector2i(follow.get_viewport().get_visible_rect().size)
	if wanted != size and wanted.x > 0 and wanted.y > 0:
		size = wanted
