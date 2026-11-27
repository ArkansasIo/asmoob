; =============================================================================
;  system.asm  -  class System: the console's cartridge slot and clock
;
;  The console's system board:
;     70H OUT  command: 1 = rescan the game list   2 = go home (system menu)
;                       3 = open the OScript terminal
;     71H IN   next character of the game list: names end with 0AH, the
;              list ends with 0
;     72H OUT  boot game n of the list
;     74H IN   frame counter, low byte (latches the high byte)
;     75H IN   frame counter, high byte
;     76H IN   seconds since power-on, low byte (latches the high byte)
;     77H IN   seconds, high byte
;  Without a console (the text-only Altair) these ports read 0.
; =============================================================================
        MODULE system

SYSCMD  EQU 70H
SYSLIST EQU 71H
SYSBOOT EQU 72H
SYSFLO  EQU 74H
SYSFHI  EQU 75H
SYSSLO  EQU 76H
SYSSHI  EQU 77H
SYSNAME EQU 12                  ; game names are cut to 12 characters

SYSTEM_CLASS:
        DW N_SYSTEM, OBJECT_CLASS, 2
        DW DEF_TOSTR, DEF_OPER, DEF_OPER, DEF_CMP, DEF_TRUTHY, SYS_METHODS
SYS_METHODS:
        DW S_GAMES, M_SGAMES
        DW S_BOOT, M_SBOOT
        DW S_HOME, M_SHOME
        DW S_TERMINAL, M_STERM
        DW S_FRAMES, M_SFRAMES
        DW S_SECONDS, M_SSECS
        DW S_VERSION, M_SVER
        DW 0

; System.games(list) -> pushes the name of every game in the console's
; games folder onto list (as many as fit) and returns how many it pushed
M_SGAMES:
        MVI A,1
        CALL NEED_ARGS
        LHLD ARGV
        LXI D,LIST_CLASS
        CALL IS_CLASS
        JNZ .notlist
        SHLD SYSLST
        LXI H,0
        SHLD SYSN
        MVI A,1
        OUT SYSCMD              ; rescan, start at the first name
.name:  LXI H,TMPBUF
        MVI B,0
.ch:    IN SYSLIST
        ORA A
        JZ .done
        CPI 10
        JZ .end
        MOV C,A
        MOV A,B
        CPI SYSNAME
        JNC .ch                 ; drop characters past 12
        MOV M,C
        INX H
        INR B
        JMP .ch
.end:   MVI M,0
        LHLD SYSLST             ; room left in the list?
        CALL LBLOCK
        MOV C,M
        INX H
        MOV B,M
        INX H
        MOV E,M
        INX H
        MOV D,M
        MOV A,E
        SUB C
        MOV A,D
        SBB B
        JNC .name               ; full: skip the rest quietly
        LXI H,TMPBUF
        CALL STR_FROM_CSTR
        SHLD ARGV
        MVI A,1
        STA ARGC
        LHLD SYSLST
        CALL M_LPUSH
        LHLD SYSN
        INX H
        SHLD SYSN
        JMP .name
.done:  LHLD SYSN
        XCHG
        JMP NUM_NEW
.notlist:
        LXI H,E_NOTLIST
        JMP ERROR

; System.boot(n) - starts game n of the list System.games() made
M_SBOOT:
        PUSH H
        MVI A,1
        CALL NEED_ARGS
        XRA A
        CALL ARGNUM
        MOV A,E
        OUT SYSBOOT
        POP H
        RET

; System.home() - back to the system menu
M_SHOME:
        MVI A,2
        JMP SYSDO
; System.terminal() - the OScript terminal (IMMEDIATE mode)
M_STERM:
        MVI A,3
SYSDO:  PUSH PSW
        XRA A
        CALL NEED_ARGS
        POP PSW
        OUT SYSCMD
        RET

; System.frames() -> frames shown since power-on (0-32767, then from 0 again)
M_SFRAMES:
        XRA A
        CALL NEED_ARGS
        IN SYSFLO
        MOV E,A
        IN SYSFHI
        ANI 7FH
        MOV D,A
        JMP NUM_NEW

; System.seconds() -> seconds since power-on
M_SSECS:
        XRA A
        CALL NEED_ARGS
        IN SYSSLO
        MOV E,A
        IN SYSSHI
        ANI 7FH
        MOV D,A
        JMP NUM_NEW

; System.version() -> the console system version
M_SVER: XRA A
        CALL NEED_ARGS
        LXI H,M_SYSVER
        JMP STR_FROM_CSTR
