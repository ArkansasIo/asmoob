/* sio2.c - MITS 88-2SIO: two MC6850 ACIA serial ports
 *   port A (10H/11H): console terminal  -> host stdin / stdout
 *   port B (12H/13H): "modem" line wired to the MySQL bridge
 */
#include <stdio.h>
#include "machine.h"
#ifdef _WIN32
#include <fcntl.h>
#include <io.h>
#endif

static int console_eof;
const console_io *g_console_io;

void sio_console_init(void) {
#ifdef _WIN32
    _setmode(_fileno(stdout), _O_BINARY);   /* emit LF, not CRLF, like a Unix tty */
#endif
    setvbuf(stdout, NULL, _IONBF, 0);
}

uint8_t sio_status(int port) {
    if (port == 0) {
        if (g_console_io)
            return (uint8_t)(ACIA_TDRE | (g_console_io->avail() ? ACIA_RDRF : 0));
        return ACIA_RDRF | ACIA_TDRE;    /* reads block, so always "ready"  */
    }
    return (uint8_t)(ACIA_TDRE | (bridge_ready() ? ACIA_RDRF : 0));
}

uint8_t sio_read(int port) {
    if (port == 1) return bridge_getc();
    if (g_console_io) return (uint8_t)g_console_io->getc();
    if (console_eof) return 0x04;        /* EOT once the terminal hangs up */
    int ch = getchar();
    if (ch == EOF) { console_eof = 1; return 0x04; }
    return (uint8_t)ch;
}

void sio_write(int port, uint8_t v) {
    if (port == 1) { bridge_putc(v); return; }
    v &= 0x7F;                           /* 7-bit terminal */
    if (g_console_io) { g_console_io->putc(v); return; }
    if (v == '\r') return;              /* host terminal does its own CR */
    putchar(v);
}
