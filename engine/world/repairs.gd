class_name Repairs
extends RefCounted
## Mistakes in the original's level data that ShogoKai puts right, by level title
## and object name. Only what was shown to go wrong in the original belongs here.
## The player can turn all of it off in the settings, together with the faults of
## the original's fights that are put right elsewhere: whoever asks on() is one.

const FIXES := {
	# Both lifts are told to go up, into the ceiling, where they pin the player.
	# The floor they serve is just as far below. When the player comes back to
	# this station later on, the makers had turned one of them round.
	"22_TRAM": {"Lift0": {"MoveDir": Vector3.DOWN}, "Lift1": {"MoveDir": Vector3.DOWN}},
	# The tunnel's wall and roof come down when the story says so, in a scene. A few
	# shots bring them down before that, as players of the original found, and the
	# scene then shows what is long gone.
	"07_AVERNUS1": {"wall1": {"CanDamage": false}, "cavein": {"CanDamage": false}},
	# Each terminal should bring down one reactor wall. The boxes in between work
	# once but wait for a second message, so in the original no wall ever moves.
	# The pit under the bridges is the only one of its kind that does no harm: the
	# player lands on the sky far below, alive, unhurt and unable to move.
	"25_CMC_SEC2": {"fall": {"Damage": 10000000.0}},
	"36_KATO_CENTER": {"w4trigger": {"ActivationCount": 1.0}, "w5trigger": {"ActivationCount": 1.0}, "w6trigger": {"ActivationCount": 1.0}},
}

## Pictures the original asks for under a name that does not exist, so that 31 of
## its lamps have no flare and two neon signs are missing. All of them were there
## all along, under another name.
const PICTURES := {
	"SPRITES/GLOW.DTX": "SPRITES/GLOW.SPR",
	"SPRITES/SIGNS/GREENRESTARAUNTMEDIUM.SPR": "SPRITES/SIGNS/GREENRESTAURANTMEDIUM.SPR",
	"SPRITES/SIGNS/BLUERESTARAUNTMEDIUM.SPR": "SPRITES/SIGNS/BLUERESTAURANTMEDIUM.SPR",
	"SPRITETEXTURES/FLARE3BLUE.DTX": "SPRITETEXTURES/FLARE3SMLLBLUE.DTX",
}

## True unless the player wants the game with the original's faults.
static func on() -> bool:
	return Settings.values.get("bugfixes", true)

## Two levels ask for music from a folder that does not exist, and are silent in
## the original. The bank of instruments they name belongs to this one.
static func music(folder: String) -> String:
	return "inform" if folder == "informant" and on() else folder

static func picture(path: String) -> String:
	if not on():
		return path
	var name := path.replace("\\", "/").to_upper()
	if name.begins_with("SPRITETEXTURES/SIGNS/") and name.contains("REST"): # spelled four ways
		return name.replace("BLUERESTARAUNT/", "BLUERESTAURAUNT/").replace("RESTARAUNT/", "RESTAURANT/").replace("RESTRAUNT", "RESTAURANT")
	return PICTURES.get(name, path)

## Returns how many values were put right.
static func apply(level: String, objects: Array[Dictionary]) -> int:
	var fixes: Dictionary = FIXES.get(level.get_file().get_basename().to_upper(), {}) if on() else {}
	var done := 0
	if not fixes.is_empty():
		for o in objects:
			var changes: Dictionary = fixes.get(o.get("Name", ""), {})
			for property: String in changes:
				if o.has(property):
					o[property] = changes[property]
					done += 1
	return done
