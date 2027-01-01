class_name LevelBuilder
extends Node3D
## Turns a parsed world into meshes, collision, lights, fog, doors and lifts.

const UNIT := 0.02 ## metres per world unit
const MAX_SHADOWED_LIGHTS := 12
## With "Light shafts and smoke" on: how much more of the haze a lamp that shines
## one way lights than the level's air alone would show, a lamp that shines all
## round, and the sun. Set by eye: a cone under a ceiling lamp, a faint glow
## round a bulb, a little more air between far hills.
const SHAFT := 450.0
const CLOSE := 0.08 ## how much of a shaft is left for an eye right inside it, under the lamp
const HALO := 8.0
const CROWD := 8.0 ## metres within which lamps count as standing side by side
const SUN_HAZE := 10.0
## With "Distance haze and mist" on: how much of a far thing the air under an
## open sky hides at most, between which distances in metres, and how fast it
## comes and goes when the viewer steps out of doors or in.
const FAR_HAZE := 0.55
const HAZE_FROM := 20.0
const HAZE_TO := 260.0
const HAZE_TURN := 0.6
const ROOF_SQUARE := 256.0 ## level units along a square in the list of what lies overhead
## Matched to the original's ground brightness over 40 seconds of drifting shadow.
const SUN_ON_FLAT_GROUND := 0.22
## Object classes that own a piece of level geometry.
const SOLID_CLASSES := ["Door", "DestructableDoor", "RotatingDoor", "DestructableRotatingDoor", "Lift", "RotatingWorldModel"]
## Volumes the player passes through.
const OPEN_CLASSES := ["ClearWater", "BlueWater", "DirtyWater", "CorrosiveFluid", "Electricity", "EndlessFall",
	"Kato", "VolumeBrush", "WorldModelDebris", "Wind", "ZeroGravity", "Ladder", "OutsideDef"]

## How far outside a level part its object may stand, in level units.
const NEAR := 64.0

var spawn := Transform3D.IDENTITY
## Places that hurt, as [object, triangles].
var hazards: Array[Array] = []
## Water, ladders, wind and weightless places, as [object, triangles].
var media: Array[Array] = []
var _claimed := {}
var _parts_called := {} ## how many level parts carry each name
var spawn_body := "foot"
var stats := {"triangles": 0, "lights": 0, "doors": 0, "rounded": 0}
var materials: MaterialLibrary
var _light: LightSheet
var sky_view: SkyView
var _moving_rooms: Array[AABB] = [] ## the space each lift, door and fan passes through
var sky_window := ShaderMaterial.new() ## for surfaces that show the sky
var air: Environment
var use_original_sky := true
## Set before build(): the pictures as the game's files hold them, whatever "Enlarged textures" says.
var small_pictures := false
## The level files ask for thick haze, but the original as sold today shows none.
var level_fog := false
var _sky_color := Color.BLACK
var _ground_color := Color.BLACK ## of the ground painted on the sky, if any
var _sun := {}
var _props := {}
## Strength of lamps standing under open sky. Their light is already part of the
## baked shading, so at full strength they would count twice.
var open_air_lamps := 0.0
## Large animated surfaces as [area, centre, normal], used by capture tests.
var moving_spots: Array = []
## Level parts that an object in the level file controls, as [body, object, middle].
var parts: Array[Array] = []
## Which start point to use; the first one when empty.
var start_name := ""
var start := {}
var _clock := 0.0
var _shafts := {} ## lamps that shine one way, by the cube they stand in: [lamp, how much it lights the haze]
var _dimmed: Array[Array] = [] ## those turned down for an eye inside their shaft
var watcher: Node3D ## whose place counts for the air; the camera of the view when there is none
var beams: SunBeams ## where the level has a sun
var far_haze := false ## the level has an open sky, and haze for what lies far off under it
var _shell: WorldFile.Model
var _haze := 0.0 ## how much of that haze shows now, 0 to 1
var _haze_goal := 0.0
var _haze_wait := 0.0
var _roofs := {} ## the polygons of the shell that lie over each square of the level
var _ground_mist := 0.0 ## how fast the mist over a painted ground thickens downwards

static func to_godot(v: Vector3) -> Vector3:
	return Vector3(v.x, v.y, -v.z) * UNIT

## A turn stored in a level file, in this engine's axes. Depth runs the other
## way here, which turns round what goes about the other two axes and leaves a
## turn about depth itself as it is: the drawbridge of 05_LZ_MINOTAUR shows it,
## whose two halves meet over the trench only this way.
static func to_basis(euler: Vector3) -> Basis:
	return Basis.from_euler(Vector3(-euler.x, -euler.y, euler.z))

func _process(delta: float) -> void:
	_clock += delta
	materials.advance(_clock)
	var from: Node3D = watcher if is_instance_valid(watcher) else get_viewport().get_camera_3d()
	if from == null:
		return
	if not _shafts.is_empty():
		near_shafts(from.global_position)
	if far_haze:
		_haze_wait -= delta
		if _haze_wait <= 0.0:
			_haze_wait = 0.4
			_haze_goal = 1.0 if open_above(from.global_position) else 0.0
		_haze = move_toward(_haze, _haze_goal, delta * HAZE_TURN)
	if air == null or air.has_meta(DiveView.UNDER): # the water's own murk is in the air: see DiveView
		return
	if far_haze:
		air.fog_density = FAR_HAZE * _haze if Settings.values.get("haze", true) else 0.0
	if _ground_mist > 0.0:
		air.fog_height_density = _ground_mist if Settings.values.get("haze", true) else 0.0

## True where nothing but the sky is overhead. Asked several times a second,
## so only what covers that square of the level is looked at.
func open_above(place: Vector3) -> bool:
	if _roofs.is_empty():
		for i in _shell.polygon_points.size():
			var surface := _shell.surfaces[_shell.polygon_surface[i]]
			if absf(_shell.planes[surface.plane].normal.y) < 0.01:
				continue
			var low := Vector2(INF, INF)
			var high := -low
			for index in _shell.polygon_points[i]:
				var p := _shell.points[index]
				low = low.min(Vector2(p.x, p.z))
				high = high.max(Vector2(p.x, p.z))
			for x in range(floori(low.x / ROOF_SQUARE), floori(high.x / ROOF_SQUARE) + 1):
				for z in range(floori(low.y / ROOF_SQUARE), floori(high.y / ROOF_SQUARE) + 1):
					_roofs.get_or_add(Vector2i(x, z), []).append(i)
	var at := Vector3(place.x, place.y, -place.z) / UNIT
	return _under_sky(_shell, at, _roofs.get(Vector2i(floori(at.x / ROOF_SQUARE), floori(at.z / ROOF_SQUARE)), []))

## The level's file name lets known mistakes in it be put right.
func build(world: WorldFile, files: GameFiles, level: String) -> void:
	stats.repairs = Repairs.apply(level, world.objects)
	materials = MaterialLibrary.new(files)
	if small_pictures:
		materials.enlarging = false
	_shell = world.models[0]
	_light = LightSheet.new(world)
	materials.light_sheet = _light.texture
	var by_name := {}
	var sky_models := {}
	for o in world.objects:
		# Many unrelated objects share a default name, so only geometry owners count.
		if o["class"] in SOLID_CLASSES or o["class"] in OPEN_CLASSES:
			by_name.get_or_add(o.get("Name", ""), []).append(o)
		if o["class"] == "DemoSkyWorldModel":
			sky_models[o.get("Name", "")] = true
		elif o["class"] == "SkyPointer":
			sky_models[o.get("SkyObjectName", "")] = true
	for o in world.objects:
		if o["class"] == "WorldProperties":
			_props = o
			break
	if not level_fog:
		materials.veil = _veil("EnableFog", "FogNearZ", "FogFarZ")
	_read_sun(world)
	for m in world.models:
		_parts_called[m.name] = _parts_called.get(m.name, 0) + 1
	if use_original_sky: # before the parts with windows onto it
		_add_sky_layers(world)
	for m in world.models:
		if m.name == "" or not sky_models.has(m.name):
			_add_model(m, _owner_of(m, by_name.get(m.name, [])))
	_add_lights(world)
	_add_environment(world)
	stats.animated = materials.animated.size()
	stats.sky_layers = sky_view.layers if sky_view else 0
	for o in world.objects:
		if o["class"] == "GameStartPoint" and (start.is_empty() or o.get("Name", "").nocasecmp_to(start_name) == 0):
			start = o
	if not start.is_empty():
		spawn_body = Player.body_for_mode(start.get("PlayerMode", 0.0))
		spawn = Transform3D(to_basis(start["Rotation"]), to_godot(start["Pos"]))

## The original shows fog as if everything were right at the viewer. So only fog
## that starts behind the viewer is visible, as an even veil.
func _veil(switch: String, near: String, far: String) -> Color:
	var from: float = _props.get(near, 0.0)
	var to: float = _props.get(far, 0.0)
	if not _props.get(switch, false) or from >= 0.0 or to <= from:
		return Color(0, 0, 0, 0)
	return Color(_color(_props.get("FogColor", Vector3.ZERO)), -from / (to - from))

## Picks the object that controls a piece of geometry.
func _owner_of(m: WorldFile.Model, candidates: Array) -> Dictionary:
	if m.name == "" or candidates.is_empty():
		return {}
	if candidates.size() == 1:
		return candidates[0]
	# Shared name: a see-through brush is a volume, anything else is solid. Of
	# several that fit, the part belongs to the object standing in it.
	var see_through := m.surfaces.all(func(s: WorldFile.Surface) -> bool:
		return s.flags & (WorldFile.SURFACE_TRANSLUCENT | WorldFile.SURFACE_INVISIBLE) != 0)
	var box := AABB(m.points[0], Vector3.ZERO)
	for p in m.points:
		box = box.expand(p)
	# A few volumes look solid too; their object must stand right inside them.
	for wanted: Array in ([OPEN_CLASSES, SOLID_CLASSES] if see_through else [SOLID_CLASSES, OPEN_CLASSES]):
		var strict := not see_through and wanted == OPEN_CLASSES
		var best := {}
		var fitting := candidates.filter(func(o: Dictionary) -> bool: return o["class"] in wanted)
		# With one object for every part each part has its own, however far away.
		var paired: bool = fitting.size() == _parts_called.get(m.name, 0)
		var nearest := INF
		for o: Dictionary in fitting:
			var gap: float = o["Pos"].distance_to(box.get_center())
			if gap < nearest and (paired and not strict or box.grow(0.0 if strict else NEAR).has_point(o["Pos"])) and not _claimed.has(o):
				nearest = gap
				best = o
		if not best.is_empty():
			_claimed[best] = true
			return best
	return {}

func _add_model(m: WorldFile.Model, object: Dictionary) -> void:
	var tools := {}
	var windows := PackedVector3Array() # where the sky is seen
	var solid := PackedVector3Array()
	var floors := PackedByteArray()
	var skies := PackedByteArray() # which of the solid faces are sky: the sun shines through those
	# Walls that only stop the player, and zones of wind, water, current or danger.
	# Water that shows has a surface of its own, see _add_surface.
	var unseen: bool = not object.get("Visible", true)
	# Pipes, columns and arches are lit as the round things they stand for, if the player wants that.
	var rounding: Rounding = Rounding.new(m) if Settings.values.get("round", true) and not unseen else null
	for i in m.polygon_points.size():
		var s := m.surfaces[m.polygon_surface[i]]
		var outline := m.polygon_points[i]
		if s.flags & WorldFile.SURFACE_SOLID:
			for j in range(2, outline.size()):
				floors.append(materials.floor_kind(m.textures[s.texture]))
				skies.append(1 if s.flags & WorldFile.SURFACE_SKY else 0)
				for k in [0, j - 1, j]:
					solid.append(to_godot(m.points[outline[k]]))
		if s.flags & WorldFile.SURFACE_SKY and not s.flags & WorldFile.SURFACE_INVISIBLE and not unseen:
			for j in range(2, outline.size()):
				for k in [0, j - 1, j]:
					windows.append(to_godot(m.points[outline[k]]))
		if unseen or s.flags & (WorldFile.SURFACE_INVISIBLE | WorldFile.SURFACE_SKY):
			continue
		var path := m.textures[s.texture]
		if path.get_file().to_lower() in ["invisible.dtx", "default"]:
			continue
		var material := materials.material(path, s.flags, s.effect, s.effect_args)
		if path.get_extension().to_lower() == "spr" or s.effect.to_lower() in ["pan", "warble", "rotate"]:
			var centre := Vector3.ZERO
			for index in outline:
				centre += to_godot(m.points[index]) / outline.size()
			var spread := to_godot(m.points[outline[0]]).distance_to(to_godot(m.points[outline[outline.size() / 2]]))
			var facing := m.planes[s.plane].normal
			moving_spots.append([spread, centre, Vector3(facing.x, facing.y, -facing.z)])
		var tool: SurfaceTool = tools.get(material)
		if tool == null:
			tool = SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			tool.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
			tool.set_material(material)
			tools[material] = tool
		var size := materials.texture_size(path)
		var n := m.planes[s.plane].normal
		var patch := _light.patch(m, i) # where its light lies, for reading it softly
		var curved := rounding != null and rounding.curve[i] >= 0
		if curved:
			stats.rounded += 1
		for j in range(2, outline.size()):
			for k in [0, j - 1, j]:
				var p := m.points[outline[k]]
				if curved:
					n = rounding.normal(i, k)
				tool.set_normal(Vector3(n.x, n.y, -n.z))
				tool.set_uv(Vector2(s.u_axis.dot(p - s.origin), s.v_axis.dot(p - s.origin)) / size)
				tool.set_color(Color.WHITE if _light.has_picture(m, i) else rounding.tint(i, k) if curved else m.polygon_tint[i][k])
				tool.set_uv2(_light.uv(m, i, p))
				tool.set_custom(0, patch)
				tool.add_vertex(to_godot(p))
			stats.triangles += 1
	var hurts: bool = object.get("Damage", 0.0) > 0.0 and object["class"] in OPEN_CLASSES
	if hurts or Medium.fits(object):
		var faces := PackedVector3Array()
		for outline in m.polygon_points:
			for j in range(2, outline.size()):
				for k in [0, j - 1, j]:
					faces.append(to_godot(m.points[outline[k]]))
		if hurts:
			hazards.append([object, faces])
		if Medium.fits(object):
			media.append([object, faces])
	# Some liquids have no visible faces of their own, only a moving surface.
	if tools.is_empty() and object.get("ShowSurface", false):
		_add_surface(m, object, tools)
	var body: PhysicsBody3D
	var slides: bool = object.get("MoveDist", 0.0) != 0.0 and object.get("MoveDir", Vector3.ZERO) != Vector3.ZERO \
			or object.get("RotationAngles", Vector3.ZERO) != Vector3.ZERO
	var kind: String = object.get("class", "")
	var spins: bool = kind == "RotatingWorldModel" \
			and (object.get("XAxisRevTime", 0.0) > 0.0 or object.get("YAxisRevTime", 0.0) > 0.0 or object.get("ZAxisRevTime", 0.0) > 0.0)
	if slides:
		var door := SlidingDoor.new()
		door.setup(m, object)
		body = door
		stats.doors += 1
	elif spins:
		var spinner := Spinner.new()
		spinner.setup(object)
		body = spinner
	elif kind != "":
		body = Breakable.new()
	else:
		body = StaticBody3D.new()
	if kind != "":
		body.home = Transform3D(to_basis(object["Rotation"]), to_godot(object["Pos"]))
		var middle := Vector3.ZERO
		for p in m.points:
			middle += to_godot(p) / m.points.size()
		parts.append([body, object, middle])
	body.name = m.name if m.name != "" else "Shell"
	add_child(body, true)
	if not tools.is_empty():
		var mesh := ArrayMesh.new()
		for tool: SurfaceTool in tools.values():
			tool.generate_tangents()
			tool.commit(mesh)
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC if slides or spins else GeometryInstance3D.GI_MODE_STATIC
		body.add_child(instance)
		if slides or spins:
			instance.set_instance_shader_parameter("moves", 1.0)
			var room := mesh.get_aabb()
			_moving_rooms.append(room.merge(AABB(room.position + body.travel(), room.size)) if slides else room)
	if not windows.is_empty() and sky_view:
		var shape := []
		shape.resize(Mesh.ARRAY_MAX)
		shape[Mesh.ARRAY_VERTEX] = windows
		var pane := MeshInstance3D.new()
		pane.mesh = ArrayMesh.new()
		pane.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, shape)
		pane.material_override = sky_window
		pane.gi_mode = GeometryInstance3D.GI_MODE_DISABLED # the real sky keeps lighting the level
		pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(pane)
		stats.sky_windows = stats.get("sky_windows", 0) + windows.size() / 3
	if not solid.is_empty() and object.get("Solid", true) and not object.get("class", "") in OPEN_CLASSES:
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(solid)
		var collider := CollisionShape3D.new()
		collider.shape = shape
		body.add_child(collider)
		body.set_meta(&"floors", floors)
		body.set_meta(&"skies", skies)

## The top of a liquid, with the picture, colours and size its object asks for.
func _add_surface(m: WorldFile.Model, object: Dictionary, tools: Dictionary) -> void:
	var top := -INF
	for p in m.points:
		top = maxf(top, p.y)
	var path: String = object.get("SpriteSurfaceName", "")
	var tint := (_color(object["SurfaceColor1"]) + _color(object["SurfaceColor2"])) * 0.5
	var material := materials.surface_material(path, Color(tint, object.get("SurfaceAlpha", 1.0)), object["class"] == "Kato")
	if material == null:
		return
	var tile := materials.texture_size(path) * Vector2(object["XScaleMin"] + object["XScaleMax"], object["YScaleMin"] + object["YScaleMax"]) * 0.5
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(material)
	var faces := 0
	for i in m.polygon_points.size():
		var outline := m.polygon_points[i]
		if m.planes[m.surfaces[m.polygon_surface[i]].plane].normal.y < 0.9 or m.points[outline[0]].y < top - 1.0:
			continue
		faces += 1
		for j in range(2, outline.size()):
			for k in [0, j - 1, j]:
				var p := m.points[outline[k]]
				tool.set_normal(Vector3.UP)
				tool.set_uv(Vector2(p.x, p.z) / tile)
				tool.set_uv2(Vector2.ZERO)
				tool.set_color(Color.WHITE)
				tool.add_vertex(to_godot(p))
	if faces > 0:
		tools[material] = tool

## Finds the sun, and works out where it stands from the baked shading.
func _read_sun(world: WorldFile) -> void:
	var props := {}
	for o in world.objects:
		if o["class"] == "GlobalDirLight" and _sun.is_empty():
			_sun = o
		elif o["class"] == "WorldProperties" and props.is_empty():
			props = o
	if _sun.is_empty():
		return
	materials.outdoor = {
		"texture": props.get("PanSkyTexture", "") if props.get("PanSky", false) else "",
		"strength": 1.0,
		"cloudy": world.models[0].surfaces.any(func(s: WorldFile.Surface) -> bool: return s.flags & WorldFile.SURFACE_CLOUDED != 0),
		"size": props.get("PanSkyScaleX", 10.0) * UNIT,
		"drift": -Vector2(props.get("PanSkyOffsetX", 0.0), props.get("PanSkyOffsetZ", 0.0)) * UNIT,
	}
	var normals := PackedVector3Array()
	var light := PackedFloat32Array()
	var shell := world.models[0]
	for i in range(0, shell.polygon_points.size(), maxi(1, shell.polygon_points.size() / 900)):
		var s := shell.surfaces[shell.polygon_surface[i]]
		if s.flags & (WorldFile.SURFACE_INVISIBLE | WorldFile.SURFACE_SKY | WorldFile.SURFACE_BRIGHT | WorldFile.SURFACE_TRANSLUCENT):
			continue
		var sum := 0.0
		for value in shell.polygon_light[i]:
			sum += value
		normals.append(shell.planes[s.plane].normal)
		light.append(sum / shell.polygon_light[i].size())
	var best := 0.0
	_sun.toward = Vector3(0.6, 0.55, -0.55).normalized()
	for height in [40.0, 50.0, 65.0]:
		for turn in range(0, 360, 20):
			var d := Vector3(sin(deg_to_rad(turn)) * cos(deg_to_rad(height)), sin(deg_to_rad(height)), cos(deg_to_rad(turn)) * cos(deg_to_rad(height)))
			var a := 0.0; var b := 0.0; var aa := 0.0; var bb := 0.0; var ab := 0.0
			for i in normals.size():
				var x := maxf(0.0, normals[i].dot(d))
				a += x; b += light[i]; aa += x * x; bb += light[i] * light[i]; ab += x * light[i]
			var n := float(normals.size())
			var match_up := (n * ab - a * b) / sqrt(maxf((n * aa - a * a) * (n * bb - b * b), 1e-9))
			if match_up > best:
				best = match_up
				_sun.toward = d

## Builds the sky diorama around its marked viewpoint.
func _add_sky_layers(world: WorldFile) -> void:
	var order := {}
	var eye := Vector3.ZERO
	var best := -1.0
	var props := {}
	var turned := {} # part -> how its object turns it, around its own place
	for o in world.objects:
		if o["class"] == "WorldProperties" and props.is_empty():
			props = o
		if not o["class"] in ["DemoSkyWorldModel", "SkyPointer"]:
			continue
		if o["class"] == "DemoSkyWorldModel":
			turned[o.get("Name", "")] = Transform3D(to_basis(o["Rotation"]), to_godot(o["Pos"])) * Transform3D(Basis.IDENTITY, -to_godot(o["Pos"]))
		var is_pointer: bool = o["class"] == "SkyPointer"
		order[o.get("SkyObjectName" if is_pointer else "Name", "")] = int(o.get("Index", 0.0))
		# Pointers with a size mark the viewpoint; the main sky object is a fallback.
		var rank: float = o.get("Index", 0.0) + (100.0 if is_pointer else 0.0)
		if o.get("SkyDims", Vector3.ZERO) != Vector3.ZERO and rank > best:
			best = rank
			eye = o["Pos"]
	if order.is_empty() or best < 0.0:
		return
	var view := SkyView.new()
	view.setup(_color(props.get("FogColor", Vector3(110, 120, 135))), props, level_fog)
	var ceilings := 0
	var ground := {} # picture -> layer, for the ground painted far below
	for m in world.models:
		if m.name == "" or not order.has(m.name):
			continue
		var tools := {}
		for i in m.polygon_points.size():
			var s := m.surfaces[m.polygon_surface[i]]
			var path := m.textures[s.texture]
			if s.flags & WorldFile.SURFACE_INVISIBLE or path.get_file().to_lower() == "invisible.dtx":
				continue
			if m.planes[s.plane].normal.y < -0.5: # seen from below
				_sky_color += materials.average_color(path) * (m.polygon_tint[i][0] if path in materials.missing else Color.WHITE)
				ceilings += 1
			elif m.planes[s.plane].normal.y > 0.5:
				ground[path] = [order[m.name], s.flags & WorldFile.SURFACE_TRANSLUCENT != 0, Color.WHITE if s.flags & WorldFile.SURFACE_BRIGHT else m.polygon_tint[i][0]]
			var material := materials.sky_material(path, s.flags, s.effect, s.effect_args, order[m.name])
			if not tools.has(material):
				tools[material] = SurfaceTool.new()
				tools[material].begin(Mesh.PRIMITIVE_TRIANGLES)
				tools[material].set_material(material)
			var tool: SurfaceTool = tools[material]
			var size := materials.texture_size(path)
			var outline := m.polygon_points[i]
			for j in range(2, outline.size()):
				for k in [0, j - 1, j]:
					var p := m.points[outline[k]]
					tool.set_uv(Vector2(s.u_axis.dot(p - s.origin), s.v_axis.dot(p - s.origin)) / size)
					tool.set_color(Color.WHITE if s.flags & WorldFile.SURFACE_BRIGHT else m.polygon_tint[i][k])
					tool.add_vertex(turned.get(m.name, Transform3D.IDENTITY) * to_godot(p) - to_godot(eye))
		if not tools.is_empty():
			var mesh := ArrayMesh.new()
			for tool: SurfaceTool in tools.values():
				tool.commit(mesh)
			view.add_layer(mesh)
	if view.layers == 0:
		view.free()
		return
	_sky_color = _sky_color / maxf(ceilings, 1.0)
	var layers := ground.keys()
	layers.sort_custom(func(a: String, b: String) -> bool: return ground[a][0] < ground[b][0])
	for path: String in layers:
		var over := materials.average_cover(path)
		_ground_color = over * ground[path][2] + _ground_color * (1.0 - over.a if ground[path][1] else 0.0)
	sky_view = view
	add_child(view)

static func _color(v: Vector3) -> Color:
	return Color(v.x / 255.0, v.y / 255.0, v.z / 255.0)

## True when the first visible surface straight above a point is sky, or there is
## none. Invisible barriers are skipped: several levels have one below the sky.
func _under_sky(shell: WorldFile.Model, at: Vector3, among: Variant = null) -> bool:
	var nearest := INF
	var sky := true
	for i: int in (range(shell.polygon_points.size()) if among == null else among):
		var surface := shell.surfaces[shell.polygon_surface[i]]
		if surface.flags & WorldFile.SURFACE_INVISIBLE and not surface.flags & WorldFile.SURFACE_SKY:
			continue
		var normal: Vector3 = shell.planes[surface.plane].normal
		if absf(normal.y) < 0.01:
			continue
		var outline := shell.polygon_points[i]
		var height := at.y + (shell.points[outline[0]] - at).dot(normal) / normal.y
		if height <= at.y or height >= nearest:
			continue
		var inside := false
		var a: Vector3 = shell.points[outline[-1]]
		for index in outline:
			var b: Vector3 = shell.points[index]
			if (a.z > at.z) != (b.z > at.z) and at.x < (b.x - a.x) * (at.z - a.z) / (b.z - a.z) + a.x:
				inside = not inside
			a = b
		if inside:
			nearest = height
			sky = surface.flags & WorldFile.SURFACE_SKY != 0
	return sky

func _add_lights(world: WorldFile) -> void:
	var lamps: Array[Light3D] = []
	var shafts: bool = Settings.values.get("shafts", true)
	stats.open_air_lamps = 0
	for o in world.objects:
		var lamp: Light3D
		if not (o.get("Pos", Vector3.ZERO) as Vector3).is_finite(): # one lamp in 35_FORTRESS
			continue
		if o["class"] == "Light" or o["class"] == "ObjectLight":
			var omni := OmniLight3D.new()
			omni.omni_range = o["LightRadius"] * UNIT
			omni.light_color = _color(o["LightColor"])
			# Level lights were placed for a gentle fade to a fixed radius.
			omni.omni_attenuation = 0.4
			lamp = omni
		elif o["class"] == "DirLight":
			var spot := SpotLight3D.new()
			spot.spot_range = o["LightRadius"] * UNIT
			spot.spot_angle = clampf(o["FOV"] * 0.5, 1.0, 89.0)
			spot.light_color = _color(o["InnerColor"])
			spot.spot_attenuation = 0.4
			lamp = spot
		else:
			continue
		lamp.light_energy = 5.0 * o.get("BrightScale", 1.0)
		lamp.light_indirect_energy = 2.0
		if not _sun.is_empty() and _under_sky(world.models[0], o["Pos"]):
			lamp.light_energy *= open_air_lamps
			stats.open_air_lamps += 1
			if lamp.light_energy <= 0.0:
				lamp.free()
				continue
		lamp.position = to_godot(o["Pos"])
		lamp.basis = to_basis(o["Rotation"])
		add_child(lamp)
		lamps.append(lamp)
	# Shadows go first to lamps that shine on something that moves: there they show.
	var worth := {}
	for lamp in lamps:
		var reach := lamp.get_param(Light3D.PARAM_RANGE)
		var near := _moving_rooms.any(func(room: AABB) -> bool: return lamp.position.distance_to(lamp.position.clamp(room.position, room.end)) < reach * 0.7)
		worth[lamp] = reach + (1000.0 if near else 0.0)
	lamps.sort_custom(func(a: Light3D, b: Light3D) -> bool: return worth[a] > worth[b])
	if shafts:
		_light_haze(lamps)
	for lamp in lamps.slice(0, MAX_SHADOWED_LIGHTS):
		lamp.shadow_enabled = true
		lamp.light_size = 0.12 # sharp at the foot of a thing, softer further away
	stats.lights = lamps.size()

## Lets the lamps light the haze of the level. It is thin, so what a lamp lights
## of it has to count for much more than the air alone would show; and a row
## of lamps side by side has to count as one, or a lit hall turns white.
func _light_haze(lamps: Array[Light3D]) -> void:
	var squares := {} # lamps by the cube of the level they stand in
	for lamp in lamps:
		squares.get_or_add(Vector3i((lamp.position / CROWD).floor()), []).append(lamp)
	for lamp in lamps:
		var reach := minf(lamp.get_param(Light3D.PARAM_RANGE), CROWD)
		var crowd := 0.0
		var cube := Vector3i((lamp.position / CROWD).floor())
		for x in range(-1, 2):
			for y in range(-1, 2):
				for z in range(-1, 2):
					for other: Light3D in squares.get(cube + Vector3i(x, y, z), []):
						if (other is SpotLight3D) == (lamp is SpotLight3D):
							var both := reach + minf(other.get_param(Light3D.PARAM_RANGE), CROWD)
							crowd += clampf(2.0 * (1.0 - lamp.position.distance_to(other.position) / both), 0.0, 1.0)
		lamp.light_volumetric_fog_energy = (SHAFT if lamp is SpotLight3D else HALO) / maxf(crowd, 1.0)
		if lamp is SpotLight3D:
			_shafts.get_or_add(cube, []).append([lamp, lamp.light_volumetric_fog_energy])

## A shaft seen from inside it is a veil over everything near. So a lamp lights
## the haze less for an eye that is within its cone and close to it, and as
## much as ever for one that looks at the shaft from outside or from afar.
func near_shafts(eye: Vector3) -> void:
	for pair in _dimmed:
		pair[0].light_volumetric_fog_energy = pair[1]
	_dimmed.clear()
	var cube := Vector3i((eye / CROWD).floor())
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				for pair: Array in _shafts.get(cube + Vector3i(x, y, z), []):
					var lamp: SpotLight3D = pair[0]
					var to := eye - lamp.position
					var far := to.length()
					var near := 1.0 - smoothstep(0.5, 1.0, far / minf(lamp.spot_range, CROWD))
					if near <= 0.0:
						continue
					var off := rad_to_deg((-lamp.basis.z).angle_to(to)) if far > 0.01 else 0.0
					var less := near * (1.0 - smoothstep(lamp.spot_angle, lamp.spot_angle + 25.0, off))
					if less > 0.0:
						lamp.light_volumetric_fog_energy = pair[1] * lerpf(1.0, CLOSE, less)
						_dimmed.append(pair)

## Some cities stand on nothing: the ground far below is painted on the sky, and
## the buildings stop short of it. Returns the height where mist should begin to
## hide that and the height where they stop, or zero when the level has no such
## place. A pit above a floor of sky counts, and so does a slab the buildings
## stand on that ends at walls of sky, where the level lets one fall to it.
func _painted_ground(world: WorldFile) -> Vector2:
	var shell := world.models[0]
	var floor_at := INF
	var lowest := INF
	var sky_from := INF ## where the lowest wall of sky begins
	for i in shell.polygon_points.size():
		var s := shell.surfaces[shell.polygon_surface[i]]
		if s.flags & WorldFile.SURFACE_SKY:
			if shell.planes[s.plane].normal.y > 0.9:
				floor_at = minf(floor_at, shell.points[shell.polygon_points[i][0]].y)
			elif absf(shell.planes[s.plane].normal.y) < 0.5:
				for index in shell.polygon_points[i]:
					sky_from = minf(sky_from, shell.points[index].y)
		elif not s.flags & WorldFile.SURFACE_INVISIBLE:
			for index in shell.polygon_points[i]:
				lowest = minf(lowest, shell.points[index].y)
	for o in world.objects:
		if o["class"] != "EndlessFall":
			continue
		for m in world.models:
			if m.name != o["Name"]:
				continue
			var bottom := INF
			var top := -INF
			for p in m.points:
				bottom = minf(bottom, p.y)
				top = maxf(top, p.y)
			if floor_at < lowest and lowest < bottom - 500.0:
				return Vector2(bottom, lowest)
			if floor_at == INF and sky_from <= lowest + 64.0 and bottom <= lowest + 64.0 and top > lowest:
				return Vector2(top + (top - lowest), lowest) # as deep again above the fall as the fall is
	return Vector2.ZERO

## The light that shows as this screen colour after the tone curve, as in sky.gdshader.
static func _as_light(screen: Color) -> Color:
	var light := Color.BLACK
	for i in 3:
		var y := pow(clampf(screen[i], 0.0, 0.99), 2.2)
		light[i] = 8.0 * (sqrt((1.0 - y) * (1.0 - y) + y / 4.0) - (1.0 - y))
	return light

func _add_environment(world: WorldFile) -> void:
	var props := {}
	var sun := _sun
	for o in world.objects:
		if o["class"] == "WorldProperties" and props.is_empty():
			props = o
	var haze := _color(props.get("FogColor", Vector3(110, 120, 135)))
	if sky_view and not level_fog:
		var gray := _sky_color.get_luminance()
		haze = Color(_sky_color.r, _sky_color.g, _sky_color.b).lerp(Color(gray, gray, gray), 0.5)
	var env := Environment.new()
	var sky_material := ShaderMaterial.new()
	sky_material.shader = preload("res://engine/world/sky.gdshader")
	sky_material.set_shader_parameter("horizon", haze)
	sky_material.set_shader_parameter("zenith", haze.lerp(Color(0.16, 0.24, 0.38), 0.65))
	if sky_view:
		sky_material.set_shader_parameter("use_view", true)
		var veil := Color(0, 0, 0, 0) if level_fog else _veil("SkyFog", "SkyFogNearZ", "SkyFogFarZ")
		sky_material.set_shader_parameter("veil", Vector4(veil.r, veil.g, veil.b, veil.a))
		sky_material.set_shader_parameter("sky_view", sky_view.get_texture())
		sky_window.shader = preload("res://engine/world/sky_window.gdshader")
		sky_window.render_priority = -100 # after the scenery, before glass
		sky_window.set_shader_parameter("veil", Vector4(veil.r, veil.g, veil.b, veil.a))
		sky_window.set_shader_parameter("sky_view", sky_view.get_texture())
	env.sky = Sky.new()
	env.sky.sky_material = sky_material
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.25
	# The baked light sets the exposure, so dark places stay as dark as intended.
	env.tonemap_mode = Environment.TONE_MAPPER_REINHARDT
	env.tonemap_white = 4.0
	env.sdfgi_enabled = true
	env.sdfgi_use_occlusion = true
	env.sdfgi_max_distance = 300.0
	env.sdfgi_bounce_feedback = 0.6
	env.sdfgi_energy = 0.35
	env.ssao_enabled = true
	env.ssil_enabled = true
	env.ssr_enabled = true
	env.glow_enabled = true
	if level_fog and props.get("EnableFog", false):
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_light_color = haze
		env.fog_sky_affect = 0.1
		env.fog_density = 0.75
		env.fog_depth_curve = 1.6
		env.fog_sun_scatter = 0.15
		env.fog_depth_begin = props.get("FogNearZ", 700.0) * UNIT
		env.fog_depth_end = props.get("FogFarZ", 15000.0) * UNIT
	var ground := _painted_ground(world)
	if ground != Vector2.ZERO and not env.fog_enabled:
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		env.fog_density = 0.0
		env.fog_sky_affect = 0.0
		env.fog_light_color = _as_light(_ground_color).linear_to_srgb()
		env.fog_height = ground.x * UNIT
		_ground_mist = 6.0 / ((ground.x - ground.y) * UNIT)
		env.fog_height_density = _ground_mist if Settings.values.get("haze", true) else 0.0
		stats.mist = 1
	if not env.fog_enabled and (sky_view != null or not sun.is_empty()):
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_light_color = _as_light(haze).linear_to_srgb() if sky_view else haze
		env.fog_sky_affect = 0.0
		env.fog_density = 0.0 # until the viewer stands under the sky
		env.fog_depth_curve = 0.8
		env.fog_depth_begin = HAZE_FROM
		env.fog_depth_end = HAZE_TO
		env.fog_sun_scatter = 0.0
		far_haze = true
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0008
	env.volumetric_fog_albedo = haze
	env.volumetric_fog_length = 120.0
	if sky_view:
		env.volumetric_fog_sky_affect = 0.0 # the level's own sky is shown as it is
	var node := WorldEnvironment.new()
	node.environment = env
	air = env
	add_child(node)
	if not sun.is_empty():
		var light := DirectionalLight3D.new()
		# The baked shading already carries the sun's tint and strength, so every
		# level gets the same white light on flat ground, whatever the sun's height.
		light.light_energy = SUN_ON_FLAT_GROUND / sun.toward.y
		light.basis = Basis.looking_at(-to_godot(sun.toward).normalized())
		light.shadow_enabled = true
		light.directional_shadow_max_distance = 250.0
		light.directional_shadow_blend_splits = true # no line where the shadow detail changes
		light.light_angular_distance = 0.5
		if Settings.values.get("shafts", true):
			light.light_volumetric_fog_energy = SUN_HAZE
		add_child(light)
		beams = SunBeams.new()
		add_child(beams)
		# The sun's own colour, drawn half way to the sky's so that the light belongs to it.
		var shine := _color(sun.get("InnerColor", Vector3(160, 160, 140)))
		if sky_view and _sky_color.get_luminance() > 0.01:
			shine = shine.lerp(_sky_color * (shine.get_luminance() / _sky_color.get_luminance()), 0.5)
		beams.setup(self, to_godot(sun.toward).normalized(), Color(shine.r, shine.g, shine.b))
