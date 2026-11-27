/* console_win32.c - ObjASM-8 Game Console: the 8080 machine as a home console
 *
 * The same 8080 board and OScript ROM, packaged as a console:
 *   - a picture chip (vdp.c) shown in a window, 256x240, 60 frames a second
 *   - a controller port: keyboard or an XInput gamepad
 *   - a sound chip (apu.c): two square-wave channels and noise, via waveOut
 *   - a cartridge slot: an OScript game (.os) is the "cartridge"; a raw
 *     8080 image (.bin / .hex) replaces the built-in ROM
 *   - a system board (ports 70H-77H) and a built-in home menu written in
 *     OScript (system/shell.os): it lists the games in the games folder
 *     next to the executable and boots them; the Home key returns to it
 *   - the serial terminal becomes an on-screen text layer, shown while the
 *     display is off, while a program waits for typed input, or after a halt
 *
 * Usage: objasm8-console [options] [cartridge.os | program.bin | program.hex]
 *   -c MHz         CPU clock (default 60)
 *   -s byte        sense switches (hex)
 *   --shot f.bmp N run N frames without a window, save the picture, exit
 *   --input LIST   scripted controller for --shot: "frame:buttons,..." (hex)
 */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <commdlg.h>
#include <shellapi.h>
#include <mmsystem.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "machine.h"
#include "rom_embed.h"
#include "shell_embed.h"                /* system/shell.os: the home menu */

#define SCALE   3
#define AUDIO_RATE  44100
#define AUDIO_FRAME (AUDIO_RATE / 60)           /* 735 samples per video frame */
#define TCOLS   32
#define TROWS   30

static cpu8080  cpu;
static uint32_t fb[VDP_W * VDP_H];
static char     cart_path[MAX_PATH * 2 + 16];
static double   cpu_mhz = 60.0;
static uint8_t  sense_switches;
static HWND     hwnd;
static int      running = 1;
static int      show_terminal;          /* F1 */
static int      halt_noted;
static int      muted;                  /* F2 */
static double   cpu_load;               /* share of the frame budget used */

/* ------------------------------------------------------ on-screen terminal */
static char term[TROWS][TCOLS];
static int  tcol, trow;
static int  input_len;                  /* characters typed on this line */
static unsigned char keyq[256];
static int  kq_head, kq_tail;
static int  idle_polls;                 /* consecutive "no key" status reads */
static int  waiting_key;                /* the program waited for a key this frame */

static void term_clear(void) {
    memset(term, ' ', sizeof term);
    tcol = trow = input_len = 0;
}

static void term_newline(void) {
    tcol = 0;
    if (++trow == TROWS) {
        memmove(term[0], term[1], (TROWS - 1) * TCOLS);
        memset(term[TROWS - 1], ' ', TCOLS);
        trow = TROWS - 1;
    }
}

static void term_putc(uint8_t ch) {
    if (ch == '\r') { tcol = 0; return; }
    if (ch == '\n') { term_newline(); return; }
    if (ch == 8) {
        if (tcol > 0) term[trow][--tcol] = ' ';
        return;
    }
    if (ch == '\t') { do term_putc(' '); while (tcol % 4); return; }
    if (ch < 32 || ch > 126) return;
    if (tcol == TCOLS) term_newline();
    term[trow][tcol++] = (char)ch;
}

static void term_puts(const char *s) { while (*s) term_putc((uint8_t)*s++); }

static void key_push(uint8_t ch) {
    int next = (kq_tail + 1) & 255;
    if (next != kq_head) { keyq[kq_tail] = ch; kq_tail = next; }
}

static int con_avail(void) {
    if (kq_head != kq_tail) { idle_polls = 0; return 1; }
    if (++idle_polls > 64) { waiting_key = 1; g_cpu_idle = 1; }   /* polling for a key */
    return 0;
}

static int con_getc(void) {
    if (kq_head == kq_tail) return 0;
    uint8_t ch = keyq[kq_head];
    kq_head = (kq_head + 1) & 255;
    return ch;
}

static void con_putc(uint8_t ch) { idle_polls = 0; term_putc(ch); }

static const console_io screen_terminal = { con_avail, con_getc, con_putc };

static int accepts_typing(void) {
    return !cpu.halted && (!vdp_display_on() || waiting_key || show_terminal);
}

static void typed_char(unsigned ch) {
    if (!accepts_typing()) return;
    if (ch == '\r' || ch == '\n') {
        term_putc('\r'); term_putc('\n'); input_len = 0; key_push('\r');
    } else if (ch == 8) {
        if (input_len > 0) { term_putc(8); input_len--; key_push(8); }
    } else if (ch == 4 || ch == 26) {   /* Ctrl-D / Ctrl-Z: end of input */
        key_push(4);
    } else if (ch >= 32 && ch < 127) {
        term_putc((uint8_t)ch); input_len++; key_push((uint8_t)ch);
    }
}

/* ------------------------------------------------------------ cartridge */
static int has_ext(const char *p, const char *ext) {
    size_t n = strlen(p), e = strlen(ext);
    return n > e && !_stricmp(p + n - e, ext);
}

static const char *base_name(const char *p) {
    const char *b = p;
    for (const char *s = p; *s; s++) if (*s == '\\' || *s == '/') b = s + 1;
    return b;
}

/* What the console runs after a reset */
enum { BOOT_HOME, BOOT_CART, BOOT_TERMINAL };
static int boot_mode = BOOT_HOME;

static void machine_reset(void) {
    memset(g_mem, 0, sizeof g_mem);
    tape_unmount();
    vdp_reset();
    vdp_seed((uint32_t)GetTickCount() ^ (uint32_t)(uintptr_t)&cpu);
    apu_reset();
    term_clear();
    kq_head = kq_tail = 0;
    idle_polls = waiting_key = halt_noted = 0;
    g_sense = sense_switches;
    memcpy(g_mem, embedded_rom, embedded_rom_len);

    if (boot_mode == BOOT_CART) {
        int ok;
        if (has_ext(cart_path, ".bin") || has_ext(cart_path, ".hex")) {
            memset(g_mem, 0, sizeof g_mem);
            ok = (has_ext(cart_path, ".hex") ? load_hex(cart_path) : load_binary(cart_path, 0)) >= 0;
            if (!ok) memcpy(g_mem, embedded_rom, embedded_rom_len);
        } else {
            ok = tape_mount(cart_path) >= 0;
        }
        if (!ok) {
            term_puts("Cannot read cartridge:\r\n");
            term_puts(base_name(cart_path));
            term_puts("\r\n\r\n");
            boot_mode = BOOT_TERMINAL;
        }
    } else if (boot_mode == BOOT_HOME) {
        tape_mount_mem(shell_os, shell_os_len);
    }
    if (boot_mode == BOOT_TERMINAL) {
        term_puts("OScript terminal. Type statements;\r\n"
                  "Home key: back to the menu.\r\n");
    }
    memset(&cpu, 0, sizeof cpu);
    cpu_reset(&cpu);
}

static void insert_cartridge(const char *path) {
    snprintf(cart_path, sizeof cart_path, "%s", path ? path : "");
    boot_mode = cart_path[0] ? BOOT_CART : BOOT_HOME;
    machine_reset();
}

static void go_home(void)     { boot_mode = BOOT_HOME; cart_path[0] = 0; machine_reset(); }
static void go_terminal(void) { boot_mode = BOOT_TERMINAL; cart_path[0] = 0; machine_reset(); }

/* --------------------------------------------------------- system board */
#define MAX_GAMES 64
static char     games_dir[MAX_PATH + 16];
static char     game_file[MAX_GAMES][MAX_PATH];
static int      game_count;
static char     game_list[MAX_GAMES * 16 + 1];  /* "name\nname\n...\0" for port 71H */
static int      list_pos;
static uint32_t frame_count;
static uint8_t  latch_hi;
static int      pending, pending_game;           /* a boot asked for by the program */
enum { PEND_NONE, PEND_BOOT, PEND_HOME, PEND_TERMINAL };

static int name_cmp(const void *x, const void *y) { return _stricmp((const char *)x, (const char *)y); }

static void scan_games(void) {
    WIN32_FIND_DATAA fd;
    char pattern[MAX_PATH + 32];
    game_count = 0;
    snprintf(pattern, sizeof pattern, "%s\\*.os", games_dir);
    HANDLE h = FindFirstFileA(pattern, &fd);
    if (h != INVALID_HANDLE_VALUE) {
        do {
            if (!(fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) && game_count < MAX_GAMES)
                snprintf(game_file[game_count++], MAX_PATH, "%s", fd.cFileName);
        } while (FindNextFileA(h, &fd));
        FindClose(h);
    }
    qsort(game_file, (size_t)game_count, MAX_PATH, name_cmp);
    char *o = game_list;
    for (int i = 0; i < game_count; i++) {
        const char *n = game_file[i];
        size_t len = strlen(n) - 3;                     /* without ".os" */
        if (len > 12) len = 12;
        for (size_t k = 0; k < len; k++) *o++ = n[k];
        *o++ = '\n';
    }
    *o = 0;
    list_pos = 0;
}

static uint8_t sys_in(uint8_t port) {
    uint32_t secs = frame_count / 60;
    switch (port) {
    case PORT_SYS_LIST: return game_list[list_pos] ? (uint8_t)game_list[list_pos++] : 0;
    case PORT_SYS_FLO:  latch_hi = (uint8_t)(frame_count >> 8); return (uint8_t)frame_count;
    case PORT_SYS_SLO:  latch_hi = (uint8_t)(secs >> 8); return (uint8_t)secs;
    case PORT_SYS_FHI:
    case PORT_SYS_SHI:  return latch_hi;
    default:            return 0;
    }
}

static void sys_out(uint8_t port, uint8_t v) {
    if (port == PORT_SYS_CMD) {
        if (v == 1) scan_games();
        else if (v == 2) pending = PEND_HOME;
        else if (v == 3) pending = PEND_TERMINAL;
    } else if (port == PORT_SYS_BOOT) {
        pending = PEND_BOOT;
        pending_game = v;
    }
    if (pending) g_cpu_idle = 1;                        /* stop the CPU this frame */
}

static const system_io system_board = { sys_in, sys_out };

static void handle_pending(void) {
    int what = pending;
    pending = PEND_NONE;
    if (what == PEND_HOME) go_home();
    else if (what == PEND_TERMINAL) go_terminal();
    else if (what == PEND_BOOT && pending_game < game_count) {
        char path[MAX_PATH * 2 + 16];
        snprintf(path, sizeof path, "%s\\%s", games_dir, game_file[pending_game]);
        insert_cartridge(path);
    }
}

static void open_dialog(void) {
    char file[MAX_PATH] = "";
    OPENFILENAMEA ofn;
    memset(&ofn, 0, sizeof ofn);
    ofn.lStructSize = sizeof ofn;
    ofn.hwndOwner = hwnd;
    ofn.lpstrFilter = "Cartridges (*.os, *.bin, *.hex)\0*.os;*.bin;*.hex\0All files\0*.*\0";
    ofn.lpstrFile = file;
    ofn.nMaxFile = sizeof file;
    ofn.Flags = OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST;
    if (GetOpenFileNameA(&ofn)) insert_cartridge(file);
}

/* ----------------------------------------------------------- controller */
static uint8_t key_pad;                 /* from the keyboard */
static uint8_t script_pad;              /* from --input      */

typedef struct { WORD buttons; BYTE lt, rt; SHORT lx, ly, rx, ry; } xpad_t;
typedef struct { DWORD packet; xpad_t pad; } xstate_t;
typedef DWORD (WINAPI *xinput_get_t)(DWORD, xstate_t *);
static xinput_get_t xinput_get;
static DWORD xinput_retry;

static void xinput_load(void) {
    const char *dlls[] = { "xinput1_4.dll", "xinput1_3.dll", "xinput9_1_0.dll" };
    for (int i = 0; i < 3 && !xinput_get; i++) {
        HMODULE m = LoadLibraryA(dlls[i]);
        if (m) xinput_get = (xinput_get_t)(void *)GetProcAddress(m, "XInputGetState");
    }
}

static uint8_t xinput_pad(void) {
    if (!xinput_get || GetTickCount() < xinput_retry) return 0;
    xstate_t s;
    if (xinput_get(0, &s) != 0) { xinput_retry = GetTickCount() + 1000; return 0; }
    WORD b = s.pad.buttons;
    uint8_t p = 0;
    if (b & 0x0001 || s.pad.ly >  16000) p |= PAD_UP;
    if (b & 0x0002 || s.pad.ly < -16000) p |= PAD_DOWN;
    if (b & 0x0004 || s.pad.lx < -16000) p |= PAD_LEFT;
    if (b & 0x0008 || s.pad.lx >  16000) p |= PAD_RIGHT;
    if (b & 0x0010) p |= PAD_START;
    if (b & 0x0020) p |= PAD_SELECT;
    if (b & 0x1000) p |= PAD_A;                         /* A        */
    if (b & (0x2000 | 0x4000)) p |= PAD_B;              /* B or X   */
    return p;
}

static uint8_t key_bit(WPARAM vk) {
    switch (vk) {
    case VK_UP:     return PAD_UP;
    case VK_DOWN:   return PAD_DOWN;
    case VK_LEFT:   return PAD_LEFT;
    case VK_RIGHT:  return PAD_RIGHT;
    case 'X':       return PAD_A;
    case 'Z':       return PAD_B;
    case VK_RETURN: return PAD_START;
    case VK_TAB: case VK_SHIFT: return PAD_SELECT;
    default:        return 0;
    }
}

/* -------------------------------------------------------------- picture */
static void draw_terminal(int opaque) {
    if (opaque) {
        for (int i = 0; i < VDP_W * VDP_H; i++) fb[i] = 0x000C1428;
    } else {
        for (int i = 0; i < VDP_W * VDP_H; i++) fb[i] = (fb[i] >> 2) & 0x3F3F3F;
    }
    for (int r = 0; r < TROWS; r++)
        for (int c = 0; c < TCOLS; c++) {
            char ch = term[r][c];
            if (ch == ' ') continue;
            const uint8_t *g = vdp_glyph((uint8_t)ch);
            for (int y = 0; y < 8; y++)
                for (int x = 0; x < 8; x++)
                    if (g[y] & (0x80 >> x)) fb[(r * 8 + y) * VDP_W + c * 8 + x] = 0x00C8F0C8;
        }
    if (accepts_typing() && (GetTickCount() / 400) & 1) {       /* cursor */
        for (int y = 6; y < 8; y++)
            for (int x = 1; x < 7; x++)
                fb[(trow * 8 + y) * VDP_W + tcol * 8 + x] = 0x00C8F0C8;
    }
}

static void compose_frame(void) {
    int display = vdp_display_on();
    if (display) vdp_render(fb);
    if (!display) draw_terminal(1);
    else if (cpu.halted || waiting_key || show_terminal) draw_terminal(0);
}

static void present(HDC dc) {
    RECT rc;
    GetClientRect(hwnd, &rc);
    int cw = rc.right, ch = rc.bottom;
    int w = cw, h = cw * VDP_H / VDP_W;                 /* keep the 16:15 shape */
    if (h > ch) { h = ch; w = ch * VDP_W / VDP_H; }
    int x = (cw - w) / 2, y = (ch - h) / 2;

    BITMAPINFO bi;
    memset(&bi, 0, sizeof bi);
    bi.bmiHeader.biSize = sizeof bi.bmiHeader;
    bi.bmiHeader.biWidth = VDP_W;
    bi.bmiHeader.biHeight = -VDP_H;                     /* top-down */
    bi.bmiHeader.biPlanes = 1;
    bi.bmiHeader.biBitCount = 32;
    bi.bmiHeader.biCompression = BI_RGB;
    SetStretchBltMode(dc, COLORONCOLOR);
    StretchDIBits(dc, x, y, w, h, 0, 0, VDP_W, VDP_H, fb, &bi, DIB_RGB_COLORS, SRCCOPY);

    HBRUSH black = (HBRUSH)GetStockObject(BLACK_BRUSH);
    RECT bars[4] = { {0, 0, cw, y}, {0, y + h, cw, ch}, {0, y, x, y + h}, {x + w, y, cw, y + h} };
    for (int i = 0; i < 4; i++) FillRect(dc, &bars[i], black);
}

static void wav_header(FILE *f, uint32_t samples) {
    uint32_t data = samples * 2;
    uint8_t h[44] = { 'R','I','F','F', 0,0,0,0, 'W','A','V','E', 'f','m','t',' ',
                      16,0,0,0, 1,0, 1,0, 0,0,0,0, 0,0,0,0, 2,0, 16,0,
                      'd','a','t','a', 0,0,0,0 };
    uint32_t v[4] = { 36 + data, AUDIO_RATE, AUDIO_RATE * 2, data };
    int at[4] = { 4, 24, 28, 40 };
    for (int i = 0; i < 4; i++)
        for (int b = 0; b < 4; b++) h[at[i] + b] = (uint8_t)(v[i] >> (8 * b));
    fseek(f, 0, SEEK_SET);
    fwrite(h, 1, sizeof h, f);
}

static int save_bmp(const char *path) {
    FILE *f = fopen(path, "wb");
    if (!f) return -1;
    uint32_t size = 54 + VDP_W * VDP_H * 4;
    uint8_t h[54] = { 'B', 'M' };
    #define PUT32(o, v) do { h[o] = (uint8_t)(v); h[o+1] = (uint8_t)((v) >> 8); \
                             h[o+2] = (uint8_t)((v) >> 16); h[o+3] = (uint8_t)((v) >> 24); } while (0)
    PUT32(2, size); PUT32(10, 54); PUT32(14, 40); PUT32(18, VDP_W); PUT32(22, (uint32_t)-VDP_H);
    h[26] = 1; h[28] = 32;
    PUT32(34, VDP_W * VDP_H * 4);
    #undef PUT32
    fwrite(h, 1, sizeof h, f);
    fwrite(fb, 4, VDP_W * VDP_H, f);
    fclose(f);
    return 0;
}

/* ---------------------------------------------------------------- audio */
#define AUDIO_BUFS  6
static HWAVEOUT wave;
static WAVEHDR  wave_hdr[AUDIO_BUFS];
static int16_t  wave_buf[AUDIO_BUFS][AUDIO_FRAME];
static FILE    *wav_out;                /* --wav: record the sound instead */
static uint32_t wav_samples;

static void audio_open(void) {
    WAVEFORMATEX f;
    memset(&f, 0, sizeof f);
    f.wFormatTag = WAVE_FORMAT_PCM;
    f.nChannels = 1;
    f.nSamplesPerSec = AUDIO_RATE;
    f.wBitsPerSample = 16;
    f.nBlockAlign = 2;
    f.nAvgBytesPerSec = AUDIO_RATE * 2;
    if (waveOutOpen(&wave, WAVE_MAPPER, &f, 0, 0, CALLBACK_NULL) != MMSYSERR_NOERROR) {
        wave = NULL;                            /* no sound device: play silently */
        return;
    }
    for (int i = 0; i < AUDIO_BUFS; i++) {
        wave_hdr[i].lpData = (LPSTR)wave_buf[i];
        wave_hdr[i].dwBufferLength = sizeof wave_buf[i];
        waveOutPrepareHeader(wave, &wave_hdr[i], sizeof wave_hdr[i]);
        wave_hdr[i].dwFlags |= WHDR_DONE;       /* free to fill */
    }
    for (int i = 0; i < 2; i++) {               /* a little silence for slack */
        memset(wave_buf[i], 0, sizeof wave_buf[i]);
        wave_hdr[i].dwFlags &= ~(DWORD)WHDR_DONE;
        waveOutWrite(wave, &wave_hdr[i], sizeof wave_hdr[i]);
    }
}

static void audio_frame(void) {
    if (wav_out) {
        int16_t b[AUDIO_FRAME];
        apu_render(b, AUDIO_FRAME, AUDIO_RATE);
        fwrite(b, 2, AUDIO_FRAME, wav_out);
        wav_samples += AUDIO_FRAME;
        return;
    }
    if (!wave) return;
    for (int i = 0; i < AUDIO_BUFS; i++) {
        if (!(wave_hdr[i].dwFlags & WHDR_DONE)) continue;
        apu_render(wave_buf[i], AUDIO_FRAME, AUDIO_RATE);
        if (muted) memset(wave_buf[i], 0, sizeof wave_buf[i]);
        wave_hdr[i].dwFlags &= ~(DWORD)WHDR_DONE;
        waveOutWrite(wave, &wave_hdr[i], sizeof wave_hdr[i]);
        return;
    }
    /* every buffer still queued: we are ahead of the sound card, skip one */
}

static void audio_close(void) {
    if (!wave) return;
    waveOutReset(wave);
    for (int i = 0; i < AUDIO_BUFS; i++) waveOutUnprepareHeader(wave, &wave_hdr[i], sizeof wave_hdr[i]);
    waveOutClose(wave);
    wave = NULL;
}

/* ------------------------------------------------------------ one frame */
static void run_frame(void) {
    uint64_t budget = (uint64_t)(cpu_mhz * 1e6 / 60.0);
    waiting_key = 0;
    g_pad = (uint8_t)(key_pad | xinput_pad() | script_pad);
    if (!cpu.halted) {
        uint64_t start = cpu.cycles, end = start + budget;
        g_cpu_idle = 0;
        while (cpu.cycles < end && !cpu.halted && !g_cpu_idle) cpu_step(&cpu);
        cpu_load = (double)(cpu.cycles - start) / (double)budget;
        if (cpu.halted && !halt_noted) {
            halt_noted = 1;
            term_puts(cpu.a == 0xEE ? "\r\n-- stopped on an error --\r\n"
                                    : "\r\n-- program ended --\r\n");
            term_puts("F5: restart  Ctrl+O: cartridge\r\n");
        }
    } else {
        cpu_load = 0;
    }
    vdp_end_frame();
    frame_count++;
    if (pending) handle_pending();
    audio_frame();
    apu_end_frame();
    compose_frame();
}

static void update_title(void) {
    char t[MAX_PATH * 2 + 128];
    snprintf(t, sizeof t, "ObjASM-8 Console - %s - CPU %d%% of %.0f MHz%s",
             boot_mode == BOOT_CART ? base_name(cart_path) : boot_mode == BOOT_HOME ? "home" : "terminal",
             (int)(cpu_load * 100 + 0.5), cpu_mhz, muted ? " - muted (F2)" : "");
    SetWindowTextA(hwnd, t);
}

/* --------------------------------------------------------------- window */
static LRESULT CALLBACK wndproc(HWND w, UINT msg, WPARAM wp, LPARAM lp) {
    switch (msg) {
    case WM_KEYDOWN:
        if (wp == VK_ESCAPE) { DestroyWindow(w); return 0; }
        if (wp == VK_F5) { machine_reset(); return 0; }
        if (wp == VK_F1) { show_terminal = !show_terminal; return 0; }
        if (wp == VK_F2) { muted = !muted; update_title(); return 0; }
        if (wp == VK_HOME) { go_home(); return 0; }
        if (wp == 'O' && (GetKeyState(VK_CONTROL) & 0x8000)) { open_dialog(); return 0; }
        key_pad |= key_bit(wp);
        return 0;
    case WM_KEYUP:
        key_pad &= (uint8_t)~key_bit(wp);
        return 0;
    case WM_KILLFOCUS:
        key_pad = 0;
        return 0;
    case WM_CHAR:
        if (wp == 15) return 0;                         /* Ctrl+O */
        typed_char((unsigned)wp);
        return 0;
    case WM_DROPFILES: {
        char file[MAX_PATH];
        if (DragQueryFileA((HDROP)wp, 0, file, sizeof file)) insert_cartridge(file);
        DragFinish((HDROP)wp);
        SetForegroundWindow(w);
        return 0;
    }
    case WM_ERASEBKGND:
        return 1;
    case WM_PAINT: {
        PAINTSTRUCT ps;
        HDC dc = BeginPaint(w, &ps);
        present(dc);
        EndPaint(w, &ps);
        return 0;
    }
    case WM_DESTROY:
        running = 0;
        PostQuitMessage(0);
        return 0;
    }
    return DefWindowProcA(w, msg, wp, lp);
}

/* scripted controller for --shot: "frame:buttons,frame:buttons" (hex) */
static struct { int frame; uint8_t pad; } script[64];
static int script_n;

static void parse_script(const char *s) {
    while (*s && script_n < 64) {
        char *end;
        long f = strtol(s, &end, 10);
        if (*end != ':') break;
        script[script_n].frame = (int)f;
        script[script_n].pad = (uint8_t)strtoul(end + 1, &end, 16);
        script_n++;
        s = (*end == ',') ? end + 1 : end;
    }
}

static void usage(void) {
    MessageBoxA(NULL,
        "usage: objasm8-console [options] [cartridge.os | program.bin | program.hex]\n"
        "  (no cartridge: the system menu)\n\n"
        "  --terminal      start in the OScript terminal\n"
        "  -c MHz          CPU clock (default 60)\n"
        "  -s byte         sense switches (hex)\n"
        "  --shot f.bmp N  run N frames, save the picture, exit\n"
        "  --input LIST    scripted controller for --shot: frame:buttons,...\n"
        "  --wav file.wav  with --shot: record the sound\n\n"
        "Keys: arrows = pad, X = A, Z = B, Enter = START, Tab = SELECT\n"
        "Home: system menu, F1 terminal, F2 sound on/off, F5 reset,\n"
        "Ctrl+O open cartridge, Esc quit",
        "ObjASM-8 Console", MB_OK | MB_ICONINFORMATION);
    exit(2);
}

int main(int argc, char **argv) {
    const char *shot = NULL;
    int shot_frames = 0;
    for (int i = 1; i < argc; i++) {
        const char *a = argv[i];
        if (!strcmp(a, "-c") && i + 1 < argc) {
            cpu_mhz = atof(argv[++i]);
            if (cpu_mhz < 0.5 || cpu_mhz > 400) usage();
        } else if (!strcmp(a, "-s") && i + 1 < argc) {
            sense_switches = (uint8_t)strtoul(argv[++i], NULL, 16);
        } else if (!strcmp(a, "--shot") && i + 2 < argc) {
            shot = argv[++i];
            shot_frames = atoi(argv[++i]);
        } else if (!strcmp(a, "--terminal")) {
            boot_mode = BOOT_TERMINAL;
        } else if (!strcmp(a, "--wav") && i + 1 < argc) {
            wav_out = fopen(argv[++i], "wb");
            if (wav_out) wav_header(wav_out, 0);
        } else if (!strcmp(a, "--input") && i + 1 < argc) {
            parse_script(argv[++i]);
        } else if (a[0] == '-') {
            usage();
        } else {
            snprintf(cart_path, sizeof cart_path, "%s", a);
        }
    }

    {                                   /* the games folder next to the program */
        char exe[MAX_PATH];
        GetModuleFileNameA(NULL, exe, sizeof exe);
        char *slash = strrchr(exe, '\\');
        if (slash) *slash = 0;
        snprintf(games_dir, sizeof games_dir, "%s\\games", exe);
    }
    scan_games();
    if (cart_path[0]) boot_mode = BOOT_CART;
    g_vdp_live = 1;
    g_console_io = &screen_terminal;
    g_system_io = &system_board;
    machine_reset();

    if (shot) {                         /* headless: run, save, exit */
        for (int f = 0; f < shot_frames; f++) {
            for (int k = 0; k < script_n; k++) if (script[k].frame == f) script_pad = script[k].pad;
            run_frame();
        }
        int rc = save_bmp(shot);
        if (wav_out) { wav_header(wav_out, wav_samples); fclose(wav_out); }
        printf("frames=%d halted=%d A=%02X cpu=%.0f%%\n", shot_frames, cpu.halted, cpu.a, cpu_load * 100);
        for (int r = 0; r < TROWS; r++) {           /* terminal text, for logs */
            int n = TCOLS;
            while (n > 0 && term[r][n - 1] == ' ') n--;
            if (n) printf("| %.*s\n", n, term[r]);
        }
        return rc ? 1 : (cpu.halted && cpu.a == 0xEE ? 1 : 0);
    }

    xinput_load();
    audio_open();
    WNDCLASSA wc;
    memset(&wc, 0, sizeof wc);
    wc.style = CS_HREDRAW | CS_VREDRAW;
    wc.lpfnWndProc = wndproc;
    wc.hInstance = GetModuleHandleA(NULL);
    wc.hCursor = LoadCursor(NULL, IDC_ARROW);
    wc.hIcon = LoadIcon(NULL, IDI_APPLICATION);
    wc.lpszClassName = "ObjASM8Console";
    RegisterClassA(&wc);
    RECT r = { 0, 0, VDP_W * SCALE, VDP_H * SCALE };
    AdjustWindowRect(&r, WS_OVERLAPPEDWINDOW, FALSE);
    hwnd = CreateWindowA(wc.lpszClassName, "ObjASM-8 Console", WS_OVERLAPPEDWINDOW,
                         CW_USEDEFAULT, CW_USEDEFAULT, r.right - r.left, r.bottom - r.top,
                         NULL, NULL, wc.hInstance, NULL);
    DragAcceptFiles(hwnd, TRUE);
    ShowWindow(hwnd, SW_SHOW);

    timeBeginPeriod(1);
    LARGE_INTEGER freq, next, now;
    QueryPerformanceFrequency(&freq);
    QueryPerformanceCounter(&next);
    int frame = 0;
    while (running) {
        MSG m;
        while (PeekMessageA(&m, NULL, 0, 0, PM_REMOVE)) {
            if (m.message == WM_QUIT) running = 0;
            TranslateMessage(&m);
            DispatchMessageA(&m);
        }
        if (!running) break;
        run_frame();
        HDC dc = GetDC(hwnd);
        present(dc);
        ReleaseDC(hwnd, dc);
        if (++frame % 30 == 0) update_title();

        next.QuadPart += freq.QuadPart / 60;            /* 60 frames a second */
        QueryPerformanceCounter(&now);
        if (now.QuadPart > next.QuadPart + freq.QuadPart / 4) next = now;  /* fell behind */
        while (now.QuadPart < next.QuadPart) {
            LONGLONG ms = (next.QuadPart - now.QuadPart) * 1000 / freq.QuadPart;
            Sleep(ms > 1 ? (DWORD)(ms - 1) : 0);
            QueryPerformanceCounter(&now);
        }
    }
    timeEndPeriod(1);
    audio_close();
    tape_unmount();
    return 0;
}
