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
VAR_FIND:
        CALL MAKEKEY
        LXI H,0
        SHLD FREESLOT
        LXI H,VARTAB
        MVI C,NVARS
.slot:  MOV A,M
        ORA A
        JNZ .cmp
        PUSH H                  ; empty slot: remember the first one
        LHLD FREESLOT
        MOV A,H
        ORA L
        POP H
        JNZ .next
        SHLD FREESLOT
        JMP .next
.cmp:   PUSH H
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
        LHLD FREESLOT
        STC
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
        DAD D                   ; HL = object area of the slot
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
.full:  POP H
        LXI H,E_VARFULL
        JMP ERROR
.big:   POP D
        LXI H,E_BIG
        JMP ERROR
