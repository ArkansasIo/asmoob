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
#define PORT_VDP_ADLO  0x40   /* game console picture chip: VRAM address low  */
#define PORT_VDP_ADHI  0x41   /*                            VRAM address high */
#define PORT_VDP_DATA  0x42   /*                            VRAM data         */
#define PORT_VDP_CTRL  0x43   /*                            status / control  */
#define PORT_VDP_SCX   0x44   /*                            scroll X          */
#define PORT_VDP_SCY   0x45   /*                            scroll Y          */
#define PORT_PAD       0x50   /* controller buttons                           */
#define PORT_RNG       0x51   /* hardware random byte                         */
#define PORT_SND_SEL   0x60   /* sound chip: channel select                   */
#define PORT_SND_FLO   0x61   /*             frequency (Hz) low byte          */
#define PORT_SND_FHI   0x62   /*             frequency high byte              */
#define PORT_SND_VOL   0x63   /*             volume 0-15                      */
#define PORT_SND_LEN   0x64   /*             length in frames, starts a note  */
#define PORT_SND_STAT  0x65   /*             IN playing bits / OUT stop bits  */
#define PORT_SYS_CMD   0x70   /* console system board: command                */
#define PORT_SYS_LIST  0x71   /*             game list characters             */
#define PORT_SYS_BOOT  0x72   /*             boot game n                      */
#define PORT_SYS_FLO   0x74   /*             frame counter low / high         */
#define PORT_SYS_FHI   0x75
#define PORT_SYS_SLO   0x76   /*             seconds low / high               */
#define PORT_SYS_SHI   0x77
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

/* When set, port A talks to this terminal instead of stdin/stdout
 * (the game console's on-screen terminal). */
typedef struct {
    int  (*avail)(void);        /* a key is waiting  */
    int  (*getc)(void);         /* next key          */
    void (*putc)(uint8_t ch);   /* show a character  */
} console_io;
extern const console_io *g_console_io;

/* The game console's system board (ports 70H-77H): game list, booting,
 * clocks.  Unset in the text-only machine, where those ports read 0. */
typedef struct {
    uint8_t (*in)(uint8_t port);
    void    (*out)(uint8_t port, uint8_t v);
} system_io;
extern const system_io *g_system_io;

/* ---- vdp.c : game console picture chip, controller, random port ---------- */
#define VDP_W       256
#define VDP_H       240
#define VRAM_SIZE   0x2000
#define VR_PATTERNS 0x0000
#define VR_MAP      0x1000
#define VR_ATTR     0x1400
#define VR_OAM      0x1800
#define VR_PAL      0x1900
#define PAD_A      0x01
#define PAD_B      0x02
#define PAD_SELECT 0x04
#define PAD_START  0x08
#define PAD_UP     0x10
#define PAD_DOWN   0x20
#define PAD_LEFT   0x40
#define PAD_RIGHT  0x80
extern uint8_t g_vram[VRAM_SIZE];
extern uint8_t g_pad;                /* buttons held (PAD_* bits)              */
extern volatile int g_cpu_idle;      /* the program is waiting (frame or key)  */
extern int g_vdp_live;               /* a display is attached (console build)  */
void     vdp_reset(void);
void     vdp_seed(uint32_t seed);
uint8_t  vdp_in(uint8_t port);
void     vdp_out(uint8_t port, uint8_t v);
int      vdp_display_on(void);
void     vdp_end_frame(void);
void     vdp_render(uint32_t *fb);   /* VDP_W x VDP_H pixels, 0x00RRGGBB      */
uint32_t vdp_rgb(int color);
const uint8_t *vdp_glyph(uint8_t ch);   /* 8 rows of the font, bit 7 = left */

/* ---- apu.c : game console sound chip (2 square waves + noise) ------------ */
void    apu_reset(void);
uint8_t apu_in(uint8_t port);
void    apu_out(uint8_t port, uint8_t v);
void    apu_end_frame(void);                     /* count note lengths down */
void    apu_render(int16_t *out, int n, int rate); /* mono 16-bit samples  */

/* ---- tape.c : paper tape reader ------------------------------------------ */
int     tape_mount(const char *path);
int     tape_mount_mem(const void *data, size_t len);   /* a built-in tape */
uint8_t tape_status(void);
uint8_t tape_read(void);
void    tape_unmount(void);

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
