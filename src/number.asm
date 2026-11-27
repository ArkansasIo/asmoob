; =============================================================================
;  number.asm  -  class Number extends Object   (16-bit signed integer)
;      +0 DW class   +2 DW value
; =============================================================================
        MODULE number

NUMBER_CLASS:
        DW N_NUMBER, OBJECT_CLASS, 4
        DW NUM_TOSTR, NUM_ADD, NUM_ARITH, NUM_CMP, NUM_TRUTHY, NUM_METHODS
NUM_METHODS:
        DW S_ABS, M_ABS
        DW S_MAX, M_MAX
        DW S_MIN, M_MIN
        DW S_RANDOM, M_RANDOM           ; in video.asm (uses the random port)
        DW S_CHR, M_CHR
        DW 0

; NUM_NEW: DE = value -> HL = new Number
NUM_NEW:
        LXI B,4
        CALL ALLOC
        PUSH H
        MVI M,LOW(NUMBER_CLASS)
        INX H
        MVI M,HIGH(NUMBER_CLASS)
        INX H
        MOV M,E
        INX H
        MOV M,D
        POP H
        RET

; NUM_VAL: HL = Number -> DE = value (runtime error otherwise).  Keeps HL.
NUM_VAL:
        LXI D,NUMBER_CLASS
        CALL IS_CLASS
        JNZ .bad
        PUSH H
        INX H
        INX H
        MOV E,M
        INX H
        MOV D,M
        POP H
        RET
.bad:   LXI H,E_NOTNUM
        JMP ERROR

; NUM_PAIR: HL, DE = Numbers -> HL = left value, DE = right value
NUM_PAIR:
        PUSH D
        CALL NUM_VAL
        POP H
        PUSH D
        CALL NUM_VAL
        POP H
        RET

; IS_NUM_DE: Z if DE is a Number.  Keeps HL, DE.
IS_NUM_DE:
        PUSH H
        PUSH D
        XCHG
        LXI D,NUMBER_CLASS
        CALL IS_CLASS
        POP D
        POP H
        RET

NUM_TOSTR:
        CALL NUM_VAL
        CALL ITOA
        JMP STR_FROM_CSTR

NUM_ADD:                        ; Number + Number = sum, else concatenation
        CALL IS_NUM_DE
        JNZ STR_CONCAT
        CALL NUM_PAIR
        DAD D
        XCHG
        JMP NUM_NEW

NUM_ARITH:
        CALL NUM_PAIR
        LDA OPCODE
        CPI '-'
        JZ .sub
        CPI '*'
        JZ .mul
        PUSH PSW
        CALL SDIV16
        POP PSW
        CPI '%'
        JZ NUM_NEW              ; remainder already in DE
        XCHG
        JMP NUM_NEW
.sub:   CALL SUB16
        XCHG
        JMP NUM_NEW
.mul:   CALL MUL16
        XCHG
        JMP NUM_NEW

NUM_CMP:
        CALL IS_NUM_DE
        JNZ .na
        CALL NUM_PAIR
        JMP CMPS
.na:    MVI A,CMP_NA
        RET

NUM_TRUTHY:
        CALL NUM_VAL
        MOV A,D
        ORA E
        RZ
        MVI A,1
        RET

; ------------------------------------------------------- script methods --
M_ABS:  XRA A
        CALL NEED_ARGS
        CALL NUM_VAL
        MOV A,D
        ORA A
        CM NEG_DE
        JMP NUM_NEW

M_MAX:  MVI A,2
        JMP MINMAX
M_MIN:  MVI A,1
MINMAX: STA OPCODE              ; 2 = keep larger, 1 = keep smaller
        MVI A,1
        CALL NEED_ARGS
        XCHG
        LHLD ARGV
        XCHG                    ; HL = self, DE = other
        PUSH H
        PUSH D
        CALL NUM_PAIR
        CALL CMPS               ; A = 1 if self < other, 2 if greater
        POP D
        POP H
        MOV B,A
        LDA OPCODE
        CMP B
        RZ                      ; self wins
        XCHG                    ; other wins (also when equal)
        RET

; n.chr() -> a one-character String with code n
M_CHR:  XRA A
        CALL NEED_ARGS
        CALL NUM_VAL
        MVI A,1
        CALL STR_ALLOC          ; keeps DE
        PUSH H
        INX H
        INX H
        INX H
        MOV M,E
        INX H
        MVI M,0
        POP H
        RET
