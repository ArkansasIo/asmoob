/* tape.c - paper tape reader (ports 06H status / 07H data)
 *
 * Two sources:
 *   file mode      tape_mount("path")  - the whole file is the tape
 *   terminal mode  tape_mount(NULL/"") - bytes come from the host terminal
 *
 * Status bits: bit 0 = byte ready under the read head, bit 1 = end of tape.
 */
#include "tape.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define TAPE_READY   0x01
#define TAPE_EOF     0x02
#define TAPE_CPM_EOF 0x1A          /* Ctrl-Z ends a terminal tape */

static int      g_mounted   = 0;
static int      g_file_mode = 0;   /* 1 = file, 0 = terminal */
static uint8_t *g_data      = NULL;
static size_t   g_len       = 0;
static size_t   g_pos       = 0;

static terminal_t g_terminal;
static int      g_have_peek = 0;   /* one-byte lookahead for terminal mode */
static uint8_t  g_peek      = 0;
static int      g_term_eof  = 0;

int tape_mount(const char *path) {
    tape_unmount();

    if (path != NULL && path[0] != '\0') {
        FILE *f = fopen(path, "rb");
        if (!f) return -1;
        size_t cap = 4096, n;
        uint8_t *buf = malloc(cap);
        if (!buf) { fclose(f); return -1; }
        g_len = 0;
        while ((n = fread(buf + g_len, 1, cap - g_len, f)) > 0) {
            g_len += n;
            if (g_len == cap) {
                uint8_t *nb = realloc(buf, cap *= 2);
                if (!nb) { free(buf); fclose(f); return -1; }
                buf = nb;
            }
        }
        fclose(f);
        g_data = buf;
        g_pos = 0;
        g_file_mode = 1;
    } else {
        if (terminal_init(&g_terminal, 256) != 0) return -1;
        g_file_mode = 0;
        g_have_peek = 0;
        g_term_eof = 0;
    }
    g_mounted = 1;
    return 0;
}

/* tape_mount_mem: a tape whose contents are already in memory (copied) */
int tape_mount_mem(const void *data, size_t len) {
    tape_unmount();
    g_data = malloc(len ? len : 1);
    if (!g_data) return -1;
    memcpy(g_data, data, len);
    g_len = len;
    g_pos = 0;
    g_file_mode = 1;
    g_mounted = 1;
    return 0;
}

/* Terminal mode: make sure a byte is in the lookahead slot (or EOF is known),
 * so polling the status port never consumes input. */
static void term_fill(void) {
    if (g_have_peek || g_term_eof) return;
    uint8_t b;
    if (terminal_read(&g_terminal, &b) != 0 || b == TAPE_CPM_EOF) {
        g_term_eof = 1;
        return;
    }
    g_peek = b;
    g_have_peek = 1;
}

uint8_t tape_status(void) {
    if (!g_mounted) return TAPE_EOF;
    if (g_file_mode) return g_pos < g_len ? TAPE_READY : TAPE_EOF;
    term_fill();
    return g_have_peek ? TAPE_READY : TAPE_EOF;
}

uint8_t tape_read(void) {
    if (!g_mounted) return TAPE_CPM_EOF;
    if (g_file_mode) return g_pos < g_len ? g_data[g_pos++] : TAPE_CPM_EOF;
    term_fill();
    if (!g_have_peek) return TAPE_CPM_EOF;
    g_have_peek = 0;
    return g_peek;
}

void tape_unmount(void) {
    if (!g_mounted) return;
    if (g_file_mode) {
        free(g_data);
        g_data = NULL;
        g_len = g_pos = 0;
    } else {
        terminal_destroy(&g_terminal);
    }
    g_mounted = 0;
}
