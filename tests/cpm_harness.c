/* cpm_harness.c - runs CP/M .COM CPU diagnostics (TST8080, 8080PRE, 8080EXM,
 * CPUTEST) on the emulator's 8080 core with a minimal BDOS (functions 2 and 9). */
#include <stdio.h>
#include <string.h>
#include "../emu/cpu8080.h"
static uint8_t mem[65536];
uint8_t bus_read(uint16_t a) { return mem[a]; }
void bus_write(uint16_t a, uint8_t v) { mem[a] = v; }
uint8_t bus_in(uint8_t p) { (void)p; return 0; }
void bus_out(uint8_t p, uint8_t v) { (void)p; (void)v; }
int main(int argc, char **argv) {
    if (argc < 2) return 2;
    FILE *f = fopen(argv[1], "rb"); if (!f) { perror(argv[1]); return 2; }
    size_t n = fread(mem + 0x100, 1, 0xFE00, f);
    fclose(f);
    if (!n) return 2;
    mem[0] = 0x76;                      /* warm boot -> HLT  */
    mem[5] = 0xC9;                      /* BDOS entry -> RET */
    cpu8080 c; memset(&c, 0, sizeof c); c.pc = 0x100; c.sp = 0xF000;
    while (!c.halted) {
        if (c.pc == 5) {
            if (c.c == 2) putchar(c.e);
            else if (c.c == 9) for (uint16_t a = (uint16_t)(c.d << 8 | c.e); mem[a] != '$'; a++) putchar(mem[a]);
            fflush(stdout);
        }
        cpu_step(&c);
    }
    printf("\n[%llu instructions, %llu cycles]\n", (unsigned long long)c.instructions, (unsigned long long)c.cycles);
    return 0;
}
