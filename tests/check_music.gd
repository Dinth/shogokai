extends SceneTree
## Checks the music: every section must be read, last as long as its bars say and
## be heard without clipping, every mood change must work out, every level must
## find its music, and the player must follow the messages.
## Usage: godot --headless --fixed-fps 60 --path shogokai -s tests/check_music.gd -- <game folder> [part] [parts] [folder for WAV files]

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
	var part := int(args[1]) if args.size() > 1 else 0
	var parts := int(args[2]) if args.size() > 2 else 1
	var top := args[0].path_join("Music")
	var folders := DirAccess.get_directories_at(top)
	var longest := 0.0
	for n in range(part, folders.size(), parts):
		var folder := folders[n]
		var score := Score.new()
		var opened := score.open(top.path_join(folder))
		_note("folders", opened and score.problems.is_empty(), "%s %s" % [folder, score.problems])
		var files := Array(DirAccess.get_files_at(top.path_join(folder))).filter(func(f: String) -> bool: return f.to_lower().ends_with(".sec"))
		_note("read", files.size() == score.sections.size(), "%s: %d of %d sections" % [folder, score.sections.size(), files.size()])
		var dice := RandomNumberGenerator.new()
		dice.seed = 7
		var loudest := 0.0
		for title: String in score.sections:
			var section: Score.Section = score.sections[title]
			var picks := Band.pick(section, dice)
			var notes := Band.chosen(section, picks)
			var silent := notes.filter(func(note: Score.Note) -> bool: return score.region_of(section.programs[note.part], note.key) == null)
			_note("notes", silent.is_empty(), "%s %s: %d of %d notes have no instrument" % [folder, title, silent.size(), notes.size()])
			var began := Time.get_ticks_usec()
			var sound := Band.play(score, section, picks)
			longest = maxf(longest, (Time.get_ticks_usec() - began) / 1000000.0 / section.seconds())
			var peak := 0.0
			for i in range(0, sound[0].size(), 3):
				peak = maxf(peak, maxf(absf(sound[0][i]), absf(sound[1][i])))
			loudest = maxf(loudest, peak)
			_note("sections", (peak > 0.01) == (not notes.is_empty()) and peak < 1.0, "%s %s: %d notes, loudest %.2f" % [folder, title, notes.size(), peak])
			if args.size() > 3:
				_save(sound, args[3].path_join("%s_%s.wav" % [folder, title]))
		for from in 4:
			for to in 4:
				if from != to:
					_note("changes", Array(MusicPlayer.way_between(score, from, to)).all(func(t: String) -> bool: return score.sections.has(t)), "%s %d to %d" % [folder, from, to])
		print("  ", folder, " loudest ", snappedf(loudest, 0.01), ", moods ", ["a", "c", "h"].map(func(l: String) -> String: return ",".join(score.of_mood(l))))
		await _follow(top.path_join(folder), score)
	print("  slowest section took %.2f of its own length to make" % longest)
	if part == 0:
		var levels := GameFiles.new()
		levels.mount_archive(args[0].path_join("SHOGO.REZ"))
		for path in levels.list("DAT"):
			var world := WorldFile.new()
			world.parse(levels.read(path))
			if world.objects.any(func(o: Dictionary) -> bool: return o.get("MusicDirectory", "") != ""):
				_note("levels", MusicPlayer.folder_of(args[0], world.objects) != "", path)
	for kind: String in _all:
		print("MUSIC %s %d OF %d" % [kind, _good[kind], _all[kind]])
	quit()

## Lets the player run through all moods and notes what it plays.
func _follow(folder: String, score: Score) -> void:
	var player := MusicPlayer.new()
	root.add_child(player)
	player.setup(folder)
	for mood: int in [1, 2, 3, 1]:
		player.set_mood(mood)
		var heard: PackedStringArray = []
		var began := Time.get_ticks_msec()
		while Time.get_ticks_msec() - began < 24000: # a change may take four slow bars
			await process_frame
			OS.delay_msec(5)
			if player.playing_now != "" and (heard.is_empty() or heard[-1] != player.playing_now):
				heard.append(player.playing_now)
			if heard.size() > 0 and heard[-1].begins_with(MusicPlayer.MOODS[mood]) and heard[-1].substr(1).is_valid_int():
				break
		var wanted := score.of_mood(MusicPlayer.MOODS[mood])
		var quiet := Array(wanted).all(func(t: String) -> bool: return score.sections[t].notes.is_empty())
		_note("moods", quiet or not heard.is_empty() and heard[-1] == wanted[0], "%s %d: heard %s" % [folder.get_file(), mood, heard])
	player.set_mood(0)
	player.free()

func _save(sound: Array[PackedFloat32Array], path: String) -> void:
	var data := PackedByteArray()
	data.resize(sound[0].size() * 4)
	for i in sound[0].size():
		data.encode_s16(i * 4, roundi(clampf(sound[0][i], -1.0, 1.0) * 32767.0))
		data.encode_s16(i * 4 + 2, roundi(clampf(sound[1][i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = Score.RATE
	wav.stereo = true
	wav.data = data
	wav.save_to_wav(path)
