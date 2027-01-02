# ChipsyStudio Variables

2 Jan 2027

![Language](https://img.shields.io/badge/language-QB64--PE-blue)
![Platform](https://img.shields.io/badge/platform-Windows%20%7C%20Linux%20%7C%20macOS-lightgrey)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

ChipsyStudio keeps all its working state in `DIM SHARED` globals at the top of chipsystudio.bas. The program starts with `DEFLNG A-Z`, so any variable shown without a type is a LONG (32-bit whole number). In QB64, true is -1 and false is 0.

## Constants

| Name | Value | Meaning |
| --- | --- | --- |
| `SW`, `SH` | 1280, 768 | Window width and height in pixels |
| `MAXL` | 8000 | Most lines of generated assembly source |
| `BUDGET` | 10000 | Console instructions run per frame in the Play tab |
| `MAXR` | 32 | Most rooms in a game |
| `MAXO` | 24 | Most objects in a room |
| `TAB_ART`, `TAB_ROOMS`, `TAB_GAME`, `TAB_PLAY` | 0 to 3 | Tab numbers, used by `curTab` |
| `O_NPC`, `O_ITEM`, `O_EXIT`, `O_END`, `O_LOCK`, `O_GUARD` | 1 to 6 | Object types: Character, Item, Exit, Ending, Lock, Guard |

## Project data

These hold the game being made. They are what Save writes to a .cst file and what Open reads back. In the object arrays, `r` is the room (0 to 31) and `i` the object (0 to 23).

| Variable | Type | Meaning |
| --- | --- | --- |
| `gTitle` | STRING | Title text shown when the game starts; empty for none |
| `gEnd` | STRING | The last words, shown after an Ending (THE END by default) |
| `gTune1`, `gTune2` | STRING | Title tune and ending tune, as note text such as C4 E4 G4 C5-2 |
| `gTempo` | LONG | Frames per beat for both tunes (4 to 60; 12 by default) |
| `gSpeed` | LONG | Movers: frames between steps for everything with a route (4 to 60; 15 by default) |
| `startR`, `startX`, `startY` | LONG | Player’s starting room and square |
| `tileB(31, 7)` | LONG | Tile pictures, frame 1: one byte per row, 8 rows; tile 0 is the floor |
| `tileB2(31, 7)` | LONG | Tile pictures, frame 2 |
| `tileSolid(31)` | LONG | 1 = the tile blocks the player |
| `tileAn(31)` | LONG | 1 = the tile has a second frame |
| `sprB(31, 7)` | LONG | Sprite pictures, frame 1; sprite 0 is the player |
| `sprB2(31, 7)` | LONG | Sprite pictures, frame 2 |
| `sprAn(31)` | LONG | 1 = the sprite has a second frame |
| `nRooms` | LONG | Number of rooms in use |
| `rPal(r, c, k)` | LONG | Room r’s colour c (0 background, 1 tiles, 2 sprites), part k (0 red, 1 green, 2 blue) |
| `rMap(r, x, y)` | LONG | Tile number on each square of room r |
| `rEdge(r, d)` | LONG | Room reached by walking off edge d (0 north, 1 south, 2 west, 3 east); -1 = none |
| `nObj(r)` | LONG | Number of objects in room r |
| `oT(r, i)` | LONG | Object type (`O_NPC` to `O_GUARD`) |
| `oX(r, i)`, `oY(r, i)` | LONG | Object’s square (a mover’s starting square) |
| `oS(r, i)` | LONG | Object’s sprite; -1 = none (invisible) |
| `oA(r, i)` | LONG | Exit: room to go to. Lock, or a character’s After: items needed |
| `oB(r, i)`, `oC(r, i)` | LONG | Exit: arrival x and y |
| `oD(r, i)` | STRING | Dialogue or message (a character’s Before words); `\|` starts a new line |
| `oD2(r, i)` | STRING | A character’s After words; empty = it never changes |
| `oE(r, i)` | LONG | Sound preset: 0 Default, 1 None, 2 Ding up to 9 Long note |
| `oK(r, i)` | LONG | What a lock or After counts: 0 = any item, k = items with sprite k-1 |
| `oRt(r, i)` | STRING | Route for a character, item or guard, such as R4 D2 L4 U2; empty = stays put |
| `projPath` | STRING | File the project was last opened from or saved to |
| `dirty` | LONG | True when there are unsaved changes |

## Editor state

These describe what the editor is showing and doing right now. None of them are saved with the project.

| Variable | Type | Meaning |
| --- | --- | --- |
| `curTab` | LONG | Tab on show: `TAB_ART`, `TAB_ROOMS`, `TAB_GAME` or `TAB_PLAY` |
| `selRoom` | LONG | Room being edited; also the room whose colours the Art tab uses |
| `selObj` | LONG | Selected object in `selRoom`; -1 = none |
| `selTile`, `selSpr` | LONG | Tile and sprite chosen for drawing and placing |
| `artMode` | LONG | Art tab: 0 = tiles, 1 = sprites |
| `roomTool` | LONG | Rooms tab tool: 0 = paint tiles, 1 = objects, 2 = player start |
| `palSel` | LONG | Colour being changed in the room palette (0 to 2) |
| `focus` | LONG | Text box taking typing: 0 none, 1 title, 2 the end, 3 dialogue, 4 After words, 5 title tune, 6 ending tune, 7 route |
| `npcSide` | LONG | Character panel: 0 = editing Before, 1 = editing After |
| `lastType` | LONG | Type given to the next new object (the last type chosen) |
| `lastNeed` | LONG | Items needed by the last lock set; a new lock gets one more |
| `editFr` | LONG | Frame being edited in the Art tab: 0 = frame 1, 1 = frame 2 |
| `aniTick` | LONG | Preview frame (0 or 1), swapping every 0.4 seconds from the clock |
| `showFr` | LONG | Frame that `DrawBits` draws; usually `aniTick` |
| `paintVal` | LONG | Art editor: true = this drag draws, false = it rubs out |
| `gateR`, `gateO` | LONG | Lock the gate helper last worked out (room, object) |
| `gateN` | LONG | Items (of the lock’s kind) the player can collect before that lock |
| `gateReached` | LONG | 1 = the player can walk up to that lock |
| `gateAt` | DOUBLE | `TIMER` value when it was last worked out (redone every 0.5 s) |
| `tuneP(63)`, `tuneF(63)` | LONG | Notes read by `ParseTune`: pitch (254 = rest) and frames |
| `rtStep(59)`, `rtN` | LONG | Steps read by `ParseRoute` (0 up, 1 down, 2 left, 3 right, 4 wait) and how many |
| `sndName(9)`, `sndP(9)`, `sndF(9)` | STRING, LONG, LONG | The sound presets: name, pitch and frames, read at start-up |
| `flagsUsed` | LONG | Items plus locks in the last generated game (64 at most) |
| `lastBuild` | DOUBLE | `TIMER` value of the Game tab’s last test build (once a second) |
| `lastOK` | LONG | True if that build worked |
| `mx`, `my` | LONG | Mouse position this frame |
| `mb1`, `mb2` | LONG | Left and right mouse buttons held |
| `click1`, `click2` | LONG | Left and right buttons pressed this frame |
| `wasB1`, `wasB2` | LONG | Buttons held last frame, used to find clicks |
| `wheel` | LONG | Mouse wheel movement this frame |
| `claimed` | LONG | True once a control has used this frame’s click |
| `toast` | STRING | Message in the pop-up at the bottom of the window |
| `toastUntil` | DOUBLE | `TIMER` value when that message goes away |
| `roomImg` | LONG | 128 x 128 image handle the room is drawn into |
| `typeName(6)` | STRING | Names of the object types, by type number |

The main loop also has a few local variables: `tk`, `tm`, `tp` and `sl` while reading DATA at start-up, then `k` (the key from `_KEYHIT`) and `w` (the pop-up’s width).

## Built-in text

Three blocks of text are stored in the program as DATA lines, with a backtick standing in for each double quote. Start-up reads them into these arrays.

| Variable | Type | Meaning |
| --- | --- | --- |
| `engLine(1 TO 1200)`, `engCount` | STRING, LONG | The Chipsy Tale engine’s assembly source, and its number of lines |
| `sampleLine(1 TO 2000)`, `sampleCount` | STRING, LONG | The Lost Kitten sample as a .cst project, for the Sample button |
| `tplLine(1 TO 1500)`, `tplCount` | STRING, LONG | The ChipsyPlayer template for Export player; its `{{GAME}}` line is replaced by the game’s DATA |
| `projLine(1 TO 8000)`, `projCount` | STRING, LONG | Lines of the project being opened (a file or the sample) |
| `projAt` | LONG | Line `ParseProject` has reached; `NextLine$` moves it on |
| `srcL(1 TO MAXL)`, `nLines` | STRING, LONG | Assembly source `GenSource` writes: the engine, then the game’s data |

## Assembler

The assembler is ChipsyForge’s, copied in unchanged. It reads `srcL` in two passes, the first to find label addresses, and writes the ROM into `rom`.

| Variable | Type | Meaning |
| --- | --- | --- |
| `nOps` | LONG | Number of instructions in the table (46) |
| `opCode(1 TO 64)` | LONG | Each instruction’s opcode byte |
| `opMn(1 TO 64)` | STRING | Each instruction’s mnemonic, such as LD or SPRT |
| `opPat(1 TO 64)` | STRING | Its operand pattern: R register, B byte, C colour, A address, or a keyword |
| `opLen(1 TO 64)` | LONG | Its length in bytes, opcode included |
| `opIdx(255)` | LONG | Table entry for each opcode byte; 0 = not an instruction |
| `mnemList`, `kwList` | STRING | Every mnemonic and directive, and the keywords (I, \[I\], DT, ST, PAD, PRESS, K, B), space-separated for quick checks |
| `rom(65535)` | \_UNSIGNED \_BYTE | The assembled program |
| `romEnd` | LONG | ROM length in bytes (the highest address written, plus 1) |
| `asmOK` | LONG | True if the last assembly had no errors |
| `asmPass` | LONG | Pass being run: 1 or 2 |
| `curLine` | LONG | Source line being assembled |
| `curPC`, `maxPC` | LONG | Address being written, and the highest so far |
| `tooBig` | LONG | True once the program has run past $FFFF (reported once) |
| `lineAddr(1 TO MAXL)`, `lineSize(1 TO MAXL)` | LONG | Each source line’s address and byte count |
| `addrLine(65535)` | LONG | Source line for each address (a debugger map, kept from ChipsyForge) |
| `symName(1 TO 3000)` | STRING | Label and EQU names |
| `symVal(1 TO 3000)`, `symLine(1 TO 3000)` | LONG | Each name’s value and the line that defines it |
| `symCount` | LONG | Number of names |
| `pLabel`, `pOp` | STRING | Current line’s label and mnemonic, split out by `ParseLine` |
| `pArg(1 TO 64)`, `pArgN` | STRING, LONG | Its operands and how many there are |
| `evalErr` | STRING | Error from the last expression worked out; empty if none |
| `errCount` | LONG | Number of errors found |
| `errLine(1 TO 300)`, `errMsg(1 TO 300)` | LONG, STRING | Each error’s line and message |
| `errTop` | LONG | Error list scroll position, from ChipsyForge (not used in the studio) |
| `outText` | STRING | Why the last build failed, shown in the Game tab and pop-ups |

## Console (Play tab)

The Play tab runs the assembled ROM on the same Chipsy console as ChipsyForge and ChipsyPlayer. `StartPlay` copies `rom` into `em` and resets the rest.

| Variable | Type | Meaning |
| --- | --- | --- |
| `eState` | LONG | 0 = not running, 1 = running, 2 = stopped by a fault |
| `em(65535)` | \_UNSIGNED \_BYTE | The console’s 64KB memory |
| `eV(15)` | LONG | Registers V0 to VF; VF is the flag |
| `eI` | LONG | The 16-bit I pointer |
| `epc` | LONG | Program counter: address of the next instruction |
| `eStack(63)`, `esp` | LONG | Call stack of return addresses, and how many are on it |
| `eDT`, `eST` | LONG | Delay and sound timers, counting down once a frame |
| `eTone` | LONG | Pitch set by TONE or the music chip: 55 x 2^(eTone/12) Hz; starts at 36 |
| `musOn` | LONG | True while the music chip is playing a tune |
| `musPtr` | LONG | Address of the tune’s next note (pitch, frames) |
| `musLeft` | LONG | Frames left of the note playing now |
| `phase` | SINGLE | Where the square wave is in its cycle, so the beep stays smooth |
| `randSeed` | \_INTEGER64 | Random number seed; starts at 12345 for repeatable games |
| `fb(16383)` | \_UNSIGNED \_BYTE | The 128 x 128 screen, one colour number (0 to 2) per pixel |
| `palR(2)`, `palG(2)`, `palB(2)` | LONG | The three current colours, set by PAL |
| `emImg` | LONG | 128 x 128 image handle the screen is drawn into, then scaled up |
| `pad` | LONG | Buttons held this frame: bit 0 up, 1 down, 2 left, 3 right, 4 A, 5 B |
| `prevPad` | LONG | Buttons held last frame |
| `latch` | LONG | Buttons newly pressed since the program last read PRESS |
| `eWait`, `eWaitX` | LONG | True while `LD Vx, K` waits for a press, and the register x to put it in |
| `fontBits(32 TO 126, 7)` | \_UNSIGNED \_BYTE | The dialogue box’s 8 x 8 font, one byte per row, built at start-up |
| `sayActive` | LONG | True while the dialogue box is open (the program waits) |
| `sayLine(1 TO 200)`, `sayLines` | STRING, LONG | The text, wrapped to 14-letter lines, and how many lines there are |
| `sayPage` | LONG | Page on show (3 lines a page) |
| `sayShown` | LONG | Letters of this page typed out so far, one a frame |
