/* terminal.c - host terminal input for the Altair emulator */

#include "terminal.h"
#include <stdio.h>
#include <stdlib.h>

int terminal_init(terminal_t *term, int buf_size) {
    if (!term || buf_size <= 0 || buf_size > 0xFFFF) {
        return -1;
    }

    term->buffer = (uint8_t *)malloc((size_t)buf_size);
    if (!term->buffer) {
        term->buffer_size = 0;
        return -1;
    }
    term->buffer_size = (uint16_t)buf_size;
    term->buffer_len  = 0;
    term->buffer_pos  = 0;
    term->flags       = TERM_MODE_ASCII | TERM_MODE_EOF_ENABLED;
    term->eof_ignored = false;
    return 0;
}

/* Refill the buffer from stdin. Returns 0 if bytes are available, -1 at EOF. */
static int terminal_fill(terminal_t *term) {
    for (;;) {
        size_t n = fread(term->buffer, 1, term->buffer_size, stdin);
        if (n == 0) {
            if (term->flags & TERM_MODE_EOF_IGNORE) {
                clearerr(stdin);
                term->eof_ignored = true;
            }
            return -1;
        }

        /* Filter in place according to the mode flags. */
        uint16_t out = 0;
        for (size_t i = 0; i < n; i++) {
            uint8_t ch = term->buffer[i];
            if (!(term->flags & TERM_MODE_BINARY)) {
                if ((term->flags & TERM_MODE_ASCII) &&
                    ch < 0x20 && ch != '\t' && ch != '\n' && ch != '\r' && ch != 0x1A) {
                    continue;                       /* drop stray control chars */
                }
                if ((term->flags & TERM_MODE_UPCASE) && ch >= 'a' && ch <= 'z') {
                    ch = (uint8_t)(ch - 'a' + 'A');
                }
            }
            term->buffer[out++] = ch;
        }
        term->buffer_len = out;
        term->buffer_pos = 0;
        if (out > 0) return 0;                      /* else everything was filtered */
    }
}

int terminal_read(terminal_t *term, uint8_t *byte) {
    if (!term || !term->buffer || !byte) {
        return -1;
    }
    if (term->buffer_pos >= term->buffer_len && terminal_fill(term) != 0) {
        return -1;
    }
    *byte = term->buffer[term->buffer_pos++];
    return 0;
}

bool terminal_available(terminal_t *term) {
    return term && term->buffer && term->buffer_pos < term->buffer_len;
}

void terminal_flush(terminal_t *term) {
    if (!term) {
        return;
    }
    term->buffer_len  = 0;
    term->buffer_pos  = 0;
    term->eof_ignored = false;
}

void terminal_destroy(terminal_t *term) {
    if (!term) {
        return;
    }
    free(term->buffer);
    term->buffer      = NULL;
    term->buffer_size = 0;
    term->buffer_len  = 0;
    term->buffer_pos  = 0;
}

int terminal_write_byte(terminal_t *term, uint8_t byte) {
    if (!term) {
        return -1;
    }
    return fputc(byte, stdout) == EOF ? -1 : 0;
}

int terminal_read_bytes(terminal_t *term, uint8_t *buf, int count) {
    if (!term || !buf || count < 0) {
        return -1;
    }
    int read_count = 0;
    while (read_count < count && terminal_read(term, &buf[read_count]) == 0) {
        read_count++;
    }
    return read_count;
}

int terminal_position(terminal_t *term) {
    return (term && term->buffer) ? (int)term->buffer_pos : 0;
}
