/* apu.c - the game console's sound chip
 *
 *   60H OUT  channel select (0, 1 = square wave, 2 = noise)
 *   61H OUT  frequency in Hz, low byte      62H OUT  frequency, high byte
 *   63H OUT  volume 0-15
 *   64H OUT  length in frames (0 = until stopped); writing it starts the note
 *   65H IN   channels playing (bit per channel)
 *   65H OUT  stop the channels whose bits are set
 *
 * apu_end_frame() counts note lengths down once per video frame;
 * apu_render() mixes the channels into 16-bit samples for the host.
 */
#include <string.h>
#include "machine.h"

typedef struct {
    uint16_t freq;
    uint8_t  vol;
    uint8_t  frames;            /* frames left; 0 with 'held' = until stopped */
    uint8_t  held;
    uint8_t  on;
    uint32_t phase;             /* 16.16 fixed point position in the cycle */
} channel;

static channel ch[3];
static uint8_t sel, vol_latch;
static uint16_t freq_latch;
static uint16_t lfsr = 1;
static int noise_out = 1;

void apu_reset(void) {
    memset(ch, 0, sizeof ch);
    sel = vol_latch = 0;
    freq_latch = 0;
    lfsr = 1;
}

uint8_t apu_in(uint8_t port) {
    if (port != PORT_SND_STAT) return 0xFF;
    uint8_t v = 0;
    for (int i = 0; i < 3; i++) if (ch[i].on) v |= (uint8_t)(1 << i);
    return v;
}

void apu_out(uint8_t port, uint8_t v) {
    switch (port) {
    case PORT_SND_SEL:  sel = v < 3 ? v : 2; break;
    case PORT_SND_FLO:  freq_latch = (uint16_t)((freq_latch & 0xFF00) | v); break;
    case PORT_SND_FHI:  freq_latch = (uint16_t)((v << 8) | (freq_latch & 0x00FF)); break;
    case PORT_SND_VOL:  vol_latch = v > 15 ? 15 : v; break;
    case PORT_SND_LEN: {
        channel *c = &ch[sel];
        c->freq = freq_latch;
        c->vol = vol_latch;
        c->frames = v;
        c->held = (v == 0);
        c->on = c->freq > 0 && c->vol > 0;
        break;
    }
    case PORT_SND_STAT:
        for (int i = 0; i < 3; i++) if (v & (1 << i)) ch[i].on = 0;
        break;
    default: break;
    }
}

void apu_end_frame(void) {
    for (int i = 0; i < 3; i++) {
        channel *c = &ch[i];
        if (c->on && !c->held && c->frames && --c->frames == 0) c->on = 0;
    }
}

void apu_render(int16_t *out, int n, int rate) {
    for (int s = 0; s < n; s++) {
        int mix = 0;
        for (int i = 0; i < 2; i++) {               /* square waves */
            channel *c = &ch[i];
            if (!c->on) continue;
            c->phase += (uint32_t)(((uint64_t)c->freq << 16) / (uint32_t)rate);
            mix += ((c->phase >> 15) & 1) ? c->vol : -c->vol;
        }
        channel *c = &ch[2];                        /* noise */
        if (c->on) {
            c->phase += (uint32_t)(((uint64_t)c->freq << 16) / (uint32_t)rate);
            while (c->phase >= 0x10000u) {
                c->phase -= 0x10000u;
                uint16_t bit = (uint16_t)((lfsr ^ (lfsr >> 1)) & 1);
                lfsr = (uint16_t)((lfsr >> 1) | (bit << 14));
                noise_out = (lfsr & 1) ? 1 : -1;
            }
            mix += noise_out * c->vol;
        }
        out[s] = (int16_t)(mix * 600);              /* 3 channels x 15 x 600 < 32767 */
    }
}
