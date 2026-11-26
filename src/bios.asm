; =============================================================================
;  bios.asm  -  device drivers for the Altair boards
;     88-2SIO port A : console terminal      (10H status, 11H data)
;     88-2SIO port B : MySQL link            (12H status, 13H data)
;     paper tape     : program loader        (06H status, 07H data)
;     front panel    : sense switches / LEDs (FFH)
; =============================================================================
        MODULE bios

CONST   EQU 10H
CONDAT  EQU 11H
LINKST  EQU 12H
LINKDAT EQU 13H
TAPEST  EQU 06H
TAPEDAT EQU 07H
SENSE   EQU 0FFH
LEDS    EQU 0FFH
RDRF    EQU 01H                 ; ACIA: receive register full
TDRE    EQU 02H                 ; ACIA: transmit register empty

; CONOUT: A = character.  Preserves all registers.
CONOUT: PUSH PSW
.wait:  IN CONST
        ANI TDRE
        JZ .wait
        POP PSW
        OUT CONDAT
        RET

; CONIN: -> A = character (7-bit)
CONIN:  IN CONST
        ANI RDRF
        JZ CONIN
        IN CONDAT
        ANI 7FH
        RET

; PUTS: HL -> NUL-terminated text.  Preserves BC, DE.
PUTS:   MOV A,M
        ORA A
        RZ
        CALL CONOUT
        INX H
        JMP PUTS

CRLF:   MVI A,13
        CALL CONOUT
        MVI A,10
        JMP CONOUT

; GETLINE: read a terminal line into LINEBUF.  Carry set at end of input.
GETLINE:
        LXI H,LINEBUF
        MVI B,0
.next:  CALL CONIN
        CPI 04H                 ; EOT = terminal hung up
        JZ .eot
        CPI 13
        JZ .done
        CPI 10
        JZ .done
        CPI 08H
        JZ .bs
        MOV C,A
        MOV A,B
        CPI 126
        JNC .next
        MOV M,C
        INX H
        INR B
        JMP .next
.bs:    MOV A,B
        ORA A
        JZ .next
        DCX H
        DCR B
        JMP .next
.eot:   MOV A,B
        ORA A
        JNZ .done
        STC
        RET
.done:  MVI M,0
        ORA A                   ; clear carry
        RET

; TAPE_LOAD: read the whole tape into SCRIPT.  Z set if nothing was read.
TAPE_LOAD:
        LXI H,SCRIPT
.next:  IN TAPEST
        ANI 02H                 ; end of tape?
        JNZ .end
        IN TAPEST
        ANI 01H                 ; byte under the head?
        JZ .next
        IN TAPEDAT
        MOV M,A
        INX H
        MOV A,H
        CPI HIGH(SCRIPTMX)
        JC .next
.end:   MVI M,0
        MOV A,H
        CPI HIGH(SCRIPT)
        RNZ
        MOV A,L
        CPI LOW(SCRIPT)
        RET

; ---- MySQL link (88-2SIO port B) ----------------------------------------
; LINK_PUTC: A = byte.  Preserves all registers.
LINK_PUTC:
        PUSH PSW
.wait:  IN LINKST
        ANI TDRE
        JZ .wait
        POP PSW
        OUT LINKDAT
        RET

; LINK_PUTS: HL -> NUL-terminated text
LINK_PUTS:
        MOV A,M
        ORA A
        RZ
        CALL LINK_PUTC
        INX H
        JMP LINK_PUTS

; LINK_GETLINE: receive one reply line into DBBUF -> HL = DBBUF
LINK_GETLINE:
        LXI H,DBBUF
        MVI B,0
.next:  IN LINKST
        ANI RDRF
        JZ .next
        IN LINKDAT
        CPI 10
        JZ .done
        MOV C,A
        MOV A,B
        CPI 126
        JNC .next
        MOV M,C
        INX H
        INR B
        JMP .next
.done:  MVI M,0
        LXI H,DBBUF
        RET
