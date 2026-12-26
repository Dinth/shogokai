class_name SunBeams
extends SubViewport
## With "Sun beams" on: the sun's light streams past whatever stands before
## it. This small view draws the still parts of the level as the player's eye
## sees them, the sky white and all else black; a sheet over the player's view
## spreads the brightness found near the sun away from it, see
## sun_beams.gdshader. People, doors and the weapon in hand are not in it:
## the light passes them.

const SMALL := 4 ## how many times smaller than the screen this view is, each way
const STRENGTH := 1.2 ## of the sun's own colour, where the whole of it shines through

var sheet := MeshInstance3D.new()
var _camera := Camera3D.new()
var _look := ShaderMaterial.new()
var _builder: LevelBuilder

## Takes the level when all of it is built, the way to the sun and its colour.
func setup(builder: LevelBuilder, toward: Vector3, color: Color) -> void:
	_builder = builder
	own_world_3d = true
	size = Vector2i(400, 225)
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	positional_shadow_atlas_size = 0
	process_priority = 1000 # after the player has moved
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_camera)
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	# Without a sky of its own the level leaves holes where the sky is, and the plain sky shows there.
	air.background_color = Color.BLACK if builder.sky_view else Color.WHITE
	var around := WorldEnvironment.new()
	around.environment = air
	add_child(around)
	var dark := _flat(Color.BLACK)
	var bright := _flat(Color.WHITE)
	var clear := _flat(Color(0, 0, 0, 0))
	clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for body in builder.get_children():
		if not body is PhysicsBody3D or body is SlidingDoor or body is Spinner:
			continue
		for part in body.get_children():
			if not part is MeshInstance3D:
				continue
			var copy := MeshInstance3D.new()
			copy.mesh = part.mesh
			copy.transform = body.transform * part.transform
			copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if part.material_override == builder.sky_window:
				copy.material_override = bright
			else:
				for i in part.mesh.get_surface_count():
					var of := part.mesh.surface_get_material(i) as ShaderMaterial
					var glass: bool = of != null and of.shader != null and of.shader.resource_path.ends_with("baked_clear.gdshader")
					copy.set_surface_override_material(i, clear if glass else dark)
			add_child(copy)
	_look.shader = preload("res://engine/world/sun_beams.gdshader")
	_look.render_priority = 100 # over all else in the view
	_look.set_shader_parameter("open_sky", get_texture())
	_look.set_shader_parameter("toward", toward)
	_look.set_shader_parameter("tint", color)
	_look.set_shader_parameter("strength", STRENGTH)
	var all := QuadMesh.new()
	all.size = Vector2(2, 2)
	sheet.mesh = all
	sheet.material_override = _look
	sheet.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5) # in every view
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheet.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	sheet.ignore_occlusion_culling = true
	builder.add_child(sheet)

static func _flat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.disable_fog = true
	return m

func _process(_delta: float) -> void:
	var on: bool = Settings.values.get("sun_beams", true)
	var eye: Camera3D = _builder.watcher as Camera3D if is_instance_valid(_builder.watcher) else _builder.get_viewport().get_camera_3d()
	on = on and eye != null and eye.is_inside_tree()
	sheet.visible = on
	render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if not on:
		return
	_camera.global_transform = eye.get_global_transform_interpolated()
	_camera.fov = eye.fov
	_camera.near = eye.near
	_camera.far = eye.far
	_camera.h_offset = eye.h_offset
	_camera.v_offset = eye.v_offset
	var wanted := Vector2i(eye.get_viewport().get_visible_rect().size) / SMALL
	if wanted != size and wanted.x > 8 and wanted.y > 8:
		size = wanted
