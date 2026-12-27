extends SceneTree
## "Enlarged textures" without the program it fetches: a stand-in enlarges each
## picture plainly, four times, so every dot can be found again. A picture must
## be ringed with its own far sides and cut back exactly; a kept one must be
## made once only; its cover and its glow must survive; a level must be drawn
## with the large pictures while it still measures by the small ones; skins
## must follow once the level's cast is there; a fetched package must be the
## expected one or be thrown away; pictures that lie in the folder must be
## used without any program, with a look through the levels that says whether
## some are missing; and removing must take everything of the feature and
## nothing else. A program that hangs, breaks off or draws black is tried with
## a stand-in that really runs, a shell script, where there is a shell: it must
## be stopped with the game, be left alone after it failed, and cost no picture
## its place.
## Usage: godot --headless --fixed-fps 60 --path shogokai -s tests/check_enlarged.gd -- <game folder>

const LEVEL := "MULTI/OF_SEC1"
var failed := 0
var home := ""
var runs := 0
var special := PackedStringArray(["", ""]) ## a see-through texture and a glowing one

func _init() -> void:
	Player.register_actions()
	Settings.place = "user://test_settings.cfg"
	Settings.values = Settings.FIRST.duplicate()
	home = ProjectSettings.globalize_path("user://test_enlarged_%d" % OS.get_process_id())
	Enlarger.root = home
	_run.call_deferred()

func _expect(name: String, good: bool, more := "") -> void:
	if not good:
		failed += 1
	print("  %s %s %s" % ["ok  " if good else "FAIL", name, more])

## Stands in for the program: every picture four times as large, dot for dot.
func _plainly(from: String, to: String) -> bool:
	runs += 1
	for one in DirAccess.get_files_at(from):
		var image := Image.load_from_file(from.path_join(one))
		image.resize(image.get_width() * Enlarger.TIMES, image.get_height() * Enlarger.TIMES, Image.INTERPOLATE_NEAREST)
		image.save_webp(to.path_join(one.get_basename() + ".webp"))
	return true

## A program that breaks off in the middle.
func _broken(_from: String, _to: String) -> bool:
	runs += 1
	return false

## One that goes through all it was given and leaves the first out.
func _leaves_out(from: String, to: String) -> bool:
	runs += 1
	var all := DirAccess.get_files_at(from)
	for i in range(1, all.size()):
		var image := Image.load_from_file(from.path_join(all[i]))
		image.resize(image.get_width() * Enlarger.TIMES, image.get_height() * Enlarger.TIMES, Image.INTERPOLATE_NEAREST)
		image.save_webp(to.path_join(all[i].get_basename() + ".webp"))
	return true

## Textures of the game that are worth enlarging and have no large picture yet, each with other dots than the rest.
func _lacking(files: GameFiles, count: int) -> PackedStringArray:
	var found := PackedStringArray()
	var names := {}
	for one in files.list("DTX"):
		var data := files.read(one)
		if Enlarger.worth(data) and not Enlarger.has(data) and not names.has(Enlarger.name_of(data)) and DtxTexture.decode(data) != null:
			names[Enlarger.name_of(data)] = true
			found.append(one)
			if found.size() == count:
				break
	return found

## A texture file's worth of nonsense with the right header.
func _made_up(w: int, h: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(DtxTexture.HEADER + DtxTexture.PALETTE + w * h * 2)
	data.encode_s32(4, -2)
	data.encode_u16(8, w)
	data.encode_u16(10, h)
	return data

func _same_dots(large: Image, small: Image) -> bool:
	for y in range(0, small.get_height(), 3):
		for x in range(0, small.get_width(), 3):
			var a := large.get_pixel(x * Enlarger.TIMES + 1, y * Enlarger.TIMES + 1)
			var b := small.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.02:
				return false
	return true

func _run() -> void:
	var game := OS.get_cmdline_user_args()[0]
	var files := GameFiles.new()
	files.mount_archive(game.path_join("SHOGO.REZ"))
	_expect("the switch starts off", Settings.FIRST.enlarged == false and "enlarged" in Settings.GRAPHICS)
	_expect("nothing is installed in an empty folder", not Enlarger.installed() and not Enlarger.on())
	Settings.values.enlarged = true
	_expect("and the switch alone does not make it so", not Enlarger.on())
	_rings()
	_packages()
	await _asks()
	Enlarger.runner = _plainly
	_expect("with a program and the switch it is on", Enlarger.on())
	Settings.values.enlarged = false
	_expect("and off with the switch", not Enlarger.on())
	Settings.values.enlarged = true
	_alike()
	await _pictures(files)
	await _level(files, game)
	await _in_hand(files, game)
	await _failing(files)
	await _program(files)
	await _folders()
	_needs(files)
	await _without(files)
	await _menu(files)
	_removal()
	print("ENLARGED %s" % ("all good" if failed == 0 else "%d FAILED" % failed))
	quit(1 if failed else 0)

func _rings() -> void:
	for size: Vector2i in [Vector2i(8, 8), Vector2i(128, 32), Vector2i(5, 64)]:
		var image := Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
		for y in size.y:
			for x in size.x:
				image.set_pixel(x, y, Color8(x * 2, y * 3, (x + y) % 256))
		var wide := Enlarger.ringed(image)
		var good := wide.get_size() == size + Vector2i.ONE * Enlarger.RING * 2
		for y in wide.get_height():
			for x in wide.get_width():
				good = good and wide.get_pixel(x, y) == image.get_pixel(posmod(x - Enlarger.RING, size.x), posmod(y - Enlarger.RING, size.y))
		_expect("a %d x %d picture is ringed with its own far sides" % [size.x, size.y], good)
	_expect("a tiny picture is not worth enlarging", not Enlarger.worth(_made_up(16, 16)))
	_expect("a long thin one is", Enlarger.worth(_made_up(128, 16)))
	_expect("nonsense is not", not Enlarger.worth(PackedByteArray([1, 2, 3])) and not Enlarger.worth(PackedByteArray()))
	var one := _made_up(64, 64)
	var other := _made_up(64, 64)
	other[200] = 9
	_expect("a picture's kept name follows from what is in it", Enlarger.name_of(one) == Enlarger.name_of(_made_up(64, 64)) and Enlarger.name_of(one) != Enlarger.name_of(other))

func _packages() -> void:
	for system: String in ["Windows", "Linux", "macOS"]:
		var pack: Dictionary = Enlarger.PACKAGES[system]
		_expect("the package for %s is pinned" % system, pack.sha256.length() == 64 and pack.bytes > 1000000 and (Enlarger.FROM + pack.file).begins_with("https://github.com/xinntao/Real-ESRGAN/releases/download/"))
	DirAccess.make_dir_recursive_absolute(home)
	var zip := home.path_join("made.zip")
	var packer := ZIPPacker.new()
	packer.open(zip)
	for name: String in ["tool", "extra.dll", "models/realesrgan-x4plus.bin", "models/realesrgan-x4plus.param", "input.jpg"]:
		packer.start_file(name)
		packer.write_file(("this is " + name).to_utf8_buffer())
		packer.close_file()
	packer.close()
	var pack := {"program": "tool", "with": ["extra.dll"], "sha256": "0".repeat(64)}
	var said := Enlarger.unpack(zip, pack)
	_expect("a package that is not the expected one is refused", said != "" and not DirAccess.dir_exists_absolute(home.path_join("program")), said)
	pack.sha256 = FileAccess.get_sha256(zip)
	said = Enlarger.unpack(zip, pack)
	var into := home.path_join("program")
	_expect("the expected one is unpacked", said == "" and FileAccess.get_file_as_string(into.path_join("tool")) == "this is tool"
		and FileAccess.file_exists(into.path_join("extra.dll")) and FileAccess.file_exists(into.path_join("models/realesrgan-x4plus.bin")), said)
	_expect("without what nobody needs", not FileAccess.file_exists(into.path_join("input.jpg")))
	if OS.get_name() != "Windows":
		_expect("and the program may be run", FileAccess.get_unix_permissions(into.path_join("tool")) & 0x49 == 0x49)
	pack.with = ["missing.dll"]
	_expect("a package with a part missing says so", Enlarger.unpack(zip, pack).contains("missing.dll"))
	Enlarger._empty(into)
	DirAccess.remove_absolute(zip)
	_expect("the unpacked program can be taken away", not DirAccess.dir_exists_absolute(into))

## One texture with a see-through part and one that glows, wherever the game has them.
func _special(files: GameFiles) -> PackedStringArray:
	var found := PackedStringArray(["", ""])
	for path in files.list("DTX"):
		if not path.replace("\\", "/").to_upper().begins_with("TEXTURES/"):
			continue
		var data := files.read(path)
		if not Enlarger.worth(data) or data.decode_u16(8) > 64 or data.decode_u16(10) > 64:
			continue
		if found[1] == "" and DtxTexture.glow_places(data):
			found[1] = path
		elif found[0] == "":
			var image := DtxTexture.decode(data)
			if image and image.detect_alpha() != Image.ALPHA_NONE:
				found[0] = path
		if found[0] != "" and found[1] != "":
			break
	return found

func _pictures(files: GameFiles) -> void:
	special = _special(files)
	_expect("the game has a see-through texture and a glowing one to try", special[0] != "" and special[1] != "", str(special))
	var plain := "TEXTURES/LAYOUTS/9)COMMCENTER/COMMCENTER_02.DTX"
	var paths := PackedStringArray([plain, special[0], special[1], plain, "TEXTURES/NOT_THERE.DTX"])
	var heard := []
	var made: int = await Enlarger.fill(files, paths, self, func(done: int, all: int) -> void: heard.append([done, all]))
	_expect("three pictures are enlarged, the same one once", made == 3 and Enlarger.kept() == 3, "%d made, %d kept" % [made, Enlarger.kept()])
	_expect("nothing is left of the work", not DirAccess.dir_exists_absolute(home.path_join("work")))
	runs = 0
	made = await Enlarger.fill(files, paths, self)
	_expect("a kept picture is not made again", made == 0 and runs == 0)
	var data := files.read(plain)
	var small := DtxTexture.decode(data)
	var large := Enlarger.fetch(data)
	_expect("the large picture is four times the small one", large != null and large.get_size() == small.get_size() * Enlarger.TIMES)
	_expect("and is cut back to where the small one lay", large != null and _same_dots(large, small))
	_expect("a plain picture has no glow kept", Enlarger.fetch(data, true) == null)
	var known := files.memo.size()
	var name := Enlarger.name_in(files, plain)
	_expect("a texture among the game's files has the kept name of what is in it", name == Enlarger.name_of(data) and Enlarger.keeps(files, plain))
	_expect("worked out once, however it is spelt", Enlarger.name_in(files, plain.to_lower().replace("/", "\\")) == name and files.memo.size() == known)
	_expect("and a picture is found by that name too", Enlarger.fetch(data, false, name) != null and Enlarger.fetch(data, false, "0".repeat(32)) == null)
	_expect("what is not there or not worth it has none", Enlarger.name_in(files, "TEXTURES/NOT_THERE.DTX") == "" and not Enlarger.keeps(files, "TEXTURES/NOT_THERE.DTX"))
	data = files.read(special[0])
	small = DtxTexture.decode(data)
	large = Enlarger.fetch(data)
	var good := large != null and large.detect_alpha() != Image.ALPHA_NONE and _same_dots(large, small)
	var off := 0.0
	if good:
		for y in range(2, small.get_height() - 2, 2): # away from the rim, where the soft steps differ
			for x in range(2, small.get_width() - 2, 2):
				var around := [small.get_pixel(x, y).a, small.get_pixel(x - 1, y).a, small.get_pixel(x + 1, y).a, small.get_pixel(x, y - 1).a, small.get_pixel(x, y + 1).a]
				if around.min() == around.max():
					off = maxf(off, absf(large.get_pixel(x * 4 + 2, y * 4 + 2).a - around[0]))
	_expect("a see-through picture keeps its cover", good and off < 0.1, "%s off by %.2f" % [special[0], off])
	data = files.read(special[1])
	small = DtxTexture.decode(data)
	large = Enlarger.fetch(data)
	var glow := Enlarger.fetch(data, true)
	var places := DtxTexture.glow_places(data)
	good = glow != null and large != null and glow.get_size() == large.get_size()
	var lit := 0
	var dark := 0
	if good:
		for y in range(1, small.get_height() - 1):
			for x in range(1, small.get_width() - 1):
				var here := places.get_pixel(x, y).a
				if here != places.get_pixel(x - 1, y).a or here != places.get_pixel(x + 1, y).a or here != places.get_pixel(x, y - 1).a or here != places.get_pixel(x, y + 1).a:
					continue
				var g := glow.get_pixel(x * 4 + 2, y * 4 + 2)
				var c := large.get_pixel(x * 4 + 2, y * 4 + 2)
				if here > 0.5:
					lit += 1
					good = good and absf(g.r - c.r) + absf(g.g - c.g) + absf(g.b - c.b) < 0.1
				else:
					dark += 1
					good = good and g.r + g.g + g.b < 0.05
	_expect("a glowing picture keeps its glow where it glowed and nowhere else", good and lit > 0 and dark > 0, "%s: %d lit, %d dark" % [special[1], lit, dark])

func _level(files: GameFiles, _game: String) -> void:
	var world := WorldFile.new()
	world.parse(files.read("WORLDS/%s.DAT" % LEVEL))
	var wanted := Enlarger.wanted(world, files)
	var made: int = await Enlarger.fill(files, wanted, self)
	_expect("a level's textures are enlarged", made > 10, "%d of %d named" % [made, wanted.size()])
	var builder := LevelBuilder.new()
	root.add_child(builder)
	builder.build(world, files, LEVEL)
	var library := builder.materials
	_expect("the level is built with enlarging on", library.enlarging)
	_expect("and none of its surfaces is left small", library.plain.is_empty(), str(library.plain.keys()))
	var path := ""
	for m in world.models:
		for t: String in m.textures:
			if path == "" and not t.to_upper().ends_with(".SPR") and Enlarger.has(files.read(t)):
				path = t
	var size := library.texture_size(path)
	var drawn := library._picture(path, false)
	_expect("a wall is drawn with the large picture", Vector2(drawn.get_size()) == size * Enlarger.TIMES, "%s %s for %s" % [path, drawn.get_size(), size])
	_expect("and is still measured by the small one", size == Vector2(DtxTexture.decode(files.read(path)).get_size()))
	_expect("its relief is as large", Vector2(library._relief_of(path).get_size()) == size * Enlarger.TIMES)
	_expect("a picture is made once for all that use it", library._picture(path, false) == drawn)
	var skin := "SKINS/WEAPONS/COLT45_PV_A.DTX"
	for one in files.list("DTX"):
		if one.replace("\\", "/").to_upper().begins_with("SKINS/") and Enlarger.worth(files.read(one)) and not Enlarger.has(files.read(one)):
			skin = one
			break
	var m: ShaderMaterial = library.model_material(skin)
	var before: Texture2D = m.get_shader_parameter("image")
	_expect("a skin without a large picture is drawn small and remembered", library.plain.has(skin) and Vector2(before.get_size()) == library.texture_size(skin), skin)
	made = await Enlarger.fill(files, PackedStringArray(library.plain.keys()), self)
	library.refresh()
	var after: Texture2D = m.get_shader_parameter("image")
	_expect("once enlarged it is drawn large, on the same material", made == 1 and library.plain.is_empty() and Vector2(after.get_size()) == library.texture_size(skin) * Enlarger.TIMES and library.model_material(skin) == m)
	builder.queue_free()
	Settings.values.enlarged = false
	var small_builder := LevelBuilder.new()
	root.add_child(small_builder)
	small_builder.build(world, files, LEVEL)
	_expect("with the switch off the level is drawn as it is in the files", not small_builder.materials.enlarging
		and Vector2(small_builder.materials._picture(path, false).get_size()) == size and small_builder.materials.plain.is_empty())
	small_builder.queue_free()
	Settings.values.enlarged = true
	var behind := LevelBuilder.new() # as the view behind the menu is built
	behind.small_pictures = true
	root.add_child(behind)
	behind.build(world, files, LEVEL)
	_expect("a level that is told to is drawn small with the switch on", Enlarger.on() and not behind.materials.enlarging
		and Vector2(behind.materials._picture(path, false).get_size()) == size and behind.materials.plain.is_empty())
	var aloft := "TEXTURES/LAYOUTS/9)COMMCENTER/COMMCENTER_02.DTX" # not one of this level's
	var in_sky: StandardMaterial3D = behind.materials._make(aloft, 0, "", "", true)
	_expect("a picture in the sky gets no relief, which the sky never shows", in_sky.albedo_texture != null and not in_sky.normal_enabled and in_sky.normal_texture == null
		and not behind.materials._drawn_as.has("relief|" + aloft))
	var shining: StandardMaterial3D = behind.materials._make(aloft, WorldFile.SURFACE_BRIGHT, "", "", false)
	_expect("the same picture on a wall has one", shining.normal_enabled and shining.normal_texture != null and behind.materials._drawn_as.has("relief|" + aloft))
	behind.queue_free()

## The weapon in the hand draws with a copy of its skin's material. Its skin is
## enlarged with the level's cast, behind the loading screen, when the weapon
## is in the hand already.
func _in_hand(files: GameFiles, game: String) -> void:
	var sounds := GameFiles.new()
	sounds.mount_archive(game.path_join("SOUND.REZ"))
	var world := WorldFile.new()
	world.parse(files.read("WORLDS/%s.DAT" % LEVEL))
	var builder := LevelBuilder.new()
	root.add_child(builder)
	builder.build(world, files, LEVEL)
	var stage := Stage.new()
	root.add_child(stage)
	stage.setup(files, builder, world, sounds)
	for i in 3:
		await physics_frame
	var player := Player.new()
	player.setup(builder.spawn, builder.spawn_body)
	root.add_child(player)
	player.arm(stage, stage.mechs)
	for i in 30:
		await physics_frame
	var library := builder.materials
	var arsenal := player.arsenal
	var gun: ShaderMaterial = arsenal.view.body.material_override if arsenal.view else null
	var skin: ShaderMaterial = arsenal._skin
	_expect("the weapon in the hand draws with a copy of its skin's material", gun != null and skin != null and gun != skin and gun.get_shader_parameter("in_hand") == true)
	if gun == null or skin == null:
		return
	var small: Texture2D = gun.get_shader_parameter("image")
	_expect("small at first: nobody has held it before", small != null and small == skin.get_shader_parameter("image") and not library.plain.is_empty(), str(library.plain.keys()))
	var made: int = await Enlarger.fill(files, PackedStringArray(library.plain.keys()), self)
	library.refresh()
	var large: Texture2D = skin.get_shader_parameter("image")
	_expect("once its skin is enlarged, the skin's material shows the large picture", made > 0 and large != small and large.get_size() == small.get_size() * Enlarger.TIMES, "%d made" % made)
	_expect("and the copy in the hand still the small one", gun.get_shader_parameter("image") == small)
	arsenal.redress()
	var same := true
	for part in MaterialLibrary.DRESS:
		same = same and gun.get_shader_parameter(part) == skin.get_shader_parameter(part)
	_expect("until it is given what its skin has by now: picture, relief and glow", same and gun.get_shader_parameter("image") == large and gun.get_shader_parameter("in_hand") == true and "image" in MaterialLibrary.DRESS)
	for one: Node in [player, stage, builder]:
		one.queue_free()
	await process_frame

func _failing(files: GameFiles) -> void:
	var two := _lacking(files, 2)
	var path := two[0]
	var before := Enlarger.kept()
	var given_up := Enlarger._given_up.size()
	Enlarger.runner = _broken
	runs = 0
	var made: int = await Enlarger.fill(files, two, self)
	_expect("a program that breaks off leaves the pictures as they are", made == 0 and runs == 1 and Enlarger.kept() == before and Enlarger.fetch(files.read(path)) == null)
	_expect("none of them counts as failed: nobody knows which it never came to", Enlarger._given_up.size() == given_up)
	_expect("the program is out of order, and nothing is left of its work", Enlarger.out_of_order and not DirAccess.dir_exists_absolute(home.path_join("work")))
	var library := MaterialLibrary.new(files)
	var drawn := library._picture(path, false)
	_expect("and the game draws the small one", Vector2(drawn.get_size()) == library.texture_size(path) and library.plain.has(path))
	made = await Enlarger.fill(files, two, self)
	_expect("it is not started again in the same game", made == 0 and runs == 1)
	var menu := Menu.new()
	root.add_child(menu)
	await process_frame
	menu.go("graphics")
	await process_frame
	_expect("and the menu says so", _said(menu).contains("The program stopped before it was done"))
	menu.queue_free()
	Enlarger.out_of_order = false # as when the game is started anew
	Enlarger.runner = _leaves_out
	made = await Enlarger.fill(files, two, self)
	_expect("a program that goes through them all and leaves one out is in order", made == 1 and runs == 2 and not Enlarger.out_of_order)
	_expect("the one it left out is given up", Enlarger._given_up.size() == given_up + 1 and Enlarger.kept() == before + 1)
	made = await Enlarger.fill(files, two, self)
	_expect("and not tried again in the same game", made == 0 and runs == 2)
	Enlarger._given_up.clear() # as when the game is started anew
	Enlarger.runner = _plainly
	made = await Enlarger.fill(files, two, self)
	_expect("in the next game it is", made == 1 and runs == 3 and Enlarger.kept() == before + 2)
	var kept_at := Enlarger._kept(Enlarger.name_of(files.read(path)))
	FileAccess.open(kept_at, FileAccess.WRITE).store_string("spoilt")
	_expect("a spoilt kept picture is thrown away", Enlarger.fetch(files.read(path)) == null and not FileAccess.file_exists(kept_at))
	made = await Enlarger.fill(files, PackedStringArray([path]), self)
	_expect("and made anew", made == 1 and Enlarger.fetch(files.read(path)) != null)
	var data := files.read(special[1])
	var name := Enlarger.name_of(data)
	_expect("the glowing texture has a picture and a glow kept", FileAccess.file_exists(Enlarger._kept(name)) and FileAccess.file_exists(Enlarger._kept(name, true)))
	FileAccess.open(Enlarger._kept(name, true), FileAccess.WRITE).store_string("spoilt")
	_expect("a spoilt glow is thrown away with the picture it belongs to", Enlarger.fetch(data, true) == null and not FileAccess.file_exists(Enlarger._kept(name, true))
		and not FileAccess.file_exists(Enlarger._kept(name)) and not Enlarger.has(data))
	made = await Enlarger.fill(files, PackedStringArray([special[1]]), self)
	_expect("so that both are made anew", made == 1 and Enlarger.fetch(data) != null and Enlarger.fetch(data, true) != null)
	FileAccess.open(Enlarger._kept(name), FileAccess.WRITE).store_string("spoilt")
	_expect("and a spoilt picture takes its glow along", Enlarger.fetch(data) == null and not FileAccess.file_exists(Enlarger._kept(name, true)))
	made = await Enlarger.fill(files, PackedStringArray([special[1]]), self)
	_expect("for both to be made anew as well", made == 1 and Enlarger.fetch(data, true) != null)

	# A texture the game cannot read, as a mod or a damaged file may hold.
	var mod := home + "_mod"
	DirAccess.make_dir_recursive_absolute(mod.path_join("TEXTURES"))
	var cut := _made_up(64, 64)
	cut[300] = 7 # not one the game has
	cut.resize(DtxTexture.HEADER + DtxTexture.PALETTE + 40)
	FileAccess.open(mod.path_join("TEXTURES/CUT.DTX"), FileAccess.WRITE).store_buffer(cut)
	var modded := GameFiles.new()
	modded.mount_folder(mod)
	_expect("a texture cut short looks worth enlarging and cannot be read", modded.has("TEXTURES/CUT.DTX") and Enlarger.worth(cut) and DtxTexture.decode(cut) == null)
	runs = 0
	made = await Enlarger.fill(modded, PackedStringArray(["TEXTURES/CUT.DTX"]), self)
	_expect("it starts no program", made == 0 and runs == 0 and not Enlarger.out_of_order and not DirAccess.dir_exists_absolute(home.path_join("work")))
	_expect("and is not looked at again", Enlarger._given_up.has(Enlarger.name_of(cut)))
	made = await Enlarger.fill(modded, PackedStringArray(["TEXTURES/CUT.DTX", "TEXTURES/CUT.DTX"]), self)
	_expect("at the next load neither", made == 0 and runs == 0)
	Enlarger._given_up.clear()
	DirAccess.remove_absolute(mod.path_join("TEXTURES/CUT.DTX"))
	DirAccess.remove_absolute(mod.path_join("TEXTURES"))
	DirAccess.remove_absolute(mod)

## What the try-out asks of a picture the program made.
func _alike() -> void:
	var probe := Enlarger._probe()
	var size := probe.get_size() * Enlarger.TIMES
	var plainly: Image = probe.duplicate()
	plainly.resize(size.x, size.y, Image.INTERPOLATE_NEAREST)
	_expect("a picture enlarged dot for dot is like what it was made of", Enlarger.alike(plainly, probe))
	var softly: Image = probe.duplicate()
	softly.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	_expect("so is one enlarged softly", Enlarger.alike(softly, probe))
	var black := Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	_expect("a black one is not", not Enlarger.alike(black, probe))
	var grey := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	grey.fill(Color(0.5, 0.5, 0.5))
	_expect("nor a grey one", not Enlarger.alike(grey, probe))
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var noise := Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	for y in size.y:
		for x in size.x:
			noise.set_pixel(x, y, Color(dice.randf(), dice.randf(), dice.randf()))
	_expect("nor noise", not Enlarger.alike(noise, probe))
	var turned: Image = plainly.duplicate()
	turned.rotate_180()
	_expect("nor the picture upside down", not Enlarger.alike(turned, probe))
	var odd := Image.create(100, 100, false, Image.FORMAT_RGB8)
	_expect("nor one of another shape", not Enlarger.alike(odd, probe))

## How often the stand-in program was started.
func _starts() -> int:
	return FileAccess.get_file_as_string(home.path_join("program/runs.log")).count("run")

func _mode(what: String) -> void:
	FileAccess.open(home.path_join("program/mode"), FileAccess.WRITE).store_string(what)

## Waits for the program to be at work and returns its process.
func _at_work() -> int:
	for i in 600:
		if Enlarger._running > 0:
			return Enlarger._running
		await process_frame
	return 0

## True once a process is no more. Asked of the system: the game has let go of it.
func _gone(id: int) -> bool:
	for i in 120:
		if OS.execute("/bin/kill", PackedStringArray(["-0", str(id)])) != 0:
			return true
		await process_frame
	return false

## A program that really runs: a shell script under the fetched program's
## name, which does what the file beside it says.
func _program(files: GameFiles) -> void:
	if OS.get_name() == "Windows" or Enlarger.package().is_empty():
		print("  --   no shell here: the stand-in program is not run")
		return
	Enlarger.runner = Callable()
	var into := home.path_join("program")
	DirAccess.make_dir_recursive_absolute(into.path_join("models"))
	for one in Enlarger.MODEL_FILES:
		FileAccess.open(into.path_join(one), FileAccess.WRITE).store_string("not a model")
	var probe := Enlarger._probe()
	var good: Image = probe.duplicate()
	good.resize(probe.get_width() * Enlarger.TIMES, probe.get_height() * Enlarger.TIMES, Image.INTERPOLATE_NEAREST)
	good.save_webp(into.path_join("good.webp"))
	Image.create(probe.get_width() * Enlarger.TIMES, probe.get_height() * Enlarger.TIMES, false, Image.FORMAT_RGB8).save_webp(into.path_join("black.webp"))
	var script := "\n".join(PackedStringArray(["#!/bin/sh", "here=$(dirname \"$0\")", "echo run >> \"$here/runs.log\"", "out=",
		"while [ $# -gt 0 ]; do", "  if [ \"$1\" = \"-o\" ]; then out=\"$2\"; fi", "  shift", "done",
		"case \"$(cat \"$here/mode\")\" in", "  good) cp \"$here/good.webp\" \"$out/probe.webp\" ;;", "  black) cp \"$here/black.webp\" \"$out/probe.webp\" ;;",
		"  hang) exec sleep 300 ;;", "  crash) exit 3 ;;", "esac", "exit 0", ""]))
	FileAccess.open(Enlarger.program(), FileAccess.WRITE).store_string(script)
	FileAccess.set_unix_permissions(Enlarger.program(), 493) # rwxr-xr-x
	_expect("a stand-in program is in place", Enlarger.installed() and Enlarger.on())
	var work := home.path_join("work")

	_mode("good")
	var worked: bool = await Enlarger.try_out(self)
	_expect("a program that enlarges the try-out picture is taken to work", worked and _starts() == 1 and not DirAccess.dir_exists_absolute(work))
	_mode("black")
	worked = await Enlarger.try_out(self)
	_expect("one that writes a black picture of the right size is not", not worked and _starts() == 2)
	_mode("crash")
	worked = await Enlarger.try_out(self)
	_expect("nor one that breaks off", not worked and _starts() == 3 and not DirAccess.dir_exists_absolute(work))

	_mode("hang")
	var answer := [null]
	var trying := func() -> void: answer[0] = await Enlarger.try_out(self)
	trying.call()
	var id: int = await _at_work()
	_expect("a program that hangs is at work on the try-out", id > 0 and OS.is_process_running(id) and DirAccess.dir_exists_absolute(work) and answer[0] == null)
	var stops := Enlarger._stops
	Enlarger.stop() # the menu's "Stop"
	var gone: bool = await _gone(id)
	for i in 5:
		await process_frame
	_expect("Stop ends the try-out and the program", gone and answer[0] == false and Enlarger._running == 0 and Enlarger._stops == stops + 1 and not DirAccess.dir_exists_absolute(work))

	var lacking := _lacking(files, 1)
	var given_up := Enlarger._given_up.size()
	var kept := Enlarger.kept()
	answer = [null]
	var filling := func() -> void: answer[0] = await Enlarger.fill(files, lacking, self)
	filling.call()
	id = await _at_work()
	_expect("it is at work on a level's pictures", id > 0 and OS.is_process_running(id) and DirAccess.get_files_at(work.path_join("in")).size() == 1)
	Enlarger.halt() # as when the game is closed
	gone = await _gone(id)
	for i in 5:
		await process_frame
	_expect("closing the game stops the program and clears its work away", gone and answer[0] == 0 and Enlarger._running == 0 and not DirAccess.dir_exists_absolute(work))
	_expect("which is no fault of the program's and costs no picture its place", not Enlarger.out_of_order and Enlarger._given_up.size() == given_up and Enlarger.kept() == kept)

	Enlarger.patience = 1.0
	var starts := _starts()
	var began := Time.get_ticks_msec()
	var made: int = await Enlarger.fill(files, lacking, self)
	var took := (Time.get_ticks_msec() - began) / 1000.0
	_expect("left alone, a program that hangs is stopped when the wait for a picture is over", made == 0 and _starts() == starts + 1 and took >= 1.0 and took < 30.0 and Enlarger._running == 0, "%.1f s" % took)
	_expect("it is out of order, and no picture counts as failed", Enlarger.out_of_order and Enlarger._given_up.size() == given_up and not DirAccess.dir_exists_absolute(work))
	began = Time.get_ticks_msec()
	made = await Enlarger.fill(files, lacking, self)
	_expect("the cast of the level and the next level do not wait for it again", made == 0 and _starts() == starts + 1 and Time.get_ticks_msec() - began < 500)
	Enlarger.patience = Enlarger.STUCK
	Enlarger.out_of_order = false
	_mode("crash")
	made = await Enlarger.fill(files, lacking, self)
	_expect("a program that breaks off at once is out of order as well", made == 0 and _starts() == starts + 2 and Enlarger.out_of_order and Enlarger._given_up.size() == given_up)
	Enlarger.out_of_order = false
	Enlarger._empty(into)
	_expect("the stand-in is taken away again", not Enlarger.installed() and not DirAccess.dir_exists_absolute(into))
	Enlarger.runner = _plainly

## Where the program and its pictures would go is found by trying.
func _folders() -> void:
	if OS.get_name() == "Windows":
		print("  --   folders are not locked here")
		return
	var base := home + "_folders"
	DirAccess.make_dir_recursive_absolute(base.path_join("locked"))
	var free := base.path_join("free")
	var own := base.path_join("own")
	_expect("a folder that can be made is the one to use", Enlarger.usable(free, own) == free)
	_expect("and asking leaves nothing behind", not DirAccess.dir_exists_absolute(free) and not DirAccess.dir_exists_absolute(own))
	var locked := base.path_join("locked")
	FileAccess.set_unix_permissions(locked, 365) # r-xr-xr-x
	var inside := locked.path_join("enlarged-textures")
	_expect("where the game's folder cannot be written to, the player's own is used", Enlarger.usable(inside, own) == own and not DirAccess.dir_exists_absolute(own))
	_expect("a folder that is there and cannot be written to stays the one in use, and nothing can be added", Enlarger.usable(locked, own) == "")
	_expect("with nowhere to write there is none", Enlarger.usable(inside, "") == "" and Enlarger.usable(inside, locked.path_join("other")) == "")
	Enlarger.root = inside
	Enlarger.runner = Callable()
	Settings.values.enlarged = false
	_expect("the question is asked about the folder that would be used", Enlarger.destination() == "")
	var menu := Menu.new()
	root.add_child(menu)
	await process_frame
	menu.go("enlarge")
	await process_frame
	var buttons := menu.find_children("*", "Button", true, false).filter(func(b: Node) -> bool: return not b.is_queued_for_deletion())
	_expect("with no folder to write to the page says so and offers no download", _said(menu).contains(Enlarger.CANNOT_WRITE) and _said(menu).contains(inside)
		and buttons.size() == 1 and buttons[0].text == "Back" and not DirAccess.dir_exists_absolute(inside))
	menu.queue_free()
	Enlarger.root = home
	_expect("in a folder that can be written to it is that folder", Enlarger.destination() == home)
	Enlarger.runner = _plainly
	Settings.values.enlarged = true
	FileAccess.set_unix_permissions(locked, 493)
	DirAccess.remove_absolute(locked)
	DirAccess.remove_absolute(base)

func _needs(files: GameFiles) -> void:
	Enlarger.note(PackedStringArray(["skins\\props\\crate1.dtx", "SKINS/PROPS/CRATE1.DTX", "Sprites\\A.spr"]))
	Enlarger.note(PackedStringArray(["skins/props/crate1.dtx"]))
	var needs := Enlarger.needs()
	_expect("what play turned out to need is remembered once", needs.size() == 2 and "SKINS/PROPS/CRATE1.DTX" in needs, str(needs))
	var world := WorldFile.new()
	world.parse(files.read("WORLDS/%s.DAT" % LEVEL))
	_expect("and wanted by the next level", "SKINS/PROPS/CRATE1.DTX" in Enlarger.wanted(world, files))
	Settings.values.enlarged = false
	Enlarger.note(PackedStringArray(["SKINS/PROPS/BARREL.DTX"]))
	_expect("nothing is remembered while it is switched off", Enlarger.needs().size() == 2)
	Settings.values.enlarged = true

func _button(menu: Menu, text: String) -> Button:
	for one: Button in menu.find_children("*", "Button", true, false):
		if not one.is_queued_for_deletion() and (one.text == text or one.name == text):
			return one
	return null

func _said(menu: Menu) -> String:
	var words := ""
	for one: Label in menu.find_children("*", "Label", true, false):
		if not one.is_queued_for_deletion():
			words += one.text + "\n"
	return words

## Nothing in the folder and no program: switching on asks before it fetches.
func _asks() -> void:
	Settings.values.enlarged = false
	var menu := Menu.new()
	root.add_child(menu)
	await process_frame
	menu.go("graphics")
	await process_frame
	var words := _said(menu)
	_expect("the page says what enlarging costs", words.contains("Enlarged textures") and words.contains("loads longer the first time"))
	_expect("and offers no removal while nothing is installed", _button(menu, "Remove the program and its pictures") == null and _button(menu, "Remove the pictures") == null)
	_button(menu, "enlarged").pressed.emit()
	_expect("switching on without the program asks first", menu.page == "enlarge" and not Settings.values.enlarged)
	await process_frame
	words = _said(menu)
	var has_pack := not Enlarger.package().is_empty()
	_expect("the question names the software, its source, the folder and the longer loading", not has_pack or (words.contains("additional software")
		and words.contains("Real-ESRGAN") and words.contains(Enlarger.ABOUT) and words.contains(home) and words.contains("Loading screens will be longer")))
	_expect("declining is the first choice", not has_pack or menu.find_children("*", "Button", true, false)[0].text == "Not now")
	_button(menu, "Not now" if has_pack else "Back").pressed.emit()
	_expect("declining leaves it off and fetches nothing", menu.page == "graphics" and not Settings.values.enlarged and not Enlarger.installed())
	Settings.values.enlarged = true # as chosen once, before the folder was taken away by hand
	menu.go("graphics")
	await process_frame
	_expect("with nothing in the folder the switch reads Off, whatever was once chosen", _button(menu, "enlarged").text == "Off" and not Enlarger.on()
		and _said(menu).contains("It was switched on, but neither the program nor any of its pictures"))
	_button(menu, "enlarged").pressed.emit()
	_expect("and one press asks, as it did the first time", not has_pack or menu.page == "enlarge")
	menu.queue_free()
	Settings.values.enlarged = true

## Large pictures in the folder and no program, as when the folder was made on
## another computer: they are used as they are, nothing is made, and a look
## through the levels says whether any are missing.
func _without(files: GameFiles) -> void:
	var world := WorldFile.new()
	world.parse(files.read("WORLDS/%s.DAT" % LEVEL))
	await Enlarger.fill(files, Enlarger.wanted(world, files), self) # with what play noted since
	Enlarger.runner = Callable() # the program is gone, its pictures are not
	Settings.values.enlarged = true
	_expect("pictures without the program are enough for the switch", not Enlarger.installed() and Enlarger.kept() > 10 and Enlarger.on())
	var lacking := ""
	for one in files.list("DTX"):
		if one.replace("\\", "/").to_upper().begins_with("TEXTURES/") and Enlarger.worth(files.read(one)) and not Enlarger.has(files.read(one)):
			lacking = one
			break
	var before := Enlarger.kept()
	runs = 0
	var made: int = await Enlarger.fill(files, PackedStringArray([lacking]), self)
	_expect("nothing is made without the program", made == 0 and runs == 0 and Enlarger.kept() == before and not DirAccess.dir_exists_absolute(home.path_join("work")))
	var builder := LevelBuilder.new()
	root.add_child(builder)
	builder.build(world, files, LEVEL)
	var library := builder.materials
	var path := ""
	for m in world.models:
		for t: String in m.textures:
			if path == "" and not t.to_upper().ends_with(".SPR") and Enlarger.has(files.read(t)):
				path = t
	_expect("a level is drawn with the pictures that are there", library.enlarging and library.plain.is_empty()
		and Vector2(library._picture(path, false).get_size()) == library.texture_size(path) * Enlarger.TIMES)
	_expect("and a picture that has none stays small", Vector2(library._picture(lacking, false).get_size()) == library.texture_size(lacking) and library.plain.has(lacking), lacking)
	builder.queue_free()
	_expect("before anybody looked, nothing is known to be all there", not Enlarger.complete())
	Enlarger.levels = PackedStringArray([LEVEL])
	var heard := []
	var found: Dictionary = await Enlarger.survey(files, self, func(done: int, all: int) -> void: heard.append([done, all]))
	_expect("a look through a level finds a large picture for each of its own", found.get("wanted", 0) > 10 and found.get("kept", 0) == found.get("wanted", 0)
		and found.get("folder", "") == home and Enlarger.complete() and heard == [[0, 1]], str(found))
	Enlarger.levels = PackedStringArray([LEVEL, "01_AMBUSH"])
	found = await Enlarger.survey(files, self)
	_expect("with another level it counts what is missing", found.get("wanted", 0) > found.get("kept", 0) and found.get("kept", 0) > 10 and not Enlarger.complete(), str(found))
	var known := Enlarger.found
	var answer := [null]
	var look := func() -> void: answer[0] = await Enlarger.survey(files, self)
	look.call()
	Enlarger.stop()
	await process_frame
	await process_frame
	_expect("a look that is stopped gives up and changes nothing", answer[0] == {} and Enlarger.found == known, str(answer[0]))
	var elsewhere := Enlarger.root
	Enlarger.root = home + "_other"
	_expect("what was counted in one folder says nothing about another", not Enlarger.complete() and not Enlarger.on())
	Enlarger.root = elsewhere

func _until(menu: Menu, left: String) -> void:
	for i in 1200:
		if menu.page != left:
			return
		await process_frame

func _menu(files: GameFiles) -> void:
	Settings.values.enlarged = false
	Enlarger.runner = Callable()
	Enlarger.found = {}
	Enlarger.levels = PackedStringArray([LEVEL, "01_AMBUSH"])
	var menu := Menu.new()
	root.add_child(menu)
	await process_frame
	menu.go("graphics")
	await process_frame
	var words := _said(menu)
	_expect("the page says that the pictures are used without a program", words.contains("No program is in place") and words.contains("the %d enlarged pictures" % Enlarger.kept())
		and words.contains(home) and _button(menu, "Download the program") != null and _button(menu, "Remove the pictures") != null and _button(menu, "Remove the program and its pictures") == null)
	_button(menu, "enlarged").pressed.emit()
	_expect("a menu that cannot look into the game asks what to do with them", menu.page == "partly" and not Settings.values.enlarged)
	await process_frame
	words = _said(menu)
	_expect("and says how many lie where, and that nothing is downloaded", words.contains("%d large pictures lie in this folder" % Enlarger.kept()) and words.contains(home) and words.contains("nothing is downloaded"))
	_expect("declining is the first choice there too", menu.find_children("*", "Button", true, false).filter(func(b: Node) -> bool: return not b.is_queued_for_deletion())[0].text == "Not now")
	_button(menu, "Not now").pressed.emit()
	_expect("declining leaves it off", menu.page == "graphics" and not Settings.values.enlarged)
	await process_frame
	menu.files = files
	_button(menu, "enlarged").pressed.emit()
	_expect("with the game's files it looks through the levels first", menu.page == "kept" and not Settings.values.enlarged)
	await process_frame
	_button(menu, "Stop").pressed.emit()
	_expect("the look can be stopped", menu.page == "graphics" and not Settings.values.enlarged)
	for i in 6:
		await process_frame
	_expect("and then leaves everything as it was", menu.page == "graphics" and not Settings.values.enlarged and Enlarger.found.is_empty())
	_button(menu, "enlarged").pressed.emit()
	await _until(menu, "kept")
	_expect("it finds pictures missing and asks", menu.page == "partly" and not Settings.values.enlarged and Enlarger.found.get("wanted", 0) > Enlarger.found.get("kept", 0), str(Enlarger.found))
	await process_frame
	_expect("with the count of both", _said(menu).contains("%d of the %d pictures the levels are built from" % [Enlarger.found.get("kept", 0), Enlarger.found.get("wanted", 0)]))
	_button(menu, "Switch on with what is here").pressed.emit()
	_expect("they can be switched on as they are", menu.page == "graphics" and Settings.values.enlarged and Enlarger.on())
	await process_frame
	_expect("and the page shows it", _button(menu, "enlarged").text == "On" and _said(menu).contains("A picture that has none stays small."))
	_button(menu, "enlarged").pressed.emit()
	_expect("the switch switches off as ever", menu.page == "graphics" and not Settings.values.enlarged)
	_button(menu, "enlarged").pressed.emit()
	_expect("what was counted once is not counted again", menu.page == "partly")
	menu.back()
	await process_frame
	Enlarger.found = {}
	Enlarger.levels = PackedStringArray([LEVEL])
	_button(menu, "enlarged").pressed.emit()
	_expect("with every picture there it looks", menu.page == "kept")
	await _until(menu, "kept")
	_expect("and switches on without a question", menu.page == "graphics" and Settings.values.enlarged and Enlarger.complete())
	await process_frame
	_expect("saying so", _said(menu).contains("Every picture the levels are built from is among them."))
	_button(menu, "enlarged").pressed.emit()
	_button(menu, "enlarged").pressed.emit()
	_expect("after that the switch just switches", menu.page == "graphics" and Settings.values.enlarged)
	_button(menu, "Remove the pictures").pressed.emit()
	_expect("removing the pictures asks first, and speaks of pictures only", menu.page == "unenlarge")
	await process_frame
	_expect("in its own words", _said(menu).contains("The %d enlarged pictures are deleted" % Enlarger.kept()))
	_button(menu, "Keep them").pressed.emit()
	_expect("and can be declined", menu.page == "graphics" and Enlarger.kept() > 0 and Settings.values.enlarged)
	await process_frame
	Settings.values.enlarged = false
	Enlarger.found = {}
	Enlarger.runner = _plainly # as if it were installed
	menu.go("graphics")
	await process_frame
	_button(menu, "enlarged").pressed.emit()
	_expect("with the program in place the switch just switches", menu.page == "graphics" and Settings.values.enlarged and _button(menu, "enlarged").text == "On")
	_button(menu, "Remove the program and its pictures").pressed.emit()
	_expect("removal asks first", menu.page == "unenlarge" and Enlarger.kept() > 0)
	_button(menu, "Keep them").pressed.emit()
	_expect("and can be declined", menu.page == "graphics" and Enlarger.kept() > 0 and Settings.values.enlarged)
	menu.queue_free()
	Enlarger.levels = PackedStringArray()

func _removal() -> void:
	var beside := home + "_beside.txt"
	FileAccess.open(beside, FileAccess.WRITE).store_string("not ours")
	Enlarger._empty(home.get_base_dir())
	_expect("nothing outside the feature's folder can be emptied", FileAccess.file_exists(beside) and DirAccess.dir_exists_absolute(home))
	Enlarger.found = {"wanted": 3, "kept": 3, "folder": home}
	var menu := Menu.new()
	root.add_child(menu)
	menu.go("unenlarge")
	_button(menu, "Remove").pressed.emit()
	_expect("removing takes the pictures, the list and the folder, and switches off",
		not DirAccess.dir_exists_absolute(home) and not Settings.values.enlarged and Enlarger.kept() == 0 and Enlarger.needs().is_empty())
	_expect("and what a look had counted", Enlarger.found.is_empty() and not Enlarger.complete())
	Enlarger.note(PackedStringArray(["SKINS/PROPS/CRATE1.DTX"])) # as a level still in play does when it draws something new
	_expect("a level still in play does not bring the folder back", not DirAccess.dir_exists_absolute(home) and Enlarger.needs().is_empty())
	_expect("and leaves what lies beside it", FileAccess.file_exists(beside))
	DirAccess.remove_absolute(beside)
	menu.queue_free()
