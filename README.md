# Chipsy User Guide

2 Jan 2027

![Language](https://img.shields.io/badge/language-QB64--PE-blue)
![Platform](https://img.shields.io/badge/platform-Windows%20%7C%20Linux%20%7C%20macOS-lightgrey)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

## What Chipsy is

Chipsy is a little fantasy console for Bitsy-style games: a 128 x 128 screen, three colours per room, 8 x 8 tiles and sprites, one-voice beeps with a little music chip and a built-in dialogue box. You make games for it in three QB64 PE programs.

| Program | What it’s for |
| --- | --- |
| ChipsyStudio | Make games without code: draw tiles and sprites, paint rooms, place objects, write dialogue, play-test and export. |
| ChipsyPlayer | Play a finished game. Exported from the studio with the game built in, or run plain to open any .csy ROM. |
| ChipsyForge | Write Chipsy assembly by hand: editor, assembler, disassembler and debugger. |

Every studio game runs on the Chipsy Tale engine, a small program written in Chipsy assembly. The studio writes your game’s rooms, objects and art as data after the engine, then assembles both into a ROM.

| File | Made by | Holds |
| --- | --- | --- |
| .cst | ChipsyStudio (Save) | A studio project: art, rooms, objects, dialogue. Plain text. |
| .csy | ChipsyStudio (Export ROM), ChipsyForge | A finished game ROM, ready for ChipsyPlayer or ChipsyForge. |
| .c8y | ChipsyStudio (Export src), ChipsyForge | Chipsy assembly source: the engine plus your game’s data. |
| .bas | ChipsyStudio (Export player) | ChipsyPlayer with your game built in. Compile it in QB64 for a single .exe. |

## ChipsyStudio: the Art tab

The Art tab is where you draw the game’s 31 tiles and 32 sprites, each 8 x 8 pixels. Switch between them with the **Tiles** and **Sprites** buttons, then click a thumbnail to edit it in the big grid.

- **Tiles** make up the rooms and are drawn in the room’s colour 1. Tile 0 is the empty floor, so tiles 1 to 31 are yours.
- **Solid** tiles block the player, like walls, trees and fences. Click **Solid** under the grid to toggle it; solid tiles get a red outline in the thumbnails.
- **Sprites** are drawn in the room’s colour 2 and sit on top of the tiles. Sprite 0 is the player; the rest are for characters, items, doors and decorations.
- **Drawing:** left-click or drag to draw (starting on a lit pixel rubs out instead), right-click to rub out. **Clear**, **Invert**, **Flip H** and **Flip V** work on the whole picture.
- **Colours from** picks which room’s three colours the Art tab shows, so you can check a tile in the room it’s for.
- **Actual size** shows the picture as it will look on the console.

### Animation

Any tile or sprite can have a second frame. In the game, every animated tile and sprite swaps frames every 0.4 seconds, the player included.

1. Pick the tile or sprite and click **Animated: no** in the Animation panel. Frame 2 starts as a copy of frame 1.
2. Click **Frame 2** and change just the parts that move. **Frame 1** goes back to the first picture.
3. **Copy 1 to 2** starts frame 2 again from frame 1. **Animated: YES** turns animation off.

Animated tiles and sprites move in the thumbnails, in the actual-size preview and in the Rooms tab, just as they will in the game. Good small animations: water rippling one pixel along, grass leaning the other way, a character blinking, the player swapping legs.

## ChipsyStudio: the Rooms tab

A game has up to 32 rooms of 16 x 16 squares. Pick a room from the list on the left, add one with **+ Room**, or remove the last with **- Last room**. Each room has its own three colours: background, tiles (colour 1) and sprites (colour 2).

Three tools sit under the room:

- **Paint tiles:** left-click paints the chosen tile, right-click rubs out back to floor.
- **Objects:** left-click an empty square to add an object with the chosen sprite, or an object to select it. Right-click deletes.
- **Player start:** click where the game begins. Only one room holds the start.

### Objects

A room holds up to 24 objects, and a game up to 64 items and locks in all. Each object has a type, which decides what happens when the player walks into it.

| Type | Badge | When the player walks into it | Settings |
| --- | --- | --- | --- |
| Character | blue C | Says its dialogue, or its After words once the player has enough items; it blocks the way. | Before and After dialogue, Items needed, Counts, Route |
| Item | yellow I | Picked up: the item count goes up by 1, then its message shows. | Message (optional), Route |
| Exit | green E | Takes the player to another room. | To room, arrive at x and y |
| Lock | red L | Blocks the way until the player holds enough items, then vanishes for good. | Items needed, Counts, locked message |
| Ending | pink E | Shows its dialogue, then the THE END text, then the game starts again. | Dialogue |
| Guard | orange G | Catches the player: says its words, then sends them back to where they came into the room. It catches them by walking into them too. | What it says, Route |

Every object also has a **Sound** (see Sounds below).

- The letter in the corner of each object’s square is its type, so a key left as a Character stands out.
- New objects start as the type you chose last. A new lock asks for one more item than the last lock you set.
- Set **Sprite** to **none** for an invisible object, such as an exit across a doorway. It shows as a dashed box in the editor.
- For an exit, arrive one square away from the other room’s exit, or the player bounces straight back.
- Dialogue wraps at 14 letters, 3 lines to a page. Press Enter in the box (or type `|`) for a new line. The panel shows how many pages it will take.

### Items and gates

The item count is one running total for the whole game. It does not reset in each room, and locks don’t use items up. So, unless its \*\*Counts\*\* setting picks one kind of item, a gate’s **Items needed** should be the total the player can have collected by the time they reach it.

The gate helper works this out for you. Select a Lock and, under Items needed, the studio plays through your rooms by the engine’s rules without going through that gate, and reports:

- **Green:** the gate needs every item that can be collected before it.
- **More than needed:** both numbers, with a **Use N** button to make the gate need all of them.
- **Red:** fewer items can be collected than the gate needs, so it can never open. **Use N** fixes it.
- **Can’t reach:** the player can’t get to this gate at all yet.

### Item kinds

An item’s kind is its sprite, so apples count as apples and keys as keys. A Lock’s **Counts** setting chooses what it counts:

- **Any item:** the running total of everything collected (the default).
- **Sprite N:** only items drawn with that sprite, shown beside the setting. With an apple sprite, Items needed 5 means 5 apples, whatever else the player carries.

The gate helper counts by kind too.

### Sounds

Each object’s **Sound** plays when it does its thing: a character talks, an item is picked up, an exit is used, an ending is reached or a gate opens. Changing the setting plays the sound, and **Test** plays it again.

- **Default:** the engine’s usual sounds. Items ding, exits beep, gates boop when they open; characters and endings are silent.
- **None**, **Ding**, **Chime**, **Blip**, **Bloop**, **Boop**, **Low hum**, **Buzz** or **Long note**.

### Walking off the edge

Under the room list, **North**, **South**, **West** and **East** choose which room each edge of this room leads to. Click for the next room, right-click to go back. Setting one edge also sets the way back in the other room, if that edge is still unset.

Leave a gap in the wall on that edge. The player walks through it and arrives on the opposite edge of the next room, in the same row or column. A wall or object on the arrival square stops them.

The room shows where each edge leads, such as E > room 1. The label turns orange if walking off can’t work:

- **no gap in the wall:** that edge is solid all along.
- **gap is walled off there:** every gap lands on a wall or object in the next room. Open the matching square there.

The gate helper follows edges as well as exits.

### Characters that change

A Character has two dialogues. **Before** is what it says at first; with no After words, it always says this. Click **After** to set **Items needed** and **Counts** (as on a gate) and write what it says once the player has them. While on Before, a green note shows when a character has After words.

### Guards and routes

Characters, Items and Guards can walk a **Route**, typed into the box under Sound. They walk it step by step, then go round again.

| You type | Means |
| --- | --- |
| `U` `D` `L` `R` | One step up, down, left or right |
| `W` | Wait for one step |
| `R4`, `D2` | A number repeats the step: 4 right, 2 down (up to 60 steps in all) |

So `R6 L6` patrols back and forth, and `R4 D2 L4 U2` walks a little square. When an object is selected, the map shows its route as dots from its starting square.

- Movers stop for walls and other objects, waiting until the way is clear.
- Characters and items never step onto the player. A moving item can still be picked up if the player catches it.
- A **Guard** that walks into the player catches them, the same as the player walking into it. Its default sound is Buzz. A guard with no route just stands guard.
- Only the room the player is in moves. Everything goes back to its starting square when the game restarts.
- Keep it to 16 or fewer moving objects in a room. More than that and the movement slows down, though it doesn’t flicker.
- The gate helper treats characters and guards with routes as stepping out of the way, and still counts moving items.

## ChipsyStudio: the Game tab, playing and saving

The **Game** tab holds the words that frame your game, plus a quick health check.

- **Title:** shown when the game starts. Leave it empty for none. Its first line also names an exported player’s window.
- **The last words:** shown after an Ending’s own dialogue. THE END by default.
- **Status:** where the game starts, rooms used (of 32), items and locks used (of 64) and the ROM size. If the game can’t be built, the reason shows here in red.
- **Share your game:** **Export player (.bas)** (see ChipsyPlayer below).

Press **> Play** or F5 to play-test from the start. Arrows or WASD walk one square at a time; Z, Space or Enter turns dialogue pages. **Restart** starts again, and **Stop** or Esc goes back to editing.

| Button | Keys | What it does |
| --- | --- | --- |
| New | Ctrl+N | Starts an empty project with one room, a wall tile and a player. |
| Sample |  | Loads Lost Kitten, a small two-room example game. |
| Open | Ctrl+O | Opens a .cst project. |
| Save | Ctrl+S | Saves the project as .cst. |
| Export ROM | Ctrl+E | Saves the game as a .csy ROM for ChipsyPlayer or ChipsyForge. |
| Export src |  | Saves the engine plus your game’s data as .c8y assembly, to study or change in ChipsyForge. |

Older projects open as they were: nothing animated, default sounds, no edges, every gate counting any item, no After words, no tunes and nothing moving.

### Tunes

The right of the Game tab holds a **Title tune**, which plays under the title, and an **Ending tune**, which starts at the Ending and carries on under its words and THE END. Type the notes into each box. Under it the studio shows the number of notes and how long the tune lasts, with **Play** to hear it, or names the first word it can’t read.

| You type | Means |
| --- | --- |
| `C4` | A note: letter A to G, then octave 1 to 6. C4 is middle C; with no octave it’s octave 4. |
| `F#4`, `Bb3` | Sharp (`#`) or flat (`b`) |
| `R` | A rest |
| `C4-2`, `R-4` | 2 or 4 beats long (up to 16) |
| `E4/2`, `G4/4` | Half or quarter of a beat |

For example: `C4 E4 G4 C5-2 R G4 C5-4`. Spaces or commas separate the notes, and each tune can have up to 64. **Tempo** sets how long a beat lasts, from 4 to 60 frames (60 frames is a second); 12 is the default.

### Moving objects

The **Movers** setting, under the tunes, sets how often guards and everything else with a route take a step: every 4 to 60 frames (60 frames is a second). The default of 15 is 4 steps a second.

## ChipsyPlayer: sharing your games

ChipsyPlayer turns a finished game into a program anyone can run. There are two ways to use it.

1. **A game of its own:** in ChipsyStudio, open the Game tab and click **Export player (.bas)**. Compile the saved .bas in QB64 PE to get one .exe with the game inside, needing no other files.
2. **A player for any game:** compile ChipsyPlayer.bas as it comes. It has no game inside, so it asks for a .csy ROM when it starts, or plays one dropped onto the .exe.

| Key | Action |
| --- | --- |
| Arrows or WASD | Move |
| Z, Space or Enter | A: next dialogue page |
| X or Shift | B |
| F11 or Alt+Enter | Full screen on or off |
| F2 | Start the game again |
| Esc | Quit |

The window is 640 x 640, five times the console’s size. If a game hits a fault, the player stops it and F2 starts it again.

A player exported before tunes were added doesn’t know the TUNE instruction, so export the game again to hear its tunes.

## ChipsyForge and the console

ChipsyForge is for writing Chipsy programs in assembly: a source editor, an assembler, a disassembler for .csy ROMs and a debugger. Press F1 inside it for the instruction reference, and **Sample** loads Lost Kitten as source.

| Keys | Action |
| --- | --- |
| F5 | Assemble and run |
| F6 | Assemble only |
| F7 | Pause or continue |
| F8 | Step one instruction |
| Esc | Pause the running program |
| Click the line-number gutter | Set or clear a breakpoint |
| Ctrl+N, Ctrl+O, Ctrl+S | New, open, save |
| Ctrl+I | Import a .csy ROM (disassembles it into source) |
| Ctrl+E | Export a .csy ROM |
| Ctrl+C, Ctrl+X, Ctrl+V, Ctrl+D | Copy, cut, paste, duplicate the line |

### The console

- **Screen:** 128 x 128 pixels, 3 colours at a time (0 background, 1 tiles, 2 sprites), set with PAL from 9 bytes (red, green, blue for each).
- **Memory:** 64KB. Programs start at $0000.
- **Registers:** V0 to VF (8-bit; VF is the flag), I (16-bit pointer), a 64-deep call stack, and the DT and ST timers counting down at 60 per second.
- **Speed:** up to 10,000 instructions a frame; VSYNC ends the frame.
- **Buttons:** 0 up, 1 down, 2 left, 3 right, 4 A, 5 B.
- **Sound:** TONE sets the pitch (55 x 2^(Vx/12) Hz); it beeps while ST is above 0.
- **Dialogue:** SAY shows the 0-terminated text at I in a box, 14 letters by 3 lines a page, `|` for a new line, and waits for A or B.
- **Music chip:** TUNE plays the note list at I in the background, a note per pitch and length pair, even while a dialogue box waits. It drives the same beeper as TONE and ST; each note sounds for its frames less one, so repeated notes are heard.

### Assembly

The syntax follows the Cowgod CHIP-8 style: `label:`, `NAME EQU value` (or `=`), `DB`, `DW`, `DS` and `ORG`. Numbers can be decimal, `$FF`, `0xFF`, `#FF` or `%1010` (with `.` and `#` allowed in binary for pictures). Expressions can add and subtract. Skip instructions skip the whole next instruction, whatever its length.

| Instructions | What they do |
| --- | --- |
| `NOP`, `HALT` | Do nothing; stop the program |
| `JP a`, `CALL a`, `RET`, `JP I`, `CALL I` | Jump, call and return |
| `SE Vx, n`, `SNE Vx, n`, `SE Vx, Vy`, `SNE Vx, Vy` | Skip the next instruction if equal or not equal |
| `LD Vx, n`, `LD Vx, Vy` | Load a register |
| `ADD Vx, n`, `ADD Vx, Vy` | Add (VF = carry for registers) |
| `SUB Vx, Vy`, `SUBN Vx, Vy` | Vx - Vy, or Vy - Vx (VF = 1 if no borrow) |
| `OR`, `AND`, `XOR` Vx, Vy; `SHR Vx`, `SHL Vx` | Bit operations and shifts |
| `RND Vx, n` | Random number AND n |
| `LD I, a`, `ADD I, Vx`, `LD I, [I]` | Set I, add to it, or load I from the address at I |
| `LD [I], Vx`, `LD Vx, [I]` | Store or load V0 to Vx at I (I stays put) |
| `LD B, Vx` | Store Vx as 3 decimal digits at I |
| `LD Vx, DT`, `LD DT, Vx`, `LD ST, Vx`, `TONE Vx` | Timers and sound |
| `LD Vx, PAD`, `LD Vx, PRESS`, `LD Vx, K` | Buttons held; buttons newly pressed; wait for a press |
| `SKP Vx`, `SKNP Vx` | Skip if button Vx is held, or not |
| `DRAW Vx, Vy, c`, `SPRT Vx, Vy, c`, `PSET Vx, Vy, c` | Draw the 8 x 8 picture at I solid, or with see-through 0 bits; set one pixel |
| `CLS`, `CLS c`, `PAL`, `VSYNC`, `SAY` | Clear the screen; load colours from I; end the frame; show text at I |
| `TUNE` | Play the notes at I in the background: pitch, frames pairs (pitch as for TONE; 254 = rest, 255 = end). A list starting with 255 stops the music. |

### The Chipsy Tale engine

Studio games are the engine followed by data, and Export src gives you both to change. The engine keeps the player’s square in VA and VB, the room in VC and the item count in V9; `kcount` holds a count per sprite for item kinds.

| Bytes | Room record |
| --- | --- |
| 0 to 3 | DW map, DW objects |
| 4 to 12 | The 3 colours, red, green, blue each |
| 13, 14 | DW sounds: pitch and frames per object (0 frames = silent) |
| 15 to 18 | Neighbours north, south, west, east (255 = none) |
| 19, 20 | DW kinds: the sprite each lock or changing character counts (255 = any item) |
| 21, 22 | DW alts: each character’s After dialogue (0 = none) |
| 23, 24 | DW routes: each object’s route (0 = stays put) |

Each object is 8 bytes: type (1 Character, 2 Item, 3 Exit, 4 Ending, 5 Lock, 6 Guard), x, y, sprite (255 = invisible) and 4 bytes that depend on the type; a character keeps its After items needed in byte 6. Objects that move rewrite their own x and y as they go.

A route is its home x and y, the step it’s on, how many steps, then the steps (0 up, 1 down, 2 left, 3 right, 4 wait). Every `gspeed` frames, `move_all` takes each mover’s next step, then the room is redrawn the frame after. At the start, `reset_movers` puts everything back home, using `nrooms`. `entry` remembers where the player came into the room, for guards to send them back to.

Animation swaps two pointer tables per kind (`tiles`/`tiles2`, `sprites`/`sprites2`) every 24 frames when `anim` is 1, and `title_tune` and `end_tune` point at note lists (or `no_tune`).

## Tips and troubleshooting

| Problem | Cause and fix |
| --- | --- |
| A key or other item can’t be picked up | It’s set to Character, not Item. Check the corner badge says a yellow I. |
| A gate opens too early | Items needed counts everything collected so far, in every room. Use the gate helper’s **Use N** button, or set **Counts** to one kind of item. |
| A gate never opens | Fewer items can be reached than it needs. The gate helper shows this in red. |
| The player bounces straight back through an exit | The arrival square is on the other room’s exit. Arrive one square away from it. |
| Walking off an edge does nothing | The gap lands on a wall or object in the next room, or no room is set for that edge. Look for an orange edge label. |
| Walking off an edge does nothing, but the label is fine | An Exit object sits in the gap, so the exit takes over. Remove it if the edge should do the job. |
| A character never says its After words | Its Items needed is more than can be collected, or Counts names a sprite no item uses. |
| A tune doesn’t play | The note under the box names the word it can’t read. An exported player made before tunes existed needs exporting again. |
| Something with a route doesn’t move | The note under Route names the part it can’t read, or a wall or object is in its way. It waits until the way is clear. |
| A guard sends the player somewhere odd | It sends them back to where they came into the room: the start, an exit’s arrival square or an edge. |
| Moving objects feel slow | More than 16 move in that room, or Movers on the Game tab is set high. |
| The player walks through a wall | That tile isn’t marked Solid on the Art tab. |
| Something should just sit there doing nothing | Make it a Character with no dialogue: it blocks the way and says nothing. |
| The game won’t build | The Game tab shows the reason, such as more than 64 items and locks. |

- Plan gates from the start of the game outwards: each gate needs the total of everything collectable before it.
- An invisible exit (Sprite: none) across a gap in the wall makes a natural doorway.
- Keep dialogue short: 14 letters a line and 3 lines a page fill up fast. The page count under the box helps.
- Test often with F5. Esc gets you straight back to editing.
