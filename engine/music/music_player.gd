class_name MusicPlayer
extends AudioStreamPlayer
## Plays a level's music. Messages such as "music level 2" set the mood: 0 silence,
## 1 calm, 2 combat, 3 heavy fighting. The sections of a mood follow each other in
## order and start over. A new mood comes in at the next bar, through the section
## written for that change where it holds any notes.

const MOODS := "sach"
const AHEAD := 2.0 ## seconds left in the queue when the next section is prepared
const FADE := 0.25 ## seconds an interrupted section takes to die away

var mood := 0
var playing_now := "" ## the section being heard, for tests and the curious
var _score: Score
var _way: AudioStreamGeneratorPlayback
var _queue: PackedVector2Array = []
var _sent := 0
var _tail: PackedVector2Array = [] ## what still rings of the section before
var _plan: PackedStringArray = [] ## sections to play before the mood's own
var _turn := 0
var _bar := 0 ## samples
var _from := 0 ## where in the queue the section being heard starts
var _marks := [] ## [place in the queue, title]
var _task := -1
var _stale := false ## the mood changed while a section was in the making
var _made: PackedVector2Array
var _made_length := 0
var _made_title := ""
var _dice := RandomNumberGenerator.new()
## Scores that were read, by their folder: the next level with the same music,
## or the same level started again, plays from the first moment.
static var _read := {}
static var _guard := Mutex.new()

## Loads a folder of music in the background and starts it when a mood asks for it.
func setup(folder: String) -> void:
	_dice.randomize()
	var way := AudioStreamGenerator.new()
	way.mix_rate = Score.RATE
	way.buffer_length = 0.4
	stream = way
	_task = WorkerThreadPool.add_task(_load.bind(folder))

## The folder a level's music is in, whatever the case of its name, or "".
static func folder_of(game: String, objects: Array[Dictionary]) -> String:
	for o in objects:
		var named: String = o.get("MusicDirectory", "")
		if named == "":
			continue
		var wanted := Repairs.music(named.replace("\\", "/").get_file().to_lower())
		for top in DirAccess.get_directories_at(game):
			if top.to_lower() == "music":
				for one in DirAccess.get_directories_at(game.path_join(top)):
					if one.to_lower() == wanted:
						return game.path_join(top).path_join(one)
	return ""

func _load(folder: String) -> void:
	_guard.lock()
	var score: Score = _read.get(folder)
	_guard.unlock()
	if score == null:
		score = Score.new()
		if not score.open(folder):
			return
		_guard.lock()
		_read[folder] = score
		_guard.unlock()
	_score = score

func set_mood(level: int) -> void:
	level = clampi(level, 0, 3)
	if level == mood:
		return
	if _score:
		_plan = way_between(_score, mood, level)
	mood = level
	_turn = 0
	_stale = _score != null and _task >= 0
	_cut()

## The sections that lead from one mood to another.
static func way_between(score: Score, from: int, to: int) -> PackedStringArray:
	var title := "%st%s" % [MOODS[from], MOODS[to]]
	var one: Score.Section = score.sections.get(title)
	return PackedStringArray([title]) if one and not one.notes.is_empty() else PackedStringArray()

## The next section to play, or "" for silence.
func next() -> String:
	if not _plan.is_empty():
		var first := _plan[0]
		_plan.remove_at(0)
		return first
	if mood == 0 or _score == null:
		return ""
	var list := _score.of_mood(MOODS[mood])
	if list.is_empty() or Array(list).all(func(t: String) -> bool: return _score.sections[t].notes.is_empty()):
		return ""
	var title := list[_turn % list.size()]
	_turn += 1
	return title

## Ends what is playing at the next bar.
func _cut() -> void:
	if _queue.is_empty() or _bar <= 0:
		return
	var end := _from + ceili((_sent - _from + 1.0) / _bar) * _bar
	if end >= _queue.size():
		return
	var rest := _queue.slice(end, end + roundi(FADE * Score.RATE))
	for i in rest.size():
		rest[i] *= 1.0 - float(i) / rest.size()
	_tail = rest
	_queue.resize(end)
	_marks = _marks.filter(func(m: Array) -> bool: return m[0] < end)

## Runs in a thread: a section with the ringing of the one before mixed in.
func _prepare(title: String, tail: PackedVector2Array) -> void:
	var section: Score.Section = _score.sections[title]
	var sound := Band.play(_score, section, Band.pick(section, _dice))
	var both := PackedVector2Array()
	both.resize(sound[0].size())
	for i in both.size():
		both[i] = Vector2(sound[0][i], sound[1][i])
	for i in mini(tail.size(), both.size()):
		both[i] += tail[i]
	_made = both
	_made_length = roundi(section.seconds() * Score.RATE)
	_made_title = title

func _process(_delta: float) -> void:
	if _task >= 0:
		if WorkerThreadPool.is_task_completed(_task):
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
			if not _made.is_empty() and not _stale:
				_take()
			_made = PackedVector2Array()
			_stale = false
	elif _score and _queue.size() - _sent < AHEAD * Score.RATE:
		var title := next()
		if title != "":
			_task = WorkerThreadPool.add_task(_prepare.bind(title, _tail))
		elif not _tail.is_empty():
			_queue.append_array(_tail)
			_tail = PackedVector2Array()
	_feed()

## Puts a finished section into the queue, unless the mood changed meanwhile.
func _take() -> void:
	var section: Score.Section = _score.sections[_made_title]
	if _queue.is_empty() or _sent >= _queue.size():
		_queue = PackedVector2Array()
		_marks = []
		_sent = 0
	_marks.append([_queue.size(), _made_title, roundi(4 * 60.0 / section.tempo * Score.RATE)])
	_queue.append_array(_made.slice(0, _made_length))
	_tail = _made.slice(_made_length)
	_made = PackedVector2Array()

func _feed() -> void:
	if _sent >= _queue.size():
		playing_now = ""
		return
	if not playing:
		play()
		_way = get_stream_playback()
	var count := mini(_way.get_frames_available(), _queue.size() - _sent)
	if count <= 0:
		return
	_way.push_buffer(_queue.slice(_sent, _sent + count))
	_sent += count
	while not _marks.is_empty() and _marks[0][0] < _sent:
		_from = _marks[0][0]
		playing_now = _marks[0][1]
		_bar = _marks[0][2]
		_marks.remove_at(0)
	if _from > Score.RATE * 30: # forget what was heard
		_queue = _queue.slice(_from)
		_sent -= _from
		for mark: Array in _marks:
			mark[0] -= _from
		_from = 0

func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
