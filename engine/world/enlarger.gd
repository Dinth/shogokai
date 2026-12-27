class_name Enlarger
extends RefCounted
## "Enlarged textures": a neural network draws the game's small pictures four
## times as large. The work is done by Real-ESRGAN, a free program that is not
## part of ShogoKai: the player chooses to fetch it, from its makers' own page.
## A picture is enlarged once, while a level loads, and then kept on disk in a
## folder beside the game, so that only the first visit to a level waits for it.
## Nothing here is drawn in the middle of play. Pictures that are kept are used
## whether or not the program is there: a folder of them made on another
## computer, or left when the program was taken away, needs nothing fetched.

const MODEL := "realesrgan-x4plus"
const TIMES := 4
## Dots of a picture's own far side that are laid round it before it is
## enlarged, so that it still meets itself where a wall repeats it.
const RING := 8
const SMALLEST := 32 ## a picture shorter than this on its longer side stays as it is
const MADE_BY := "x4plus-4-8" ## part of every kept name: changes when the pictures would come out different
const STUCK := 120.0 ## seconds without a new picture after which the program is stopped
const FOLDER := "enlarged-textures"
const ABOUT := "https://github.com/xinntao/Real-ESRGAN"
const FROM := "https://github.com/xinntao/Real-ESRGAN/releases/download/v0.2.5.0/"
## What is fetched for each kind of computer, and what it must add up to.
const PACKAGES := {
	"Windows": {"file": "realesrgan-ncnn-vulkan-20220424-windows.zip", "bytes": 45474481,
		"sha256": "abc02804e17982a3be33675e4d471e91ea374e65b70167abc09e31acb412802d",
		"program": "realesrgan-ncnn-vulkan.exe", "with": ["vcomp140.dll", "vcomp140d.dll"]},
	"Linux": {"file": "realesrgan-ncnn-vulkan-20220424-ubuntu.zip", "bytes": 46931474,
		"sha256": "e5aa6eb131234b87c0c51f82b89390f5e3e642b7b70f2b9bbe95b6a285a40c96",
		"program": "realesrgan-ncnn-vulkan", "with": []},
	"macOS": {"file": "realesrgan-ncnn-vulkan-20220424-macos.zip", "bytes": 51817124,
		"sha256": "e0ad05580abfeb25f8d8fb55aaf7bedf552c375b5b4d9bd3c8d59764d2cc333a",
		"program": "realesrgan-ncnn-vulkan", "with": []},
}
const MODEL_FILES: PackedStringArray = ["models/realesrgan-x4plus.bin", "models/realesrgan-x4plus.param"]

## Tests keep everything in a folder of their own, and enlarge with this in the
## program's place: (folder of pictures, folder for the large ones) -> bool.
static var root := ""
static var runner := Callable()
static var _fetching: HTTPRequest
static var _given_up := {} ## pictures the program did not make; not tried again before the game is started anew
## What survey() last found, or nothing: {"wanted", "kept", "folder"}.
static var found := {}
## The levels survey() looks through; all of the game's while this is empty. Tests name one or two.
static var levels := PackedStringArray()
static var _looks := 0 ## counts the looks through the levels; one that is no longer the last gives up

# Where things are

## The folder that holds the program and its pictures, or where it would go:
## beside the game, or with the player's own files when that cannot be written.
static func folder() -> String:
	if root != "":
		return root
	var own := ProjectSettings.globalize_path("user://" + FOLDER)
	if not OS.has_feature("template"):
		return own # run from the source: there is no game folder to speak of
	var beside := OS.get_executable_path().get_base_dir().path_join(FOLDER)
	if DirAccess.dir_exists_absolute(beside) or not DirAccess.dir_exists_absolute(own):
		return beside
	return own

## What this kind of computer would fetch, or nothing when no program is made for it.
static func package() -> Dictionary:
	return PACKAGES.get(OS.get_name(), {})

static func program() -> String:
	return folder().path_join("program").path_join(package().get("program", "none"))

static func installed() -> bool:
	if runner.is_valid():
		return true
	if package().is_empty() or not FileAccess.file_exists(program()):
		return false
	for one in MODEL_FILES:
		if not FileAccess.file_exists(folder().path_join("program").path_join(one)):
			return false
	return true

## True when levels are to be drawn with enlarged pictures: the switch is on,
## and there is the program to make them or there are pictures made before.
static func on() -> bool:
	return Settings.values.get("enlarged", false) and (installed() or kept() > 0)

## How many pictures are kept.
static func kept() -> int:
	var count := 0
	if not DirAccess.dir_exists_absolute(folder().path_join("kept")):
		return 0
	for one in DirAccess.get_files_at(folder().path_join("kept")):
		if one.ends_with(".webp") and not one.ends_with("-glow.webp"):
			count += 1
	return count

## Looks through the levels for the pictures they are drawn with and counts
## those that have a large one kept: {"wanted", "kept", "folder"}, also left in
## `found`. With all of them kept the program has nothing left to make for the
## levels. `tell` hears (levels looked through, levels in all). A level at a
## time with a frame between, so that whatever shows the wait stays alive; a
## look that was stopped returns nothing and leaves `found` as it was.
## What people, mechs and weapons wear is counted as far as earlier levels noted
## it (see note): which of it a level needs shows only when the level is played.
static func survey(files: GameFiles, tree: SceneTree, tell := Callable()) -> Dictionary:
	var through := levels.duplicate()
	if through.is_empty():
		for path in files.list("DAT"):
			if path.begins_with("WORLDS/"):
				through.append(path.trim_prefix("WORLDS/").trim_suffix(".DAT"))
		through.sort()
	var here := folder()
	var seen := {} # names of textures looked at
	var have := {} # kept name of each picture worth enlarging: whether it is kept
	_looks += 1
	var mine := _looks
	for i in through.size():
		if tell.is_valid():
			tell.call(i, through.size())
		await tree.process_frame
		if _looks != mine: # stopped, or begun anew
			return {}
		var world := WorldFile.new()
		if world.parse(files.read("WORLDS/%s.DAT" % through[i])) != OK:
			continue
		for named in wanted(world, files):
			if seen.has(named):
				continue
			seen[named] = true
			for path in MaterialLibrary.pictures_of(files, named):
				var data := files.read(path) if files.has(path) else PackedByteArray()
				if worth(data):
					have[name_of(data)] = FileAccess.file_exists(_kept(name_of(data)))
	found = {"wanted": have.size(), "kept": have.values().count(true), "folder": here}
	return found

## True when the last look through the levels found a large picture for every one of theirs.
static func complete() -> bool:
	return found.get("folder", "") == folder() and found.wanted > 0 and found.kept == found.wanted

# The pictures

## The header of a texture file says whether enlarging it is worth the wait.
static func worth(data: PackedByteArray) -> bool:
	if data.size() < DtxTexture.HEADER + DtxTexture.PALETTE or data.decode_u32(0) != 0 or data.decode_s32(4) != -2:
		return false
	return maxi(data.decode_u16(8), data.decode_u16(10)) >= SMALLEST

## The name a texture's large picture is kept under: it follows from what is
## in the file, so a changed picture is enlarged anew and a shared one once.
static func name_of(data: PackedByteArray) -> String:
	var sum := HashingContext.new()
	sum.start(HashingContext.HASH_SHA256)
	sum.update(data)
	sum.update(MADE_BY.to_utf8_buffer())
	return sum.finish().hex_encode().left(32)

static func _kept(name: String, glow := false) -> String:
	return folder().path_join("kept").path_join(name + ("-glow.webp" if glow else ".webp"))

static func has(data: PackedByteArray) -> bool:
	return worth(data) and FileAccess.file_exists(_kept(name_of(data)))

## The large picture of a texture, or null when none is kept. `glow` asks for
## its glowing parts alone, on black.
static func fetch(data: PackedByteArray, glow := false) -> Image:
	if not worth(data):
		return null
	var path := _kept(name_of(data), glow)
	if not FileAccess.file_exists(path):
		return null
	var whole := Image.load_from_file(path)
	var size := Vector2i(data.decode_u16(8), data.decode_u16(10)) * TIMES
	if whole == null or whole.get_size() != size + Vector2i.ONE * RING * TIMES * 2:
		DirAccess.remove_absolute(path) # spoilt: made anew when a level next loads
		return null
	return whole.get_region(Rect2i(Vector2i.ONE * RING * TIMES, size))

## The picture with a ring of its own far sides round it.
static func ringed(image: Image) -> Image:
	var w := image.get_width()
	var h := image.get_height()
	var wide := Image.create(w + RING * 2, h + RING * 2, false, image.get_format())
	var left := RING - ceili(float(RING) / w) * w
	var top := RING - ceili(float(RING) / h) * h
	for y in range(top, h + RING * 2, h):
		for x in range(left, w + RING * 2, w):
			wide.blit_rect(image, Rect2i(0, 0, w, h), Vector2i(x, y))
	return wide

## One value of every dot of a picture, as a grey picture: its cover (3) or how much it glows.
static func _layer(image: Image, channel: int) -> Image:
	var all := image.get_data()
	var one := PackedByteArray()
	one.resize(all.size() / 4)
	for i in one.size():
		one[i] = all[i * 4 + channel]
	return Image.create_from_data(image.get_width(), image.get_height(), false, Image.FORMAT_L8, one)

## A grey picture ringed and made as large as the enlarged one, with soft steps.
static func _stretched(grey: Image) -> PackedByteArray:
	var wide := ringed(grey)
	wide.resize(wide.get_width() * TIMES, wide.get_height() * TIMES, Image.INTERPOLATE_CUBIC)
	return wide.get_data()

## The enlarged picture with the texture's own cover put back: the program is
## given the colours alone.
static func _covered(large: Image, original: Image) -> Image:
	var cover := _stretched(_layer(original, 3))
	large.convert(Image.FORMAT_RGBA8)
	var all := large.get_data()
	if cover.size() * 4 != all.size():
		return null
	for i in cover.size():
		all[i * 4 + 3] = cover[i]
	return Image.create_from_data(large.get_width(), large.get_height(), false, Image.FORMAT_RGBA8, all)

## The glowing parts of the enlarged picture on black, from where the small one glows.
static func _glowing(large: Image, places: Image) -> Image:
	var share := _stretched(_layer(places, 3))
	var solid: Image = large.duplicate()
	solid.convert(Image.FORMAT_RGB8)
	var all := solid.get_data()
	if share.size() * 3 != all.size():
		return null
	var lit := PackedByteArray()
	lit.resize(all.size())
	for i in share.size():
		var s := share[i]
		if s > 0:
			lit[i * 3] = all[i * 3] * s / 255
			lit[i * 3 + 1] = all[i * 3 + 1] * s / 255
			lit[i * 3 + 2] = all[i * 3 + 2] * s / 255
	return Image.create_from_data(solid.get_width(), solid.get_height(), false, Image.FORMAT_RGB8, lit)

# Enlarging

## Every texture a level's walls, floors and skies are drawn with, and whatever
## else earlier levels turned out to need: skins, and the faces of liquids.
static func wanted(world: WorldFile, files: GameFiles) -> PackedStringArray:
	var all := {}
	for m in world.models:
		for path: String in m.textures:
			all[path.to_upper()] = true
	for path in needs():
		all[path.to_upper()] = true
	return PackedStringArray(all.keys())

## Enlarges those of the textures that have no large picture yet, and keeps
## them. `tell` hears how far it is: (pictures done, pictures in all). Returns
## how many were made; what could not be made stays as it is in the game.
static func fill(files: GameFiles, paths: PackedStringArray, tree: SceneTree, tell := Callable()) -> int:
	if not installed():
		return 0
	var todo := {}
	for named in paths:
		for path in MaterialLibrary.pictures_of(files, named): # an animated one is all its pictures
			if not files.has(path):
				continue
			var data := files.read(path)
			if worth(data) and not todo.has(name_of(data)) and not has(data) and not _given_up.has(name_of(data)):
				todo[name_of(data)] = data
	if todo.is_empty():
		return 0
	var work := folder().path_join("work")
	_empty(work)
	DirAccess.make_dir_recursive_absolute(work.path_join("in"))
	DirAccess.make_dir_recursive_absolute(work.path_join("out"))
	DirAccess.make_dir_recursive_absolute(folder().path_join("kept"))
	var small := {}
	for name: String in todo:
		var image := DtxTexture.decode(todo[name])
		if image == null:
			continue
		small[name] = image
		var solid: Image = image.duplicate()
		solid.convert(Image.FORMAT_RGB8)
		ringed(solid).save_png(work.path_join("in/%s.png" % name))
		if small.size() % 16 == 0:
			if tell.is_valid():
				tell.call(0, todo.size())
			await tree.process_frame
	var ran: bool = await _run(work, small.size(), tree, tell)
	var made := 0
	for name: String in small:
		var out := work.path_join("out/%s.webp" % name)
		if FileAccess.file_exists(out) and _keep(name, out, small[name], todo[name]):
			made += 1
		else:
			_given_up[name] = true
	_empty(work)
	if not ran or made < small.size():
		push_warning("Enlarged %d of %d textures; the rest stay as they are." % [made, small.size()])
	return made

## Puts one large picture where it is kept, with its cover and its glow.
static func _keep(name: String, out: String, original: Image, data: PackedByteArray) -> bool:
	var places := DtxTexture.glow_places(data)
	var masked := original.detect_alpha() != Image.ALPHA_NONE
	if places == null and not masked: # as the program wrote it
		return DirAccess.rename_absolute(out, _kept(name)) == OK
	var large := Image.load_from_file(out)
	if large == null or large.get_size() != (original.get_size() + Vector2i.ONE * RING * 2) * TIMES:
		return false
	if places:
		var glow := _glowing(large, places)
		if glow == null or glow.save_webp(_kept(name, true)) != OK:
			return false
	if not masked:
		return DirAccess.rename_absolute(out, _kept(name)) == OK
	var covered := _covered(large, original)
	return covered != null and covered.save_webp(_kept(name)) == OK

## Runs the program over a folder of pictures and waits for it, a frame at a
## time, so the loading screen stays alive.
static func _run(work: String, all: int, tree: SceneTree, tell: Callable) -> bool:
	var from := work.path_join("in")
	var to := work.path_join("out")
	if runner.is_valid():
		return runner.call(from, to)
	var id := OS.create_process(program(), PackedStringArray(["-i", from, "-o", to, "-n", MODEL,
		"-s", str(TIMES), "-f", "webp", "-m", folder().path_join("program/models")]))
	if id <= 0:
		return false
	var done := -1
	var last := Time.get_ticks_msec()
	var looked := 0
	while OS.is_process_running(id):
		await tree.process_frame
		var now := Time.get_ticks_msec()
		if now - looked < 200:
			continue
		looked = now
		var count := DirAccess.get_files_at(to).size()
		if count != done:
			done = count
			last = now
			if tell.is_valid():
				tell.call(done, all)
		elif now - last > STUCK * 1000.0:
			OS.kill(id)
			return false
	return OS.get_process_exit_code(id) == 0

# What levels turned out to need

static func needs() -> PackedStringArray:
	var file := FileAccess.open(folder().path_join("needs.txt"), FileAccess.READ)
	return file.get_as_text().split("\n", false) if file else PackedStringArray()

## Remembers textures that were asked for in play and had no large picture,
## so that the next level to load enlarges them too.
static func note(paths: PackedStringArray) -> void:
	var known := {}
	for one in needs():
		known[one] = true
	var size := known.size()
	for one in paths:
		known[one.replace("\\", "/").to_upper()] = true
	if known.size() == size:
		return
	DirAccess.make_dir_recursive_absolute(folder())
	var file := FileAccess.open(folder().path_join("needs.txt"), FileAccess.WRITE)
	if file:
		file.store_string("\n".join(PackedStringArray(known.keys())) + "\n")

# Fetching the program and taking it away

## Fetches the program, checks that it is the one expected, unpacks it and tries
## it on one picture. `tell` hears (bytes so far, bytes in all); with 0 bytes in
## all it is being tried out. Returns what went wrong, or "" when all is well.
static func install(host: Node, tell := Callable()) -> String:
	var pack := package()
	if pack.is_empty():
		return "No ready-made program exists for this kind of computer (%s)." % OS.get_name()
	var into := _make_folder()
	if into == "":
		return "Could not write to the game's folder or to your own files."
	var zip := into.path_join("download.zip")
	var answer := []
	_fetching = HTTPRequest.new()
	_fetching.download_file = zip
	_fetching.use_threads = true
	_fetching.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
		answer.append(result)
		answer.append(code))
	host.add_child(_fetching)
	if _fetching.request(FROM + pack.file) != OK:
		_done_fetching()
		return "Could not start the download."
	while answer.is_empty():
		if tell.is_valid():
			tell.call(_fetching.get_downloaded_bytes(), pack.bytes)
		await host.get_tree().process_frame
		if _fetching == null or not is_instance_valid(_fetching): # stopped by the player
			DirAccess.remove_absolute(zip)
			return "Stopped."
	_done_fetching()
	if answer[0] != HTTPRequest.RESULT_SUCCESS or answer[1] != 200:
		DirAccess.remove_absolute(zip)
		return "The download failed (%d, answer %d). Is this computer on the internet?" % [answer[0], answer[1]]
	var problem := unpack(zip, pack)
	DirAccess.remove_absolute(zip)
	if problem != "":
		return problem
	if tell.is_valid():
		tell.call(0, 0)
	await host.get_tree().process_frame
	if not await try_out(host.get_tree()):
		_empty(folder().path_join("program"))
		return "The program was fetched but did not work on this computer. It needs a graphics card with Vulkan."
	return ""

## Stops a download that is under way, and a look through the levels.
static func stop() -> void:
	_looks += 1
	if _fetching and is_instance_valid(_fetching):
		_fetching.cancel_request()
		_done_fetching()

static func _done_fetching() -> void:
	if _fetching and is_instance_valid(_fetching):
		_fetching.queue_free()
	_fetching = null

## Makes the folder: beside the game when that can be written, else with the player's own files.
static func _make_folder() -> String:
	var tries := PackedStringArray([folder(), ProjectSettings.globalize_path("user://" + FOLDER)])
	for one in tries:
		DirAccess.make_dir_recursive_absolute(one)
		var probe := FileAccess.open(one.path_join("probe"), FileAccess.WRITE)
		if probe:
			probe.close()
			DirAccess.remove_absolute(one.path_join("probe"))
			return one
		DirAccess.remove_absolute(one) # empty, and of no use
	return ""

## Takes the program and its one model out of a fetched package, if the package
## is the one expected. Returns what went wrong, or "".
static func unpack(zip: String, pack: Dictionary) -> String:
	if FileAccess.get_sha256(zip) != pack.sha256:
		return "What arrived is not the program that was expected, so it was thrown away."
	var reader := ZIPReader.new()
	if reader.open(zip) != OK:
		return "The fetched package could not be opened."
	var inside := reader.get_files()
	var into := folder().path_join("program")
	DirAccess.make_dir_recursive_absolute(into.path_join("models"))
	var wanted := PackedStringArray([pack.program])
	wanted.append_array(PackedStringArray(pack.with))
	wanted.append_array(MODEL_FILES)
	for one in wanted:
		var file := FileAccess.open(into.path_join(one), FileAccess.WRITE) if one in inside else null
		if file == null:
			reader.close()
			return "The fetched package could not be unpacked (%s)." % one
		file.store_buffer(reader.read_file(one))
		file.close()
	reader.close()
	if OS.get_name() != "Windows":
		FileAccess.set_unix_permissions(into.path_join(pack.program), 493) # rwxr-xr-x
	return ""

## Enlarges one made-up picture, to see that the program runs here.
static func try_out(tree: SceneTree) -> bool:
	var work := folder().path_join("work")
	_empty(work)
	DirAccess.make_dir_recursive_absolute(work.path_join("in"))
	DirAccess.make_dir_recursive_absolute(work.path_join("out"))
	var probe := Image.create(32, 32, false, Image.FORMAT_RGB8)
	for y in 32:
		for x in 32:
			probe.set_pixel(x, y, Color(x / 31.0, y / 31.0, 0.5 if (x / 4 + y / 4) % 2 == 0 else 0.2))
	probe.save_png(work.path_join("in/probe.png"))
	var ran: bool = await _run(work, 1, tree, Callable())
	var large := Image.load_from_file(work.path_join("out/probe.webp")) if FileAccess.file_exists(work.path_join("out/probe.webp")) else null
	_empty(work)
	return ran and large != null and large.get_size() == Vector2i(32, 32) * TIMES

## Takes away the program and every picture it made.
static func remove() -> void:
	stop()
	found = {} # what a look through the levels counted is gone with them
	for part: String in ["program", "kept", "work"]:
		_empty(folder().path_join(part))
	for one: String in ["needs.txt", "download.zip"]:
		DirAccess.remove_absolute(folder().path_join(one))
	DirAccess.remove_absolute(folder()) # only if nothing else lies in it

## Deletes a folder of this feature with all that is in it, and nothing else.
static func _empty(path: String) -> void:
	if folder() == "" or not path.begins_with(folder().path_join("")) or not DirAccess.dir_exists_absolute(path):
		return
	for one in DirAccess.get_directories_at(path):
		_empty(path.path_join(one))
	for one in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(one))
	DirAccess.remove_absolute(path)
