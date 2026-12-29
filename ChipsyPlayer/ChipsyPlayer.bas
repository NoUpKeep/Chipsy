' ============================================================
'  ChipsyPlayer - plays a CHIPSY console game
' ------------------------------------------------------------
'  Arrows or WASD : move           Z, Space, Enter : A button
'  X or Shift     : B button       F11 or Alt+Enter: full screen
'  F2             : start again    Esc             : quit
'
'  If ChipsyStudio exported this file, the game is built in
'  (see the DATA lines under "The game"). Otherwise drop a .csy
'  ROM onto the program, or pick one when it starts.
' ============================================================
$EXEICON:'./chipsystudio.ico'
$Resize:Off
DefLng A-Z
Const BUDGET = 10000
Const WW = 640, WH = 640

Dim Shared nOps, opCode(1 To 64), opMn(1 To 64) As String, opPat(1 To 64) As String
Dim Shared opIdx(255), opLen(1 To 64)
Dim Shared em(65535) As _Unsigned _Byte, romB(65535) As _Unsigned _Byte, romLen
Dim Shared eV(15), eStack(63), esp, epc, eI, eDT, eST, eTone
Dim Shared musOn, musPtr, musLeft ' the music chip (TUNE)
Dim Shared fb(16383) As _Unsigned _Byte, palR(2), palG(2), palB(2)
Dim Shared pad, latch, prevPad, eWait, eWaitX, randSeed As _Integer64
Dim Shared eState, emImg, phase As Single
Dim Shared fontBits(32 To 126, 7) As _Unsigned _Byte
Dim Shared sayActive, sayLine(1 To 200) As String, sayLines, sayPage, sayShown
Dim Shared toast As String, toastUntil As Double, fullOn

' ---- Instruction table ----
Dim tk, tm As String, tp As String, sl As String, gameName As String, j, f As String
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
For tk = 1 To nOps: opLen(tk) = PatBytes(opPat(tk)) + 1: Next

' ---- The game ----
Read gameName
Read romLen
j = 0
Do
    Read sl
    If sl = "~END~" Then Exit Do
    For tk = 1 To Len(sl) Step 2
        If j <= 65535 Then romB(j) = Val("&H" + Mid$(sl, tk, 2)): j = j + 1
    Next
Loop
Data ""
Data 0
Data "~END~"

Screen _NewImage(WW, WH, 32)
_ScreenMove _Middle
emImg = _NewImage(128, 128, 32)
BuildFont

' No game built in: take a .csy from the command line (drag and drop) or ask
If romLen = 0 Then
    f = Command$(1)
    If f = "" Then f = _OpenFileDialog$("Choose a Chipsy game", "", "*.csy", "Chipsy ROMs")
    If f = "" Then System
    If Not LoadRom(f) Then
        _Title "ChipsyPlayer"
        Cls
        Color _RGB32(255, 140, 120)
        _PrintString (20, 20), "Couldn't open " + f
        _PrintString (20, 40), "Press a key to quit."
        _Display
        Sleep
        System
    End If
    gameName = FileTitle(f)
End If
If gameName = "" Then gameName = "ChipsyPlayer"
_Title gameName

StartGame
Toastit "Arrows move   Z: next   F11: full screen   Esc: quit"

Dim k, w, m As _MEM, o As _Offset, cl(2) As _Unsigned Long, i
Do
    Do
        k = _KeyHit
        If k = 0 Then Exit Do
        If k = 27 Then System
        If k = 15360 Then StartGame
        If k = 34048 Then ToggleFull
        If k = 13 And (_KeyDown(100308) Or _KeyDown(100307)) Then ToggleFull
    Loop

    PlayFrame

    ' the console screen, scaled up to the window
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
    _PutImage (0, 0)-(WW - 1, WH - 1), emImg

    If eState = 2 Then
        Line (0, WH - 30)-(WW - 1, WH - 1), _RGBA32(0, 0, 0, 220), BF
        Color _RGB32(255, 160, 120)
        _PrintMode _KeepBackground
        _PrintString (10, WH - 23), "The game stopped. F2 starts it again."
    ElseIf Timer < toastUntil Then
        _PrintMode _KeepBackground
        w = _PrintWidth(toast) + 24
        Line ((WW - w) \ 2, WH - 40)-((WW + w) \ 2, WH - 12), _RGBA32(0, 0, 0, 200), BF
        Color _RGB32(255, 255, 255)
        _PrintString ((WW - _PrintWidth(toast)) \ 2, WH - 34), toast
    End If
    _Display
    _Limit 60
Loop

' ============================================================
'  Player
' ============================================================
Sub StartGame
    Dim i
    For i = 0 To 65535: em(i) = romB(i): Next
    For i = 0 To 15: eV(i) = 0: Next
    epc = 0: eI = 0: esp = 0: eDT = 0: eST = 0: eTone = 36: musOn = 0
    pad = 0: latch = 0: prevPad = 0: eWait = 0: sayActive = 0
    randSeed = 12345
    palR(0) = 0: palG(0) = 0: palB(0) = 0
    palR(1) = 255: palG(1) = 255: palB(1) = 255
    palR(2) = 255: palG(2) = 80: palB(2) = 80
    EmClear 0
    eState = 1
End Sub

Sub PlayFrame
    Dim c, r, s As Single, n, rate, freq As Single
    If eState <> 1 Then Exit Sub
    pad = 0
    If _KeyDown(18432) Or _KeyDown(119) Or _KeyDown(87) Then pad = pad Or 1
    If _KeyDown(20480) Or _KeyDown(115) Or _KeyDown(83) Then pad = pad Or 2
    If _KeyDown(19200) Or _KeyDown(97) Or _KeyDown(65) Then pad = pad Or 4
    If _KeyDown(19712) Or _KeyDown(100) Or _KeyDown(68) Then pad = pad Or 8
    If _KeyDown(122) Or _KeyDown(90) Or _KeyDown(32) Or _KeyDown(13) Then pad = pad Or 16
    If _KeyDown(120) Or _KeyDown(88) Or _KeyDown(100304) Or _KeyDown(100303) Then pad = pad Or 32
    ' Alt+Enter is for full screen, not the A button
    If _KeyDown(100308) Or _KeyDown(100307) Then pad = pad And Not 16
    latch = latch Or (pad And Not prevPad)
    prevPad = pad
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

Sub ToggleFull
    fullOn = Not fullOn
    If fullOn Then _FullScreen _SquarePixels Else _FullScreen _Off
End Sub

Function LoadRom (f As String)
    Dim fh, s As String, i
    LoadRom = 0
    If Not _FileExists(f) Then Exit Function
    fh = FreeFile
    Open f For Binary As #fh
    romLen = LOF(fh)
    If romLen < 1 Or romLen > 65536 Then Close #fh: romLen = 0: Exit Function
    s = Space$(romLen)
    Get #fh, 1, s
    Close #fh
    For i = 0 To 65535: romB(i) = 0: Next
    For i = 1 To romLen: romB(i - 1) = Asc(s, i): Next
    LoadRom = -1
End Function

' "D:\Games\My Game.csy" -> "My Game"
Function FileTitle$ (f As String)
    Dim i, s As String
    s = f
    For i = Len(s) To 1 Step -1
        If Mid$(s, i, 1) = "\" Or Mid$(s, i, 1) = "/" Then s = Mid$(s, i + 1): Exit For
    Next
    i = _InStrRev(s, ".")
    If i > 1 Then s = Left$(s, i - 1)
    FileTitle = s
End Function

Sub Toastit (t As String)
    toast = t: toastUntil = Timer + 4
End Sub

' ============================================================
'  The CHIPSY console (from ChipsyForge)
' ============================================================
Function H2$ (v)
    H2 = Right$("0" + Hex$(v And 255), 2)
End Function

Function H4$ (v)
    H4 = Right$("000" + Hex$(v And 65535), 4)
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

