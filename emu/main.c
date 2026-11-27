/* main.c - altair: an Altair 8800 style machine for running ObjASM-8
 *
 * Modes
 *   run   (default)  power on, RUN from 0000H until HLT, show the panel
 *   panel (-p)       interactive front panel: examine/deposit/step/run
 *   trace (-T)       run, logging every instruction to stderr
 */
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "machine.h"
#ifdef EMBED_ROM
#include "rom_embed.h"   /* generated from build/oscript.bin by tools/bin2h.py */
#endif

static void on_sigint(int sig) { (void)sig; g_stop_request = 1; }

static void usage(void) {
#ifdef EMBED_ROM
    fputs("usage: objasm8 [options] [script.os] [program.(bin|hex)]\n"
          "  script.os  run an OScript file (no script: IMMEDIATE mode)\n"
          "  program    8080 image to run instead of the built-in interpreter\n", stderr);
#else
    fputs("usage: altair [options] program.(bin|hex)\n", stderr);
#endif
    fputs(""
          "  -t file    mount a paper tape (OScript source) in the reader\n"
          "  -s byte    set SENSE switches A15-A8 (hex), e.g. -s 01 = immediate mode\n"
          "  -m kb      installed RAM in KB, 4..64 (default 64)\n"
          "  -P lo-hi   write-protect a memory range (hex), e.g. -P 0000-1FFF\n"
          "  -p         PANEL mode (interactive front panel)\n"
          "  -T         TRACE mode (instruction log on stderr)\n"
          "  -D         log the MySQL link traffic on stderr\n"
          "  -q         quiet: don't print the front panel at HALT\n"
          "  -n count   stop after count instructions\n", stderr);
    exit(2);
}

int main(int argc, char **argv) {
    const char *prog = NULL, *tapefile = NULL;
    int panel = 0, trace = 0, quiet = 0;
    uint64_t limit = 0;
    for (int i = 1; i < argc; i++) {
        char *a = argv[i];
        if (!strcmp(a, "-t") && i + 1 < argc) tapefile = argv[++i];
        else if (!strcmp(a, "-s") && i + 1 < argc) g_sense = (uint8_t)strtoul(argv[++i], NULL, 16);
        else if (!strcmp(a, "-m") && i + 1 < argc) {
            g_mem_kb = (unsigned)atoi(argv[++i]);
            if (g_mem_kb < 4 || g_mem_kb > 64) usage();
            g_mem_kb &= ~3u;                      /* whole 4K memory cards */
        } else if (!strcmp(a, "-P") && i + 1 < argc) {
            unsigned lo, hi;
            if (sscanf(argv[++i], "%x-%x", &lo, &hi) != 2) usage();
            g_protect_lo = (uint16_t)lo; g_protect_hi = (uint16_t)hi; g_protect_on = 1;
        } else if (!strcmp(a, "-p")) panel = 1;
        else if (!strcmp(a, "-T")) trace = 1;
        else if (!strcmp(a, "-D")) g_db_log = 1;
        else if (!strcmp(a, "-q")) quiet = 1;
        else if (!strcmp(a, "-n") && i + 1 < argc) limit = strtoull(argv[++i], NULL, 10);
        else if (a[0] == '-') usage();
#ifdef EMBED_ROM
        else if (strlen(a) > 3 && !strcmp(a + strlen(a) - 3, ".os")) tapefile = a;
#endif
        else prog = a;
    }
#ifdef EMBED_ROM
    if (!prog) {
        memcpy(g_mem, embedded_rom, embedded_rom_len);   /* built-in OScript interpreter */
    } else
#else
    if (!prog) usage();
#endif
    {
        size_t L = strlen(prog);
        int n = (L > 4 && !strcmp(prog + L - 4, ".hex")) ? load_hex(prog) : load_binary(prog, 0);
        if (n < 0) { perror(prog); return 1; }
    }
    if (tapefile && tape_mount(tapefile) < 0) { perror(tapefile); return 1; }
    vdp_reset();                    /* console picture chip: power-on state */
    apu_reset();

    sio_console_init();
    signal(SIGINT, on_sigint);
    cpu8080 cpu;
    memset(&cpu, 0, sizeof cpu);
    cpu_reset(&cpu);

    if (panel) panel_mode(&cpu);
    else {
        machine_run(&cpu, trace, limit);
        if (!quiet) { fputc('\n', stderr); panel_show(&cpu, stderr); }
    }
    bridge_shutdown();
    tape_unmount();
    return cpu.halted && cpu.a == 0xEE ? 1 : 0;   /* A=EEH at HLT signals an error stop */
}
