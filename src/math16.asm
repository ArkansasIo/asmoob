; =============================================================================
;  math16.asm  -  16-bit signed integer arithmetic for the 8080
; =============================================================================
        MODULE math16

; NEG_DE: DE = -DE.  Preserves HL, BC.
NEG_DE: MOV A,E
        CMA
        MOV E,A
        MOV A,D
        CMA
        MOV D,A
        INX D
        RET

; SUB16: HL = HL - DE
SUB16:  MOV A,L
        SUB E
        MOV L,A
        MOV A,H
        SBB D
        MOV H,A
        RET

; CMPS: signed compare HL ? DE  ->  A = 0 equal, 1 less, 2 greater
CMPS:   MOV A,H
        XRI 80H
        MOV H,A
        MOV A,D
        XRI 80H
        MOV D,A
        MOV A,L
        SUB E
        MOV C,A
        MOV A,H
        SBB D
        JC .lt
        ORA C
        JZ .eq
        MVI A,2
        RET
.lt:    MVI A,1
        RET
.eq:    XRA A
        RET

; MUL16: HL = HL * DE  (low 16 bits; correct for signed values)
MUL16:  MOV B,H
        MOV C,L
        LXI H,0
        MVI A,16
.loop:  DAD H
        XCHG
        DAD H                   ; DE <<= 1, carry = bit shifted out
        XCHG
        JNC .skip
        DAD B
.skip:  DCR A
        JNZ .loop
        RET

; UDIV16: HL / DE unsigned -> HL = quotient, DE = remainder
UDIV16: MOV B,H
        MOV C,L
        LXI H,0
        MVI A,16
        STA DIVCNT
.loop:  MOV A,C                 ; shift dividend/quotient left into HL
        ADD A
        MOV C,A
        MOV A,B
        RAL
        MOV B,A
        MOV A,L
        RAL
        MOV L,A
        MOV A,H
        RAL
        MOV H,A
        MOV A,L                 ; trial subtract
        SUB E
        MOV L,A
        MOV A,H
        SBB D
        MOV H,A
        JNC .fits
        DAD D                   ; restore
        JMP .next
.fits:  INR C                   ; quotient bit = 1
.next:  LDA DIVCNT
        DCR A
        STA DIVCNT
        JNZ .loop
        XCHG
        MOV H,B
        MOV L,C
        RET

; SDIV16: HL / DE signed -> HL = quotient, DE = remainder (sign of dividend)
SDIV16: MOV A,D
        ORA E
        JZ .zero
        MOV A,H
        XRA D
        STA SGNQ
        MOV A,H
        STA SGNR
        ORA A
        JP .p1
        XCHG
        CALL NEG_DE
        XCHG
.p1:    MOV A,D
        ORA A
        JP .p2
        CALL NEG_DE
.p2:    CALL UDIV16
        LDA SGNR
        ORA A
        JP .p3
        CALL NEG_DE
.p3:    LDA SGNQ
        ORA A
        RP
        XCHG
        CALL NEG_DE
        XCHG
        RET
.zero:  LXI H,E_DIV0
        JMP ERROR

; ITOA: DE = signed value -> HL = NUMBUF (NUL-terminated decimal)
ITOA:   LXI H,NUMBUF
        MOV A,D
        ORA A
        JP .pos
        MVI M,'-'
        INX H
        CALL NEG_DE
.pos:   SHLD ITOAP
        XCHG
        LXI B,0
        PUSH B                  ; sentinel
.digit: LXI D,10
        CALL UDIV16
        MOV A,E
        ADI '0'
        MOV C,A
        MVI B,1
        PUSH B
        MOV A,H
        ORA L
        JNZ .digit
        LHLD ITOAP
.out:   POP B
        MOV A,B
        ORA A
        JZ .done
        MOV M,C
        INX H
        JMP .out
.done:  MVI M,0
        LXI H,NUMBUF
        RET

; ATOI: HL -> decimal text (optional '-') -> DE = value
ATOI:   LXI D,0
        MOV A,M
        CPI '-'
        PUSH PSW
        JNZ .loop
        INX H
.loop:  MOV A,M
        SUI '0'
        JC .done
        CPI 10
        JNC .done
        PUSH H
        MOV H,D
        MOV L,E
        DAD H
        DAD H
        DAD D
        DAD H                   ; HL = DE * 10
        MOV E,A
        MVI D,0
        DAD D
        XCHG
        POP H
        INX H
        JMP .loop
.done:  POP PSW
        RNZ
        JMP NEG_DE
