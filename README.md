# ShogoKai

An unofficial engine for Shogo: Mobile Armor Division. **The original game is
required**: ShogoKai reads the files of a copy you own and never changes them. None of
those files are included here.

## Clean room

The code was generated with an AI (Claude) in a clean-room environment: from scratch,
without opening the original source code and without disassembling or decompiling the
original programs. File formats were worked out from the data files, public
documentation and experiments, and behaviour from the manual and from watching the game
run. This describes how the work was done; it is not a legal guarantee. The rules are
in [CLEANROOM.md](CLEANROOM.md).

## Not affiliated

ShogoKai is a free fan project. It is not affiliated with, endorsed by or supported by
Warner Bros., Interplay, Monolith Productions, GOG or any other holder of rights or
trademarks in the game. All names and trademarks belong to their owners and are used
only to say which game this engine works with.

## Tested with

The GOG version of the game (its readme says version 2.2, English). Other versions,
such as the original CD, have not been tested.

## The single-file program

`ShogoKai.exe` (Windows) and `ShogoKai.x86_64` (Linux) hold everything ShogoKai needs in
one file. Copy the one for your system into the folder where Shogo is installed, next to
`SHOGO.REZ`, and start it. A graphics card with Vulkan is needed. On NixOS, start it with
`steam-run ./ShogoKai.x86_64`. The Windows program has been built but not tried yet.

To build both into `build/`, with Godot 4.7.2 and its export templates:

    tools/build.sh <godot program> <folder with the export templates>

## Running it from the source

    godot --path shogokai -- --game=<game folder>

opens the main menu. Add `--level=06_ENTRANCE` to go straight into a level. The game
folder is the one around `shogokai` when `--game` is left out.

Controls: click to capture the mouse, WASD or arrows to move, Shift to walk slowly,
Ctrl or C to crouch, Space to jump, F to fly, Esc for the pause
menu.
Left mouse fires, right mouse zooms (assault and sniper rifle), 1 to 0 or the
wheel pick a weapon. After dying, fire starts the level again.
Hold Tab to read the objectives, press 1 to 3 to answer a question, and Space to
skip a scene. All but the weapon keys, F and Esc can
be changed in the settings. There is no "use" key: switches work by walking into them, as in the
original. Add `--mod=<folder>` to layer
replacement files over the original data.

A game started from the menu is saved at the start of each level, with the health,
weapons and story choices the player came with. Continue goes back to the newest
level, Levels reached to any of them. There is no saving in the middle of a level yet.
Settings and progress are kept in Godot's own folder for the user, never in the game
folder. The look of the menus is ShogoKai's own.

Levels use the sky stored in the user's own data. Add `--sky=generated` for the
engine's generated clouds instead.

Thick level haze is off by default. Add `--fog=level` to use the haze settings
stored in the level.

`--arms=all` hands over every weapon with full ammunition. `--empty` leaves out
people, props and pickups.

`--start=<name>` begins at another start point of the level. Health and weapons go
along when a level's exit is reached.

How doors, triggers and guards react was worked out by changing single values in
scratch copies of the level data and watching the original. Own choices: how long a
message stays on screen, how people get past each other on the way, and the
question asked at a choice.

Walk at a ladder or hold jump to climb, look down and walk to go down, turn round
and walk to let go. In the original climbing speed depends on the frame rate; here
it is always 300 units per second. Swimming speeds, 15 seconds of breath, wind
shafts and weightless places follow measurements. Own choices: swimmers stay afloat
with their eyes above the water, leaping off a ladder, and mechs carrying their own
air.

Sparks, smoke, bubbles, lamp flares, flags and lamps that switch, pulse or
flicker follow measurements of the original too. Fading out softly, smoke that
spreads and flags that swing are ShogoKai's own. Where a level's ground is only painted on the sky, buildings sink
into mist instead of ending in mid-air.

Music plays from the user's `Music` folder: short sections made of notes and a bank
of recorded instruments. Levels switch between silence, calm, combat and heavy
fighting. The format was learned from the files alone and every note finds its
instrument, but the original could not be heard for comparison: the loudness, the
fading of notes, the order of the sections and changing mood at the next bar are
ShogoKai's own. A few volume curves inside the styles are left out. `--music=0` turns
it off, `--music=100` is the loudest; without it the volume in the settings counts.

A few mistakes in the original's own levels are put right while loading. They are
listed, with the reason for each, in `engine/world/repairs.gd`. A few faults of its
fights are put right too: enemies no longer blow themselves up with their own rockets,
are not held still for good by steady fire, shoot back when hit from far away and do
not turn on a friend for a stray shot. "Original game bugfixes" in the settings turns
all of this off for those who want the game as it was.

The opening scenes were compared with films of the original: how long each lasts, its
camera's way, who the player is and when people move. A mech takes 1.6 seconds
from its first order to its first step and then runs 288 units a second; people on foot take
0.85 seconds, run 187 and walk 175; small tanks drive 130, all as measured there. The
original's tanks stand still while they fire, so ShogoKai's vehicles never sidestep,
and they only drive the way they point. How fast a mech walks is a guess. As in the original, a small
cyan mark shows who is talking: "!" over people, a bolt over mechs. Props without a model are hidden guns
and explosives: they fire or go off when a level tells them to.

Weapon positions, firing rates, ammunition limits, starting health and the
trooper's strength follow measurements of the original. Muzzle flashes, shots in
flight, explosions, the colour a shot throws on the room and on the gun, and bullet
holes were matched to films of the original; the table is `engine/game/looks.gd`. Damage figures, the
strength of other enemies and how enemies behave are ShogoKai's own; the weapon
table is in `engine/game/arms.gd`, the strengths are in `engine/game/fighter.gd`.

`--body=<name>` picks another body than the level asks for: `foot`, `foot7` (a faster on-foot character), `mech`, `mech1` (slower) or `mech4`.

## Tests

Each file in `tests/` starts with its command line. They need the user's game
files and no screen. `check_events.gd` fires every trigger of every level;
`check_story.gd` tries locks, choices, exits, scripts, scenes and footsteps;
`check_effects.gd` tries every particle system, switched lamp, flare, flag, unseen
wall and pit; `check_media.gd` climbs every ladder, swims in every pool and hangs in
every wind shaft; `check_looks.gd` tries the look of every weapon;
`check_music.gd` plays every section of music and every change of mood;
`check_views.gd` checks moving surfaces, glass, lost pictures, lamps that light only
models, windows onto the sky, and things that ride along; `check_menu.gd` walks through
every page of the menus, a pause, and saved progress.

## Licence

Copyright (C) 2026 Dinth

ShogoKai is free software: you can redistribute it and/or modify it under the terms of
the GNU Affero General Public License as published by the Free Software Foundation,
either version 3 of the License, or (at your option) any later version. It comes without
any warranty. The full text is in [LICENSE](LICENSE).

This covers ShogoKai's own code only. It gives no rights to Shogo: Mobile Armor Division,
its name, files, story or art. The single-file programs also contain Godot Engine, which
has its own licences; they are listed on the About page in the menu.
