/* dbbridge.c - MySQL "modem" on 88-2SIO port B.
 *
 * Line protocol (one request line from the 8080, one reply line back):
 *   O host<TAB>user<TAB>pass<TAB>db   connect           -> OK 1
 *   Q sql                             query (keep rows) -> OK <columns>
 *   X sql                             execute           -> OK <affected rows>
 *   N                                 next row          -> OK 1 | OK 0
 *   G col                             column by index or name -> OK <text>
 *   S text                            escape a literal  -> OK <escaped>
 *   F                                 free result set   -> OK 0
 *   Z                                 close connection  -> OK 0
 * Errors come back as  "ER <message>".  Replies are capped at 120 chars so
 * they fit the 8-bit interpreter's string objects.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>
#include <ctype.h>
#include "machine.h"

#define REPLY_MAX 120

int g_db_log;
static char inbuf[512];
static int inlen;
static char outbuf[REPLY_MAX + 8];
static int outlen, outpos;

static void reply(const char *fmt, ...) {
    char tmp[1024];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(tmp, sizeof tmp, fmt, ap);
    va_end(ap);
    int n = 0;
    for (const char *p = tmp; *p && n < REPLY_MAX + 3; p++)
        outbuf[n++] = (*p == '\n' || *p == '\r') ? ' ' : *p;
    outbuf[n++] = '\n';
    outlen = n; outpos = 0;
    if (g_db_log) fprintf(stderr, "[db] <- %.*s\n", n - 1, outbuf);
}

#ifdef WITH_MYSQL
#include <mysql.h>

static MYSQL *conn;
static MYSQL_RES *res;
static MYSQL_ROW row;

static void drain(void) {
    while (mysql_next_result(conn) == 0) {
        MYSQL_RES *r = mysql_store_result(conn);
        if (r) mysql_free_result(r);
    }
}
static void free_res(void) {
    if (res) mysql_free_result(res);
    res = NULL; row = NULL;
}
static int need_conn(void) {
    if (!conn) { reply("ER not connected"); return 0; }
    return 1;
}

static void handle(char cmd, char *arg) {
    switch (cmd) {
    case 'O': {
        char *f[4] = { "", "", "", "" };
        for (int i = 0; i < 4 && arg; i++) { f[i] = arg; arg = strchr(arg, '\t'); if (arg) *arg++ = 0; }
        if (conn) { free_res(); mysql_close(conn); }
        conn = mysql_init(NULL);
        if (!mysql_real_connect(conn, f[0], f[1], f[2], f[3], 0, NULL, CLIENT_MULTI_RESULTS)) {
            reply("ER %s", mysql_error(conn)); mysql_close(conn); conn = NULL; return;
        }
        reply("OK 1");
        return;
    }
    case 'Q':
        if (!need_conn()) return;
        free_res();
        if (mysql_query(conn, arg)) { reply("ER %s", mysql_error(conn)); return; }
        res = mysql_store_result(conn);
        drain();
        if (!res) { reply("ER statement returned no rows (use exec)"); return; }
        reply("OK %u", mysql_num_fields(res));
        return;
    case 'X': {
        if (!need_conn()) return;
        if (mysql_query(conn, arg)) { reply("ER %s", mysql_error(conn)); return; }
        MYSQL_RES *r = mysql_store_result(conn);
        unsigned long long n = mysql_affected_rows(conn);
        if (r) mysql_free_result(r);
        drain();
        reply("OK %llu", n == (unsigned long long)-1 ? 0ULL : n);
        return;
    }
    case 'N':
        if (!res) { reply("ER no active result set"); return; }
        row = mysql_fetch_row(res);
        reply("OK %d", row != NULL);
        return;
    case 'G': {
        if (!res || !row) { reply("ER no current row (call next first)"); return; }
        unsigned nf = mysql_num_fields(res), idx = nf;
        char *end;
        long v = strtol(arg, &end, 10);
        if (*arg && *end == 0) idx = (unsigned)v;
        else {
            MYSQL_FIELD *fl = mysql_fetch_fields(res);
            for (unsigned i = 0; i < nf; i++) if (!strcmp(fl[i].name, arg)) idx = i;
        }
        if (idx >= nf) { reply("ER no column '%s'", arg); return; }
        reply("OK %s", row[idx] ? row[idx] : "NULL");
        return;
    }
    case 'S': {
        if (!need_conn()) return;
        size_t n = strlen(arg);
        char *buf = malloc(n * 2 + 1);
        mysql_real_escape_string(conn, buf, arg, (unsigned long)n);
        reply("OK %s", buf);
        free(buf);
        return;
    }
    case 'F': free_res(); reply("OK 0"); return;
    case 'Z':
        free_res();
        if (conn) mysql_close(conn);
        conn = NULL;
        reply("OK 0");
        return;
    default: reply("ER unknown bridge command '%c'", cmd);
    }
}

void bridge_shutdown(void) { free_res(); if (conn) mysql_close(conn); conn = NULL; }

#else  /* built without a MySQL client library */
static void handle(char cmd, char *arg) {
    (void)cmd; (void)arg;
    reply("ER emulator built without MySQL support");
}
void bridge_shutdown(void) {}
#endif

void bridge_putc(uint8_t ch) {
    if (ch == '\r') return;
    if (ch == '\n') {
        inbuf[inlen] = 0;
        if (g_db_log) fprintf(stderr, "[db] -> %s\n", inbuf);
        char *arg = inlen > 2 ? inbuf + 2 : inbuf + inlen;
        handle(inbuf[0], arg);
        inlen = 0;
        return;
    }
    if (inlen < (int)sizeof inbuf - 1) inbuf[inlen++] = (char)ch;
}

int bridge_ready(void) { return outpos < outlen; }

uint8_t bridge_getc(void) { return outpos < outlen ? (uint8_t)outbuf[outpos++] : '\n'; }
