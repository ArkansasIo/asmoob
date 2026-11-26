; =============================================================================
;  heap.asm  -  bump allocator for temporary objects
;  Every statement starts with an empty heap; values that must survive are
;  copied into variable slots (value semantics, no garbage collector needed).
; =============================================================================
        MODULE heap

HEAP_RESET:
        LXI H,HEAP
        SHLD HEAPTOP
        RET

; ALLOC: BC = bytes -> HL = block.  Preserves DE.
ALLOC:  LHLD HEAPTOP
        PUSH H
        DAD B
        MOV A,H
        CPI HIGH(HEAPEND)
        JNC .full
        SHLD HEAPTOP
        POP H
        RET
.full:  LXI H,E_OOM
        JMP ERROR
