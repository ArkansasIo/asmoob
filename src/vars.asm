; =============================================================================
;  vars.asm  -  variable table: 32 slots of  name[8] + object copy[124]
;  Assignment copies the whole object into the slot (value semantics).
; =============================================================================
        MODULE vars

VAR_INIT:
        LXI H,VARTAB
        LXI B,NVARS*VARSIZE
.loop:  MVI M,0
        INX H
        DCX B
        MOV A,B
        ORA C
        JNZ .loop
        RET

; MAKEKEY: DE -> name; build the zero-padded 8-byte key in NAMEKEY
MAKEKEY:
        LXI H,NAMEKEY
        MVI B,NAMELEN
.copy:  LDAX D
        ORA A
        JZ .pad
        MOV M,A
        INX H
        INX D
        DCR B
        JNZ .copy
        RET
.pad:   MVI M,0
        INX H
        DCR B
        JNZ .pad
        RET

; VAR_FIND: DE -> name.  Found: HL = slot, carry clear.
;           Missing: carry set, HL = first free slot (0 if table full).
; Slots are filled in order and never freed, so the used slots are
; contiguous: the first empty slot ends the search.
VAR_FIND:
        CALL MAKEKEY
        LXI H,VARTAB
        MVI C,NVARS
.slot:  MOV A,M
        ORA A
        JZ .free                ; first empty slot: name is not defined
        LDA NAMEKEY
        CMP M
        JNZ .next               ; quick reject on the first character
        PUSH H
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
        ORA A                   ; carry clear = found
        RET
.diff:  POP H
.next:  LXI D,VARSIZE
        DAD D
        DCR C
        JNZ .slot
        LXI H,0                 ; table full
.free:  STC
        RET

; VAR_GET: DE -> name -> HL = the stored object
VAR_GET:
        PUSH D
        CALL VAR_FIND
        POP D
        JC .undef
        LXI B,NAMELEN
        DAD B
        RET
.undef: LXI H,E_UNDEF
        JMP ERROR_D

; VAR_SET: DE -> name, HL = object.  Creates the variable if needed.
VAR_SET:
        PUSH H
        CALL VAR_SLOT
        JMP VAR_STORE

; VAR_SLOT: DE -> name -> HL = object area of its slot (created if needed)
VAR_SLOT:
        CALL VAR_FIND
        JNC .have
        MOV A,H
        ORA L
        JZ .full
        PUSH H
        LXI D,NAMEKEY
        MVI B,NAMELEN
.key:   LDAX D
        MOV M,A
        INX H
        INX D
        DCR B
        JNZ .key
        POP H
.have:  LXI D,NAMELEN
        DAD D
        RET
.full:  LXI H,E_VARFULL
        JMP ERROR

; VAR_STORE: HL = slot object area, [SP] = object (taken off the stack).
; Copies the object into the slot and returns to the caller's caller.
VAR_STORE:
        XTHL                    ; HL = object, [SP] = destination
        CALL OBJ_SIZE
        MOV A,C
        CPI OBJMAX+1
        JNC .big
        POP D
.copy:  MOV A,M
        STAX D
        INX H
        INX D
        DCX B
        MOV A,B
        ORA C
        JNZ .copy
        RET
.big:   POP D
        LXI H,E_BIG
        JMP ERROR

; ---------------------------------------------------- variable cache ----
; The interpreter re-reads its program text, so the same variable name at
; the same text position is looked up again and again.  Slots never move,
; so VCACHE maps a name's text position to its slot: 256 entries of
; DW position, DW object pointer, indexed by the position's low byte.
; RUN_PROGRAM clears it whenever new program text starts.

; VC_CLEAR: empty the cache
VC_CLEAR:
        LXI H,VCACHE
        LXI B,VCSIZE
.loop:  MVI M,0
        INX H
        DCX B
        MOV A,B
        ORA C
        JNZ .loop
        RET

; VC_ENTRY: HL = text position -> HL = its cache entry, DE = position,
;           BC = cached object pointer; Z set if the entry is a hit
VC_ENTRY:
        XCHG
        MOV L,E
        MVI H,0
        DAD H
        DAD H
        LXI B,VCACHE
        DAD B
        MOV C,M
        INX H
        MOV B,M
        DCX H
        MOV A,C
        CMP E
        RNZ
        MOV A,B
        CMP D
        RNZ
        INX H
        INX H
        MOV C,M
        INX H
        MOV B,M
        DCX H                   ; DCX leaves the Z flag alone
        DCX H
        DCX H
        RET

; VC_STORE: HL = cache entry, DE = position, BC = object pointer
VC_STORE:
        MOV M,E
        INX H
        MOV M,D
        INX H
        MOV M,C
        INX H
        MOV M,B
        RET

; VAR_READ: TOKBUF = name at TOKSTART -> HL = the stored object.
; Inside a function the locals come first; the cache is for top level only
; (the same text inside a function means a different local on every call).
VAR_READ:
        LDA DEPTH
        ORA A
        JNZ .local
        LHLD TOKSTART
        CALL VC_ENTRY
        JNZ .miss
        MOV H,B
        MOV L,C
        RET
.miss:  PUSH H
        PUSH D
        LXI D,TOKBUF
        CALL VAR_GET
        MOV B,H
        MOV C,L
        POP D
        POP H
        PUSH B
        CALL VC_STORE
        POP H
        RET
.local: LXI D,TOKBUF
        CALL MAKEKEY
        CALL LOC_FIND
        JC .global
        LXI D,NAMELEN
        DAD D
        RET
.global:
        LXI D,TOKBUF
        JMP VAR_GET

; VAR_ASSIGN: HL = object -> stored in the variable whose name begins at
; text position NAMEPOS.  Creates the variable if needed.  Inside a function
; 'let' (LETFLAG = 1) makes a local; a plain assignment updates a local or,
; failing that, an existing global, and otherwise makes a local.
VAR_ASSIGN:
        PUSH H
        LDA DEPTH
        ORA A
        JNZ .local
        LHLD NAMEPOS
        CALL VC_ENTRY
        JNZ .miss
        MOV H,B
        MOV L,C
        JMP VAR_STORE
.local: CALL NAME_FROM_POS
        LXI D,NAMEBUF
        CALL MAKEKEY
        CALL LOC_FIND
        JNC .have
        LDA LETFLAG
        ORA A
        JNZ .new
        LXI D,NAMEBUF
        CALL VAR_FIND
        JNC .have
.new:   CALL LOC_NEW
.have:  LXI D,NAMELEN
        DAD D
        JMP VAR_STORE
.miss:  PUSH H
        PUSH D
        CALL NAME_FROM_POS      ; a function call may have reused NAMEBUF
        LXI D,NAMEBUF
        CALL VAR_SLOT
        MOV B,H
        MOV C,L
        POP D
        POP H
        CALL VC_STORE
        MOV H,B
        MOV L,C
        JMP VAR_STORE

; NAME_FROM_POS: copy the identifier at text position NAMEPOS into NAMEBUF
NAME_FROM_POS:
        LHLD NAMEPOS
        LXI D,NAMEBUF
        MVI B,HIGH(CCLASS)
.ch:    MOV C,M
        LDAX B
        RRC                     ; CC_IDENT -> carry
        JNC .end
        MOV A,E
        CPI LOW(NAMEBUF)+15
        JNC .skip
        MOV A,C
        STAX D
        INX D
.skip:  INX H
        JMP .ch
.end:   XRA A
        STAX D
        RET

; ------------------------------------------------------------ locals ----
; Function parameters and locals live in LOCALS, in slots like the globals.
; The current function owns LOCCNT slots starting at LOCBASE; LOCTOP is the
; first free slot.

; LOC_FIND: NAMEKEY -> carry clear and HL = local slot, or carry set
LOC_FIND:
        LDA LOCCNT
        ORA A
        STC
        RZ
        MOV C,A
        LHLD LOCBASE
.slot:  LDA NAMEKEY
        CMP M
        JNZ .next
        PUSH H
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
.next:  LXI D,VARSIZE
        DAD D
        DCR C
        JNZ .slot
        STC
        RET

; LOC_NEW: NAMEKEY -> HL = a new local slot of the current function
LOC_NEW:
        LHLD LOCTOP
        LXI D,VARSIZE
        DAD D                   ; HL = new top
        MOV A,H
        CPI HIGH(LOCEND)
        JC .ok
        JNZ .full
        MOV A,L
        ORA A
        JNZ .full
.ok:    XCHG
        LHLD LOCTOP
        XCHG
        SHLD LOCTOP
        XCHG                    ; HL = the slot
        LDA LOCCNT
        INR A
        STA LOCCNT
        PUSH H
        LXI D,NAMEKEY
        MVI B,NAMELEN
.key:   LDAX D
        MOV M,A
        INX H
        INX D
        DCR B
        JNZ .key
        POP H
        RET
.full:  LXI H,E_LOCFULL
        JMP ERROR

; MEMCPY: HL = source, DE = destination, BC = count (> 0).  -> HL, DE past the end
MEMCPY: MOV A,M
        STAX D
        INX H
        INX D
        DCX B
        MOV A,B
        ORA C
        JNZ MEMCPY
        RET

; OBJ_COPY: HL = object, DE = destination (a variable's object area)
OBJ_COPY:
        CALL OBJ_SIZE
        MOV A,C
        CPI OBJMAX+1
        JC MEMCPY
        LXI H,E_BIG
        JMP ERROR
