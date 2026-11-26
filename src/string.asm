; =============================================================================
;  string.asm  -  class String extends Object   (immutable, up to 120 chars)
;      +0 DW class   +2 DB length   +3 chars..., 0
; =============================================================================
        MODULE string

STRING_CLASS:
        DW N_STRING, OBJECT_CLASS, 0
        DW STR_TOSTR, STR_CONCAT, DEF_OPER, STR_CMP, STR_TRUTHY, STR_METHODS
STR_METHODS:
        DW S_LENGTH, M_LENGTH
        DW S_UPPER, M_UPPER
        DW 0

; STR_ALLOC: A = length -> HL = String with header set.  Keeps DE.
STR_ALLOC:
        PUSH PSW
        ADI 4
        MOV C,A
        MVI B,0
        CALL ALLOC
        POP PSW
        PUSH H
        MVI M,LOW(STRING_CLASS)
        INX H
        MVI M,HIGH(STRING_CLASS)
        INX H
        MOV M,A
        POP H
        RET

; STR_FROM_CSTR: HL -> NUL-terminated text -> HL = new String (truncated)
STR_FROM_CSTR:
        PUSH H
        MVI B,0
.len:   MOV A,M
        ORA A
        JZ .got
        INX H
        INR B
        MOV A,B
        CPI MAXSTR
        JC .len
.got:   MOV A,B
        POP D
        CALL STR_ALLOC
        PUSH H
        INX H
        INX H
        MOV B,M
        INX H
.copy:  MOV A,B
        ORA A
        JZ .end
        LDAX D
        MOV M,A
        INX H
        INX D
        DCR B
        JMP .copy
.end:   MVI M,0
        POP H
        RET

; STR_DATA: HL = String -> HL = its characters (runtime error otherwise)
STR_DATA:
        PUSH D
        LXI D,STRING_CLASS
        CALL IS_CLASS
        POP D
        JNZ .bad
        INX H
        INX H
        INX H
        RET
.bad:   LXI H,E_NOTSTR
        JMP ERROR

STR_TOSTR:                      ; a String is its own text
        RET

; STR_CONCAT: HL = a, DE = b -> a.toString() + b.toString()
STR_CONCAT:
        PUSH D
        MVI C,CL_TOSTR
        CALL VCALL              ; HL = text of a
        XTHL
        MVI C,CL_TOSTR
        CALL VCALL              ; HL = text of b
        POP D                   ; DE = text of a
        PUSH H
        PUSH D
        INX H
        INX H
        MOV A,M                 ; len(b)
        XCHG
        INX H
        INX H
        ADD M                   ; + len(a)
        CPI MAXSTR+1
        JC .fit
        MVI A,MAXSTR
.fit:   CALL STR_ALLOC
        POP D                   ; a
        POP B                   ; b
        PUSH H                  ; result
        PUSH B
        INX H
        INX H
        MOV C,M                 ; room left
        INX H
        CALL .part
        POP D
        CALL .part
        MVI M,0
        POP H
        RET
; copy String DE into HL, at most C bytes
.part:  INX D
        INX D
        LDAX D
        MOV B,A
        INX D
.pl:    MOV A,B
        ORA A
        RZ
        MOV A,C
        ORA A
        RZ
        LDAX D
        MOV M,A
        INX H
        INX D
        DCR B
        DCR C
        JMP .pl

STR_CMP:
        PUSH H
        PUSH D
        XCHG
        LXI D,STRING_CLASS
        CALL IS_CLASS
        POP D
        POP H
        JNZ .na
        INX H
        INX H
        INX H
        INX D
        INX D
        INX D
.loop:  LDAX D
        MOV B,A
        MOV A,M
        CMP B
        JC .lt
        JNZ .gt
        ORA A
        RZ
        INX H
        INX D
        JMP .loop
.lt:    MVI A,CMP_LT
        RET
.gt:    MVI A,CMP_GT
        RET
.na:    MVI A,CMP_NA
        RET

STR_TRUTHY:
        INX H
        INX H
        MOV A,M
        ORA A
        RZ
        MVI A,1
        RET

; ------------------------------------------------------- script methods --
M_LENGTH:
        XRA A
        CALL NEED_ARGS
        INX H
        INX H
        MOV E,M
        MVI D,0
        JMP NUM_NEW

M_UPPER:
        XRA A
        CALL NEED_ARGS
        INX H
        INX H
        INX H
        CALL STR_FROM_CSTR
        PUSH H
        INX H
        INX H
        INX H
.loop:  MOV A,M
        ORA A
        JZ .done
        CPI 'a'
        JC .next
        CPI 'z'+1
        JNC .next
        SUI 32
        MOV M,A
.next:  INX H
        JMP .loop
.done:  POP H
        RET
