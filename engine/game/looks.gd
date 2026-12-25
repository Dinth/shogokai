class_name Looks
extends RefCounted
## How each weapon's shots look, matched to films of the original. The pictures
## are the user's own files; without them a shot falls back to a plain flash.
## A mod can replace the table.
##
## muzzle: [picture, share of the view it fills, seconds] at the gun's mouth.
## lamp: [colour, reach in metres, seconds] cast on the room by the shot.
## ball: [picture, size in metres, colour if not its own] of what flies; it carries `lamp_ball`.
## ring / cloud: [picture, size in metres] where it bursts.
## dome: [picture, size as a share of the blast, seconds, colour].
## dust: leaves pale dust instead of a fireball.
## waves: how many domes follow each other. after: [colour, reach, seconds] of the
## light that stays in the room. disc: [picture, size] of a flat ring over the ground.
## glare: colour and strength of the light in the eyes of anyone near.
## hand: how strongly the lamp colours the gun in hand, 1 if not given.

const FIRE := "SPECIALFX/EXPLOSIONS/"
const HITS := ["STONE", "METAL", "WOOD", "GLASS", "ENERGY", "BUILDING", "TERRAIN", "CLOTH", "PLASTIC"]

static var table := {
	0: { # Pulse Rifle
		"lamp": [Color(0.1, 0.8, 0.75), 7.0, 0.12], "ball": ["SPRITES/PULSERIFLE.SPR", 0.7], "lamp_ball": Color(0.1, 0.7, 0.7),
		"ring": ["SPRITES/PULSEIMPACT.SPR", 2.6], "sparks": [Color(0.2, 0.9, 0.75), Color(1.0, 0.65, 0.6)]},
	2: { # Spider
		"ball": ["", 0.0], "lamp_ball": Color(0.5, 0.2, 0.1), "cloud": ["SPRITES/WEAPONS/HANDGRENADEEXP.SPR", 4.5],
		"dome": [FIRE + "SPIDER.DTX", 0.7, 0.6, Color(1.0, 0.75, 0.4)], "glare": Color(1.0, 0.92, 0.75, 0.35),
		"after": [Color(0.85, 0.9, 0.05), 11.0, 0.7]},
	3: { # Bullgut
		"muzzle": ["SPRITES/BULLGUTFLARE.SPR", 0.85, 0.16], "lamp": [Color(1.0, 0.95, 0.7), 8.0, 0.16],
		"ball": ["SPRITES/BULLGUTFLARE.SPR", 1.3], "lamp_ball": Color(1.0, 0.85, 0.6), "cloud": ["SPRITES/BULLGUTEXPLOSION.SPR", 3.2],
		"dome": [FIRE + "BULLGUT.DTX", 0.75, 0.6, Color(1.0, 0.85, 0.6)], "glare": Color(0.95, 0.97, 1.0, 0.26)},
	4: {"lamp": [Color(1.0, 0.45, 0.4), 3.0, 0.1], "hand": 0.25}, # Sniper Rifle
	5: { # Juggernaut
		"lamp": [Color(1.0, 0.45, 0.25), 5.0, 0.12], "lamp_ball": Color(1.0, 0.6, 0.3),
		"dome": [FIRE + "JUGGERNAUT.DTX", 0.5, 0.25, Color(0.6, 0.6, 0.5)], "sparks": [Color(0.75, 0.75, 0.7), Color(1.0, 0.95, 0.6)], "dust": true, "glare": Color(1.0, 0.98, 0.72, 0.4)},
	6: {"lamp": [Color(1.0, 0.6, 0.35), 4.0, 0.1], "burst": ["SPRITES/WEAPONS/SHRDDREXP.SPR", 2.6]}, # Shredder
	8: { # Red Riot
		"lamp": [Color(1.0, 0.45, 0.1), 10.0, 0.4], "ball": ["SPRITES/REDRIOTSHOCKWAVE.SPR", 1.6], "lamp_ball": Color(1.0, 0.5, 0.1),
		"cloud": ["SPRITES/BULLGUTEXPLOSION.SPR", 8.0], "dome": [FIRE + "REDRIOT.DTX", 0.5, 1.3, Color(0.75, 0.6, 0.05)], "waves": 3,
		"glare": Color(1.0, 0.55, 0.1, 0.4), "after": [Color(1.0, 0.42, 0.0), 26.0, 2.3], "disc": ["SPRITES/REDRIOTSHOCKWAVE.SPR", 40.0]},
	13: {"lamp": [Color(1.0, 0.45, 0.45), 3.0, 0.1], "hand": 0.4}, # Colt
	14: {"muzzle": ["SPRITES/SHOTGUNMUZZLEFLASH.SPR", 0.62, 0.09], "lamp": [Color(1.0, 0.55, 0.4), 4.0, 0.12]},
	15: {"muzzle": ["SPRITES/ASSAULTRIFLEMUZZLEFLASH.SPR", 0.5, 0.08], "lamp": [Color(1.0, 0.5, 0.45), 4.0, 0.12], "hand": 2.0},
	16: { # Energy Grenade
		"lamp": [Color(0.4, 0.45, 1.0), 5.0, 0.15], "ball": ["SPRITES/BLUEFLARE.SPR", 1.1], "lamp_ball": Color(0.3, 0.45, 1.0),
		"dome": [FIRE + "ENERGYGRENADE.DTX", 0.85, 0.75, Color(0.8, 0.9, 1.0)], "glare": Color(0.5, 0.45, 1.0, 0.4),
		"sparks": [Color(0.4, 0.75, 1.0), Color(0.6, 0.9, 1.0)]},
	17: { # Kato Grenade
		"lamp": [Color(0.9, 0.95, 0.05), 7.0, 0.2], "ball": ["SPRITES/GLOW.SPR", 1.8, Color(1.0, 1.0, 0.45)], "lamp_ball": Color(0.9, 0.95, 0.05),
		"dome": [FIRE + "KATOGRENADE.DTX", 0.8, 0.7, Color(1.0, 0.75, 0.4)], "glare": Color(1.0, 0.95, 0.85, 0.3),
		"sparks": [Color(1.0, 0.35, 0.1), Color(1.0, 0.6, 0.2)]},
	18: {"muzzle": ["SPRITES/WEAPONS/MAC10FLASH.SPR", 0.34, 0.07], "lamp": [Color(1.0, 0.55, 0.45), 4.0, 0.1], "hand": 1.2}, # Machine Gun
	19: { # TOW
		"muzzle": ["SPRITES/BULLGUTFLARE.SPR", 0.6, 0.14], "lamp": [Color(1.0, 0.97, 0.85), 7.0, 0.14],
		"ball": ["SPRITES/BULLGUTFLARE.SPR", 1.0], "lamp_ball": Color(1.0, 0.85, 0.6), "cloud": ["SPRITES/WEAPONS/WHATEVER.SPR", 3.6],
		"dome": [FIRE + "TOW.DTX", 0.65, 0.55, Color(1.0, 0.8, 0.5)], "glare": Color(1.0, 0.98, 0.75, 0.35)},
}

static func of(id: int) -> Dictionary:
	return table.get(id, {})
