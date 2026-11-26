/* cpu8080.h - Intel 8080 CPU core (the Altair 8800's processor board) */
#ifndef CPU8080_H
#define CPU8080_H
#include <stdint.h>

/* Front-panel status lights, as on the Altair 8800 */
enum {
    ST_INTA = 0x01, ST_WO = 0x02, ST_STACK = 0x04, ST_HLTA = 0x08,
    ST_OUT = 0x10, ST_M1 = 0x20, ST_INP = 0x40, ST_MEMR = 0x80
};

typedef struct cpu8080 {
    uint8_t a, b, c, d, e, h, l;
    uint8_t fs, fz, fac, fp, fcy;   /* flags: sign zero aux-carry parity carry */
    uint16_t sp, pc;
    int halted, inte;
    uint64_t cycles, instructions;
    uint8_t status;                 /* status lights for the last machine cycle */
    uint16_t addr_bus;              /* last address on the bus (A0-A15 lights) */
    uint8_t data_bus;               /* last data on the bus  (D0-D7 lights)  */
} cpu8080;

/* Bus interface, implemented by the system board (bus.c) */
uint8_t bus_read(uint16_t addr);
void    bus_write(uint16_t addr, uint8_t v);
uint8_t bus_in(uint8_t port);
void    bus_out(uint8_t port, uint8_t v);

void cpu_reset(cpu8080 *c);
int  cpu_step(cpu8080 *c);              /* executes one instruction, returns cycles */
uint8_t cpu_flags(const cpu8080 *c);    /* packed PSW low byte */

#endif
