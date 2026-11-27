/* terminal.h - host terminal input for the Altair emulator
 *
 * A small buffered reader over the host's stdin, used by the paper tape
 * reader when no tape file is mounted.
 */
#ifndef TERMINAL_H
#define TERMINAL_H

#include <stdint.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Terminal configuration flags */
#define TERM_MODE_ASCII       0x01  /* drop control chars other than TAB/LF/CR */
#define TERM_MODE_BINARY      0x02  /* pass every byte through unchanged       */
#define TERM_MODE_RAW         0x04  /* raw terminal mode (reserved)            */
#define TERM_MODE_EOF_ENABLED 0x08  /* report end of input to the caller       */
#define TERM_MODE_EOF_IGNORE  0x10  /* on EOF, clear it so later reads retry   */
#define TERM_MODE_UPCASE      0x20  /* fold a-z to A-Z                         */

/* Terminal I/O state */
typedef struct {
    uint16_t buffer_size;      /* capacity of buffer in bytes        */
    uint16_t buffer_len;       /* bytes currently held in buffer     */
    uint16_t buffer_pos;       /* next byte to hand out              */
    uint8_t *buffer;           /* input buffer                       */
    uint8_t  flags;            /* TERM_MODE_* flags                  */
    bool     eof_ignored;      /* an EOF was seen and cleared        */
} terminal_t;

/* Initialize the terminal with an input buffer of buf_size bytes (1..65535).
 * Returns 0 on success, -1 on error. */
int terminal_init(terminal_t *term, int buf_size);

/* Read one byte (blocking). Returns 0 and stores it in *byte,
 * or -1 at end of input / on error. */
int terminal_read(terminal_t *term, uint8_t *byte);

/* True if a byte is already buffered (a read will not block). */
bool terminal_available(terminal_t *term);

/* Discard any buffered input. */
void terminal_flush(terminal_t *term);

/* Release the buffer. */
void terminal_destroy(terminal_t *term);

/* Write one byte to stdout. Returns 0 on success, -1 on error. */
int terminal_write_byte(terminal_t *term, uint8_t byte);

/* Read up to count bytes (blocking). Returns the number read, -1 on error. */
int terminal_read_bytes(terminal_t *term, uint8_t *buf, int count);

/* Index of the next byte in the current buffer. */
int terminal_position(terminal_t *term);

#ifdef __cplusplus
}
#endif

#endif /* TERMINAL_H */
