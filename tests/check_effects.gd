extends SceneTree
## Every particle system, switched lamp, flare and flag must be built where its
## level lists it, start as listed, and obey on, off and destroy. Walls that
## should not be seen must not be drawn, and a fall into a pit must be the end.
## Usage: godot --headless --fixed-fps 60 --path shogokai -s tests/check_effects.gd -- <game folder> <part> <parts>

const LAMPS := ["ClientLightFX", "SineWaveLightFX", "Flicker1WaveLightFX", "GlowingLight"]
var _right := {"particles": 0, "lamps": 0, "flares": 0, "flags": 0, "unseen": 0, "pits": 0}
var _all := _right.duplicate()

func _init() -> void:
	Player.register_actions()
	_run.call_deferred()

func _note(kind: String, fine: bool, what: String) -> void:
	_all[kind] += 1
	if fine:
		_right[kind] += 1
	else:
		print("WRONG ", kind, " ", what)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var files := GameFiles.new()
	files.mount_archive(args[0].path_join("SHOGO.REZ"))
	var sounds := GameFiles.new()
	sounds.mount_archive(args[0].path_join("SOUND.REZ"))
	var paths := files.list("DAT")
	for n in range(int(args[1]), paths.size(), int(args[2])):
		var world := WorldFile.new()
		world.parse(files.read(paths[n]))
		var systems := world.objects.filter(func(o: Dictionary) -> bool: return o["class"] == "ParticleSystem")
		var lamps := world.objects.filter(func(o: Dictionary) -> bool: return o["class"] in LAMPS)
		var hidden := world.objects.filter(func(o: Dictionary) -> bool: return not o.get("Visible", true))
		var pits := world.objects.filter(func(o: Dictionary) -> bool: return o["class"] == "EndlessFall")
		var still := world.objects.filter(func(o: Dictionary) -> bool: return o["class"] in ["ScaleSprite", "Sprite", "PolyGrid"])
		if still.is_empty() and systems.is_empty() and lamps.is_empty() and hidden.is_empty() and pits.is_empty():
			continue
		var name := paths[n].get_file()
		var builder := LevelBuilder.new()
		root.add_child(builder)
		builder.build(world, files, paths[n])
		for part: Array in builder.parts:
			if not part[1].get("Visible", true): # only water with a surface of its own shows
				var drawn: Array = part[0].find_children("*", "MeshInstance3D", true, false)
				_note("unseen", drawn.is_empty() != part[1].get("ShowSurface", false), name + " " + part[1]["Name"])
		var stage := Stage.new()
		root.add_child(stage)
		stage.setup(files, builder, world, sounds)
		await physics_frame
		stage.populate(world)
		await process_frame
		var spots := stage.get_children().filter(func(c: Node) -> bool: return c is ParticleSpot)
		for o: Dictionary in systems:
			var at := LevelBuilder.to_godot(o["Pos"])
			var here := spots.filter(func(s: ParticleSpot) -> bool: return s.position.distance_to(at) < 0.01)
			if here.is_empty():
				_note("particles", false, "%s %s not built" % [name, o["Name"]])
				continue
			var spot: ParticleSpot = here[0]
			spots.erase(spot)
			var fine: bool = spot.running() == o["StartOn"] and spot.draw_pass_1.material.albedo_texture != null
			spot.receive("Off", null)
			fine = fine and not spot.running() and not spot.emitting
			spot.receive("On", null)
			fine = fine and spot.running()
			if o["BurstWait"] > ParticleSpot.STEADY:
				for i in 900 + 240 * int(o["BurstWait"]):
					spot._process(1.0 / 60.0)
				fine = fine and spot.sent > 0
			else:
				fine = fine and spot.emitting
			spot.receive("Destroy", null)
			_note("particles", fine and spot.is_queued_for_deletion(), "%s %s" % [name, o["Name"]])
		var lights := stage.get_children().filter(func(c: Node) -> bool: return c is PulsingLamp)
		for o: Dictionary in lamps:
			var mine := lights.filter(func(l: PulsingLamp) -> bool: return l._o == o)
			if mine.is_empty():
				_note("lamps", false, "%s %s not built" % [name, o["Name"]])
				continue
			var lamp: PulsingLamp = mine[0]
			lights.erase(lamp)
			var fine: bool = lamp.visible == o.get("LightSwitch", true)
			lamp.receive("Off", null)
			fine = fine and not lamp.visible
			lamp.receive("On", null)
			var brightest := 0.0
			for i in 600:
				lamp._process(1.0 / 60.0)
				brightest = maxf(brightest, lamp.light_energy * lamp.omni_range)
			fine = fine and lamp.visible and brightest > 0.0
			lamp.receive("Destroy", null)
			_note("lamps", fine and lamp.is_queued_for_deletion(), "%s %s" % [name, o["Name"]])
		var hung := stage.get_children().filter(func(c: Node) -> bool: return c is Flare or c is Banner)
		for o: Dictionary in still:
			var at := LevelBuilder.to_godot(o["Pos"])
			var mine := hung.filter(func(c: Node3D) -> bool: return (c is Banner) == (o["class"] == "PolyGrid") and c.position.distance_to(at) < 0.01)
			var kind := "flags" if o["class"] == "PolyGrid" else "flares"
			var from: String = o.get("Filename", o.get("SpriteSurfaceName", ""))
			if mine.is_empty() and not files.has(Repairs.picture(from)):
				print("NO FILE ", name, " ", from) # the original shows nothing there either
				continue
			if mine.is_empty():
				_note(kind, false, "%s %s not built" % [name, o["Name"]])
				continue
			hung.erase(mine[0])
			var look: ShaderMaterial = mine[0].mesh.surface_get_material(0)
			_note(kind, mine[0].visible and look.get_shader_parameter("image") != null and mine[0].custom_aabb.size.length() + mine[0].mesh.get_aabb().size.length() > 0.1, "%s %s" % [name, o["Name"]])
		stage.free()
		for place: Array in builder.hazards:
			if place[0]["class"] == "EndlessFall":
				_note("pits", await _fall(place), name + " " + place[0]["Name"])
		_note_missing(pits, builder, name)
		builder.free()
	for kind: String in _all:
		print("EFFECTS ", kind, " ", _right[kind], " OF ", _all[kind])
	quit()

func _note_missing(pits: Array, builder: LevelBuilder, name: String) -> void:
	for i in pits.size() - builder.hazards.filter(func(h: Array) -> bool: return h[0]["class"] == "EndlessFall").size():
		_note("pits", false, name + " has a pit that does nothing")

## Drops a player through a pit as fast as they would arrive.
func _fall(place: Array) -> bool:
	var hazard := Hazard.new()
	hazard.setup(place[0], place[1])
	hazard.on = true # hidden pits wait for a message
	root.add_child(hazard)
	var box := AABB(place[1][0], Vector3.ZERO)
	for p: Vector3 in place[1]:
		box = box.expand(p)
	var faller := Faller.new()
	faller.setup(Transform3D(Basis.IDENTITY, box.get_center() + Vector3.UP * (box.size.y * 0.5 + 3.0)), "foot")
	root.add_child(faller)
	faller.set_physics_process(false)
	for i in 240:
		faller.position.y -= 50.0 / 60.0 # as after a fall of 25 m
		await physics_frame
		if faller.swallowed:
			break
	var fine := faller.swallowed and faller.health <= 0.0
	faller.free()
	hazard.free()
	return fine

class Faller extends Player:
	var swallowed := false
	func hurt(amount: float, _at: Vector3, _by: Node3D) -> void:
		health = maxf(health - amount * 0.5, 0.0)
	func vanish() -> void:
		swallowed = true
