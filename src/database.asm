; =============================================================================
;  database.asm  -  class Database and class ResultSet (both extend Object)
;  The 8080 talks to MySQL through 88-2SIO port B, one text line per request
;  (protocol in emu/dbbridge.c).  One connection and one open result set at a
;  time - the database keeps the rows, the 8080 fetches one column at a time.
; =============================================================================
        MODULE database

DATABASE_CLASS:
        DW N_DATABASE, OBJECT_CLASS, 2
        DW DEF_TOSTR, DEF_OPER, DEF_OPER, DEF_CMP, DEF_TRUTHY, DB_METHODS
DB_METHODS:
        DW S_CONNECT, M_CONNECT
        DW S_QUERY, M_QUERY
        DW S_EXEC, M_EXEC
        DW S_ESCAPE, M_ESCAPE
        DW S_CLOSE, M_DBCLOSE
        DW 0

RESULT_CLASS:
        DW N_RESULT, OBJECT_CLASS, 2
        DW DEF_TOSTR, DEF_OPER, DEF_OPER, DEF_CMP, DEF_TRUTHY, RS_METHODS
RS_METHODS:
        DW S_NEXT, M_NEXT
        DW S_GET, M_GET
        DW S_GETINT, M_GETINT
        DW S_CLOSE, M_RSCLOSE
        DW 0

; LINK_CMD: A = command letter.  Sends "<A> arg1<TAB>arg2...\n" built from
; ARGV (each argument's toString), waits for the reply.
; -> HL = reply payload; "ER ..." replies become runtime errors.
LINK_CMD:
        CALL LINK_PUTC
        LDA ARGC
        ORA A
        JZ .send
        STA LINKN
        MVI A,' '
        CALL LINK_PUTC
        LXI H,ARGV
.arg:   MOV E,M
        INX H
        MOV D,M
        INX H
        PUSH H
        XCHG
        MVI C,CL_TOSTR
        CALL VCALL
        INX H
        INX H
        INX H
        CALL LINK_PUTS
        POP H
        LDA LINKN
        DCR A
        STA LINKN
        JZ .send
        MVI A,9
        CALL LINK_PUTC
        JMP .arg
.send:  MVI A,10
        CALL LINK_PUTC
        CALL LINK_GETLINE
        MOV A,M
        CPI 'E'
        JZ .err
        INX H
        INX H
        INX H                   ; skip "OK "
        RET
.err:   LXI D,DBBUF+3
        LXI H,E_DB
        JMP ERROR_D

RET_TRUE:
        LXI D,1
        JMP NUM_NEW

; ------------------------------------------------------------- Database --
M_CONNECT:                      ; db.connect(host, user, password, database)
        MVI A,4
        CALL NEED_ARGS
        MVI A,'O'
        CALL LINK_CMD
        JMP RET_TRUE

M_QUERY:                        ; db.query(sql) -> ResultSet
        MVI A,1
        CALL NEED_ARGS
        MVI A,'Q'
        CALL LINK_CMD
        LXI B,2
        CALL ALLOC
        MVI M,LOW(RESULT_CLASS)
        INX H
        MVI M,HIGH(RESULT_CLASS)
        DCX H
        RET

M_EXEC:                         ; db.exec(sql) -> affected rows
        MVI A,1
        CALL NEED_ARGS
        MVI A,'X'
        CALL LINK_CMD
        CALL ATOI
        JMP NUM_NEW

M_ESCAPE:                       ; db.escape(text) -> SQL-safe text
        MVI A,1
        CALL NEED_ARGS
        MVI A,'S'
        CALL LINK_CMD
        JMP STR_FROM_CSTR

M_DBCLOSE:
        XRA A
        CALL NEED_ARGS
        MVI A,'Z'
        CALL LINK_CMD
        JMP RET_TRUE

; ------------------------------------------------------------ ResultSet --
M_NEXT:                         ; rs.next() -> 1 while there is a row
        XRA A
        CALL NEED_ARGS
        MVI A,'N'
        CALL LINK_CMD
        CALL ATOI
        JMP NUM_NEW

M_GET:                          ; rs.get(index or "name") -> String
        MVI A,1
        CALL NEED_ARGS
        MVI A,'G'
        CALL LINK_CMD
        JMP STR_FROM_CSTR

M_GETINT:                       ; rs.getInt(index or "name") -> Number
        MVI A,1
        CALL NEED_ARGS
        MVI A,'G'
        CALL LINK_CMD
        CALL ATOI
        JMP NUM_NEW

M_RSCLOSE:
        XRA A
        CALL NEED_ARGS
        MVI A,'F'
        CALL LINK_CMD
        JMP RET_TRUE
