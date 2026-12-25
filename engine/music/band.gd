class_name Band
extends RefCounted
## Plays a section of a score into memory. Slow enough that it belongs in a thread.

const LOUDEST := 0.25 ## of full scale for one note at full force; the densest section then just fits
const TAIL := 4.0 ## seconds that notes may ring on after the end

## Which variation each part plays this time. A new pick each time keeps a
## repeated section from sounding the same.
static func pick(section: Score.Section, dice: RandomNumberGenerator) -> PackedInt32Array:
	var picks := PackedInt32Array()
	picks.resize(16)
	for part in 16:
		picks[part] = dice.randi_range(0, 15)
	return picks

## The notes that sound with a pick, in time order.
static func chosen(section: Score.Section, picks: PackedInt32Array) -> Array[Score.Note]:
	return section.notes.filter(func(n: Score.Note) -> bool: return n.variations >> picks[n.part % 16] & 1 == 1)

## Left and right samples of a section with the ringing of its last notes.
static func play(score: Score, section: Score.Section, picks: PackedInt32Array) -> Array[PackedFloat32Array]:
	var frames := roundi(section.seconds() * Score.RATE)
	var room := frames + roundi(TAIL * Score.RATE)
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	left.resize(room)
	right.resize(room)
	var per_tick := Score.RATE * 60.0 / (section.tempo * Score.BEAT)
	for note in chosen(section, picks):
		var region := score.region_of(section.programs[note.part % 16], note.key)
		if region:
			_voice(left, right, score.waves[region.wave], region, note, section, per_tick)
	return [left, right]

static func _voice(left: PackedFloat32Array, right: PackedFloat32Array, wave: PackedFloat32Array, region: Score.Zone, note: Score.Note, section: Score.Section, per_tick: float) -> void:
	var start := maxi(roundi(note.start * per_tick), 0)
	var held := maxi(roundi(note.length * per_tick), 1)
	var pitch := pow(2.0, (note.key - region.home + region.tune) / 12.0)
	var loud := LOUDEST * region.gain * pow(section.volumes[note.part % 16] / 127.0, 2.0) * pow(note.force / 127.0, 2.0)
	var side := clampf(section.sides[note.part % 16] / 127.0, 0.0, 1.0) * PI * 0.5
	var to_left := loud * cos(side) * sqrt(2.0)
	var to_right := loud * sin(side) * sqrt(2.0)
	var rise := 1.0 / maxf(region.attack * Score.RATE, 16.0)
	# A release takes the sound down by 96 dB in the time it names.
	var fall := pow(10.0, -96.0 / 20.0 / maxf(region.release * Score.RATE, 120.0))
	var level := 0.0
	var at := 0.0
	var loops := region.loop_from >= 0 and region.loop_length > 0
	var loop_end := float(region.loop_from + region.loop_length)
	var last := wave.size() - 1
	var plain := is_equal_approx(pitch, 1.0)
	for i in range(start, left.size()):
		if i - start < held:
			level = minf(level + rise, 1.0)
		else:
			level *= fall
			if level < 0.0005:
				return
		if loops and at >= loop_end:
			at -= region.loop_length
		var here := int(at)
		if here >= last:
			if not loops:
				return
			here = last - 1
		var sample := wave[here]
		if not plain:
			sample += (wave[here + 1] - sample) * (at - here)
		sample *= level
		left[i] += sample * to_left
		right[i] += sample * to_right
		at += pitch
