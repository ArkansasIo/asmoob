; =============================================================================
;  lexer.asm  -  reads one token at a time straight from the program text
;     TOKTYPE  token class        TOKVAL  number / operator code
;     TOKBUF   identifier or string text, TOKSTART where the token began
;  Two-character operators are coded as letters:  == E  != N  <= L  >= G
; =============================================================================
        MODULE lexer

T_EOF   EQU 0
T_NL    EQU 1
T_NUM   EQU 2
T_STR   EQU 3
T_IDENT EQU 4
T_OP    EQU 5
T_LET   EQU 6
T_PRINT EQU 7
T_IF    EQU 8
T_ELSE  EQU 9
T_END   EQU 10
T_WHILE EQU 11
T_AND   EQU 12
T_OR    EQU 13
T_NOT   EQU 14
T_ELIF  EQU 15
T_FOR   EQU 16
T_TO    EQU 17
T_STEP  EQU 18
T_DEF   EQU 19
T_RETURN EQU 20
T_BREAK EQU 21
T_CONT  EQU 22

; Keywords, grouped by first letter so KWLOOK only tries the right few.
KWINDEX:                        ; a..z -> keyword list (0 = no keyword)
        DW KW_A, KW_B, KW_C, KW_D, KW_E, KW_F, 0, 0, KW_I, 0, 0, KW_L, 0
        DW KW_N, KW_O, KW_P, 0, KW_R, KW_S, KW_T, 0, 0, KW_W, 0, 0, 0
KW_A:   DB 'and',0,T_AND
        DB 0
KW_B:   DB 'break',0,T_BREAK
        DB 0
KW_C:   DB 'continue',0,T_CONT
        DB 0
KW_D:   DB 'def',0,T_DEF
        DB 0
KW_E:   DB 'else',0,T_ELSE
        DB 'elif',0,T_ELIF
        DB 'end',0,T_END
        DB 0
KW_F:   DB 'for',0,T_FOR
        DB 0
KW_R:   DB 'return',0,T_RETURN
        DB 0
KW_S:   DB 'step',0,T_STEP
        DB 0
KW_T:   DB 'to',0,T_TO
        DB 0
KW_I:   DB 'if',0,T_IF
        DB 0
KW_L:   DB 'let',0,T_LET
        DB 0
KW_N:   DB 'not',0,T_NOT
        DB 0
KW_O:   DB 'or',0,T_OR
        DB 0
KW_P:   DB 'print',0,T_PRINT
        DB 0
KW_W:   DB 'while',0,T_WHILE
        DB 0
; Character classes, page aligned so a lookup is MOV E,char / LDAX D.
;   bit 0 = identifier character (A-Z a-z 0-9 _)   bit 1 = blank (space TAB CR)
;   bit 2 = single-character operator  + - * / % ( ) = < > . ,
CC_IDENT EQU 1
CC_BLANK EQU 2
CC_OP    EQU 4
        DS (256 - ($ & 255)) & 255
CCLASS: DB 0,0,0,0,0,0,0,0,0,2,0,0,0,2,0,0          ; 00-0F  TAB CR
        DB 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0          ; 10-1F
        DB 2,0,0,0,0,4,0,0,4,4,4,4,4,4,4,4          ; 20-2F  space % ( ) * + , - . /
        DB 1,1,1,1,1,1,1,1,1,1,0,0,4,4,4,0          ; 30-3F  0-9 < = >
        DB 0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1          ; 40-4F  A-O
        DB 1,1,1,1,1,1,1,1,1,1,1,0,0,0,0,1          ; 50-5F  P-Z _
        DB 0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1          ; 60-6F  a-o
        DB 1,1,1,1,1,1,1,1,1,1,1,0,0,0,0,0          ; 70-7F  p-z
        DB 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0          ; 80-FF  none
        DB 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        DB 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        DB 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        DB 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        DB 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        DB 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        DB 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0

GETTOK: LHLD TXTPTR
        MVI D,HIGH(CCLASS)
.ws:    MOV E,M
        LDAX D
        ANI CC_BLANK
        JNZ .skip
        MOV A,E
        CPI '#'
        JZ .comment
        SHLD TOKSTART
        ORA A
        JZ .eof
        CPI 10
        JZ .newline
        CPI '"'
        JZ .string
        CPI '0'
        JC .op
        CPI '9'+1
        JC .number
        CPI '_'
        JZ .ident
        ORI 20H                 ; fold to lower case for the letter test
        CPI 'a'
        JC .op
        CPI 'z'+1
        JC .ident
        JMP .op

.skip:  INX H
        JMP .ws
.comment:
        INX H
        MOV A,M
        ORA A
        JZ .ws
        CPI 10
        JZ .ws
        JMP .comment

.eof:   MVI A,T_EOF             ; stay on the terminator
        JMP .done
.newline:
        INX H
        MVI A,T_NL
        JMP .done

.number:
        LXI D,0
.digit: MOV A,M
        SUI '0'
        JC .ndone
        CPI 10
        JNC .ndone
        PUSH H
        MOV H,D
        MOV L,E
        DAD H
        DAD H
        DAD D
        DAD H
        MOV E,A
        MVI D,0
        DAD D
        XCHG
        POP H
        INX H
        JMP .digit
.ndone: XCHG
        SHLD TOKVAL
        XCHG
        MVI A,T_NUM
        JMP .done

.string:
        INX H
        LXI D,TOKBUF
        MVI B,0
.sch:   MOV A,M
        ORA A
        JZ .unterm
        CPI 10
        JZ .unterm
        CPI '"'
        JZ .send
        CPI '\\'
        JNZ .store
        INX H
        MOV A,M
        ORA A
        JZ .unterm
        CPI 'n'
        JNZ .nt
        MVI A,10
        JMP .store
.nt:    CPI 't'
        JNZ .store
        MVI A,9
.store: MOV C,A
        MOV A,B
        CPI MAXSTR
        JNC .drop
        MOV A,C
        STAX D
        INX D
        INR B
.drop:  INX H
        JMP .sch
.send:  INX H
        XRA A
        STAX D
        MVI A,T_STR
        JMP .done
.unterm:
        LXI H,E_UNTERM
        JMP ERROR

.ident: LXI D,TOKBUF
        MVI B,HIGH(CCLASS)
.ich:   MOV C,M
        LDAX B
        RRC                     ; CC_IDENT -> carry
        JNC .iend
        MOV A,E                 ; keep at most 15 characters
        CPI LOW(TOKBUF)+15
        JNC .iskip
        MOV A,C
        STAX D
        INX D
.iskip: INX H
        JMP .ich
.iend:  XRA A
        STAX D
        SHLD TXTPTR
        CALL KWLOOK
        STA TOKTYPE
        RET

.op:    MOV A,M                 ; reload (case folding changed A)
        MOV C,A
        INX H
        MOV A,M
        CPI '='
        JNZ .single
        MOV A,C
        MVI B,'E'
        CPI '='
        JZ .two
        MVI B,'N'
        CPI '!'
        JZ .two
        MVI B,'L'
        CPI '<'
        JZ .two
        MVI B,'G'
        CPI '>'
        JZ .two
.single:
        MOV E,C                 ; one of  + - * / % ( ) = < > . ,  ?
        MVI D,HIGH(CCLASS)
        LDAX D
        ANI CC_OP
        JZ .bad
        MOV A,C
        STA TOKVAL
        MVI A,T_OP
        JMP .done
.two:   INX H
        MOV A,B
        STA TOKVAL
        MVI A,T_OP
        JMP .done
.bad:   MOV A,C
        STA EXPCH
        XRA A
        STA EXPCH+1
        LXI D,EXPCH
        LXI H,E_BADCH
        JMP ERROR_D

.done:  STA TOKTYPE
        SHLD TXTPTR
        RET

; KWLOOK: TOKBUF -> A = keyword token type, or T_IDENT
KWLOOK: LDA TOKBUF
        SUI 'a'
        JC .ident               ; keywords are lower case
        CPI 26
        JNC .ident
        ADD A
        MOV E,A
        MVI D,0
        LXI H,KWINDEX
        DAD D
        MOV A,M
        INX H
        MOV H,M
        MOV L,A
        ORA H
        JZ .ident               ; no keyword starts with this letter
.entry: MOV A,M
        ORA A
        JZ .ident
        LXI D,TOKBUF
.cmp:   LDAX D
        CMP M
        JNZ .skip
        ORA A
        JZ .hit
        INX H
        INX D
        JMP .cmp
.hit:   INX H
        MOV A,M
        RET
.skip:  MOV A,M
        INX H
        ORA A
        JNZ .skip
        INX H
        JMP .entry
.ident: MVI A,T_IDENT
        RET
