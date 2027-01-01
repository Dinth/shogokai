# ShogoKai

An unofficial engine for Shogo: Mobile Armor Division. **The original game is
required**: ShogoKai reads the files of a copy you own and never changes them. None of
those files are included here.

## Testers wanted, above all on Windows

Testing is very much appreciated, **particularly of the Windows program**. I have no
way of testing it myself: it is built with every version, but I have never seen it run.
Even "it starts and the first level plays" is useful to know.

Download it from the [releases](https://github.com/Dinth/shogokai/releases), and tell me
how it went by [opening an issue](https://github.com/Dinth/shogokai/issues/new), whether
it worked or not. Please say:

- which version of ShogoKai and of Windows (or Linux) it was, and which graphics card
- which edition of Shogo you have, GOG or CD
- what you did, in which level, and what went wrong; a screenshot helps
- if it crashed or did not start, attach the log: `%APPDATA%\ShogoKai\logs\godot.log` on
  Windows, `~/.local/share/ShogoKai/logs/godot.log` on Linux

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
`steam-run ./ShogoKai.x86_64`. The Windows program has been
built but not tried yet; see "Testers wanted" above.

To build both into `build/`, with Godot 4.7.2 and its export templates:

    tools/build.sh <godot program> <folder with the export templates>

## Running it from the source

    godot --path shogokai -- --game=<game folder>

opens the main menu. Add `--level=06_ENTRANCE` to go straight into a level. The game
folder is the one around `shogokai` when `--game` is left out.

Controls: click to capture the mouse, WASD or arrows to move, Shift to walk slowly,
Ctrl or C to crouch, Space to jump, Esc for the pause
menu.
Left mouse fires, right mouse zooms (assault and sniper rifle), 1 to 0 or the
wheel pick a weapon; minus and equals pick a mech's eleventh and twelfth, and Q the
weapon held before. After dying, fire starts the level again.
Hold Tab to read the objectives, press 1 to 3 to answer a question, and Space to
skip a scene. All but the number keys and Esc can
be changed in the settings. There is no "use" key: switches work by walking into them, as in the
original. Add `--mod=<folder>` to layer
replacement files over the original data.

A game started from the menu is saved at the start of each level, with the health,
weapons and story choices the player came with. Continue goes back to the newest
level, Levels reached to any of them. There is no saving in the middle of a level yet.
Settings and progress are kept in Godot's own folder for the user, never in the game
folder. Settings are saved when a page of the menu is left and when the window is
closed. A progress file that cannot be read is never written over: it is first put
aside under its own name with `.unreadable` added. The look of the menus is ShogoKai's
own.

Levels use the sky stored in the user's own data. Add `--sky=generated` for the
engine's generated clouds instead.

Thick level haze is off by default. Add `--fog=level` to use the haze settings
stored in the level.

`--arms=all` hands over every weapon with full ammunition. `--empty` leaves out
people, props and pickups.

`--start=<name>` begins at another start point of the level. Health and weapons go
along when a level's exit is reached.

`--fly` lets the F key let go of the ground and take it again, for looking round a
level. Without it F does nothing.

How doors, triggers and guards react was worked out by changing single values in
scratch copies of the level data and watching the original. Own choices: how long a
message stays on screen, how people get past each other on the way, and the
question asked at a choice.

A level tells people where to go with a script: "Script", a number or the word
"Interruptable", then the orders. What the number means the levels do not say; it is
not a time, since scripts that wait five seconds on their way carry a 3. ShogoKai
follows such a script to its end. Its own choice is what breaks into one: nothing does
while a scene is watched, and otherwise only an enemy's shot at somebody with a weapon.
Whoever is hit turns on that enemy, those who follow a script close by do too, and when
no enemy is left in sight they go on from where they stopped. The squad that runs
ahead in the first level fights its way down the valley like this.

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
it off, `--music=100` is the loudest, for that run only; without it the volume in the
settings counts, and that is what stays saved.

A few mistakes in the original's own levels are put right while loading. They are
listed, with the reason for each, in `engine/world/repairs.gd`. A few faults of its
fights are put right too: enemies no longer blow themselves up with their own rockets,
are not held still for good by steady fire, shoot back when hit from far away and then
come nearer between their bursts, and do not turn on a friend for a stray shot. "Original game bugfixes" in the settings turns
all of this off for those who want the game as it was.

Fourteen things the original never showed have a page of their own in the settings,
"Graphical improvements", each with a switch. "Sharper surfaces" enlarges the game's
small pictures with firmer edges, lays a finer grain over them close to, and sharpens
the whole view a little. "Explosion aftermath" leaves a scorch mark, rubble and
hanging smoke where something blew up, draws smoke behind rockets and shakes the view
of anyone near. "Water splashes" throws up spray and rings where someone steps into
water or a shot strikes it. "Truer model shading" works the shading of the models out
from their shapes: the files shade about three in ten of them wrongly, a crate's sides
as if they lay flat. "Light and shadow on characters" lays a soft shadow under people,
things and pickups, which otherwise seem to float (under a sun only in the shade, where
the sun casts none), reaching away from the lamps near them, and lets the light on
somebody who walks change smoothly, not in the steps the level stores it in. "Models
shaped by light" gives people, mechs, weapons and things a light of their own that
shows their shape. The original shades every body alike, as if from above, in every
level and whatever lamps stand near, and without the switch so does ShogoKai. With
it the light stands where the lamps of the level near them are, the strong ones and
those in sight first, and has their colour: a blue lamp counts as much as a white
one and lights blue. Where there is none it comes from above and one side, and under
a sun it is the sun. The side turned to it is about as bright as the original's
shading leaves a body's brightest side; the far side keeps a part of the light of
the place, a little less of it from below than from above, and is not as dark as in
the original; what faces the eye is a touch brighter than what turns away, polished
metal glints, and a thin bright edge parts a body from what lies behind it. The
light of the place is held to the colour of the room as well. The original adds up
the lamps in reach and does not mind walls, so that somebody in a room with red
walls may be lit white; with the switch the light on a body, and on the weapon in
the player's hand, keeps no more of each colour than the baked light on the floor
there has, and somebody in a red room is lit red as the walls are. It counts from the next
start of a level. "Hits and breakage" makes a body flash and keep a mark for a few
seconds where a shot landed,
blood on people and a scorched, briefly glowing spot on machines, with more sparks;
leaves blood on the wall behind somebody who is shot; shows bullet marks in levels
without a sun, where they could hardly be seen; and lets crates, glass and the like
break into pieces of their own colour. "Rounded level geometry" finds the pipes, columns, arches and
domes that a level builds from flat sides and lights them as the round things they
stand for; it shows under the sun, a muzzle flash, a blast or a lamp that flickers,
and changes nothing in the light the level stores as pictures. "Softer baked shadows"
reads that stored light with a soft curve between its dots, which rounds the steps
in a shadow's edge a little. "Shadows from gunfire and blasts" lets the light of a
shot or a blast throw shadows for as long as it lasts, which shows in dark rooms.
"Light shafts and smoke" lets the lamps light the haze in the air, a cone under a
ceiling lamp and a faint glow round a bulb, and makes smoke a cloud that dims what lies
behind it and takes the light of lamps, shots and blasts. "Dust, wrecks and heat"
raises dust where somebody lands and under a mech's feet, lets a badly hit machine
smoke and its wreck burn for a while, and makes the air waver over fire. "Lamp glow"
lets what is brightest in the view, lamps, lit windows, flames and the flash of a
shot, shine a little beyond its own edges. "Distance haze and mist" fades what lies
far off into the colour of the sky while the player stands under an open sky, lays a
thin drifting mist over pools, and fills the pits one falls into without end with a
murk that hides their floor. "Sun beams" lets the light of a level's sun or moon
stream past roofs and through gaps when one looks towards it; people, doors and the
weapon in hand do not stop it. Shadows from gunfire, light shafts, smoke clouds and
mist need the middle picture quality or the highest. Every picture these use is drawn
by the program, but for the flames, which use the game's own picture of one where
its files have it.

"Enlarged textures" is the one improvement that starts switched off, because it needs
a program that is not part of ShogoKai: [Real-ESRGAN](https://github.com/xinntao/Real-ESRGAN),
free software by Xintao Wang and others. Switching it on asks first, then downloads the
program from its makers' own release page (45 to 52 MB), checks that it is the file
expected, and puts it in a folder `enlarged-textures` beside the game, or with your own
files when that folder cannot be written. A neural network then draws the pictures on
walls, floors, skies, people, mechs, weapons and props four times as large. This happens
on the loading screen, never during play: the first visit to a level waits while its
pictures are enlarged, about a minute on a fast graphics card for the largest levels and
several on a slow one, and every picture is kept in the same folder, so later visits
load almost as before. Skins first seen in the middle of a level are enlarged when the
next level loads. All of it comes to about 500 MB over the whole game and can take
several hundred MB of video memory in a large level. It needs a graphics card with
Vulkan; the ready-made program for Linux is built for Ubuntu and does not run on every
system. The same page of the settings removes the program and its pictures again. The
enlarged pictures are made on your computer from your own game files and stay there.

After the download the program is tried on one picture and must give back a picture
that shows the same: with a graphics card it cannot use it may run and draw black. A
program that hangs or breaks off while a level loads is stopped and then left alone
until the game is started anew, so that no later loading screen waits for it again;
the pictures it did not make stay small and none is given up. Closing the game stops
it too and clears its unfinished work away. The switch shows what is so: with the
program and its pictures gone from the folder it reads "Off".

Pictures that lie in that folder already are used without the program: a folder made
on another computer and copied over, `kept` and `needs.txt` in it, is enough. Switching
on then downloads nothing. The game looks through its levels first, which takes a
couple of seconds; with a large picture for every picture the levels are built from it
just switches on, and otherwise it says how many are there and offers to use them as
they are, the rest staying small, or to fetch the program after all. What people, mechs
and weapons wear is counted as far as `needs.txt` lists it.

The settings also offer a choice of how the edges in the picture are smoothed: not at
all, FXAA, SMAA, TAA (as before, and what the game was tuned with), MSAA two, four or
eight times, or a picture drawn half as large again and brought down to the screen.

Menus, the display in play and everything written are laid out for a screen of 1600 by
900 dots and stretched to the real one, so they take the same share of a 4K screen as
of a small window; a wider or a taller screen has more room at its sides or above.

A city that stands on a slab among walls of sky, as the spires of level 34 do, has
mist round the feet of its buildings, in the colour of the ground painted on that sky;
without it they end in mid-air. It belongs to "Distance haze and mist".

What changes how a fight goes has a page too, "Gameplay changes": five things the
original never did and three it did, each with a switch. "Hit location": a shot to the head hurts twice as
much (half as much again on a machine), one to an arm or a leg less, and the body
flinches where it was hit. "Explosion force": a blast throws the player, enemies, the
dead, dropped weapons and loose pieces away from it, heavy machines less. "Enemy AI":
enemies hold their fire while a friend stands in the way and step aside, or past, for
a clear shot; between bursts they run behind something within about nine metres,
past the side of whatever stands in the way and back to cover that served before, or
duck where they stand if they have a pose for it; they come out only as far as its
edge to shoot again, crouched when they can see from down there; and they do not
sidestep to where they lose sight of their enemy. Tanks, and whoever fights with a
blade, fight as before. "Better weapon feel": a shot kicks the view up a little and the
weapon back in the hand, a shotgun or a mech's cannon more than a machine gun, and the
view comes back by as much as it was kicked, so the aim ends where it was; the
player's own bullets leave a thin streak, the aim point opens while firing and is wider
for a weapon that scatters, and each shot sounds a touch higher or lower than the last;
four ticks round the aim point and a short click, made by the program, tell that a shot
of the player's hurt somebody, red and a lower double click when it was the last one;
a body rocks back from a hit and comes upright again, the shot that kills shoves it a
little way along the ground, and a mech's two heaviest guns throw the view back for a
moment. "Critical hits" is one of the things on that page the original had: now and then a
hit of the player's on an enemy strikes three times as hard, with the original's own
sound and its line "CRITICAL HIT!" and a violet burst, and gives a tenth of full health
back. A load of shot is lucky or not as a whole. Enemies can do the same to the player,
less often and twice as hard, never enough to kill somebody whole and armoured with one
hit. The original's own chances and amounts are not written down in its manual, so one
pull in twenty-five for the player and three in two hundred for an enemy are
ShogoKai's numbers. "Difficulty" has the original's four steps, which its own menu
texts name: Easy, Normal, Hard and Madness. What each did there is not written down
anywhere, so it was measured by playing the original against the troopers of the train
level. A bullet of theirs took about 15, 22, 30 and 43 from the player's health and
armour, so an enemy's hit lands with seven tenths of Normal on Easy, a third more on
Hard and nearly twice on Madness. A trooper fell to 2 pistol shots in the chest on
Easy, 4 or 5 on Normal, 6 to 8 on Hard and 9 to 11 on Madness, so an enemy has 0.45
of its strength on Easy, 1.6 times on Hard and 2.4 times on Madness: a hit of the
player's or of anybody else's takes that much more or less from it, while what a
script or a hazard does stays what the level says. Only troopers were measured;
mechs, vehicles and the bosses take the same steps. "Mechs
tread down infantry": a mech that walks into somebody on foot, who is a fifth its size,
treads them down, as one of the original's own orders has it ("Stomp on that little
maggot"); switched off, the mech climbs over them as over a stone and they live. Tanks
and trucks are never trodden down.

Beside a mech, a soldier, a small tank or a truck is a fifth its size, and the fights
of the first level showed that ShogoKai counted them as mechs: a small tank's shell
took a seventh of a whole mech's health and armour, and the tank stood as many hits as
a mech. Now whatever is small does half its weapon's harm to whoever is full size and
takes twice the harm of a full-size shot; between two small bodies, and between two
mechs, nothing changed. A Juggernaut's shell bursts over 2 metres instead of 6, as
those who played the original describe it: hard where it lands, with next to no splash.
A mech sets out with 200 pulse rounds instead of 50 and a pulse rifle comes with 100:
the level files' own pulse pickups hold 100 and 200, and the first level, which has
nothing to pick up, took more good hits than there were rounds. All of this holds
whatever the switches say.

Three of the bosses were not as their levels mean them, through ShogoKai's own
defaults, and are put right whatever the switches say. Gabriel, who stands with his
back to the door, sees the player come in: whoever a level gives ten times the usual
sight sees all round. Samantha in level 05, whose health the level leaves to the game,
is as strong as in her two mech fights and no longer falls to the first shot. And a
full-size mech firing at the player on foot, as Samantha does in level 27, does a good
third of what its weapon does to another mech, which leaves time to reach cover.

Then every level was fought through by a player made of code, against the level's own
enemies in the groups they stand in and with its own supplies, and five more things
turned out not to be as the levels mean them. They are put right whatever the switches
say. Shogo's own soldiers and mechs are the player's enemies, not friends: the game's
texts say "Shogo troopers are storming the place" and set the task "Defeat Shogo", and
as friends they left levels 26, 27 and 30 with next to nobody to fight. Whoever falls
leaves what the level says they leave, first aid or armour for some sixty of them, and
in both last levels the man who sat in the mech: the ending hangs on his death, so
neither could be reached. In the last level of the mech's way he has no weapon and runs,
as its trigger "panic" tells him, and the player is told to stomp on him. A crate that
names its weapon by number holds that weapon, and every crate the rounds it says; the
depot of level 15 alone has twenty-one that were empty. The mech's weapons wait with the
mech while the player is on foot, and the other way round: Baku waits twice where no
weapon lies, in the dock of level 28 and on the lift of level 36. Health and armour go
along only from a level to the next in the same body, and whoever changes body starts
whole. And a mech's weapon on a full-size tank, as in the yard of level 12, does to the
player on foot the same good third, where one shell killed through full health and
armour.

The opening scenes were compared with films of the original: how long each lasts, its
camera's way, who the player is and when people move. A mech takes 1.6 seconds
from its first order to its first step and then runs 288 units a second; people on foot take
0.85 seconds, run 187 and walk 175; small tanks drive 130, all as measured there. The
original's tanks stand still while they fire, so ShogoKai's vehicles never sidestep,
and they only drive the way they point. How fast a mech walks is a guess. As in the original, a small
cyan mark shows who is talking: "!" over people, a bolt over mechs. Props without a model are hidden guns
and explosives: they fire or go off when a level tells them to.

Weapon positions, firing rates, ammunition limits, starting health, the
trooper's strength and what the difficulty does follow measurements of the original. Muzzle flashes, shots in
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
`check_views.gd` checks moving surfaces, glass, lost pictures, how the lamps light
people and things, windows onto the sky, and things that ride along; `check_menu.gd` walks through
every page of the menus, a pause, and saved progress; `check_graphics.gd` tries the
graphical improvements with each switch on and off; `check_gameplay.gd` does the same
for hit location, explosion force, the enemies' tactics, the new weapon keys, weapon
feel and critical hits, checks what was put right for the bosses, then what a mech
meets that is a fifth its size, the difficulty and who is trodden down, and in its
last part what the levels count on: Shogo's side, what the fallen leave, both
endings, crates, and the weapons that wait with their body; `check_enlarged.gd` tries the enlarged textures with a stand-in for the program
they need, so it downloads nothing, then with a stand-in that really runs and hangs,
breaks off or draws black, and then without any program; `check_files.gd` gives the
readers of models, PCX pictures and music the game's own files cut short and with
bytes changed, in memory only, and checks what is saved between games; `check_review.gd` holds
what a review of the code put right, from a drawbridge that closes to sparks that are
cleared away, and in its last part the first level's squad, a script that is broken
into and taken up again, and what is made once and kept from level to level.

## Licence

Copyright (C) 2026 Dinth

ShogoKai is free software: you can redistribute it and/or modify it under the terms of
the GNU Affero General Public License as published by the Free Software Foundation,
either version 3 of the License, or (at your option) any later version. It comes without
any warranty. The full text is in [LICENSE](LICENSE).

This covers ShogoKai's own code only. It gives no rights to Shogo: Mobile Armor Division,
its name, files, story or art. The single-file programs also contain Godot Engine, which
has its own licences; they are listed on the About page in the menu.
