class_name Score
extends RefCounted
## Reads one folder of the user's music: short sections, the styles that hold their
## notes, and the bank of instruments. The layout was learned from the files alone.
##
## A section names a style and one of its four patterns, a tempo and a number of
## bars. Sections are called a, c and h with a number for calm, combat and heavy
## fighting, "s" for silence, and "atc" and the like for the way from one to another.

const RATE := 22050 ## samples per second of every recording in the banks
const BEAT := 192 ## ticks
## What a file may claim before it is taken for damaged. The game's own music
## stays far inside all of these: 86 to 170 beats a minute, sections of 11
## seconds at most, lists two deep.
const SLOWEST := 20.0 ## beats a minute
const FASTEST := 600.0
const LONGEST := 300.0 ## seconds of one section
const DEEPEST := 16 ## lists inside lists
const LOUDEST := 4.0 ## times as loud as recorded
const HIGHEST := 127 ## the last key there is
const OUT_OF_TUNE := 12.0 ## keys a recording may be tuned up or down

class Note:
	var start := 0 ## ticks from the start of the section
	var length := 0
	var part := 0
	var key := 60
	var force := 127
	var variations := 0xffff ## one bit for each variation that plays this note

class Section:
	var title := ""
	var tempo := 120.0
	var ticks := 0
	var programs: PackedByteArray
	var volumes: PackedByteArray
	var sides: PackedByteArray
	var notes: Array[Note] = []
	func seconds() -> float:
		return ticks * 60.0 / (tempo * BEAT)

class Zone:
	var low := 0
	var high := 127
	var wave := 0
	var home := 60 ## the key that plays the recording as it is
	var tune := 0.0 ## in keys
	var gain := 1.0
	var loop_from := -1
	var loop_length := 0
	var attack := 0.0 ## seconds
	var release := 0.0

var sections := {} ## title to Section
var programs := {} ## program number to its regions
var waves: Array[PackedFloat32Array] = []
var problems: PackedStringArray = []

## Opens a folder whatever the case of its name. Returns false when it is not there.
func open(folder: String) -> bool:
	var dir := DirAccess.open(folder)
	if dir == null:
		return false
	var styles := {}
	var plans: PackedStringArray = []
	for file in dir.get_files():
		match file.get_extension().to_lower():
			"sty": _read_style(FileAccess.get_file_as_bytes(folder.path_join(file)), styles)
			"dls": _read_bank(FileAccess.get_file_as_bytes(folder.path_join(file)))
			"sec": plans.append(file)
	for file in plans:
		_read_section(file.get_basename().to_lower(), FileAccess.get_file_as_bytes(folder.path_join(file)), styles)
	_settle()
	return not sections.is_empty() and not waves.is_empty()

## The numbered sections of a mood in the order they are meant to follow.
func of_mood(letter: String) -> PackedStringArray:
	var numbers := []
	for title: String in sections:
		if title.begins_with(letter) and title.substr(1).is_valid_int():
			numbers.append(title.substr(1).to_int())
	numbers.sort()
	return PackedStringArray(numbers.map(func(n: int) -> String: return letter + str(n)))

## Chunks between two offsets as [list name, chunk name, from, to]. In the style
## and section files a chunk of odd length may be followed by a stray byte.
## No chunk reaches past the end of what holds it, whatever size it claims.
static func _chunks(data: PackedByteArray, at: int, end: int, inside := "", depth := 0) -> Array:
	var found := []
	end = mini(end, data.size())
	while at + 8 <= end:
		if data[at] == 0:
			at += 1
			continue
		var name := data.slice(at, at + 4).get_string_from_ascii()
		var size := data.decode_u32(at + 4)
		if name == "RIFF" or name == "LIST":
			var kind := data.slice(at + 8, at + 12).get_string_from_ascii()
			found.append([inside, kind, at + 12, mini(at + 8 + size, end)])
			if depth < DEEPEST:
				found.append_array(_chunks(data, at + 12, at + 8 + size, kind, depth + 1))
		else:
			found.append([inside, name, at + 8, mini(at + 8 + size, end)])
		at += 8 + size
	return found

static func _text(data: PackedByteArray, at: int, room: int) -> String:
	return data.slice(at, at + room).get_string_from_utf16()

func _read_style(data: PackedByteArray, styles: Dictionary) -> void:
	var patterns := []
	var step := 0
	var pattern := {}
	for chunk: Array in _chunks(data, 0, data.size()):
		var at: int = chunk[2]
		var room: int = chunk[3] - at
		match chunk[1]:
			"styl": styles[_text(data, at, mini(room, 32)).to_lower()] = patterns
			"patt":
				pattern = {}
				if room < 14:
					problems.append("a pattern that is cut short")
					continue
				pattern = {"ticks": data.decode_u32(at + 4), "groove": data.decode_u32(at + 8), "grid": data.decode_u16(at + 12), "notes": [] as Array[Note]}
				patterns.append(pattern)
			"clik":
				if room >= 2:
					step = data.decode_u16(at)
			"note":
				# Each note takes as many bytes as the chunk says first, 14 at least.
				var size := data.decode_u16(at) if room >= 2 else 0
				if size < 14 or pattern.is_empty():
					problems.append("notes that cannot be read")
					continue
				for i in range(at + 2, chunk[3] - size + 1, size):
					var note := Note.new()
					note.part = data[i + 1]
					note.start = step * pattern.grid + data.decode_s16(i + 2)
					note.variations = data.decode_u32(i + 4)
					note.key = data[i + 8]
					note.force = data[i + 9]
					note.length = data.decode_u16(i + 12)
					pattern.notes.append(note)

func _read_section(title: String, data: PackedByteArray, styles: Dictionary) -> void:
	var section := Section.new()
	section.title = title
	var style := ""
	var groove := 0
	var whole := 0 # the parts a section cannot do without: 1 its tempo and length, 2 its band
	for chunk: Array in _chunks(data, 0, data.size()):
		var at: int = chunk[2]
		var room: int = chunk[3] - at
		match chunk[1]:
			"secn":
				if room >= 44:
					section.tempo = data.decode_u16(at + 36)
					section.ticks = data.decode_u16(at + 40) * data.decode_u16(at + 42)
					whole |= 1
			"sref": style = _text(data, at, room).to_lower()
			"band":
				if room >= 88: # sixteen parts: their instruments, how loud and to which side
					section.programs = data.slice(at + 40, at + 56)
					section.volumes = data.slice(at + 56, at + 72)
					section.sides = data.slice(at + 72, at + 88)
					whole |= 2
			"cmnd":
				if room >= 10:
					groove = data.decode_u32(at + 6)
	# A tempo of nothing or a length without end would ask for a recording no memory holds.
	if whole != 3 or section.tempo < SLOWEST or section.tempo > FASTEST or section.ticks <= 0 or section.seconds() > LONGEST:
		problems.append("%s cannot be read" % title)
		return
	for pattern: Dictionary in styles.get(style, []):
		if pattern.groove & groove:
			section.notes = pattern.notes
			sections[title] = section
			return
	problems.append("%s has no pattern in %s" % [title, style])

func _read_bank(data: PackedByteArray) -> void:
	var regions: Array = []
	var region: Zone = null
	var shape := [0.0, 0.0] # attack and release of the whole instrument
	var list := []
	# No chunk reaches past the end of what holds it, whatever size it claims.
	var walk := func(self_: Callable, at: int, end: int, inside: String, depth: int) -> void:
		end = mini(end, data.size())
		while at + 8 <= end:
			var name := data.slice(at, at + 4).get_string_from_ascii()
			var size := data.decode_u32(at + 4)
			if name == "RIFF" or name == "LIST":
				var kind := data.slice(at + 8, at + 12).get_string_from_ascii()
				list.append([kind, "begin", 0, 0])
				if depth < DEEPEST:
					self_.call(self_, at + 12, at + 8 + size, kind, depth + 1)
				list.append([kind, "end", 0, 0])
			else:
				list.append([inside, name, at + 8, mini(at + 8 + size, end)])
			at += 8 + size + (size & 1)
	walk.call(walk, 0, data.size(), "", 0)
	var in_region := false
	for chunk: Array in list:
		var at: int = chunk[2]
		var room: int = chunk[3] - at
		match [chunk[0], chunk[1]]:
			["ins ", "begin"]:
				regions = []
				shape = [0.0, 0.0]
			["ins ", "insh"]:
				if room >= 12:
					programs[data.decode_u32(at + 8) & 127] = regions
			["ins ", "end"]:
				for one: Zone in regions:
					if one.attack < 0.0:
						one.attack = shape[0]
						one.release = shape[1]
			["rgn ", "begin"]:
				region = Zone.new()
				region.attack = -1.0
				in_region = true
				regions.append(region)
			["rgn ", "end"]: in_region = false
			["rgn ", "rgnh"]:
				if room >= 4:
					region.low = data.decode_u16(at)
					region.high = data.decode_u16(at + 2)
			["rgn ", "wsmp"]:
				if room >= 20:
					# Both decide how fast the recording is played: without bounds a note
					# would run through it faster than any number can follow.
					region.home = mini(data.decode_u16(at + 4), HIGHEST)
					region.tune = clampf(data.decode_s16(at + 6) / 100.0, -OUT_OF_TUNE, OUT_OF_TUNE)
					region.gain = minf(db_to_linear(data.decode_s32(at + 8) / 655360.0), LOUDEST)
					if data.decode_u32(at + 16) > 0 and room >= 36:
						region.loop_from = data.decode_u32(at + 28)
						region.loop_length = data.decode_u32(at + 32)
			["rgn ", "wlnk"]:
				if room >= 12:
					region.wave = data.decode_u32(at + 8)
			["lart", "art1"]:
				var attack := 0.0
				var release := 0.0
				# As many links as the chunk has room for, however many it claims.
				for i in mini(data.decode_u32(at + 4), (room - 8) / 12) if room >= 8 else 0:
					var link := at + 8 + 12 * i
					if data.decode_u16(link) == 0 and data.decode_u16(link + 2) == 0: # not steered by anything
						var seconds := pow(2.0, data.decode_s32(link + 8) / 65536.0 / 1200.0)
						match data.decode_u16(link + 4):
							0x206: attack = seconds
							0x209: release = seconds
				if in_region:
					region.attack = attack
					region.release = release
				else:
					shape = [attack, release]
			["wave", "fmt "]:
				if room < 16 or data.decode_u16(at + 2) != 1 or data.decode_u32(at + 4) != RATE or data.decode_u16(at + 14) != 16:
					problems.append("a recording of another kind")
			["wave", "data"]:
				var wave := PackedFloat32Array()
				wave.resize((chunk[3] - at) / 2)
				for i in wave.size():
					wave[i] = data.decode_s16(at + i * 2) / 32768.0
				waves.append(wave)

## A loop must lie inside its recording, or the note is played without one.
## Asked once everything is read: a bank names its recordings before it holds them.
func _settle() -> void:
	for regions: Array in programs.values():
		for one: Zone in regions:
			if one.loop_from >= 0 and one.wave < waves.size() and (one.loop_length <= 0 or one.loop_from + one.loop_length > waves[one.wave].size()):
				one.loop_from = -1
				one.loop_length = 0

## Where a key of a program sounds from, or null when it is silent.
func region_of(program: int, key: int) -> Zone:
	for one: Zone in programs.get(program, []):
		if key >= one.low and key <= one.high and one.wave < waves.size() and waves[one.wave].size() > 1:
			return one
	return null
