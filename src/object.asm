; =============================================================================
;  object.asm  -  the object model and class "Object"
;
;  Object layout          Class descriptor (= virtual table)
;    +0  DW class           +0  DW name          +10 DW arith   (- * / %)
;    +2  ... fields         +2  DW parent        +12 DW compare (-> A)
;                           +4  DW size (0=str)  +14 DW truthy  (-> A)
;                           +6  DW toString      +16 DW methods table
;                           +8  DW add (+)
;
;  Virtual slots take HL = self (and DE = other) and return HL = new object
;  or A = small result.  The methods table lists script-callable methods as
;  DW name, handler ... DW 0; lookup walks the parent chain (inheritance).
;  Method handlers get HL = self, ARGC / ARGV = arguments, return HL.
; =============================================================================
        MODULE object

CL_NAME    EQU 0
CL_PARENT  EQU 2
CL_SIZE    EQU 4
CL_TOSTR   EQU 6
CL_ADD     EQU 8
CL_ARITH   EQU 10
CL_CMP     EQU 12
CL_TRUTHY  EQU 14
CL_METHODS EQU 16

CMP_EQ  EQU 0
CMP_LT  EQU 1
CMP_GT  EQU 2
CMP_NA  EQU 3                   ; not comparable (different classes)

OBJECT_CLASS:
        DW N_OBJECT, 0, 2
        DW DEF_TOSTR, DEF_OPER, DEF_OPER, DEF_CMP, DEF_TRUTHY, OBJ_METHODS
OBJ_METHODS:
        DW S_TOSTRING, M_TOSTRING
        DW S_CLASSNAME, M_CLASSNAME
        DW S_ISA, M_ISA
        DW S_EQUALS, M_EQUALS
        DW 0

; VCALL: HL = object, C = slot offset.  Jumps to the virtual method with
; HL = object; DE is passed through untouched.
VCALL:  PUSH H
        MOV A,M
        INX H
        MOV H,M
        MOV L,A                 ; HL = class
        MVI B,0
        DAD B
        MOV A,M
        INX H
        MOV H,M
        MOV L,A                 ; HL = implementation
        XTHL
        RET                     ; "return" into it

; CLASS_OF: HL = object -> HL = class.  Preserves BC, DE.
CLASS_OF:
        MOV A,M
        INX H
        MOV H,M
        MOV L,A
        RET

; IS_CLASS: HL = object, DE = class -> Z if exactly that class.  Keeps HL.
IS_CLASS:
        MOV A,M
        CMP E
        RNZ
        INX H
        MOV A,M
        DCX H
        CMP D
        RET

; STREQ: BC, DE -> strings.  Z if equal.  Clobbers A, B, C, D, E, H.
STREQ:  LDAX B
        MOV H,A
        LDAX D
        CMP H
        RNZ
        ORA A
        RZ
        INX B
        INX D
        JMP STREQ

; FIND_METHOD: HL = object, DE = method name -> HL = handler
FIND_METHOD:
        CALL CLASS_OF
        CALL FIND_IN_CLASS
        RNC
        LXI H,E_NOMETH
        JMP ERROR_D             ; DE = method name

; FIND_IN_CLASS: HL = class, DE = method name -> carry clear and HL = handler,
; or carry set if neither the class nor a parent has the method.  Keeps DE.
FIND_IN_CLASS:
.class: MOV A,H
        ORA L
        JZ .none
        PUSH H                  ; class
        LXI B,CL_METHODS
        DAD B
        MOV A,M
        INX H
        MOV H,M
        MOV L,A                 ; HL = methods table
.entry: MOV C,M
        INX H
        MOV B,M
        INX H                   ; BC = name, HL -> handler word
        MOV A,B
        ORA C
        JZ .parent
        PUSH H
        PUSH D
        CALL STREQ
        POP D
        POP H
        JZ .found
        INX H
        INX H
        JMP .entry
.found: MOV A,M
        INX H
        MOV H,M
        MOV L,A
        POP B
        ORA A                   ; carry clear: found
        RET
.parent:
        POP H                   ; class -> its parent (inheritance)
        INX H
        INX H
        MOV A,M
        INX H
        MOV H,M
        MOV L,A
        JMP .class
.none:  STC
        RET

; IS_A: HL = object, DE = class name -> A = 1 if it is that class or a subclass
IS_A:   CALL CLASS_OF
.loop:  MOV A,H
        ORA L
        RZ
        PUSH H
        PUSH D
        MOV C,M
        INX H
        MOV B,M
        CALL STREQ
        POP D
        POP H
        JZ .yes
        INX H
        INX H
        MOV A,M
        INX H
        MOV H,M
        MOV L,A
        JMP .loop
.yes:   MVI A,1
        RET

; OBJ_SIZE: HL = object -> BC = size in bytes.  Keeps HL, DE.
OBJ_SIZE:
        PUSH H
        CALL CLASS_OF
        LXI B,CL_SIZE
        DAD B
        MOV C,M
        INX H
        MOV B,M
        POP H
        MOV A,B
        ORA C
        RNZ
        INX H                   ; variable size: String = len + 4
        INX H
        MOV A,M
        DCX H
        DCX H
        ADI 4
        MOV C,A
        MVI B,0
        RET

; NEED_ARGS: A = expected argument count.  Keeps HL, DE.
NEED_ARGS:
        MOV B,A
        LDA ARGC
        CMP B
        RZ
        LXI H,E_ARGC
        JMP ERROR

; ------------------------------------------------ default virtual methods --
DEF_TOSTR:                      ; "<ClassName>"
        CALL CLASS_OF
        CALL CLASS_OF           ; first word of a class is its name pointer
        XCHG
        LXI H,TMPBUF
        MVI M,'<'
        INX H
.copy:  LDAX D
        ORA A
        JZ .end
        MOV M,A
        INX H
        INX D
        JMP .copy
.end:   MVI M,'>'
        INX H
        MVI M,0
        LXI H,TMPBUF
        JMP STR_FROM_CSTR

DEF_OPER:
        LXI H,E_NOOP
        JMP ERROR

DEF_CMP:                        ; identity comparison
        MOV A,H
        CMP D
        JNZ .na
        MOV A,L
        CMP E
        JNZ .na
        XRA A
        RET
.na:    MVI A,CMP_NA
        RET

DEF_TRUTHY:
        MVI A,1
        RET

; ------------------------------------------------- Object script methods --
M_TOSTRING:
        XRA A
        CALL NEED_ARGS
        MVI C,CL_TOSTR
        JMP VCALL

M_CLASSNAME:
        XRA A
        CALL NEED_ARGS
        CALL CLASS_OF
        CALL CLASS_OF
        JMP STR_FROM_CSTR

M_ISA:  MVI A,1
        CALL NEED_ARGS
        PUSH H
        LHLD ARGV
        CALL STR_DATA
        XCHG
        POP H
        CALL IS_A
        MOV E,A
        MVI D,0
        JMP NUM_NEW

M_EQUALS:
        MVI A,1
        CALL NEED_ARGS
        XCHG
        LHLD ARGV
        XCHG
        MVI C,CL_CMP
        CALL VCALL
        ORA A
        LXI D,0
        JNZ NUM_NEW
        INX D
        JMP NUM_NEW

; ---------------------------------------------------------------- errors --
; ERROR: HL = message.  ERROR_D: HL = message, DE = detail text (or 0).
; Program mode: halts with A = EEH.  Immediate mode: back to the prompt.
ERROR:  LXI D,0
ERROR_D:
        PUSH D
        PUSH H
        CALL CRLF
        LXI H,M_ERROR
        CALL PUTS
        CALL CUR_LINE
        CALL ITOA
        CALL PUTS
        LXI H,M_COLON
        CALL PUTS
        POP H
        CALL PUTS
        POP D
        MOV A,D
        ORA E
        JZ .nodetail
        LXI H,M_QUOTE
        CALL PUTS
        XCHG
        CALL PUTS
        MVI A,27H
        CALL CONOUT
.nodetail:
        CALL CRLF
        LDA MODE
        ORA A
        JNZ REPL_LOOP
        MVI A,0EEH              ; error stop code shown on the panel
        HLT

; CUR_LINE: -> DE = line number of the current token
CUR_LINE:
        LHLD TOKSTART
        XCHG
        LHLD PROGBASE
        LXI B,1
.loop:  MOV A,L
        CMP E
        JNZ .count
        MOV A,H
        CMP D
        JZ .done
.count: MOV A,M
        CPI 10
        JNZ .next
        INX B
.next:  INX H
        JMP .loop
.done:  MOV D,B
        MOV E,C
        RET
