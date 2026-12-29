' ============================================================
'  ChipsyForge - editor, assembler and debugger for CHIPSY,
'  a little fantasy console: CHIP-8 at heart, Bitsy in spirit.
' ------------------------------------------------------------
'  F5  assemble and run          F6  assemble only
'  F7  pause / continue          F8  step one instruction
'  F1  instruction reference     Esc pause the running program
'  Click the line-number gutter to set or clear a breakpoint.
'
'  Ctrl+N new   Ctrl+O open   Ctrl+S save
'  Ctrl+I import a .csy ROM (disassemble)   Ctrl+E export .csy
'  Ctrl+C copy line   Ctrl+X cut line   Ctrl+V paste
'  Ctrl+D duplicate line
'
'  THE CHIPSY CONSOLE
'   Screen 128 x 128, 3 colours at a time (0 background,
'   1 tiles, 2 sprites) chosen with PAL. 64KB memory, programs
'   start at $0000. 16 registers V0-VF (8-bit), VF is the flag.
'   I is a 16-bit pointer. 64-deep call stack. Timers DT/ST at
'   60Hz. Up to 10000 instructions per frame; VSYNC ends a frame.
'   Buttons: 0 up 1 down 2 left 3 right 4 A 5 B
'     (arrows or WASD, Z/Space/Enter = A, X/Shift = B)
'   SAY shows a dialogue box for the text at I (0 ends it,
'     | starts a new line) and waits for the player.
' ============================================================
$EXEICON:'./chipsyforge.ico'
$Resize:Off
DefLng A-Z

Const SW = 1280, SH = 768
Const MAXL = 4000
Const EDY = 44, EDH = 556, EDW = 740, GUT = 100
Const ROWS = 34
Const BUDGET = 10000

' ---- Source ----
Dim Shared srcL(1 To MAXL) As String, nLines
Dim Shared cRow, cCol, topRow, leftCol, srcPath As String, dirty
Dim Shared bp(1 To MAXL) As _Byte

' ---- Instruction table ----
Dim Shared nOps, opCode(1 To 64), opMn(1 To 64) As String, opPat(1 To 64) As String
Dim Shared opIdx(255), opLen(1 To 64)

' ---- Assembler ----
Dim Shared rom(65535) As _Unsigned _Byte, romEnd, asmOK, asmPass, curLine, curPC, maxPC
Dim Shared lineAddr(1 To MAXL), lineSize(1 To MAXL), addrLine(65535)
Dim Shared errCount, errLine(1 To 300), errMsg(1 To 300) As String
Dim Shared symName(1 To 3000) As String, symVal(1 To 3000), symLine(1 To 3000), symCount
Dim Shared evalErr As String
Dim Shared pLabel As String, pOp As String, pArg(1 To 64) As String, pArgN
Dim Shared outText As String, tooBig

' ---- Emulator ----
Dim Shared em(65535) As _Unsigned _Byte
Dim Shared eV(15), eStack(63), esp, epc, eI, eDT, eST, eTone
' the music chip: playing the notes at musPtr, musLeft frames left of this one
Dim Shared musOn, musPtr, musLeft
Dim Shared fb(16383) As _Unsigned _Byte, palR(2), palG(2), palB(2)
Dim Shared pad, latch, prevPad, eWait, eWaitX, randSeed As _Integer64
Dim Shared eState ' 0 = stopped, 1 = running, 2 = paused
Dim Shared skipBP, emImg, phase As Single
Dim Shared fontBits(32 To 126, 7) As _Unsigned _Byte

' ---- SAY dialogue box ----
Dim Shared sayActive, sayLine(1 To 200) As String, sayLines, sayPage, sayShown

' ---- UI ----
Dim Shared mx, my, mb1, click1, wasB1, wheel
Dim Shared toast As String, toastUntil As Double, showHelp, errTop
Dim Shared mnemList As String, kwList As String
kwList = " I [I] DT ST PAD PRESS K B "

' ---- Instruction table (opcode, mnemonic, operands) ----
Dim tk, tm As String, tp As String
For tk = 0 To 255: opIdx(tk) = 0: Next
Do
    Read tk, tm, tp
    If tk < 0 Then Exit Do
    nOps = nOps + 1
    opCode(nOps) = tk: opMn(nOps) = tm: opPat(nOps) = tp
    opIdx(tk) = nOps
Loop
Data 0,"NOP",""
Data 1,"CLS","C"
Data 2,"RET",""
Data 3,"JP","A"
Data 4,"CALL","A"
Data 5,"SE","R,B"
Data 6,"SNE","R,B"
Data 7,"SE","R,R"
Data 8,"SNE","R,R"
Data 9,"LD","R,B"
Data 10,"LD","R,R"
Data 11,"ADD","R,B"
Data 12,"ADD","R,R"
Data 13,"SUB","R,R"
Data 14,"SUBN","R,R"
Data 15,"OR","R,R"
Data 16,"AND","R,R"
Data 17,"XOR","R,R"
Data 18,"SHR","R"
Data 19,"SHL","R"
Data 20,"RND","R,B"
Data 21,"LD","I,A"
Data 22,"ADD","I,R"
Data 23,"LD","I,[I]"
Data 24,"LD","[I],R"
Data 25,"LD","R,[I]"
Data 26,"LD","B,R"
Data 27,"LD","R,DT"
Data 28,"LD","DT,R"
Data 29,"LD","ST,R"
Data 30,"TONE","R"
Data 31,"LD","R,PAD"
Data 32,"LD","R,PRESS"
Data 33,"LD","R,K"
Data 34,"SKP","R"
Data 35,"SKNP","R"
Data 36,"DRAW","R,R,C"
Data 37,"SPRT","R,R,C"
Data 38,"PSET","R,R,C"
Data 39,"SAY",""
Data 40,"PAL",""
Data 41,"VSYNC",""
Data 42,"JP","I"
Data 43,"CALL","I"
Data 44,"CLS",""
Data 45,"HALT",""
Data 46,"TUNE",""
Data -1,"",""
mnemList = " DB DW DS ORG EQU BYTE WORD "
For tk = 1 To nOps
    opLen(tk) = PatBytes(opPat(tk)) + 1
    If InStr(mnemList, " " + opMn(tk) + " ") = 0 Then mnemList = mnemList + opMn(tk) + " "
Next

' ---- Sample program ----
Dim Shared sampleLine(1 To 1000) As String, sampleCount
Dim sl As String
Do
    Read sl
    If sl = "~END~" Then Exit Do
    sampleCount = sampleCount + 1
    Do While InStr(sl, "`")
        Mid$(sl, InStr(sl, "`"), 1) = Chr$(34)
    Loop
    sampleLine(sampleCount) = sl
Loop
Data "; ============================================================"
Data ";  CHIPSY TALE ENGINE - a little Bitsy-style game engine"
Data "; ============================================================"
Data ";  Walk with the arrow keys (or WASD). Walk into a character"
Data ";  to talk to them. Walk onto an item to pick it up, onto an"
Data ";  exit to go somewhere else, onto an ending to finish."
Data ";"
Data ";  Everything about the game lives in the DATA section below"
Data ";  the engine: rooms, tiles, sprites, objects and dialogue."
Data ";  Change the data to make your own game - or let ChipsyStudio"
Data ";  write it for you."
Data ";"
Data ";  Registers the engine keeps:"
Data ";    VA, VB = player x, y (in tiles, 0-15)    VC = room number"
Data ";    V9     = items collected                 VD, VE = target x, y"
Data ";    V0-V8  = scratch"
Data "; ============================================================"
Data ""
Data "; object types (first byte of each 8-byte object)"
Data "O_NPC    EQU 1          ; talks:  sprite, dialogue"
Data "O_ITEM   EQU 2          ; picked up: sprite, dialogue, flag number"
Data "O_EXIT   EQU 3          ; walk onto: room, x, y"
Data "O_END    EQU 4          ; walk onto: dialogue, then the game ends"
Data "O_LOCK   EQU 5          ; blocks the way until you have N items"
Data ""
Data "start:"
Data "        LD   V9, 0"
Data "        CALL clear_flags"
Data "        LD   I, game"
Data "        LD   V2, [I]            ; V0 = start room, V1 = x, V2 = y"
Data "        LD   VC, V0"
Data "        LD   VA, V1"
Data "        LD   VB, V2"
Data "        CALL draw_room"
Data "        LD   I, game_title"
Data "        CALL say_ptr            ; show the title, if there is one"
Data ""
Data "; ---------------- main loop ----------------"
Data "main:"
Data "        VSYNC"
Data "        LD   V0, PRESS          ; buttons pressed since last time"
Data "        LD   VD, VA"
Data "        LD   VE, VB"
Data "        LD   V1, V0"
Data "        LD   V2, %00000001      ; up"
Data "        AND  V1, V2"
Data "        SE   V1, 0"
Data "        JP   go_up"
Data "        LD   V1, V0"
Data "        LD   V2, %00000010      ; down"
Data "        AND  V1, V2"
Data "        SE   V1, 0"
Data "        JP   go_down"
Data "        LD   V1, V0"
Data "        LD   V2, %00000100      ; left"
Data "        AND  V1, V2"
Data "        SE   V1, 0"
Data "        JP   go_left"
Data "        LD   V1, V0"
Data "        LD   V2, %00001000      ; right"
Data "        AND  V1, V2"
Data "        SE   V1, 0"
Data "        JP   go_right"
Data "        JP   main"
Data "go_up:    ADD  VE, $FF"
Data "          JP   try_move"
Data "go_down:  ADD  VE, 1"
Data "          JP   try_move"
Data "go_left:  ADD  VD, $FF"
Data "          JP   try_move"
Data "go_right: ADD  VD, 1"
Data ""
Data "try_move:"
Data "        LD   V1, 16             ; stay inside the room (0-15)"
Data "        LD   V2, VD"
Data "        SUB  V2, V1             ; VF = 1 if x >= 16 (or wrapped to 255)"
Data "        SE   VF, 0"
Data "        JP   main"
Data "        LD   V2, VE"
Data "        SUB  V2, V1"
Data "        SE   VF, 0"
Data "        JP   main"
Data "        CALL find_obj           ; anything standing there?"
Data "        SE   V8, 255"
Data "        JP   hit_obj"
Data "        CALL tile_at            ; V0 = tile number"
Data "        LD   I, solid"
Data "        ADD  I, V0"
Data "        LD   V0, [I]"
Data "        SE   V0, 0              ; solid tile: can't go there"
Data "        JP   main"
Data "step:   LD   VA, VD"
Data "        LD   VB, VE"
Data "        CALL draw_room"
Data "        JP   main"
Data ""
Data "; ---------------- objects ----------------"
Data "hit_obj:"
Data "        CALL obj_addr"
Data "        LD   V6, [I]            ; V0 type, V1 x, V2 y, V3 sprite, V4-V6 extra"
Data "        SNE  V0, O_NPC"
Data "        JP   h_npc"
Data "        SNE  V0, O_ITEM"
Data "        JP   h_item"
Data "        SNE  V0, O_EXIT"
Data "        JP   h_exit"
Data "        SNE  V0, O_END"
Data "        JP   h_end"
Data "        SNE  V0, O_LOCK"
Data "        JP   h_lock"
Data "        JP   main"
Data ""
Data "h_npc:  CALL obj_addr"
Data "        LD   V0, 4"
Data "        ADD  I, V0"
Data "        CALL say_ptr            ; I points at the dialogue pointer"
Data "        JP   main"
Data ""
Data "h_item: CALL obj_addr           ; mark it collected"
Data "        LD   V0, 7"
Data "        ADD  I, V0"
Data "        LD   V0, [I]            ; flag number"
Data "        LD   I, flags"
Data "        ADD  I, V0"
Data "        LD   V0, 1"
Data "        LD   [I], V0"
Data "        ADD  V9, 1"
Data "        LD   V0, 48"
Data "        TONE V0"
Data "        LD   V0, 6"
Data "        LD   ST, V0             ; ding"
Data "        LD   VA, VD             ; step onto its square"
Data "        LD   VB, VE"
Data "        CALL draw_room"
Data "        CALL obj_addr"
Data "        LD   V0, 4"
Data "        ADD  I, V0"
Data "        CALL say_ptr"
Data "        JP   main"
Data ""
Data "h_exit: LD   VC, V4             ; new room and position"
Data "        LD   VA, V5"
Data "        LD   VB, V6"
Data "        LD   V0, 30"
Data "        TONE V0"
Data "        LD   V0, 3"
Data "        LD   ST, V0"
Data "        CALL draw_room"
Data "        JP   main"
Data ""
Data "h_end:  LD   VA, VD"
Data "        LD   VB, VE"
Data "        CALL draw_room"
Data "        CALL obj_addr"
Data "        LD   V0, 4"
Data "        ADD  I, V0"
Data "        CALL say_ptr"
Data "        CLS  0"
Data "        LD   I, the_end"
Data "        SAY"
Data "        JP   start              ; play again"
Data ""
Data "h_lock: ; V4 = items needed, V5 V6 = dialogue when locked"
Data "        LD   V0, V9"
Data "        SUB  V0, V4             ; VF = 1 if items >= needed"
Data "        SE   VF, 1"
Data "        JP   h_locked"
Data "        CALL obj_addr           ; unlocked: it disappears for good"
Data "        LD   V0, 7"
Data "        ADD  I, V0"
Data "        LD   V0, [I]"
Data "        LD   I, flags"
Data "        ADD  I, V0"
Data "        LD   V0, 1"
Data "        LD   [I], V0"
Data "        LD   V0, 24"
Data "        TONE V0"
Data "        LD   V0, 10"
Data "        LD   ST, V0"
Data "        JP   step"
Data "h_locked:"
Data "        CALL obj_addr"
Data "        LD   V0, 5"
Data "        ADD  I, V0"
Data "        CALL say_ptr"
Data "        JP   main"
Data ""
Data "; I points at a 2-byte dialogue address. Show it unless it's 0."
Data "say_ptr:"
Data "        LD   V1, [I]"
Data "        LD   V2, V0"
Data "        OR   V2, V1"
Data "        SNE  V2, 0"
Data "        RET"
Data "        LD   I, [I]"
Data "        SAY"
Data "        RET"
Data ""
Data "; ---------------- lookups ----------------"
Data "; I = this room's record"
Data "room_ptr:"
Data "        LD   I, rooms"
Data "        ADD  I, VC"
Data "        ADD  I, VC"
Data "        LD   I, [I]"
Data "        RET"
Data ""
Data "; I = this room's object list (first byte = how many)"
Data "obj_list:"
Data "        CALL room_ptr"
Data "        LD   V0, 2"
Data "        ADD  I, V0"
Data "        LD   I, [I]"
Data "        RET"
Data ""
Data "; I = object number V8/8 in this room"
Data "obj_addr:"
Data "        CALL obj_list"
Data "        LD   V0, 1"
Data "        ADD  I, V0"
Data "        ADD  I, V8"
Data "        RET"
Data ""
Data "; Is there a live object at VD, VE?  V8 = its number * 8, or 255"
Data "find_obj:"
Data "        CALL obj_list"
Data "        LD   V0, [I]"
Data "        LD   V7, V0             ; V7 = objects left to check"
Data "        LD   V8, 0"
Data "fo_loop:"
Data "        SNE  V7, 0"
Data "        JP   fo_none"
Data "        CALL obj_addr"
Data "        LD   V3, [I]            ; V0 type, V1 x, V2 y, V3 sprite"
Data "        SE   V1, VD"
Data "        JP   fo_next"
Data "        SE   V2, VE"
Data "        JP   fo_next"
Data "        CALL gone               ; collected or unlocked already?"
Data "        SE   V0, 0"
Data "        JP   fo_next"
Data "        RET"
Data "fo_next:"
Data "        ADD  V8, 8"
Data "        ADD  V7, $FF"
Data "        JP   fo_loop"
Data "fo_none:"
Data "        LD   V8, 255"
Data "        RET"
Data ""
Data "; V0 = 1 if object V8 has been used up (its flag is set)"
Data "gone:"
Data "        CALL obj_addr"
Data "        LD   V0, [I]"
Data "        SE   V0, O_ITEM"
Data "        JP   g_lock"
Data "        JP   g_flag"
Data "g_lock: SE   V0, O_LOCK"
Data "        JP   g_no"
Data "g_flag: CALL obj_addr"
Data "        LD   V0, 7"
Data "        ADD  I, V0"
Data "        LD   V0, [I]"
Data "        LD   I, flags"
Data "        ADD  I, V0"
Data "        LD   V0, [I]"
Data "        RET"
Data "g_no:   LD   V0, 0"
Data "        RET"
Data ""
Data "; V0 = tile number at VD, VE"
Data "tile_at:"
Data "        CALL room_ptr"
Data "        LD   I, [I]             ; the map"
Data "        LD   V0, VE"
Data "        ADD  V0, V0"
Data "        ADD  V0, V0"
Data "        ADD  V0, V0"
Data "        ADD  V0, V0             ; y * 16"
Data "        ADD  V0, VD"
Data "        ADD  I, V0"
Data "        LD   V0, [I]"
Data "        RET"
Data ""
Data "; ---------------- drawing ----------------"
Data "draw_room:"
Data "        LD   I, keep8           ; remember V8 (which object we touched)"
Data "        LD   V0, V8"
Data "        LD   [I], V0"
Data "        CALL room_ptr"
Data "        LD   V1, [I]            ; V0, V1 = map address"
Data "        LD   I, curmap"
Data "        LD   [I], V1            ; keep it handy"
Data "        CALL room_ptr"
Data "        LD   V0, 4"
Data "        ADD  I, V0"
Data "        PAL                     ; this room's 3 colours"
Data "        CLS"
Data "        LD   V1, 0              ; x in pixels"
Data "        LD   V2, 0              ; y in pixels"
Data "        LD   V3, 0              ; square number 0-255"
Data "dr_loop:"
Data "        LD   I, curmap"
Data "        LD   I, [I]"
Data "        ADD  I, V3"
Data "        LD   V0, [I]            ; tile number"
Data "        SNE  V0, 0"
Data "        JP   dr_next            ; 0 = empty floor"
Data "        LD   I, tiles"
Data "        ADD  I, V0"
Data "        ADD  I, V0"
Data "        LD   I, [I]"
Data "        DRAW V1, V2, 1          ; tiles use colour 1"
Data "dr_next:"
Data "        ADD  V1, 8"
Data "        SE   V1, 128"
Data "        JP   dr_more"
Data "        LD   V1, 0"
Data "        ADD  V2, 8"
Data "dr_more:"
Data "        ADD  V3, 1"
Data "        SE   V3, 0"
Data "        JP   dr_loop"
Data ""
Data "        ; objects"
Data "        CALL obj_list"
Data "        LD   V0, [I]"
Data "        LD   V7, V0"
Data "        LD   V8, 0"
Data "do_loop:"
Data "        SNE  V7, 0"
Data "        JP   do_player"
Data "        CALL gone"
Data "        SE   V0, 0"
Data "        JP   do_next"
Data "        CALL obj_addr"
Data "        LD   V3, [I]            ; V1 x, V2 y, V3 sprite"
Data "        SNE  V3, 255            ; 255 = invisible"
Data "        JP   do_next"
Data "        ADD  V1, V1"
Data "        ADD  V1, V1"
Data "        ADD  V1, V1             ; x * 8"
Data "        ADD  V2, V2"
Data "        ADD  V2, V2"
Data "        ADD  V2, V2"
Data "        LD   I, sprites"
Data "        ADD  I, V3"
Data "        ADD  I, V3"
Data "        LD   I, [I]"
Data "        SPRT V1, V2, 2          ; sprites use colour 2"
Data "do_next:"
Data "        ADD  V8, 8"
Data "        ADD  V7, $FF"
Data "        JP   do_loop"
Data ""
Data "do_player:"
Data "        LD   I, sprites         ; sprite 0 is the player"
Data "        LD   I, [I]"
Data "        LD   V1, VA"
Data "        ADD  V1, V1"
Data "        ADD  V1, V1"
Data "        ADD  V1, V1"
Data "        LD   V2, VB"
Data "        ADD  V2, V2"
Data "        ADD  V2, V2"
Data "        ADD  V2, V2"
Data "        SPRT V1, V2, 2"
Data "        LD   I, keep8           ; give V8 back"
Data "        LD   V0, [I]"
Data "        LD   V8, V0"
Data "        RET"
Data ""
Data "clear_flags:"
Data "        LD   V0, 0"
Data "        LD   V1, 0"
Data "        LD   V2, 0"
Data "        LD   V3, 0"
Data "        LD   V4, 0"
Data "        LD   V5, 0"
Data "        LD   V6, 0"
Data "        LD   V7, 0"
Data "        LD   I, flags"
Data "        LD   V8, 8"
Data "        LD   V9, 8"
Data "cf_loop:"
Data "        LD   [I], V7            ; 8 bytes at a time"
Data "        ADD  I, V9"
Data "        ADD  V8, $FF"
Data "        SE   V8, 0"
Data "        JP   cf_loop"
Data "        LD   V9, 0"
Data "        RET"
Data ""
Data "; ---------------- RAM ----------------"
Data "flags:  DS   64                 ; one per item / lock that can be used up"
Data "curmap: DS   2"
Data "keep8:  DS   1"
Data "the_end: DB  `THE END`, 0"
Data ""
Data "; ============================================================"
Data ";  GAME DATA - `Lost Kitten`"
Data "; ============================================================"
Data ""
Data "game:       DB   0, 2, 12           ; start in room 0 at x 2, y 12"
Data "game_title: DW   title              ; shown at the start (DW 0 for none)"
Data ""
Data "title:  DB   `LOST KITTEN|`, `Pip the kitten has wandered off. Can you find her?`, 0"
Data ""
Data "; ---- rooms: DW map, DW objects, then 3 colours (R,G,B each) ----"
Data "rooms:  DW   room0, room1"
Data ""
Data "room0:  DW   map0, objs0"
Data "        DB   36, 74, 40             ; 0 background: deep green"
Data "        DB   150, 210, 110          ; 1 tiles: leafy green"
Data "        DB   250, 235, 190          ; 2 sprites: cream"
Data ""
Data "room1:  DW   map1, objs1"
Data "        DB   58, 44, 88             ; dusk purple"
Data "        DB   200, 165, 232          ; lilac"
Data "        DB   255, 222, 130          ; warm yellow"
Data ""
Data "; ---- objects: count, then 8 bytes each ----"
Data ";  type, x, y, sprite, then:"
Data ";   NPC  : dialogue (DW), -, -"
Data ";   ITEM : dialogue (DW), -, flag"
Data ";   EXIT : room, x, y, -"
Data ";   END  : dialogue (DW), -, -"
Data ";   LOCK : items needed, dialogue (DW), flag"
Data "objs0:  DB   4"
Data "        DB   O_NPC,  5, 4, 1"
Data "        DW   talk_mum"
Data "        DB   0, 0"
Data "        DB   O_ITEM, 12, 3, 2"
Data "        DW   got_key"
Data "        DB   0, 0                   ; flag 0"
Data "        DB   O_NPC,  9, 11, 6"
Data "        DW   talk_bird"
Data "        DB   0, 0"
Data "        DB   O_EXIT, 15, 8, 3, 1, 1, 8, 0   ; gate: to room 1 at 1, 8"
Data ""
Data "objs1:  DB   4"
Data "        DB   O_EXIT, 0, 8, 3, 0, 14, 8, 0   ; gate back to room 0 at 14, 8"
Data "        DB   O_LOCK, 10, 8, 4, 1"
Data "        DW   locked"
Data "        DB   1                      ; flag 1"
Data "        DB   O_END,  11, 5, 5"
Data "        DW   found_pip"
Data "        DB   0, 0"
Data "        DB   O_NPC,  3, 13, 6"
Data "        DW   talk_bird2"
Data "        DB   0, 0"
Data ""
Data "; ---- dialogue: | starts a new line ----"
Data "talk_mum:   DB   `Mum: Pip went next door, I think. Take the shed key - it's by the big tree!`, 0"
Data "got_key:    DB   `You found a little brass key.`, 0"
Data "talk_bird:  DB   `Tweet! The gate is over to the east.`, 0"
Data "talk_bird2: DB   `Tweet tweet! I heard a tiny meow from the shed.`, 0"
Data "locked:     DB   `The shed door is locked tight.`, 0"
Data "found_pip:  DB   `MEOW!|You found Pip curled up asleep in a flowerpot. Time to go home!`, 0"
Data ""
Data "; ---- maps: 16 x 16 tile numbers ----"
Data ";  0 floor  1 hedge  2 flower  3 tree  4 fence  5 grass  6 shed  7 path"
Data "map0:   DB   1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1"
Data "        DB   1,0,0,0,0,0,0,0,0,0,0,3,3,0,0,1"
Data "        DB   1,0,2,0,0,0,0,0,0,0,0,3,3,0,0,1"
Data "        DB   1,0,0,0,0,0,0,0,5,0,0,0,0,0,0,1"
Data "        DB   1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1"
Data "        DB   1,0,0,2,0,0,0,0,0,0,0,0,0,2,0,1"
Data "        DB   1,0,0,0,0,0,0,0,0,0,5,0,0,0,0,1"
Data "        DB   1,0,0,0,0,7,7,7,7,7,7,7,7,7,7,1"
Data "        DB   1,0,0,0,0,7,0,0,0,0,0,0,0,0,7,0"
Data "        DB   1,0,5,0,0,7,0,0,2,0,0,0,0,0,0,1"
Data "        DB   1,0,0,0,0,7,0,0,0,0,0,5,0,0,0,1"
Data "        DB   1,4,4,4,0,7,0,0,0,0,0,0,0,2,0,1"
Data "        DB   1,0,0,4,0,7,0,0,0,0,0,0,0,0,0,1"
Data "        DB   1,0,0,4,0,7,7,7,0,0,2,0,0,0,0,1"
Data "        DB   1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1"
Data "        DB   1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1"
Data ""
Data "map1:   DB   4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4"
Data "        DB   4,0,0,0,0,0,0,0,0,0,0,0,0,0,0,4"
Data "        DB   4,0,3,3,0,0,0,0,0,0,0,0,0,0,0,4"
Data "        DB   4,0,3,3,0,0,0,6,6,6,6,6,6,0,0,4"
Data "        DB   4,0,0,0,0,0,0,6,0,0,0,0,6,0,0,4"
Data "        DB   4,0,0,0,0,0,0,6,0,0,0,0,6,0,0,4"
Data "        DB   4,0,0,2,0,0,0,6,0,0,0,0,6,0,0,4"
Data "        DB   4,0,0,0,0,0,0,6,0,0,0,0,6,0,0,4"
Data "        DB   0,7,7,7,7,7,7,6,6,6,0,6,6,0,0,4"
Data "        DB   4,0,0,0,0,0,7,7,7,7,7,0,0,0,0,4"
Data "        DB   4,0,5,0,0,0,0,0,0,0,0,0,0,2,0,4"
Data "        DB   4,0,0,0,0,0,0,0,0,5,0,0,0,0,0,4"
Data "        DB   4,0,0,0,2,0,0,0,0,0,0,0,0,0,0,4"
Data "        DB   4,0,0,0,0,0,0,0,0,0,0,0,5,0,0,4"
Data "        DB   4,0,0,0,0,0,0,0,0,0,0,0,0,0,0,4"
Data "        DB   4,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4"
Data ""
Data "; ---- which tiles are solid (one byte per tile number) ----"
Data "solid:  DB   0, 1, 0, 1, 1, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0"
Data ""
Data "; ---- tile pictures: 8 x 8, # = coloured pixel ----"
Data "tiles:  DW   0, t_hedge, t_flower, t_tree, t_fence, t_grass, t_shed, t_path"
Data "t_hedge:  DB %.##..##., %########, %##.##.##, %########, %.######., %########, %##.##.##, %.##..##."
Data "t_flower: DB %........, %...#....,  %..#.#...,  %...#....,  %...#..#., %.#.#.#.., %..###...,  %........"
Data "t_tree:   DB %..####.., %.######., %########, %########, %.######., %...##..., %...##..., %..####.."
Data "t_fence:  DB %........, %#.#.#.#., %########, %#.#.#.#., %#.#.#.#., %########, %#.#.#.#., %#.#.#.#."
Data "t_grass:  DB %........, %........, %........, %.#...#.., %.#.#.#.., %..#.#.#., %........, %........"
Data "t_shed:   DB %########, %#......#, %########, %#......#, %########, %#......#, %########, %#......#"
Data "t_path:   DB %........, %.#......, %......#., %...#...., %........, %.....#.., %.#......, %........"
Data ""
Data "; ---- sprite pictures (sprite 0 is the player) ----"
Data "sprites:  DW s_player, s_mum, s_key, s_gate, s_door, s_kitten, s_bird"
Data "s_player: DB %..###..., %..###..., %...#...., %.#####.., %#.###.#., %..###..., %..#.#..., %.##.##.."
Data "s_mum:    DB %..###..., %.#####.., %..###..., %...#...., %.#####.., %#######., %.#####.., %..#.#..."
Data "s_key:    DB %........, %.##....., %#..#####, %#..#.#.#, %.##.....,  %........, %........, %........"
Data "s_gate:   DB %#.#.#.#., %#######., %#.....#., %#.....#., %#.....#., %#.....#., %#######., %#.#.#.#."
Data "s_door:   DB %########, %#......#, %#......#, %#....#.#, %#......#, %#......#, %#......#, %########"
Data "s_kitten: DB %........, %#...#..., %##.##..., %#####..#, %#.#.#..#, %######.#, %.#####.#, %.#...#.."
Data "s_bird:   DB %........, %..##...., %.#.##..., %..####.., %.######., %..####.., %...#.#.., %........"
Data "~END~"

Screen _NewImage(SW, SH, 32)
_ScreenMove _Middle
_AcceptFileDrop
emImg = _NewImage(128, 128, 32)
BuildFont

LoadSample

Dim k, f As String
Do
    ' ---- mouse ----
    wheel = 0
    Do While _MouseInput
        wheel = wheel + _MouseWheel
    Loop
    mx = _MouseX: my = _MouseY: mb1 = _MouseButton(1)
    click1 = (mb1 And Not wasB1): wasB1 = mb1

    If _TotalDroppedFiles > 0 Then
        f = _DroppedFile$
        _FinishDrop
        If LCase$(Right$(f, 4)) = ".csy" Then ImportRom f Else OpenSource f
    End If

    ' ---- keyboard: handle everything typed this frame ----
    Do
        k = _KeyHit
        If k = 0 Then Exit Do
        If k > 0 Then HandleKey k
    Loop

    If wheel <> 0 And Inside(0, EDY, EDW, EDH) Then
        topRow = topRow + wheel * 3
        ClampTop
    End If

    RunEmulator
    DrawAll
    _Display
    _Limit 60
Loop

' ============================================================
'  Small helpers
' ============================================================
Sub Toastit (t As String)
    toast = t: toastUntil = Timer + 3
End Sub

Function Inside (x, y, w, h)
    Inside = (mx >= x And mx < x + w And my >= y And my < y + h)
End Function

Function Btn (x, y, w, h, lbl As String, active)
    Dim hov
    hov = Inside(x, y, w, h)
    If active Then
        Line (x, y)-(x + w - 1, y + h - 1), _RGB32(200, 130, 40), BF
    ElseIf hov Then
        Line (x, y)-(x + w - 1, y + h - 1), _RGB32(70, 70, 88), BF
    Else
        Line (x, y)-(x + w - 1, y + h - 1), _RGB32(50, 50, 64), BF
    End If
    Color _RGB32(235, 235, 240)
    _PrintString (x + (w - _PrintWidth(lbl)) \ 2, y + (h - 16) \ 2), lbl
    Btn = (hov And click1)
End Function

Sub Txt (x, y, t As String, c As _Unsigned Long)
    Color c
    _PrintString (x, y), t
End Sub

Function H2$ (v)
    H2 = Right$("0" + Hex$(v And 255), 2)
End Function

Function H3$ (v)
    H3 = Right$("00" + Hex$(v And 4095), 3)
End Function

Function H4$ (v)
    H4 = Right$("000" + Hex$(v And 65535), 4)
End Function

Function ShortName$ (f As String)
    Dim p
    p = _InStrRev(f, "\")
    If _InStrRev(f, "/") > p Then p = _InStrRev(f, "/")
    ShortName = Mid$(f, p + 1)
End Function

Sub SetTitle
    Dim t As String
    If srcPath = "" Then t = "untitled" Else t = ShortName(srcPath)
    If dirty Then t = t + " *"
    _Title "ChipsyForge - " + t
End Sub

' ============================================================
'  Editor
' ============================================================
Sub ClampTop
    If topRow > nLines - ROWS + 1 Then topRow = nLines - ROWS + 1
    If topRow < 1 Then topRow = 1
End Sub

Sub EnsureVisible
    If cRow < 1 Then cRow = 1
    If cRow > nLines Then cRow = nLines
    If cCol < 0 Then cCol = 0
    If cCol > Len(srcL(cRow)) Then cCol = Len(srcL(cRow))
    If cRow < topRow Then topRow = cRow
    If cRow > topRow + ROWS - 1 Then topRow = cRow - ROWS + 1
    ClampTop
    If cCol < leftCol Then leftCol = cCol
    If cCol > leftCol + 76 Then leftCol = cCol - 76
End Sub

Sub Touch
    If Not dirty Then dirty = -1: SetTitle
End Sub

Sub InsertLineAt (idx, s As String)
    Dim i
    If nLines >= MAXL Then Toastit "Too many lines": Exit Sub
    For i = nLines To idx Step -1
        srcL(i + 1) = srcL(i): bp(i + 1) = bp(i)
    Next
    srcL(idx) = s: bp(idx) = 0
    nLines = nLines + 1
End Sub

Sub DeleteLineAt (idx)
    Dim i
    If nLines <= 1 Then srcL(1) = "": bp(1) = 0: Exit Sub
    For i = idx To nLines - 1
        srcL(i) = srcL(i + 1): bp(i) = bp(i + 1)
    Next
    srcL(nLines) = "": bp(nLines) = 0
    nLines = nLines - 1
End Sub

Sub InsertText (t As String)
    Dim s As String
    s = srcL(cRow)
    If cCol > Len(s) Then s = s + Space$(cCol - Len(s))
    srcL(cRow) = Left$(s, cCol) + t + Mid$(s, cCol + 1)
    cCol = cCol + Len(t)
    Touch
End Sub

Sub SplitLine
    Dim s As String, ind, rest As String
    s = srcL(cRow)
    ind = 0
    Do While ind < Len(s) And Mid$(s, ind + 1, 1) = " "
        ind = ind + 1
    Loop
    If ind > cCol Then ind = cCol
    rest = Mid$(s, cCol + 1)
    srcL(cRow) = Left$(s, cCol)
    InsertLineAt cRow + 1, Space$(ind) + LTrim$(rest)
    cRow = cRow + 1: cCol = ind
    Touch
End Sub

Sub PasteText (t As String)
    Dim i, c As String, piece As String, tail As String, first
    t = t + Chr$(10)
    first = -1
    tail = Mid$(srcL(cRow), cCol + 1)
    srcL(cRow) = Left$(srcL(cRow), cCol)
    For i = 1 To Len(t)
        c = Mid$(t, i, 1)
        If c = Chr$(10) Then
            If first Then
                srcL(cRow) = srcL(cRow) + piece
                first = 0
            Else
                cRow = cRow + 1
                InsertLineAt cRow, piece
            End If
            piece = ""
        ElseIf c = Chr$(9) Then
            piece = piece + "    "
        ElseIf c <> Chr$(13) Then
            piece = piece + c
        End If
    Next
    cCol = Len(srcL(cRow))
    srcL(cRow) = srcL(cRow) + tail
    Touch
End Sub

Function CtrlIs (k, letter As String)
    Dim ctrlDown
    ctrlDown = _KeyDown(100305) Or _KeyDown(100306)
    CtrlIs = 0
    If Not ctrlDown Then Exit Function
    If k = Asc(LCase$(letter)) Or k = Asc(UCase$(letter)) Or k = Asc(UCase$(letter)) - 64 Then CtrlIs = -1
End Function

Sub HandleKey (k)
    Dim s As String
    If showHelp Then
        If k <> 15104 Then showHelp = 0
        If k <> 15104 Then Exit Sub
    End If
    Select Case k
        Case 15104: showHelp = Not showHelp: Exit Sub ' F1
        Case 16128: StartRun: Exit Sub ' F5
        Case 16384 ' F6
            Assemble
            Exit Sub
        Case 16640: PauseContinue: Exit Sub ' F7
        Case 16896: StepOne: Exit Sub ' F8
        Case 27
            If eState = 1 Then eState = 2: Toastit "Paused - F7 continues, F8 steps"
            Exit Sub
    End Select
    If eState = 1 Then Exit Sub ' keyboard is the CHIP-8 keypad while running

    If CtrlIs(k, "s") Then SaveSource 0: Exit Sub
    If CtrlIs(k, "o") Then OpenDialog: Exit Sub
    If CtrlIs(k, "n") Then NewSource: Exit Sub
    If CtrlIs(k, "i") Then ImportDialog: Exit Sub
    If CtrlIs(k, "e") Then ExportRom: Exit Sub
    If CtrlIs(k, "c") Then _Clipboard$ = srcL(cRow): Toastit "Line copied": Exit Sub
    If CtrlIs(k, "x") Then
        _Clipboard$ = srcL(cRow) + Chr$(13) + Chr$(10)
        DeleteLineAt cRow: EnsureVisible: Touch
        Exit Sub
    End If
    If CtrlIs(k, "v") Then PasteText _Clipboard$: EnsureVisible: Exit Sub
    If CtrlIs(k, "d") Then InsertLineAt cRow + 1, srcL(cRow): cRow = cRow + 1: Touch: EnsureVisible: Exit Sub
    If (_KeyDown(100305) Or _KeyDown(100306)) And k < 128 Then Exit Sub

    Select Case k
        Case 8 ' Backspace
            If cCol > 0 Then
                s = srcL(cRow)
                srcL(cRow) = Left$(s, cCol - 1) + Mid$(s, cCol + 1)
                cCol = cCol - 1
            ElseIf cRow > 1 Then
                cCol = Len(srcL(cRow - 1))
                srcL(cRow - 1) = srcL(cRow - 1) + srcL(cRow)
                DeleteLineAt cRow
                cRow = cRow - 1
            End If
            Touch
        Case 21248 ' Delete
            s = srcL(cRow)
            If cCol < Len(s) Then
                srcL(cRow) = Left$(s, cCol) + Mid$(s, cCol + 2)
            ElseIf cRow < nLines Then
                srcL(cRow) = s + srcL(cRow + 1)
                DeleteLineAt cRow + 1
            End If
            Touch
        Case 13: SplitLine
        Case 9: InsertText Space$(4 - (cCol Mod 4))
        Case 18432: cRow = cRow - 1 ' Up
        Case 20480: cRow = cRow + 1 ' Down
        Case 19200 ' Left
            If cCol > 0 Then
                cCol = cCol - 1
            ElseIf cRow > 1 Then
                cRow = cRow - 1: cCol = Len(srcL(cRow))
            End If
        Case 19712 ' Right
            If cCol < Len(srcL(cRow)) Then
                cCol = cCol + 1
            ElseIf cRow < nLines Then
                cRow = cRow + 1: cCol = 0
            End If
        Case 18176: cCol = 0 ' Home
        Case 20224: cCol = Len(srcL(cRow)) ' End
        Case 18688: cRow = cRow - ROWS ' PgUp
        Case 20736: cRow = cRow + ROWS ' PgDn
        Case 32 To 126: InsertText Chr$(k)
    End Select
    EnsureVisible
End Sub

' ============================================================
'  Files
' ============================================================
Sub LoadSample
    Dim i
    nLines = 0
    For i = 1 To sampleCount
        nLines = nLines + 1: srcL(nLines) = sampleLine(i): bp(nLines) = 0
    Next
    If nLines = 0 Then nLines = 1: srcL(1) = ""
    cRow = 1: cCol = 0: topRow = 1: leftCol = 0
    srcPath = "": dirty = 0: SetTitle
    eState = 0
    Assemble
End Sub

Sub NewSource
    Dim i
    For i = 1 To nLines: srcL(i) = "": bp(i) = 0: Next
    nLines = 3
    srcL(1) = "; my Chipsy program"
    srcL(2) = "start:"
    srcL(3) = "        "
    cRow = 3: cCol = 8: topRow = 1: leftCol = 0
    srcPath = "": dirty = 0: SetTitle
    eState = 0
    Assemble
End Sub

Sub OpenDialog
    Dim f As String
    f = _OpenFileDialog$("Open Chipsy source", "", "*.c8y|*.asm|*.txt", "Chipsy source", 0)
    _KeyClear
    If f <> "" Then OpenSource f
End Sub

Sub OpenSource (f As String)
    Dim fh, s As String, i
    If Not _FileExists(f) Then Toastit "Can't find that file": Exit Sub
    For i = 1 To nLines: srcL(i) = "": bp(i) = 0: Next
    nLines = 0
    fh = FreeFile
    Open f For Input As #fh
    Do Until EOF(fh) Or nLines >= MAXL
        Line Input #fh, s
        nLines = nLines + 1
        Do While InStr(s, Chr$(9))
            i = InStr(s, Chr$(9))
            s = Left$(s, i - 1) + Space$(4 - ((i - 1) Mod 4)) + Mid$(s, i + 1)
        Loop
        srcL(nLines) = s
    Loop
    Close #fh
    If nLines = 0 Then nLines = 1: srcL(1) = ""
    cRow = 1: cCol = 0: topRow = 1: leftCol = 0
    srcPath = f: dirty = 0: SetTitle
    eState = 0
    Assemble
    Toastit "Opened " + ShortName(f)
End Sub

Sub SaveSource (askName)
    Dim f As String, fh, i
    f = srcPath
    If f = "" Or askName Then
        f = _SaveFileDialog$("Save Chipsy source", "program.c8y", "*.c8y|*.asm|*.txt", "Chipsy source")
        _KeyClear
        If f = "" Then Exit Sub
        If InStr(ShortName(f), ".") = 0 Then f = f + ".c8y"
    End If
    fh = FreeFile
    Open f For Output As #fh
    For i = 1 To nLines: Print #fh, RTrim$(srcL(i)): Next
    Close #fh
    srcPath = f: dirty = 0: SetTitle
    Toastit "Saved " + ShortName(f)
End Sub

Sub ExportRom
    Dim f As String, fh, i, s As String
    Assemble
    If Not asmOK Then Toastit "Fix the errors first": Exit Sub
    If romEnd <= 0 Then Toastit "Nothing to export yet": Exit Sub
    f = _SaveFileDialog$("Export Chipsy ROM", "game.csy", "*.csy", "Chipsy ROMs")
    _KeyClear
    If f = "" Then Exit Sub
    If LCase$(Right$(f, 4)) <> ".csy" Then f = f + ".csy"
    s = Space$(romEnd)
    For i = 0 To romEnd - 1: Mid$(s, i + 1, 1) = Chr$(rom(i)): Next
    If _FileExists(f) Then Kill f
    fh = FreeFile
    Open f For Binary As #fh
    Put #fh, 1, s
    Close #fh
    Toastit "Exported" + Str$(romEnd) + " bytes to " + ShortName(f)
End Sub

Sub ImportDialog
    Dim f As String
    f = _OpenFileDialog$("Import (disassemble) a Chipsy ROM", "", "*.csy|*.bin", "Chipsy ROMs", 0)
    _KeyClear
    If f <> "" Then ImportRom f
End Sub

' ============================================================
'  Disassembler
' ============================================================
' Number of operands in a pattern like "R,R,C"
Function PatCount (p As String)
    Dim i, n
    If p = "" Then PatCount = 0: Exit Function
    n = 1
    For i = 1 To Len(p)
        If Mid$(p, i, 1) = "," Then n = n + 1
    Next
    PatCount = n
End Function

Function PatPart$ (p As String, j)
    Dim i, n, cur As String, c As String
    n = 1
    For i = 1 To Len(p)
        c = Mid$(p, i, 1)
        If c = "," Then
            If n = j Then PatPart = cur: Exit Function
            n = n + 1: cur = ""
        Else
            cur = cur + c
        End If
    Next
    If n = j Then PatPart = cur Else PatPart = ""
End Function

' Operand bytes needed by a pattern
Function PatBytes (p As String)
    Dim j, n, t As String
    n = 0
    For j = 1 To PatCount(p)
        t = PatPart(p, j)
        If t = "R" Or t = "B" Or t = "C" Then n = n + 1
        If t = "A" Then n = n + 2
    Next
    PatBytes = n
End Function

' Disassemble the instruction at a (code is in rom(), n bytes long).
' ln returns its length. lbl() marks addresses that have labels.
Function Disasm$ (a, n, lbl() As _Byte, ln)
    Dim op, k, j, np, p, t As String, r As String, v, b
    op = rom(a And 65535)
    k = opIdx(op)
    ln = 1
    Disasm = "DB   $" + H2(op)
    If k = 0 Then Exit Function
    If a + opLen(k) > n Then Exit Function
    np = PatCount(opPat(k))
    p = a + 1
    r = ""
    For j = 1 To np
        t = PatPart(opPat(k), j)
        If j > 1 Then r = r + ", "
        Select Case t
            Case "R"
                b = rom(p): p = p + 1
                If b > 15 Then Exit Function
                r = r + "V" + Hex$(b)
            Case "B"
                r = r + "$" + H2(rom(p)): p = p + 1
            Case "C"
                b = rom(p): p = p + 1
                If b > 2 Then Exit Function
                r = r + LTrim$(Str$(b))
            Case "A"
                v = rom(p) * 256 + rom(p + 1): p = p + 2
                If lbl(v) Then r = r + "L" + H4(v) Else r = r + "$" + H4(v)
            Case Else
                r = r + t
        End Select
    Next
    ln = p - a
    t = opMn(k)
    If Len(t) < 5 Then t = t + Space$(5 - Len(t))
    Disasm = RTrim$(t + " " + r)
End Function

Sub ImportRom (f As String)
    Dim fh, n, s As String, a, i, ln, k, j, ofs, v, t As String, dtx As String
    Dim lbl(65535) As _Byte, isStart(65535) As _Byte
    If Not _FileExists(f) Then Toastit "Can't find that file": Exit Sub
    fh = FreeFile
    Open f For Binary As #fh
    n = LOF(fh)
    If n = 0 Or n > 65536 Then Close #fh: Toastit "That isn't a Chipsy ROM (wrong size)": Exit Sub
    s = Space$(n)
    Get #fh, 1, s
    Close #fh
    For i = 0 To 65535: rom(i) = 0: Next
    For i = 1 To n: rom(i - 1) = Asc(s, i): Next

    ' pass 1: where does each instruction start?
    a = 0
    Do While a < n
        isStart(a) = -1
        dtx = Disasm(a, n, lbl(), ln)
        a = a + ln
    Loop
    ' pass 2: label every address operand that points at an instruction
    a = 0
    Do While a < n
        dtx = Disasm(a, n, lbl(), ln)
        k = opIdx(rom(a))
        If k > 0 And ln > 1 Then
            ofs = 1
            For j = 1 To PatCount(opPat(k))
                t = PatPart(opPat(k), j)
                If t = "A" Then
                    v = rom(a + ofs) * 256 + rom(a + ofs + 1)
                    If isStart(v) Then lbl(v) = -1
                    ofs = ofs + 2
                ElseIf t = "R" Or t = "B" Or t = "C" Then
                    ofs = ofs + 1
                End If
            Next
        End If
        a = a + ln
    Loop

    For i = 1 To nLines: srcL(i) = "": bp(i) = 0: Next
    nLines = 0
    AddL "; Disassembled from " + ShortName(f) + " by ChipsyForge"
    AddL "; Pictures, maps and text show up as odd instructions or DB lines -"
    AddL "; that's normal, the bytes are still exactly the same."
    AddL ""
    a = 0
    Do While a < n
        If lbl(a) Then AddL "L" + H4(a) + ":"
        dtx = Disasm(a, n, lbl(), ln)
        AddL "        " + dtx
        a = a + ln
    Loop
    If nLines = 0 Then nLines = 1
    cRow = 1: cCol = 0: topRow = 1: leftCol = 0
    srcPath = "": dirty = -1: SetTitle
    eState = 0
    Assemble
    Toastit "Disassembled" + Str$(n) + " bytes"
End Sub

Sub AddL (s As String)
    If nLines < MAXL Then nLines = nLines + 1: srcL(nLines) = s: bp(nLines) = 0
End Sub

' ============================================================
'  Assembler
' ============================================================
Sub AsmErr (m As String)
    If asmPass <> 2 Then Exit Sub
    If errCount > 0 Then
        If errLine(errCount) = curLine Then Exit Sub ' one error per line is plenty
    End If
    If errCount < 300 Then
        errCount = errCount + 1
        errLine(errCount) = curLine: errMsg(errCount) = m
    End If
End Sub

Function Clean$ (s As String)
    Dim i, r As String, c As String
    For i = 1 To Len(s)
        c = Mid$(s, i, 1)
        If c <> " " Then r = r + c
    Next
    Clean = UCase$(r)
End Function

Function IsReg (s As String)
    Dim t As String
    t = Clean(s)
    IsReg = -1
    If Len(t) = 2 And Left$(t, 1) = "V" Then IsReg = InStr("0123456789ABCDEF", Right$(t, 1)) - 1
End Function

Function FindSym (nm As String)
    Dim i
    FindSym = 0
    For i = 1 To symCount
        If symName(i) = nm Then FindSym = i: Exit Function
    Next
End Function

Function IsKW (a As String)
    IsKW = 0
    If a = "" Then Exit Function
    If InStr(kwList, " " + a + " ") > 0 Then IsKW = -1
End Function

Function GoodName (nm As String)
    Dim i, c As String
    GoodName = 0
    If nm = "" Then Exit Function
    c = Left$(nm, 1)
    If Not ((c >= "A" And c <= "Z") Or c = "_" Or c = ".") Then Exit Function
    For i = 2 To Len(nm)
        c = Mid$(nm, i, 1)
        If Not ((c >= "A" And c <= "Z") Or (c >= "0" And c <= "9") Or c = "_" Or c = ".") Then Exit Function
    Next
    If IsReg(nm) >= 0 Then Exit Function
    If IsKW(nm) Then Exit Function
    If InStr(mnemList, " " + nm + " ") > 0 Then Exit Function
    GoodName = -1
End Function

Sub DefineSym (nm As String, v)
    Dim i
    If Not GoodName(nm) Then AsmErr "'" + nm + "' can't be used as a name": Exit Sub
    i = FindSym(nm)
    If i = 0 Then
        If symCount < 3000 Then symCount = symCount + 1: symName(symCount) = nm: symVal(symCount) = v: symLine(symCount) = curLine
    ElseIf symLine(i) <> curLine Then
        AsmErr "'" + nm + "' is already defined on line" + Str$(symLine(i))
    Else
        symVal(i) = v
    End If
End Sub

' Value of one number or name
Function TermVal (t As String)
    Dim i, c As String, v As _Integer64, digits As String, nb, d, s
    TermVal = 0
    c = Left$(t, 1)
    If (c >= "0" And c <= "9") Or c = "$" Or c = "#" Or c = "%" Then
        If Left$(t, 2) = "0X" Then
            nb = 16: digits = Mid$(t, 3)
        ElseIf Left$(t, 2) = "0B" Then
            nb = 2: digits = Mid$(t, 3)
        ElseIf c = "$" Or c = "#" Then
            nb = 16: digits = Mid$(t, 2)
        ElseIf c = "%" Then
            nb = 2: digits = Mid$(t, 2)
        Else
            nb = 10: digits = t
        End If
        If digits = "" Then evalErr = "bad number '" + t + "'": Exit Function
        v = 0
        For i = 1 To Len(digits)
            c = Mid$(digits, i, 1)
            If nb = 2 And c = "." Then c = "0"
            If nb = 2 And c = "#" Then c = "1"
            d = InStr("0123456789ABCDEF", c) - 1
            If d < 0 Or d >= nb Then evalErr = "bad number '" + t + "'": Exit Function
            v = v * nb + d
            If v > 65535 Then evalErr = "number too big '" + t + "'": Exit Function
        Next
        TermVal = v
        Exit Function
    End If
    s = FindSym(t)
    If s = 0 Then
        If GoodName(t) Then evalErr = "unknown name '" + t + "'" Else evalErr = "can't understand '" + t + "'"
        Exit Function
    End If
    TermVal = symVal(s)
End Function

' Numbers and names joined with + and -
Function EvalExpr (e As String)
    Dim t As String, i, c As String, sgn1, total, term As String
    t = UCase$(LTrim$(RTrim$(e)))
    EvalExpr = 0
    If t = "" Then evalErr = "missing value": Exit Function
    sgn1 = 1: total = 0: term = ""
    For i = 1 To Len(t) + 1
        If i > Len(t) Then c = "~" Else c = Mid$(t, i, 1)
        If c = "+" Or c = "-" Or c = "~" Then
            term = LTrim$(RTrim$(term))
            If term = "" Then
                If c = "~" Then evalErr = "missing value": Exit Function
                If c = "-" Then sgn1 = -sgn1
            Else
                total = total + sgn1 * TermVal(term)
                If evalErr <> "" Then Exit Function
                If c = "-" Then sgn1 = -1 Else sgn1 = 1
                term = ""
            End If
        Else
            term = term + c
        End If
    Next
    EvalExpr = total
End Function

Function ArgVal (n)
    ArgVal = 0
    If n > pArgN Then AsmErr "missing operand": Exit Function
    evalErr = ""
    ArgVal = EvalExpr(pArg(n))
    If evalErr <> "" Then AsmErr evalErr
End Function

Function AddrArg (n)
    Dim v
    v = ArgVal(n)
    If v < 0 Or v > 65535 Then AsmErr "address must be 0-65535 ($0000-$FFFF)": v = 0
    AddrArg = v
End Function

Sub NeedArgs (n)
    If pArgN <> n Then
        If n = 0 Then AsmErr pOp + " doesn't take operands" Else AsmErr pOp + " needs" + Str$(n) + " operand(s)"
    End If
End Sub

' Split a line into label, op and operands
Sub ParseLine (s0 As String)
    Dim s As String, i, c As String, inQ, p, tok1 As String, rest As String, tok2 As String, cur As String
    pLabel = "": pOp = "": pArgN = 0
    s = s0
    inQ = 0
    For i = 1 To Len(s)
        c = Mid$(s, i, 1)
        If c = Chr$(34) Then inQ = Not inQ
        If c = Chr$(9) Then Mid$(s, i, 1) = " "
        If c = ";" And Not inQ Then s = Left$(s, i - 1): Exit For
    Next
    s = LTrim$(RTrim$(s))
    If s = "" Then Exit Sub

    p = InStr(s, " ")
    If p Then tok1 = Left$(s, p - 1): rest = LTrim$(Mid$(s, p + 1)) Else tok1 = s: rest = ""
    If Right$(tok1, 1) = ":" Then
        pLabel = UCase$(Left$(tok1, Len(tok1) - 1))
        s = rest
        If s = "" Then Exit Sub
    Else
        p = InStr(rest, " ")
        If p Then tok2 = Left$(rest, p - 1) Else tok2 = rest
        If UCase$(tok2) = "EQU" Or tok2 = "=" Then
            pLabel = UCase$(tok1): pOp = "EQU"
            If p Then pArg(1) = LTrim$(Mid$(rest, p + 1)) Else pArg(1) = ""
            If pArg(1) <> "" Then pArgN = 1
            Exit Sub
        End If
    End If

    p = InStr(s, " ")
    If p Then pOp = UCase$(Left$(s, p - 1)): rest = LTrim$(Mid$(s, p + 1)) Else pOp = UCase$(s): rest = ""
    If rest = "" Then Exit Sub
    cur = "": inQ = 0
    For i = 1 To Len(rest) + 1
        If i > Len(rest) Then c = "," Else c = Mid$(rest, i, 1)
        If c = Chr$(34) Then inQ = Not inQ
        If c = "," And Not inQ Then
            If pArgN < 64 Then pArgN = pArgN + 1: pArg(pArgN) = LTrim$(RTrim$(cur))
            cur = ""
        Else
            cur = cur + c
        End If
    Next
End Sub

Sub EmitB (v)
    If asmPass = 2 Then
        If curPC <= 65535 Then
            rom(curPC) = v And 255
        ElseIf Not tooBig Then
            tooBig = -1: AsmErr "program is too big - memory ends at $FFFF"
        End If
    End If
    curPC = curPC + 1
    lineSize(curLine) = lineSize(curLine) + 1
    If curPC > maxPC Then maxPC = curPC
End Sub

' Find the table entry whose operands fit this line (0 = none)
Function MatchOp
    Dim k, j, named, ok, np, a As String, p As String
    MatchOp = 0
    named = 0
    For k = 1 To nOps
        If opMn(k) = pOp Then
            named = -1
            np = PatCount(opPat(k))
            If np = pArgN Then
                ok = -1
                For j = 1 To np
                    p = PatPart(opPat(k), j)
                    a = Clean(pArg(j))
                    If p = "R" Then
                        If IsReg(a) < 0 Then ok = 0
                    ElseIf p = "B" Or p = "A" Or p = "C" Then
                        If IsReg(a) >= 0 Or IsKW(a) Then ok = 0
                    Else
                        If a <> p Then ok = 0
                    End If
                Next
                If ok Then MatchOp = k: Exit Function
            End If
        End If
    Next
    If named Then AsmErr "wrong operands for " + pOp Else AsmErr "unknown instruction '" + pOp + "'"
End Function

Sub EmitOp (k)
    Dim j, np, p As String, v
    EmitB opCode(k)
    np = PatCount(opPat(k))
    For j = 1 To np
        p = PatPart(opPat(k), j)
        Select Case p
            Case "R"
                EmitB IsReg(pArg(j))
            Case "B"
                v = ArgVal(j)
                If v < -128 Or v > 255 Then AsmErr "value must be 0-255": v = 0
                EmitB (v And 255)
            Case "C"
                v = ArgVal(j)
                If v < 0 Or v > 2 Then AsmErr "colour must be 0, 1 or 2": v = 0
                EmitB v
            Case "A"
                v = ArgVal(j)
                If v < 0 Or v > 65535 Then AsmErr "address must be 0-65535 ($0000-$FFFF)": v = 0
                EmitB ((v \ 256) And 255)
                EmitB (v And 255)
        End Select
    Next
End Sub

Sub Assemble
    Dim i, v, n, s As String, j, k
    errCount = 0: symCount = 0
    For asmPass = 1 To 2
        For i = 0 To 65535: rom(i) = 0: addrLine(i) = 0: Next
        curPC = 0: maxPC = 0: tooBig = 0
        For curLine = 1 To nLines
            ParseLine srcL(curLine)
            lineAddr(curLine) = curPC: lineSize(curLine) = 0
            If pLabel <> "" And pOp <> "EQU" Then DefineSym pLabel, curPC
            Select Case pOp
                Case ""
                Case "EQU"
                    If pLabel = "" Then
                        AsmErr "EQU needs a name, like  SPEED EQU 3"
                    Else
                        evalErr = ""
                        v = EvalExpr(pArg(1))
                        If evalErr <> "" Then AsmErr evalErr
                        DefineSym pLabel, v
                    End If
                Case "ORG"
                    NeedArgs 1
                    v = AddrArg(1)
                    If v < curPC Then
                        AsmErr "ORG can't go backwards (already at $" + H4(curPC) + ")"
                    Else
                        Do While curPC < v
                            EmitB 0
                        Loop
                    End If
                Case "DB", "BYTE"
                    If pArgN = 0 Then AsmErr "DB needs at least one value"
                    For i = 1 To pArgN
                        s = pArg(i)
                        If Left$(s, 1) = Chr$(34) And Right$(s, 1) = Chr$(34) And Len(s) >= 2 Then
                            For j = 2 To Len(s) - 1: EmitB Asc(s, j): Next
                        Else
                            v = ArgVal(i)
                            If v < -128 Or v > 255 Then AsmErr "value must be 0-255": v = 0
                            EmitB (v And 255)
                        End If
                    Next
                Case "DW", "WORD"
                    If pArgN = 0 Then AsmErr "DW needs at least one value"
                    For i = 1 To pArgN
                        v = ArgVal(i)
                        If v < -32768 Or v > 65535 Then AsmErr "DW value must be 0-65535"
                        v = v And 65535
                        EmitB ((v \ 256) And 255)
                        EmitB (v And 255)
                    Next
                Case "DS"
                    NeedArgs 1
                    n = ArgVal(1)
                    If n < 0 Or n > 65536 Then AsmErr "DS count must be 0-65536": n = 0
                    For i = 1 To n: EmitB 0: Next
                Case Else
                    k = MatchOp
                    If k > 0 Then
                        If asmPass = 2 And curPC <= 65535 Then addrLine(curPC) = curLine
                        EmitOp k
                    End If
            End Select
        Next
    Next
    romEnd = maxPC
    asmOK = (errCount = 0)
    If asmOK Then
        outText = "Assembled OK:" + Str$(romEnd) + " bytes ($0000-$" + H4(romEnd - 1) + "), " + LTrim$(Str$(symCount)) + " labels"
        If romEnd = 0 Then outText = "Assembled OK: no code yet"
    Else
        outText = LTrim$(Str$(errCount)) + " error(s) - click one to jump to it"
    End If
    errTop = 1
End Sub

' ============================================================
'  Emulator
' ============================================================
Sub StartRun
    Dim i
    Assemble
    If Not asmOK Then Toastit "Fix the errors first": Exit Sub
    For i = 0 To 65535: em(i) = rom(i): Next
    For i = 0 To 15: eV(i) = 0: Next
    epc = 0: eI = 0: esp = 0: eDT = 0: eST = 0: eTone = 36: musOn = 0
    pad = 0: latch = 0: prevPad = 0: eWait = 0: sayActive = 0
    randSeed = 12345
    palR(0) = 0: palG(0) = 0: palB(0) = 0
    palR(1) = 255: palG(1) = 255: palB(1) = 255
    palR(2) = 255: palG(2) = 80: palB(2) = 80
    EmClear 0
    eState = 1: skipBP = -1
    Toastit "Running - arrows/WASD, Z = A, X = B. Esc pauses."
End Sub

Sub StepOne
    Dim r
    If eState = 0 Then
        StartRun
        eState = 2
        Exit Sub
    End If
    eState = 2
    If Not eWait And Not sayActive Then r = EmStep
    ShowPC
End Sub

' scroll the editor to the line being executed
Sub PauseContinue
    If eState = 1 Then
        eState = 2: Toastit "Paused - F7 continues, F8 steps"
    ElseIf eState = 2 Then
        eState = 1: skipBP = -1
    Else
        StartRun
    End If
End Sub

Sub ShowPC
    Dim l
    l = addrLine(epc And 65535)
    If l > 0 Then
        If l < topRow Or l > topRow + ROWS - 1 Then topRow = l - ROWS \ 2: ClampTop
    End If
End Sub

' The music chip, once a frame: start the next note of the tune when
' this one is over. Notes are pitch, frames pairs; 254 = rest, 255 = end.
' Each note sounds for its frames less one, so repeated notes are heard.
Sub MusicTick
    Dim p
    If Not musOn Then Exit Sub
    If musLeft <= 0 Then
        p = em(musPtr And 65535)
        If p = 255 Then musOn = 0: Exit Sub
        musLeft = em((musPtr + 1) And 65535)
        If musLeft < 1 Then musLeft = 1
        musPtr = (musPtr + 2) And 65535
        If p = 254 Then
            eST = 0
        Else
            eTone = p: eST = musLeft - 1
        End If
    End If
    musLeft = musLeft - 1
End Sub

Sub EmClear (c)
    Dim i
    For i = 0 To 16383: fb(i) = c: Next
End Sub

Sub RunEmulator
    Dim c, l, s As Single, n, rate, r, freq As Single
    If eState = 0 Then Exit Sub
    ' ---- the button pad ----
    pad = 0
    If eState = 1 Then
        If _KeyDown(18432) Or _KeyDown(119) Or _KeyDown(87) Then pad = pad Or 1
        If _KeyDown(20480) Or _KeyDown(115) Or _KeyDown(83) Then pad = pad Or 2
        If _KeyDown(19200) Or _KeyDown(97) Or _KeyDown(65) Then pad = pad Or 4
        If _KeyDown(19712) Or _KeyDown(100) Or _KeyDown(68) Then pad = pad Or 8
        If _KeyDown(122) Or _KeyDown(90) Or _KeyDown(32) Or _KeyDown(13) Then pad = pad Or 16
        If _KeyDown(120) Or _KeyDown(88) Or _KeyDown(100304) Or _KeyDown(100303) Then pad = pad Or 32
    End If
    latch = latch Or (pad And Not prevPad)
    prevPad = pad
    If eState <> 1 Then Exit Sub

    If sayActive Then
        SayUpdate
    ElseIf eWait Then
        If latch Then
            For c = 0 To 5
                If latch And _ShL(1, c) Then eV(eWaitX) = c: Exit For
            Next
            latch = 0: eWait = 0
        End If
    Else
        For c = 1 To BUDGET
            l = addrLine(epc And 65535)
            If l > 0 And Not skipBP Then
                If bp(l) Then eState = 2: ShowPC: Toastit "Breakpoint on line" + Str$(l): Exit For
            End If
            skipBP = 0
            r = EmStep
            If r Or sayActive Or eWait Or eState <> 1 Then Exit For
        Next
    End If

    MusicTick
    If eDT > 0 Then eDT = eDT - 1
    If eST > 0 Then
        eST = eST - 1
        rate = _SndRate
        freq = 55 * 2 ^ (eTone / 12)
        Do While _SndRawLen < .05
            For n = 1 To 128
                phase = phase + freq / rate
                If phase >= 1 Then phase = phase - 1
                If phase < .5 Then s = .12 Else s = -.12
                _SndRaw s
            Next
        Loop
    End If
End Sub

Sub EmFault (m As String, at)
    eState = 2
    epc = at
    Toastit m + " at $" + H4(at) + " - paused"
End Sub

Function RdB
    RdB = em(epc)
    epc = (epc + 1) And 65535
End Function

Function ERnd
    randSeed = (randSeed * 1103515245 + 12345) And &H7FFFFFFF
    ERnd = (randSeed \ 65536) And 255
End Function

' skip the whole next instruction, whatever its length
Sub ESkip
    Dim k, n
    k = opIdx(em(epc))
    n = 1
    If k > 0 Then n = opLen(k)
    epc = (epc + n) And 65535
End Sub

Sub EBlit (x0, y0, c, opaque)
    Dim r, k, b, x, y
    For r = 0 To 7
        b = em((eI + r) And 65535)
        y = y0 + r
        If y >= 128 Then Exit For
        For k = 0 To 7
            x = x0 + k
            If x >= 128 Then Exit For
            If b And _ShR(128, k) Then
                fb(y * 128 + x) = c
            ElseIf opaque Then
                fb(y * 128 + x) = 0
            End If
        Next
    Next
End Sub

' One instruction. Returns -1 when the frame should end.
Function EmStep
    Dim st, op, x, y, k, a, c, f, r, i, v, down
    EmStep = 0
    st = epc
    op = RdB
    Select Case op
        Case &H0
        Case &H1: c = RdB: EmClear c Mod 3
        Case &H2C: EmClear 0
        Case &H2
            If esp = 0 Then EmFault "RET with nothing to return to", st: EmStep = -1: Exit Function
            esp = esp - 1: epc = eStack(esp)
        Case &H3, &H4
            a = RdB * 256: a = a + RdB
            If op = &H4 Then
                If esp >= 64 Then EmFault "Stack overflow (too many CALLs)", st: EmStep = -1: Exit Function
                eStack(esp) = epc: esp = esp + 1
            End If
            epc = a
        Case &H5, &H6
            x = RdB And 15: k = RdB
            If (eV(x) = k) = (op = &H5) Then ESkip
        Case &H7, &H8
            x = RdB And 15: y = RdB And 15
            If (eV(x) = eV(y)) = (op = &H7) Then ESkip
        Case &H9: x = RdB And 15: eV(x) = RdB
        Case &HA: x = RdB And 15: eV(x) = eV(RdB And 15)
        Case &HB: x = RdB And 15: eV(x) = (eV(x) + RdB) And 255
        Case &HC To &H11
            x = RdB And 15: y = RdB And 15
            Select Case op
                Case &HC: r = eV(x) + eV(y): eV(x) = r And 255: eV(15) = r \ 256
                Case &HD
                    f = 0: If eV(x) >= eV(y) Then f = 1
                    eV(x) = (eV(x) - eV(y)) And 255: eV(15) = f
                Case &HE
                    f = 0: If eV(y) >= eV(x) Then f = 1
                    eV(x) = (eV(y) - eV(x)) And 255: eV(15) = f
                Case &HF: eV(x) = eV(x) Or eV(y)
                Case &H10: eV(x) = eV(x) And eV(y)
                Case &H11: eV(x) = eV(x) Xor eV(y)
            End Select
        Case &H12: x = RdB And 15: f = eV(x) And 1: eV(x) = eV(x) \ 2: eV(15) = f
        Case &H13: x = RdB And 15: f = eV(x) \ 128: eV(x) = (eV(x) * 2) And 255: eV(15) = f
        Case &H14: x = RdB And 15: eV(x) = ERnd And RdB
        Case &H15: a = RdB * 256: a = a + RdB: eI = a
        Case &H16: x = RdB And 15: eI = (eI + eV(x)) And 65535
        Case &H17: eI = em(eI) * 256 + em((eI + 1) And 65535)
        Case &H18
            x = RdB And 15
            For i = 0 To x: em((eI + i) And 65535) = eV(i): Next
        Case &H19
            x = RdB And 15
            For i = 0 To x: eV(i) = em((eI + i) And 65535): Next
        Case &H1A
            x = RdB And 15: v = eV(x)
            em(eI) = v \ 100: em((eI + 1) And 65535) = (v \ 10) Mod 10: em((eI + 2) And 65535) = v Mod 10
        Case &H1B: x = RdB And 15: eV(x) = eDT
        Case &H1C: x = RdB And 15: eDT = eV(x)
        Case &H1D: x = RdB And 15: eST = eV(x)
        Case &H1E: x = RdB And 15: eTone = eV(x)
        Case &H1F: x = RdB And 15: eV(x) = pad
        Case &H20: x = RdB And 15: eV(x) = latch: latch = 0
        Case &H21: x = RdB And 15: latch = 0: eWait = -1: eWaitX = x
        Case &H22, &H23
            x = RdB And 15
            down = 0
            If eV(x) < 6 Then down = ((pad And _ShL(1, eV(x))) <> 0)
            If down = (op = &H22) Then ESkip
        Case &H24, &H25, &H26
            x = RdB And 15: y = RdB And 15: c = RdB Mod 3
            If op = &H26 Then
                If eV(x) < 128 And eV(y) < 128 Then fb(eV(y) * 128 + eV(x)) = c
            Else
                EBlit eV(x), eV(y), c, (op = &H24)
            End If
        Case &H27: SayStart eI
        Case &H28
            For i = 0 To 2
                palR(i) = em((eI + i * 3) And 65535)
                palG(i) = em((eI + i * 3 + 1) And 65535)
                palB(i) = em((eI + i * 3 + 2) And 65535)
            Next
        Case &H29: EmStep = -1
        Case &H2A: epc = eI
        Case &H2B
            If esp >= 64 Then EmFault "Stack overflow (too many CALLs)", st: EmStep = -1: Exit Function
            eStack(esp) = epc: esp = esp + 1: epc = eI
        Case &H2D
            epc = st: eState = 2: Toastit "The program stopped (HALT)": EmStep = -1
        Case &H2E
            musPtr = eI: musLeft = 0: musOn = -1
        Case Else
            EmFault "Unknown instruction $" + H2(op), st: EmStep = -1
    End Select
End Function

' ---------------- SAY: Bitsy-style dialogue box ----------------
' Word-wraps the text into 14-character lines, 3 lines per page.
Sub SayAdd (s As String)
    If sayLines < 200 Then sayLines = sayLines + 1: sayLine(sayLines) = s
End Sub

Sub SayStart (a)
    Dim t As String, i, c, wd As String, ln As String, ch As String
    t = ""
    i = a
    Do While em(i And 65535) <> 0 And Len(t) < 2000
        t = t + Chr$(em(i And 65535)): i = i + 1
    Loop
    sayLines = 0: ln = "": wd = ""
    For i = 1 To Len(t) + 1
        If i > Len(t) Then ch = " " Else ch = Mid$(t, i, 1)
        If ch = " " Or ch = "|" Then
            Do While Len(wd) > 14
                If ln <> "" Then SayAdd ln: ln = ""
                SayAdd Left$(wd, 14): wd = Mid$(wd, 15)
            Loop
            If wd <> "" Then
                If ln = "" Then
                    ln = wd
                ElseIf Len(ln) + 1 + Len(wd) <= 14 Then
                    ln = ln + " " + wd
                Else
                    SayAdd ln: ln = wd
                End If
            End If
            wd = ""
            If ch = "|" Then SayAdd ln: ln = ""
        Else
            c = Asc(ch)
            If c < 32 Or c > 126 Then ch = "?"
            wd = wd + ch
        End If
    Next
    If ln <> "" Then SayAdd ln
    If sayLines = 0 Then SayAdd ""
    sayPage = 0: sayShown = 0
    sayActive = -1
    latch = 0
End Sub

Function SayPageChars
    Dim i, n
    n = 0
    For i = sayPage * 3 + 1 To sayPage * 3 + 3
        If i <= sayLines Then n = n + Len(sayLine(i))
    Next
    SayPageChars = n
End Function

Sub SayUpdate
    If sayShown < SayPageChars Then sayShown = sayShown + 1 ' typewriter: a letter a frame
    If latch And 48 Then ' A or B
        If sayShown < SayPageChars Then
            sayShown = SayPageChars
        ElseIf (sayPage + 1) * 3 < sayLines Then
            sayPage = sayPage + 1: sayShown = 0
        Else
            sayActive = 0
        End If
    End If
    latch = 0
End Sub

Sub DrawSay
    Dim i, j, x, y, remain, c, row, col, b, ln As String
    If Not sayActive Then Exit Sub
    Line (2, 90)-(125, 125), _RGB32(0, 0, 0), BF
    Line (3, 91)-(124, 124), _RGB32(255, 255, 255), B
    remain = sayShown
    For j = 0 To 2
        i = sayPage * 3 + 1 + j
        If i <= sayLines Then
            ln = sayLine(i)
            If remain < Len(ln) Then ln = Left$(ln, remain)
            remain = remain - Len(ln)
            y = 95 + j * 9
            For c = 1 To Len(ln)
                x = 8 + (c - 1) * 8
                For row = 0 To 7
                    b = fontBits(Asc(ln, c), row)
                    For col = 0 To 7
                        If b And _ShR(128, col) Then PSet (x + col, y + row), _RGB32(255, 255, 255)
                    Next
                Next
            Next
        End If
    Next
    If sayShown >= SayPageChars And (Timer * 3) Mod 2 = 0 Then
        Line (117, 119)-(121, 119), _RGB32(255, 255, 255)
        Line (118, 120)-(120, 120), _RGB32(255, 255, 255)
        PSet (119, 121), _RGB32(255, 255, 255)
    End If
End Sub

' Copy QB64's built-in 8x8 font into a little bitmap table
Sub BuildFont
    Dim img, c, x, y, b
    img = _NewImage(8, 8, 32)
    _Dest img
    _Font 8
    _Source img
    For c = 32 To 126
        Cls , _RGB32(0, 0, 0)
        Color _RGB32(255, 255, 255), _RGB32(0, 0, 0)
        _PrintString (0, 0), Chr$(c)
        For y = 0 To 7
            b = 0
            For x = 0 To 7
                If _Red32(Point(x, y)) > 128 Then b = b Or _ShR(128, x)
            Next
            fontBits(c, y) = b
        Next
    Next
    _Dest 0: _Source 0
    _FreeImage img
End Sub

' ============================================================
'  Drawing
' ============================================================
Function IsNumTok (t As String)
    Dim c As String
    c = Left$(t, 1)
    IsNumTok = ((c >= "0" And c <= "9") Or c = "$" Or c = "%" Or (c = "#" And Len(t) > 1))
End Function

Sub DrawCode (x, y, s As String, maxCols)
    Dim i, j, n, c As String, t As String, u As String, firstTok, col As _Unsigned Long
    Dim cols(1 To 400) As _Unsigned Long
    n = Len(s): If n > 400 Then n = 400
    firstTok = -1
    i = 1
    Do While i <= n
        c = Mid$(s, i, 1)
        If c = ";" Then
            For j = i To n: cols(j) = _RGB32(110, 150, 110): Next
            Exit Do
        ElseIf c = Chr$(34) Then
            j = InStr(i + 1, s, Chr$(34))
            If j = 0 Or j > n Then j = n
            For i = i To j: cols(i) = _RGB32(150, 220, 120): Next
        ElseIf InStr(" ,+-()" + Chr$(9), c) > 0 Then
            cols(i) = _RGB32(170, 170, 180): i = i + 1
        Else
            j = i
            Do While j <= n
                If InStr(" ,+-();" + Chr$(9) + Chr$(34), Mid$(s, j, 1)) > 0 Then Exit Do
                j = j + 1
            Loop
            t = Mid$(s, i, j - i): u = UCase$(t)
            If firstTok And Right$(t, 1) = ":" Then
                col = _RGB32(255, 210, 90)
            ElseIf InStr(mnemList, " " + u + " ") > 0 Then
                col = _RGB32(110, 200, 255)
            ElseIf IsReg(u) >= 0 Or IsKW(u) Then
                col = _RGB32(255, 160, 90)
            ElseIf IsNumTok(u) Then
                col = _RGB32(230, 140, 230)
            Else
                col = _RGB32(235, 235, 240)
            End If
            For i = i To j - 1: cols(i) = col: Next
            firstTok = 0
        End If
    Loop
    ' print runs of the same colour, from leftCol
    i = leftCol + 1
    Do While i <= n And i <= leftCol + maxCols
        j = i
        Do While j < n And j < leftCol + maxCols
            If cols(j + 1) <> cols(i) Then Exit Do
            j = j + 1
        Loop
        Color cols(i)
        _PrintString (x + (i - 1 - leftCol) * 8, y), Mid$(s, i, j - i + 1)
        i = j + 1
    Loop
End Sub

Function LineHasError (l)
    Dim i
    LineHasError = 0
    For i = 1 To errCount
        If errLine(i) = l Then LineHasError = i: Exit Function
    Next
End Function

Sub DrawEditor
    Dim r, l, y, pcLine, ex, t As String, maxCols, cx
    Line (0, EDY)-(EDW - 1, EDY + EDH - 1), _RGB32(22, 22, 30), BF
    Line (0, EDY)-(GUT - 1, EDY + EDH - 1), _RGB32(30, 30, 40), BF
    maxCols = (EDW - GUT - 12) \ 8
    pcLine = 0
    If eState = 2 Then pcLine = addrLine(epc And 65535)
    For r = 0 To ROWS - 1
        l = topRow + r
        If l > nLines Then Exit For
        y = EDY + 6 + r * 16
        If l = pcLine Then Line (GUT, y - 1)-(EDW - 1, y + 15), _RGB32(70, 60, 20), BF
        ex = LineHasError(l)
        If ex Then Line (GUT, y - 1)-(EDW - 1, y + 15), _RGB32(80, 28, 28), BF
        If l = cRow And l <> pcLine And ex = 0 Then Line (GUT, y - 1)-(EDW - 1, y + 15), _RGB32(32, 32, 44), BF
        ' gutter: breakpoint, line number, address
        If bp(l) Then Line (5, y + 3)-(13, y + 11), _RGB32(240, 70, 70), BF
        Txt 18, y, Right$("    " + LTrim$(Str$(l)), 4), _RGB32(110, 110, 125)
        If lineSize(l) > 0 Then Txt 54, y, H4(lineAddr(l)), _RGB32(150, 130, 90)
        If l = pcLine Then Txt 88, y, ">", _RGB32(255, 220, 90)
        DrawCode GUT + 6, y, srcL(l), maxCols
        If Inside(0, y - 1, GUT, 16) And click1 Then bp(l) = Not bp(l): skipBP = 0
        If Inside(GUT, y - 1, EDW - GUT, 16) And click1 And eState <> 1 Then
            cRow = l: cCol = (mx - GUT - 6) \ 8 + leftCol
            EnsureVisible
        End If
    Next
    ' cursor
    If eState <> 1 And cRow >= topRow And cRow < topRow + ROWS Then
        If (Timer * 2) Mod 2 = 0 Then
            cx = GUT + 6 + (cCol - leftCol) * 8
            y = EDY + 6 + (cRow - topRow) * 16
            Line (cx, y - 1)-(cx + 1, y + 14), _RGB32(255, 255, 255), BF
        End If
    End If
    ' scrollbar
    If nLines > ROWS Then
        y = EDY + (topRow - 1) * EDH \ nLines
        Line (EDW - 6, y)-(EDW - 2, y + ROWS * EDH \ nLines), _RGB32(90, 90, 110), BF
    End If
End Sub

Sub DrawOutput
    Dim y, i, t As String, rowsShown
    y = EDY + EDH + 6
    Line (0, y)-(EDW - 1, SH - 1), _RGB32(16, 16, 22), BF
    If asmOK Then
        Txt 10, y + 6, outText, _RGB32(130, 220, 140)
    Else
        Txt 10, y + 6, outText, _RGB32(255, 130, 120)
    End If
    Txt 10, y + 26, "Ln " + LTrim$(Str$(cRow)) + ", Col " + LTrim$(Str$(cCol + 1)), _RGB32(110, 110, 125)
    rowsShown = 6
    If errCount > rowsShown Then
        If wheel <> 0 And Inside(0, y + 44, EDW, rowsShown * 18) Then errTop = errTop + Sgn(wheel)
        If errTop > errCount - rowsShown + 1 Then errTop = errCount - rowsShown + 1
        If errTop < 1 Then errTop = 1
    End If
    For i = errTop To errCount
        If i - errTop >= rowsShown Then Exit For
        t = "Line" + Str$(errLine(i)) + ": " + errMsg(i)
        If Inside(0, y + 46 + (i - errTop) * 18, EDW, 18) Then
            Line (4, y + 45 + (i - errTop) * 18)-(EDW - 4, y + 62 + (i - errTop) * 18), _RGB32(50, 30, 30), BF
            If click1 Then cRow = errLine(i): cCol = 0: EnsureVisible: topRow = cRow - 5: ClampTop
        End If
        Txt 14, y + 46 + (i - errTop) * 18, t, _RGB32(255, 170, 160)
    Next
End Sub

Sub DrawEmu
    Dim x0, y0, x, y, r, t As String, st As String, ln, i
    Dim m As _MEM, o As _Offset, cl(2) As _Unsigned Long
    x0 = EDW + 14: y0 = 50
    Line (EDW, EDY)-(SW - 1, SH - 1), _RGB32(26, 26, 34), BF
    ' framebuffer -> image, through the palette
    For i = 0 To 2: cl(i) = _RGB32(palR(i), palG(i), palB(i)): Next
    m = _MemImage(emImg)
    o = m.OFFSET
    For i = 0 To 16383
        _MemPut m, o, cl(fb(i) Mod 3)
        o = o + 4
    Next
    _MemFree m
    _Dest emImg
    DrawSay
    _Dest 0
    Line (x0 - 3, y0 - 3)-(x0 + 512 + 2, y0 + 512 + 2), _RGB32(240, 170, 60), B
    _PutImage (x0, y0)-(x0 + 512 - 1, y0 + 512 - 1), emImg

    Select Case eState
        Case 0: st = "STOPPED - F5 runs"
        Case 1: st = "RUNNING - Esc pauses"
        Case 2: st = "PAUSED - F7 continue, F8 step"
    End Select
    If eState = 1 And eWait Then st = "WAITING FOR A BUTTON"
    If eState = 1 And sayActive Then st = "DIALOGUE - press Z / Space"
    y = y0 + 520
    Txt x0, y + 5, st, _RGB32(255, 210, 120)
    If Btn(x0 + 250, y, 54, 26, "Run", eState = 1) Then StartRun
    If eState = 1 Then t = "Pause" Else t = "Cont."
    If Btn(x0 + 308, y, 60, 26, t, 0) Then PauseContinue
    If Btn(x0 + 372, y, 54, 26, "Step", 0) Then StepOne
    If Btn(x0 + 430, y, 54, 26, "Stop", 0) Then eState = 0

    y = y + 34
    Txt x0, y, "PC $" + H4(epc) + "  I $" + H4(eI) + "  SP" + Str$(esp) + "  DT $" + H2(eDT) + "  ST $" + H2(eST), _RGB32(255, 200, 90)
    For r = 0 To 3
        t = ""
        For i = 0 To 3
            t = t + "V" + Hex$(r * 4 + i) + " $" + H2(eV(r * 4 + i)) + "   "
        Next
        Txt x0, y + 20 + r * 17, t, _RGB32(210, 230, 210)
    Next
    ' next instruction (disassembled from the running memory)
    If eState <> 0 Then
        t = NextInstr
    Else
        t = ""
    End If
    Txt x0, y + 92, "Next: " + t, _RGB32(110, 200, 255)
End Sub

' Disassemble the instruction at the program counter, from emulator memory
Function NextInstr$
    Dim op, k, j, p, t As String, r As String, b
    op = em(epc)
    k = opIdx(op)
    If k = 0 Then NextInstr = "DB $" + H2(op): Exit Function
    p = epc + 1
    r = ""
    For j = 1 To PatCount(opPat(k))
        t = PatPart(opPat(k), j)
        If j > 1 Then r = r + ", "
        Select Case t
            Case "R": r = r + "V" + Hex$(em(p And 65535) And 15): p = p + 1
            Case "B": r = r + "$" + H2(em(p And 65535)): p = p + 1
            Case "C": r = r + LTrim$(Str$(em(p And 65535))): p = p + 1
            Case "A": r = r + "$" + H4(em(p And 65535) * 256 + em((p + 1) And 65535)): p = p + 2
            Case Else: r = r + t
        End Select
    Next
    NextInstr = opMn(k) + " " + r
End Function

Sub DrawTop
    Dim x
    Line (0, 0)-(SW - 1, EDY - 1), _RGB32(18, 18, 24), BF
    x = 8
    If Btn(x, 8, 56, 26, "New", 0) Then NewSource
    If Btn(x + 60, 8, 60, 26, "Open", 0) Then OpenDialog
    If Btn(x + 124, 8, 60, 26, "Save", 0) Then SaveSource 0
    If Btn(x + 188, 8, 80, 26, "Save as", 0) Then SaveSource -1
    If Btn(x + 272, 8, 110, 26, "Import .csy", 0) Then ImportDialog
    If Btn(x + 386, 8, 110, 26, "Export .csy", 0) Then ExportRom
    If Btn(x + 520, 8, 120, 26, "Assemble F6", 0) Then Assemble
    If Btn(x + 644, 8, 100, 26, "Run F5", eState = 1) Then StartRun
    If Btn(SW - 98, 8, 90, 26, "Help F1", showHelp) Then showHelp = Not showHelp
    If Btn(SW - 210, 8, 108, 26, "Sample", 0) Then LoadSample: Toastit "Loaded the Lost Kitten sample"
End Sub

Sub DrawHelp
    Dim x, y, i, t(1 To 38) As String
    t(1) = "CHIPSY INSTRUCTIONS                    x, y = registers V0-VF   c = colour 0-2"
    t(2) = "LD Vx, byte/Vy    set a register       ADD Vx, byte    add (VF untouched)"
    t(3) = "ADD Vx, Vy        add, VF = carry      SUB Vx, Vy      VF = 1 if no borrow"
    t(4) = "SUBN Vx, Vy       Vx = Vy - Vx         OR / AND / XOR Vx, Vy"
    t(5) = "SHR Vx / SHL Vx   shift, VF = bit out  RND Vx, byte    random AND byte"
    t(6) = "SE / SNE Vx, byte/Vy   skip the next instruction if equal / not equal"
    t(7) = "JP addr  CALL addr  RET      JP I  CALL I   (jump to the address in I)"
    t(8) = "LD I, addr        point I (16-bit)     ADD I, Vx       I = I + Vx"
    t(9) = "LD I, [I]         I = the 2 bytes at I (follow a pointer, like DW tables)"
    t(10) = "LD [I], Vx        save V0..Vx at I     LD Vx, [I]      load V0..Vx from I"
    t(11) = "LD B, Vx          3 decimal digits of Vx at I, I+1, I+2  (I doesn't move)"
    t(12) = "LD Vx, DT / LD DT, Vx   delay timer    LD ST, Vx       beep for Vx frames"
    t(13) = "TONE Vx           beep pitch (36 = 440Hz, +12 = an octave up)"
    t(14) = "LD Vx, PAD        buttons held now     LD Vx, PRESS    buttons pressed since"
    t(15) = "                  bits: 1 up 2 down 4 left 8 right 16 A 32 B   last time"
    t(16) = "LD Vx, K          wait for a press: Vx = button 0-5   SKP / SKNP Vx"
    t(17) = "CLS  /  CLS c     clear the screen     PSET Vx, Vy, c  one pixel"
    t(18) = "DRAW Vx, Vy, c    8x8 picture at I: 1 bits in colour c, 0 bits background"
    t(19) = "SPRT Vx, Vy, c    the same, but 0 bits are see-through"
    t(20) = "PAL               set the 3 colours from 9 bytes at I (R,G,B each)"
    t(21) = "SAY               dialogue box with the text at I (ends with 0, | = new line)"
    t(22) = "VSYNC             wait for the next frame (60 a second)    HALT  stop"
    t(23) = "TUNE              music: plays the notes at I (pitch, frames; 254 rest, 255 end)"
    t(24) = "DIRECTIVES  name:  NAME EQU value   DB 1, $FF, %..##..##, " + Chr$(34) + "text" + Chr$(34) + "   DW addr   DS n   ORG addr"
    t(25) = "NUMBERS     42  $2A  0x2A  #2A  %00101010  0b101     labels can be added: tiles + 8"
    t(26) = ""
    t(27) = "KEYS  F5 run  F6 assemble  F7 pause/continue  F8 step  Esc pause"
    t(28) = "      Ctrl+S save  Ctrl+O open  Ctrl+N new  Ctrl+I import .csy  Ctrl+E export .csy"
    t(29) = "      Ctrl+C copy line  Ctrl+X cut line  Ctrl+V paste  Ctrl+D duplicate line"
    t(30) = "PLAYING  arrows or WASD,  Z / Space / Enter = A,  X / Shift = B"
    t(31) = ""
    t(32) = "Programs start at $0000. Memory is 64KB. The screen is 128 x 128."
    t(33) = "Unlike CHIP-8, drawing is not XOR - pictures simply overwrite."
    t(34) = "Click a line number to set a breakpoint; the program pauses there."
    t(35) = ""
    t(36) = "The Lost Kitten sample (button: Sample) is a complete Bitsy-style engine"
    t(37) = "plus game data - change the data at the bottom to make your own game."
    t(38) = "Any key closes this help."
    x = 50: y = 52
    Line (x - 16, y - 12)-(SW - 34, y + 38 * 17 + 8), _RGBA32(8, 8, 14, 245), BF
    Line (x - 16, y - 12)-(SW - 34, y + 38 * 17 + 8), _RGB32(240, 170, 60), B
    For i = 1 To 38
        If i = 1 Or Left$(t(i), 10) = "DIRECTIVES" Then
            Txt x, y + (i - 1) * 17, t(i), _RGB32(255, 200, 90)
        Else
            Txt x, y + (i - 1) * 17, t(i), _RGB32(225, 225, 235)
        End If
    Next
End Sub

Sub DrawAll
    Dim w
    Cls , _RGB32(20, 20, 26)
    _PrintMode _KeepBackground
    DrawTop
    DrawEditor
    DrawOutput
    DrawEmu
    If showHelp Then DrawHelp
    If Timer < toastUntil Then
        w = _PrintWidth(toast) + 30
        Line ((EDW - w) \ 2, EDY + EDH - 40)-((EDW + w) \ 2, EDY + EDH - 12), _RGBA32(0, 0, 0, 220), BF
        Line ((EDW - w) \ 2, EDY + EDH - 40)-((EDW + w) \ 2, EDY + EDH - 12), _RGB32(240, 170, 60), B
        Txt (EDW - _PrintWidth(toast)) \ 2, EDY + EDH - 34, toast, _RGB32(255, 220, 140)
    End If
End Sub

