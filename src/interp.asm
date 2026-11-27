; =============================================================================
;  interp.asm  -  OScript statement executor and expression evaluator
;
;    statement  := 'let' NAME '=' expr | NAME '=' expr | 'print' expr
;                | 'if' expr NL block ['else' block] 'end'
;                | 'while' expr NL block 'end' | expr
;    expr       := compare (('and' | 'or') compare)*
;    compare    := sum [('==' | '!=' | '<' | '>' | '<=' | '>=') sum]
;    sum        := term (('+' | '-') term)*
;    term       := unary (('*' | '/' | '%') unary)*
;    unary      := '-' unary | 'not' unary | postfix
;    postfix    := primary ('.' NAME '(' [expr (',' expr)*] ')')*
;    primary    := NUMBER | STRING | NAME | '(' expr ')'
;
;  Every operator is a virtual call on the left operand's class and every
;  .method() call is looked up at run time (dynamic dispatch).
;  The interpreter works on the source text directly: a 'while' loop simply
;  rewinds the lexer to its condition.
; =============================================================================
        MODULE interp

; RUN_PROGRAM: HL -> program text (NUL-terminated)
RUN_PROGRAM:
        PUSH H
        CALL VC_CLEAR           ; new text: forget cached variable positions
        POP H
        SHLD PROGBASE
        SHLD TXTPTR
        SHLD TOKSTART
        CALL GETTOK
.loop:  LDA TOKTYPE
        CPI T_EOF
        RZ
        CALL STMT
        JMP .loop

; ------------------------------------------------------------ statements --
STMT:   CALL HEAP_RESET
        LDA STMTS               ; statement counter on the output LEDs
        INR A
        STA STMTS
        OUT LEDS
        LDA TOKTYPE
        CPI T_NL
        JZ GETTOK
        CPI T_LET
        JZ .let
        CPI T_PRINT
        JZ .print
        CPI T_IF
        JZ .if
        CPI T_WHILE
        JZ .while
        CPI T_END
        JZ .stray
        CPI T_ELSE
        JZ .stray
        CPI T_IDENT
        JNZ .expr
        CALL SAVENAME           ; NAME '=' ... is an assignment
        LHLD TOKSTART
        SHLD SAVEPOS
        CALL GETTOK
        MVI A,'='
        CALL ISOP
        JZ .assign
        LHLD SAVEPOS            ; not an assignment: rewind
        SHLD TXTPTR
        CALL GETTOK
.expr:  CALL EXPR
        JMP EXPECT_EOL

.let:   CALL GETTOK
        LDA TOKTYPE
        CPI T_IDENT
        JNZ .badname
        CALL SAVENAME
        CALL GETTOK
.assign:
        MVI A,'='
        CALL EXPECT_OP
        CALL EXPR
        CALL VAR_ASSIGN
        JMP EXPECT_EOL

.print: CALL GETTOK
        CALL EXPR
        MVI C,CL_TOSTR
        CALL VCALL
        INX H
        INX H
        INX H
        CALL PUTS
        CALL CRLF
        JMP EXPECT_EOL

.if:    CALL GETTOK
        CALL EXPR
        MVI C,CL_TRUTHY
        CALL VCALL
        PUSH PSW
        CALL EXPECT_EOL
        POP PSW
        ORA A
        JZ .ifno
        CALL BLOCK
        LDA TOKTYPE
        CPI T_ELSE
        JNZ EXPECT_END
        CALL GETTOK
        CALL SKIP_BLOCK
        JMP EXPECT_END
.ifno:  CALL SKIP_BLOCK
        LDA TOKTYPE
        CPI T_ELSE
        JNZ EXPECT_END
        CALL GETTOK
        CALL BLOCK
        JMP EXPECT_END

.while: CALL GETTOK
        LHLD TOKSTART           ; remember where the condition starts
        PUSH H
.wloop: CALL HEAP_RESET
        POP H
        PUSH H
        SHLD TXTPTR
        CALL GETTOK
        CALL EXPR
        MVI C,CL_TRUTHY
        CALL VCALL
        PUSH PSW
        CALL EXPECT_EOL
        POP PSW
        ORA A
        JZ .wexit
        CALL BLOCK
        CALL EXPECT_END
        JMP .wloop
.wexit: CALL SKIP_BLOCK
        POP H
        JMP EXPECT_END

.stray: LXI H,E_STRAY
        JMP ERROR
.badname:
        LXI H,E_NAME
        JMP ERROR

; SAVENAME: copy TOKBUF into NAMEBUF
SAVENAME:
        LHLD TOKSTART
        SHLD NAMEPOS
        LXI H,TOKBUF
        LXI D,NAMEBUF
.copy:  MOV A,M
        STAX D
        INX H
        INX D
        ORA A
        JNZ .copy
        RET

; BLOCK: run statements up to 'end', 'else' or end of text
BLOCK:  LDA TOKTYPE
        CPI T_END
        RZ
        CPI T_ELSE
        RZ
        CPI T_EOF
        RZ
        CALL STMT
        JMP BLOCK

; SKIP_BLOCK: pass over a block to its matching 'else' / 'end'
SKIP_BLOCK:
        XRA A
        STA SKIPD
.loop:  LDA TOKTYPE
        CPI T_EOF
        JZ .missing
        CPI T_IF
        JZ .open
        CPI T_WHILE
        JZ .open
        CPI T_END
        JZ .close
        CPI T_ELSE
        JNZ .next
        LDA SKIPD
        ORA A
        RZ
        JMP .next
.open:  LDA SKIPD
        INR A
        STA SKIPD
        JMP .next
.close: LDA SKIPD
        ORA A
        RZ
        DCR A
        STA SKIPD
.next:  CALL GETTOK
        JMP .loop
.missing:
        LXI H,E_END
        JMP ERROR

; ISOP: A = operator code -> Z if the current token is that operator
ISOP:   MOV B,A
        LDA TOKTYPE
        CPI T_OP
        RNZ
        LDA TOKVAL
        CMP B
        RET

EXPECT_OP:
        CALL ISOP
        JZ GETTOK
        MOV A,B
        STA EXPCH
        XRA A
        STA EXPCH+1
        LXI D,EXPCH
        LXI H,E_EXPECT
        JMP ERROR_D

EXPECT_EOL:
        LDA TOKTYPE
        CPI T_EOF
        RZ
        CPI T_NL
        JZ GETTOK
        LXI H,E_EOL
        JMP ERROR

EXPECT_END:
        LDA TOKTYPE
        CPI T_END
        JZ GETTOK
        LXI H,E_END
        JMP ERROR

; ----------------------------------------------------------- expressions --
; Each level returns HL = result object.

EXPR:   CALL COMPARE
.loop:  LDA TOKTYPE
        CPI T_AND
        JZ .op
        CPI T_OR
        RNZ
.op:    PUSH PSW                ; and / or
        PUSH H                  ; left
        CALL GETTOK
        CALL COMPARE
        MVI C,CL_TRUTHY
        CALL VCALL              ; A = right truth
        POP H
        PUSH PSW
        MVI C,CL_TRUTHY
        CALL VCALL              ; A = left truth
        MOV C,A
        POP PSW
        MOV B,A
        POP PSW
        CPI T_AND
        MOV A,C
        JNZ .or
        ANA B
        JMP .make
.or:    ORA B
.make:  MOV E,A
        MVI D,0
        CALL NUM_NEW
        JMP .loop

COMPARE:
        CALL SUM
        LDA TOKTYPE
        CPI T_OP
        RNZ
        LDA TOKVAL
        CPI '<'
        JZ .go
        CPI '>'
        JZ .go
        CPI 'E'
        JZ .go
        CPI 'N'
        JZ .go
        CPI 'L'
        JZ .go
        CPI 'G'
        RNZ
.go:    PUSH PSW
        PUSH H
        CALL GETTOK
        CALL SUM
        XCHG
        POP H
        MVI C,CL_CMP
        CALL VCALL              ; A = CMP_EQ / LT / GT / NA
        MOV B,A
        POP PSW
        MOV C,A                 ; C = operator
        MOV A,B
        CPI CMP_NA
        JNZ .ok
        MOV A,C                 ; different types: only == and != work
        CPI 'E'
        JZ .false
        CPI 'N'
        JZ .true
        LXI H,E_ORDER
        JMP ERROR
.ok:    MOV A,C
        CPI '<'
        JZ .lt
        CPI '>'
        JZ .gt
        CPI 'E'
        JZ .eq
        CPI 'N'
        JZ .ne
        CPI 'L'
        JZ .le
        MOV A,B                 ; >=
        CPI CMP_LT
        JZ .false
        JMP .true
.lt:    MOV A,B
        CPI CMP_LT
        JZ .true
        JMP .false
.gt:    MOV A,B
        CPI CMP_GT
        JZ .true
        JMP .false
.eq:    MOV A,B
        ORA A
        JZ .true
        JMP .false
.ne:    MOV A,B
        ORA A
        JNZ .true
        JMP .false
.le:    MOV A,B
        CPI CMP_GT
        JZ .false
.true:  LXI D,1
        JMP NUM_NEW
.false: LXI D,0
        JMP NUM_NEW

SUM:    CALL TERM
.loop:  LDA TOKTYPE
        CPI T_OP
        RNZ
        LDA TOKVAL
        CPI '+'
        JZ .go
        CPI '-'
        RNZ
.go:    PUSH PSW
        PUSH H
        CALL GETTOK
        CALL TERM
        XCHG                    ; DE = right
        POP H                   ; HL = left
        POP PSW
        CPI '+'
        JNZ .arith
        MVI C,CL_ADD            ; virtual operator +
        CALL VCALL
        JMP .loop
.arith: STA OPCODE
        MVI C,CL_ARITH          ; virtual operator -
        CALL VCALL
        JMP .loop

TERM:   CALL UNARY
.loop:  LDA TOKTYPE
        CPI T_OP
        RNZ
        LDA TOKVAL
        CPI '*'
        JZ .go
        CPI '/'
        JZ .go
        CPI '%'
        RNZ
.go:    PUSH PSW
        PUSH H
        CALL GETTOK
        CALL UNARY
        XCHG
        POP H
        POP PSW
        STA OPCODE
        MVI C,CL_ARITH          ; virtual operators * / %
        CALL VCALL
        JMP .loop

UNARY:  LDA TOKTYPE
        CPI T_NOT
        JZ .not
        MVI A,'-'
        CALL ISOP
        JNZ POSTFIX
        CALL GETTOK             ; -x  =>  0 - x
        CALL UNARY
        PUSH H
        LXI D,0
        CALL NUM_NEW
        POP D
        MVI A,'-'
        STA OPCODE
        MVI C,CL_ARITH
        JMP VCALL
.not:   CALL GETTOK
        CALL UNARY
        MVI C,CL_TRUTHY
        CALL VCALL
        XRI 1
        MOV E,A
        MVI D,0
        JMP NUM_NEW

; receiver.method(args...)
POSTFIX:
        CALL PRIMARY
.loop:  MVI A,'.'
        CALL ISOP
        RNZ
        PUSH H                  ; receiver
        CALL GETTOK
        LDA TOKTYPE
        CPI T_IDENT
        JNZ .badname
        POP H
        PUSH H
        LXI D,TOKBUF
        CALL FIND_METHOD        ; dynamic dispatch happens here
        PUSH H                  ; handler
        CALL GETTOK
        MVI A,'('
        CALL EXPECT_OP
        LXI H,0
        PUSH H                  ; argument count
        MVI A,')'
        CALL ISOP
        JZ .close
.arg:   CALL EXPR
        POP D
        INX D
        MOV A,E
        CPI MAXARGS+1
        JNC .toomany
        PUSH H                  ; argument
        PUSH D                  ; count
        MVI A,','
        CALL ISOP
        JNZ .close
        CALL GETTOK
        JMP .arg
.close: MVI A,')'
        CALL EXPECT_OP
        POP D                   ; E = argc
        MOV A,E
        STA ARGC
        LXI H,ARGV
        MVI D,0
        DAD D
        DAD D
.pop:   MOV A,E                 ; move stacked args into ARGV[]
        ORA A
        JZ .call
        POP B
        DCX H
        MOV M,B
        DCX H
        MOV M,C
        DCR E
        JMP .pop
.call:  POP D                   ; handler
        POP H                   ; receiver
        CALL .go
        JMP .loop
.go:    PUSH D
        RET
.badname:
        LXI H,E_METHNAME
        JMP ERROR
.toomany:
        LXI H,E_TOOMANY
        JMP ERROR

PRIMARY:
        LDA TOKTYPE
        CPI T_NUM
        JZ .num
        CPI T_STR
        JZ .str
        CPI T_IDENT
        JZ .var
        MVI A,'('
        CALL ISOP
        JNZ .bad
        CALL GETTOK
        CALL EXPR
        PUSH H
        MVI A,')'
        CALL EXPECT_OP
        POP H
        RET
.num:   LHLD TOKVAL
        XCHG
        CALL NUM_NEW
        JMP .adv
.str:   LXI H,TOKBUF
        CALL STR_FROM_CSTR
        JMP .adv
.var:   CALL VAR_READ
.adv:   PUSH H
        CALL GETTOK
        POP H
        RET
.bad:   LXI H,E_SYNTAX
        JMP ERROR
