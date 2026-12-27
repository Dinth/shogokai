class_name SoundBox
extends Node3D
## Plays sounds from the user's files, each decoded once: once for all the
## levels that are played from the same files, see `_kept`.

const NEAR := 300.0 * LevelBuilder.UNIT

var played := 0
var missing: PackedStringArray
var _files: GameFiles
var _cache := {}
var _loops := {}
## Decoded sounds outlast a level: a rifle sounds the same in the next one.
## [the files they are from, sounds, repeating sounds]; begun anew with other files.
static var _kept := []

func _init(files: GameFiles) -> void:
	_files = files
	if _kept.is_empty() or _kept[0] != files:
		_kept = [files, {}, {}]
	_cache = _kept[1]
	_loops = _kept[2]

func has(path: String) -> bool:
	return _files.has(path)

func stream(path: String) -> AudioStream:
	var key := path.replace("\\", "/").to_upper()
	if not _cache.has(key):
		var data := _files.read(key)
		if data.size() > 44: # some files end one byte early or give a wrong length
			if data.size() % 2 == 1:
				data.append(0)
			data.encode_u32(4, data.size() - 8)
		_cache[key] = AudioStreamWAV.load_from_buffer(data) if data.size() > 44 else null
	if _cache[key] == null and not missing.has(key):
		missing.append(key)
	return _cache[key]

## The same sound, repeating without an end.
func loop(path: String) -> AudioStream:
	var key := path.replace("\\", "/").to_upper()
	if not _loops.has(key):
		var once := stream(path) as AudioStreamWAV
		var again: AudioStreamWAV = once.duplicate() if once else null
		if again:
			again.loop_mode = AudioStreamWAV.LOOP_FORWARD
			again.loop_begin = 0
			again.loop_end = int(once.get_length() * once.mix_rate)
		_loops[key] = again
	return _loops[key]

## Plays at a spot in the level, or straight to the player without one.
## "pitch" is how much higher (over 1) or lower it sounds.
func play(path: String, at := Vector3.INF, volume := 0.0, far := 60.0, pitch := 1.0) -> void:
	if path == "" or not is_inside_tree():
		return
	var sound := stream(path)
	if sound == null:
		return
	played += 1
	if at == Vector3.INF:
		var direct := AudioStreamPlayer.new()
		direct.stream = sound
		direct.volume_db = volume
		direct.pitch_scale = pitch
		direct.bus = "Effects"
		direct.finished.connect(direct.queue_free)
		add_child(direct)
		direct.play()
		return
	var placed := AudioStreamPlayer3D.new()
	placed.stream = sound
	placed.volume_db = volume
	placed.pitch_scale = pitch
	placed.bus = "Effects"
	placed.unit_size = NEAR
	placed.max_distance = far
	placed.finished.connect(placed.queue_free)
	add_child(placed)
	placed.global_position = at
	placed.play()

## One of several numbered variants, such as IMPACT1 to IMPACT5.
func play_any(start: String, count: int, at := Vector3.INF, volume := 0.0) -> void:
	play("%s%d.WAV" % [start, randi_range(1, count)], at, volume)
