; =============================================================================
;  list.asm  -  class List extends Object
;      +0 DW class   +2 DW storage block in LISTPOOL
;  block: +0 DW capacity  +2 DW length  +4 items, 16 bytes each
;
;  An item is a copy of an object of up to 16 bytes: any Number, a String of
;  up to 12 characters, another List, Video, Pad or Sound.  Copying a List
;  copies the reference, so both copies share one storage block.  Storage is
;  taken from LISTPOOL when the list is made and is not given back, so make
;  lists once, at the start of a program.
; =============================================================================
        MODULE list

ITEMSZ  EQU 16
MAXITEMS EQU 1000

LIST_CLASS:
        DW N_LIST, OBJECT_CLASS, 4
        DW LIST_TOSTR, STR_CONCAT, DEF_OPER, LIST_CMP, LIST_TRUTHY, LIST_METHODS
LIST_METHODS:
        DW S_INIT, M_LINIT
        DW S_GET, M_LGET
        DW S_SET, M_LSET
        DW S_LENGTH, M_LLEN
        DW S_PUSH, M_LPUSH
        DW S_POP, M_LPOP
        DW S_CLEAR, M_LCLEAR
        DW S_INDEXOF, M_LINDEXOF
        DW 0

; LBLOCK: HL = List -> HL = its storage block
LBLOCK: INX H
        INX H
        MOV A,M
        INX H
        MOV H,M
        MOV L,A
        RET

; LITEM: HL = block, DE = index -> HL = item address, DE = block
LITEM:  PUSH H
        XCHG
        DAD H
        DAD H
        DAD H
        DAD H                   ; index * 16
        LXI D,4
        DAD D
        POP D
        DAD D
        RET

; LCHECK: HL = block, DE = index -> error unless 0 <= index < length.  Keeps HL, DE.
LCHECK: MOV A,D
        ORA A
        JM .bad
        PUSH H
        INX H
        INX H
        MOV A,M
        INX H
        MOV H,M
        MOV L,A                 ; HL = length
        MOV A,E
        SUB L
        MOV A,D
        SBB H                   ; borrow if index < length
        POP H
        RC
.bad:   LXI H,E_INDEX
        JMP ERROR

; ITEM_COPY: HL = object, DE = item address
ITEM_COPY:
        CALL OBJ_SIZE
        MOV A,B
        ORA A
        JNZ .big
        MOV A,C
        CPI ITEMSZ+1
        JC MEMCPY
.big:   LXI H,E_ITEM
        JMP ERROR

; List.new()           empty, room for 16 items
; List.new(n)          n items, all 0
; List.new(n, room)    n items, room for more (push)
M_LINIT:
        PUSH H                  ; the instance
        LXI D,0                 ; length
        LXI B,0                 ; capacity (0 = choose)
        LDA ARGC
        ORA A
        JZ .sized
        CPI 3
        JNC ARGC_ERR
        PUSH PSW
        XRA A
        CALL ARGNUM             ; DE = length
        POP PSW
        MOV B,D
        MOV C,E                 ; capacity = length
        CPI 2
        JC .sized
        PUSH D
        MVI A,1
        CALL ARGNUM
        MOV B,D
        MOV C,E                 ; capacity as given
        POP D
.sized: MOV A,B
        ORA C
        JNZ .cap
        LXI B,16
.cap:   MOV A,D                 ; 0 <= length <= capacity <= MAXITEMS
        ORA B
        JM .bad
        MOV A,C
        SUB E
        MOV A,B
        SBB D
        JC .bad
        MOV A,C
        SUI LOW(MAXITEMS+1)
        MOV A,B
        SBI HIGH(MAXITEMS+1)
        JNC .bad
        PUSH D                  ; length
        PUSH B                  ; capacity
        MOV H,B
        MOV L,C
        DAD H
        DAD H
        DAD H
        DAD H
        INX H
        INX H
        INX H
        INX H                   ; HL = block size
        XCHG
        LHLD LPTOP
        PUSH H                  ; the block
        DAD D                   ; new top
        JC .full
        MOV A,L
        SUI LOW(LISTEND+1)
        MOV A,H
        SBI HIGH(LISTEND+1)
        JNC .full
        SHLD LPTOP
        POP H                   ; block
        POP B                   ; capacity
        POP D                   ; length
        PUSH H
        MOV M,C
        INX H
        MOV M,B
        INX H
        MOV M,E
        INX H
        MOV M,D
        INX H                   ; first item
.zero:  MOV A,D                 ; the first 'length' items are 0
        ORA E
        JZ .done
        MVI M,LOW(NUMBER_CLASS)
        INX H
        MVI M,HIGH(NUMBER_CLASS)
        INX H
        MVI M,0
        INX H
        MVI M,0
        LXI B,ITEMSZ-3
        DAD B
        DCX D
        JMP .zero
.done:  POP D                   ; block
        POP H                   ; instance
        PUSH H
        INX H
        INX H
        MOV M,E
        INX H
        MOV M,D
        POP H
        RET
.bad:   LXI H,E_LSIZE
        JMP ERROR
.full:  LXI H,E_POOL
        JMP ERROR

; list.get(i) -> the item (the object stored in the list)
M_LGET: MVI A,1
        CALL NEED_ARGS
        CALL LBLOCK
        PUSH H
        XRA A
        CALL ARGNUM
        POP H
        CALL LCHECK
        JMP LITEM

; list.set(i, value)
M_LSET: MVI A,2
        CALL NEED_ARGS
        PUSH H
        CALL LBLOCK
        PUSH H
        XRA A
        CALL ARGNUM
        POP H
        CALL LCHECK
        CALL LITEM
        XCHG                    ; DE = item
        LHLD ARGV+2
        CALL ITEM_COPY
        POP H
        RET

; list.length()
M_LLEN: XRA A
        CALL NEED_ARGS
        CALL LBLOCK
        INX H
        INX H
        MOV E,M
        INX H
        MOV D,M
        JMP NUM_NEW

; list.push(value) - adds an item at the end
M_LPUSH:
        MVI A,1
        CALL NEED_ARGS
        PUSH H
        CALL LBLOCK
        PUSH H
        MOV C,M
        INX H
        MOV B,M                 ; BC = capacity
        INX H
        MOV E,M
        INX H
        MOV D,M                 ; DE = length
        MOV A,E
        SUB C
        MOV A,D
        SBB B
        JNC .full
        POP H
        PUSH H
        CALL LITEM              ; item[length]
        XCHG
        LHLD ARGV
        CALL ITEM_COPY
        POP H
        INX H
        INX H
        MOV E,M
        INX H
        MOV D,M
        INX D
        MOV M,D
        DCX H
        MOV M,E
        POP H
        RET
.full:  LXI H,E_LFULL
        JMP ERROR

; list.pop() -> removes the last item and returns it
M_LPOP: XRA A
        CALL NEED_ARGS
        CALL LBLOCK
        PUSH H
        INX H
        INX H
        MOV E,M
        INX H
        MOV D,M
        MOV A,D
        ORA E
        JZ .empty
        DCX D
        MOV M,D
        DCX H
        MOV M,E
        POP H
        JMP LITEM               ; still intact until the next push
.empty: LXI H,E_LEMPTY
        JMP ERROR

; list.clear() - length 0
M_LCLEAR:
        XRA A
        CALL NEED_ARGS
        PUSH H
        CALL LBLOCK
        INX H
        INX H
        MVI M,0
        INX H
        MVI M,0
        POP H
        RET

; list.indexOf(value) -> first index where item equals value, or -1
M_LINDEXOF:
        MVI A,1
        CALL NEED_ARGS
        CALL LBLOCK
        INX H
        INX H
        MOV C,M
        INX H
        MOV B,M                 ; BC = length
        INX H                   ; HL = item 0
        LXI D,0
.loop:  MOV A,B
        ORA C
        JZ .none
        PUSH B
        PUSH D
        PUSH H
        XCHG
        LHLD ARGV
        XCHG                    ; HL = item, DE = value
        MVI C,CL_CMP
        CALL VCALL
        POP H
        POP D
        POP B
        ORA A
        JZ NUM_NEW              ; DE = index
        PUSH D
        LXI D,ITEMSZ
        DAD D
        POP D
        INX D
        DCX B
        JMP .loop
.none:  LXI D,-1
        JMP NUM_NEW

; "[1, 2, 3]" - a list inside a list shows as [...]
LIST_TOSTR:
        CALL LBLOCK
        INX H
        INX H
        MOV C,M
        INX H
        MOV B,M                 ; BC = length
        INX H                   ; HL = item 0
        LXI D,STRBUF
        MVI A,'['
        CALL .put
.loop:  MOV A,B
        ORA C
        JZ .end
        PUSH B
        PUSH H
        PUSH D
        PUSH H
        LXI D,LIST_CLASS
        CALL IS_CLASS
        POP H
        JZ .nested
        MVI C,CL_TOSTR
        CALL VCALL
        INX H
        INX H
        INX H
        JMP .app
.nested:
        LXI H,M_NESTED
.app:   POP D
        CALL .copy
        POP H
        POP B
        DCX B
        PUSH D
        LXI D,ITEMSZ
        DAD D
        POP D
        MOV A,B
        ORA C
        JZ .end
        MVI A,','
        CALL .put
        MVI A,' '
        CALL .put
        JMP .loop
.end:   MVI A,']'
        CALL .put
        XRA A
        STAX D
        LXI H,STRBUF
        JMP STR_FROM_CSTR
.copy:  MOV A,M
        ORA A
        RZ
        CALL .put
        INX H
        JMP .copy
; .put: A -> STRBUF at DE, unless the text is already long enough
.put:   PUSH H
        PUSH PSW
        LXI H,(0-(STRBUF+MAXSTR+2)) & 0FFFFH
        DAD D                   ; carry once DE reaches the limit
        JC .full
        POP PSW
        STAX D
        INX D
        POP H
        RET
.full:  POP PSW
        POP H
        RET

LIST_CMP:                       ; equal if both share the same storage
        PUSH H
        XCHG
        LXI D,LIST_CLASS
        CALL IS_CLASS
        XCHG                    ; DE = other
        POP H
        JNZ .na
        INX H
        INX H
        INX D
        INX D
        LDAX D
        CMP M
        JNZ .na
        INX H
        INX D
        LDAX D
        CMP M
        JNZ .na
        XRA A
        RET
.na:    MVI A,CMP_NA
        RET

LIST_TRUTHY:                    ; true when not empty
        CALL LBLOCK
        INX H
        INX H
        MOV A,M
        INX H
        ORA M
        RZ
        MVI A,1
        RET
