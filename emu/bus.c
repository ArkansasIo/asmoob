/* bus.c - S-100 backplane: memory cards, write protect, I/O port decoding */
#include <stdlib.h>
#include <string.h>
#include "machine.h"

uint8_t  g_mem[65536];
unsigned g_mem_kb = 64;
uint16_t g_protect_lo, g_protect_hi;
int      g_protect_on;
uint8_t  g_sense;
uint8_t  g_leds;
const system_io *g_system_io;

uint8_t bus_read(uint16_t a) {
    if ((unsigned)a >= g_mem_kb * 1024u) return 0xFF;   /* empty card slot floats high */
    return g_mem[a];
}

void bus_write(uint16_t a, uint8_t v) {
    if ((unsigned)a >= g_mem_kb * 1024u) return;
    if (g_protect_on && a >= g_protect_lo && a <= g_protect_hi) return;  /* PROT light */
    g_mem[a] = v;
}

uint8_t bus_in(uint8_t port) {
    switch (port) {
    case PORT_TAPE_ST:   return tape_status();
    case PORT_TAPE_DATA: return tape_read();
    case PORT_SIO_A_ST:  return sio_status(0);
    case PORT_SIO_A_DAT: return sio_read(0);
    case PORT_SIO_B_ST:  return sio_status(1);
    case PORT_SIO_B_DAT: return sio_read(1);
    case PORT_PANEL:     return g_sense;
    case PORT_VDP_DATA: case PORT_VDP_CTRL: case PORT_PAD: case PORT_RNG:
                         return vdp_in(port);
    case PORT_SND_STAT:  return apu_in(port);
    case PORT_SYS_CMD: case PORT_SYS_LIST: case PORT_SYS_BOOT:
    case PORT_SYS_FLO: case PORT_SYS_FHI: case PORT_SYS_SLO: case PORT_SYS_SHI:
                         return g_system_io ? g_system_io->in(port) : 0;
    default:             return 0xFF;                  /* no card answers */
    }
}

void bus_out(uint8_t port, uint8_t v) {
    switch (port) {
    case PORT_SIO_A_DAT: sio_write(0, v); break;
    case PORT_SIO_B_DAT: sio_write(1, v); break;
    case PORT_PANEL:     g_leds = v; break;
    case PORT_VDP_ADLO: case PORT_VDP_ADHI: case PORT_VDP_DATA:
    case PORT_VDP_CTRL: case PORT_VDP_SCX:  case PORT_VDP_SCY:
                         vdp_out(port, v); break;
    case PORT_SND_SEL: case PORT_SND_FLO: case PORT_SND_FHI:
    case PORT_SND_VOL: case PORT_SND_LEN: case PORT_SND_STAT:
                         apu_out(port, v); break;
    case PORT_SYS_CMD: case PORT_SYS_BOOT:
                         if (g_system_io) g_system_io->out(port, v);
                         break;
    default: break;                                     /* control ports ignored */
    }
}

int load_binary(const char *path, uint16_t at) {
    FILE *f = fopen(path, "rb");
    if (!f) return -1;
    size_t n = fread(g_mem + at, 1, 65536u - at, f);
    fclose(f);
    return (int)n;
}

static int hexval(const char *s, int n) {
    int v = 0;
    for (int i = 0; i < n; i++) {
        char ch = s[i];
        v <<= 4;
        if (ch >= '0' && ch <= '9') v |= ch - '0';
        else if (ch >= 'A' && ch <= 'F') v |= ch - 'A' + 10;
        else if (ch >= 'a' && ch <= 'f') v |= ch - 'a' + 10;
        else return -1;
    }
    return v;
}

int load_hex(const char *path) {
    FILE *f = fopen(path, "r");
    if (!f) return -1;
    char line[600];
    int total = 0;
    while (fgets(line, sizeof line, f)) {
        if (line[0] != ':') continue;
        int len = hexval(line + 1, 2), addr = hexval(line + 3, 4), type = hexval(line + 7, 2);
        if (len < 0 || addr < 0 || type < 0) { fclose(f); return -1; }
        if (type == 1) break;
        if (type != 0) continue;
        for (int i = 0; i < len; i++) {
            int b = hexval(line + 9 + i * 2, 2);
            if (b < 0) { fclose(f); return -1; }
            g_mem[(addr + i) & 0xFFFF] = (uint8_t)b;
            total++;
        }
    }
    fclose(f);
    return total;
}
