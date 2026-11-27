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
        DW S_LOWER, M_LOWER
        DW S_SUB, M_SUB
        DW S_FIND, M_FIND
        DW S_CHAR, M_CHAR
        DW S_CODE, M_CODE
        DW S_TONUM, M_TONUM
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

; STR_SLICE: HL -> characters, A = count -> HL = new String of them
STR_SLICE:
        PUSH H
        PUSH PSW
        CALL STR_ALLOC
        POP PSW
        POP D
        PUSH H
        INX H
        INX H
        INX H
        MOV B,A
.c:     MOV A,B
        ORA A
        JZ .e
        LDAX D
        MOV M,A
        INX H
        INX D
        DCR B
        JMP .c
.e:     MVI M,0
        POP H
        RET

; s.sub(i, n) -> n characters from position i (clipped to the string)
M_SUB:  MVI A,2
        CALL NEED_ARGS
        PUSH H
        XRA A
        CALL ARGNUM             ; DE = i
        PUSH D
        MVI A,1
        CALL ARGNUM             ; DE = n
        POP B                   ; BC = i
        POP H
        INX H
        INX H                   ; HL -> length
        MOV A,B
        ORA A
        JP .ipos
        MVI C,0                 ; i < 0: from the start
        JMP .iok
.ipos:  JZ .ichk
        MOV C,M                 ; i > 255: past the end
.ichk:  MOV A,M
        CMP C
        JNC .iok
        MOV C,M                 ; i > length: at the end
.iok:   MOV A,D
        ORA A
        JP .npos
        MVI E,0
        JMP .nok
.npos:  JZ .nok
        MVI E,255
.nok:   MOV A,M
        SUB C                   ; characters left after i
        CMP E
        JNC .fit
        MOV E,A
.fit:   INX H
        MOV A,C
        ADD L
        MOV L,A
        MOV A,H
        ACI 0
        MOV H,A
        MOV A,E
        JMP STR_SLICE

; s.char(i) -> the character at i as a String ("" when out of range)
M_CHAR: MVI A,1
        CALL NEED_ARGS
        PUSH H
        XRA A
        CALL ARGNUM
        POP H
        INX H
        INX H
        MOV A,D
        ORA A
        JNZ .none
        MOV A,E
        CMP M
        JNC .none
        INX H
        DAD D
        MVI A,1
        JMP STR_SLICE
.none:  XRA A
        JMP STR_SLICE

; s.code() / s.code(i) -> character code (-1 when out of range)
M_CODE: LXI D,0
        LDA ARGC
        ORA A
        JZ .at
        CPI 2
        JNC ARGC_ERR
        PUSH H
        XRA A
        CALL ARGNUM
        POP H
.at:    INX H
        INX H
        MOV A,D
        ORA A
        JNZ .none
        MOV A,E
        CMP M
        JNC .none
        INX H
        DAD D
        MOV E,M
        MVI D,0
        JMP NUM_NEW
.none:  LXI D,-1
        JMP NUM_NEW

; s.find(t) -> position of the first t in s, or -1
M_FIND: MVI A,1
        CALL NEED_ARGS
        INX H
        INX H
        INX H
        PUSH H                  ; start of the text
        XCHG
        LHLD ARGV
        CALL STR_DATA
        XCHG                    ; HL = text, DE = pattern
.try:   PUSH H
        PUSH D
.cmp:   LDAX D
        ORA A
        JZ .hit
        CMP M
        JNZ .miss
        INX H
        INX D
        JMP .cmp
.miss:  POP D
        POP H
        MOV A,M
        ORA A
        JZ .none
        INX H
        JMP .try
.hit:   POP D
        POP H                   ; where it matched
        POP D                   ; start
        MOV A,L
        SUB E
        MOV E,A
        MOV A,H
        SBB D
        MOV D,A
        JMP NUM_NEW
.none:  POP D
        LXI D,-1
        JMP NUM_NEW

; s.lower()
M_LOWER:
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
        CPI 'A'
        JC .next
        CPI 'Z'+1
        JNC .next
        ADI 32
        MOV M,A
.next:  INX H
        JMP .loop
.done:  POP H
        RET

; s.toNumber() -> the decimal number at the start of s (0 if none)
M_TONUM:
        XRA A
        CALL NEED_ARGS
        INX H
        INX H
        INX H
        CALL ATOI
        JMP NUM_NEW
