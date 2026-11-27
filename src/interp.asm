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
        CALL CTX_RESET          ; top level: no function call or loop active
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

; CTX_RESET: no calls, no loops, no locals, heap floor at the bottom
CTX_RESET:
        XRA A
        STA DEPTH
        STA LOCCNT
        LXI H,0
        SHLD LOOPSP
        SHLD RETSP
        LXI H,HEAP
        SHLD HEAPBASE
        LXI H,LOCALS
        SHLD LOCBASE
        SHLD LOCTOP
        RET

; ------------------------------------------------------------ statements --
STMT:   CALL HEAP_RESET
        LDA STMTS               ; statement counter on the output LEDs
        INR A
        STA STMTS
        OUT LEDS
        LDA TOKTYPE
        CPI T_NL
        JZ GETTOK
        CPI T_IDENT
        JZ .ident
        CPI T_IF
        JZ .if
        CPI T_LET
        JZ .let
        CPI T_WHILE
        JZ .while
        CPI T_PRINT
        JZ .print
        CPI T_FOR
        JZ .for
        CPI T_RETURN
        JZ .return
        CPI T_BREAK
        JZ .break
        CPI T_CONT
        JZ .cont
        CPI T_DEF
        JZ .def
        CPI T_END
        JZ .stray
        CPI T_ELSE
        JZ .stray
        CPI T_ELIF
        JZ .stray
        JMP .expr

.ident: CALL SAVENAME           ; NAME '=' ... is an assignment
        LHLD TOKSTART
        SHLD SAVEPOS
        CALL GETTOK
        MVI A,'='
        CALL ISOP
        JNZ .notasg
        XRA A
        STA LETFLAG
        JMP .assign
.notasg:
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
        MVI A,1                 ; 'let' inside a function makes a local
        STA LETFLAG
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

; if / elif / else / end
.if:    CALL GETTOK
.cond:  CALL EXPR
        MVI C,CL_TRUTHY
        CALL VCALL
        PUSH PSW
        CALL EXPECT_EOL
        POP PSW
        ORA A
        JZ .ifno
        CALL BLOCK
.ifrest:
        LDA TOKTYPE             ; branch taken: skip the remaining ones
        CPI T_ELSE
        JZ .ifskip
        CPI T_ELIF
        JNZ EXPECT_END
.ifskip:
        CALL GETTOK
        CALL SKIP_BLOCK
        JMP .ifrest
.ifno:  CALL SKIP_BLOCK
        LDA TOKTYPE
        CPI T_ELIF
        JZ .elif
        CPI T_ELSE
        JNZ EXPECT_END
        CALL GETTOK
        CALL BLOCK
        JMP EXPECT_END
.elif:  CALL GETTOK
        JMP .cond

; Loops keep a frame on the 8080 stack; LOOPSP points at it:
;   +0 continue handler  +2 break handler  +4 enclosing LOOPSP  +6 ... loop data
; 'break' and 'continue' reset SP to the frame and jump to a handler, which
; also discards whatever nested statements had on the stack.

; while cond / end            loop data: +6 condition position
.while: CALL GETTOK
        LHLD TOKSTART
        PUSH H
        LHLD LOOPSP
        PUSH H
        LXI H,.wbrk
        PUSH H
        LXI H,.wnext
        PUSH H
        LXI H,0
        DAD SP
        SHLD LOOPSP
.wnext: CALL HEAP_RESET
        LXI H,6
        CALL FRAMEW
        SHLD TXTPTR
        CALL GETTOK
        CALL EXPR
        MVI C,CL_TRUTHY
        CALL VCALL
        PUSH PSW
        CALL EXPECT_EOL
        POP PSW
        ORA A
        JZ .wskip
        CALL BLOCK
        CALL EXPECT_END
        JMP .wnext
.wbrk:  LXI H,6                 ; rewind to the condition, then skip it all
        CALL FRAMEW
        SHLD TXTPTR
        CALL GETTOK
.wskip: CALL SKIP_BLOCK
        POP H
        POP H
        POP H
        SHLD LOOPSP
        POP H
        JMP EXPECT_END

; for v = a to b [step s] / end
;   loop data: +6 body position  +8 step  +10 limit  +12 variable position
.for:   CALL GETTOK
        LDA TOKTYPE
        CPI T_IDENT
        JNZ .badname
        CALL SAVENAME
        LHLD NAMEPOS
        PUSH H
        CALL GETTOK
        MVI A,'='
        CALL EXPECT_OP
        CALL EXPR
        CALL NUM_VAL
        MVI A,1
        STA LETFLAG
        CALL VAR_ASSIGN
        LDA TOKTYPE
        CPI T_TO
        JNZ .noto
        CALL GETTOK
        CALL EXPR
        CALL NUM_VAL
        PUSH D                  ; limit
        LXI D,1
        LDA TOKTYPE
        CPI T_STEP
        JNZ .fstep
        CALL GETTOK
        CALL EXPR
        CALL NUM_VAL
        MOV A,D
        ORA E
        JZ .step0
.fstep: PUSH D                  ; step
        CALL EXPECT_EOL
        LHLD TOKSTART
        PUSH H                  ; body
        LHLD LOOPSP
        PUSH H
        LXI H,.fexit
        PUSH H
        LXI H,.fnext
        PUSH H
        LXI H,0
        DAD SP
        SHLD LOOPSP
        JMP .fcheck
.fnext: CALL HEAP_RESET         ; continue / end of body: v = v + step
        CALL .fvar
        CALL NUM_VAL
        LXI H,8
        CALL FRAMEW
        DAD D
        XCHG
        CALL NUM_NEW
        MVI A,1
        STA LETFLAG
        CALL VAR_ASSIGN
.fcheck:
        CALL HEAP_RESET
        CALL .fvar
        CALL NUM_VAL            ; DE = v
        PUSH D
        LXI H,10+2
        CALL FRAMEW
        XCHG                    ; DE = limit
        LXI H,9+2
        DAD SP
        MOV A,M                 ; sign of step
        POP H                   ; HL = v
        ORA A
        JM .fdown
        CALL CMPS
        CPI CMP_GT
        JZ .fexit
        JMP .fbody
.fdown: CALL CMPS
        CPI CMP_LT
        JZ .fexit
.fbody: LXI H,6
        CALL FRAMEW
        SHLD TXTPTR
        CALL GETTOK
        CALL BLOCK
        CALL EXPECT_END
        JMP .fnext
.fexit: LXI H,6                 ; finished or 'break': skip the body
        CALL FRAMEW
        SHLD TXTPTR
        CALL GETTOK
        CALL SKIP_BLOCK
        POP H
        POP H
        POP H
        SHLD LOOPSP
        POP H
        POP H
        POP H
        POP H
        JMP EXPECT_END
; .fvar: re-read the loop variable; also sets NAMEPOS for VAR_ASSIGN
.fvar:  LXI H,12+2
        CALL FRAMEW
        SHLD TXTPTR
        CALL GETTOK
        CALL SAVENAME
        JMP VAR_READ
.noto:  LXI H,E_TO
        JMP ERROR
.step0: LXI H,E_STEP0
        JMP ERROR

.break: LXI B,2
        JMP .lj
.cont:  LXI B,0
.lj:    LHLD LOOPSP
        MOV A,H
        ORA L
        JZ .noloop
        SPHL                    ; drop everything nested inside the loop
        DAD B
        MOV A,M
        INX H
        MOV H,M
        MOV L,A
        PCHL
.noloop:
        LXI H,E_NOLOOP
        JMP ERROR

; def name(params) / end  - records where the function starts, skips the body
.def:   CALL GETTOK
        LDA TOKTYPE
        CPI T_IDENT
        JNZ .badname
        LXI D,TOKBUF
        CALL MAKEKEY
        CALL FN_LOOK
        JNC .dhave
        LDA FUNCNT
        CPI NFUNCS
        JNC .dfull
        INR A
        STA FUNCNT
        CALL FN_ENTRY           ; HL = entry number A-1
.dhave: LXI D,NAMEKEY
        MVI B,NAMELEN
.dkey:  LDAX D
        MOV M,A
        INX H
        INX D
        DCR B
        JNZ .dkey
        XCHG
        LHLD TXTPTR             ; just after the name
        XCHG
        MOV M,E
        INX H
        MOV M,D
        CALL GETTOK
        MVI A,'('
        CALL EXPECT_OP
        CALL SKIP_BLOCK
        JMP EXPECT_END
.dfull: LXI H,E_FNFULL
        JMP ERROR

.return:
        LDA DEPTH
        ORA A
        JZ .noret
        CALL GETTOK
        LDA TOKTYPE
        CPI T_NL
        JZ .ret0
        CPI T_EOF
        JZ .ret0
        CALL EXPR
        JMP FUNC_RET
.ret0:  LXI D,0
        CALL NUM_NEW
        JMP FUNC_RET
.noret: LXI H,E_NORET
        JMP ERROR

.stray: LXI H,E_STRAY
        JMP ERROR
.badname:
        LXI H,E_NAME
        JMP ERROR

; FRAMEW: HL = offset -> HL = the word at SP + offset (as seen by the caller)
FRAMEW: INX H
        INX H                   ; skip FRAMEW's own return address
        DAD SP
        MOV A,M
        INX H
        MOV H,M
        MOV L,A
        RET

; SAVENAME: copy TOKBUF into NAMEBUF, remember where the name is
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

; BLOCK: run statements up to 'end', 'else', 'elif' or end of text
BLOCK:  LDA TOKTYPE
        CPI T_END
        RZ
        CPI T_ELSE
        RZ
        CPI T_ELIF
        RZ
        CPI T_EOF
        RZ
        CALL STMT
        JMP BLOCK

; SKIP_BLOCK: pass over a block to its matching 'else' / 'elif' / 'end'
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
        CPI T_FOR
        JZ .open
        CPI T_DEF
        JZ .open
        CPI T_END
        JZ .close
        CPI T_ELSE
        JZ .mid
        CPI T_ELIF
        JNZ .next
.mid:   LDA SKIPD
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

; ------------------------------------------------------------- functions --
; FN_ENTRY: A = entry number + 1 -> HL = function table entry A-1
FN_ENTRY:
        LXI H,FUNTAB-FNSIZE
        LXI D,FNSIZE
.add:   DAD D
        DCR A
        JNZ .add
        RET

; FN_LOOK: NAMEKEY -> HL = function table entry, carry clear; carry if missing
FN_LOOK:
        LDA FUNCNT
        ORA A
        STC
        RZ
        MOV C,A
        LXI H,FUNTAB
.ent:   PUSH H
        LXI D,NAMEKEY
        MVI B,NAMELEN
.ch:    LDAX D
        CMP M
        JNZ .diff
        INX H
        INX D
        DCR B
        JNZ .ch
        POP H
        ORA A
        RET
.diff:  POP H
        LXI D,FNSIZE
        DAD D
        DCR C
        JNZ .ent
        STC
        RET

; CALL_FUNC: the current token is a function name followed by '('.
; A call frame on the 8080 stack saves the caller's context; RETSP points
; at it so 'return' can unwind from any depth of nested blocks.
;   +0 RETSP  +2 NAMEPOS  +4 LOOPSP  +6 LOCCNT/LETFLAG  +8 LOCBASE
;   +10 HEAPBASE  +12 where the caller continues
; The function's statements reset the heap only down to HEAPBASE, so the
; caller's half-evaluated expression survives.
CALL_FUNC:
        LXI D,TOKBUF
        CALL MAKEKEY
        CALL FN_LOOK
        JC .undef
        LXI D,NAMELEN
        DAD D
        MOV E,M
        INX H
        MOV D,M
        PUSH D                  ; where the definition's '(' is
        CALL GETTOK
        MVI A,'('
        CALL EXPECT_OP
        CALL ARGLIST
        POP D
        LDA DEPTH
        CPI MAXDEPTH
        JNC .deep
        INR A
        STA DEPTH
        LHLD TOKSTART
        PUSH H
        LHLD HEAPBASE
        PUSH H
        LHLD LOCBASE
        PUSH H
        LDA LOCCNT
        MOV H,A
        LDA LETFLAG
        MOV L,A
        PUSH H
        LHLD LOOPSP
        PUSH H
        LHLD NAMEPOS
        PUSH H
        LHLD RETSP
        PUSH H
        LXI H,0
        SHLD LOOPSP             ; no loop to break out of yet
        DAD SP
        SHLD RETSP
        LHLD HEAPTOP
        SHLD HEAPBASE
        LHLD LOCTOP
        SHLD LOCBASE
        XRA A
        STA LOCCNT
        XCHG                    ; bind the parameters
        SHLD TXTPTR
        CALL GETTOK
        MVI A,'('
        CALL EXPECT_OP
        XRA A
        STA PARAMN
        MVI A,')'
        CALL ISOP
        JZ .pend
.param: LDA TOKTYPE
        CPI T_IDENT
        JNZ .pbad
        LDA ARGC
        MOV B,A
        LDA PARAMN
        CMP B
        JNC .pargc
        LXI D,TOKBUF
        CALL MAKEKEY
        CALL LOC_NEW
        LXI D,NAMELEN
        DAD D
        XCHG                    ; DE = the local's object area
        LDA PARAMN
        ADD A
        MOV C,A
        MVI B,0
        LXI H,ARGV
        DAD B
        MOV A,M
        INX H
        MOV H,M
        MOV L,A                 ; HL = the argument
        CALL OBJ_COPY
        LDA PARAMN
        INR A
        STA PARAMN
        CALL GETTOK
        MVI A,','
        CALL ISOP
        JNZ .pend
        CALL GETTOK
        JMP .param
.pend:  MVI A,')'
        CALL EXPECT_OP
        LDA ARGC
        MOV B,A
        LDA PARAMN
        CMP B
        JNZ .pargc
        CALL EXPECT_EOL
        CALL BLOCK
        LDA TOKTYPE
        CPI T_END
        JNZ .noend
        LXI D,0                 ; ran off the end: result 0
        CALL NUM_NEW
        JMP FUNC_RET
.noend: LXI H,E_END
        JMP ERROR
.pargc: LXI H,E_ARGC
        JMP ERROR
.pbad:  LXI H,E_NAME
        JMP ERROR
.deep:  LXI H,E_DEEP
        JMP ERROR
.undef: LXI H,E_NOFUNC
        LXI D,TOKBUF
        JMP ERROR_D

; FUNC_RET: HL = result.  Unwinds to the call frame, restores the caller,
; and leaves a copy of the result on the caller's heap.
FUNC_RET:
        CALL OBJ_SIZE           ; BC = size
        PUSH B
        LXI D,RETBUF
        CALL MEMCPY
        POP H
        SHLD RETLEN
        LHLD RETSP
        SPHL
        LHLD HEAPBASE           ; drop the function's heap ...
        SHLD HEAPTOP
        LHLD LOCBASE            ; ... and its locals
        SHLD LOCTOP
        POP H
        SHLD RETSP
        POP H
        SHLD NAMEPOS
        POP H
        SHLD LOOPSP
        POP H
        MOV A,H
        STA LOCCNT
        MOV A,L
        STA LETFLAG
        POP H
        SHLD LOCBASE
        POP H
        SHLD HEAPBASE
        POP H
        SHLD TXTPTR
        LDA DEPTH
        DCR A
        STA DEPTH
        LHLD RETLEN
        MOV B,H
        MOV C,L
        CALL ALLOC
        PUSH H
        XCHG
        LXI H,RETBUF
        CALL MEMCPY
        CALL GETTOK             ; the caller's next token
        POP H
        RET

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
        JZ .and
        CPI T_OR
        RNZ
        MVI C,CL_TRUTHY         ; a or b: b is not evaluated when a is true
        CALL VCALL
        ORA A
        JNZ .skip
        JMP .right
.and:   MVI C,CL_TRUTHY         ; a and b: b is not evaluated when a is false
        CALL VCALL
        ORA A
        JZ .skip
.right: CALL GETTOK
        CALL COMPARE
        MVI C,CL_TRUTHY
        CALL VCALL
        JMP .make
.skip:  PUSH PSW                ; A = the result (0 or 1)
        CALL GETTOK
        CALL SKIP_OPERAND
        POP PSW
.make:  ANI 1
        MOV E,A
        MVI D,0
        CALL NUM_NEW
        JMP .loop

; SKIP_OPERAND: pass over one operand of 'and' / 'or' without evaluating it
SKIP_OPERAND:
        XRA A
        STA PDEPTH
.loop:  LDA TOKTYPE
        CPI T_NL
        RZ
        CPI T_EOF
        RZ
        CPI T_TO
        RZ
        CPI T_STEP
        RZ
        CPI T_AND
        JZ .lvl
        CPI T_OR
        JZ .lvl
        CPI T_OP
        JNZ .next
        LDA TOKVAL
        CPI '('
        JZ .open
        CPI ')'
        JZ .close
        CPI ','
        JNZ .next
.lvl:   LDA PDEPTH
        ORA A
        RZ
        JMP .next
.open:  LDA PDEPTH
        INR A
        STA PDEPTH
        JMP .next
.close: LDA PDEPTH
        ORA A
        RZ
        DCR A
        STA PDEPTH
.next:  CALL GETTOK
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
        CALL ARGLIST
        POP D                   ; handler
        POP H                   ; receiver
        CALL .go
        JMP .loop
.go:    PUSH D
        RET
.badname:
        LXI H,E_METHNAME
        JMP ERROR

; ARGLIST: after '(' - evaluates "expr, expr ... )" into ARGC / ARGV.
; The arguments wait on the stack while later ones are evaluated (they may
; contain calls of their own) and move into ARGV at the end.
ARGLIST:
        LXI H,0
        PUSH H                  ; count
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
.pop:   MOV A,E
        ORA A
        RZ
        POP B
        DCX H
        MOV M,B
        DCX H
        MOV M,C
        DCR E
        JMP .pop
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
.var:   LHLD TXTPTR
        MOV A,M
        CPI '('                 ; name( ... ) is a function call
        JZ CALL_FUNC
        CALL VAR_READ
.adv:   PUSH H
        CALL GETTOK
        POP H
        RET
.bad:   LXI H,E_SYNTAX
        JMP ERROR
