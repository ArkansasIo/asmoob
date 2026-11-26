/* tape.c - paper tape reader (ports 06H/07H)
 *   status bit 0 = byte ready under the read head
 *   status bit 1 = end of tape (or no tape mounted)
 */
#include <stdio.h>
#include "machine.h"

static FILE *tape;
static int next_byte = EOF;

int tape_mount(const char *path) {
    tape = fopen(path, "rb");
    if (!tape) return -1;
    next_byte = fgetc(tape);
    return 0;
}

uint8_t tape_status(void) {
    return next_byte == EOF ? 0x02 : 0x01;
}

uint8_t tape_read(void) {
    if (next_byte == EOF) return 0x1A;   /* CP/M-style EOF filler */
    uint8_t v = (uint8_t)next_byte;
    next_byte = fgetc(tape);
    return v;
}
