' ============================================================
'  Chip8Studio - make CHIP-8 adventure and platform games,
'                GB Studio style
' ------------------------------------------------------------
'  Tiles    : draw 4x4 tiles and the player, mark tiles solid
'  Rooms    : paint 16x8-tile rooms, place objects, set exits
'  Messages : write the text for signs, people, gates and wins
'  Play     : test your game instantly (WASD / arrows to move)
'  Export   : save a .ch8 ROM for Chip8Craft or any emulator
'
'  Object actions
'   Scenery  - just blocks the way
'   Text     - shows a message when you walk into it
'   Door     - takes you to another room / position
'   Collect  - picked up, adds 1 to your item count
'   Gate     - opens if you have enough items, else shows a message
'   Win      - shows a message and ends the game
'   Enemy    - (platformer) patrols back and forth; touching it
'              sends you back to where you entered the room
'
'  Platformer tile types: Floor, Solid, Ladder (climb with W/S),
'  Spring (bounces you 4 tiles high). W jumps 2 tiles.
'
'  Exported games run best at 1200-1800 instructions/sec
'  (in Chip8Craft, press F7 until it shows 1200 or more).
' ============================================================
$exeicon:'chip8studio.ico'
$Resize:Off
DefLng A-Z

Const SW = 1120, SH = 720

' ---- Engine memory layout (generated from the tested engine) ----
Const LA_FONT = 1164, LA_TILES = 1384, LA_PLAYER = 1448, LA_START = 1452
Const LA_ROOMPTR = 1456, LA_MSGPTR = 1488, LA_OBJ = 1608, LA_FILLROW = 1032
Const LP_FONT = 1614, LP_TILES = 1834, LP_PLAYER = 1898, LP_START = 1902
Const LP_ROOMPTR = 1906, LP_MSGPTR = 1938, LP_OBJ = 2300, LP_FILLROW = 1478
Dim Shared L_FONT, L_TILES, L_PLAYER, L_START, L_ROOMPTR, L_MSGPTR, L_OBJ, L_FILLROW

Dim Shared charset As String
charset = " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.,!?'-:"

' ---- Engine machine code ----
Dim Shared engineB(0 To 2047) As _Unsigned _Byte, engineLen
Dim Shared engineHexA As String, engineHexP As String
Dim Shared gameMode ' 0 = adventure, 1 = platformer
' adventure engine
engineHexA = "6700A5ACF36586008410852043FF12148A30241423A86E002470F365A630FE1EF35560048D048CF47E043E18121823B8"
engineHexA = engineHexA + "6B05EBA1124A6B08EBA112526B07EBA1125A6B09EBA1126212308840895079FF126888408950790112688840895078FF"
engineHexA = engineHexA + "126888408950780148FF12C2481012B449FF1298490812A623503EFF12D0237E3000128C23F68480859023F66006F015"
engineHexA = engineHexA + "F007300012901230A630F36540FF128C860065071214A630F36541FF128C861065001214A630F36542FF128C86206400"
engineHexA = engineHexA + "1214A630F36543FF128C8630640F121423426003F01EF365400112EE400212F6400313004004132C4005133C128C8A10"
engineHexA = engineHexA + "241423B8128C861084208530246A12147701A610FE1E6001F05523426002F01EF06580048004A568F01E818081148114"
engineHexA = engineHexA + "829082248224D124246A128C807080153F0013028A20241423B8128C8A102414134080E0800480048004A648F01E00EE"
engineHexA = engineHexA + "A634F1658E008A104A00137AA610FE1EF065300013742342F165508013745190137400EE7E017AFF13586EFF00EE8190"
engineHexA = engineHexA + "811482808226822682268124A636F11EF065828063078232420013A2800472FF13986380803200EEA5B080608004F01E"
engineHexA = engineHexA + "F1658C008D1000EE00E023A860188D048CF4247CA634F1658E008A104A0013F6A610FE1EF065300013F02342F2658004"
engineHexA = engineHexA + "80048114811482248224A568F21ED0147E017AFF13CCA5A8814081148114825082248224D12400EE6000D01470083040"
engineHexA = engineHexA + "140A00EEA5D080A08004F01EF1658C008D1000E0680069002470F06540FF145440FE14488100811481148104A48CF11E"
engineHexA = engineHexA + "D89578043840144C6800790660018D048CF41428245CF00A245C00EE6000E0A1145C70013010145E00EE6004F01800EE"
engineHexA = engineHexA + "60A080C181D0A488F1551488601080C181D0A488F1551488A00000EE000000000040A0E0A0A0C0A0C0A0C06080808060"
engineHexA = engineHexA + "C0A0A0A0C0E080C080E0E080C080806080A0A060A0A0E0A0A0E0404040E0202020A040A0A0C0A0A080808080E0A0E0E0"
engineHexA = engineHexA + "A0A0C0A0A0A0A040A0A0A040C0A0C0808040A0A0C060C0A0C0A0A060804020C0E040404040A0A0A0A0E0A0A0A0A040A0"
engineHexA = engineHexA + "A0E0E0A0A0A040A0A0A0A0404040E0204080E0E0A0A0A0E040C04040E0C0204080E0C0204020C0A0A0E02020E080C020"
engineHexA = engineHexA + "C06080E0A0E0E020404040E0A0E0A0E0E0A0E020C0000000004000000040804040400040C02040004040400000000000"
engineHexA = engineHexA + "E000000040004000"
' platformer engine
engineHexP = "67006B00A76EF36586008410852043FF12168A3025D2257A6E00262EF365A7F2FE1EF35560048D048CF47E043E08121A"
engineHexP = engineHexP + "60A080C181D0A64AF15580408150A87AF15560006100620063006E00A87CFE1EF3557E043E80124CA7F6F1658E008A10"
engineHexP = engineHexP + "4A00129A2504F265822482248320620124F2F3558D108DD48DD48DD48DD48D04A7D2FE1EF0653000129480E07001A87C"
engineHexP = engineHexP + "FD1EF0557E017AFF1260258AF0073000129C6005F01524604003135A6007E0A112BA6009E0A112C012D2884078FF12C4"
engineHexP = engineHexP + "8840780189506A002374400212164003135A88408950254E3002130A6B006005E0A112EC6008E0A112F6129C88408950"
engineHexP = engineHexP + "79FF6A0012FE8840895079016A002374400212164003135A129C3B0013408840895079016A026008E0A16A0023744002"
engineHexP = engineHexP + "12164003135A3000129C4A0313366005E0A1133C129C6B042628129C6B02129C7BFF8840895079FF6A00237440021216"
engineHexP = engineHexP + "4003135A30016B00129C6014F018A87AF165840085106B00601EF015F0073000136C121648FF13BE481013AE49FF13CE"
engineHexP = engineHexP + "490813DE25243EFF13F2254E400113A8400313A83002139C4A0213AA25B48480859025B4600100EE8A00600000EEA7F2"
engineHexP = engineHexP + "F36542FF13AA86206400600200EEA7F2F36543FF13AA8630640F600200EEA7F2F36540FF13AA86006507600200EEA7F2"
engineHexP = engineHexP + "F36541FF13EE86106500600200EE600300EE25046003F01EF365400114144002141E4003142C40041432400514484006"
engineHexP = engineHexP + "13EE13AA8A1025D2258A6A0013AA8610842085306B002628600200EE7701244E139C807080153F0014448A2025D2258A"
engineHexP = engineHexP + "6A0013AA244E13AA8A1025D2144CA7D2FE1E6001F055253C6000F055251216287C013C0314EE6C00A7F6F2658E008A20"
engineHexP = engineHexP + "4A0014EE2512253C6000F05524FE88008824891048FF14C4481014C4254E400114C4400314C481908114811481148114"
engineHexP = engineHexP + "8184A87CF11EF065300014C4490714BA7901254E79FF400014C424FE808024F2F35514D024FE68008825828024F2F355"
engineHexP = engineHexP + "253C80E07001F055251224FE504014E8515014E8600300EE7E017AFF1470600000EE8DE08DD48DD4A7FAFD1E00EE24F2"
engineHexP = engineHexP + "F36500EE80E0800480048004A8FCF01E00EE24FE8004800481148114A72AF31ED01400EE819081148114811481148184"
engineHexP = engineHexP + "A87CF11EF0658E007EFF00EE24FE81148114811481148104A87CF11E00EE8190811481148114828082268124264AF11E"
engineHexP = engineHexP + "F0656201828232001574800680068006800600EE620F802200EEA77280608004F01EF1658C008D1000EE00E0257A6048"
engineHexP = engineHexP + "8D048CF4263AA7F6F1658E008A104A0015B4A7D2FE1EF065300015AE25127E017AFF159EA76A81408114811482508224"
engineHexP = engineHexP + "8224D12400EE6000D0147008304015C800EEA79280A08004F01EF1658C008D1000E068006900262EF06540FF161240FE"
engineHexP = engineHexP + "16068100811481148104A64EF11ED89578043840160A6800790660018D048CF415E6261AF00A261A00EE6000E0A1161A"
engineHexP = engineHexP + "70013010161C00EE6004F01800EE60A080C181D0A646F1551646601080C181D0A646F1551646A00000EEA00000EE0000"
engineHexP = engineHexP + "00000040A0E0A0A0C0A0C0A0C06080808060C0A0A0A0C0E080C080E0E080C080806080A0A060A0A0E0A0A0E0404040E0"
engineHexP = engineHexP + "202020A040A0A0C0A0A080808080E0A0E0E0A0A0C0A0A0A0A040A0A0A040C0A0C0808040A0A0C060C0A0C0A0A0608040"
engineHexP = engineHexP + "20C0E040404040A0A0A0A0E0A0A0A0A040A0A0E0E0A0A0A040A0A0A0A0404040E0204080E0E0A0A0A0E040C04040E0C0"
engineHexP = engineHexP + "204080E0C0204020C0A0A0E02020E080C020C06080E0A0E0E020404040E0A0E0A0E0E0A0E020C0000000004000000040"
engineHexP = engineHexP + "804040400040C02040004040400000000000E000000040004000"

' ---- Sample project ----
Dim Shared sampleLine(1 To 2, 1 To 200) As String, sampleCount(1 To 2)
Dim sl As String, sn
For sn = 1 To 2
    Do
        Read sl
        If sl = "~END~" Then Exit Do
        sampleCount(sn) = sampleCount(sn) + 1
        sampleLine(sn, sampleCount(sn)) = sl
    Loop
Next
' adventure sample
Data "C8STUDIO 1"
Data "TILE 0 00000000 0"
Data "TILE 1 F0A0F050 1"
Data "TILE 2 00401000 0"
Data "TILE 3 40A04060 0"
Data "TILE 4 F090F060 0"
Data "TILE 5 A0A0A0A0 0"
Data "TILE 6 F090F0F0 0"
Data "TILE 7 6060F060 0"
Data "TILE 8 60F0F060 1"
Data "TILE 9 00A05000 1"
Data "TILE 10 00000000 0"
Data "TILE 11 00000000 0"
Data "TILE 12 00000000 0"
Data "TILE 13 00000000 0"
Data "TILE 14 00000000 0"
Data "TILE 15 00000000 0"
Data "PLAYER 60F06090"
Data "START 0 2 4 0"
Data "MODE 0"
Data "ROOMS 2"
Data "EXITS -1 -1 1 -1"
Data "1111111111111111"
Data "1000000000000001"
Data "1002200008000001"
Data "1002200000000000"
Data "1000000000000000"
Data "1000000099900001"
Data "1000000099900001"
Data "1111111111111111"
Data "EXITS -1 -1 -1 0"
Data "1111111111111111"
Data "1000000010000001"
Data "1000000010000001"
Data "0000000010000001"
Data "0000000000000001"
Data "1000000010000001"
Data "1000000010080001"
Data "1111111111111111"
Data "OBJECTS 5"
Data "0 5 1 4 1 1 0 0"
Data "0 12 5 3 3 0 0 0"
Data "0 3 6 7 1 2 0 0"
Data "1 8 4 5 4 1 3 0"
Data "1 13 2 6 5 4 0 0"
Data "MESSAGES"
Data "CHIP-8 STUDIO DEMO|WASD TO MOVE|ANY KEY TO START"
Data "THE OLD SIGN SAYS: A KEY LIES BY THE LAKE."
Data "HELLO TRAVELLER! THE TREASURE IS EAST, PAST THE GATE."
Data "THE GATE IS LOCKED. YOU NEED A KEY."
Data "YOU FOUND THE TREASURE!|THE END"
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data "END"
Data "~END~"
' platformer sample
Data "C8STUDIO 1"
Data "TILE 0 00000000 0"
Data "TILE 1 F0A0F050 1"
Data "TILE 2 90F090F0 2"
Data "TILE 3 F04020F0 3"
Data "TILE 4 60B0D060 0"
Data "TILE 5 9060F090 0"
Data "TILE 6 80F0E080 0"
Data "TILE 7 F090F040 0"
Data "TILE 8 A0A0A0A0 0"
Data "TILE 9 00000000 0"
Data "TILE 10 00000000 0"
Data "TILE 11 00000000 0"
Data "TILE 12 00000000 0"
Data "TILE 13 00000000 0"
Data "TILE 14 00000000 0"
Data "TILE 15 00000000 0"
Data "PLAYER 60F06090"
Data "START 0 1 6 0"
Data "MODE 1"
Data "ROOMS 2"
Data "EXITS -1 -1 1 -1"
Data "1111111111111111"
Data "1000000000000000"
Data "1000000000000000"
Data "1000000200000000"
Data "1000000211111111"
Data "1000000200000001"
Data "1000000200000001"
Data "1111111111111111"
Data "EXITS -1 -1 -1 0"
Data "1111111111111111"
Data "0000000000000001"
Data "0000000000000001"
Data "0000000000000001"
Data "1111100000000111"
Data "1000000000000001"
Data "1000000000000001"
Data "1111111111311111"
Data "OBJECTS 5"
Data "0 4 6 4 3 0 0 0"
Data "0 11 6 7 1 1 0 0"
Data "0 12 3 5 6 0 0 0"
Data "1 7 6 8 4 1 2 0"
Data "1 13 3 6 5 3 0 0"
Data "MESSAGES"
Data "PLATFORM DEMO|A D: MOVE  W: JUMP|W S: CLIMB"
Data "CLIMB THE LADDER AND JUMP OVER THE CRAB!"
Data "THE GATE NEEDS A COIN."
Data "YOU REACHED THE FLAG!|THE END"
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data ""
Data "END"
Data "~END~"

' ---- The project ----
Dim Shared tileB(15, 3), tileKind(15), playerB(3)
Dim Shared roomCount, roomMap(15, 15, 7), roomExit(15, 3)
Dim Shared objCount, oRoom(31), oX(31), oY(31), oTile(31), oAct(31), oA(31), oB(31), oC(31)
Dim Shared msgText(31) As String
Dim Shared startRoom, startX, startY, introMsg
Dim Shared projPath As String
Dim Shared projLine(1 To 300) As String, projCount, projAt

' ---- Build output ----
Dim Shared romMem(4095) As _Unsigned _Byte
Dim Shared bpos, romSize, buildOK, buildErr As String
Dim Shared pairSpr(1 To 1024) As String, pairAddr(1 To 1024), pairCount
Dim Shared wrapLine(1 To 60) As String, wrapN, wrapTotal

' ---- Built-in emulator (for the Play tab) ----
Dim Shared em(4095) As _Unsigned _Byte
Dim Shared eV(15), eStack(15), esp, epc, eI, eDT, eST
Dim Shared eDisp(63, 31) As _Byte, eKeys(15), ePrev(15), eWait, eWaitX, eRunning
Dim Shared keyChar(15) As String, emImg, phase As Single

' ---- UI state ----
Const TAB_TILES = 0, TAB_ROOMS = 1, TAB_MSGS = 2, TAB_PLAY = 3
Dim Shared curTab, selTile, selRoom, selObj, selMsg, roomTool
Dim Shared mx, my, mb1, mb2, click1, click2, wasB1, wasB2
Dim Shared uiMsg As String, uiMsgUntil As Double
Dim Shared bitm(3)
Dim Shared actName(6) As String, kindName(3) As String
actName(0) = "Scenery": actName(1) = "Text": actName(2) = "Door"
actName(3) = "Collect": actName(4) = "Gate": actName(5) = "Win": actName(6) = "Enemy"
kindName(0) = "Floor": kindName(1) = "Solid": kindName(2) = "Ladder": kindName(3) = "Spring"
bitm(0) = 128: bitm(1) = 64: bitm(2) = 32: bitm(3) = 16

Dim i
For i = 0 To 15: keyChar(i) = Mid$("x123qweasdzc4rfv", i + 1, 1): Next

Screen _NewImage(SW, SH, 32)
_Title "Chip8Studio"
_ScreenMove _Middle
emImg = _NewImage(64, 32, 32)

SetMode 0
LoadSample
selTile = 1: curTab = TAB_ROOMS: selObj = -1

Dim k, frameN, w
Do
    ' ---- Mouse ----
    Do While _MouseInput: Loop
    mx = _MouseX: my = _MouseY
    mb1 = _MouseButton(1): mb2 = _MouseButton(2)
    click1 = (mb1 And Not wasB1): click2 = (mb2 And Not wasB2)
    wasB1 = mb1: wasB2 = mb2

    ' ---- Keyboard ----
    k = _KeyHit
    If curTab = TAB_MSGS And k > 0 Then TypeKey k
    If k = 27 And curTab = TAB_PLAY Then curTab = TAB_ROOMS: eRunning = 0

    frameN = frameN + 1
    If frameN Mod 15 = 1 Then i = BuildRom

    Cls , _RGB32(28, 28, 36)
    _PrintMode _KeepBackground
    DrawTopBar
    Select Case curTab
        Case TAB_TILES: TilesTab
        Case TAB_ROOMS: RoomsTab
        Case TAB_MSGS: MessagesTab
        Case TAB_PLAY: PlayTab
    End Select

    If Timer < uiMsgUntil Then
        w = _PrintWidth(uiMsg) + 30
        Line ((SW - w) \ 2, SH - 46)-((SW + w) \ 2, SH - 16), _RGBA32(0, 0, 0, 220), BF
        Line ((SW - w) \ 2, SH - 46)-((SW + w) \ 2, SH - 16), _RGB32(240, 170, 60), B
        Color _RGB32(255, 220, 140)
        _PrintString ((SW - _PrintWidth(uiMsg)) \ 2, SH - 39), uiMsg
    End If

    _Display
    _Limit 60
Loop

' ============================================================
'  UI helpers
' ============================================================
Sub SetMode (m)
    Dim h As String, i
    gameMode = m
    If m = 0 Then
        h = engineHexA
        L_FONT = LA_FONT: L_TILES = LA_TILES: L_PLAYER = LA_PLAYER: L_START = LA_START
        L_ROOMPTR = LA_ROOMPTR: L_MSGPTR = LA_MSGPTR: L_OBJ = LA_OBJ: L_FILLROW = LA_FILLROW
    Else
        h = engineHexP
        L_FONT = LP_FONT: L_TILES = LP_TILES: L_PLAYER = LP_PLAYER: L_START = LP_START
        L_ROOMPTR = LP_ROOMPTR: L_MSGPTR = LP_MSGPTR: L_OBJ = LP_OBJ: L_FILLROW = LP_FILLROW
    End If
    engineLen = Len(h) \ 2
    For i = 0 To engineLen - 1: engineB(i) = Val("&H" + Mid$(h, i * 2 + 1, 2)): Next
End Sub

Function KindColor~& (k)
    Select Case k
        Case 1: KindColor = _RGB32(220, 80, 80)
        Case 2: KindColor = _RGB32(80, 160, 255)
        Case 3: KindColor = _RGB32(255, 210, 60)
        Case Else: KindColor = _RGB32(70, 70, 80)
    End Select
End Function

Function IsSolid (t)
    IsSolid = (tileKind(t) = 1)
End Function

Sub Say (t As String)
    uiMsg = t: uiMsgUntil = Timer + 3
End Sub

Function Inside (x, y, w, h)
    Inside = (mx >= x And mx < x + w And my >= y And my < y + h)
End Function

' Draws a button; returns -1 when left-clicked
Function Btn (x, y, w, h, lbl As String, active)
    Dim hov
    hov = Inside(x, y, w, h)
    If active Then
        Line (x, y)-(x + w - 1, y + h - 1), _RGB32(200, 130, 40), BF
    ElseIf hov Then
        Line (x, y)-(x + w - 1, y + h - 1), _RGB32(70, 70, 88), BF
    Else
        Line (x, y)-(x + w - 1, y + h - 1), _RGB32(52, 52, 66), BF
    End If
    Color _RGB32(235, 235, 240)
    _PrintString (x + (w - _PrintWidth(lbl)) \ 2, y + (h - 16) \ 2), lbl
    Btn = (hov And click1)
End Function

' "label  value  [-] [+]"  - returns the new value
Function Spin (x, y, lbl As String, v, lo, hi, shown As String)
    Dim nv
    nv = v
    Color _RGB32(180, 180, 195)
    _PrintString (x, y + 4), lbl
    Color _RGB32(255, 255, 255)
    _PrintString (x + 110, y + 4), shown
    If Btn(x + 230, y, 30, 24, "-", 0) Then nv = nv - 1
    If Btn(x + 264, y, 30, 24, "+", 0) Then nv = nv + 1
    If nv < lo Then nv = hi
    If nv > hi Then nv = lo
    Spin = nv
End Function

Sub Txt (x, y, t As String, c As _Unsigned Long)
    Color c
    _PrintString (x, y), t
End Sub

' Draw a 4x4 tile (from 4 bytes) at pixel size s
Sub DrawSprite (x, y, b0, b1, b2, b3, s, c As _Unsigned Long)
    Dim r, cc, b
    For r = 0 To 3
        Select Case r
            Case 0: b = b0
            Case 1: b = b1
            Case 2: b = b2
            Case Else: b = b3
        End Select
        For cc = 0 To 3
            If b And bitm(cc) Then Line (x + cc * s, y + r * s)-(x + cc * s + s - 1, y + r * s + s - 1), c, BF
        Next
    Next
End Sub

Sub DrawTile (x, y, t, s, c As _Unsigned Long)
    DrawSprite x, y, tileB(t, 0), tileB(t, 1), tileB(t, 2), tileB(t, 3), s, c
End Sub

Sub DrawTopBar
    Dim t As String, x, f As String
    Line (0, 0)-(SW, 40), _RGB32(18, 18, 24), BF
    If Btn(10, 8, 90, 26, "Tiles", curTab = TAB_TILES) Then curTab = TAB_TILES
    If Btn(104, 8, 90, 26, "Rooms", curTab = TAB_ROOMS) Then curTab = TAB_ROOMS
    If Btn(198, 8, 100, 26, "Messages", curTab = TAB_MSGS) Then curTab = TAB_MSGS
    If Btn(302, 8, 90, 26, "> Play", curTab = TAB_PLAY) Then StartPlay
    If curTab <> TAB_PLAY Then eRunning = 0
    If gameMode = 0 Then f = "Adventure" Else f = "Platformer"
    If Btn(398, 8, 120, 26, f, 0) Then
        SetMode 1 - gameMode
        If gameMode = 0 Then Say "Adventure game: top-down, walk anywhere" Else Say "Platform game: gravity, jumping, ladders, springs, enemies"
    End If

    x = SW - 5 * 84 - 10
    If Btn(x, 8, 80, 26, "New", 0) Then NewProject: Say "New project"
    If Btn(x + 84, 8, 80, 26, "Sample", 0) Then LoadSample: Say "Loaded the sample game"
    If Btn(x + 168, 8, 80, 26, "Open", 0) Then OpenProject
    If Btn(x + 252, 8, 80, 26, "Save", 0) Then SaveProject
    If Btn(x + 336, 8, 80, 26, "Export", 0) Then ExportRom

    If buildOK Then
        t = "ROM " + LTrim$(Str$(romSize)) + "/3584"
        Txt 530, 13, t, _RGB32(140, 200, 140)
    Else
        Txt 530, 13, buildErr, _RGB32(255, 120, 120)
    End If
End Sub

' ============================================================
'  Tiles tab
' ============================================================
Sub TilesTab
    Dim t, x, y, r, c, gx, gy, cs, isPl, b
    Txt 20, 56, "Tiles (click to edit)", _RGB32(240, 170, 60)
    For t = 0 To 15
        x = 20 + (t Mod 4) * 84: y = 80 + (t \ 4) * 84
        Line (x, y)-(x + 75, y + 75), _RGB32(10, 14, 10), BF
        DrawTile x + 6, y + 6, t, 16, _RGB32(90, 255, 130)
        If tileKind(t) Then Line (x, y)-(x + 75, y + 75), KindColor(tileKind(t)), B
        If t = selTile Then Line (x - 2, y - 2)-(x + 77, y + 77), _RGB32(240, 170, 60), B
        Txt x + 2, y + 2, LTrim$(Str$(t)), _RGB32(120, 120, 140)
        If Inside(x, y, 76, 76) And click1 Then selTile = t
    Next
    ' Player slot
    x = 20: y = 430
    Txt 20, 410, "Player", _RGB32(240, 170, 60)
    Line (x, y)-(x + 75, y + 75), _RGB32(10, 14, 10), BF
    DrawSprite x + 6, y + 6, playerB(0), playerB(1), playerB(2), playerB(3), 16, _RGB32(255, 200, 90)
    If selTile = 16 Then Line (x - 2, y - 2)-(x + 77, y + 77), _RGB32(240, 170, 60), B
    If Inside(x, y, 76, 76) And click1 Then selTile = 16
    Txt 20, 530, "Outline colour = tile type:", _RGB32(150, 150, 165)
    Txt 30, 550, "Solid", KindColor(1)
    If gameMode = 1 Then Txt 90, 550, "Ladder", KindColor(2): Txt 160, 550, "Spring", KindColor(3)
    Txt 20, 575, "Tile 0 is the floor", _RGB32(150, 150, 165)

    ' Big pixel editor
    isPl = (selTile = 16)
    gx = 420: gy = 80: cs = 80
    If isPl Then
        Txt gx, 56, "Editing: Player", _RGB32(240, 170, 60)
    Else
        Txt gx, 56, "Editing: Tile" + Str$(selTile), _RGB32(240, 170, 60)
    End If
    For r = 0 To 3
        For c = 0 To 3
            x = gx + c * cs: y = gy + r * cs
            If isPl Then b = playerB(r) Else b = tileB(selTile, r)
            If b And bitm(c) Then
                Line (x, y)-(x + cs - 2, y + cs - 2), _RGB32(90, 255, 130), BF
            Else
                Line (x, y)-(x + cs - 2, y + cs - 2), _RGB32(16, 22, 16), BF
            End If
            If Inside(x, y, cs, cs) And (click1 Or click2) Then
                If click1 Then b = b Xor bitm(c) Else b = b And Not bitm(c)
                If isPl Then playerB(r) = b Else tileB(selTile, r) = b
            End If
        Next
    Next
    Txt gx, gy + 4 * cs + 10, "Left click: toggle pixel   Right click: clear", _RGB32(150, 150, 165)

    y = gy + 4 * cs + 40
    If Not isPl Then
        If Btn(gx, y, 200, 30, "Type: " + kindName(tileKind(selTile)), tileKind(selTile) <> 0) Then
            tileKind(selTile) = tileKind(selTile) + 1
            If gameMode = 0 And tileKind(selTile) > 1 Then tileKind(selTile) = 0
            If tileKind(selTile) > 3 Then tileKind(selTile) = 0
        End If
        If gameMode = 0 And tileKind(selTile) > 1 Then Txt gx, y + 36, "(ladders and springs only work in platform games)", _RGB32(255, 160, 100)
    End If
    If Btn(gx + 210, y, 110, 30, "Clear", 0) Then
        For r = 0 To 3
            If isPl Then playerB(r) = 0 Else tileB(selTile, r) = 0
        Next
    End If
    If Btn(gx + 330, y, 110, 30, "Invert", 0) Then
        For r = 0 To 3
            If isPl Then playerB(r) = playerB(r) Xor &HF0 Else tileB(selTile, r) = tileB(selTile, r) Xor &HF0
        Next
    End If

    ' Preview at real CHIP-8 size x4 in a strip
    Txt 800, 56, "Actual size (x4)", _RGB32(150, 150, 165)
    Line (800, 80)-(800 + 64 * 4, 80 + 16 * 4), _RGB32(10, 14, 10), BF
    For t = 0 To 15
        DrawTile 800 + t * 16, 84, t, 4, _RGB32(90, 255, 130)
        DrawTile 800 + t * 16, 112, t, 4, _RGB32(90, 255, 130)
    Next
End Sub

' ============================================================
'  Rooms tab
' ============================================================
Function ObjAt (r, x, y)
    Dim i
    ObjAt = -1
    For i = 0 To objCount - 1
        If oRoom(i) = r And oX(i) = x And oY(i) = y Then ObjAt = i: Exit Function
    Next
End Function

Sub DeleteObj (n)
    Dim i
    For i = n To objCount - 2
        oRoom(i) = oRoom(i + 1): oX(i) = oX(i + 1): oY(i) = oY(i + 1)
        oTile(i) = oTile(i + 1): oAct(i) = oAct(i + 1)
        oA(i) = oA(i + 1): oB(i) = oB(i + 1): oC(i) = oC(i + 1)
    Next
    objCount = objCount - 1
    selObj = -1
End Sub

Function ExitName$ (e)
    If e < 0 Then ExitName = "none" Else ExitName = "Room" + Str$(e)
End Function

Function ActColor~& (a)
    Select Case a
        Case 1: ActColor = _RGB32(90, 170, 255)
        Case 2: ActColor = _RGB32(200, 120, 255)
        Case 3: ActColor = _RGB32(255, 220, 80)
        Case 4: ActColor = _RGB32(255, 140, 60)
        Case 5: ActColor = _RGB32(255, 90, 160)
        Case 6: ActColor = _RGB32(255, 70, 70)
        Case Else: ActColor = _RGB32(150, 150, 150)
    End Select
End Function

Sub RoomsTab
    Dim r, x, y, cx, cy, gx, gy, cs, t, o, d, n
    If selTile > 15 Then selTile = 1
    ' Room list
    Txt 10, 52, "Rooms", _RGB32(240, 170, 60)
    For r = 0 To roomCount - 1
        If Btn(10, 72 + r * 28, 110, 24, "Room" + Str$(r), r = selRoom) Then selRoom = r: selObj = -1
    Next
    y = 72 + roomCount * 28 + 6
    If roomCount < 16 Then
        If Btn(10, y, 110, 24, "+ Add room", 0) Then AddRoom
    End If
    If roomCount > 1 Then
        If Btn(10, y + 28, 110, 24, "- Last room", 0) Then RemoveLastRoom
    End If

    ' Canvas: 16 x 8 cells, 40px each
    gx = 140: gy = 70: cs = 40
    Line (gx - 2, gy - 2)-(gx + 16 * cs + 1, gy + 8 * cs + 1), _RGB32(240, 170, 60), B
    Line (gx, gy)-(gx + 16 * cs - 1, gy + 8 * cs - 1), _RGB32(10, 16, 10), BF
    For cy = 0 To 7
        For cx = 0 To 15
            x = gx + cx * cs: y = gy + cy * cs
            Line (x, y)-(x + cs - 1, y + cs - 1), _RGB32(22, 30, 22), B
            t = roomMap(selRoom, cx, cy)
            DrawTile x, y, t, 10, _RGB32(90, 255, 130)
            Select Case tileKind(t)
                Case 1: Line (x + 1, y + 1)-(x + cs - 2, y + cs - 2), _RGBA32(255, 60, 60, 55), BF
                Case 2: If gameMode = 1 Then Line (x + 1, y + 1)-(x + cs - 2, y + cs - 2), _RGBA32(80, 160, 255, 60), BF
                Case 3: If gameMode = 1 Then Line (x + 1, y + 1)-(x + cs - 2, y + cs - 2), _RGBA32(255, 210, 60, 60), BF
            End Select
        Next
    Next
    ' Objects
    For o = 0 To objCount - 1
        If oRoom(o) = selRoom Then
            x = gx + oX(o) * cs: y = gy + oY(o) * cs
            Line (x, y)-(x + cs - 1, y + cs - 1), _RGB32(10, 16, 10), BF
            DrawTile x, y, oTile(o), 10, ActColor(oAct(o))
            Line (x, y)-(x + cs - 1, y + cs - 1), ActColor(oAct(o)), B
            If o = selObj Then Line (x - 2, y - 2)-(x + cs + 1, y + cs + 1), _RGB32(255, 255, 255), B
        End If
    Next
    ' Player start
    If startRoom = selRoom Then
        x = gx + startX * cs: y = gy + startY * cs
        DrawSprite x, y, playerB(0), playerB(1), playerB(2), playerB(3), 10, _RGB32(255, 200, 90)
        Line (x, y)-(x + cs - 1, y + cs - 1), _RGB32(255, 200, 90), B
    End If
    ' Exit arrows
    If roomExit(selRoom, 0) >= 0 Then Txt gx + 8 * cs - 4, gy - 18, "^", _RGB32(200, 120, 255)
    If roomExit(selRoom, 1) >= 0 Then Txt gx + 8 * cs - 4, gy + 8 * cs + 4, "v", _RGB32(200, 120, 255)
    If roomExit(selRoom, 2) >= 0 Then Txt gx + 16 * cs + 6, gy + 4 * cs - 8, ">", _RGB32(200, 120, 255)
    If roomExit(selRoom, 3) >= 0 Then Txt gx - 14, gy + 4 * cs - 8, "<", _RGB32(200, 120, 255)

    ' Mouse on the canvas
    If Inside(gx, gy, 16 * cs, 8 * cs) Then
        cx = (mx - gx) \ cs: cy = (my - gy) \ cs
        Line (gx + cx * cs, gy + cy * cs)-(gx + cx * cs + cs - 1, gy + cy * cs + cs - 1), _RGB32(255, 255, 255), B
        Select Case roomTool
            Case 0 ' paint tiles
                If mb1 Then roomMap(selRoom, cx, cy) = selTile
                If mb2 Then roomMap(selRoom, cx, cy) = 0
            Case 1 ' objects
                If click1 Then
                    o = ObjAt(selRoom, cx, cy)
                    If o >= 0 Then
                        selObj = o
                    ElseIf objCount < 32 Then
                        n = objCount
                        oRoom(n) = selRoom: oX(n) = cx: oY(n) = cy
                        oTile(n) = selTile: oAct(n) = 1: oA(n) = 0: oB(n) = 0: oC(n) = 0
                        objCount = objCount + 1: selObj = n
                    Else
                        Say "That's the limit of 32 objects"
                    End If
                End If
                If click2 Then
                    o = ObjAt(selRoom, cx, cy)
                    If o >= 0 Then DeleteObj o
                End If
            Case 2 ' player start
                If click1 Then startRoom = selRoom: startX = cx: startY = cy
        End Select
    End If

    ' Tools
    y = gy + 8 * cs + 24
    If Btn(gx, y, 140, 28, "Paint tiles", roomTool = 0) Then roomTool = 0
    If Btn(gx + 146, y, 140, 28, "Objects", roomTool = 1) Then roomTool = 1
    If Btn(gx + 292, y, 140, 28, "Player start", roomTool = 2) Then roomTool = 2
    Select Case roomTool
        Case 0: Txt gx + 446, y + 6, "Left: paint  Right: erase", _RGB32(150, 150, 165)
        Case 1: Txt gx + 446, y + 6, "Left: add/select  Right: delete", _RGB32(150, 150, 165)
        Case 2: Txt gx + 446, y + 6, "Click where the game starts", _RGB32(150, 150, 165)
    End Select

    ' Tile strip
    y = y + 40
    Txt gx, y + 10, "Tile:", _RGB32(180, 180, 195)
    For t = 0 To 15
        x = gx + 50 + t * 36
        Line (x, y)-(x + 31, y + 31), _RGB32(10, 16, 10), BF
        DrawTile x + 4, y + 4, t, 6, _RGB32(90, 255, 130)
        If t = selTile Then Line (x - 2, y - 2)-(x + 33, y + 33), _RGB32(240, 170, 60), B
        If Inside(x, y, 32, 32) And click1 Then
            selTile = t
            If roomTool = 1 And selObj >= 0 Then oTile(selObj) = t
        End If
    Next

    ' Exits
    y = y + 50
    Txt gx, y + 4, "Exits from this room (walk off the edge):", _RGB32(180, 180, 195)
    y = y + 28
    For d = 0 To 3
        x = gx + d * 160
        Txt x, y + 4, Mid$("NSEW", d + 1, 1) + ":", _RGB32(200, 120, 255)
        If Btn(x + 22, y, 120, 26, ExitName(roomExit(selRoom, d)), 0) Then
            roomExit(selRoom, d) = roomExit(selRoom, d) + 1
            If roomExit(selRoom, d) >= roomCount Then roomExit(selRoom, d) = -1
        End If
    Next

    ObjectPanel
End Sub

Sub ObjectPanel
    Dim px, py, o, t As String
    px = 820: py = 70
    Line (px - 10, py - 10)-(SW - 10, py + 470), _RGB32(36, 36, 46), BF
    If selObj < 0 Or selObj >= objCount Then
        Txt px, py, "Objects", _RGB32(240, 170, 60)
        Txt px, py + 30, "Choose the Objects tool,", _RGB32(170, 170, 185)
        Txt px, py + 48, "pick a tile below the room,", _RGB32(170, 170, 185)
        Txt px, py + 66, "then click a square.", _RGB32(170, 170, 185)
        Txt px, py + 100, "Objects: " + LTrim$(Str$(objCount)) + " / 32", _RGB32(170, 170, 185)
        Txt px, py + 140, "Colours:", _RGB32(170, 170, 185)
        For o = 0 To 5 + gameMode
            Txt px + 10, py + 162 + o * 18, actName(o), ActColor(o)
        Next
        Exit Sub
    End If
    o = selObj
    If oRoom(o) <> selRoom Then selObj = -1: Exit Sub
    Txt px, py, "Object at" + Str$(oX(o)) + "," + Str$(oY(o)), _RGB32(240, 170, 60)
    Line (px + 220, py - 4)-(px + 260, py + 36), _RGB32(10, 16, 10), BF
    DrawTile px + 222, py - 2, oTile(o), 9, ActColor(oAct(o))

    oTile(o) = Spin(px, py + 44, "Tile", oTile(o), 0, 15, LTrim$(Str$(oTile(o))))
    oAct(o) = Spin(px, py + 74, "Action", oAct(o), 0, 5 + gameMode, actName(oAct(o)))

    py = py + 116
    Select Case oAct(o)
        Case 0
            Txt px, py, "Blocks the way. Nothing else.", _RGB32(170, 170, 185)
        Case 1
            oA(o) = ClampMsg(Spin(px, py, "Message", oA(o), 0, 31, "#" + LTrim$(Str$(oA(o)))))
            MsgHint px, py + 30, oA(o)
        Case 2
            oA(o) = Spin(px, py, "To room", oA(o), 0, roomCount - 1, LTrim$(Str$(oA(o))))
            oB(o) = Spin(px, py + 30, "X", oB(o), 0, 15, LTrim$(Str$(oB(o))))
            oC(o) = Spin(px, py + 60, "Y", oC(o), 0, 7, LTrim$(Str$(oC(o))))
            Txt px, py + 94, "Where the player arrives.", _RGB32(170, 170, 185)
        Case 3
            Txt px, py, "Picked up when touched.", _RGB32(170, 170, 185)
            Txt px, py + 18, "Adds 1 to the item count.", _RGB32(170, 170, 185)
        Case 4
            oA(o) = Spin(px, py, "Needs items", oA(o), 0, 32, LTrim$(Str$(oA(o))))
            oB(o) = ClampMsg(Spin(px, py + 30, "Locked text", oB(o), 0, 31, "#" + LTrim$(Str$(oB(o)))))
            MsgHint px, py + 60, oB(o)
            Txt px, py + 80, "Opens when you have enough.", _RGB32(170, 170, 185)
        Case 5
            oA(o) = ClampMsg(Spin(px, py, "Message", oA(o), 0, 31, "#" + LTrim$(Str$(oA(o)))))
            MsgHint px, py + 30, oA(o)
            Txt px, py + 50, "Shows this, then the game ends.", _RGB32(170, 170, 185)
        Case 6
            Txt px, py, "Walks left and right along", _RGB32(170, 170, 185)
            Txt px, py + 18, "its platform, turning at walls", _RGB32(170, 170, 185)
            Txt px, py + 36, "and ledges. Touching it sends", _RGB32(170, 170, 185)
            Txt px, py + 54, "you back to the room's entrance.", _RGB32(170, 170, 185)
    End Select

    If gameMode = 1 And (oAct(o) = 3) Then Txt px, 440, "Walk through it to collect.", _RGB32(140, 200, 255)
    If Btn(px, 470, 140, 28, "Delete object", 0) Then DeleteObj o
End Sub

Function ClampMsg (v)
    If v < 0 Then v = 0
    If v > 31 Then v = 31
    ClampMsg = v
End Function

Sub MsgHint (x, y, m)
    Dim t As String
    t = msgText(m)
    If t = "" Then t = "(empty - write it in Messages)"
    If Len(t) > 34 Then t = Left$(t, 32) + ".."
    Txt x, y, t, _RGB32(140, 200, 255)
End Sub

Sub AddRoom
    Dim x, y
    If roomCount >= 16 Then Exit Sub
    For y = 0 To 7
        For x = 0 To 15
            roomMap(roomCount, x, y) = 0
            If x = 0 Or y = 0 Or x = 15 Or y = 7 Then roomMap(roomCount, x, y) = 1
        Next
    Next
    For x = 0 To 3: roomExit(roomCount, x) = -1: Next
    selRoom = roomCount: selObj = -1
    roomCount = roomCount + 1
End Sub

Sub RemoveLastRoom
    Dim r, i, d
    If roomCount <= 1 Then Exit Sub
    r = roomCount - 1
    i = 0
    Do While i < objCount
        If oRoom(i) = r Then DeleteObj i Else i = i + 1
    Loop
    roomCount = r
    For i = 0 To roomCount - 1
        For d = 0 To 3
            If roomExit(i, d) = r Then roomExit(i, d) = -1
        Next
    Next
    For i = 0 To objCount - 1
        If oAct(i) = 2 And oA(i) = r Then oA(i) = 0
    Next
    If startRoom = r Then startRoom = 0
    If selRoom >= roomCount Then selRoom = roomCount - 1
    selObj = -1
End Sub

' ============================================================
'  Messages tab
' ============================================================
Sub MessagesTab
    Dim i, y, t As String, px, py, l, c, ch, g, r, col, b, x0, y0
    Txt 10, 52, "Messages", _RGB32(240, 170, 60)
    For i = 0 To 31
        y = 72 + i * 19
        t = LTrim$(Str$(i)) + ": " + msgText(i)
        If Len(t) > 38 Then t = Left$(t, 36) + ".."
        If i = selMsg Then Line (8, y - 1)-(330, y + 17), _RGB32(200, 130, 40), BF
        If Inside(8, y - 1, 322, 19) Then
            If i <> selMsg Then Line (8, y - 1)-(330, y + 17), _RGB32(52, 52, 66), BF
            If click1 Then selMsg = i
        End If
        Txt 12, y, t, _RGB32(230, 230, 235)
    Next

    px = 360: py = 60
    Txt px, py, "Message" + Str$(selMsg) + "  - just type. Enter = new line, Backspace = delete", _RGB32(240, 170, 60)
    Line (px, py + 24)-(SW - 20, py + 84), _RGB32(14, 14, 20), BF
    Line (px, py + 24)-(SW - 20, py + 84), _RGB32(90, 90, 110), B
    t = msgText(selMsg)
    If (Timer * 2) Mod 2 = 0 Then t = t + "_"
    Txt px + 8, py + 34, Left$(t, 90), _RGB32(255, 255, 255)
    If Len(t) > 90 Then Txt px + 8, py + 54, Mid$(t, 91), _RGB32(255, 255, 255)

    ' Preview on a CHIP-8 sized screen (x8)
    Txt px, py + 100, "Preview", _RGB32(180, 180, 195)
    Line (px, py + 120)-(px + 512 + 3, py + 120 + 256 + 3), _RGB32(240, 170, 60), B
    Line (px + 2, py + 122)-(px + 513, py + 377), _RGB32(8, 18, 10), BF
    WrapMsg msgText(selMsg)
    For l = 1 To wrapN
        t = RTrim$(wrapLine(l))
        For c = 1 To Len(t)
            g = InStr(charset, Mid$(t, c, 1)) - 1
            If g < 0 Then g = 0
            For r = 0 To 4
                b = engineB(L_FONT - &H200 + g * 5 + r)
                For col = 0 To 2
                    If b And bitm(col) Then
                        x0 = px + 2 + ((c - 1) * 4 + col) * 8
                        y0 = py + 122 + ((l - 1) * 6 + r) * 8
                        Line (x0, y0)-(x0 + 7, y0 + 7), _RGB32(90, 255, 130), BF
                    End If
                Next
            Next
        Next
    Next
    If wrapTotal > 5 Then Txt px, py + 390, "Too long - only the first 5 lines will show!", _RGB32(255, 120, 120)

    ' Intro message
    y = py + 430
    If introMsg < 0 Then t = "none" Else t = "#" + LTrim$(Str$(introMsg))
    introMsg = Spin(px, y, "Intro message", introMsg, -1, 31, t)
    Txt px, y + 30, "Shown once when the game starts.", _RGB32(150, 150, 165)
    Txt px, y + 60, "Letters, numbers and  . , ! ? ' - :  are available.", _RGB32(150, 150, 165)
End Sub

Sub TypeKey (k)
    Dim t As String, ch As String
    t = msgText(selMsg)
    If k = 8 Then
        If Len(t) > 0 Then t = Left$(t, Len(t) - 1)
    ElseIf k = 13 Then
        t = t + "|"
    ElseIf k = 18432 Then
        selMsg = (selMsg + 31) Mod 32: Exit Sub
    ElseIf k = 20480 Then
        selMsg = (selMsg + 1) Mod 32: Exit Sub
    ElseIf k >= 32 And k <= 126 Then
        ch = UCase$(Chr$(k))
        If InStr(charset, ch) > 0 And Len(t) < 120 Then t = t + ch
    End If
    msgText(selMsg) = t
End Sub

Sub AddWrap (s As String)
    wrapTotal = wrapTotal + 1
    If wrapN < 60 Then wrapN = wrapN + 1: wrapLine(wrapN) = s
End Sub

' Word-wrap a message into 16-character lines ('|' = new line)
Sub WrapMsg (t As String)
    Dim rest As String, para As String, wrest As String, wd As String, ln As String
    Dim p, q, i, more, wmore
    wrapN = 0: wrapTotal = 0
    rest = UCase$(t): more = -1
    Do While more
        p = InStr(rest, "|")
        If p > 0 Then
            para = Left$(rest, p - 1): rest = Mid$(rest, p + 1)
        Else
            para = rest: more = 0
        End If
        ln = ""
        wrest = para: wmore = -1
        Do While wmore
            q = InStr(wrest, " ")
            If q > 0 Then
                wd = Left$(wrest, q - 1): wrest = Mid$(wrest, q + 1)
            Else
                wd = wrest: wmore = 0
            End If
            For i = 1 To Len(wd)
                If InStr(charset, Mid$(wd, i, 1)) = 0 Then Mid$(wd, i, 1) = " "
            Next
            Do While Len(wd) > 16
                If ln <> "" Then AddWrap ln: ln = ""
                AddWrap Left$(wd, 16)
                wd = Mid$(wd, 17)
            Loop
            If ln = "" Then
                ln = wd
            ElseIf Len(ln) + 1 + Len(wd) <= 16 Then
                ln = ln + " " + wd
            Else
                AddWrap ln: ln = wd
            End If
        Loop
        AddWrap ln
    Loop
    If wrapN > 5 Then wrapN = 5
End Sub

' ============================================================
'  Compiler: project -> CHIP-8 ROM
' ============================================================
Sub PutB (v)
    If bpos >= 0 And bpos <= 4095 Then romMem(bpos) = v And 255
    bpos = bpos + 1
End Sub

Sub PutOp (op)
    PutB op \ 256
    PutB op And 255
End Sub

Sub PutPtr (table, idx, addr)
    romMem(table + idx * 2) = addr \ 256
    romMem(table + idx * 2 + 1) = addr And 255
End Sub

Function PairSprite$ (r, y, pc)
    Dim a, b, row, v, s As String, hasAny
    a = roomMap(r, pc * 2, y): b = roomMap(r, pc * 2 + 1, y)
    For row = 0 To 3
        v = (tileB(a, row) And &HF0) Or (tileB(b, row) \ 16)
        s = s + Chr$(v)
        If v Then hasAny = -1
    Next
    If hasAny Then PairSprite = s Else PairSprite = ""
End Function

Function PairAt (s As String)
    Dim i
    PairAt = 0
    For i = 1 To pairCount
        If pairSpr(i) = s Then PairAt = pairAddr(i): Exit Function
    Next
End Function

Function BuildRom
    Dim i, r, y, x, pc, n, t, half, b, lastI, addr, cnt, same, m, l, c
    Dim s As String, s0 As String, ln As String
    Dim first(15), count(15), spr(7) As String, enemies(15), pass, isE, take

    For i = 0 To 4095: romMem(i) = 0: Next
    For i = 0 To engineLen - 1: romMem(&H200 + i) = engineB(i): Next
    For t = 0 To 15
        For r = 0 To 3: romMem(L_TILES + t * 4 + r) = tileB(t, r): Next
    Next
    For r = 0 To 3: romMem(L_PLAYER + r) = playerB(r): Next
    romMem(L_START) = startRoom: romMem(L_START + 1) = startX: romMem(L_START + 2) = startY
    If introMsg < 0 Then romMem(L_START + 3) = 255 Else romMem(L_START + 3) = introMsg

    ' Objects, grouped by room (platformer: enemies first in each room)
    bpos = L_OBJ: n = 0
    For r = 0 To roomCount - 1
        first(r) = 0: count(r) = 0: enemies(r) = 0
        For pass = 0 To 1
            For i = 0 To objCount - 1
                isE = (gameMode = 1 And oAct(i) = 6)
                take = 0
                If pass = 0 And isE Then take = -1
                If pass = 1 And Not isE Then take = -1
                If oRoom(i) = r And n < 32 And take Then
                    If count(r) = 0 Then first(r) = n
                    count(r) = count(r) + 1
                    If gameMode = 1 And oAct(i) = 6 Then enemies(r) = enemies(r) + 1
                    PutB oX(i): PutB oY(i): PutB oTile(i): PutB oAct(i)
                    PutB oA(i): PutB oB(i): PutB oC(i): PutB 0
                    n = n + 1
                End If
            Next
        Next
    Next

    ' Two-tile sprites shared by all rooms
    pairCount = 0
    For r = 0 To roomCount - 1
        For y = 0 To 7
            For pc = 0 To 7
                s = PairSprite(r, y, pc)
                If s <> "" Then
                    If PairAt(s) = 0 And pairCount < 1024 Then
                        pairCount = pairCount + 1
                        pairSpr(pairCount) = s: pairAddr(pairCount) = bpos
                        For i = 1 To 4: PutB Asc(s, i): Next
                    End If
                End If
            Next
        Next
    Next

    ' Rooms: header + compiled drawing code
    For r = 0 To roomCount - 1
        PutPtr L_ROOMPTR, r, bpos
        For i = 0 To 3
            If roomExit(r, i) < 0 Then PutB 255 Else PutB roomExit(r, i)
        Next
        PutB first(r): PutB count(r)
        If gameMode = 0 Then
            ' adventure: one solid bit per square
            For y = 0 To 7
                For half = 0 To 1
                    b = 0
                    For x = 0 To 7
                        If IsSolid(roomMap(r, half * 8 + x, y)) Then b = b Or _ShR(128, x)
                    Next
                    PutB b
                Next
            Next
            PutB 0: PutB 0
        Else
            ' platformer: enemy count, then one nibble of tile type per square
            PutB enemies(r): PutB 0
            For y = 0 To 7
                For x = 0 To 15 Step 2
                    PutB tileKind(roomMap(r, x, y)) * 16 + tileKind(roomMap(r, x + 1, y))
                Next
            Next
        End If
        lastI = -1
        For y = 0 To 7
            cnt = 0: same = -1
            For pc = 0 To 7
                spr(pc) = PairSprite(r, y, pc)
                If spr(pc) <> "" Then cnt = cnt + 1
                If spr(pc) <> spr(0) Then same = 0
            Next
            If cnt = 8 And same Then
                addr = PairAt(spr(0))
                If addr <> lastI Then PutOp &HA000& Or addr: lastI = addr
                PutOp &H6100& Or (y * 4)
                PutOp &H2000& Or L_FILLROW
            ElseIf cnt > 0 Then
                PutOp &H6100& Or (y * 4)
                For pc = 0 To 7
                    If spr(pc) <> "" Then
                        addr = PairAt(spr(pc))
                        If addr <> lastI Then PutOp &HA000& Or addr: lastI = addr
                        PutOp &H6000& Or (pc * 8)
                        PutOp &HD014&
                    End If
                Next
            End If
        Next
        PutOp &HEE
    Next

    ' Messages
    For m = 0 To 31
        PutPtr L_MSGPTR, m, bpos
        WrapMsg msgText(m)
        For l = 1 To wrapN
            If l > 1 Then PutB 254
            ln = RTrim$(wrapLine(l))
            For c = 1 To Len(ln)
                PutB InStr(charset, Mid$(ln, c, 1)) - 1
            Next
        Next
        PutB 255
    Next

    romSize = bpos - &H200
    If bpos > 4096 Then
        buildOK = 0
        buildErr = "Too big by" + Str$(bpos - 4096) + " bytes"
        BuildRom = 0
    Else
        buildOK = -1: buildErr = ""
        BuildRom = -1
    End If
End Function

Sub ExportRom
    Dim f As String, fh, i, s As String
    If BuildRom = 0 Then Say buildErr: Exit Sub
    f = _SaveFileDialog$("Export CHIP-8 ROM", "mygame.ch8", "*.ch8", "CHIP-8 ROMs")
    _KeyClear
    If f = "" Then Exit Sub
    If LCase$(Right$(f, 4)) <> ".ch8" Then f = f + ".ch8"
    s = Space$(romSize)
    For i = 1 To romSize: Mid$(s, i, 1) = Chr$(romMem(&H1FF + i)): Next
    If _FileExists(f) Then Kill f
    fh = FreeFile
    Open f For Binary As #fh
    Put #fh, 1, s
    Close #fh
    Say "Exported" + Str$(romSize) + " bytes - play at 1200+ ips (F7 in Chip8Craft)"
End Sub

' ============================================================
'  Projects: new, sample, open, save (.c8s text files)
' ============================================================
Sub NewProject
    Dim t, r, x, y
    For t = 0 To 15
        For r = 0 To 3: tileB(t, r) = 0: Next
        tileKind(t) = 0
    Next
    For r = 0 To 3: tileB(1, r) = &HF0: Next
    tileKind(1) = 1
    playerB(0) = &H60: playerB(1) = &HF0: playerB(2) = &H60: playerB(3) = &H90
    roomCount = 0
    AddRoom
    objCount = 0
    For t = 0 To 31: msgText(t) = "": Next
    startRoom = 0: startX = 2: startY = 2: introMsg = -1
    selRoom = 0: selObj = -1: selMsg = 0: projPath = ""
    _Title "Chip8Studio - untitled"
End Sub

Function NextLine$
    projAt = projAt + 1
    If projAt <= projCount Then NextLine = projLine(projAt) Else NextLine = ""
End Function

' Split a line into numbers (space separated)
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
    Dim s As String, t, r, x, y, n, i
    ParseProject = 0
    projAt = 0
    If Left$(NextLine, 8) <> "C8STUDIO" Then Exit Function
    For t = 0 To 15
        s = NextLine
        If Fld(s, 1) <> "TILE" Then Exit Function
        For r = 0 To 3: tileB(t, r) = Val("&H" + Mid$(Fld(s, 3), r * 2 + 1, 2)): Next
        tileKind(t) = Val(Fld(s, 4))
        If tileKind(t) < 0 Or tileKind(t) > 3 Then tileKind(t) = 0
    Next
    s = NextLine
    For r = 0 To 3: playerB(r) = Val("&H" + Mid$(Fld(s, 2), r * 2 + 1, 2)): Next
    s = NextLine
    startRoom = Val(Fld(s, 2)): startX = Val(Fld(s, 3)): startY = Val(Fld(s, 4)): introMsg = Val(Fld(s, 5))
    s = NextLine
    If Fld(s, 1) = "MODE" Then
        SetMode Val(Fld(s, 2))
        s = NextLine
    Else
        SetMode 0
    End If
    roomCount = Val(Fld(s, 2))
    If roomCount < 1 Or roomCount > 16 Then Exit Function
    For r = 0 To roomCount - 1
        s = NextLine
        For i = 0 To 3: roomExit(r, i) = Val(Fld(s, i + 2)): Next
        For y = 0 To 7
            s = NextLine
            For x = 0 To 15: roomMap(r, x, y) = Val("&H" + Mid$(s, x + 1, 1)): Next
        Next
    Next
    s = NextLine
    n = Val(Fld(s, 2))
    If n > 32 Then n = 32
    objCount = n
    For i = 0 To n - 1
        s = NextLine
        oRoom(i) = Val(Fld(s, 1)): oX(i) = Val(Fld(s, 2)): oY(i) = Val(Fld(s, 3))
        oTile(i) = Val(Fld(s, 4)): oAct(i) = Val(Fld(s, 5))
        oA(i) = Val(Fld(s, 6)): oB(i) = Val(Fld(s, 7)): oC(i) = Val(Fld(s, 8))
    Next
    s = NextLine ' MESSAGES
    For i = 0 To 31: msgText(i) = NextLine: Next
    selRoom = 0: selObj = -1: selMsg = 0
    ParseProject = -1
End Function

Sub LoadSample
    Dim i, sn
    sn = gameMode + 1
    projCount = sampleCount(sn)
    For i = 1 To projCount: projLine(i) = sampleLine(sn, i): Next
    i = ParseProject
    projPath = ""
    _Title "Chip8Studio - sample game"
End Sub

Sub OpenProject
    Dim f As String, fh, s As String
    f = _OpenFileDialog$("Open Chip8Studio project", "", "*.c8s", "Chip8Studio projects", 0)
    _KeyClear
    If f = "" Then Exit Sub
    projCount = 0
    fh = FreeFile
    Open f For Input As #fh
    Do Until EOF(fh) Or projCount >= 300
        Line Input #fh, s
        projCount = projCount + 1: projLine(projCount) = s
    Loop
    Close #fh
    If ParseProject Then
        projPath = f
        _Title "Chip8Studio - " + f
        Say "Opened project"
    Else
        Say "That doesn't look like a Chip8Studio project"
        LoadSample
    End If
End Sub

Function Num$ (v)
    Num = " " + LTrim$(Str$(v))
End Function

Function H2$ (v)
    H2 = Right$("0" + Hex$(v), 2)
End Function

Sub SaveProject
    Dim f As String, fh, t, r, x, y, s As String, i
    f = _SaveFileDialog$("Save Chip8Studio project", "mygame.c8s", "*.c8s", "Chip8Studio projects")
    _KeyClear
    If f = "" Then Exit Sub
    If LCase$(Right$(f, 4)) <> ".c8s" Then f = f + ".c8s"
    fh = FreeFile
    Open f For Output As #fh
    Print #fh, "C8STUDIO 1"
    For t = 0 To 15
        s = "TILE" + Num(t) + " "
        For r = 0 To 3: s = s + H2(tileB(t, r)): Next
        Print #fh, s + Num(tileKind(t))
    Next
    s = "PLAYER "
    For r = 0 To 3: s = s + H2(playerB(r)): Next
    Print #fh, s
    Print #fh, "START" + Num(startRoom) + Num(startX) + Num(startY) + Num(introMsg)
    Print #fh, "MODE" + Num(gameMode)
    Print #fh, "ROOMS" + Num(roomCount)
    For r = 0 To roomCount - 1
        Print #fh, "EXITS" + Num(roomExit(r, 0)) + Num(roomExit(r, 1)) + Num(roomExit(r, 2)) + Num(roomExit(r, 3))
        For y = 0 To 7
            s = ""
            For x = 0 To 15: s = s + Hex$(roomMap(r, x, y)): Next
            Print #fh, s
        Next
    Next
    Print #fh, "OBJECTS" + Num(objCount)
    For i = 0 To objCount - 1
        Print #fh, LTrim$(Num(oRoom(i)) + Num(oX(i)) + Num(oY(i)) + Num(oTile(i)) + Num(oAct(i)) + Num(oA(i)) + Num(oB(i)) + Num(oC(i)))
    Next
    Print #fh, "MESSAGES"
    For i = 0 To 31: Print #fh, msgText(i): Next
    Print #fh, "END"
    Close #fh
    projPath = f
    _Title "Chip8Studio - " + f
    Say "Saved"
End Sub

' ============================================================
'  Play tab: the built-in CHIP-8 emulator
' ============================================================
Sub StartPlay
    Dim i
    If BuildRom = 0 Then Say buildErr: Exit Sub
    For i = 0 To 4095: em(i) = romMem(i): Next
    ' the hex font isn't used by the engine, so no need to load it
    For i = 0 To 15: eV(i) = 0: eStack(i) = 0: eKeys(i) = 0: ePrev(i) = 0: Next
    epc = &H200: eI = 0: esp = 0: eDT = 0: eST = 0: eWait = 0
    EmClear
    curTab = TAB_PLAY: eRunning = -1
End Sub

Sub EmClear
    Dim x, y
    For y = 0 To 31
        For x = 0 To 63: eDisp(x, y) = 0: Next
    Next
End Sub

Sub PlayTab
    Dim c, x, y, s As Single, n, rate
    ' keypad: same layout as Chip8Craft, plus arrow keys for moving
    For c = 0 To 15
        ePrev(c) = eKeys(c)
        eKeys(c) = _KeyDown(Asc(keyChar(c))) Or _KeyDown(Asc(UCase$(keyChar(c))))
    Next
    If _KeyDown(18432) Then eKeys(5) = -1
    If _KeyDown(20480) Then eKeys(8) = -1
    If _KeyDown(19200) Then eKeys(7) = -1
    If _KeyDown(19712) Then eKeys(9) = -1
    If _KeyDown(13) Or _KeyDown(32) Then eKeys(6) = -1

    If eRunning Then
        If eWait Then
            For c = 0 To 15
                If ePrev(c) And Not eKeys(c) Then eV(eWaitX) = c: eWait = 0: Exit For
            Next
        End If
        For c = 1 To 30
            If eWait Or Not eRunning Then Exit For
            EmCycle
        Next
        If eDT > 0 Then eDT = eDT - 1
        If eST > 0 Then
            eST = eST - 1
            rate = _SndRate
            Do While _SndRawLen < .05
                For n = 1 To 128
                    phase = phase + 440 / rate
                    If phase >= 1 Then phase = phase - 1
                    If phase < .5 Then s = .12 Else s = -.12
                    _SndRaw s
                Next
            Loop
        End If
    End If

    _Dest emImg
    For y = 0 To 31
        For x = 0 To 63
            If eDisp(x, y) Then PSet (x, y), _RGB32(90, 255, 130) Else PSet (x, y), _RGB32(8, 18, 10)
        Next
    Next
    _Dest 0
    x = (SW - 64 * 15) \ 2
    Line (x - 3, 57)-(x + 64 * 15 + 2, 60 + 32 * 15 + 2), _RGB32(240, 170, 60), B
    _PutImage (x, 60)-(x + 64 * 15 - 1, 60 + 32 * 15 - 1), emImg
    If gameMode = 0 Then
        Txt x, 560, "Move: WASD or arrow keys    Dismiss text: any key    Esc: back to editing", _RGB32(180, 180, 195)
    Else
        Txt x, 560, "A/D or arrows: move   W: jump / climb   S: climb down   Esc: back to editing", _RGB32(180, 180, 195)
    End If
    If Btn(x, 590, 120, 28, "Restart", 0) Then StartPlay
    If Btn(x + 130, 590, 120, 28, "Stop", 0) Then curTab = TAB_ROOMS
End Sub

Sub EmCycle
    Dim op, x, y, n, kk, nnn, s, f, row, col, b, px, py, xs, ys
    op = em(epc) * 256 + em((epc + 1) And &HFFF)
    epc = (epc + 2) And &HFFF
    x = (op \ 256) And 15: y = (op \ 16) And 15
    n = op And 15: kk = op And 255: nnn = op And &HFFF
    Select Case op \ 4096
        Case 0
            If op = &HE0 Then EmClear
            If op = &HEE Then esp = (esp - 1) And 15: epc = eStack(esp)
        Case 1: epc = nnn
        Case 2: eStack(esp) = epc: esp = (esp + 1) And 15: epc = nnn
        Case 3: If eV(x) = kk Then epc = (epc + 2) And &HFFF
        Case 4: If eV(x) <> kk Then epc = (epc + 2) And &HFFF
        Case 5: If eV(x) = eV(y) Then epc = (epc + 2) And &HFFF
        Case 6: eV(x) = kk
        Case 7: eV(x) = (eV(x) + kk) And 255
        Case 8
            Select Case n
                Case 0: eV(x) = eV(y)
                Case 1: eV(x) = eV(x) Or eV(y)
                Case 2: eV(x) = eV(x) And eV(y)
                Case 3: eV(x) = eV(x) Xor eV(y)
                Case 4: s = eV(x) + eV(y): eV(x) = s And 255: eV(15) = s \ 256
                Case 5
                    f = 0: If eV(x) >= eV(y) Then f = 1
                    eV(x) = (eV(x) - eV(y)) And 255: eV(15) = f
                Case 6: f = eV(x) And 1: eV(x) = eV(x) \ 2: eV(15) = f
                Case 7
                    f = 0: If eV(y) >= eV(x) Then f = 1
                    eV(x) = (eV(y) - eV(x)) And 255: eV(15) = f
                Case 14: f = (eV(x) \ 128) And 1: eV(x) = (eV(x) * 2) And 255: eV(15) = f
            End Select
        Case 9: If eV(x) <> eV(y) Then epc = (epc + 2) And &HFFF
        Case 10: eI = nnn
        Case 11: epc = (nnn + eV(x)) And &HFFF
        Case 12: eV(x) = Int(Rnd * 256) And kk
        Case 13
            xs = eV(x) And 63: ys = eV(y) And 31: eV(15) = 0
            For row = 0 To n - 1
                py = ys + row
                If py > 31 Then Exit For
                b = em((eI + row) And &HFFF)
                For col = 0 To 7
                    If b And _ShR(128, col) Then
                        px = xs + col
                        If px > 63 Then Exit For
                        If eDisp(px, py) Then
                            eDisp(px, py) = 0: eV(15) = 1
                        Else
                            eDisp(px, py) = 1
                        End If
                    End If
                Next
            Next
        Case 14
            If kk = &H9E Then
                If eKeys(eV(x) And 15) Then epc = (epc + 2) And &HFFF
            ElseIf kk = &HA1 Then
                If Not eKeys(eV(x) And 15) Then epc = (epc + 2) And &HFFF
            End If
        Case 15
            Select Case kk
                Case &H07: eV(x) = eDT
                Case &H0A: eWait = -1: eWaitX = x
                Case &H15: eDT = eV(x)
                Case &H18: eST = eV(x)
                Case &H1E: eI = (eI + eV(x)) And &HFFF
                Case &H33
                    em(eI And &HFFF) = eV(x) \ 100
                    em((eI + 1) And &HFFF) = (eV(x) \ 10) Mod 10
                    em((eI + 2) And &HFFF) = eV(x) Mod 10
                Case &H55
                    For s = 0 To x: em((eI + s) And &HFFF) = eV(s): Next
                Case &H65
                    For s = 0 To x: eV(s) = em((eI + s) And &HFFF): Next
            End Select
    End Select
End Sub

