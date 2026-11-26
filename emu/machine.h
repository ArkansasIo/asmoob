/* machine.h - the emulated Altair 8800 system: boards on the S-100 bus */
#ifndef MACHINE_H
#define MACHINE_H
#include <stdint.h>
#include <stdio.h>
#include "cpu8080.h"

/* ---- I/O port map ---------------------------------------------------- */
#define PORT_TAPE_ST   0x06   /* paper tape reader status          */
#define PORT_TAPE_DATA 0x07   /* paper tape reader data            */
#define PORT_SIO_A_ST  0x10   /* 88-2SIO port A: console terminal  */
#define PORT_SIO_A_DAT 0x11
#define PORT_SIO_B_ST  0x12   /* 88-2SIO port B: MySQL link        */
#define PORT_SIO_B_DAT 0x13
#define PORT_PANEL     0xFF   /* IN: sense switches  OUT: output LEDs */

/* ACIA (MC6850) status bits used by the 88-2SIO */
#define ACIA_RDRF 0x01        /* receive data register full  */
#define ACIA_TDRE 0x02        /* transmit data register empty */

/* ---- bus.c : backplane + memory cards ---------------------------------- */
extern uint8_t  g_mem[65536];
extern unsigned g_mem_kb;            /* installed RAM in KB (4K cards)  */
extern uint16_t g_protect_lo, g_protect_hi;  /* write-protected range   */
extern int      g_protect_on;
extern uint8_t  g_sense;             /* front panel sense switches A8-A15 */
extern uint8_t  g_leds;              /* programmed output LEDs          */
int  load_binary(const char *path, uint16_t at);
int  load_hex(const char *path);

/* ---- sio2.c : 88-2SIO serial card ---------------------------------------- */
void    sio_console_init(void);
uint8_t sio_status(int port);
uint8_t sio_read(int port);
void    sio_write(int port, uint8_t v);

/* ---- tape.c : paper tape reader ------------------------------------------ */
int     tape_mount(const char *path);
uint8_t tape_status(void);
uint8_t tape_read(void);

/* ---- dbbridge.c : MySQL on the far end of SIO port B --------------------- */
extern int g_db_log;
void    bridge_putc(uint8_t ch);
int     bridge_ready(void);
uint8_t bridge_getc(void);
void    bridge_shutdown(void);

/* ---- panel.c : front panel ------------------------------------------------ */
extern volatile int g_stop_request;
void panel_show(const cpu8080 *c, FILE *out);
void panel_trace(const cpu8080 *c, FILE *out);
int  disasm(uint16_t pc, char *buf, int n);  /* returns instruction length */
void panel_mode(cpu8080 *c);

/* run until HLT / stop request / instruction limit */
void machine_run(cpu8080 *c, int trace, uint64_t limit);

#endif
