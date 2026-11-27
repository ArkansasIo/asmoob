; =============================================================================
;  heap.asm  -  bump allocator for temporary objects
;  Every statement starts with an empty heap; values that must survive are
;  copied into variable slots (value semantics, no garbage collector needed).
; =============================================================================
        MODULE heap

; HEAP_RESET: empty the heap down to the current floor (HEAPBASE).  Top level
; uses the whole heap; a function call raises the floor so the caller's
; temporaries survive the function's statements.
HEAP_RESET:
        LHLD HEAPBASE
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
