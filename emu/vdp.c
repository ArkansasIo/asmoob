/* vdp.c - the game console's picture chip, controller port and random port
 *
 *   40H/41H OUT  VRAM address low/high      44H/45H OUT  scroll X / Y
 *   42H     I/O  VRAM data, auto-increment
 *   43H     IN   status: bit 7 = a frame was shown since the last read
 *   43H     OUT  control: bit 0 = display on
 *   50H     IN   controller buttons          51H IN  random byte
 *
 * VRAM: 0000H patterns (256 tiles x 16 bytes, 2 bit planes), 1000H tile map
 * 32x30, 1400H tile palettes 32x30, 1800H sprites 64x(Y,X,tile,attr),
 * 1900H palettes 8x4 (0-3 background, 4-7 sprites).  Color 0 of a background
 * tile shows the backdrop (palette 0, color 0); color 0 of a sprite is clear.
 *
 * Without a display attached (the text-only Altair build) the status port
 * always reports a finished frame, so Video.frame() never blocks.
 */
#include <string.h>
#include "machine.h"
#include "font.h"

uint8_t g_vram[VRAM_SIZE];
uint8_t g_pad;
volatile int g_cpu_idle;
int g_vdp_live;

static uint16_t vaddr;
static uint8_t ctrl, scroll_x, scroll_y, frame_flag;
static uint32_t rng_state = 0x2545F491u;
static uint8_t glyphs[96][8];

static const uint8_t DEFAULT_PALETTES[32] = {
    0x00, 0x3F, 0x2A, 0x15,     /* 0 black, white, gray, dark gray  */
    0x00, 0x30, 0x38, 0x3C,     /* 1 red, orange, yellow            */
    0x00, 0x0C, 0x08, 0x2E,     /* 2 green, dark green, light green */
    0x00, 0x03, 0x0F, 0x17,     /* 3 blue, cyan, violet             */
    0x00, 0x3F, 0x2A, 0x15,     /* 4-7: the same for sprites        */
    0x00, 0x30, 0x38, 0x3C,
    0x00, 0x0C, 0x08, 0x2E,
    0x00, 0x03, 0x0F, 0x17,
};

static void put_tile(int tile, const char *const rows[8]) {
    uint8_t *p = &g_vram[VR_PATTERNS + tile * 16];
    for (int r = 0; r < 8; r++) {
        uint8_t lo = 0, hi = 0;
        for (int c = 0; c < 8 && rows[r][c]; c++) {
            int v = rows[r][c] - '0';
            if (v & 1) lo |= (uint8_t)(0x80 >> c);
            if (v & 2) hi |= (uint8_t)(0x80 >> c);
        }
        p[r] = lo;
        p[8 + r] = hi;
    }
}

void vdp_reset(void) {
    memset(g_vram, 0, sizeof g_vram);
    vaddr = 0;
    ctrl = scroll_x = scroll_y = frame_flag = 0;

    for (int ch = 0; ch < 96; ch++) {           /* character generator */
        for (int r = 0; r < 8; r++) {
            uint8_t bits = 0;
            for (int c = 0; c < 5; c++)
                if (FONT[ch][r][c] == '#') bits |= (uint8_t)(0x40 >> c);
            glyphs[ch][r] = bits;
            g_vram[VR_PATTERNS + (32 + ch) * 16 + r] = bits;
        }
    }
    for (int t = 0; t < TILE_COUNT; t++) put_tile(TILE_FIRST + t, TILES[t]);

    memset(&g_vram[VR_MAP], ' ', VR_ATTR - VR_MAP);
    memset(&g_vram[VR_OAM], 0xFF, VR_PAL - VR_OAM);
    memcpy(&g_vram[VR_PAL], DEFAULT_PALETTES, sizeof DEFAULT_PALETTES);
}

void vdp_seed(uint32_t seed) { rng_state = seed ? seed : 0x2545F491u; }

uint8_t vdp_in(uint8_t port) {
    switch (port) {
    case PORT_VDP_DATA: {
        uint8_t v = g_vram[vaddr & (VRAM_SIZE - 1)];
        vaddr++;
        return v;
    }
    case PORT_VDP_CTRL: {
        if (!g_vdp_live) return 0x80 | (ctrl & 1);
        uint8_t v = (uint8_t)((frame_flag ? 0x80 : 0) | (ctrl & 1));
        if (!frame_flag) g_cpu_idle = 1;        /* waiting for the next frame */
        frame_flag = 0;
        return v;
    }
    case PORT_PAD:
        return g_pad;
    case PORT_RNG:                              /* xorshift32 */
        rng_state ^= rng_state << 13;
        rng_state ^= rng_state >> 17;
        rng_state ^= rng_state << 5;
        return (uint8_t)(rng_state >> 24);
    default:
        return 0xFF;
    }
}

void vdp_out(uint8_t port, uint8_t v) {
    switch (port) {
    case PORT_VDP_ADLO: vaddr = (uint16_t)((vaddr & 0xFF00) | v); break;
    case PORT_VDP_ADHI: vaddr = (uint16_t)((v << 8) | (vaddr & 0x00FF)); break;
    case PORT_VDP_DATA: g_vram[vaddr & (VRAM_SIZE - 1)] = v; vaddr++; break;
    case PORT_VDP_CTRL: ctrl = v; break;
    case PORT_VDP_SCX:  scroll_x = v; break;
    case PORT_VDP_SCY:  scroll_y = v; break;
    default: break;
    }
}

int  vdp_display_on(void) { return ctrl & 1; }
void vdp_end_frame(void) { frame_flag = 1; }

uint32_t vdp_rgb(int color) {
    static const uint8_t level[4] = { 0, 85, 170, 255 };
    return (uint32_t)level[(color >> 4) & 3] << 16 |
           (uint32_t)level[(color >> 2) & 3] << 8 |
           (uint32_t)level[color & 3];
}

const uint8_t *vdp_glyph(uint8_t ch) {
    if (ch < 32 || ch > 127) ch = '?';
    return glyphs[ch - 32];
}

void vdp_render(uint32_t *fb) {
    static uint8_t bg[VDP_H][VDP_W];            /* background color numbers */
    uint32_t pal[32];
    for (int i = 0; i < 32; i++) pal[i] = vdp_rgb(g_vram[VR_PAL + i]);
    uint32_t backdrop = pal[0];

    for (int sy = 0; sy < VDP_H; sy++) {
        int wy = (sy + scroll_y) % VDP_H;
        int fy = wy & 7;
        const uint8_t *map  = &g_vram[VR_MAP  + (wy >> 3) * 32];
        const uint8_t *attr = &g_vram[VR_ATTR + (wy >> 3) * 32];
        uint32_t *out = &fb[sy * VDP_W];
        for (int sx = 0; sx < VDP_W; sx++) {
            int wx = (sx + scroll_x) & 255;
            int col = wx >> 3, sh = 7 - (wx & 7);
            const uint8_t *pt = &g_vram[VR_PATTERNS + map[col] * 16];
            int v = ((pt[fy] >> sh) & 1) | (((pt[8 + fy] >> sh) & 1) << 1);
            bg[sy][sx] = (uint8_t)v;
            out[sx] = v ? pal[(attr[col] & 3) * 4 + v] : backdrop;
        }
    }

    for (int i = 63; i >= 0; i--) {             /* sprite 0 ends up on top */
        const uint8_t *s = &g_vram[VR_OAM + i * 4];
        int y = s[0], x = s[1], a = s[3];
        if (y >= VDP_H) continue;
        const uint8_t *pt = &g_vram[VR_PATTERNS + s[2] * 16];
        const uint32_t *sp = &pal[(4 + (a & 3)) * 4];
        for (int r = 0; r < 8 && y + r < VDP_H; r++) {
            int fy = (a & 0x80) ? 7 - r : r;
            for (int c = 0; c < 8 && x + c < VDP_W; c++) {
                int sh = (a & 0x40) ? c : 7 - c;
                int v = ((pt[fy] >> sh) & 1) | (((pt[8 + fy] >> sh) & 1) << 1);
                if (!v) continue;
                if ((a & 0x20) && bg[y + r][x + c]) continue;   /* behind */
                fb[(y + r) * VDP_W + x + c] = sp[v];
            }
        }
    }
}
