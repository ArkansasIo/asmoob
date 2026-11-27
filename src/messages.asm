; =============================================================================
;  messages.asm  -  class names, method names and message text
; =============================================================================
        MODULE messages

; ---- class names
N_OBJECT:   DB 'Object',0
N_NUMBER:   DB 'Number',0
N_STRING:   DB 'String',0
N_CLASS:    DB 'Class',0
N_DATABASE: DB 'Database',0
N_RESULT:   DB 'ResultSet',0
N_VIDEO:    DB 'Video',0        ; also the global names of the two devices
N_PAD:      DB 'Pad',0
N_LIST:     DB 'List',0
N_SOUND:    DB 'Sound',0
N_SYSTEM:   DB 'System',0

; ---- global names published at power-on
S_DATABASE: DB 'Database',0
S_OBJECT:   DB 'Object',0

; ---- method names
S_TOSTRING:  DB 'toString',0
S_CLASSNAME: DB 'className',0
S_ISA:       DB 'isA',0
S_EQUALS:    DB 'equals',0
S_ABS:       DB 'abs',0
S_MAX:       DB 'max',0
S_MIN:       DB 'min',0
S_LENGTH:    DB 'length',0
S_UPPER:     DB 'upper',0
S_NEW:       DB 'new',0
S_NAME:      DB 'name',0
S_CONNECT:   DB 'connect',0
S_QUERY:     DB 'query',0
S_EXEC:      DB 'exec',0
S_ESCAPE:    DB 'escape',0
S_CLOSE:     DB 'close',0
S_NEXT:      DB 'next',0
S_GET:       DB 'get',0
S_GETINT:    DB 'getInt',0
S_RANDOM:    DB 'random',0
S_TILE:      DB 'tile',0
S_TEXT:      DB 'text',0
S_SPRITE:    DB 'sprite',0
S_HIDE:      DB 'hide',0
S_FRAME:     DB 'frame',0
S_CLS:       DB 'cls',0
S_PALETTE:   DB 'palette',0
S_PATTERN:   DB 'pattern',0
S_SCROLL:    DB 'scroll',0
S_ON:        DB 'on',0
S_OFF:       DB 'off',0
S_UP:        DB 'up',0
S_DOWN:      DB 'down',0
S_LEFT:      DB 'left',0
S_RIGHT:     DB 'right',0
S_A:         DB 'a',0
S_B:         DB 'b',0
S_START:     DB 'start',0
S_SELECT:    DB 'select',0
S_STATE:     DB 'state',0
S_INIT:      DB 'init',0
S_SET:       DB 'set',0
S_PUSH:      DB 'push',0
S_POP:       DB 'pop',0
S_CLEAR:     DB 'clear',0
S_INDEXOF:   DB 'indexOf',0
S_SUB:       DB 'sub',0
S_FIND:      DB 'find',0
S_CHAR:      DB 'char',0
S_CODE:      DB 'code',0
S_LOWER:     DB 'lower',0
S_TONUM:     DB 'toNumber',0
S_CHR:       DB 'chr',0
S_TONE:      DB 'tone',0
S_NOISE:     DB 'noise',0
S_PLAYING:   DB 'playing',0
M_NESTED:    DB '[...]',0
S_GAMES:     DB 'games',0
S_BOOT:      DB 'boot',0
S_HOME:      DB 'home',0
S_TERMINAL:  DB 'terminal',0
S_FRAMES:    DB 'frames',0
S_SECONDS:   DB 'seconds',0
S_VERSION:   DB 'version',0
M_SYSVER:    DB '1.0',0

; ---- console text
M_BANNER:  DB 13,10,'ObjASM-8 OScript  (8080 / Altair 8800)',13,10,0
M_PROGRAM: DB 'PROGRAM mode: running paper tape',13,10,0
M_IMMED:   DB 'IMMEDIATE mode: type statements, end with Ctrl-D',13,10,0
M_PROMPT:  DB '> ',0
M_DONE:    DB 'OK',13,10,0
M_ERROR:   DB '?ERROR in line ',0
M_COLON:   DB ': ',0
M_QUOTE:   DB " '",0

; ---- runtime errors
E_OOM:      DB 'out of memory',0
E_DIV0:     DB 'division by zero',0
E_NOMETH:   DB 'no such method',0
E_NOOP:     DB 'operator not supported for this class',0
E_ARGC:     DB 'wrong number of arguments',0
E_NOTNUM:   DB 'Number expected',0
E_NOTSTR:   DB 'String expected',0
E_UNDEF:    DB 'undefined variable',0
E_VARFULL:  DB 'too many variables',0
E_BIG:      DB 'object too large for a variable',0
E_UNTERM:   DB 'unterminated string',0
E_BADCH:    DB 'unexpected character',0
E_STRAY:    DB "'end' or 'else' without a block",0
E_NAME:     DB 'variable name expected',0
E_EXPECT:   DB 'expected',0
E_EOL:      DB 'end of line expected',0
E_END:      DB "missing 'end'",0
E_ORDER:    DB 'cannot order values of different classes',0
E_METHNAME: DB "method name expected after '.'",0
E_TOOMANY:  DB 'too many arguments',0
E_SYNTAX:   DB 'syntax error',0
E_DB:       DB 'database:',0
E_HEX:      DB 'hex digit expected',0
E_PATTERN:  DB 'pattern needs 16 or 32 hex digits',0
E_TO:       DB "'to' expected",0
E_STEP0:    DB 'step must not be 0',0
E_NOLOOP:   DB "'break' or 'continue' outside a loop",0
E_FNFULL:   DB 'too many functions',0
E_NORET:    DB "'return' outside a function",0
E_DEEP:     DB 'function calls nested too deeply',0
E_NOFUNC:   DB 'undefined function',0
E_LOCFULL:  DB 'too many local variables',0
E_INDEX:    DB 'list index out of range',0
E_ITEM:     DB 'list items must be 16 bytes or less (strings up to 12 characters)',0
E_LFULL:    DB 'list is full',0
E_LEMPTY:   DB 'list is empty',0
E_POOL:     DB 'out of list memory',0
E_LSIZE:    DB 'bad list size',0
E_CHANNEL:  DB 'sound channel must be 0, 1 or 2',0
E_NOTLIST:  DB 'List expected',0
