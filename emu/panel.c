/* panel.c - Altair 8800 front panel: lights, switches, EXAMINE/DEPOSIT,
 *           SINGLE STEP, RUN/STOP, plus a small disassembler for tracing.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "machine.h"
#include "disasm_table.h"

volatile int g_stop_request;

static void bits(FILE *out, unsigned v, int n) {     /* '*' = lamp on */
    for (int i = n - 1; i >= 0; i--) {
        fputc(v >> i & 1 ? '*' : '.', out);
        if (i == 8) fputs("  ", out); else if (i) fputc(' ', out);
    }
}

void panel_show(const cpu8080 *c, FILE *out) {
    uint8_t s = c->status;
    #define L(x) ((x) ? '*' : '.')
    fprintf(out,
        "=== MITS ALTAIR 8800 (emulated) front panel ===========================\n"
        " STATUS  INTE PROT MEMR INP M1 OUT HLTA STACK WO INT  |  WAIT HLDA\n"
        "          %c    %c    %c    %c   %c   %c    %c    %c    %c   %c   |   %c    .\n",
        L(c->inte), L(g_protect_on), L(s & ST_MEMR), L(s & ST_INP), L(s & ST_M1),
        L(s & ST_OUT), L(s & ST_HLTA), L(s & ST_STACK), L(s & ST_WO), '.', L(c->halted));
    #undef L
    fprintf(out, " ADDRESS A15-A0  "); bits(out, c->addr_bus, 16);
    fprintf(out, "   (%04XH)\n DATA    D7-D0   ", c->addr_bus); bits(out, c->data_bus, 8);
    fprintf(out, "   (%02XH)\n SENSE   A15-A8  ", c->data_bus); bits(out, g_sense, 8);
    fprintf(out, "   OUTPUT LEDS ");  bits(out, g_leds, 8);
    fprintf(out, "\n=======================================================================\n");
    fprintf(out, "PC=%04X SP=%04X A=%02X BC=%02X%02X DE=%02X%02X HL=%02X%02X  F=%c%c-%c-%c-%c  "
                 "cycles=%llu instr=%llu\n",
            c->pc, c->sp, c->a, c->b, c->c, c->d, c->e, c->h, c->l,
            c->fs ? 'S' : '-', c->fz ? 'Z' : '-', c->fac ? 'A' : '-', c->fp ? 'P' : '-',
            c->fcy ? 'C' : '-', (unsigned long long)c->cycles,
            (unsigned long long)c->instructions);
}

int disasm(uint16_t pc, char *buf, int n) {
    const char *t = DISASM[g_mem[pc]];
    const char *hole = strchr(t, '#');
    if (!hole) { snprintf(buf, n, "%s", t); return 1; }
    int len = hole[1] == 'w' ? 3 : 2;
    unsigned v = len == 3 ? (unsigned)(g_mem[(uint16_t)(pc + 1)] | g_mem[(uint16_t)(pc + 2)] << 8)
                          : g_mem[(uint16_t)(pc + 1)];
    snprintf(buf, n, "%.*s%0*XH%s", (int)(hole - t), t, len == 3 ? 4 : 2, v, hole + 2);
    return len;
}

void panel_trace(const cpu8080 *c, FILE *out) {
    char d[32];
    disasm(c->pc, d, sizeof d);
    fprintf(out, "%04X  %-16s A=%02X BC=%02X%02X DE=%02X%02X HL=%02X%02X SP=%04X %c%c%c%c%c\n",
            c->pc, d, c->a, c->b, c->c, c->d, c->e, c->h, c->l, c->sp,
            c->fs ? 'S' : '.', c->fz ? 'Z' : '.', c->fac ? 'A' : '.',
            c->fp ? 'P' : '.', c->fcy ? 'C' : '.');
}

void machine_run(cpu8080 *c, int trace, uint64_t limit) {
    g_stop_request = 0;
    uint64_t start = c->instructions;
    while (!c->halted && !g_stop_request) {
        if (trace) panel_trace(c, stderr);
        cpu_step(c);
        if (limit && c->instructions - start >= limit) break;
    }
}

static unsigned parse_num(const char *s, int *ok) {
    char *end;
    unsigned long v = strtoul(s, &end, 16);   /* panel values are octal/hex on a real Altair; hex here */
    *ok = s != end;
    return (unsigned)v;
}

static void help(void) {
    puts("Front panel commands (numbers in hex):\n"
         "  r [addr]   RUN (optionally from addr)      s [n]     SINGLE STEP n instructions\n"
         "  x          RESET                           e addr    EXAMINE address\n"
         "  n          EXAMINE NEXT                    d byte    DEPOSIT at current address\n"
         "  dn byte    DEPOSIT NEXT                    sw byte   set SENSE switches A15-A8\n"
         "  p lo hi    PROTECT memory range            up        UNPROTECT\n"
         "  m addr [n] memory dump                     l addr [n] disassemble (list)\n"
         "  t          toggle TRACE mode               show      lights + registers\n"
         "  q          power off");
}

void panel_mode(cpu8080 *c) {
    char line[128];
    int trace = 0;
    uint16_t cur = c->pc;
    help();
    panel_show(c, stdout);
    for (;;) {
        printf("panel> ");
        fflush(stdout);
        if (!fgets(line, sizeof line, stdin)) break;
        char cmd[16] = "", a1[32] = "", a2[32] = "";
        int ok1, ok2, n = sscanf(line, "%15s %31s %31s", cmd, a1, a2);
        if (n <= 0) continue;
        unsigned v1 = parse_num(a1, &ok1), v2 = parse_num(a2, &ok2);
        if (!strcmp(cmd, "q")) break;
        else if (!strcmp(cmd, "h") || !strcmp(cmd, "?")) help();
        else if (!strcmp(cmd, "x")) { cpu_reset(c); cur = 0; puts("RESET"); }
        else if (!strcmp(cmd, "r")) {
            if (ok1) c->pc = (uint16_t)v1;
            c->halted = 0;
            machine_run(c, trace, 0);
            printf("\n%s at %04X\n", c->halted ? "HALTED" : "STOPPED", c->pc);
            panel_show(c, stdout);
        } else if (!strcmp(cmd, "s")) {
            unsigned k = ok1 ? v1 : 1;
            c->halted = 0;
            for (unsigned i = 0; i < k && !c->halted; i++) { panel_trace(c, stdout); cpu_step(c); }
            panel_show(c, stdout);
        } else if (!strcmp(cmd, "e") && ok1) {
            cur = (uint16_t)v1; c->pc = cur; c->addr_bus = cur; c->data_bus = g_mem[cur];
            printf("%04X: %02X\n", cur, g_mem[cur]);
        } else if (!strcmp(cmd, "n")) {
            cur++; c->addr_bus = cur; c->data_bus = g_mem[cur];
            printf("%04X: %02X\n", cur, g_mem[cur]);
        } else if (!strcmp(cmd, "d") && ok1) {
            bus_write(cur, (uint8_t)v1); printf("%04X: %02X\n", cur, g_mem[cur]);
        } else if (!strcmp(cmd, "dn") && ok1) {
            cur++; bus_write(cur, (uint8_t)v1); printf("%04X: %02X\n", cur, g_mem[cur]);
        } else if (!strcmp(cmd, "sw") && ok1) {
            g_sense = (uint8_t)v1; printf("sense switches = %02X\n", g_sense);
        } else if (!strcmp(cmd, "p") && ok1 && ok2) {
            g_protect_lo = (uint16_t)v1; g_protect_hi = (uint16_t)v2; g_protect_on = 1;
            printf("protected %04X-%04X\n", g_protect_lo, g_protect_hi);
        } else if (!strcmp(cmd, "up")) { g_protect_on = 0; puts("unprotected"); }
        else if (!strcmp(cmd, "m") && ok1) {
            unsigned k = ok2 ? v2 : 0x40;
            for (unsigned a = v1; a < v1 + k; a += 16) {
                printf("%04X:", a & 0xFFFF);
                for (unsigned i = 0; i < 16; i++) printf(" %02X", g_mem[(a + i) & 0xFFFF]);
                printf("  ");
                for (unsigned i = 0; i < 16; i++) {
                    uint8_t b = g_mem[(a + i) & 0xFFFF]; putchar(b >= 32 && b < 127 ? b : '.');
                }
                putchar('\n');
            }
        } else if (!strcmp(cmd, "l") && ok1) {
            unsigned k = ok2 ? v2 : 16;
            uint16_t a = (uint16_t)v1;
            char d[32];
            for (unsigned i = 0; i < k; i++) { int len = disasm(a, d, sizeof d); printf("%04X  %s\n", a, d); a += len; }
        } else if (!strcmp(cmd, "t")) { trace = !trace; printf("trace %s\n", trace ? "on" : "off"); }
        else if (!strcmp(cmd, "show")) panel_show(c, stdout);
        else puts("? (type h for help)");
    }
}
