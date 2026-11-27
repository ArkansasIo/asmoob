; =============================================================================
;  classobj.asm  -  class Class extends Object
;  Classes are objects too:  let db = Database.new()
;      +0 DW CLASS_CLASS   +2 DW target class descriptor
; =============================================================================
        MODULE classobj

CLASS_CLASS:
        DW N_CLASS, OBJECT_CLASS, 4
        DW M_NAME, DEF_OPER, DEF_OPER, DEF_CMP, DEF_TRUTHY, CLS_METHODS
CLS_METHODS:
        DW S_NEW, M_NEW
        DW S_NAME, M_NAME
        DW 0

; Klass.new(args) - allocate an instance of the target class; if the class
; has an 'init' method, it receives the arguments (a constructor)
M_NEW:  INX H
        INX H
        MOV E,M
        INX H
        MOV D,M                 ; DE = target class
        PUSH D
        XCHG
        LXI B,CL_SIZE
        DAD B
        MOV C,M
        INX H
        MOV B,M                 ; BC = instance size
        CALL ALLOC
        POP D
        MOV M,E
        INX H
        MOV M,D
        DCX H                   ; HL = the new instance
        PUSH H
        XCHG                    ; HL = its class
        LXI D,S_INIT
        CALL FIND_IN_CLASS      ; a constructor?
        JC .plain
        XCHG                    ; DE = init
        POP H
        PUSH D
        RET                     ; init(args...) returns the instance
.plain: POP H
        XRA A
        JMP NEED_ARGS           ; no constructor: Klass.new() takes no arguments

; Klass.name() / toString()
M_NAME: INX H
        INX H
        CALL CLASS_OF           ; HL = target class
        CALL CLASS_OF           ; HL = its name
        JMP STR_FROM_CSTR

; REG_CLASSES: publish the class objects as global variables
REG_CLASSES:
        LXI H,N_LIST
        LXI D,LIST_CLASS
        CALL .one
        LXI H,S_DATABASE
        LXI D,DATABASE_CLASS
        CALL .one
        LXI H,S_OBJECT
        LXI D,OBJECT_CLASS
.one:   PUSH H
        PUSH D
        CALL HEAP_RESET
        LXI B,4
        CALL ALLOC
        POP D
        PUSH H
        MVI M,LOW(CLASS_CLASS)
        INX H
        MVI M,HIGH(CLASS_CLASS)
        INX H
        MOV M,E
        INX H
        MOV M,D
        POP H
        POP D                   ; name
        JMP VAR_SET
