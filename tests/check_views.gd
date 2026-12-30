extends SceneTree
## Checks what every level shows: moving and see-through surfaces take the baked
## light, every sky surface hides what lies behind it, the sky is turned like its
## object, and a mover carries everything with the name it was given.
## Usage: godot --headless --fixed-fps 60 --path shogokai -s tests/check_views.gd -- <game folder> <part> <parts>

var _good := {}
var _all := {}

func _init() -> void:
	_run.call_deferred()

func _note(kind: String, fine: bool, what: String) -> void:
	_all[kind] = _all.get(kind, 0) + 1
	_good[kind] = _good.get(kind, 0) + (1 if fine else 0)
	if not fine:
		print("WRONG ", kind, " ", what)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var files := GameFiles.new()
	files.mount_archive(args[0].path_join("SHOGO.REZ"))
	var worlds := files.list("DAT")
	for i in range(args[1].to_int(), worlds.size(), args[2].to_int()):
		var world := WorldFile.new()
		world.parse(files.read(worlds[i]))
		var builder := LevelBuilder.new()
		root.add_child(builder)
		builder.build(world, files, worlds[i])
		_look(worlds[i].get_file(), world, builder)
		builder.free()
	if args[1].to_int() == 0:
		await _ride(files)
	for kind: String in _all:
		print("VIEWS %s %d OF %d" % [kind, _good[kind], _all[kind]])
	quit()

func _look(level: String, world: WorldFile, builder: LevelBuilder) -> void:
	var skies := {}
	for o in world.objects:
		if o["class"] in ["DemoSkyWorldModel", "SkyPointer"]:
			skies[o.get("SkyObjectName" if o["class"] == "SkyPointer" else "Name", "")] = o
	var seen := {}
	var windows := 0
	for key: String in builder.materials._materials:
		var made: Material = builder.materials._materials[key]
		if made is StandardMaterial3D and key.begins_with("sky"): # cloud boxes have other clouds outside
			_note("clouds", made.cull_mode == BaseMaterial3D.CULL_BACK, level + " " + key)
		elif made is ShaderMaterial and made.shader.resource_path.ends_with("baked_clear.gdshader"):
			var glowing := int(key.get_slice("|", 1)) & WorldFile.SURFACE_BRIGHT != 0
			var bright: Variant = made.get_shader_parameter("bright")
			_note("glass", "cull_disabled" in made.shader.code and glowing == (bright != null and bright > 0.0), level + " " + key)
	for path: String in builder.materials.missing: # drawn white, as in the original
		if path.replace("\\", "/").to_upper().begins_with("TEXTURES/"):
			_note("lost", builder.materials.average_color(path).r > 0.99, level + " " + path)
	var bodies := BodyLight.new(world)
	var empty := WorldFile.new()
	for o in world.objects:
		if o["class"] in ["Light", "ObjectLight", "DirLight"] and o["LightRadius"] > 0.0:
			# Each lamp alone: its whole colour where it hangs, half of it halfway to
			# its radius whatever way it points, and nothing beyond.
			var one := BodyLight.new(empty)
			one.add(o)
			var at := LevelBuilder.to_godot(o["Pos"])
			var reach: float = o["LightRadius"] * LevelBuilder.UNIT
			var color := LevelBuilder._color(o["LightColor"] if o.has("LightColor") else o["InnerColor"])
			_note("body_lamps", one.lamps == 0 if not at.is_finite() else one.at(at).is_equal_approx(color) and one.at(at + Vector3.UP * reach * 0.5).is_equal_approx(Color(color * 0.5, 1.0))
					and one.at(at + Vector3.LEFT * reach * 0.5).is_equal_approx(Color(color * 0.5, 1.0)) and one.at(at + Vector3.UP * reach * 1.01) == Color.BLACK, level + " " + o["Name"])
	var asked := world.setting("AmbientLight").split_floats(" ", false)
	_note("ambient", bodies.at(Vector3.ONE * 1e5).is_equal_approx(Color(asked[0] / 255.0, asked[1] / 255.0, asked[2] / 255.0) if asked.size() >= 3 else Color.BLACK), level)
	for o in world.objects: # the levels are lit for this rule: hardly anybody stands in the dark, and none too brightly
		if o.has("VisibleRange") and o["class"] != "Prop":
			var here := bodies.at(LevelBuilder.to_godot(o["Pos"]))
			_note("people_lit", here.get_luminance() > 0.04 and maxf(here.r, maxf(here.g, here.b)) <= 1.0, level + " " + o["Name"])
	for m in world.models:
		if m.name != "" and skies.has(m.name):
			continue
		for i in m.polygon_surface.size():
			var s := m.surfaces[m.polygon_surface[i]]
			var path := m.textures[s.texture]
			if s.flags & WorldFile.SURFACE_SKY and not s.flags & WorldFile.SURFACE_INVISIBLE:
				windows += m.polygon_points[i].size() - 2
			var plain := s.flags & (WorldFile.SURFACE_BRIGHT | WorldFile.SURFACE_SKY | WorldFile.SURFACE_INVISIBLE) == 0
			if not plain or path.get_file().to_lower() in ["invisible.dtx", "default"] or s.effect.to_lower() == "rotate":
				continue
			if s.effect == "" and not s.flags & WorldFile.SURFACE_TRANSLUCENT and path.get_extension().to_lower() != "spr":
				continue
			var key := "%s %s %s %x" % [path, s.effect, s.effect_args, s.flags & WorldFile.SURFACE_TRANSLUCENT]
			if seen.has(key) or path in builder.materials.missing:
				continue
			seen[key] = true
			var made := builder.materials.material(path, s.flags, s.effect, s.effect_args)
			_note("lit", made is ShaderMaterial and made.get_shader_parameter("light_sheet") != null, level + " " + key)
	if builder.sky_view:
		_note("windows", builder.stats.get("sky_windows", 0) == windows, "%s: %d of %d" % [level, builder.stats.get("sky_windows", 0), windows])
		_note("shown", windows == 0 or builder.sky_window.get_shader_parameter("sky_view") != null and builder.sky_window.shader != null, level)
		var layers := builder.sky_view.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D)
		var turned := world.objects.filter(func(o: Dictionary) -> bool: return o["class"] == "DemoSkyWorldModel" and o["Rotation"] != Vector3.ZERO)
		var parts := world.models.filter(func(m: WorldFile.Model) -> bool: return m.name != "" and skies.has(m.name))
		if turned.size() == 1 and parts.size() == 1 and layers.size() == 1 and parts[0].name == turned[0]["Name"]:
			# the sky's corners, turned by hand, must all be in the mesh
			var there: PackedVector3Array = []
			for k in layers[0].mesh.get_surface_count():
				there.append_array(layers[0].mesh.surface_get_arrays(k)[Mesh.ARRAY_VERTEX])
			var by := LevelBuilder.to_basis(turned[0]["Rotation"])
			var middle := LevelBuilder.to_godot(turned[0]["Pos"])
			var found := 0
			for corner in there:
				for p: Vector3 in parts[0].points:
					if (by * (LevelBuilder.to_godot(p) - middle)).distance_to(corner) < 0.01:
						found += 1
						break
			_note("turned", found == there.size() and found > 0, "%s: %d of %d corners" % [level, found, there.size()])

## The forklift of the shuttle bay, its driver, its lamp and its noise.
func _ride(files: GameFiles) -> void:
	load("res://main.gd").journey = {"level": "04_SHUTTLEBAY"}
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	var player: Player = null
	while player == null or player.stage == null:
		await process_frame
		for n in get_nodes_in_group("player"):
			if n is Player:
				player = n
	var stage := player.stage
	var things := stage.events.all("forklift2")
	_note("riders", things.size() == 4, "%d things called forklift2" % things.size())
	var marked := things.filter(func(t: Node) -> bool: return t.find_children("*", "MeshInstance3D", true, false).any(func(m: MeshInstance3D) -> bool: return m.material_overlay == KeyMover.SCENERY))
	_note("scenery", marked.size() >= 2, "%d of the forklift's parts show in front of the sky" % marked.size())
	stage.events.send("fork1", "On")
	for i in 150: # halfway along the first stretch, which takes five seconds
		await physics_frame
	for thing: Node3D in things:
		var at := thing.global_position / LevelBuilder.UNIT
		_note("riders", at.x < 500.0 and at.x > 100.0 and at.distance_to(things[0].global_position / LevelBuilder.UNIT) < 1.0, "%s at %s" % [thing, at])
	main.queue_free()
	await process_frame
