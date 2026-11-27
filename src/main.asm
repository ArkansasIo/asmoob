; =============================================================================
;  ObjASM-8  -  object-oriented scripting for an Altair 8800 class machine
;  main.asm  :  entry point, memory map, operating modes, module list
;
;  Target : Intel 8080, 64K RAM, 88-2SIO serial, paper tape reader
;  Build  : python3 tools/asm8080.py src/main.asm -o build/oscript.bin
;
;  Operating modes (chosen with the front-panel SENSE switch A8):
;     A8 = 0   PROGRAM mode   - load an OScript program from paper tape, run it
;     A8 = 1   IMMEDIATE mode - read statements from the terminal (REPL)
;  With no tape in the reader the machine falls back to IMMEDIATE mode.
;
;  Register conventions used by every module:
;     HL = object / primary pointer, DE = second operand, A = small result,
;     BC = scratch.  Routines clobber all registers unless they say otherwise.
; =============================================================================
        MODULE main

; ----------------------------------------------------------- memory map ----
SCRIPT   EQU 4000H              ; paper tape image of the program (16K)
SCRIPTMX EQU 7F00H
VARTAB   EQU 8000H              ; variable table
NVARS    EQU 32
NAMELEN  EQU 8                  ; significant characters of a name
OBJMAX   EQU 124                ; largest object a variable can hold
VARSIZE  EQU NAMELEN+OBJMAX
HEAP     EQU 9100H              ; per-statement scratch heap
HEAPEND  EQU 0B000H
LOCALS   EQU 0B000H             ; function parameters and locals (46 slots, 6K)
LOCEND   EQU 0C800H
LISTPOOL EQU 0C800H             ; storage of List objects (8.75K, ~560 items)
LISTEND  EQU 0EB00H
VCACHE   EQU 0EB00H             ; variable position cache (1K)
VCSIZE   EQU 1024
LINEBUF  EQU 0F000H             ; terminal input line
DBBUF    EQU 0F100H             ; reply line from the MySQL link
TOKBUF   EQU 0F200H             ; current token text
TMPBUF   EQU 0F280H             ; small scratch strings
NUMBUF   EQU 0F2C0H             ; number -> text
NAMEBUF  EQU 0F2E0H             ; assignment target name
NAMEKEY  EQU 0F2F0H             ; padded variable key
STACKTOP EQU 0000H              ; first PUSH lands at FFFEH
MAXSTR   EQU 120                ; longest String
MAXARGS  EQU 8
NFUNCS   EQU 24                 ; user functions
FNSIZE   EQU NAMELEN+2          ; name + text position
MAXDEPTH EQU 24                 ; nested function calls

        ORG 0000H
        JMP START

START:  LXI SP,STACKTOP
        CALL VAR_INIT
        CALL CTX_RESET          ; heap floor, no locals
        XRA A
        STA FUNCNT
        LXI H,LISTPOOL
        SHLD LPTOP
        CALL SND_RESET
        CALL REG_CLASSES
        CALL REG_DEVICES
        LXI H,M_BANNER
        CALL PUTS
        IN SENSE                ; SENSE switch A8 selects the mode
        ANI 01H
        JNZ IMMEDIATE
        CALL TAPE_LOAD          ; Z = reader empty
        JZ IMMEDIATE
        XRA A
        STA MODE
        LXI H,M_PROGRAM
        CALL PUTS
        LXI H,SCRIPT
        CALL RUN_PROGRAM
        LXI H,M_DONE
        CALL PUTS
        XRA A                   ; A = 00H: clean stop
        HLT

IMMEDIATE:
        MVI A,1
        STA MODE
        LXI H,M_IMMED
        CALL PUTS
REPL_LOOP:
        LXI SP,STACKTOP         ; errors in immediate mode land here
        LXI H,M_PROMPT
        CALL PUTS
        CALL GETLINE
        JC .bye
        LXI H,LINEBUF
        CALL RUN_PROGRAM
        JMP REPL_LOOP
.bye:   CALL CRLF
        XRA A
        HLT

; ------------------------------------------------------------- modules ----
        INCLUDE "bios.asm"
        INCLUDE "math16.asm"
        INCLUDE "heap.asm"
        INCLUDE "object.asm"
        INCLUDE "number.asm"
        INCLUDE "string.asm"
        INCLUDE "classobj.asm"
        INCLUDE "database.asm"
        INCLUDE "video.asm"
        INCLUDE "list.asm"
        INCLUDE "system.asm"
        INCLUDE "vars.asm"
        INCLUDE "lexer.asm"
        INCLUDE "interp.asm"
        INCLUDE "messages.asm"

; ------------------------------------------------ RAM (not in the image) ----
        MODULE ram
MODE:     DS 1                  ; 0 = program, 1 = immediate
VA:       DS 8                  ; Video method arguments (low bytes)
NAMEPOS:  DS 2                  ; text position of the assignment target
HEAPBASE: DS 2                  ; heap floor of the running function
DEPTH:    DS 1                  ; nested function calls
LOCBASE:  DS 2                  ; first local of the running function
LOCTOP:   DS 2                  ; first free local slot
LOCCNT:   DS 1                  ; locals of the running function
LOOPSP:   DS 2                  ; innermost loop frame (0 = none)
RETSP:    DS 2                  ; innermost call frame
LETFLAG:  DS 1                  ; 1 while executing 'let'
PARAMN:   DS 1
PDEPTH:   DS 1
RETLEN:   DS 2
RETBUF:   DS OBJMAX+4           ; a function result in transit
FUNCNT:   DS 1
FUNTAB:   DS NFUNCS*FNSIZE
LPTOP:    DS 2                  ; next free byte of LISTPOOL
STRBUF:   DS MAXSTR+8           ; List.toString() text
SYSLST:   DS 2                  ; System.games(): the list being filled
SYSN:     DS 2
PROGBASE: DS 2                  ; start of the text being run
TXTPTR:   DS 2                  ; lexer read position
TOKSTART: DS 2                  ; where the current token began
TOKTYPE:  DS 1
TOKVAL:   DS 2
SAVEPOS:  DS 2
HEAPTOP:  DS 2
OPCODE:   DS 1                  ; operator for the ARITH virtual
ARGC:     DS 1                  ; method call arguments
ARGV:     DS 2*MAXARGS
SKIPD:    DS 1
DIVCNT:   DS 1
SGNQ:     DS 1
SGNR:     DS 1
ITOAP:    DS 2
LINKN:    DS 1
STMTS:    DS 1
EXPCH:    DS 2
        END
