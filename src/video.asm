; =============================================================================
;  video.asm  -  the game console: class Video, class Pad, Number.random()
;
;  The console's picture chip (VDP) and controller port are I/O devices:
;     40H OUT  VRAM address, low byte      44H OUT  scroll X
;     41H OUT  VRAM address, high byte     45H OUT  scroll Y
;     42H I/O  VRAM data (address auto-increments)
;     43H IN   status: bit 7 = a frame was shown since the last read
;     43H OUT  control: bit 0 = display on (off shows the text terminal)
;     50H IN   controller: 0 A  1 B  2 SELECT  3 START  4 UP  5 DOWN  6 LEFT  7 RIGHT
;     51H IN   hardware random byte
;
;  VRAM (8K):  0000H patterns  256 tiles x 16 bytes (2 bit planes of 8 rows)
;              1000H tile map  32 x 30 tile numbers   (rows 30-31 unused)
;              1400H colors    32 x 30 palette numbers (0-3)
;              1800H sprites   64 x (Y, X, tile, attributes)
;              1900H palettes  8 x 4 colors, each 0-63 = red*16 + green*4 + blue
;
;  Video and Pad are global objects published at power-on, so scripts write
;  Video.tile(3, 4, 65) and Pad.left().  Methods with no useful result
;  return the receiver, so calls can be chained.
; =============================================================================
        MODULE video

VADLO   EQU 40H
VADHI   EQU 41H
VDATA   EQU 42H
VSTAT   EQU 43H
VSCRX   EQU 44H
VSCRY   EQU 45H
PADPORT EQU 50H
RNGPORT EQU 51H
SNDSEL  EQU 60H                 ; sound chip: channel select
SNDFLO  EQU 61H                 ;   frequency in Hz, low byte
SNDFHI  EQU 62H                 ;   frequency, high byte
SNDVOL  EQU 63H                 ;   volume 0-15
SNDLEN  EQU 64H                 ;   length in frames (0 = until stopped); starts the note
SNDSTAT EQU 65H                 ;   IN: channels playing (bits)  OUT: stop channels (bits)

VR_MAP  EQU 1000H
VR_ATTR EQU 1400H
VR_OAM  EQU 1800H
VR_PAL  EQU 1900H

VIDEO_CLASS:
        DW N_VIDEO, OBJECT_CLASS, 2
        DW DEF_TOSTR, DEF_OPER, DEF_OPER, DEF_CMP, DEF_TRUTHY, VID_METHODS
VID_METHODS:
        DW S_TILE, M_TILE
        DW S_TEXT, M_TEXT
        DW S_SPRITE, M_SPRITE
        DW S_HIDE, M_HIDE
        DW S_FRAME, M_FRAME
        DW S_CLS, M_CLS
        DW S_GET, M_VGET
        DW S_PALETTE, M_PALETTE
        DW S_PATTERN, M_PATTERN
        DW S_SCROLL, M_SCROLL
        DW S_ON, M_VON
        DW S_OFF, M_VOFF
        DW 0

PAD_CLASS:
        DW N_PAD, OBJECT_CLASS, 2
        DW DEF_TOSTR, DEF_OPER, DEF_OPER, DEF_CMP, DEF_TRUTHY, PAD_METHODS
PAD_METHODS:
        DW S_UP, M_PUP
        DW S_DOWN, M_PDOWN
        DW S_LEFT, M_PLEFT
        DW S_RIGHT, M_PRIGHT
        DW S_A, M_PA
        DW S_B, M_PB
        DW S_START, M_PSTART
        DW S_SELECT, M_PSELECT
        DW S_STATE, M_PSTATE
        DW 0

SOUND_CLASS:
        DW N_SOUND, OBJECT_CLASS, 2
        DW DEF_TOSTR, DEF_OPER, DEF_OPER, DEF_CMP, DEF_TRUTHY, SND_METHODS
SND_METHODS:
        DW S_TONE, M_TONE
        DW S_NOISE, M_NOISE
        DW S_OFF, M_SOFF
        DW S_PLAYING, M_SPLAY
        DW 0
CHMASK: DB 1, 2, 4

; ------------------------------------------------------------- helpers --
; VSEEK: HL = VRAM address.  Keeps every register except A.
VSEEK:  MOV A,L
        OUT VADLO
        MOV A,H
        OUT VADHI
        RET

; CELLADR: VA = x, VA+1 = y -> HL = tile map address of that cell
CELLADR:
        LDA VA+1
        ANI 31
        MOV L,A
        MVI H,0
        DAD H
        DAD H
        DAD H
        DAD H
        DAD H                   ; y * 32
        LDA VA
        ANI 31
        ORA L
        MOV L,A
        MOV A,H
        ADI HIGH(VR_MAP)
        MOV H,A
        RET

; NUMARGS: B = fewest, C = most arguments allowed.  Every argument must be
; a Number; the low byte of each is stored in VA[0..].  -> A = ARGC
NUMARGS:
        LDA ARGC
        CMP B
        JC ARGC_ERR
        MOV B,A
        MOV A,C
        CMP B
        JC ARGC_ERR
        LXI H,ARGV
        LXI D,VA
.next:  MOV A,B
        ORA A
        JZ .done
        PUSH D
        MOV E,M
        INX H
        MOV D,M
        INX H
        PUSH H
        XCHG
        CALL NUM_VAL            ; DE = value (B, C kept)
        MOV A,E
        POP H
        POP D
        STAX D
        INX D
        DCR B
        JMP .next
.done:  LDA ARGC
        RET

ARGC_ERR:
        LXI H,E_ARGC
        JMP ERROR

; ARGNUM: A = argument index -> DE = its Number value
ARGNUM: LXI H,ARGV
        ADD A
        MOV C,A
        MVI B,0
        DAD B
        MOV A,M
        INX H
        MOV H,M
        MOV L,A
        JMP NUM_VAL

; VFILL: E = byte, BC = count.  Writes at the current VRAM address.
VFILL:  MOV A,E
        OUT VDATA
        DCX B
        MOV A,B
        ORA C
        JNZ VFILL
        RET

; HEXNIB: A = hex digit character -> A = 0..15
HEXNIB: ORI 20H                 ; letters to lower case (digits keep bit 5)
        SUI '0'
        JC .bad
        CPI 10
        RC
        SUI 'a'-'0'
        JC .bad
        CPI 6
        JNC .bad
        ADI 10
        RET
.bad:   LXI H,E_HEX
        JMP ERROR

; ------------------------------------------------------- Video methods --
; Video.tile(x, y, tile [, palette])
M_TILE: PUSH H
        LXI B,0304H
        CALL NUMARGS
        PUSH PSW
        CALL CELLADR
        CALL VSEEK
        LDA VA+2
        OUT VDATA
        POP PSW
        CPI 4
        JC .done
        LXI D,VR_ATTR-VR_MAP
        DAD D
        CALL VSEEK
        LDA VA+3
        OUT VDATA
.done:  POP H
        RET

; Video.text(x, y, value [, palette]) - writes value.toString() as tiles
M_TEXT: PUSH H
        LDA ARGC
        CPI 3
        JC ARGC_ERR
        CPI 5
        JNC ARGC_ERR
        XRA A
        STA VA+3                ; palette 0 unless given
        LDA ARGC
        CPI 4
        JC .nopal
        MVI A,3
        CALL ARGNUM
        MOV A,E
        STA VA+3
.nopal: XRA A
        CALL ARGNUM
        MOV A,E
        STA VA
        MVI A,1
        CALL ARGNUM
        MOV A,E
        STA VA+1
        LHLD ARGV+4
        MVI C,CL_TOSTR
        CALL VCALL              ; HL = String
        PUSH H
        CALL CELLADR
        CALL VSEEK
        XTHL                    ; HL = String, [SP] = cell address
        INX H
        INX H
        MOV B,M                 ; length
        MOV C,B
        INX H
.ch:    MOV A,B
        ORA A
        JZ .attr
        MOV A,M
        OUT VDATA
        INX H
        DCR B
        JMP .ch
.attr:  POP H
        LXI D,VR_ATTR-VR_MAP
        DAD D
        CALL VSEEK
.pal:   MOV A,C
        ORA A
        JZ .done
        LDA VA+3
        OUT VDATA
        DCR C
        JMP .pal
.done:  POP H
        RET

; OAMADR: A = sprite number -> HL = its sprite table entry, address set
OAMADR: ANI 63
        MOV L,A
        MVI H,0
        DAD H
        DAD H
        LXI D,VR_OAM
        DAD D
        JMP VSEEK

; Video.sprite(n, x, y, tile [, attributes])
;   attributes: bits 0-1 palette (sprite palettes 4-7), bit 5 behind the
;   background, bit 6 flip horizontally, bit 7 flip vertically
M_SPRITE:
        PUSH H
        XRA A
        STA VA+4
        LXI B,0405H
        CALL NUMARGS
        LDA VA
        CALL OAMADR
        LDA VA+2
        OUT VDATA               ; Y
        LDA VA+1
        OUT VDATA               ; X
        LDA VA+3
        OUT VDATA               ; tile
        LDA VA+4
        OUT VDATA               ; attributes
        POP H
        RET

; Video.hide(n) - moves sprite n off the screen
M_HIDE: PUSH H
        LXI B,0101H
        CALL NUMARGS
        LDA VA
        CALL OAMADR
        MVI A,0FFH
        OUT VDATA
        POP H
        RET

; Video.frame() - turns the display on and waits for the next frame
M_FRAME:
        XRA A
        CALL NEED_ARGS
        MVI A,1
        OUT VSTAT
.wait:  IN VSTAT
        ORA A
        JP .wait
        RET

; Video.on() / Video.off() - off shows the text terminal instead
M_VON:  MVI A,1
        JMP VCTRL
M_VOFF: XRA A
VCTRL:  PUSH PSW
        XRA A
        CALL NEED_ARGS
        POP PSW
        OUT VSTAT
        RET

; Video.cls() - blank tile map (spaces, palette 0) and hide all sprites
M_CLS:  PUSH H
        XRA A
        CALL NEED_ARGS
        LXI H,VR_MAP
        CALL VSEEK
        LXI B,VR_ATTR-VR_MAP
        MVI E,' '
        CALL VFILL
        LXI B,VR_OAM-VR_ATTR    ; the address runs on into the colors
        MVI E,0
        CALL VFILL
        LXI B,256               ; ... and into the sprite table
        MVI E,0FFH
        CALL VFILL
        POP H
        RET

; Video.get(x, y) -> Number: the tile at that cell
M_VGET: LXI B,0202H
        CALL NUMARGS
        CALL CELLADR
        CALL VSEEK
        IN VDATA
        MOV E,A
        MVI D,0
        JMP NUM_NEW

; Video.palette(p, c0, c1, c2, c3) - colors are 0-63 = red*16 + green*4 + blue
M_PALETTE:
        PUSH H
        LXI B,0505H
        CALL NUMARGS
        LDA VA
        ANI 7
        ADD A
        ADD A
        MOV L,A
        MVI H,HIGH(VR_PAL)
        CALL VSEEK
        LXI H,VA+1
        MVI B,4
.c:     MOV A,M
        ANI 63
        OUT VDATA
        INX H
        DCR B
        JNZ .c
        POP H
        RET

; Video.pattern(tile, "hex") - 16 hex digits: one plane (color 1);
;                              32 hex digits: plane 0 then plane 1
M_PATTERN:
        PUSH H
        MVI A,2
        CALL NEED_ARGS
        XRA A
        CALL ARGNUM
        MOV L,E
        MVI H,0
        DAD H
        DAD H
        DAD H
        DAD H                   ; tile * 16
        CALL VSEEK
        LHLD ARGV+2
        CALL STR_DATA           ; HL -> characters
        DCX H
        MOV A,M                 ; length
        INX H
        CPI 16
        JZ .ok
        CPI 32
        JNZ .badlen
.ok:    RRC                     ; bytes = digits / 2
        MOV C,A
        MOV B,A
.byte:  MOV A,M
        CALL HEXNIB
        RLC
        RLC
        RLC
        RLC
        MOV D,A
        INX H
        MOV A,M
        CALL HEXNIB
        ORA D
        OUT VDATA
        INX H
        DCR B
        JNZ .byte
        MOV A,C
        CPI 8
        JNZ .done
        LXI B,8                 ; one plane given: plane 1 is empty
        MVI E,0
        CALL VFILL
.done:  POP H
        RET
.badlen:
        LXI H,E_PATTERN
        JMP ERROR

; Video.scroll(x, y)
M_SCROLL:
        PUSH H
        LXI B,0202H
        CALL NUMARGS
        LDA VA
        OUT VSCRX
        LDA VA+1
        OUT VSCRY
        POP H
        RET

; --------------------------------------------------------- Pad methods --
M_PA:      MVI C,01H
           JMP PADBIT
M_PB:      MVI C,02H
           JMP PADBIT
M_PSELECT: MVI C,04H
           JMP PADBIT
M_PSTART:  MVI C,08H
           JMP PADBIT
M_PUP:     MVI C,10H
           JMP PADBIT
M_PDOWN:   MVI C,20H
           JMP PADBIT
M_PLEFT:   MVI C,40H
           JMP PADBIT
M_PRIGHT:  MVI C,80H
; PADBIT: C = button mask -> Number 1 if that button is held, else 0
PADBIT: XRA A
        CALL NEED_ARGS
        IN PADPORT
        ANA C
        LXI D,0
        JZ NUM_NEW
        INX D
        JMP NUM_NEW

; Pad.state() -> Number: all eight buttons as bits
M_PSTATE:
        XRA A
        CALL NEED_ARGS
        IN PADPORT
        MOV E,A
        MVI D,0
        JMP NUM_NEW

; -------------------------------------------------------- Sound methods --
; The sound chip has two square-wave channels (0, 1) and a noise channel (2).

; SNDCH: A = argument number -> A = a checked channel number (0-2)
SNDCH:  CALL ARGNUM
        MOV A,D
        ORA A
        JNZ .bad
        MOV A,E
        CPI 3
        RC
.bad:   LXI H,E_CHANNEL
        JMP ERROR

; SNDPLAY: VA+3 = volume, A = length argument number -> sets volume, starts
SNDPLAY:
        PUSH PSW
        LDA VA+3
        OUT SNDVOL
        POP PSW
        CALL ARGNUM
        MOV A,E
        OUT SNDLEN
        RET

; Sound.tone(channel, frequency, frames [, volume])  frames 0 = until off
M_TONE: PUSH H
        LDA ARGC
        CPI 3
        JC ARGC_ERR
        CPI 5
        JNC ARGC_ERR
        MVI A,10
        STA VA+3
        LDA ARGC
        CPI 4
        JC .vol
        MVI A,3
        CALL ARGNUM
        MOV A,E
        STA VA+3
.vol:   XRA A
        CALL SNDCH
        OUT SNDSEL
        MVI A,1
        CALL ARGNUM
        MOV A,E
        OUT SNDFLO
        MOV A,D
        OUT SNDFHI
        MVI A,2
        CALL SNDPLAY
        POP H
        RET

; Sound.noise(frames [, volume])  - channel 2
M_NOISE:
        PUSH H
        LDA ARGC
        ORA A
        JZ ARGC_ERR
        CPI 3
        JNC ARGC_ERR
        MVI A,10
        STA VA+3
        LDA ARGC
        CPI 2
        JC .vol
        MVI A,1
        CALL ARGNUM
        MOV A,E
        STA VA+3
.vol:   MVI A,2
        OUT SNDSEL
        MVI A,LOW(3000)
        OUT SNDFLO
        MVI A,HIGH(3000)
        OUT SNDFHI
        XRA A
        CALL SNDPLAY
        POP H
        RET

; Sound.off() - all channels;  Sound.off(channel) - one channel
M_SOFF: PUSH H
        LDA ARGC
        CPI 2
        JNC ARGC_ERR
        ORA A
        MVI A,7
        JZ .out
        XRA A
        CALL SNDCH
        MOV E,A
        MVI D,0
        LXI H,CHMASK
        DAD D
        MOV A,M
.out:   OUT SNDSTAT
        POP H
        RET

; Sound.playing(channel) -> 1 while that channel sounds
M_SPLAY:
        MVI A,1
        CALL NEED_ARGS
        XRA A
        CALL SNDCH
        MOV E,A
        MVI D,0
        LXI H,CHMASK
        DAD D
        MOV C,M
        IN SNDSTAT
        ANA C
        LXI D,0
        JZ NUM_NEW
        INX D
        JMP NUM_NEW

; SND_RESET: silence (power-on)
SND_RESET:
        MVI A,7
        OUT SNDSTAT
        RET

; ------------------------------------------------------ Number.random --
; n.random() -> Number from 0 to n-1 (0 when n <= 0)
M_RANDOM:
        XRA A
        CALL NEED_ARGS
        CALL NUM_VAL
        MOV A,D
        ORA A
        JM .zero
        ORA E
        JZ .zero
        IN RNGPORT
        ANI 7FH
        MOV H,A
        IN RNGPORT
        MOV L,A
        CALL SDIV16             ; DE = remainder
        JMP NUM_NEW
.zero:  LXI D,0
        JMP NUM_NEW

; REG_DEVICES: publish the Video, Pad, Sound and System objects as global variables
REG_DEVICES:
        LXI H,N_VIDEO
        LXI D,VIDEO_CLASS
        CALL .one
        LXI H,N_SOUND
        LXI D,SOUND_CLASS
        CALL .one
        LXI H,N_SYSTEM
        LXI D,SYSTEM_CLASS
        CALL .one
        LXI H,N_PAD
        LXI D,PAD_CLASS
.one:   PUSH H
        PUSH D
        CALL HEAP_RESET
        LXI B,2
        CALL ALLOC
        POP D
        MOV M,E
        INX H
        MOV M,D
        DCX H
        POP D                   ; name
        JMP VAR_SET
