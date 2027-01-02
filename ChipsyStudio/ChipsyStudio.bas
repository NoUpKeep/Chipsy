' ============================================================
'  ChipsyStudio - make Bitsy-style games for the CHIPSY console
' ------------------------------------------------------------
'  Art    : draw 8x8 tiles (mark them solid) and sprites.
'           Sprite 0 is the player.
'  Rooms  : paint 16 x 16 rooms, pick each room's 3 colours,
'           set the player's start and place objects:
'             Character - says its dialogue when you walk into it
'             Item      - picked up (adds 1), with a message
'             Exit      - takes you to another room / square
'             Lock      - blocks the way until you have N items
'             Ending    - its dialogue, then THE END
'  Game   : the title text and the THE END text
'  Play   : test the game (arrows/WASD, Z or Space = A)
'  Export : a .csy ROM for ChipsyForge, or the full assembly
'           source (.c8y) to open and tinker with in ChipsyForge
'
'  Dialogue: type straight into the box. Enter starts a new line.
' ============================================================
$exeicon './Chipsystudio.ico'
$Resize:Off
DefLng A-Z

Const SW = 1280, SH = 768
Const MAXL = 8000
Const BUDGET = 10000
Const MAXR = 32, MAXO = 24
Const TAB_ART = 0, TAB_ROOMS = 1, TAB_GAME = 2, TAB_PLAY = 3
Const O_NPC = 1, O_ITEM = 2, O_EXIT = 3, O_END = 4, O_LOCK = 5, O_GUARD = 6

' ---- Assembler (from ChipsyForge) ----
Dim Shared srcL(1 To MAXL) As String, nLines
Dim Shared nOps, opCode(1 To 64), opMn(1 To 64) As String, opPat(1 To 64) As String
Dim Shared opIdx(255), opLen(1 To 64)
Dim Shared rom(65535) As _Unsigned _Byte, romEnd, asmOK, asmPass, curLine, curPC, maxPC
Dim Shared lineAddr(1 To MAXL), lineSize(1 To MAXL), addrLine(65535)
Dim Shared errCount, errLine(1 To 300), errMsg(1 To 300) As String
Dim Shared symName(1 To 3000) As String, symVal(1 To 3000), symLine(1 To 3000), symCount
Dim Shared evalErr As String
Dim Shared pLabel As String, pOp As String, pArg(1 To 64) As String, pArgN
Dim Shared outText As String, tooBig, errTop
Dim Shared mnemList As String, kwList As String
kwList = " I [I] DT ST PAD PRESS K B "

' ---- Emulator (from ChipsyForge) ----
Dim Shared em(65535) As _Unsigned _Byte
Dim Shared eV(15), eStack(63), esp, epc, eI, eDT, eST, eTone
Dim Shared musOn, musPtr, musLeft ' the music chip (TUNE)
Dim Shared fb(16383) As _Unsigned _Byte, palR(2), palG(2), palB(2)
Dim Shared pad, latch, prevPad, eWait, eWaitX, randSeed As _Integer64
Dim Shared eState, emImg, phase As Single
Dim Shared fontBits(32 To 126, 7) As _Unsigned _Byte
Dim Shared sayActive, sayLine(1 To 200) As String, sayLines, sayPage, sayShown

' ---- The project ----
Dim Shared tileB(31, 7), tileSolid(31), sprB(31, 7)
' second animation frames: tileAn/sprAn = 1 when the tile/sprite has one
Dim Shared tileB2(31, 7), sprB2(31, 7), tileAn(31), sprAn(31), editFr, showFr, aniTick
Dim Shared gTitle As String, gEnd As String, startR, startX, startY
' tunes: note text for the title and the ending, and frames per beat
Dim Shared gTune1 As String, gTune2 As String, gTempo, tuneP(63), tuneF(63)
Dim Shared nRooms, rPal(MAXR - 1, 2, 2), rMap(MAXR - 1, 15, 15)
Dim Shared nObj(MAXR - 1)
' rEdge(r, d) = room you reach by walking off edge d (0 north, 1 south, 2 west, 3 east); -1 = none
Dim Shared rEdge(MAXR - 1, 3)
Dim Shared oT(MAXR - 1, MAXO - 1), oX(MAXR - 1, MAXO - 1), oY(MAXR - 1, MAXO - 1), oS(MAXR - 1, MAXO - 1)
Dim Shared oA(MAXR - 1, MAXO - 1), oB(MAXR - 1, MAXO - 1), oC(MAXR - 1, MAXO - 1)
Dim Shared oD(MAXR - 1, MAXO - 1) As String
' oE = sound preset (0 = Default for the type); sndP/sndF = pitch and frames of each preset
Dim Shared oE(MAXR - 1, MAXO - 1), sndName(9) As String, sndP(9), sndF(9)
' oK = what a lock counts: 0 = any item, k = items with sprite k-1
Dim Shared oK(MAXR - 1, MAXO - 1)
' oD2 = a character's "after" dialogue, said once the player has oA items (of kind oK)
Dim Shared oD2(MAXR - 1, MAXO - 1) As String, npcSide
' oR = a route for a character, item or guard (U D L R W, a number repeats); gSpeed = frames a step
Dim Shared oRt(MAXR - 1, MAXO - 1) As String, gSpeed, rtStep(59), rtN
Dim Shared projPath As String, dirty, flagsUsed, lastBuild As Double, lastOK

' ---- UI ----
Dim Shared gateR, gateO, gateN, gateReached, gateAt As Double
Dim Shared curTab, selRoom, selObj, selTile, selSpr, artMode, roomTool, focus, palSel, lastType, lastNeed
Dim Shared mx, my, mb1, mb2, click1, click2, wasB1, wasB2, wheel, claimed, paintVal
Dim Shared toast As String, toastUntil As Double
Dim Shared roomImg, typeName(6) As String
typeName(1) = "Character": typeName(2) = "Item": typeName(3) = "Exit"
typeName(4) = "Ending": typeName(5) = "Lock": typeName(6) = "Guard"
For snI = 0 To 9
    Read sndName(snI), sndP(snI), sndF(snI)
Next
Data "Default",0,0,"None",0,0,"Ding",48,6,"Chime",55,12,"Blip",40,3
Data "Bloop",30,6,"Boop",24,10,"Low hum",12,12,"Buzz",6,8,"Long note",36,30

' ---- Engine source and file lines ----
Dim Shared engLine(1 To 1200) As String, engCount
Dim Shared sampleLine(1 To 2000) As String, sampleCount
Dim Shared projLine(1 To 8000) As String, projCount, projAt
Dim Shared tplLine(1 To 1500) As String, tplCount

' ---- Instruction table ----
Dim tk, tm As String, tp As String, sl As String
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

' ---- The Chipsy Tale engine (assembly source) ----
Do
    Read sl
    If sl = "~END~" Then Exit Do
    Do While InStr(sl, "`")
        Mid$(sl, InStr(sl, "`"), 1) = Chr$(34)
    Loop
    engCount = engCount + 1
    engLine(engCount) = sl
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
Data ";"
Data ";  Moving objects: a character, item or guard can have a route"
Data ";  (room record offset 23: DW routes, one DW per object, 0 = still)."
Data ";  A route is: home x, home y, step number, length, then the"
Data ";  steps (0 up, 1 down, 2 left, 3 right, 4 wait). Every 'gspeed'"
Data ";  frames each one takes its next step, unless something is in the"
Data ";  way. Guards that walk into the player catch them: they say their"
Data ";  words and the player goes back to where they came into the room."
Data ";"
Data ";  Animation: every tile and sprite has two pointer tables,"
Data ";  tiles/sprites (frame 1) and tiles2/sprites2 (frame 2). When"
Data ";  the game has any animation ('anim' = 1), the engine swaps"
Data ";  tables every 24 frames (0.4 s) and redraws the room."
Data "; ============================================================"
Data ""
Data "; object types (first byte of each 8-byte object)"
Data "O_NPC    EQU 1          ; talks:  sprite, dialogue"
Data "O_ITEM   EQU 2          ; picked up: sprite, dialogue, flag number"
Data "O_EXIT   EQU 3          ; walk onto: room, x, y"
Data "O_END    EQU 4          ; walk onto: dialogue, then the game ends"
Data "O_LOCK   EQU 5          ; blocks the way until you have N items"
Data "O_GUARD  EQU 6          ; catches you: dialogue, then back to the room's way in"
Data ""
Data "start:"
Data "        LD   V9, 0"
Data "        CALL clear_flags"
Data "        LD   I, game"
Data "        LD   V2, [I]            ; V0 = start room, V1 = x, V2 = y"
Data "        LD   VC, V0"
Data "        LD   VA, V1"
Data "        LD   VB, V2"
Data "        CALL set_entry"
Data "        CALL reset_movers       ; everything that moves goes home"
Data "        LD   V0, 0              ; start on frame 1"
Data "        LD   I, frame"
Data "        LD   [I], V0"
Data "        CALL set_tabs"
Data "        CALL draw_room"
Data "        LD   I, title_tune      ; the title tune (or silence) plays under the title"
Data "        LD   I, [I]"
Data "        TUNE"
Data "        LD   I, game_title"
Data "        CALL say_ptr            ; show the title, if there is one"
Data ""
Data "; ---------------- main loop ----------------"
Data "main:"
Data "        VSYNC"
Data "        LD   I, redraw          ; something moved last frame: draw it now"
Data "        LD   V0, [I]"
Data "        SNE  V0, 0"
Data "        JP   no_redraw"
Data "        LD   V0, 0"
Data "        LD   [I], V0"
Data "        CALL draw_room"
Data "        JP   main"
Data "no_redraw:"
Data "        LD   I, anim            ; anything animated?"
Data "        LD   V0, [I]"
Data "        SNE  V0, 0"
Data "        JP   no_anim"
Data "        LD   V0, DT             ; time for the next frame?"
Data "        SE   V0, 0"
Data "        JP   no_anim"
Data "        LD   V0, 24"
Data "        LD   DT, V0"
Data "        LD   I, frame           ; swap 0 <-> 4"
Data "        LD   V0, [I]"
Data "        LD   V1, 4"
Data "        XOR  V0, V1"
Data "        LD   [I], V0"
Data "        CALL set_tabs"
Data "        CALL draw_room"
Data "        JP   main               ; one redraw per frame; keys wait a frame"
Data "no_anim:"
Data "        LD   I, mtimer          ; time for the moving objects to step?"
Data "        LD   V0, [I]"
Data "        SNE  V0, 0"
Data "        JP   mv_go"
Data "        ADD  V0, $FF"
Data "        LD   [I], V0"
Data "        JP   keys"
Data "mv_go:  LD   I, gspeed"
Data "        LD   V0, [I]"
Data "        LD   I, mtimer"
Data "        LD   [I], V0"
Data "        CALL move_all           ; V0 = 1 if anything moved, 2 if a guard caught you"
Data "        SNE  V0, 0"
Data "        JP   keys"
Data "        SNE  V0, 2"
Data "        JP   caught             ; V8 = the guard"
Data "        LD   V0, 1              ; draw it next frame, so moving and drawing"
Data "        LD   I, redraw          ; never share a frame's time"
Data "        LD   [I], V0"
Data "        JP   main"
Data "keys:"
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
Data "        LD   V1, 16             ; off the edge of the room (0-15)?"
Data "        LD   V2, VD"
Data "        SUB  V2, V1             ; VF = 1 if x >= 16 (or wrapped to 255)"
Data "        SE   VF, 0"
Data "        JP   off_edge"
Data "        LD   V2, VE"
Data "        SUB  V2, V1"
Data "        SE   VF, 0"
Data "        JP   off_edge"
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
Data "; Walking off an edge: each room record ends with 4 neighbour"
Data "; bytes (north, south, west, east; 255 = none). Arrive on the far"
Data "; edge of that room, unless a wall or an object is in the way."
Data "off_edge:"
Data "        CALL room_ptr"
Data "        LD   V0, 15"
Data "        ADD  I, V0"
Data "        LD   V3, [I]            ; V0 north, V1 south, V2 west, V3 east"
Data "        SNE  VE, 255"
Data "        JP   oe_n"
Data "        SNE  VE, 16"
Data "        JP   oe_s"
Data "        SNE  VD, 255"
Data "        JP   oe_w"
Data "        LD   V4, V3             ; east: arrive at x 0"
Data "        LD   V5, 0"
Data "        LD   V6, VE"
Data "        JP   oe_go"
Data "oe_n:   LD   V4, V0             ; north: arrive at y 15"
Data "        LD   V5, VD"
Data "        LD   V6, 15"
Data "        JP   oe_go"
Data "oe_s:   LD   V4, V1             ; south: arrive at y 0"
Data "        LD   V5, VD"
Data "        LD   V6, 0"
Data "        JP   oe_go"
Data "oe_w:   LD   V4, V2             ; west: arrive at x 15"
Data "        LD   V5, 15"
Data "        LD   V6, VE"
Data "oe_go:  SNE  V4, 255            ; no room that way"
Data "        JP   main"
Data "        LD   VD, V5"
Data "        LD   VE, V6"
Data "        LD   V5, VC             ; keep the old room in case it's blocked"
Data "        LD   VC, V4"
Data "        CALL find_obj           ; an object on the arrival square?"
Data "        SE   V8, 255"
Data "        JP   oe_back"
Data "        CALL tile_at"
Data "        LD   I, solid"
Data "        ADD  I, V0"
Data "        LD   V0, [I]"
Data "        SE   V0, 0"
Data "        JP   oe_back"
Data "        LD   VA, VD             ; move there and draw the new room"
Data "        LD   VB, VE"
Data "        CALL set_entry"
Data "        CALL draw_room"
Data "        JP   main"
Data "oe_back:"
Data "        LD   VC, V5"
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
Data "        SNE  V0, O_GUARD"
Data "        JP   caught"
Data "        JP   main"
Data ""
Data "; A guard (V8) caught the player: its words, then back to the way in"
Data "caught: CALL play_snd"
Data "        CALL obj_addr"
Data "        LD   V0, 4"
Data "        ADD  I, V0"
Data "        CALL say_ptr"
Data "        LD   I, entry"
Data "        LD   V2, [I]            ; V0 room, V1 x, V2 y"
Data "        LD   VC, V0"
Data "        LD   VA, V1"
Data "        LD   VB, V2"
Data "        CALL draw_room"
Data "        JP   main"
Data ""
Data "h_npc:  CALL play_snd"
Data "        CALL npc_talk           ; I points at the dialogue pointer to use"
Data "        CALL say_ptr"
Data "        JP   main"
Data ""
Data "; Which of a character's dialogues to say. V6 = items needed (byte +6)."
Data "; Each room record has DW alts at offset 21: one DW per object, the"
Data "; `after` dialogue (0 = none). Say it once the player holds enough"
Data "; items of the kind the character counts (obj_kind; 255 = any item)."
Data "npc_talk:"
Data "        CALL obj_kind"
Data "        LD   V1, V9"
Data "        SNE  V0, 255"
Data "        JP   nt_cmp"
Data "        LD   I, kcount"
Data "        ADD  I, V0"
Data "        LD   V0, [I]"
Data "        LD   V1, V0"
Data "nt_cmp: SUB  V1, V6             ; VF = 1 if items >= needed"
Data "        SE   VF, 1"
Data "        JP   nt_before"
Data "        CALL room_ptr"
Data "        LD   V0, 21"
Data "        ADD  I, V0"
Data "        LD   I, [I]"
Data "        LD   V0, V8"
Data "        SHR  V0"
Data "        SHR  V0                 ; object number * 2"
Data "        ADD  I, V0"
Data "        LD   V1, [I]            ; is there an `after` dialogue?"
Data "        LD   V2, V0"
Data "        OR   V2, V1"
Data "        SE   V2, 0"
Data "        RET"
Data "nt_before:"
Data "        CALL obj_addr"
Data "        LD   V0, 4"
Data "        ADD  I, V0"
Data "        RET"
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
Data "        LD   V1, V3             ; count it by its sprite (its kind)"
Data "        LD   V0, 32"
Data "        SUB  V1, V0             ; VF = 1 if sprite >= 32 (invisible)"
Data "        SE   VF, 0"
Data "        JP   hi_snd"
Data "        LD   I, kcount"
Data "        ADD  I, V3"
Data "        LD   V0, [I]"
Data "        ADD  V0, 1"
Data "        LD   [I], V0"
Data "hi_snd: CALL play_snd"
Data "        LD   VA, VD             ; step onto its square"
Data "        LD   VB, VE"
Data "        CALL draw_room"
Data "        CALL obj_addr"
Data "        LD   V0, 4"
Data "        ADD  I, V0"
Data "        CALL say_ptr"
Data "        JP   main"
Data ""
Data "h_exit: CALL play_snd           ; before VC changes: it's this room's sound"
Data "        LD   VC, V4             ; new room and position"
Data "        LD   VA, V5"
Data "        LD   VB, V6"
Data "        CALL set_entry"
Data "        CALL draw_room"
Data "        JP   main"
Data ""
Data "h_end:  CALL play_snd"
Data "        LD   I, end_tune        ; the ending tune plays under the last words"
Data "        LD   I, [I]"
Data "        TUNE"
Data "        LD   VA, VD"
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
Data "        CALL obj_kind           ; V0 = sprite it counts, 255 = any item"
Data "        LD   V1, V9"
Data "        SNE  V0, 255"
Data "        JP   hl_cmp"
Data "        LD   I, kcount"
Data "        ADD  I, V0"
Data "        LD   V0, [I]"
Data "        LD   V1, V0"
Data "hl_cmp: SUB  V1, V4             ; VF = 1 if items >= needed"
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
Data "        CALL play_snd"
Data "        JP   step"
Data "h_locked:"
Data "        CALL obj_addr"
Data "        LD   V0, 5"
Data "        ADD  I, V0"
Data "        CALL say_ptr"
Data "        JP   main"
Data ""
Data "; Play object V8's sound: each room record ends with DW sounds,"
Data "; two bytes per object (pitch for TONE, frames; 0 frames = silent)"
Data "play_snd:"
Data "        CALL room_ptr"
Data "        LD   V0, 13"
Data "        ADD  I, V0"
Data "        LD   I, [I]"
Data "        LD   V0, V8"
Data "        SHR  V0"
Data "        SHR  V0                 ; object number * 2"
Data "        ADD  I, V0"
Data "        LD   V1, [I]            ; V0 pitch, V1 frames"
Data "        SNE  V1, 0"
Data "        RET"
Data "        TONE V0"
Data "        LD   ST, V1"
Data "        RET"
Data ""
Data "; V0 = the kind lock V8 counts: each room record has DW kinds at"
Data "; offset 19, one byte per object (a sprite number, or 255 = any item)"
Data "obj_kind:"
Data "        CALL room_ptr"
Data "        LD   V0, 19"
Data "        ADD  I, V0"
Data "        LD   I, [I]"
Data "        LD   V0, V8"
Data "        SHR  V0"
Data "        SHR  V0"
Data "        SHR  V0                 ; object number"
Data "        ADD  I, V0"
Data "        LD   V0, [I]"
Data "        RET"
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
Data "        LD   I, curtile         ; this frame's tile table"
Data "        LD   I, [I]"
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
Data "        LD   I, curspr          ; this frame's sprite table"
Data "        LD   I, [I]"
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
Data "        LD   I, curspr          ; sprite 0 is the player"
Data "        LD   I, [I]"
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
Data "; ---------------- moving objects ----------------"
Data "; remember where the player came into this room (for guards)"
Data "set_entry:"
Data "        LD   V0, VC"
Data "        LD   V1, VA"
Data "        LD   V2, VB"
Data "        LD   I, entry"
Data "        LD   [I], V2"
Data "        RET"
Data ""
Data "; I = object V8's route; V2 = 0 if it has none"
Data "route_ptr:"
Data "        CALL room_ptr"
Data "        LD   V0, 23"
Data "        ADD  I, V0"
Data "        LD   I, [I]             ; this room's route table"
Data "        LD   V0, V8"
Data "        SHR  V0"
Data "        SHR  V0                 ; object number * 2"
Data "        ADD  I, V0"
Data "        LD   V1, [I]            ; V0 V1 = the route's address"
Data "        LD   V2, V0"
Data "        OR   V2, V1"
Data "        LD   I, [I]"
Data "        RET"
Data ""
Data "; every moving object in every room back home, at the start of its route"
Data "reset_movers:"
Data "        LD   V0, 0"
Data "        LD   I, mtimer"
Data "        LD   [I], V0"
Data "        LD   I, nrooms"
Data "        LD   V0, [I]"
Data "        LD   V6, V0             ; rooms left"
Data "        LD   V5, VC             ; keep the player's room"
Data "        LD   VC, 0"
Data "rm_room:"
Data "        SNE  V6, 0"
Data "        JP   rm_done"
Data "        CALL obj_list"
Data "        LD   V0, [I]"
Data "        LD   V7, V0             ; objects left"
Data "        LD   V8, 0"
Data "rm_obj: SNE  V7, 0"
Data "        JP   rm_next_room"
Data "        CALL route_ptr"
Data "        SNE  V2, 0"
Data "        JP   rm_next"
Data "        LD   V1, [I]            ; V0 home x, V1 home y"
Data "        LD   V3, V0"
Data "        LD   V4, V1"
Data "        LD   V0, 2"
Data "        ADD  I, V0"
Data "        LD   V0, 0"
Data "        LD   [I], V0            ; back to step 0"
Data "        CALL obj_addr"
Data "        LD   V0, 1"
Data "        ADD  I, V0"
Data "        LD   V0, V3"
Data "        LD   V1, V4"
Data "        LD   [I], V1            ; x, y = home"
Data "rm_next:"
Data "        ADD  V8, 8"
Data "        ADD  V7, $FF"
Data "        JP   rm_obj"
Data "rm_next_room:"
Data "        ADD  VC, 1"
Data "        ADD  V6, $FF"
Data "        JP   rm_room"
Data "rm_done:"
Data "        LD   VC, V5"
Data "        RET"
Data ""
Data "; One step for everything moving in this room."
Data "; V0 = 0 nothing moved, 1 something moved, 2 a guard caught the player (V8 = it)"
Data "move_all:"
Data "        LD   V0, 0"
Data "        LD   I, mv_res"
Data "        LD   [I], V0"
Data "        CALL obj_list"
Data "        LD   V0, [I]"
Data "        LD   I, mv_n"
Data "        LD   [I], V0            ; objects left"
Data "        LD   V8, 0"
Data "ma_loop:"
Data "        LD   I, mv_n"
Data "        LD   V0, [I]"
Data "        SNE  V0, 0"
Data "        JP   ma_done"
Data "        ADD  V0, $FF"
Data "        LD   [I], V0"
Data "        CALL gone               ; picked up already?"
Data "        SE   V0, 0"
Data "        JP   ma_next"
Data "        CALL route_ptr"
Data "        SNE  V2, 0"
Data "        JP   ma_next"
Data "        LD   V3, [I]            ; V0 home x, V1 home y, V2 step, V3 length"
Data "        LD   V4, V2             ; this step"
Data "        ADD  V2, 1"
Data "        SNE  V2, V3"
Data "        LD   V2, 0              ; round again"
Data "        LD   V0, 2"
Data "        ADD  I, V0"
Data "        LD   V0, V2"
Data "        LD   [I], V0            ; next time, the next step"
Data "        LD   V0, 2"
Data "        ADD  I, V0"
Data "        ADD  I, V4"
Data "        LD   V0, [I]"
Data "        LD   V6, V0             ; V6 = which way"
Data "        SNE  V6, 4              ; wait"
Data "        JP   ma_next"
Data "        CALL obj_addr"
Data "        LD   V3, [I]            ; V0 type, V1 x, V2 y"
Data "        LD   V7, V0             ; V7 = type"
Data "        LD   VD, V1"
Data "        LD   VE, V2"
Data "        SNE  V6, 0"
Data "        ADD  VE, $FF"
Data "        SNE  V6, 1"
Data "        ADD  VE, 1"
Data "        SNE  V6, 2"
Data "        ADD  VD, $FF"
Data "        SNE  V6, 3"
Data "        ADD  VD, 1"
Data "        LD   V1, 16             ; stay in the room"
Data "        LD   V2, VD"
Data "        SUB  V2, V1"
Data "        SE   VF, 0"
Data "        JP   ma_next"
Data "        LD   V2, VE"
Data "        SUB  V2, V1"
Data "        SE   VF, 0"
Data "        JP   ma_next"
Data "        SE   VD, VA             ; walking into the player?"
Data "        JP   ma_free"
Data "        SE   VE, VB"
Data "        JP   ma_free"
Data "        SE   V7, O_GUARD"
Data "        JP   ma_next            ; others wait for the player to move"
Data "        LD   V0, 2              ; a guard: caught!"
Data "        RET"
Data "ma_free:"
Data "        CALL tile_at            ; a wall?"
Data "        LD   I, solid"
Data "        ADD  I, V0"
Data "        LD   V0, [I]"
Data "        SE   V0, 0"
Data "        JP   ma_next"
Data "        LD   I, mv_i            ; another object? (find_obj uses V7 V8)"
Data "        LD   V0, V8"
Data "        LD   [I], V0"
Data "        CALL find_obj"
Data "        LD   V1, V8             ; V1 = what's there (255 = nothing)"
Data "        LD   I, mv_i"
Data "        LD   V0, [I]"
Data "        LD   V8, V0             ; our object again"
Data "        SE   V1, 255"
Data "        JP   ma_next"
Data "        CALL obj_addr           ; step"
Data "        LD   V0, 1"
Data "        ADD  I, V0"
Data "        LD   V0, VD"
Data "        LD   V1, VE"
Data "        LD   [I], V1"
Data "        LD   V0, 1"
Data "        LD   I, mv_res"
Data "        LD   [I], V0"
Data "ma_next:"
Data "        ADD  V8, 8"
Data "        JP   ma_loop"
Data "ma_done:"
Data "        LD   I, mv_res"
Data "        LD   V0, [I]"
Data "        RET"
Data ""
Data "; point curtile/curspr at frame 1 or frame 2's tables"
Data "set_tabs:"
Data "        LD   I, frame"
Data "        LD   V0, [I]            ; 0 or 4"
Data "        LD   I, animtab"
Data "        ADD  I, V0"
Data "        LD   V3, [I]            ; two table addresses"
Data "        LD   I, curtile"
Data "        LD   [I], V3"
Data "        RET"
Data "animtab: DW  tiles, sprites, tiles2, sprites2"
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
Data "        LD   V8, 12                 ; flags (64) + kcount (32) = 96 bytes"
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
Data "no_tune: DB  255                ; an empty tune: stops the music"
Data ""
Data "; ---------------- RAM ----------------"
Data "flags:  DS   64                 ; one per item / lock that can be used up"
Data "kcount: DS   32                 ; items collected, by sprite (must follow flags)"
Data "curmap: DS   2"
Data "keep8:  DS   1"
Data "frame:  DS   1                  ; 0 = frame 1, 4 = frame 2"
Data "curtile: DS  2                  ; must be followed by curspr"
Data "curspr: DS   2"
Data "entry:  DS   3                  ; room, x, y where the player came in"
Data "mtimer: DS   1                  ; frames until the next step"
Data "mv_n:   DS   1"
Data "mv_i:   DS   1"
Data "mv_res: DS   1"
Data "redraw: DS   1"
Data "~END~"

' ---- The sample project: Lost Kitten ----
Do
    Read sl
    If sl = "~END~" Then Exit Do
    Do While InStr(sl, "`")
        Mid$(sl, InStr(sl, "`"), 1) = Chr$(34)
    Loop
    sampleCount = sampleCount + 1
    sampleLine(sampleCount) = sl
Loop
Data "CHIPSYSTUDIO 1"
Data "TITLE LOST KITTEN|Pip the kitten has wandered off. Can you find her?"
Data "THEEND THE END"
Data "START 0 2 12"
Data "TILE 1 1 66FFDBFF7EFFDB66"
Data "TILE 2 0 0010281012543800"
Data "TILE 3 1 3C7EFFFF7E18183C"
Data "TILE 4 1 00AAFFAAAAFFAAAA"
Data "TILE 5 0 00000044542A0000"
Data "TILE 6 1 FF81FF81FF81FF81"
Data "TILE 7 0 0040021000044000"
Data "TILE 8 0 0000000000000000"
Data "TILE 9 0 0000000000000000"
Data "TILE 10 0 0000000000000000"
Data "TILE 11 0 0000000000000000"
Data "TILE 12 0 0000000000000000"
Data "TILE 13 0 0000000000000000"
Data "TILE 14 0 0000000000000000"
Data "TILE 15 0 0000000000000000"
Data "TILE 16 0 0000000000000000"
Data "TILE 17 0 0000000000000000"
Data "TILE 18 0 0000000000000000"
Data "TILE 19 0 0000000000000000"
Data "TILE 20 0 0000000000000000"
Data "TILE 21 0 0000000000000000"
Data "TILE 22 0 0000000000000000"
Data "TILE 23 0 0000000000000000"
Data "TILE 24 0 0000000000000000"
Data "TILE 25 0 0000000000000000"
Data "TILE 26 0 0000000000000000"
Data "TILE 27 0 0000000000000000"
Data "TILE 28 0 0000000000000000"
Data "TILE 29 0 0000000000000000"
Data "TILE 30 0 0000000000000000"
Data "TILE 31 0 0000000000000000"
Data "SPRITE 0 3838107CBA38286C"
Data "SPRITE 1 387C38107CFE7C28"
Data "SPRITE 2 00609F9560000000"
Data "SPRITE 3 AAFE82828282FEAA"
Data "SPRITE 4 FF818185818181FF"
Data "SPRITE 5 0088D8F9A9FD7D44"
Data "SPRITE 6 0030583C7E3C1400"
Data "SPRITE 7 0000000000000000"
Data "SPRITE 8 0000000000000000"
Data "SPRITE 9 0000000000000000"
Data "SPRITE 10 0000000000000000"
Data "SPRITE 11 0000000000000000"
Data "SPRITE 12 0000000000000000"
Data "SPRITE 13 0000000000000000"
Data "SPRITE 14 0000000000000000"
Data "SPRITE 15 0000000000000000"
Data "SPRITE 16 0000000000000000"
Data "SPRITE 17 0000000000000000"
Data "SPRITE 18 0000000000000000"
Data "SPRITE 19 0000000000000000"
Data "SPRITE 20 0000000000000000"
Data "SPRITE 21 0000000000000000"
Data "SPRITE 22 0000000000000000"
Data "SPRITE 23 0000000000000000"
Data "SPRITE 24 0000000000000000"
Data "SPRITE 25 0000000000000000"
Data "SPRITE 26 0000000000000000"
Data "SPRITE 27 0000000000000000"
Data "SPRITE 28 0000000000000000"
Data "SPRITE 29 0000000000000000"
Data "SPRITE 30 0000000000000000"
Data "SPRITE 31 0000000000000000"
Data "ROOMS 2"
Data "PAL 36 74 40 150 210 110 250 235 190"
Data "01010101010101010101010101010101"
Data "01000000000000000000000303000001"
Data "01000200000000000000000303000001"
Data "01000000000000000500000000000001"
Data "01000000000000000000000000000001"
Data "01000002000000000000000000020001"
Data "01000000000000000000050000000001"
Data "01000000000707070707070707070701"
Data "01000000000700000000000000000700"
Data "01000500000700000200000000000001"
Data "01000000000700000000000500000001"
Data "01040404000700000000000000020001"
Data "01000004000700000000000000000001"
Data "01000004000707070000020000000001"
Data "01000000000000000000000000000001"
Data "01010101010101010101010101010101"
Data "OBJS 4"
Data "OBJ 1 5 4 1 0 0 0"
Data "DLG Mum: Pip went next door, I think. Take the shed key - it's by the big tree!"
Data "OBJ 2 12 3 2 0 0 0"
Data "DLG You found a little brass key."
Data "OBJ 1 9 11 6 0 0 0"
Data "DLG Tweet! The gate is over to the east."
Data "OBJ 3 15 8 3 1 1 8"
Data "DLG "
Data "PAL 58 44 88 200 165 232 255 222 130"
Data "04040404040404040404040404040404"
Data "04000000000000000000000000000004"
Data "04000303000000000000000000000004"
Data "04000303000000060606060606000004"
Data "04000000000000060000000006000004"
Data "04000000000000060000000006000004"
Data "04000002000000060000000006000004"
Data "04000000000000060000000006000004"
Data "00070707070707060606000606000004"
Data "04000000000007070707070000000004"
Data "04000500000000000000000000020004"
Data "04000000000000000005000000000004"
Data "04000000020000000000000000000004"
Data "04000000000000000000000005000004"
Data "04000000000000000000000000000004"
Data "04040404040404040404040404040404"
Data "OBJS 4"
Data "OBJ 3 0 8 3 0 14 8"
Data "DLG "
Data "OBJ 5 10 8 4 1 0 0"
Data "DLG The shed door is locked tight."
Data "OBJ 4 11 5 5 0 0 0"
Data "DLG MEOW!|You found Pip curled up asleep in a flowerpot. Time to go home!"
Data "OBJ 1 3 13 6 0 0 0"
Data "DLG Tweet tweet! I heard a tiny meow from the shed."
Data "END"
Data "~END~"

' ---- ChipsyPlayer, for Export player ----
Do
    Read sl
    If sl = "~END~" Then Exit Do
    Do While InStr(sl, "`")
        Mid$(sl, InStr(sl, "`"), 1) = Chr$(34)
    Loop
    tplCount = tplCount + 1
    tplLine(tplCount) = sl
Loop
Data "' ============================================================"
Data "'  ChipsyPlayer - plays a CHIPSY console game"
Data "' ------------------------------------------------------------"
Data "'  Arrows or WASD : move           Z, Space, Enter : A button"
Data "'  X or Shift     : B button       F11 or Alt+Enter: full screen"
Data "'  F2             : start again    Esc             : quit"
Data "'"
Data "'  If ChipsyStudio exported this file, the game is built in"
Data "'  (see the DATA lines under `The game`). Otherwise drop a .csy"
Data "'  ROM onto the program, or pick one when it starts."
Data "' ============================================================"
Data "$RESIZE:OFF"
Data "DEFLNG A-Z"
Data "CONST BUDGET = 10000"
Data "CONST WW = 640, WH = 640"
Data ""
Data "DIM SHARED nOps, opCode(1 TO 64), opMn(1 TO 64) AS STRING, opPat(1 TO 64) AS STRING"
Data "DIM SHARED opIdx(255), opLen(1 TO 64)"
Data "DIM SHARED em(65535) AS _UNSIGNED _BYTE, romB(65535) AS _UNSIGNED _BYTE, romLen"
Data "DIM SHARED eV(15), eStack(63), esp, epc, eI, eDT, eST, eTone"
Data "DIM SHARED musOn, musPtr, musLeft   ' the music chip (TUNE)"
Data "DIM SHARED fb(16383) AS _UNSIGNED _BYTE, palR(2), palG(2), palB(2)"
Data "DIM SHARED pad, latch, prevPad, eWait, eWaitX, randSeed AS _INTEGER64"
Data "DIM SHARED eState, emImg, phase AS SINGLE"
Data "DIM SHARED fontBits(32 TO 126, 7) AS _UNSIGNED _BYTE"
Data "DIM SHARED sayActive, sayLine(1 TO 200) AS STRING, sayLines, sayPage, sayShown"
Data "DIM SHARED toast AS STRING, toastUntil AS DOUBLE, fullOn"
Data ""
Data "' ---- Instruction table ----"
Data "DIM tk, tm AS STRING, tp AS STRING, sl AS STRING, gameName AS STRING, j, f AS STRING"
Data "FOR tk = 0 TO 255: opIdx(tk) = 0: NEXT"
Data "DO"
Data "    READ tk, tm, tp"
Data "    IF tk < 0 THEN EXIT DO"
Data "    nOps = nOps + 1"
Data "    opCode(nOps) = tk: opMn(nOps) = tm: opPat(nOps) = tp"
Data "    opIdx(tk) = nOps"
Data "LOOP"
Data "DATA 0,`NOP`,``"
Data "DATA 1,`CLS`,`C`"
Data "DATA 2,`RET`,``"
Data "DATA 3,`JP`,`A`"
Data "DATA 4,`CALL`,`A`"
Data "DATA 5,`SE`,`R,B`"
Data "DATA 6,`SNE`,`R,B`"
Data "DATA 7,`SE`,`R,R`"
Data "DATA 8,`SNE`,`R,R`"
Data "DATA 9,`LD`,`R,B`"
Data "DATA 10,`LD`,`R,R`"
Data "DATA 11,`ADD`,`R,B`"
Data "DATA 12,`ADD`,`R,R`"
Data "DATA 13,`SUB`,`R,R`"
Data "DATA 14,`SUBN`,`R,R`"
Data "DATA 15,`OR`,`R,R`"
Data "DATA 16,`AND`,`R,R`"
Data "DATA 17,`XOR`,`R,R`"
Data "DATA 18,`SHR`,`R`"
Data "DATA 19,`SHL`,`R`"
Data "DATA 20,`RND`,`R,B`"
Data "DATA 21,`LD`,`I,A`"
Data "DATA 22,`ADD`,`I,R`"
Data "DATA 23,`LD`,`I,[I]`"
Data "DATA 24,`LD`,`[I],R`"
Data "DATA 25,`LD`,`R,[I]`"
Data "DATA 26,`LD`,`B,R`"
Data "DATA 27,`LD`,`R,DT`"
Data "DATA 28,`LD`,`DT,R`"
Data "DATA 29,`LD`,`ST,R`"
Data "DATA 30,`TONE`,`R`"
Data "DATA 31,`LD`,`R,PAD`"
Data "DATA 32,`LD`,`R,PRESS`"
Data "DATA 33,`LD`,`R,K`"
Data "DATA 34,`SKP`,`R`"
Data "DATA 35,`SKNP`,`R`"
Data "DATA 36,`DRAW`,`R,R,C`"
Data "DATA 37,`SPRT`,`R,R,C`"
Data "DATA 38,`PSET`,`R,R,C`"
Data "DATA 39,`SAY`,``"
Data "DATA 40,`PAL`,``"
Data "DATA 41,`VSYNC`,``"
Data "DATA 42,`JP`,`I`"
Data "DATA 43,`CALL`,`I`"
Data "DATA 44,`CLS`,``"
Data "DATA 45,`HALT`,``"
Data "DATA 46,`TUNE`,``"
Data "DATA -1,``,``"
Data "FOR tk = 1 TO nOps: opLen(tk) = PatBytes(opPat(tk)) + 1: NEXT"
Data ""
Data "' ---- The game ----"
Data "READ gameName"
Data "READ romLen"
Data "j = 0"
Data "DO"
Data "    READ sl"
Data "    IF sl = `~END~` THEN EXIT DO"
Data "    FOR tk = 1 TO LEN(sl) STEP 2"
Data "        IF j <= 65535 THEN romB(j) = VAL(`&H` + MID$(sl, tk, 2)): j = j + 1"
Data "    NEXT"
Data "LOOP"
Data "{{GAME}}"
Data ""
Data "SCREEN _NEWIMAGE(WW, WH, 32)"
Data "_SCREENMOVE _MIDDLE"
Data "emImg = _NEWIMAGE(128, 128, 32)"
Data "BuildFont"
Data ""
Data "' No game built in: take a .csy from the command line (drag and drop) or ask"
Data "IF romLen = 0 THEN"
Data "    f = COMMAND$(1)"
Data "    IF f = `` THEN f = _OPENFILEDIALOG$(`Choose a Chipsy game`, ``, `*.csy`, `Chipsy ROMs`)"
Data "    IF f = `` THEN SYSTEM"
Data "    IF NOT LoadRom(f) THEN"
Data "        _TITLE `ChipsyPlayer`"
Data "        CLS"
Data "        COLOR _RGB32(255, 140, 120)"
Data "        _PRINTSTRING (20, 20), `Couldn't open ` + f"
Data "        _PRINTSTRING (20, 40), `Press a key to quit.`"
Data "        _DISPLAY"
Data "        SLEEP"
Data "        SYSTEM"
Data "    END IF"
Data "    gameName = FileTitle(f)"
Data "END IF"
Data "IF gameName = `` THEN gameName = `ChipsyPlayer`"
Data "_TITLE gameName"
Data ""
Data "StartGame"
Data "Toastit `Arrows move   Z: next   F11: full screen   Esc: quit`"
Data ""
Data "DIM k, w, m AS _MEM, o AS _OFFSET, cl(2) AS _UNSIGNED LONG, i"
Data "DO"
Data "    DO"
Data "        k = _KEYHIT"
Data "        IF k = 0 THEN EXIT DO"
Data "        IF k = 27 THEN SYSTEM"
Data "        IF k = 15360 THEN StartGame"
Data "        IF k = 34048 THEN ToggleFull"
Data "        IF k = 13 AND (_KEYDOWN(100308) OR _KEYDOWN(100307)) THEN ToggleFull"
Data "    LOOP"
Data ""
Data "    PlayFrame"
Data ""
Data "    ' the console screen, scaled up to the window"
Data "    FOR i = 0 TO 2: cl(i) = _RGB32(palR(i), palG(i), palB(i)): NEXT"
Data "    m = _MEMIMAGE(emImg)"
Data "    o = m.OFFSET"
Data "    FOR i = 0 TO 16383"
Data "        _MEMPUT m, o, cl(fb(i) MOD 3)"
Data "        o = o + 4"
Data "    NEXT"
Data "    _MEMFREE m"
Data "    _DEST emImg"
Data "    DrawSay"
Data "    _DEST 0"
Data "    _PUTIMAGE (0, 0)-(WW - 1, WH - 1), emImg"
Data ""
Data "    IF eState = 2 THEN"
Data "        LINE (0, WH - 30)-(WW - 1, WH - 1), _RGBA32(0, 0, 0, 220), BF"
Data "        COLOR _RGB32(255, 160, 120)"
Data "        _PRINTMODE _KEEPBACKGROUND"
Data "        _PRINTSTRING (10, WH - 23), `The game stopped. F2 starts it again.`"
Data "    ELSEIF TIMER < toastUntil THEN"
Data "        _PRINTMODE _KEEPBACKGROUND"
Data "        w = _PRINTWIDTH(toast) + 24"
Data "        LINE ((WW - w) \ 2, WH - 40)-((WW + w) \ 2, WH - 12), _RGBA32(0, 0, 0, 200), BF"
Data "        COLOR _RGB32(255, 255, 255)"
Data "        _PRINTSTRING ((WW - _PRINTWIDTH(toast)) \ 2, WH - 34), toast"
Data "    END IF"
Data "    _DISPLAY"
Data "    _LIMIT 60"
Data "LOOP"
Data ""
Data "' ============================================================"
Data "'  Player"
Data "' ============================================================"
Data "SUB StartGame"
Data "    DIM i"
Data "    FOR i = 0 TO 65535: em(i) = romB(i): NEXT"
Data "    FOR i = 0 TO 15: eV(i) = 0: NEXT"
Data "    epc = 0: eI = 0: esp = 0: eDT = 0: eST = 0: eTone = 36: musOn = 0"
Data "    pad = 0: latch = 0: prevPad = 0: eWait = 0: sayActive = 0"
Data "    randSeed = 12345"
Data "    palR(0) = 0: palG(0) = 0: palB(0) = 0"
Data "    palR(1) = 255: palG(1) = 255: palB(1) = 255"
Data "    palR(2) = 255: palG(2) = 80: palB(2) = 80"
Data "    EmClear 0"
Data "    eState = 1"
Data "END SUB"
Data ""
Data "SUB PlayFrame"
Data "    DIM c, r, s AS SINGLE, n, rate, freq AS SINGLE"
Data "    IF eState <> 1 THEN EXIT SUB"
Data "    pad = 0"
Data "    IF _KEYDOWN(18432) OR _KEYDOWN(119) OR _KEYDOWN(87) THEN pad = pad OR 1"
Data "    IF _KEYDOWN(20480) OR _KEYDOWN(115) OR _KEYDOWN(83) THEN pad = pad OR 2"
Data "    IF _KEYDOWN(19200) OR _KEYDOWN(97) OR _KEYDOWN(65) THEN pad = pad OR 4"
Data "    IF _KEYDOWN(19712) OR _KEYDOWN(100) OR _KEYDOWN(68) THEN pad = pad OR 8"
Data "    IF _KEYDOWN(122) OR _KEYDOWN(90) OR _KEYDOWN(32) OR _KEYDOWN(13) THEN pad = pad OR 16"
Data "    IF _KEYDOWN(120) OR _KEYDOWN(88) OR _KEYDOWN(100304) OR _KEYDOWN(100303) THEN pad = pad OR 32"
Data "    ' Alt+Enter is for full screen, not the A button"
Data "    IF _KEYDOWN(100308) OR _KEYDOWN(100307) THEN pad = pad AND NOT 16"
Data "    latch = latch OR (pad AND NOT prevPad)"
Data "    prevPad = pad"
Data "    IF sayActive THEN"
Data "        SayUpdate"
Data "    ELSEIF eWait THEN"
Data "        IF latch THEN"
Data "            FOR c = 0 TO 5"
Data "                IF latch AND _SHL(1, c) THEN eV(eWaitX) = c: EXIT FOR"
Data "            NEXT"
Data "            latch = 0: eWait = 0"
Data "        END IF"
Data "    ELSE"
Data "        FOR c = 1 TO BUDGET"
Data "            r = EmStep"
Data "            IF r OR sayActive OR eWait OR eState <> 1 THEN EXIT FOR"
Data "        NEXT"
Data "    END IF"
Data "    MusicTick"
Data "    IF eDT > 0 THEN eDT = eDT - 1"
Data "    IF eST > 0 THEN"
Data "        eST = eST - 1"
Data "        rate = _SNDRATE"
Data "        freq = 55 * 2 ^ (eTone / 12)"
Data "        DO WHILE _SNDRAWLEN < .05"
Data "            FOR n = 1 TO 128"
Data "                phase = phase + freq / rate"
Data "                IF phase >= 1 THEN phase = phase - 1"
Data "                IF phase < .5 THEN s = .12 ELSE s = -.12"
Data "                _SNDRAW s"
Data "            NEXT"
Data "        LOOP"
Data "    END IF"
Data "END SUB"
Data ""
Data "SUB ToggleFull"
Data "    fullOn = NOT fullOn"
Data "    IF fullOn THEN _FULLSCREEN _SQUAREPIXELS ELSE _FULLSCREEN _OFF"
Data "END SUB"
Data ""
Data "FUNCTION LoadRom (f AS STRING)"
Data "    DIM fh, s AS STRING, i"
Data "    LoadRom = 0"
Data "    IF NOT _FILEEXISTS(f) THEN EXIT FUNCTION"
Data "    fh = FREEFILE"
Data "    OPEN f FOR BINARY AS #fh"
Data "    romLen = LOF(fh)"
Data "    IF romLen < 1 OR romLen > 65536 THEN CLOSE #fh: romLen = 0: EXIT FUNCTION"
Data "    s = SPACE$(romLen)"
Data "    GET #fh, 1, s"
Data "    CLOSE #fh"
Data "    FOR i = 0 TO 65535: romB(i) = 0: NEXT"
Data "    FOR i = 1 TO romLen: romB(i - 1) = ASC(s, i): NEXT"
Data "    LoadRom = -1"
Data "END FUNCTION"
Data ""
Data "' `D:\Games\My Game.csy` -> `My Game`"
Data "FUNCTION FileTitle$ (f AS STRING)"
Data "    DIM i, s AS STRING"
Data "    s = f"
Data "    FOR i = LEN(s) TO 1 STEP -1"
Data "        IF MID$(s, i, 1) = `\` OR MID$(s, i, 1) = `/` THEN s = MID$(s, i + 1): EXIT FOR"
Data "    NEXT"
Data "    i = _INSTRREV(s, `.`)"
Data "    IF i > 1 THEN s = LEFT$(s, i - 1)"
Data "    FileTitle = s"
Data "END FUNCTION"
Data ""
Data "SUB Toastit (t AS STRING)"
Data "    toast = t: toastUntil = TIMER + 4"
Data "END SUB"
Data ""
Data "' ============================================================"
Data "'  The CHIPSY console (from ChipsyForge)"
Data "' ============================================================"
Data "FUNCTION H2$ (v)"
Data "    H2 = RIGHT$(`0` + HEX$(v AND 255), 2)"
Data "END FUNCTION"
Data ""
Data "FUNCTION H4$ (v)"
Data "    H4 = RIGHT$(`000` + HEX$(v AND 65535), 4)"
Data "END FUNCTION"
Data ""
Data "FUNCTION PatCount (p AS STRING)"
Data "    DIM i, n"
Data "    IF p = `` THEN PatCount = 0: EXIT FUNCTION"
Data "    n = 1"
Data "    FOR i = 1 TO LEN(p)"
Data "        IF MID$(p, i, 1) = `,` THEN n = n + 1"
Data "    NEXT"
Data "    PatCount = n"
Data "END FUNCTION"
Data ""
Data "FUNCTION PatPart$ (p AS STRING, j)"
Data "    DIM i, n, cur AS STRING, c AS STRING"
Data "    n = 1"
Data "    FOR i = 1 TO LEN(p)"
Data "        c = MID$(p, i, 1)"
Data "        IF c = `,` THEN"
Data "            IF n = j THEN PatPart = cur: EXIT FUNCTION"
Data "            n = n + 1: cur = ``"
Data "        ELSE"
Data "            cur = cur + c"
Data "        END IF"
Data "    NEXT"
Data "    IF n = j THEN PatPart = cur ELSE PatPart = ``"
Data "END FUNCTION"
Data ""
Data "FUNCTION PatBytes (p AS STRING)"
Data "    DIM j, n, t AS STRING"
Data "    n = 0"
Data "    FOR j = 1 TO PatCount(p)"
Data "        t = PatPart(p, j)"
Data "        IF t = `R` OR t = `B` OR t = `C` THEN n = n + 1"
Data "        IF t = `A` THEN n = n + 2"
Data "    NEXT"
Data "    PatBytes = n"
Data "END FUNCTION"
Data ""
Data "SUB EmClear (c)"
Data "    DIM i"
Data "    FOR i = 0 TO 16383: fb(i) = c: NEXT"
Data "END SUB"
Data ""
Data "SUB EmFault (m AS STRING, at)"
Data "    eState = 2"
Data "    epc = at"
Data "    Toastit m + ` at $` + H4(at) + ` - paused`"
Data "END SUB"
Data ""
Data "FUNCTION RdB"
Data "    RdB = em(epc)"
Data "    epc = (epc + 1) AND 65535"
Data "END FUNCTION"
Data ""
Data "FUNCTION ERnd"
Data "    randSeed = (randSeed * 1103515245 + 12345) AND &H7FFFFFFF"
Data "    ERnd = (randSeed \ 65536) AND 255"
Data "END FUNCTION"
Data ""
Data "SUB ESkip"
Data "    DIM k, n"
Data "    k = opIdx(em(epc))"
Data "    n = 1"
Data "    IF k > 0 THEN n = opLen(k)"
Data "    epc = (epc + n) AND 65535"
Data "END SUB"
Data ""
Data "SUB EBlit (x0, y0, c, opaque)"
Data "    DIM r, k, b, x, y"
Data "    FOR r = 0 TO 7"
Data "        b = em((eI + r) AND 65535)"
Data "        y = y0 + r"
Data "        IF y >= 128 THEN EXIT FOR"
Data "        FOR k = 0 TO 7"
Data "            x = x0 + k"
Data "            IF x >= 128 THEN EXIT FOR"
Data "            IF b AND _SHR(128, k) THEN"
Data "                fb(y * 128 + x) = c"
Data "            ELSEIF opaque THEN"
Data "                fb(y * 128 + x) = 0"
Data "            END IF"
Data "        NEXT"
Data "    NEXT"
Data "END SUB"
Data ""
Data "FUNCTION EmStep"
Data "    DIM st, op, x, y, k, a, c, f, r, i, v, down"
Data "    EmStep = 0"
Data "    st = epc"
Data "    op = RdB"
Data "    SELECT CASE op"
Data "        CASE &H0"
Data "        CASE &H1: c = RdB: EmClear c MOD 3"
Data "        CASE &H2C: EmClear 0"
Data "        CASE &H2"
Data "            IF esp = 0 THEN EmFault `RET with nothing to return to`, st: EmStep = -1: EXIT FUNCTION"
Data "            esp = esp - 1: epc = eStack(esp)"
Data "        CASE &H3, &H4"
Data "            a = RdB * 256: a = a + RdB"
Data "            IF op = &H4 THEN"
Data "                IF esp >= 64 THEN EmFault `Stack overflow (too many CALLs)`, st: EmStep = -1: EXIT FUNCTION"
Data "                eStack(esp) = epc: esp = esp + 1"
Data "            END IF"
Data "            epc = a"
Data "        CASE &H5, &H6"
Data "            x = RdB AND 15: k = RdB"
Data "            IF (eV(x) = k) = (op = &H5) THEN ESkip"
Data "        CASE &H7, &H8"
Data "            x = RdB AND 15: y = RdB AND 15"
Data "            IF (eV(x) = eV(y)) = (op = &H7) THEN ESkip"
Data "        CASE &H9: x = RdB AND 15: eV(x) = RdB"
Data "        CASE &HA: x = RdB AND 15: eV(x) = eV(RdB AND 15)"
Data "        CASE &HB: x = RdB AND 15: eV(x) = (eV(x) + RdB) AND 255"
Data "        CASE &HC TO &H11"
Data "            x = RdB AND 15: y = RdB AND 15"
Data "            SELECT CASE op"
Data "                CASE &HC: r = eV(x) + eV(y): eV(x) = r AND 255: eV(15) = r \ 256"
Data "                CASE &HD"
Data "                    f = 0: IF eV(x) >= eV(y) THEN f = 1"
Data "                    eV(x) = (eV(x) - eV(y)) AND 255: eV(15) = f"
Data "                CASE &HE"
Data "                    f = 0: IF eV(y) >= eV(x) THEN f = 1"
Data "                    eV(x) = (eV(y) - eV(x)) AND 255: eV(15) = f"
Data "                CASE &HF: eV(x) = eV(x) OR eV(y)"
Data "                CASE &H10: eV(x) = eV(x) AND eV(y)"
Data "                CASE &H11: eV(x) = eV(x) XOR eV(y)"
Data "            END SELECT"
Data "        CASE &H12: x = RdB AND 15: f = eV(x) AND 1: eV(x) = eV(x) \ 2: eV(15) = f"
Data "        CASE &H13: x = RdB AND 15: f = eV(x) \ 128: eV(x) = (eV(x) * 2) AND 255: eV(15) = f"
Data "        CASE &H14: x = RdB AND 15: eV(x) = ERnd AND RdB"
Data "        CASE &H15: a = RdB * 256: a = a + RdB: eI = a"
Data "        CASE &H16: x = RdB AND 15: eI = (eI + eV(x)) AND 65535"
Data "        CASE &H17: eI = em(eI) * 256 + em((eI + 1) AND 65535)"
Data "        CASE &H18"
Data "            x = RdB AND 15"
Data "            FOR i = 0 TO x: em((eI + i) AND 65535) = eV(i): NEXT"
Data "        CASE &H19"
Data "            x = RdB AND 15"
Data "            FOR i = 0 TO x: eV(i) = em((eI + i) AND 65535): NEXT"
Data "        CASE &H1A"
Data "            x = RdB AND 15: v = eV(x)"
Data "            em(eI) = v \ 100: em((eI + 1) AND 65535) = (v \ 10) MOD 10: em((eI + 2) AND 65535) = v MOD 10"
Data "        CASE &H1B: x = RdB AND 15: eV(x) = eDT"
Data "        CASE &H1C: x = RdB AND 15: eDT = eV(x)"
Data "        CASE &H1D: x = RdB AND 15: eST = eV(x)"
Data "        CASE &H1E: x = RdB AND 15: eTone = eV(x)"
Data "        CASE &H1F: x = RdB AND 15: eV(x) = pad"
Data "        CASE &H20: x = RdB AND 15: eV(x) = latch: latch = 0"
Data "        CASE &H21: x = RdB AND 15: latch = 0: eWait = -1: eWaitX = x"
Data "        CASE &H22, &H23"
Data "            x = RdB AND 15"
Data "            down = 0"
Data "            IF eV(x) < 6 THEN down = ((pad AND _SHL(1, eV(x))) <> 0)"
Data "            IF down = (op = &H22) THEN ESkip"
Data "        CASE &H24, &H25, &H26"
Data "            x = RdB AND 15: y = RdB AND 15: c = RdB MOD 3"
Data "            IF op = &H26 THEN"
Data "                IF eV(x) < 128 AND eV(y) < 128 THEN fb(eV(y) * 128 + eV(x)) = c"
Data "            ELSE"
Data "                EBlit eV(x), eV(y), c, (op = &H24)"
Data "            END IF"
Data "        CASE &H27: SayStart eI"
Data "        CASE &H28"
Data "            FOR i = 0 TO 2"
Data "                palR(i) = em((eI + i * 3) AND 65535)"
Data "                palG(i) = em((eI + i * 3 + 1) AND 65535)"
Data "                palB(i) = em((eI + i * 3 + 2) AND 65535)"
Data "            NEXT"
Data "        CASE &H29: EmStep = -1"
Data "        CASE &H2A: epc = eI"
Data "        CASE &H2B"
Data "            IF esp >= 64 THEN EmFault `Stack overflow (too many CALLs)`, st: EmStep = -1: EXIT FUNCTION"
Data "            eStack(esp) = epc: esp = esp + 1: epc = eI"
Data "        CASE &H2D"
Data "            epc = st: eState = 2: Toastit `The program stopped (HALT)`: EmStep = -1"
Data "        CASE &H2E"
Data "            musPtr = eI: musLeft = 0: musOn = -1"
Data "        CASE ELSE"
Data "            EmFault `Unknown instruction $` + H2(op), st: EmStep = -1"
Data "    END SELECT"
Data "END FUNCTION"
Data ""
Data "SUB SayAdd (s AS STRING)"
Data "    IF sayLines < 200 THEN sayLines = sayLines + 1: sayLine(sayLines) = s"
Data "END SUB"
Data ""
Data "SUB SayStart (a)"
Data "    DIM t AS STRING, i, c, wd AS STRING, ln AS STRING, ch AS STRING"
Data "    t = ``"
Data "    i = a"
Data "    DO WHILE em(i AND 65535) <> 0 AND LEN(t) < 2000"
Data "        t = t + CHR$(em(i AND 65535)): i = i + 1"
Data "    LOOP"
Data "    sayLines = 0: ln = ``: wd = ``"
Data "    FOR i = 1 TO LEN(t) + 1"
Data "        IF i > LEN(t) THEN ch = ` ` ELSE ch = MID$(t, i, 1)"
Data "        IF ch = ` ` OR ch = `|` THEN"
Data "            DO WHILE LEN(wd) > 14"
Data "                IF ln <> `` THEN SayAdd ln: ln = ``"
Data "                SayAdd LEFT$(wd, 14): wd = MID$(wd, 15)"
Data "            LOOP"
Data "            IF wd <> `` THEN"
Data "                IF ln = `` THEN"
Data "                    ln = wd"
Data "                ELSEIF LEN(ln) + 1 + LEN(wd) <= 14 THEN"
Data "                    ln = ln + ` ` + wd"
Data "                ELSE"
Data "                    SayAdd ln: ln = wd"
Data "                END IF"
Data "            END IF"
Data "            wd = ``"
Data "            IF ch = `|` THEN SayAdd ln: ln = ``"
Data "        ELSE"
Data "            c = ASC(ch)"
Data "            IF c < 32 OR c > 126 THEN ch = `?`"
Data "            wd = wd + ch"
Data "        END IF"
Data "    NEXT"
Data "    IF ln <> `` THEN SayAdd ln"
Data "    IF sayLines = 0 THEN SayAdd ``"
Data "    sayPage = 0: sayShown = 0"
Data "    sayActive = -1"
Data "    latch = 0"
Data "END SUB"
Data ""
Data "FUNCTION SayPageChars"
Data "    DIM i, n"
Data "    n = 0"
Data "    FOR i = sayPage * 3 + 1 TO sayPage * 3 + 3"
Data "        IF i <= sayLines THEN n = n + LEN(sayLine(i))"
Data "    NEXT"
Data "    SayPageChars = n"
Data "END FUNCTION"
Data ""
Data "SUB SayUpdate"
Data "    IF sayShown < SayPageChars THEN sayShown = sayShown + 1 ' typewriter: a letter a frame"
Data "    IF latch AND 48 THEN ' A or B"
Data "        IF sayShown < SayPageChars THEN"
Data "            sayShown = SayPageChars"
Data "        ELSEIF (sayPage + 1) * 3 < sayLines THEN"
Data "            sayPage = sayPage + 1: sayShown = 0"
Data "        ELSE"
Data "            sayActive = 0"
Data "        END IF"
Data "    END IF"
Data "    latch = 0"
Data "END SUB"
Data ""
Data "SUB DrawSay"
Data "    DIM i, j, x, y, remain, c, row, col, b, ln AS STRING"
Data "    IF NOT sayActive THEN EXIT SUB"
Data "    LINE (2, 90)-(125, 125), _RGB32(0, 0, 0), BF"
Data "    LINE (3, 91)-(124, 124), _RGB32(255, 255, 255), B"
Data "    remain = sayShown"
Data "    FOR j = 0 TO 2"
Data "        i = sayPage * 3 + 1 + j"
Data "        IF i <= sayLines THEN"
Data "            ln = sayLine(i)"
Data "            IF remain < LEN(ln) THEN ln = LEFT$(ln, remain)"
Data "            remain = remain - LEN(ln)"
Data "            y = 95 + j * 9"
Data "            FOR c = 1 TO LEN(ln)"
Data "                x = 8 + (c - 1) * 8"
Data "                FOR row = 0 TO 7"
Data "                    b = fontBits(ASC(ln, c), row)"
Data "                    FOR col = 0 TO 7"
Data "                        IF b AND _SHR(128, col) THEN PSET (x + col, y + row), _RGB32(255, 255, 255)"
Data "                    NEXT"
Data "                NEXT"
Data "            NEXT"
Data "        END IF"
Data "    NEXT"
Data "    IF sayShown >= SayPageChars AND (TIMER * 3) MOD 2 = 0 THEN"
Data "        LINE (117, 119)-(121, 119), _RGB32(255, 255, 255)"
Data "        LINE (118, 120)-(120, 120), _RGB32(255, 255, 255)"
Data "        PSET (119, 121), _RGB32(255, 255, 255)"
Data "    END IF"
Data "END SUB"
Data ""
Data "SUB BuildFont"
Data "    DIM img, c, x, y, b"
Data "    img = _NEWIMAGE(8, 8, 32)"
Data "    _DEST img"
Data "    _FONT 8"
Data "    _SOURCE img"
Data "    FOR c = 32 TO 126"
Data "        CLS , _RGB32(0, 0, 0)"
Data "        COLOR _RGB32(255, 255, 255), _RGB32(0, 0, 0)"
Data "        _PRINTSTRING (0, 0), CHR$(c)"
Data "        FOR y = 0 TO 7"
Data "            b = 0"
Data "            FOR x = 0 TO 7"
Data "                IF _RED32(POINT(x, y)) > 128 THEN b = b OR _SHR(128, x)"
Data "            NEXT"
Data "            fontBits(c, y) = b"
Data "        NEXT"
Data "    NEXT"
Data "    _DEST 0: _SOURCE 0"
Data "    _FREEIMAGE img"
Data "END SUB"
Data ""
Data "SUB MusicTick"
Data "    DIM p"
Data "    IF NOT musOn THEN EXIT SUB"
Data "    IF musLeft <= 0 THEN"
Data "        p = em(musPtr AND 65535)"
Data "        IF p = 255 THEN musOn = 0: EXIT SUB"
Data "        musLeft = em((musPtr + 1) AND 65535)"
Data "        IF musLeft < 1 THEN musLeft = 1"
Data "        musPtr = (musPtr + 2) AND 65535"
Data "        IF p = 254 THEN"
Data "            eST = 0"
Data "        ELSE"
Data "            eTone = p: eST = musLeft - 1"
Data "        END IF"
Data "    END IF"
Data "    musLeft = musLeft - 1"
Data "END SUB"
Data "~END~"

Screen _NewImage(SW, SH, 32)
_ScreenMove _Middle
_Title "ChipsyStudio"
emImg = _NewImage(128, 128, 32)
roomImg = _NewImage(128, 128, 32)
BuildFont
LoadSample
gateR = -1
curTab = TAB_ROOMS: selTile = 1: selSpr = 1: lastType = O_NPC: lastNeed = 0

Dim k, w
Do
    wheel = 0
    Do While _MouseInput
        wheel = wheel + _MouseWheel
    Loop
    mx = _MouseX: my = _MouseY
    mb1 = _MouseButton(1): mb2 = _MouseButton(2)
    click1 = (mb1 And Not wasB1): click2 = (mb2 And Not wasB2)
    wasB1 = mb1: wasB2 = mb2
    claimed = 0
    aniTick = Int(Timer / .4) Mod 2 ' preview frame, swaps every 0.4 s like the console
    showFr = aniTick

    Do
        k = _KeyHit
        If k = 0 Then Exit Do
        If k > 0 Then HandleKey k
    Loop

    Cls , _RGB32(24, 24, 32)
    _PrintMode _KeepBackground
    DrawTopBar
    Select Case curTab
        Case TAB_ART: ArtTab
        Case TAB_ROOMS: RoomsTab
        Case TAB_GAME: GameTab
        Case TAB_PLAY: PlayTab
    End Select
    If click1 And Not claimed Then focus = 0

    If Timer < toastUntil Then
        w = _PrintWidth(toast) + 30
        Line ((SW - w) \ 2, SH - 46)-((SW + w) \ 2, SH - 16), _RGBA32(0, 0, 0, 225), BF
        Line ((SW - w) \ 2, SH - 46)-((SW + w) \ 2, SH - 16), _RGB32(240, 170, 60), B
        Color _RGB32(255, 220, 140)
        _PrintString ((SW - _PrintWidth(toast)) \ 2, SH - 39), toast
    End If
    _Display
    _Limit 60
Loop

' ============================================================
'  Keys and text editing
' ============================================================
Sub HandleKey (k)
    If curTab = TAB_PLAY Then
        If k = 27 Then eState = 0: curTab = TAB_ROOMS
        Exit Sub
    End If
    If focus > 0 Then EditFocus k: Exit Sub
    If CtrlIs(k, "s") Then SaveProject: Exit Sub
    If CtrlIs(k, "o") Then OpenProject: Exit Sub
    If CtrlIs(k, "n") Then NewProject: Exit Sub
    If CtrlIs(k, "e") Then ExportRom: Exit Sub
    If k = 16128 Then StartPlay ' F5
End Sub

Function GetFocusText$
    Select Case focus
        Case 1: GetFocusText = gTitle
        Case 2: GetFocusText = gEnd
        Case 3
            If selObj >= 0 And selObj < nObj(selRoom) Then GetFocusText = oD(selRoom, selObj) Else GetFocusText = ""
        Case 4
            If selObj >= 0 And selObj < nObj(selRoom) Then GetFocusText = oD2(selRoom, selObj) Else GetFocusText = ""
        Case 5: GetFocusText = gTune1
        Case 6: GetFocusText = gTune2
        Case 7
            If selObj >= 0 And selObj < nObj(selRoom) Then GetFocusText = oRt(selRoom, selObj) Else GetFocusText = ""
        Case Else: GetFocusText = ""
    End Select
End Function

Sub SetFocusText (t As String)
    Select Case focus
        Case 1: gTitle = t
        Case 2: gEnd = t
        Case 3
            If selObj >= 0 And selObj < nObj(selRoom) Then oD(selRoom, selObj) = t
        Case 4
            If selObj >= 0 And selObj < nObj(selRoom) Then oD2(selRoom, selObj) = t
        Case 5: gTune1 = t
        Case 6: gTune2 = t
        Case 7
            If selObj >= 0 And selObj < nObj(selRoom) Then oRt(selRoom, selObj) = t
    End Select
    dirty = -1
End Sub

Sub EditFocus (k)
    Dim t As String
    t = GetFocusText
    If k = 27 Then focus = 0: Exit Sub
    If k = 8 Then
        If Len(t) > 0 Then t = Left$(t, Len(t) - 1)
    ElseIf k = 13 Then
        If Len(t) < 400 Then t = t + "|"
    ElseIf k >= 32 And k <= 126 Then
        If Len(t) < 400 Then t = t + Chr$(k)
    Else
        Exit Sub
    End If
    SetFocusText t
End Sub

' A text box. | in the text shows as a line break.
Sub TextBox (x, y, w, h, id, t As String)
    Dim cols, i, ch As String, cx, cy, lineW
    If Inside(x, y, w, h) And click1 Then focus = id: claimed = -1
    Line (x, y)-(x + w - 1, y + h - 1), _RGB32(12, 12, 18), BF
    If focus = id Then
        Line (x, y)-(x + w - 1, y + h - 1), _RGB32(240, 170, 60), B
    Else
        Line (x, y)-(x + w - 1, y + h - 1), _RGB32(80, 80, 100), B
    End If
    cols = (w - 12) \ 8
    cx = 0: cy = 0
    Color _RGB32(235, 235, 240)
    For i = 1 To Len(t)
        ch = Mid$(t, i, 1)
        If ch = "|" Then
            cx = 0: cy = cy + 1
        Else
            If cx >= cols Then cx = 0: cy = cy + 1
            If y + 6 + cy * 16 < y + h - 16 Then _PrintString (x + 6 + cx * 8, y + 6 + cy * 16), ch
            cx = cx + 1
        End If
    Next
    If focus = id And (Timer * 2) Mod 2 = 0 Then
        If cx >= cols Then cx = 0: cy = cy + 1
        If y + 6 + cy * 16 < y + h - 16 Then Line (x + 6 + cx * 8, y + 6 + cy * 16)-(x + 7 + cx * 8, y + 20 + cy * 16), _RGB32(255, 255, 255), BF
    End If
End Sub

Function Spin (x, y, lbl As String, v, lo, hi, shown As String)
    Dim nv
    nv = v
    Txt x, y + 4, lbl, _RGB32(180, 180, 195)
    Txt x + 120, y + 4, shown, _RGB32(255, 255, 255)
    If Btn(x + 250, y, 28, 24, "-", 0) Then nv = nv - 1
    If Btn(x + 282, y, 28, 24, "+", 0) Then nv = nv + 1
    If Inside(x + 250, y, 60, 24) And (click1 Or click2) Then claimed = -1
    If nv < lo Then nv = hi
    If nv > hi Then nv = lo
    Spin = nv
End Function

Function Num$ (v)
    Num = LTrim$(Str$(v))
End Function

' ============================================================
'  Pictures
' ============================================================
Function PalCol~& (r, c)
    PalCol = _RGB32(rPal(r, c, 0), rPal(r, c, 1), rPal(r, c, 2))
End Function

' kind 0 = tile, 1 = sprite. Draw 8x8 at pixel size s.
Sub DrawBits (x, y, kind, idx, s, fg As _Unsigned Long, bg As _Unsigned Long, opaque)
    Dim r, c, b
    For r = 0 To 7
        b = FrameBits(kind, idx, r, showFr)
        For c = 0 To 7
            If b And _ShR(128, c) Then
                Line (x + c * s, y + r * s)-(x + c * s + s - 1, y + r * s + s - 1), fg, BF
            ElseIf opaque Then
                Line (x + c * s, y + r * s)-(x + c * s + s - 1, y + r * s + s - 1), bg, BF
            End If
        Next
    Next
End Sub

' Compose a room into roomImg (128 x 128), the way the console will show it
Sub RenderRoom (r, withObjects)
    Dim m As _MEM, o As _Offset, buf(16383) As _Unsigned _Byte, cl(2) As _Unsigned Long
    Dim x, y, t, row, col, b, i, px, py, s
    For y = 0 To 15
        For x = 0 To 15
            t = rMap(r, x, y)
            If t > 0 Then
                For row = 0 To 7
                    b = FrameBits(0, t, row, aniTick)
                    For col = 0 To 7
                        If b And _ShR(128, col) Then buf((y * 8 + row) * 128 + x * 8 + col) = 1
                    Next
                Next
            End If
        Next
    Next
    If withObjects Then
        For i = 0 To nObj(r) - 1
            s = oS(r, i)
            If s >= 0 And s <= 31 Then
                For row = 0 To 7
                    b = FrameBits(1, s, row, aniTick)
                    For col = 0 To 7
                        If b And _ShR(128, col) Then buf((oY(r, i) * 8 + row) * 128 + oX(r, i) * 8 + col) = 2
                    Next
                Next
            End If
        Next
        If startR = r Then
            For row = 0 To 7
                b = FrameBits(1, 0, row, aniTick)
                For col = 0 To 7
                    If b And _ShR(128, col) Then buf((startY * 8 + row) * 128 + startX * 8 + col) = 2
                Next
            Next
        End If
    End If
    For i = 0 To 2: cl(i) = PalCol(r, i): Next
    m = _MemImage(roomImg)
    o = m.OFFSET
    For i = 0 To 16383
        _MemPut m, o, cl(buf(i))
        o = o + 4
    Next
    _MemFree m
End Sub

' ============================================================
'  Top bar
' ============================================================
Sub DrawTopBar
    Dim x, t As String
    Line (0, 0)-(SW - 1, 39), _RGB32(16, 16, 22), BF
    If Btn(10, 7, 86, 26, "Art", curTab = TAB_ART) Then curTab = TAB_ART
    If Btn(100, 7, 86, 26, "Rooms", curTab = TAB_ROOMS) Then curTab = TAB_ROOMS
    If Btn(190, 7, 86, 26, "Game", curTab = TAB_GAME) Then curTab = TAB_GAME
    If Btn(280, 7, 96, 26, "> Play F5", curTab = TAB_PLAY) Then StartPlay
    If curTab <> TAB_PLAY Then eState = 0
    x = SW - 6 * 92 - 8
    If Btn(x, 7, 88, 26, "New", 0) Then NewProject
    If Btn(x + 92, 7, 88, 26, "Sample", 0) Then LoadSample: Toastit "Loaded the Lost Kitten sample"
    If Btn(x + 184, 7, 88, 26, "Open", 0) Then OpenProject
    If Btn(x + 276, 7, 88, 26, "Save", 0) Then SaveProject
    If Btn(x + 368, 7, 88, 26, "Export ROM", 0) Then ExportRom
    If Btn(x + 460, 7, 88, 26, "Export src", 0) Then ExportSource
End Sub

' ============================================================
'  Art tab
' ============================================================
Sub ArtTab
    Dim i, k, x, y, r, c, gx, gy, cs, b, bit, fg As _Unsigned Long, bg As _Unsigned Long, kind, idx, first
    If Btn(20, 50, 100, 26, "Tiles", artMode = 0) Then artMode = 0
    If Btn(124, 50, 100, 26, "Sprites", artMode = 1) Then artMode = 1
    kind = artMode
    bg = PalCol(selRoom, 0)
    If kind = 0 Then fg = PalCol(selRoom, 1) Else fg = PalCol(selRoom, 2)
    If kind = 0 Then first = 1 Else first = 0
    showFr = aniTick
    For i = first To 31
        k = i - first
        x = 20 + (k Mod 8) * 56: y = 90 + (k \ 8) * 56
        Line (x, y)-(x + 51, y + 51), bg, BF
        DrawBits x + 2, y + 2, kind, i, 6, fg, bg, 0
        If kind = 0 Then
            If tileSolid(i) Then Line (x, y)-(x + 51, y + 51), _RGB32(230, 80, 80), B
        End If
        If (kind = 0 And i = selTile) Or (kind = 1 And i = selSpr) Then
            Line (x - 2, y - 2)-(x + 53, y + 53), _RGB32(240, 170, 60), B
            Line (x - 3, y - 3)-(x + 54, y + 54), _RGB32(240, 170, 60), B
        End If
        Txt x + 2, y + 38, Num(i), _RGB32(120, 120, 140)
        If Inside(x, y, 52, 52) And click1 Then
            If kind = 0 Then selTile = i Else selSpr = i
        End If
    Next
    If kind = 0 Then
        Txt 20, 330, "Tiles are drawn in the room's colour 1.", _RGB32(150, 150, 165)
        Txt 20, 348, "A red outline means solid (walls, trees...).", _RGB32(150, 150, 165)
        Txt 20, 366, "Tile 0 is the empty floor.", _RGB32(150, 150, 165)
        Txt 20, 384, "Animated ones move here, as they will in the game.", _RGB32(150, 150, 165)
    Else
        Txt 20, 330, "Sprites are drawn in the room's colour 2.", _RGB32(150, 150, 165)
        Txt 20, 348, "Sprite 0 is the player.", _RGB32(150, 150, 165)
        Txt 20, 366, "Use the others for characters, items, doors...", _RGB32(150, 150, 165)
        Txt 20, 384, "Animated ones move here, as they will in the game.", _RGB32(150, 150, 165)
    End If
    selRoom = Spin(20, 410, "Colours from", selRoom, 0, nRooms - 1, "Room " + Num(selRoom))

    ' ---- the big editor ----
    If kind = 0 Then idx = selTile Else idx = selSpr
    gx = 520: gy = 90: cs = 44
    If kind = 0 Then
        Txt gx, 56, "Tile " + Num(idx), _RGB32(240, 170, 60)
    Else
        Txt gx, 56, "Sprite " + Num(idx), _RGB32(240, 170, 60)
        If idx = 0 Then Txt gx + 90, 56, "(the player)", _RGB32(150, 150, 165)
    End If
    If IsAnim(kind, idx) = 0 Then editFr = 0
    If IsAnim(kind, idx) Then Txt gx + 240, 56, "editing frame" + Str$(editFr + 1), _RGB32(150, 150, 165)
    Line (gx - 2, gy - 2)-(gx + 8 * cs + 1, gy + 8 * cs + 1), _RGB32(240, 170, 60), B
    For r = 0 To 7
        b = GetBits(kind, idx, r)
        For c = 0 To 7
            x = gx + c * cs: y = gy + r * cs
            bit = _ShR(128, c)
            If b And bit Then
                Line (x, y)-(x + cs - 2, y + cs - 2), fg, BF
            Else
                Line (x, y)-(x + cs - 2, y + cs - 2), bg, BF
            End If
            If Inside(x, y, cs, cs) Then
                If click1 Then paintVal = ((b And bit) = 0)
                If mb1 Then
                    If paintVal Then b = b Or bit Else b = b And Not bit
                ElseIf mb2 Then
                    b = b And Not bit
                End If
                If mb1 Or mb2 Then SetBits kind, idx, r, b: dirty = -1
            End If
        Next
    Next
    y = gy + 8 * cs + 14
    Txt gx, y, "Left: draw   Right: rub out", _RGB32(150, 150, 165)
    y = y + 26
    If Btn(gx, y, 80, 26, "Clear", 0) Then ArtOp kind, idx, 0
    If Btn(gx + 84, y, 80, 26, "Invert", 0) Then ArtOp kind, idx, 1
    If Btn(gx + 168, y, 80, 26, "Flip H", 0) Then ArtOp kind, idx, 2
    If Btn(gx + 252, y, 80, 26, "Flip V", 0) Then ArtOp kind, idx, 3
    If kind = 0 Then
        y = y + 34
        If tileSolid(idx) Then
            If Btn(gx, y, 160, 26, "Solid: YES", -1) Then tileSolid(idx) = 0: dirty = -1
        Else
            If Btn(gx, y, 160, 26, "Solid: no", 0) Then tileSolid(idx) = 1: dirty = -1
        End If
    End If
    ' actual size
    Txt 960, 56, "Actual size", _RGB32(150, 150, 165)
    Line (960, 80)-(960 + 8 * 4 + 7, 80 + 8 * 4 + 7), bg, BF
    showFr = aniTick
    DrawBits 964, 84, kind, idx, 4, fg, bg, 0
    ' ---- animation ----
    Txt 960, 140, "Animation", _RGB32(240, 170, 60)
    If IsAnim(kind, idx) Then
        If Btn(960, 164, 170, 26, "Animated: YES", -1) Then SetAnim kind, idx, 0
        If Btn(960, 196, 83, 26, "Frame 1", editFr = 0) Then editFr = 0
        If Btn(1047, 196, 83, 26, "Frame 2", editFr = 1) Then editFr = 1
        If Btn(960, 228, 170, 26, "Copy 1 to 2", 0) Then CopyFrame kind, idx
        ' both frames side by side
        Line (960, 266)-(999, 305), bg, BF
        showFr = 0: DrawBits 964, 270, kind, idx, 4, fg, bg, 0
        Line (1010, 266)-(1049, 305), bg, BF
        showFr = 1: DrawBits 1014, 270, kind, idx, 4, fg, bg, 0
        Txt 960, 312, "1", _RGB32(150, 150, 165): Txt 1010, 312, "2", _RGB32(150, 150, 165)
    Else
        If Btn(960, 164, 170, 26, "Animated: no", 0) Then SetAnim kind, idx, 1: editFr = 1
        Txt 960, 200, "Gives it a second frame;", _RGB32(150, 150, 165)
        Txt 960, 218, "the game swaps frames", _RGB32(150, 150, 165)
        Txt 960, 236, "every 0.4 seconds.", _RGB32(150, 150, 165)
    End If
End Sub

Function IsAnim (kind, idx)
    If kind = 0 Then IsAnim = tileAn(idx) Else IsAnim = sprAn(idx)
End Function

' Frame fr (0 or 1) of a tile or sprite; frame 2 falls back to frame 1
Function FrameBits (kind, idx, r, fr)
    If kind = 0 Then
        If fr = 1 And tileAn(idx) Then FrameBits = tileB2(idx, r) Else FrameBits = tileB(idx, r)
    Else
        If fr = 1 And sprAn(idx) Then FrameBits = sprB2(idx, r) Else FrameBits = sprB(idx, r)
    End If
End Function

' Turn animation on (frame 2 starts as a copy of frame 1) or off
Sub SetAnim (kind, idx, onOff)
    If kind = 0 Then tileAn(idx) = onOff Else sprAn(idx) = onOff
    If onOff Then CopyFrame kind, idx Else editFr = 0
    dirty = -1
End Sub

Sub CopyFrame (kind, idx)
    Dim r
    For r = 0 To 7
        If kind = 0 Then tileB2(idx, r) = tileB(idx, r) Else sprB2(idx, r) = sprB(idx, r)
    Next
    dirty = -1
End Sub

' Get/SetBits work on the frame being edited (editFr)
Sub SetBits (kind, idx, r, b)
    If editFr = 1 And IsAnim(kind, idx) Then
        If kind = 0 Then tileB2(idx, r) = b And 255 Else sprB2(idx, r) = b And 255
    Else
        If kind = 0 Then tileB(idx, r) = b And 255 Else sprB(idx, r) = b And 255
    End If
End Sub

Function GetBits (kind, idx, r)
    GetBits = FrameBits(kind, idx, r, editFr)
End Function

Sub ArtOp (kind, idx, op)
    Dim r, b, nb, c, tmp(7)
    For r = 0 To 7: tmp(r) = GetBits(kind, idx, r): Next
    For r = 0 To 7
        b = tmp(r)
        Select Case op
            Case 0: nb = 0
            Case 1: nb = b Xor 255
            Case 2
                nb = 0
                For c = 0 To 7
                    If b And _ShR(128, c) Then nb = nb Or _ShL(1, c)
                Next
            Case 3: nb = tmp(7 - r)
        End Select
        SetBits kind, idx, r, nb
    Next
    dirty = -1
End Sub

' ============================================================
'  Rooms tab
' ============================================================
Function ObjAt (r, x, y)
    Dim i
    ObjAt = -1
    For i = 0 To nObj(r) - 1
        If oX(r, i) = x And oY(r, i) = y Then ObjAt = i: Exit Function
    Next
End Function

Sub DeleteObj (r, n)
    Dim i
    For i = n To nObj(r) - 2
        oT(r, i) = oT(r, i + 1): oX(r, i) = oX(r, i + 1): oY(r, i) = oY(r, i + 1): oS(r, i) = oS(r, i + 1)
        oA(r, i) = oA(r, i + 1): oB(r, i) = oB(r, i + 1): oC(r, i) = oC(r, i + 1): oD(r, i) = oD(r, i + 1): oE(r, i) = oE(r, i + 1): oK(r, i) = oK(r, i + 1): oD2(r, i) = oD2(r, i + 1): oRt(r, i) = oRt(r, i + 1)
    Next
    nObj(r) = nObj(r) - 1
    selObj = -1: focus = 0: dirty = -1
End Sub

Sub AddRoom
    Dim x, y, c, i
    If nRooms >= MAXR Then Toastit "That's the limit of 32 rooms": Exit Sub
    For y = 0 To 15
        For x = 0 To 15
            rMap(nRooms, x, y) = 0
            If x = 0 Or y = 0 Or x = 15 Or y = 15 Then rMap(nRooms, x, y) = 1
        Next
    Next
    For c = 0 To 2
        For i = 0 To 2
            If nRooms > 0 Then rPal(nRooms, c, i) = rPal(nRooms - 1, c, i) Else rPal(nRooms, c, i) = 0
        Next
    Next
    If nRooms = 0 Then SetPreset 0, 1
    nObj(nRooms) = 0
    For i = 0 To 3: rEdge(nRooms, i) = -1: Next
    selRoom = nRooms: selObj = -1
    nRooms = nRooms + 1
    dirty = -1
End Sub

Sub RemoveLastRoom
    Dim r, i, j
    If nRooms <= 1 Then Exit Sub
    r = nRooms - 1
    nObj(r) = 0
    nRooms = r
    For i = 0 To nRooms - 1
        For j = 0 To nObj(i) - 1
            If oT(i, j) = O_EXIT And oA(i, j) = r Then oA(i, j) = 0
        Next
        For j = 0 To 3
            If rEdge(i, j) = r Then rEdge(i, j) = -1
        Next
    Next
    If startR = r Then startR = 0
    If selRoom >= nRooms Then selRoom = nRooms - 1
    selObj = -1: dirty = -1
End Sub

Sub SetPreset (r, n)
    Dim d As String, c, i
    Select Case n
        Case 1: d = "036074040150210110250235190" ' garden
        Case 2: d = "058044088200165232255222130" ' dusk
        Case 3: d = "038056140132200255255255255" ' sky
        Case 4: d = "015056015139172015202220159" ' pocket green
        Case 5: d = "040016016220110060255220120" ' ember
        Case Else: d = "000000000170170170255255255" ' mono
    End Select
    For c = 0 To 2
        For i = 0 To 2
            rPal(r, c, i) = Val(Mid$(d, (c * 3 + i) * 3 + 1, 3))
        Next
    Next
    dirty = -1
End Sub

Sub RoomsTab
    Dim r, x, y, cx, cy, gx, gy, cs, t, o, n, i, c, ew As String
    If selRoom >= nRooms Then selRoom = nRooms - 1
    ' ---- room list ----
    Txt 10, 48, "Rooms", _RGB32(240, 170, 60)
    For r = 0 To nRooms - 1
        x = 10 + (r Mod 4) * 32: y = 68 + (r \ 4) * 26
        If Btn(x, y, 30, 24, Num(r), r = selRoom) Then selRoom = r: selObj = -1: focus = 0
    Next
    y = 68 + ((nRooms + 3) \ 4) * 26 + 6
    If Btn(10, y, 126, 24, "+ Add room", 0) Then AddRoom
    If nRooms > 1 Then
        If Btn(10, y + 28, 126, 24, "- Last room", 0) Then RemoveLastRoom
    End If
    ' ---- walk-off edges ----
    y = y + 70
    Txt 10, y, "Walk off edge to", _RGB32(240, 170, 60)
    For i = 0 To 3
        EdgeButton 10, y + 22 + i * 28, i
    Next
    Txt 10, y + 138, "Click: next room", _RGB32(150, 150, 165)
    Txt 10, y + 156, "Right-click: back", _RGB32(150, 150, 165)

    ' ---- the room itself, 4x size ----
    gx = 148: gy = 48: cs = 32
    RenderRoom selRoom, -1
    Line (gx - 2, gy - 2)-(gx + 513, gy + 513), _RGB32(240, 170, 60), B
    _PutImage (gx, gy)-(gx + 511, gy + 511), roomImg
    ' where each edge leads
    For i = 0 To 3
        If rEdge(selRoom, i) >= 0 And rEdge(selRoom, i) < nRooms Then
            Select Case i
                Case 0: x = gx + 216: y = gy + 2
                Case 1: x = gx + 216: y = gy + 494
                Case 2: x = gx + 2: y = gy + 248
                Case 3: x = gx + 436: y = gy + 248
            End Select
            n = EdgeCheck(selRoom, i)
            If n = 0 Then
                Line (x, y)-(x + 73, y + 16), _RGB32(20, 20, 28), BF
                Txt x + 4, y, Mid$("NSWE", i + 1, 1) + " > room" + Str$(rEdge(selRoom, i)), _RGB32(130, 220, 255)
            Else
                If i = 3 Then x = gx + 250
                If i < 2 Then x = gx + 150
                If n = 1 Then ew = ": no gap in the wall" Else ew = ": gap is walled off there"
                ew = Mid$("NSWE", i + 1, 1) + " > room" + Str$(rEdge(selRoom, i)) + ew
                Line (x, y)-(x + Len(ew) * 8 + 7, y + 16), _RGB32(20, 20, 28), BF
                Txt x + 4, y, ew, _RGB32(255, 170, 90)
            End If
        End If
    Next
    ' marks for invisible objects, start square and the selection
    For i = 0 To nObj(selRoom) - 1
        x = gx + oX(selRoom, i) * cs: y = gy + oY(selRoom, i) * cs
        If oS(selRoom, i) < 0 Or oS(selRoom, i) > 31 Then
            Line (x + 3, y + 3)-(x + cs - 4, y + cs - 4), PalCol(selRoom, 2), B , &HCCCC
        End If
        ' type badge in the corner, so a wrong type stands out
        t = oT(selRoom, i)
        If t >= 1 And t <= 6 Then
            Line (x + cs - 11, y + cs - 17)-(x + cs - 1, y + cs - 1), _RGB32(20, 20, 28), BF
            Txt x + cs - 10, y + cs - 17, Left$(typeName(t), 1), TypeCol(t)
        End If
        If i = selObj Then Line (x - 1, y - 1)-(x + cs, y + cs), _RGB32(255, 255, 255), B
    Next
    ' the selected object's route, walked from its home square
    If selObj >= 0 And selObj < nObj(selRoom) Then
        If Moves(selRoom, selObj) Then
            cx = oX(selRoom, selObj): cy = oY(selRoom, selObj)
            For i = 0 To rtN - 1
                x = cx: y = cy
                Select Case rtStep(i)
                    Case 0: y = y - 1
                    Case 1: y = y + 1
                    Case 2: x = x - 1
                    Case 3: x = x + 1
                End Select
                If x >= 0 And x <= 15 And y >= 0 And y <= 15 Then
                    If tileSolid(rMap(selRoom, x, y)) = 0 Then cx = x: cy = y
                End If
                Line (gx + cx * cs + 12, gy + cy * cs + 12)-(gx + cx * cs + 19, gy + cy * cs + 19), _RGB32(120, 220, 255), BF
            Next
        End If
    End If
    If startR = selRoom Then
        x = gx + startX * cs: y = gy + startY * cs
        Line (x, y)-(x + cs - 1, y + cs - 1), _RGB32(255, 210, 90), B , &HF0F0
    End If
    If Inside(gx, gy, 512, 512) Then
        cx = (mx - gx) \ cs: cy = (my - gy) \ cs
        Line (gx + cx * cs, gy + cy * cs)-(gx + cx * cs + cs - 1, gy + cy * cs + cs - 1), _RGB32(255, 255, 255), B
        Select Case roomTool
            Case 0
                If mb1 Then rMap(selRoom, cx, cy) = selTile: dirty = -1
                If mb2 Then rMap(selRoom, cx, cy) = 0: dirty = -1
            Case 1
                If click1 Then
                    o = ObjAt(selRoom, cx, cy)
                    If o >= 0 Then
                        selObj = o: focus = 0
                    ElseIf nObj(selRoom) < MAXO Then
                        n = nObj(selRoom)
                        oT(selRoom, n) = lastType: oX(selRoom, n) = cx: oY(selRoom, n) = cy
                        oS(selRoom, n) = selSpr: oA(selRoom, n) = 0: oB(selRoom, n) = 0: oC(selRoom, n) = 0
                        ' a new lock asks for one more item than the last lock you set
                        If lastType = O_LOCK Then
                            oA(selRoom, n) = lastNeed + 1
                            If oA(selRoom, n) > 64 Then oA(selRoom, n) = 64
                            lastNeed = oA(selRoom, n)
                        End If
                        oD(selRoom, n) = "": oE(selRoom, n) = 0: oK(selRoom, n) = 0: oD2(selRoom, n) = "": oRt(selRoom, n) = ""
                        nObj(selRoom) = n + 1: selObj = n: dirty = -1
                    Else
                        Toastit "That's the limit of 24 objects in a room"
                    End If
                End If
                If click2 Then
                    o = ObjAt(selRoom, cx, cy)
                    If o >= 0 Then DeleteObj selRoom, o
                End If
            Case 2
                If click1 Then startR = selRoom: startX = cx: startY = cy: dirty = -1
        End Select
    End If

    ' ---- tools ----
    y = gy + 524
    If Btn(gx, y, 120, 26, "Paint tiles", roomTool = 0) Then roomTool = 0
    If Btn(gx + 124, y, 120, 26, "Objects", roomTool = 1) Then roomTool = 1
    If Btn(gx + 248, y, 120, 26, "Player start", roomTool = 2) Then roomTool = 2
    Select Case roomTool
        Case 0: Txt gx + 376, y + 5, "Left paints, right rubs out", _RGB32(150, 150, 165)
        Case 1: Txt gx + 376, y + 5, "Left adds/picks, right deletes", _RGB32(150, 150, 165)
        Case 2: Txt gx + 376, y + 5, "Click where the game starts", _RGB32(150, 150, 165)
    End Select
    ' picker: tiles (paint) or sprites (objects)
    y = y + 34
    For i = 0 To 31
        x = gx + (i Mod 16) * 32: c = y + (i \ 16) * 32
        Line (x, c)-(x + 29, c + 29), PalCol(selRoom, 0), BF
        If roomTool = 1 Then
            DrawBits x + 3, c + 3, 1, i, 3, PalCol(selRoom, 2), 0, 0
            If i = selSpr Then Line (x - 1, c - 1)-(x + 30, c + 30), _RGB32(240, 170, 60), B
            If Inside(x, c, 30, 30) And click1 Then
                selSpr = i
                If selObj >= 0 Then oS(selRoom, selObj) = i: dirty = -1
            End If
        Else
            If i > 0 Then DrawBits x + 3, c + 3, 0, i, 3, PalCol(selRoom, 1), 0, 0
            If i = selTile Then Line (x - 1, c - 1)-(x + 30, c + 30), _RGB32(240, 170, 60), B
            If Inside(x, c, 30, 30) And click1 Then selTile = i
        End If
    Next

    PalettePanel
    ObjectPanel
End Sub

Sub PalettePanel
    Dim px, py, c, n, i, nm As String
    px = 690: py = 48
    Line (px - 8, py - 4)-(SW - 8, py + 200), _RGB32(34, 34, 44), BF
    Txt px, py + 2, "Room " + Num(selRoom) + " colours", _RGB32(240, 170, 60)
    For c = 0 To 2
        Select Case c
            Case 0: nm = "Background"
            Case 1: nm = "Tiles"
            Case 2: nm = "Sprites"
        End Select
        Line (px + c * 120, py + 24)-(px + c * 120 + 110, py + 54), PalCol(selRoom, c), BF
        If c = palSel Then
            Line (px + c * 120 - 2, py + 22)-(px + c * 120 + 112, py + 56), _RGB32(255, 255, 255), B
        Else
            Line (px + c * 120, py + 24)-(px + c * 120 + 110, py + 54), _RGB32(90, 90, 110), B
        End If
        Txt px + c * 120, py + 58, nm, _RGB32(170, 170, 185)
        If Inside(px + c * 120, py + 24, 110, 30) And click1 Then palSel = c
    Next
    For i = 0 To 2
        n = rPal(selRoom, palSel, i)
        n = Spin(px, py + 80 + i * 28, Mid$("RGB", i + 1, 1), n \ 8, 0, 31, Num(n))
        If n * 8 <> (rPal(selRoom, palSel, i) \ 8) * 8 Then rPal(selRoom, palSel, i) = n * 8 + (n * 8 \ 32): dirty = -1
    Next
    Txt px + 330, py + 84, "Ready-made:", _RGB32(170, 170, 185)
    For n = 1 To 6
        Select Case n
            Case 1: nm = "Garden"
            Case 2: nm = "Dusk"
            Case 3: nm = "Sky"
            Case 4: nm = "Pocket"
            Case 5: nm = "Ember"
            Case 6: nm = "Mono"
        End Select
        If Btn(px + 330 + ((n - 1) Mod 3) * 82, py + 106 + ((n - 1) \ 3) * 30, 78, 26, nm, 0) Then SetPreset selRoom, n
    Next
End Sub

Sub ObjectPanel
    Dim px, py, o, t, s As String, pages, sp, sf, bh, mv
    px = 690: py = 262
    Line (px - 8, py - 4)-(SW - 8, SH - 56), _RGB32(34, 34, 44), BF
    If selObj < 0 Or selObj >= nObj(selRoom) Then
        Txt px, py + 4, "Objects", _RGB32(240, 170, 60)
        Txt px, py + 34, "Choose the Objects tool, pick a sprite under", _RGB32(170, 170, 185)
        Txt px, py + 52, "the room, then click a square to add one.", _RGB32(170, 170, 185)
        Txt px, py + 70, "Click an object to edit it, right-click to delete.", _RGB32(170, 170, 185)
        Txt px, py + 104, "Character  says its dialogue when you bump it", _RGB32(170, 170, 185)
        Txt px, py + 122, "Item       picked up, adds 1 to your items", _RGB32(170, 170, 185)
        Txt px, py + 140, "Exit       takes you to another room", _RGB32(170, 170, 185)
        Txt px, py + 158, "Lock       blocks the way until you have N items", _RGB32(170, 170, 185)
        Txt px, py + 176, "Ending     its dialogue, then THE END", _RGB32(170, 170, 185)
        Txt px, py + 194, "Guard      catches you: back to the room's way in", _RGB32(170, 170, 185)
        Txt px, py + 212, "Characters, items and guards can walk a route.", _RGB32(150, 150, 165)
        Txt px, py + 230, "New objects start as the last type you chose.", _RGB32(150, 150, 165)
        Txt px, py + 248, "The letter in each object's corner is its type.", _RGB32(150, 150, 165)
        Txt px, py + 276, "Objects in this room: " + Num(nObj(selRoom)) + " / 24", _RGB32(170, 170, 185)
        Txt px, py + 294, "Items and locks in the game: " + Num(CountFlags) + " / 64", _RGB32(170, 170, 185)
        Exit Sub
    End If
    o = selObj
    Txt px, py + 4, typeName(oT(selRoom, o)) + " at" + Str$(oX(selRoom, o)) + "," + Str$(oY(selRoom, o)), _RGB32(240, 170, 60)
    t = Spin(px, py + 30, "Type", oT(selRoom, o), 1, 6, typeName(oT(selRoom, o)))
    If t <> oT(selRoom, o) Then
        oT(selRoom, o) = t: dirty = -1: lastType = t
        If t = O_LOCK Then
            If oA(selRoom, o) = 0 Then oA(selRoom, o) = lastNeed + 1
            If oA(selRoom, o) > 64 Then oA(selRoom, o) = 64
            lastNeed = oA(selRoom, o)
        End If
    End If
    If oS(selRoom, o) < 0 Or oS(selRoom, o) > 31 Then s = "none" Else s = Num(oS(selRoom, o))
    t = Spin(px, py + 60, "Sprite", oS(selRoom, o), -1, 31, s)
    If t <> oS(selRoom, o) Then oS(selRoom, o) = t: dirty = -1
    If oS(selRoom, o) >= 0 And oS(selRoom, o) <= 31 Then
        Line (px + 330, py + 28)-(px + 366, py + 64), PalCol(selRoom, 0), BF
        DrawBits px + 332, py + 30, 1, oS(selRoom, o), 4, PalCol(selRoom, 2), 0, 0
    End If
    ' sound, played when this object does its thing
    If oE(selRoom, o) = 0 Then
        ObjSound selRoom, o, sp, sf
        If sf = 0 Then s = "Default (none)" Else s = "Default"
    Else
        s = sndName(oE(selRoom, o))
    End If
    t = Spin(px, py + 90, "Sound", oE(selRoom, o), 0, 9, s)
    If t <> oE(selRoom, o) Then oE(selRoom, o) = t: dirty = -1: ObjSound selRoom, o, sp, sf: TestSound sp, sf
    If Btn(px + 330, py + 90, 70, 24, "Test", 0) Then ObjSound selRoom, o, sp, sf: TestSound sp, sf
    py = py + 126
    ' a route to walk, for characters, items and guards
    mv = 0
    If oT(selRoom, o) = O_NPC Or oT(selRoom, o) = O_ITEM Or oT(selRoom, o) = O_GUARD Then
        mv = 1
        Txt px, py + 4, "Route", _RGB32(170, 170, 185)
        TextBox px + 56, py, 504, 26, 7, oRt(selRoom, o)
        ParseRoute oRt(selRoom, o), s
        If s <> "" Then
            Txt px, py + 32, "Can't read " + Chr$(34) + s + Chr$(34) + ": use U D L R W, e.g. R4 D2 L4 U2", _RGB32(255, 130, 120)
        ElseIf rtN = 0 Then
            Txt px, py + 32, "Stays put. A route like R4 D2 L4 U2 walks round and round.", _RGB32(150, 150, 165)
        Else
            Txt px, py + 32, Num(rtN) + " steps, then round again (dots on the map)", _RGB32(140, 220, 150)
            If MoverCount(selRoom) > 16 Then Txt px + 360, py + 32, "Over 16 move: slower", _RGB32(255, 170, 90)
        End If
        py = py + 52
    End If
    Select Case oT(selRoom, o)
        Case O_EXIT
            t = Spin(px, py, "To room", oA(selRoom, o), 0, nRooms - 1, Num(oA(selRoom, o)))
            If t <> oA(selRoom, o) Then oA(selRoom, o) = t: dirty = -1
            t = Spin(px, py + 30, "Arrive at x", oB(selRoom, o), 0, 15, Num(oB(selRoom, o)))
            If t <> oB(selRoom, o) Then oB(selRoom, o) = t: dirty = -1
            t = Spin(px, py + 60, "Arrive at y", oC(selRoom, o), 0, 15, Num(oC(selRoom, o)))
            If t <> oC(selRoom, o) Then oC(selRoom, o) = t: dirty = -1
            Txt px, py + 96, "Tip: arrive one square away from the other", _RGB32(150, 150, 165)
            Txt px, py + 114, "room's exit, or you'll bounce straight back.", _RGB32(150, 150, 165)
        Case Else
            If oT(selRoom, o) = O_LOCK Then
                t = Spin(px, py, "Items needed", oA(selRoom, o), 0, 64, Num(oA(selRoom, o)))
                If t <> oA(selRoom, o) Then oA(selRoom, o) = t: dirty = -1: lastNeed = t
                If oK(selRoom, o) = 0 Then s = "Any item" Else s = "Sprite" + Str$(oK(selRoom, o) - 1)
                t = Spin(px, py + 30, "Counts", oK(selRoom, o), 0, 32, s)
                If t <> oK(selRoom, o) Then oK(selRoom, o) = t: dirty = -1: gateR = -1
                If oK(selRoom, o) > 0 Then
                    Line (px + 330, py + 26)-(px + 366, py + 62), PalCol(selRoom, 0), BF
                    DrawBits px + 332, py + 28, 1, oK(selRoom, o) - 1, 4, PalCol(selRoom, 2), 0, 0
                    Txt px + 376, py + 34, "items with this sprite", _RGB32(150, 150, 165)
                End If
                py = py + 36
                ' gate helper: how many items can the player have when they get here?
                If gateR <> selRoom Or gateO <> o Or Timer > gateAt + .5 Or Timer < gateAt Then
                    gateN = ItemsBefore(selRoom, o): gateR = selRoom: gateO = o: gateAt = Timer
                End If
                If gateReached = 0 Then
                    Txt px, py + 30, "The player can't reach this gate yet.", _RGB32(255, 190, 110)
                ElseIf gateN < oA(selRoom, o) Then
                    Txt px, py + 30, "Only" + Str$(gateN) + " item(s) can be collected before this gate:", _RGB32(255, 130, 120)
                    Txt px, py + 48, "it can never open!", _RGB32(255, 130, 120)
                    If Btn(px + 330, py + 48, 120, 22, "Use" + Str$(gateN), 0) Then oA(selRoom, o) = gateN: lastNeed = gateN: dirty = -1
                ElseIf gateN > oA(selRoom, o) Then
                    Txt px, py + 30, Str$(gateN) + " item(s) can be collected before this gate," + Str$(oA(selRoom, o)) + " needed.", _RGB32(140, 220, 150)
                    Txt px, py + 48, "Want it to need every one of them?", _RGB32(150, 150, 165)
                    If Btn(px + 330, py + 48, 120, 22, "Use" + Str$(gateN), 0) Then oA(selRoom, o) = gateN: lastNeed = gateN: dirty = -1
                Else
                    Txt px, py + 30, "Needs every item you can collect before it (" + Num(gateN) + ").", _RGB32(140, 220, 150)
                End If
                py = py + 78
                Txt px, py, "Said while it's still locked:", _RGB32(170, 170, 185)
                bh = 104
            ElseIf oT(selRoom, o) = O_ITEM Then
                Txt px, py, "Said when picked up (optional):", _RGB32(170, 170, 185)
            ElseIf oT(selRoom, o) = O_END Then
                Txt px, py, "The ending's words:", _RGB32(170, 170, 185)
            ElseIf oT(selRoom, o) = O_GUARD Then
                Txt px, py, "Said when it catches you (then you go back to", _RGB32(170, 170, 185)
                Txt px, py + 18, "where you came into this room):", _RGB32(170, 170, 185)
                py = py + 18
            Else
                ' a character: what it says before, and after you have enough items
                If Btn(px, py - 4, 90, 24, "Before", npcSide = 0) Then npcSide = 0: focus = 0
                If Btn(px + 94, py - 4, 90, 24, "After", npcSide = 1) Then npcSide = 1: focus = 0
                If npcSide = 1 Then
                    t = Spin(px, py + 26, "Items needed", oA(selRoom, o), 0, 64, Num(oA(selRoom, o)))
                    If t <> oA(selRoom, o) Then oA(selRoom, o) = t: dirty = -1
                    If oK(selRoom, o) = 0 Then s = "Any item" Else s = "Sprite" + Str$(oK(selRoom, o) - 1)
                    t = Spin(px, py + 56, "Counts", oK(selRoom, o), 0, 32, s)
                    If t <> oK(selRoom, o) Then oK(selRoom, o) = t: dirty = -1
                    If oK(selRoom, o) > 0 Then
                        Line (px + 330, py + 52)-(px + 366, py + 88), PalCol(selRoom, 0), BF
                        DrawBits px + 332, py + 54, 1, oK(selRoom, o) - 1, 4, PalCol(selRoom, 2), 0, 0
                    End If
                    py = py + 90
                    Txt px, py, "Said once the player has them (empty = never changes):", _RGB32(170, 170, 185)
                    bh = 96 - mv * 30
                Else
                    If oD2(selRoom, o) <> "" Then
                        Txt px + 196, py, "Changes after" + Str$(oA(selRoom, o)) + " item(s)", _RGB32(140, 220, 150)
                    End If
                    py = py + 30
                    If oD2(selRoom, o) = "" Then Txt px, py, "Dialogue:", _RGB32(170, 170, 185) Else Txt px, py, "Said before the player has them:", _RGB32(170, 170, 185)
                End If
            End If
            If bh = 0 Then bh = 150 - mv * 40
            If oT(selRoom, o) = O_GUARD Then bh = bh - 18
            If oT(selRoom, o) = O_NPC And npcSide = 1 Then
                TextBox px, py + 20, 560, bh, 4, oD2(selRoom, o)
                pages = DialoguePages(oD2(selRoom, o))
            Else
                TextBox px, py + 20, 560, bh, 3, oD(selRoom, o)
                pages = DialoguePages(oD(selRoom, o))
            End If
            Txt px, py + bh + 26, "Shows as" + Str$(pages) + " page(s) in the dialogue box.  Enter = new line", _RGB32(150, 150, 165)
    End Select
    If Btn(px, SH - 92, 150, 26, "Delete object", 0) Then DeleteObj selRoom, o
End Sub

' The pitch and length (frames) an object's sound plays at.
' Default keeps the sounds the engine always made: items ding,
' exits beep, locks boop when they open; others are silent.
Sub ObjSound (r, o, p, f)
    Dim e
    e = oE(r, o)
    If e = 0 Then
        Select Case oT(r, o)
            Case O_ITEM: e = 2
            Case O_LOCK: e = 6
            Case O_GUARD: e = 8
            Case O_EXIT: p = 30: f = 3: Exit Sub
            Case Else: e = 1
        End Select
    End If
    p = sndP(e): f = sndF(e)
End Sub

' Play a console beep now: pitch p (55 x 2^(p/12) Hz) for f frames
Sub TestSound (p, f)
    Dim n, i, ph As Single, fr As Single, v As Single
    If f < 0 Then
        ' a rest of -f frames
        For i = 1 To _SndRate * -f / 60: _SndRaw 0: Next
        Exit Sub
    End If
    If f = 0 Then Exit Sub
    fr = 55 * 2 ^ (p / 12)
    n = _SndRate * f / 60
    For i = 1 To n
        ph = ph + fr / _SndRate
        If ph >= 1 Then ph = ph - 1
        If ph < .5 Then v = .12 Else v = -.12
        _SndRaw v
    Next
End Sub

' Does walking off edge d of room r work? 0 = yes, at least one gap
' arrives on open floor; 1 = there's no gap; 2 = every gap is walled
' off (or blocked by an object) on the other side
Function EdgeCheck (r, d)
    Dim k, j, x, y, ax, ay, gaps, i, blocked
    k = rEdge(r, d)
    EdgeCheck = 0
    If k < 0 Or k >= nRooms Then Exit Function
    For j = 0 To 15
        Select Case d
            Case 0: x = j: y = 0: ax = j: ay = 15
            Case 1: x = j: y = 15: ax = j: ay = 0
            Case 2: x = 0: y = j: ax = 15: ay = j
            Case 3: x = 15: y = j: ax = 0: ay = j
        End Select
        If tileSolid(rMap(r, x, y)) = 0 Then
            gaps = gaps + 1
            blocked = tileSolid(rMap(k, ax, ay))
            For i = 0 To nObj(k) - 1
                If oX(k, i) = ax And oY(k, i) = ay And oT(k, i) <> O_ITEM And oT(k, i) <> O_LOCK Then
                    If Not Moves(k, i) Then blocked = 1
                End If
            Next
            If blocked = 0 Then Exit Function
        End If
    Next
    If gaps = 0 Then EdgeCheck = 1 Else EdgeCheck = 2
End Function

' One of the four walk-off edge buttons in the Rooms tab
Sub EdgeButton (x, y, d)
    Dim v, s As String, back
    v = rEdge(selRoom, d)
    If v < 0 Or v >= nRooms Then v = -1
    If v < 0 Then s = "none" Else s = "room" + Str$(v)
    s = Mid$("NorthSouthWest East ", d * 5 + 1, 5) + ": " + s
    If Btn(x, y, 126, 24, s, v >= 0) Then
        v = v + 1
        If v = selRoom Then v = v + 1
        If v >= nRooms Then v = -1
        SetEdge d, v
    ElseIf Inside(x, y, 126, 24) And click2 Then
        claimed = -1
        If v < 0 Then v = nRooms - 1 Else v = v - 1
        If v = selRoom Then v = v - 1
        SetEdge d, v
    End If
End Sub

' Set an edge; the room it leads to gets the matching edge back if it has none
Sub SetEdge (d, v)
    Dim back
    If v < 0 Then v = -1
    rEdge(selRoom, d) = v: dirty = -1
    If v >= 0 Then
        back = d Xor 1 ' north <-> south, west <-> east
        If rEdge(v, back) < 0 Or rEdge(v, back) >= nRooms Then rEdge(v, back) = selRoom
    End If
End Sub

' Read a route into rtStep(0..rtN-1): 0 up, 1 down, 2 left, 3 right, 4 wait.
' U D L R W, a number after a letter repeats it (R4 = 4 steps right);
' spaces and commas are ignored. bad = the first part that isn't a step.
Sub ParseRoute (rt As String, bad As String)
    Dim i, j, ch As String, digs As String, n, k, u As String
    rtN = 0: bad = ""
    u = UCase$(rt)
    i = 1
    Do While i <= Len(u)
        ch = Mid$(u, i, 1)
        If ch = " " Or ch = "," Or ch = "|" Then
            i = i + 1
        ElseIf InStr("UDLRW", ch) = 0 Then
            bad = ch: Exit Sub
        Else
            j = i + 1: digs = ""
            Do While j <= Len(u)
                If InStr("0123456789", Mid$(u, j, 1)) = 0 Then Exit Do
                digs = digs + Mid$(u, j, 1): j = j + 1
            Loop
            If digs = "" Then n = 1 Else n = Val(digs)
            If n < 1 Or n > 60 Then bad = Mid$(u, i, j - i): Exit Sub
            For k = 1 To n
                If rtN < 60 Then rtStep(rtN) = InStr("UDLRW", ch) - 1: rtN = rtN + 1
            Next
            i = j
        End If
    Loop
End Sub

' Does object o in room r walk a route? (characters, items and guards)
Function Moves (r, o)
    Dim bad As String
    Moves = 0
    If oT(r, o) <> O_NPC And oT(r, o) <> O_ITEM And oT(r, o) <> O_GUARD Then Exit Function
    If oRt(r, o) = "" Then Exit Function
    ParseRoute oRt(r, o), bad
    If rtN > 0 Then Moves = -1
End Function

' How many objects in room r move
Function MoverCount (r)
    Dim o, n
    For o = 0 To nObj(r) - 1
        If Moves(r, o) Then n = n + 1
    Next
    MoverCount = n
End Function

' Badge colour for each object type
Function TypeCol~& (t)
    Select Case t
        Case O_NPC: TypeCol = _RGB32(120, 190, 255)
        Case O_ITEM: TypeCol = _RGB32(255, 215, 80)
        Case O_EXIT: TypeCol = _RGB32(130, 230, 140)
        Case O_END: TypeCol = _RGB32(230, 140, 230)
        Case O_GUARD: TypeCol = _RGB32(255, 160, 40)
        Case Else: TypeCol = _RGB32(255, 120, 100)
    End Select
End Function

' Gate helper. Play the game in the engine's own way - walk anywhere you
' can, pick up every item, open every other lock you have enough items
' for, go through exits - but never through lock lo in room lr.
' Returns how many items you can collect; gateReached = 1 if you can
' walk up to the lock at all.
Function ItemsBefore (lr, lo)
    Dim gone(MAXR - 1, MAXO - 1), seen(15, 15), sx(255), sy(255), sp
    Dim er(767), ex(767), ey(767), ne, e, changed, items, r, x, y, d, nx, ny, o, i, k, found, ax, ay, kc(31), have, mvF(MAXR - 1, MAXO - 1)
    For r = 0 To nRooms - 1
        For i = 0 To nObj(r) - 1: mvF(r, i) = Moves(r, i): Next
    Next
    items = 0: gateReached = 0
    ne = 1: er(0) = startR: ex(0) = startX: ey(0) = startY
    Do
        changed = 0
        For e = 0 To ne - 1
            r = er(e)
            If r < 0 Or r >= nRooms Then _Continue
            For y = 0 To 15: For x = 0 To 15: seen(x, y) = 0: Next: Next
            sp = 1: sx(0) = ex(e): sy(0) = ey(e): seen(ex(e), ey(e)) = 1
            Do While sp > 0 And changed = 0
                sp = sp - 1: x = sx(sp): y = sy(sp)
                For d = 0 To 3
                    nx = x: ny = y
                    Select Case d
                        Case 0: ny = y - 1
                        Case 1: ny = y + 1
                        Case 2: nx = x - 1
                        Case 3: nx = x + 1
                    End Select
                    If nx < 0 Or nx > 15 Or ny < 0 Or ny > 15 Then
                        ' walking off the edge, as the engine does it
                        k = rEdge(r, d)
                        If k >= 0 And k < nRooms Then
                            ax = nx: ay = ny
                            Select Case d
                                Case 0: ay = 15
                                Case 1: ay = 0
                                Case 2: ax = 15
                                Case 3: ax = 0
                            End Select
                            o = -1
                            For i = 0 To nObj(k) - 1
                                If oX(k, i) = ax And oY(k, i) = ay And gone(k, i) = 0 And mvF(k, i) = 0 Then o = i: Exit For
                            Next
                            If o < 0 And tileSolid(rMap(k, ax, ay)) = 0 Then
                                found = 0
                                For i = 0 To ne - 1
                                    If er(i) = k And ex(i) = ax And ey(i) = ay Then found = 1: Exit For
                                Next
                                If found = 0 And ne <= 767 Then er(ne) = k: ex(ne) = ax: ey(ne) = ay: ne = ne + 1: changed = 1
                            End If
                        End If
                        If changed Then Exit For
                        _Continue
                    End If
                    If seen(nx, ny) Then _Continue
                    ' the first live object on that square, as the engine finds it
                    o = -1
                    For i = 0 To nObj(r) - 1
                        If oX(r, i) = nx And oY(r, i) = ny And gone(r, i) = 0 Then
                            ' something walking a route moves out of the way (items still get picked up)
                            If oT(r, i) = O_ITEM Or mvF(r, i) = 0 Then o = i: Exit For
                        End If
                    Next
                    If o >= 0 Then
                        Select Case oT(r, o)
                            Case O_ITEM
                                gone(r, o) = 1: items = items + 1: changed = 1
                                If oS(r, o) >= 0 And oS(r, o) <= 31 Then kc(oS(r, o)) = kc(oS(r, o)) + 1
                            Case O_LOCK
                                If oK(r, o) > 0 Then have = kc(oK(r, o) - 1) Else have = items
                                If r = lr And o = lo Then
                                    gateReached = 1
                                ElseIf have >= oA(r, o) Then
                                    gone(r, o) = 1: changed = 1
                                End If
                            Case O_EXIT
                                found = 0
                                For k = 0 To ne - 1
                                    If er(k) = oA(r, o) And ex(k) = oB(r, o) And ey(k) = oC(r, o) Then found = 1: Exit For
                                Next
                                If found = 0 And ne <= 767 And oA(r, o) < nRooms Then
                                    er(ne) = oA(r, o): ex(ne) = oB(r, o) And 15: ey(ne) = oC(r, o) And 15
                                    ne = ne + 1: changed = 1
                                End If
                        End Select
                    ElseIf tileSolid(rMap(r, nx, ny)) = 0 Then
                        seen(nx, ny) = 1
                        If sp <= 255 Then sx(sp) = nx: sy(sp) = ny: sp = sp + 1
                    End If
                    If changed Then Exit For
                Next
            Loop
            If changed Then Exit For
        Next
    Loop While changed
    If oK(lr, lo) > 0 Then ItemsBefore = kc(oK(lr, lo) - 1) Else ItemsBefore = items
End Function

' Same word-wrap as the console's SAY box: 14 letters, 3 lines a page
Function DialoguePages (t As String)
    Dim i, ln As String, wd As String, ch As String, n
    n = 0: ln = "": wd = ""
    For i = 1 To Len(t) + 1
        If i > Len(t) Then ch = " " Else ch = Mid$(t, i, 1)
        If ch = " " Or ch = "|" Then
            Do While Len(wd) > 14
                If ln <> "" Then n = n + 1: ln = ""
                n = n + 1: wd = Mid$(wd, 15)
            Loop
            If wd <> "" Then
                If ln = "" Then
                    ln = wd
                ElseIf Len(ln) + 1 + Len(wd) <= 14 Then
                    ln = ln + " " + wd
                Else
                    n = n + 1: ln = wd
                End If
            End If
            wd = ""
            If ch = "|" Then n = n + 1: ln = ""
        Else
            wd = wd + ch
        End If
    Next
    If ln <> "" Then n = n + 1
    If n = 0 Then n = 1
    DialoguePages = (n + 2) \ 3
End Function

Function CountFlags
    Dim r, i, n
    n = 0
    For r = 0 To nRooms - 1
        For i = 0 To nObj(r) - 1
            If oT(r, i) = O_ITEM Or oT(r, i) = O_LOCK Then n = n + 1
        Next
    Next
    CountFlags = n
End Function

' ============================================================
'  Game tab
' ============================================================
Sub GameTab
    Dim x, y, t
    x = 40: y = 56
    Txt x, y, "Title - shown when the game starts (leave empty for none)", _RGB32(240, 170, 60)
    TextBox x, y + 22, 700, 130, 1, gTitle
    Txt x, y + 160, "Shows as" + Str$(DialoguePages(gTitle)) + " page(s).  Enter = new line", _RGB32(150, 150, 165)
    y = y + 200
    Txt x, y, "The last words, after an Ending's own dialogue", _RGB32(240, 170, 60)
    TextBox x, y + 22, 700, 60, 2, gEnd
    y = y + 110
    Txt x, y, "The game starts in room" + Str$(startR) + " at" + Str$(startX) + "," + Str$(startY) + "  (change it with Rooms > Player start)", _RGB32(200, 200, 210)
    Txt x, y + 30, "Rooms:" + Str$(nRooms) + " of 32", _RGB32(200, 200, 210)
    Txt x, y + 50, "Items and locks:" + Str$(CountFlags) + " of 64", _RGB32(200, 200, 210)
    If Timer > lastBuild + 1 Or Timer < lastBuild Then lastOK = BuildRom: lastBuild = Timer
    If lastOK Then
        Txt x, y + 70, "ROM size:" + Str$(romEnd) + " bytes of 65536", _RGB32(140, 220, 150)
    Else
        Txt x, y + 70, "Can't build: " + outText, _RGB32(255, 130, 120)
    End If
    y = y + 120
    Txt x, y, "How the player plays", _RGB32(240, 170, 60)
    Txt x, y + 22, "Arrows or WASD walk one square at a time. Walking into a character talks", _RGB32(170, 170, 185)
    Txt x, y + 40, "to them, onto an item picks it up, onto an exit goes there, and onto an", _RGB32(170, 170, 185)
    Txt x, y + 58, "ending finishes the game (then it starts again). Z, Space or Enter turns", _RGB32(170, 170, 185)
    Txt x, y + 76, "the dialogue pages.", _RGB32(170, 170, 185)
    y = y + 116
    Txt x, y, "Share your game", _RGB32(240, 170, 60)
    If Btn(x, y + 22, 200, 28, "Export player (.bas)", 0) Then ExportPlayer
    Txt x + 216, y + 28, "A ChipsyPlayer program with this game built in.", _RGB32(170, 170, 185)
    Txt x + 216, y + 46, "Compile it in QB64 to get one .exe to give to people.", _RGB32(170, 170, 185)
    ' ---- tunes ----
    TuneEditor 790, 56, "Title tune - plays under the title", 5
    TuneEditor 790, 210, "Ending tune - plays under the last words", 6
    y = 364
    t = Spin(790, y, "Tempo", gTempo, 4, 60, Num(gTempo) + " frames a beat")
    If t <> gTempo Then gTempo = t: dirty = -1
    Txt 790, y + 40, "Notes: C4 D4 E4 ... (A to G, octave 1-6;", _RGB32(170, 170, 185)
    Txt 790, y + 58, "C4 is middle C). # sharp, b flat: F#4 Bb3.", _RGB32(170, 170, 185)
    Txt 790, y + 76, "R = a rest.  -2 = 2 beats, /2 = half a beat.", _RGB32(170, 170, 185)
    Txt 790, y + 94, "Example: C4 E4 G4 C5-2 R G4 C5-4", _RGB32(170, 170, 185)
    Txt 790, y + 112, "Up to 64 notes each.", _RGB32(170, 170, 185)
    y = y + 150
    Txt 790, y, "Moving objects", _RGB32(240, 170, 60)
    t = Spin(790, y + 24, "Movers", gSpeed, 4, 60, Num(gSpeed) + " frames a step")
    If t <> gSpeed Then gSpeed = t: dirty = -1
    Txt 790, y + 60, "Guards, and anything with a route, take a step", _RGB32(170, 170, 185)
    Txt 790, y + 78, "this often (60 frames = 1 second).", _RGB32(170, 170, 185)
End Sub

' A tune's text box, a status line and a Play button
Sub TuneEditor (x, y, lbl As String, id)
    Dim n, bad As String, i, fr, t As String
    If id = 5 Then t = gTune1 Else t = gTune2
    Txt x, y, lbl, _RGB32(240, 170, 60)
    TextBox x, y + 22, 460, 70, id, t
    ParseTune t, gTempo, n, bad
    If bad <> "" Then
        Txt x, y + 100, "Can't read " + Chr$(34) + bad + Chr$(34) + " - see the note guide", _RGB32(255, 130, 120)
    ElseIf n = 0 Then
        Txt x, y + 100, "No tune", _RGB32(150, 150, 165)
    Else
        For i = 0 To n - 1: fr = fr + tuneF(i): Next
        Txt x, y + 100, Num(n) + " notes," + Str$(Int(fr / 6) / 10) + " seconds", _RGB32(140, 220, 150)
        If Btn(x + 360, y + 96, 100, 24, "Play", 0) Then
            For i = 0 To n - 1
                If tuneP(i) = 254 Then TestSound 0, -tuneF(i) Else TestSound tuneP(i), tuneF(i) - 1: TestSound 0, -1
            Next
        End If
    End If
End Sub

' Read tune text into tuneP/tuneF (n notes). bad = the first word that
' isn't a note, or "" if all is well.
Sub ParseTune (tuneText As String, tempo, n, bad As String)
    Dim i, tok As String, ch As String, s As String
    n = 0: bad = ""
    s = tuneText + " "
    For i = 1 To Len(s)
        ch = Mid$(s, i, 1)
        If ch = "," Or ch = "|" Then Mid$(s, i, 1) = " "
    Next
    For i = 1 To Len(s)
        ch = Mid$(s, i, 1)
        If ch = " " Then
            If tok <> "" Then
                If Not TuneNote(UCase$(tok), tempo, n) Then bad = tok: Exit Sub
                tok = ""
                If n >= 64 Then Exit Sub
            End If
        Else
            tok = tok + ch
        End If
    Next
End Sub

' One note (upper case) into tuneP(n)/tuneF(n); false if it isn't one
Function TuneNote (t As String, tempo, n)
    Dim c As String, i, semis, rest, octv, beats As Single, f, p, digs As String
    TuneNote = 0
    c = Left$(t, 1)
    If c = "" Or InStr("ABCDEFGR", c) = 0 Then Exit Function
    Select Case c
        Case "C": semis = 0
        Case "D": semis = 2
        Case "E": semis = 4
        Case "F": semis = 5
        Case "G": semis = 7
        Case "A": semis = 9
        Case "B": semis = 11
    End Select
    rest = (c = "R"): i = 2
    If Not rest And i <= Len(t) Then
        If Mid$(t, i, 1) = "#" Then
            semis = semis + 1: i = i + 1
        ElseIf Mid$(t, i, 1) = "B" Then
            semis = semis - 1: i = i + 1
        End If
    End If
    octv = 4
    If Not rest And i <= Len(t) Then
        If InStr("0123456789", Mid$(t, i, 1)) > 0 Then octv = Val(Mid$(t, i, 1)): i = i + 1
    End If
    beats = 1
    If i <= Len(t) Then
        digs = Mid$(t, i + 1)
        If Mid$(t, i, 1) = "-" And AllDigits(digs) Then
            If Val(digs) < 1 Or Val(digs) > 16 Then Exit Function
            beats = Val(digs)
        ElseIf Mid$(t, i, 1) = "/" And (digs = "2" Or digs = "4") Then
            beats = 1 / Val(digs)
        Else
            Exit Function
        End If
    End If
    f = Int(tempo * beats + .5)
    If f < 2 Then f = 2
    If f > 250 Then f = 250
    If rest Then
        p = 254
    Else
        p = 12 * (octv + 1) + semis - 33
        If p < 0 Or p > 59 Or octv < 1 Or octv > 6 Then Exit Function
    End If
    tuneP(n) = p: tuneF(n) = f: n = n + 1
    TuneNote = -1
End Function

Function AllDigits (s As String)
    Dim i
    AllDigits = 0
    If s = "" Then Exit Function
    For i = 1 To Len(s)
        If InStr("0123456789", Mid$(s, i, 1)) = 0 Then Exit Function
    Next
    AllDigits = -1
End Function

' ============================================================
'  Building the game: write the data section, then assemble
' ============================================================
Sub AddSrc (s As String)
    If nLines < MAXL Then nLines = nLines + 1: srcL(nLines) = s
End Sub

Function CleanText$ (t As String)
    Dim i, c, r As String, ch As String
    r = ""
    For i = 1 To Len(t)
        ch = Mid$(t, i, 1): c = Asc(ch)
        If c < 32 Or c > 126 Then ch = " "
        If ch = Chr$(34) Then ch = "'"
        r = r + ch
    Next
    CleanText = r
End Function

Function Q$ (t As String)
    Q = Chr$(34) + CleanText(t) + Chr$(34)
End Function

Sub GenSource
    Dim i, r, o, y, x, t, flag, dl As String, s As String, te As String, last, an, n
    nLines = 0
    For i = 1 To engCount: AddSrc engLine(i): Next
    AddSrc ""
    AddSrc "; ============================================================"
    AddSrc ";  GAME DATA - written by ChipsyStudio"
    AddSrc "; ============================================================"
    AddSrc "game:       DB   " + Num(startR) + ", " + Num(startX) + ", " + Num(startY)
    If gTitle <> "" Then
        AddSrc "game_title: DW   title"
        AddSrc "title:      DB   " + Q(gTitle) + ", 0"
    Else
        AddSrc "game_title: DW   0"
    End If
    ' tunes
    For i = 1 To 2
        If i = 1 Then ParseTune gTune1, gTempo, n, dl Else ParseTune gTune2, gTempo, n, dl
        If i = 1 Then s = "title_tune: DW   " Else s = "end_tune: DW   "
        If n = 0 Then
            AddSrc s + "no_tune"
        Else
            AddSrc s + "tune" + Num(i) + "_n"
            s = "tune" + Num(i) + "_n:   DB   "
            For o = 0 To n - 1
                s = s + Num(tuneP(o)) + ", " + Num(tuneF(o)) + ", "
            Next
            AddSrc s + "255"
        End If
    Next
    te = gEnd
    If te = "" Then te = "THE END"
    AddSrc "the_end:    DB   " + Q(te) + ", 0"
    AddSrc "gspeed:     DB   " + Num(gSpeed)
    AddSrc "nrooms:     DB   " + Num(nRooms)
    For i = 0 To nRooms - 1 Step 8
        If i = 0 Then s = "rooms:      DW   " Else s = "            DW   "
        last = i + 7
        If last > nRooms - 1 Then last = nRooms - 1
        For r = i To last
            If r > i Then s = s + ", "
            s = s + "room" + Num(r)
        Next
        AddSrc s
    Next
    flag = 0
    For r = 0 To nRooms - 1
        AddSrc "room" + Num(r) + ":      DW   map" + Num(r) + ", objs" + Num(r)
        For i = 0 To 2
            AddSrc "            DB   " + Num(rPal(r, i, 0)) + ", " + Num(rPal(r, i, 1)) + ", " + Num(rPal(r, i, 2))
        Next
        AddSrc "            DW   snd" + Num(r)
        s = "            DB   "
        For i = 0 To 3
            If i > 0 Then s = s + ", "
            If rEdge(r, i) >= 0 And rEdge(r, i) < nRooms Then s = s + Num(rEdge(r, i)) Else s = s + "255"
        Next
        AddSrc s
        AddSrc "            DW   kind" + Num(r)
        AddSrc "            DW   alt" + Num(r)
        AddSrc "            DW   rt" + Num(r)
        AddSrc "objs" + Num(r) + ":      DB   " + Num(nObj(r))
        For o = 0 To nObj(r) - 1
            t = oT(r, o)
            If oD(r, o) <> "" Then dl = "dlg" + Num(r) + "_" + Num(o) Else dl = "0"
            If t = O_EXIT Then
                AddSrc "            DB   " + Num(t) + ", " + Num(oX(r, o)) + ", " + Num(oY(r, o)) + ", " + Num(SprByte(oS(r, o))) + ", " + Num(ExitRoom(oA(r, o))) + ", " + Num(oB(r, o)) + ", " + Num(oC(r, o)) + ", 0"
            ElseIf t = O_LOCK Then
                AddSrc "            DB   " + Num(t) + ", " + Num(oX(r, o)) + ", " + Num(oY(r, o)) + ", " + Num(SprByte(oS(r, o))) + ", " + Num(oA(r, o))
                AddSrc "            DW   " + dl
                AddSrc "            DB   " + Num(flag): flag = flag + 1
            ElseIf t = O_ITEM Then
                AddSrc "            DB   " + Num(t) + ", " + Num(oX(r, o)) + ", " + Num(oY(r, o)) + ", " + Num(SprByte(oS(r, o)))
                AddSrc "            DW   " + dl
                AddSrc "            DB   0, " + Num(flag): flag = flag + 1
            Else
                AddSrc "            DB   " + Num(t) + ", " + Num(oX(r, o)) + ", " + Num(oY(r, o)) + ", " + Num(SprByte(oS(r, o)))
                AddSrc "            DW   " + dl
                If t = O_NPC And oD2(r, o) <> "" Then AddSrc "            DB   " + Num(oA(r, o)) + ", 0" Else AddSrc "            DB   0, 0"
            End If
        Next
        ' each object's sound: pitch, frames
        If nObj(r) = 0 Then
            AddSrc "snd" + Num(r) + ":       DB   0, 0"
        Else
            s = "snd" + Num(r) + ":       DB   "
            For o = 0 To nObj(r) - 1
                ObjSound r, o, x, y
                If o > 0 Then s = s + ", "
                s = s + Num(x) + ", " + Num(y)
            Next
            AddSrc s
        End If
        ' what each lock counts: a sprite number, or 255 = any item
        s = "kind" + Num(r) + ":      DB   "
        If nObj(r) = 0 Then s = s + "255"
        For o = 0 To nObj(r) - 1
            If o > 0 Then s = s + ", "
            If oK(r, o) > 0 And (oT(r, o) = O_LOCK Or (oT(r, o) = O_NPC And oD2(r, o) <> "")) Then s = s + Num(oK(r, o) - 1) Else s = s + "255"
        Next
        AddSrc s
        ' each character's "after" dialogue, or 0
        s = "alt" + Num(r) + ":       DW   "
        If nObj(r) = 0 Then s = s + "0"
        For o = 0 To nObj(r) - 1
            If o > 0 Then s = s + ", "
            If oT(r, o) = O_NPC And oD2(r, o) <> "" Then s = s + "dlgb" + Num(r) + "_" + Num(o) Else s = s + "0"
        Next
        AddSrc s
        For o = 0 To nObj(r) - 1
            If oT(r, o) = O_NPC And oD2(r, o) <> "" Then
                AddSrc "dlgb" + Num(r) + "_" + Num(o) + ":    DB   " + Q(oD2(r, o)) + ", 0"
            End If
        Next
        ' routes: each moving object's home, step number, length and steps
        s = "rt" + Num(r) + ":        DW   "
        If nObj(r) = 0 Then s = s + "0"
        For o = 0 To nObj(r) - 1
            If o > 0 Then s = s + ", "
            If Moves(r, o) Then s = s + "rt" + Num(r) + "_" + Num(o) Else s = s + "0"
        Next
        AddSrc s
        For o = 0 To nObj(r) - 1
            If Moves(r, o) Then
                ParseRoute oRt(r, o), dl
                s = "rt" + Num(r) + "_" + Num(o) + ":      DB   " + Num(oX(r, o)) + ", " + Num(oY(r, o)) + ", 0, " + Num(rtN)
                For i = 0 To rtN - 1: s = s + ", " + Num(rtStep(i)): Next
                AddSrc s
            End If
        Next
        For o = 0 To nObj(r) - 1
            If oD(r, o) <> "" And oT(r, o) <> O_EXIT Then
                AddSrc "dlg" + Num(r) + "_" + Num(o) + ":     DB   " + Q(oD(r, o)) + ", 0"
            End If
        Next
        For y = 0 To 15
            If y = 0 Then s = "map" + Num(r) + ":       DB   " Else s = "            DB   "
            For x = 0 To 15
                If x > 0 Then s = s + ", "
                s = s + Num(rMap(r, x, y))
            Next
            AddSrc s
        Next
    Next
    s = "solid:      DB   "
    For i = 0 To 31
        If i > 0 Then s = s + ", "
        s = s + Num(tileSolid(i))
    Next
    AddSrc s
    For i = 0 To 31 Step 8
        If i = 0 Then s = "tiles:      DW   " Else s = "            DW   "
        For t = i To i + 7
            If t > i Then s = s + ", "
            If t = 0 Then s = s + "0" Else s = s + "t" + Num(t)
        Next
        AddSrc s
    Next
    For t = 1 To 31
        s = "t" + Num(t) + ":         DB   "
        For i = 0 To 7
            If i > 0 Then s = s + ", "
            s = s + "$" + H2(tileB(t, i))
        Next
        AddSrc s
    Next
    ' frame 2: animated tiles point at their second frame, the rest at their first
    For i = 0 To 31 Step 8
        If i = 0 Then s = "tiles2:     DW   " Else s = "            DW   "
        For t = i To i + 7
            If t > i Then s = s + ", "
            If t = 0 Then
                s = s + "0"
            ElseIf tileAn(t) Then
                s = s + "t" + Num(t) + "b"
            Else
                s = s + "t" + Num(t)
            End If
        Next
        AddSrc s
    Next
    For t = 1 To 31
        If tileAn(t) Then
            s = "t" + Num(t) + "b:        DB   "
            For i = 0 To 7
                If i > 0 Then s = s + ", "
                s = s + "$" + H2(tileB2(t, i))
            Next
            AddSrc s
        End If
    Next
    For i = 0 To 31 Step 8
        If i = 0 Then s = "sprites:    DW   " Else s = "            DW   "
        For t = i To i + 7
            If t > i Then s = s + ", "
            s = s + "s" + Num(t)
        Next
        AddSrc s
    Next
    For t = 0 To 31
        s = "s" + Num(t) + ":         DB   "
        For i = 0 To 7
            If i > 0 Then s = s + ", "
            s = s + "$" + H2(sprB(t, i))
        Next
        AddSrc s
    Next
    For i = 0 To 31 Step 8
        If i = 0 Then s = "sprites2:   DW   " Else s = "            DW   "
        For t = i To i + 7
            If t > i Then s = s + ", "
            If sprAn(t) Then s = s + "s" + Num(t) + "b" Else s = s + "s" + Num(t)
        Next
        AddSrc s
    Next
    an = 0
    For t = 0 To 31
        If sprAn(t) Then
            an = 1
            s = "s" + Num(t) + "b:        DB   "
            For i = 0 To 7
                If i > 0 Then s = s + ", "
                s = s + "$" + H2(sprB2(t, i))
            Next
            AddSrc s
        End If
        If t > 0 Then
            If tileAn(t) Then an = 1
        End If
    Next
    AddSrc "anim:       DB   " + Num(an)
    flagsUsed = flag
End Sub

Function SprByte (s)
    If s < 0 Or s > 31 Then SprByte = 255 Else SprByte = s
End Function

Function ExitRoom (a)
    If a < 0 Or a >= nRooms Then ExitRoom = 0 Else ExitRoom = a
End Function

Function BuildRom
    GenSource
    BuildRom = 0
    If flagsUsed > 64 Then outText = "too many items and locks (64 at most)": Exit Function
    Assemble
    If Not asmOK Then
        If errCount > 0 Then outText = "line" + Str$(errLine(1)) + ": " + errMsg(1)
        Exit Function
    End If
    BuildRom = -1
End Function

' ============================================================
'  Play tab: the console
' ============================================================
Sub StartPlay
    Dim i
    If Not BuildRom Then Toastit "Can't build the game: " + outText: Exit Sub
    For i = 0 To 65535: em(i) = rom(i): Next
    For i = 0 To 15: eV(i) = 0: Next
    epc = 0: eI = 0: esp = 0: eDT = 0: eST = 0: eTone = 36: musOn = 0
    pad = 0: latch = 0: prevPad = 0: eWait = 0: sayActive = 0
    randSeed = 12345
    palR(0) = 0: palG(0) = 0: palB(0) = 0
    palR(1) = 255: palG(1) = 255: palB(1) = 255
    palR(2) = 255: palG(2) = 80: palB(2) = 80
    EmClear 0
    eState = 1: focus = 0
    curTab = TAB_PLAY
End Sub

Sub PlayFrame
    Dim c, r, s As Single, n, rate, freq As Single
    If eState = 0 Then Exit Sub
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

Sub PlayTab
    Dim x0, y0, i, m As _MEM, o As _Offset, cl(2) As _Unsigned Long
    PlayFrame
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
    x0 = (SW - 640) \ 2: y0 = 50
    Line (x0 - 3, y0 - 3)-(x0 + 642, y0 + 642), _RGB32(240, 170, 60), B
    _PutImage (x0, y0)-(x0 + 639, y0 + 639), emImg
    Txt x0, y0 + 652, "Arrows / WASD walk    Z, Space or Enter: next page    Esc: back to editing", _RGB32(180, 180, 195)
    If Btn(x0 + 660, y0, 110, 26, "Restart", 0) Then StartPlay
    If Btn(x0 + 660, y0 + 30, 110, 26, "Stop", 0) Then eState = 0: curTab = TAB_ROOMS
    If eState = 2 Then Txt x0 + 660, y0 + 70, "(stopped)", _RGB32(255, 160, 120)
End Sub

' ============================================================
'  Files
' ============================================================
Sub NewProject
    Dim t, r
    gTune1 = "": gTune2 = "": gTempo = 12: gSpeed = 15
    For t = 0 To 31
        For r = 0 To 7: tileB(t, r) = 0: sprB(t, r) = 0: tileB2(t, r) = 0: sprB2(t, r) = 0: Next
        tileSolid(t) = 0: tileAn(t) = 0: sprAn(t) = 0
    Next
    ' a wall tile and a little person to start with
    tileB(1, 0) = &HFF: tileB(1, 1) = &H91: tileB(1, 2) = &HFF: tileB(1, 3) = &H89
    tileB(1, 4) = &HFF: tileB(1, 5) = &H91: tileB(1, 6) = &HFF: tileB(1, 7) = &H89
    tileSolid(1) = 1
    sprB(0, 0) = &H38: sprB(0, 1) = &H38: sprB(0, 2) = &H10: sprB(0, 3) = &H7C
    sprB(0, 4) = &HBA: sprB(0, 5) = &H38: sprB(0, 6) = &H28: sprB(0, 7) = &H6C
    nRooms = 0
    AddRoom
    gTitle = "": gEnd = "THE END"
    startR = 0: startX = 2: startY = 2
    selRoom = 0: selObj = -1: focus = 0
    projPath = "": dirty = 0
    _Title "ChipsyStudio - untitled"
End Sub

Function NextLine$
    projAt = projAt + 1
    If projAt <= projCount Then NextLine = projLine(projAt) Else NextLine = ""
End Function

Function Fld$ (s As String, n)
    Dim i, w, cur As String, ch As String
    w = 0
    For i = 1 To Len(s) + 1
        If i > Len(s) Then ch = " " Else ch = Mid$(s, i, 1)
        If ch = " " Then
            If cur <> "" Then
                w = w + 1
                If w = n Then Fld = cur: Exit Function
                cur = ""
            End If
        Else
            cur = cur + ch
        End If
    Next
    Fld = ""
End Function

Function ParseProject
    Dim s As String, t, r, i, x, y, n, h As String
    ParseProject = 0
    projAt = 0
    If Left$(NextLine, 12) <> "CHIPSYSTUDIO" Then Exit Function
    s = NextLine: gTitle = Mid$(s, 7)
    s = NextLine: gEnd = Mid$(s, 8)
    gTune1 = "": gTune2 = "": gTempo = 12
    s = NextLine
    gSpeed = 15
    Do While Left$(s, 6) = "TUNE1 " Or Left$(s, 6) = "TUNE2 " Or Left$(s, 6) = "TEMPO " Or Left$(s, 6) = "MOVER "
        If Left$(s, 6) = "MOVER " Then gSpeed = Val(Mid$(s, 7))
        If Left$(s, 6) = "TUNE1 " Then gTune1 = Mid$(s, 7)
        If Left$(s, 6) = "TUNE2 " Then gTune2 = Mid$(s, 7)
        If Left$(s, 6) = "TEMPO " Then gTempo = Val(Mid$(s, 7))
        s = NextLine
    Loop
    If gTempo < 4 Or gTempo > 60 Then gTempo = 12
    If gSpeed < 4 Or gSpeed > 60 Then gSpeed = 15
    startR = Val(Fld(s, 2)): startX = Val(Fld(s, 3)): startY = Val(Fld(s, 4))
    For t = 0 To 31
        For r = 0 To 7: tileB(t, r) = 0: tileB2(t, r) = 0: sprB2(t, r) = 0: Next
        tileSolid(t) = 0: tileAn(t) = 0: sprAn(t) = 0
    Next
    editFr = 0
    For t = 1 To 31
        s = NextLine
        If Fld(s, 1) <> "TILE" Then Exit Function
        tileSolid(t) = Val(Fld(s, 3))
        h = Fld(s, 4)
        For r = 0 To 7: tileB(t, r) = Val("&H" + Mid$(h, r * 2 + 1, 2)): Next
        h = Fld(s, 5)
        If Len(h) = 16 Then
            tileAn(t) = 1
            For r = 0 To 7: tileB2(t, r) = Val("&H" + Mid$(h, r * 2 + 1, 2)): Next
        End If
    Next
    For t = 0 To 31
        s = NextLine
        If Fld(s, 1) <> "SPRITE" Then Exit Function
        h = Fld(s, 3)
        For r = 0 To 7: sprB(t, r) = Val("&H" + Mid$(h, r * 2 + 1, 2)): Next
        h = Fld(s, 4)
        If Len(h) = 16 Then
            sprAn(t) = 1
            For r = 0 To 7: sprB2(t, r) = Val("&H" + Mid$(h, r * 2 + 1, 2)): Next
        End If
    Next
    s = NextLine
    n = Val(Fld(s, 2))
    If n < 1 Or n > MAXR Then Exit Function
    nRooms = n
    For r = 0 To nRooms - 1
        s = NextLine
        For i = 0 To 8: rPal(r, i \ 3, i Mod 3) = Val(Fld(s, i + 2)): Next
        For y = 0 To 15
            s = NextLine
            For x = 0 To 15: rMap(r, x, y) = Val("&H" + Mid$(s, x * 2 + 1, 2)) And 31: Next
        Next
        For i = 0 To 3: rEdge(r, i) = -1: Next
        s = NextLine
        If Fld(s, 1) = "EDGES" Then
            For i = 0 To 3: rEdge(r, i) = Val(Fld(s, i + 2)): Next
            s = NextLine
        End If
        n = Val(Fld(s, 2))
        If n > MAXO Then n = MAXO
        nObj(r) = n
        For i = 0 To n - 1
            s = NextLine
            oT(r, i) = Val(Fld(s, 2)): oX(r, i) = Val(Fld(s, 3)): oY(r, i) = Val(Fld(s, 4))
            oS(r, i) = Val(Fld(s, 5)): oA(r, i) = Val(Fld(s, 6)): oB(r, i) = Val(Fld(s, 7)): oC(r, i) = Val(Fld(s, 8))
            If oS(r, i) = 255 Then oS(r, i) = -1
            oE(r, i) = Val(Fld(s, 9))
            If oE(r, i) < 0 Or oE(r, i) > 9 Then oE(r, i) = 0
            oK(r, i) = Val(Fld(s, 10))
            If oK(r, i) < 0 Or oK(r, i) > 32 Then oK(r, i) = 0
            s = NextLine
            oD(r, i) = Mid$(s, 5)
            oD2(r, i) = ""
            If projAt < projCount Then
                If Left$(projLine(projAt + 1), 5) = "DLG2 " Then s = NextLine: oD2(r, i) = Mid$(s, 6)
            End If
            oRt(r, i) = ""
            If projAt < projCount Then
                If Left$(projLine(projAt + 1), 6) = "ROUTE " Then s = NextLine: oRt(r, i) = Mid$(s, 7)
            End If
        Next
    Next
    selRoom = 0: selObj = -1: focus = 0
    ParseProject = -1
End Function

Sub LoadSample
    Dim i
    projCount = sampleCount
    For i = 1 To sampleCount: projLine(i) = sampleLine(i): Next
    i = ParseProject
    projPath = "": dirty = 0
    _Title "ChipsyStudio - Lost Kitten (sample)"
End Sub

Sub OpenProject
    Dim f As String, fh, s As String
    f = _OpenFileDialog$("Open ChipsyStudio project", "", "*.cst", "ChipsyStudio projects", 0)
    _KeyClear
    If f = "" Then Exit Sub
    projCount = 0
    fh = FreeFile
    Open f For Input As #fh
    Do Until EOF(fh) Or projCount >= 8000
        Line Input #fh, s
        projCount = projCount + 1: projLine(projCount) = s
    Loop
    Close #fh
    If ParseProject Then
        projPath = f: dirty = 0
        _Title "ChipsyStudio - " + ShortName(f)
        Toastit "Opened " + ShortName(f)
    Else
        Toastit "That doesn't look like a ChipsyStudio project"
        LoadSample
    End If
End Sub

Sub SaveProject
    Dim f As String, fh, t, r, i, x, y, s As String
    f = _SaveFileDialog$("Save ChipsyStudio project", "mygame.cst", "*.cst", "ChipsyStudio projects")
    _KeyClear
    If f = "" Then Exit Sub
    If LCase$(Right$(f, 4)) <> ".cst" Then f = f + ".cst"
    fh = FreeFile
    Open f For Output As #fh
    Print #fh, "CHIPSYSTUDIO 1"
    Print #fh, "TITLE " + gTitle
    Print #fh, "THEEND " + gEnd
    If gTune1 <> "" Then Print #fh, "TUNE1 " + gTune1
    If gTune2 <> "" Then Print #fh, "TUNE2 " + gTune2
    If gTempo <> 12 Then Print #fh, "TEMPO " + Num(gTempo)
    If gSpeed <> 15 Then Print #fh, "MOVER " + Num(gSpeed)
    Print #fh, "START " + Num(startR) + " " + Num(startX) + " " + Num(startY)
    For t = 1 To 31
        s = "TILE " + Num(t) + " " + Num(tileSolid(t)) + " "
        For r = 0 To 7: s = s + H2(tileB(t, r)): Next
        If tileAn(t) Then
            s = s + " "
            For r = 0 To 7: s = s + H2(tileB2(t, r)): Next
        End If
        Print #fh, s
    Next
    For t = 0 To 31
        s = "SPRITE " + Num(t) + " "
        For r = 0 To 7: s = s + H2(sprB(t, r)): Next
        If sprAn(t) Then
            s = s + " "
            For r = 0 To 7: s = s + H2(sprB2(t, r)): Next
        End If
        Print #fh, s
    Next
    Print #fh, "ROOMS " + Num(nRooms)
    For r = 0 To nRooms - 1
        s = "PAL"
        For i = 0 To 8: s = s + " " + Num(rPal(r, i \ 3, i Mod 3)): Next
        Print #fh, s
        For y = 0 To 15
            s = ""
            For x = 0 To 15: s = s + H2(rMap(r, x, y)): Next
            Print #fh, s
        Next
        If rEdge(r, 0) <> -1 Or rEdge(r, 1) <> -1 Or rEdge(r, 2) <> -1 Or rEdge(r, 3) <> -1 Then
            Print #fh, "EDGES " + Num(rEdge(r, 0)) + " " + Num(rEdge(r, 1)) + " " + Num(rEdge(r, 2)) + " " + Num(rEdge(r, 3))
        End If
        Print #fh, "OBJS " + Num(nObj(r))
        For i = 0 To nObj(r) - 1
            s = "OBJ " + Num(oT(r, i)) + " " + Num(oX(r, i)) + " " + Num(oY(r, i)) + " " + Num(SprByte(oS(r, i))) + " " + Num(oA(r, i)) + " " + Num(oB(r, i)) + " " + Num(oC(r, i))
            If oK(r, i) <> 0 Then
                s = s + " " + Num(oE(r, i)) + " " + Num(oK(r, i))
            ElseIf oE(r, i) <> 0 Then
                s = s + " " + Num(oE(r, i))
            End If
            Print #fh, s
            Print #fh, "DLG " + oD(r, i)
            If oD2(r, i) <> "" Then Print #fh, "DLG2 " + oD2(r, i)
            If oRt(r, i) <> "" Then Print #fh, "ROUTE " + oRt(r, i)
        Next
    Next
    Print #fh, "END"
    Close #fh
    projPath = f: dirty = 0
    _Title "ChipsyStudio - " + ShortName(f)
    Toastit "Saved " + ShortName(f)
End Sub

Sub ExportRom
    Dim f As String, fh, i, s As String
    If Not BuildRom Then Toastit "Can't build the game: " + outText: Exit Sub
    f = _SaveFileDialog$("Export Chipsy ROM", "mygame.csy", "*.csy", "Chipsy ROMs")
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
    Toastit "Exported" + Str$(romEnd) + " bytes - open it in ChipsyForge (Ctrl+I) or play it there"
End Sub

' Write ChipsyPlayer with this game's ROM in its DATA lines
Sub ExportPlayer
    Dim f As String, fh, i, j, k, s As String, nm As String
    If Not BuildRom Then Toastit "Can't build the game: " + outText: Exit Sub
    nm = PlayerName
    s = ""
    For i = 1 To Len(nm)
        If InStr("\/:*?<>|" + Chr$(34), Mid$(nm, i, 1)) = 0 Then s = s + Mid$(nm, i, 1)
    Next
    If s = "" Then s = "mygame"
    f = _SaveFileDialog$("Export player", s + ".bas", "*.bas", "QB64 programs")
    _KeyClear
    If f = "" Then Exit Sub
    If LCase$(Right$(f, 4)) <> ".bas" Then f = f + ".bas"
    fh = FreeFile
    Open f For Output As #fh
    For i = 1 To tplCount
        If tplLine(i) = "{{GAME}}" Then
            Print #fh, "DATA " + Chr$(34) + nm + Chr$(34)
            Print #fh, "DATA" + Str$(romEnd)
            For j = 0 To romEnd - 1 Step 32
                s = ""
                For k = j To j + 31
                    If k < romEnd Then s = s + H2(rom(k))
                Next
                Print #fh, "DATA " + Chr$(34) + s + Chr$(34)
            Next
            Print #fh, "DATA " + Chr$(34) + "~END~" + Chr$(34)
        Else
            Print #fh, tplLine(i)
        End If
    Next
    Close #fh
    Toastit "Exported the player - compile it in QB64 to get your game's .exe"
End Sub

' The window title for an exported game: the title's first line
Function PlayerName$
    Dim t As String, i
    t = CleanText(gTitle)
    i = InStr(t, "|")
    If i > 0 Then t = Left$(t, i - 1)
    t = LTrim$(RTrim$(t))
    If Len(t) > 40 Then t = Left$(t, 40)
    If t = "" Then t = "Chipsy game"
    PlayerName = t
End Function

Sub ExportSource
    Dim f As String, fh, i
    If Not BuildRom Then Toastit "Can't build the game: " + outText: Exit Sub
    f = _SaveFileDialog$("Export assembly source", "mygame.c8y", "*.c8y", "Chipsy source")
    _KeyClear
    If f = "" Then Exit Sub
    If LCase$(Right$(f, 4)) <> ".c8y" Then f = f + ".c8y"
    fh = FreeFile
    Open f For Output As #fh
    For i = 1 To nLines: Print #fh, srcL(i): Next
    Close #fh
    Toastit "Saved the full source - open it in ChipsyForge and press F5"
End Sub

' ============================================================
'  From ChipsyForge: helpers, assembler, console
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

Function H4$ (v)
    H4 = Right$("000" + Hex$(v And 65535), 4)
End Function

Function ShortName$ (f As String)
    Dim p
    p = _InStrRev(f, "\")
    If _InStrRev(f, "/") > p Then p = _InStrRev(f, "/")
    ShortName = Mid$(f, p + 1)
End Function

Function CtrlIs (k, letter As String)
    Dim ctrlDown
    ctrlDown = _KeyDown(100305) Or _KeyDown(100306)
    CtrlIs = 0
    If Not ctrlDown Then Exit Function
    If k = Asc(LCase$(letter)) Or k = Asc(UCase$(letter)) Or k = Asc(UCase$(letter)) - 64 Then CtrlIs = -1
End Function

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

Sub EmClear (c)
    Dim i
    For i = 0 To 16383: fb(i) = c: Next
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

