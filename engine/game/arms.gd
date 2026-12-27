class_name Arms
extends RefCounted
## The weapons. Numbers and names of the kinds come from the level files, reload
## and firing rhythm from the original's animations. Damage values are ShogoKai's
## own, tuned by watching fights in the original; a mod can replace the table.

const NONE := 50
## kind: "ray" hits at once, "shot" flies, "blade" reaches a short way.
## most: rounds that can be carried, read off the original's own display.
## at: where the weapon sits in view (right, up, ahead, in level units), fitted to
## pictures of the original.
## hand: length held by a character, in level units.
## ammo: rounds that come with the weapon. The Pulse Rifle's 100 is what the level files give with one
## (04_SHUTTLEBAY); 32_MUSEUM and 35_FORTRESS give 200.
## blast: how far a burst reaches, in level units. The Juggernaut's shell hits hard and bursts small.
static var table := {
	0: {"name": "Pulse Rifle", "file": "PulseRifle", "mech": true, "kind": "shot", "damage": 60.0, "speed": 3200.0, "ammo": 100, "most": 300, "color": Color(0.3, 0.8, 1.0), "blast": 90.0, "ring": true, "at": Vector3(0.6, -1.4, 2.9)},
	1: {"name": "Laser Cannon", "file": "LaserCannon", "mech": true, "kind": "ray", "damage": 150.0, "ammo": 30, "most": 200, "color": Color(1.0, 0.06, 0.03), "beam": Color(0.48, 0.13, 0.04), "at": Vector3(0.5, -1.8, -0.9)},
	2: {"name": "Spider", "file": "Spider", "mech": true, "kind": "shot", "damage": 450.0, "blast": 350.0, "speed": 1400.0, "drop": 900.0, "fuse": 3.0, "sticks": true, "ammo": 10, "most": 50, "color": Color(1.0, 0.6, 0.2), "shell": "SpiderProjectile", "shell_skin": "SpiderProjectile_a", "at": Vector3(0.5, -1.7, 6.3)},
	3: {"name": "Bullgut", "file": "Bullgut", "mech": true, "kind": "shot", "damage": 130.0, "blast": 220.0, "speed": 1700.0, "ammo": 20, "most": 100, "color": Color(1.0, 0.5, 0.2), "shell": "Bullgut_Projectile", "shell_skin": "Bullgut_Projectile_a", "seek": true, "at": Vector3(0.9, -2.4, 0.7)},
	4: {"name": "Sniper Rifle", "file": "SniperRifle", "mech": true, "kind": "ray", "damage": 90.0, "ammo": 40, "most": 400, "color": Color(1.0, 0.9, 0.6), "zoom": 4.0, "at": Vector3(1.0, -3.0, 7.9)},
	5: {"name": "Juggernaut", "file": "Juggernaut", "mech": true, "kind": "shot", "damage": 550.0, "blast": 100.0, "speed": 2400.0, "ammo": 10, "most": 50, "color": Color(1.0, 0.55, 0.25), "shell": "Shell", "shell_skin": "Shell", "at": Vector3(0.9, -2.5, 6.9)},
	6: {"name": "Shredder", "file": "Shredder", "mech": true, "kind": "ray", "damage": 40.0, "pellets": 6, "spread": 0.03, "ammo": 50, "most": 200, "color": Color(1.0, 0.85, 0.5), "at": Vector3(1.1, -1.5, 8.2)},
	8: {"name": "Red Riot", "file": "RedRiot", "mech": true, "kind": "shot", "damage": 2500.0, "blast": 1200.0, "speed": 900.0, "ammo": 1, "most": 10, "color": Color(1.0, 0.15, 0.1), "at": Vector3(2.4, -3.9, 7.8)},
	9: {"name": "Energy Baton", "file": "Energy_Baton", "held": "EnergyBaton", "mech": true, "kind": "blade", "damage": 300.0, "reach": 110.0, "ammo": -1, "at": Vector3(3.3, -1.5, 1.1)},
	10: {"name": "Energy Blade", "file": "Energy_Blade", "held": "EnergyBlade", "mech": true, "kind": "blade", "damage": 350.0, "reach": 110.0, "ammo": -1, "at": Vector3(0.6, -1.3, 3.1)},
	11: {"name": "Katana", "file": "Katana", "mech": true, "kind": "blade", "damage": 300.0, "reach": 100.0, "ammo": -1, "at": Vector3(0.6, -1.3, 0.7)},
	12: {"name": "Monoknife", "file": "Monoknife", "mech": true, "kind": "blade", "damage": 250.0, "reach": 100.0, "ammo": -1, "at": Vector3(2.7, -2.8, 3.6)},
	13: {"name": "Colt .45", "file": "Colt45", "mech": false, "kind": "ray", "damage": 18.0, "spread": 0.008, "ammo": 50, "most": 200, "color": Color(1.0, 0.85, 0.5), "hand": 13.0, "twin": true, "at": Vector3(-0.1, -2.5, 6.8)},
	14: {"name": "Shotgun", "file": "Shotgun", "mech": false, "kind": "ray", "damage": 9.0, "pellets": 10, "spread": 0.05, "ammo": 20, "most": 100, "color": Color(1.0, 0.8, 0.45), "at": Vector3(1.6, -2.5, 7.1)},
	15: {"name": "Assault Rifle", "file": "AssaultRifle", "mech": false, "kind": "ray", "damage": 16.0, "spread": 0.012, "ammo": 60, "most": 400, "color": Color(1.0, 0.85, 0.5), "zoom": 2.5, "at": Vector3(1.3, -2.3, 7.4)},
	16: {"name": "Energy Grenade", "file": "EnergyGrenade", "mech": false, "kind": "shot", "damage": 75.0, "blast": 220.0, "speed": 1300.0, "drop": 900.0, "ammo": 10, "most": 50, "color": Color(0.35, 0.6, 1.0), "at": Vector3(1.2, -3.0, 9.7)},
	17: {"name": "Kato Grenade", "file": "KatoGrenade", "mech": false, "kind": "shot", "damage": 110.0, "blast": 280.0, "speed": 1200.0, "drop": 900.0, "fuse": 1.2, "ammo": 10, "most": 50, "color": Color(0.3, 1.0, 0.45), "at": Vector3(1.2, -3.0, 9.8)},
	18: {"name": "Machine Gun", "file": "MachineGun", "mech": false, "kind": "ray", "damage": 9.0, "spread": 0.03, "ammo": 60, "most": 400, "color": Color(1.0, 0.85, 0.5), "hand": 24.0, "at": Vector3(0.4, -2.3, 6.4)},
	19: {"name": "TOW", "file": "TOW", "mech": false, "kind": "shot", "damage": 130.0, "blast": 300.0, "speed": 1400.0, "ammo": 5, "most": 25, "color": Color(1.0, 0.55, 0.2), "shell": "Shell", "shell_skin": "Shell", "hand": 50.0, "at": Vector3(1.3, -4.6, 8.4)},
	20: {"name": "Tanto", "file": "Tanto", "mech": false, "kind": "blade", "damage": 45.0, "reach": 90.0, "ammo": -1, "at": Vector3(1.0, -2.5, 3.9)},
	21: {"name": "Squeaky Toy", "file": "SqueakyToy", "mech": false, "kind": "ray", "damage": 1.0, "reach": 150.0, "ammo": 1000, "most": 1000, "color": Color.WHITE, "quiet": true, "at": Vector3(-1.7, -3.8, 2.8)},
}

## How hard a weapon kicks, 0 to 1: by what one pull of it does, against what
## a body of its size can take. A table may give its own under "kick".
static func kick(id: int) -> float:
	var arm := of(id)
	if arm.is_empty() or arm.kind == "blade" or arm.get("quiet", false):
		return 0.0
	if arm.has("kick"):
		return arm.kick
	if arm.has("beam"):
		return 0.1
	var does: float = arm.damage * arm.get("pellets", 1)
	var hard := sqrt(does / (600.0 if arm.mech else 120.0))
	return clampf(hard, 0.12, 0.55 if arm.has("drop") else 1.0) # what is lobbed is thrown, not fired

static func has(id: int) -> bool:
	return table.has(id)

static func of(id: int) -> Dictionary:
	return table.get(id, {})

static func view_model(id: int) -> String:
	return "MODELS/PV_WEAPONS/%s_PV.ABC" % of(id).file

static func view_skin(id: int) -> String:
	return "SKINS/WEAPONS/%s_PV_A.DTX" % of(id).file

static func hand_model(id: int) -> String:
	return "MODELS/POWERUPS/%s.ABC" % of(id).get("held", of(id).file)

static func hand_skins(id: int) -> PackedStringArray:
	var base: String = "SKINS/POWERUPS/" + of(id).get("held", of(id).file)
	return PackedStringArray([base + "_A.DTX", base + ".DTX"])

static func sound(id: int, name: String) -> String:
	return "SOUNDS/WEAPONS/%s/%s.WAV" % [of(id).get("held", of(id).file), name]

## The weapon a pickup class holds, found by its name.
static func named(pickup: String) -> int:
	var wanted := pickup.trim_suffix("Powerup").to_lower()
	if wanted == "pistols":
		return 13
	for id: int in table:
		if table[id].file.to_lower().replace("_", "") == wanted:
			return id
	return -1
