/* cpu8080.c - Intel 8080 instruction set, including undocumented aliases */
#include "cpu8080.h"

static const uint8_t CYCLES[256] = {
    4,10,7,5,5,5,7,4,4,10,7,5,5,5,7,4,   4,10,7,5,5,5,7,4,4,10,7,5,5,5,7,4,
    4,10,16,5,5,5,7,4,4,10,16,5,5,5,7,4, 4,10,13,5,10,10,10,4,4,10,13,5,5,5,7,4,
    5,5,5,5,5,5,7,5,5,5,5,5,5,5,7,5,     5,5,5,5,5,5,7,5,5,5,5,5,5,5,7,5,
    5,5,5,5,5,5,7,5,5,5,5,5,5,5,7,5,     7,7,7,7,7,7,7,7,5,5,5,5,5,5,7,5,
    4,4,4,4,4,4,7,4,4,4,4,4,4,4,7,4,     4,4,4,4,4,4,7,4,4,4,4,4,4,4,7,4,
    4,4,4,4,4,4,7,4,4,4,4,4,4,4,7,4,     4,4,4,4,4,4,7,4,4,4,4,4,4,4,7,4,
    5,10,10,10,11,11,7,11,5,10,10,10,11,17,7,11,
    5,10,10,10,11,11,7,11,5,10,10,10,11,17,7,11,
    5,10,10,18,11,11,7,11,5,5,10,4,11,17,7,11,
    5,10,10,4,11,11,7,11,5,5,10,4,11,17,7,11,
};

static uint8_t rd(cpu8080 *c, uint16_t a) {
    uint8_t v = bus_read(a);
    c->addr_bus = a; c->data_bus = v; c->status |= ST_MEMR;
    return v;
}
static void wr(cpu8080 *c, uint16_t a, uint8_t v) {
    bus_write(a, v);
    c->addr_bus = a; c->data_bus = v; c->status &= ~ST_WO;  /* WO is active low */
}
static uint8_t fetch(cpu8080 *c) { return rd(c, c->pc++); }
static uint16_t fetch16(cpu8080 *c) { uint16_t lo = fetch(c); return lo | (uint16_t)fetch(c) << 8; }

#define BC ((uint16_t)(c->b << 8 | c->c))
#define DE ((uint16_t)(c->d << 8 | c->e))
#define HL ((uint16_t)(c->h << 8 | c->l))
static void set_bc(cpu8080 *c, uint16_t v) { c->b = v >> 8; c->c = (uint8_t)v; }
static void set_de(cpu8080 *c, uint16_t v) { c->d = v >> 8; c->e = (uint8_t)v; }
static void set_hl(cpu8080 *c, uint16_t v) { c->h = v >> 8; c->l = (uint8_t)v; }

static void push16(cpu8080 *c, uint16_t v) {
    c->status |= ST_STACK;
    wr(c, --c->sp, v >> 8);
    wr(c, --c->sp, (uint8_t)v);
}
static uint16_t pop16(cpu8080 *c) {
    c->status |= ST_STACK;
    uint16_t lo = rd(c, c->sp++);
    return lo | (uint16_t)rd(c, c->sp++) << 8;
}

static int parity(uint8_t v) { v ^= v >> 4; v ^= v >> 2; v ^= v >> 1; return !(v & 1); }
static void szp(cpu8080 *c, uint8_t v) { c->fs = v >> 7; c->fz = v == 0; c->fp = parity(v); }

uint8_t cpu_flags(const cpu8080 *c) {
    return (uint8_t)(c->fs << 7 | c->fz << 6 | c->fac << 4 | c->fp << 2 | 0x02 | c->fcy);
}
static void set_flags(cpu8080 *c, uint8_t f) {
    c->fs = f >> 7 & 1; c->fz = f >> 6 & 1; c->fac = f >> 4 & 1; c->fp = f >> 2 & 1; c->fcy = f & 1;
}

static uint8_t getr(cpu8080 *c, int r) {
    switch (r) {
    case 0: return c->b; case 1: return c->c; case 2: return c->d; case 3: return c->e;
    case 4: return c->h; case 5: return c->l; case 6: return rd(c, HL); default: return c->a;
    }
}
static void setr(cpu8080 *c, int r, uint8_t v) {
    switch (r) {
    case 0: c->b = v; break; case 1: c->c = v; break; case 2: c->d = v; break;
    case 3: c->e = v; break; case 4: c->h = v; break; case 5: c->l = v; break;
    case 6: wr(c, HL, v); break; default: c->a = v;
    }
}
static uint16_t getrp(cpu8080 *c, int rp) {
    switch (rp) { case 0: return BC; case 1: return DE; case 2: return HL; default: return c->sp; }
}
static void setrp(cpu8080 *c, int rp, uint16_t v) {
    switch (rp) {
    case 0: set_bc(c, v); break; case 1: set_de(c, v); break;
    case 2: set_hl(c, v); break; default: c->sp = v;
    }
}

/* ---------------------------------------------------------------- ALU --- */
static void alu_add(cpu8080 *c, uint8_t v, int carry) {
    uint16_t r = c->a + v + carry;
    c->fac = ((c->a & 0xF) + (v & 0xF) + carry) > 0xF;
    c->fcy = r >> 8; c->a = (uint8_t)r; szp(c, c->a);
}
static uint8_t alu_sub(cpu8080 *c, uint8_t v, int borrow) {
    uint16_t r = (uint16_t)(c->a - v - borrow);
    c->fac = ((c->a & 0xF) + (~v & 0xF) + !borrow) > 0xF;
    c->fcy = (r >> 8) & 1; szp(c, (uint8_t)r);
    return (uint8_t)r;
}
static void alu(cpu8080 *c, int op, uint8_t v) {
    switch (op) {
    case 0: alu_add(c, v, 0); break;                        /* ADD */
    case 1: alu_add(c, v, c->fcy); break;                   /* ADC */
    case 2: c->a = alu_sub(c, v, 0); break;                 /* SUB */
    case 3: c->a = alu_sub(c, v, c->fcy); break;            /* SBB */
    case 4: c->fac = ((c->a | v) & 0x08) != 0;              /* ANA */
            c->a &= v; c->fcy = 0; szp(c, c->a); break;
    case 5: c->a ^= v; c->fcy = c->fac = 0; szp(c, c->a); break;  /* XRA */
    case 6: c->a |= v; c->fcy = c->fac = 0; szp(c, c->a); break;  /* ORA */
    default: alu_sub(c, v, 0); break;                       /* CMP */
    }
}
static void daa(cpu8080 *c) {
    uint8_t corr = 0; int cy = c->fcy;
    uint8_t lo = c->a & 0xF, hi = c->a >> 4;
    if (lo > 9 || c->fac) corr |= 0x06;
    if (hi > 9 || c->fcy || (hi >= 9 && lo > 9)) { corr |= 0x60; cy = 1; }
    alu_add(c, corr, 0);
    c->fcy = cy;
}
static int cond(cpu8080 *c, int cc) {
    switch (cc) {
    case 0: return !c->fz; case 1: return c->fz; case 2: return !c->fcy; case 3: return c->fcy;
    case 4: return !c->fp; case 5: return c->fp; case 6: return !c->fs; default: return c->fs;
    }
}

void cpu_reset(cpu8080 *c) {
    c->pc = 0; c->halted = 0; c->inte = 0; c->status = 0;
}

int cpu_step(cpu8080 *c) {
    if (c->halted) { c->status = ST_HLTA | ST_WO; return 4; }
    c->status = ST_M1 | ST_WO;
    uint8_t op = fetch(c);
    int cyc = CYCLES[op];
    c->instructions++;

    if (op >= 0x40 && op < 0x80) {                          /* MOV / HLT */
        if (op == 0x76) { c->halted = 1; c->status |= ST_HLTA; }
        else setr(c, op >> 3 & 7, getr(c, op & 7));
    } else if (op >= 0x80 && op < 0xC0) {                   /* ALU r */
        alu(c, op >> 3 & 7, getr(c, op & 7));
    } else {
        int r = op >> 3 & 7, rp = op >> 4 & 3;
        uint16_t t;
        switch (op) {
        case 0x00: case 0x08: case 0x10: case 0x18: case 0x20: case 0x28: case 0x30: case 0x38: break;
        case 0x01: case 0x11: case 0x21: case 0x31: setrp(c, rp, fetch16(c)); break;           /* LXI */
        case 0x09: case 0x19: case 0x29: case 0x39: {                                         /* DAD */
            uint32_t s = (uint32_t)HL + getrp(c, rp);
            c->fcy = s >> 16; set_hl(c, (uint16_t)s); break; }
        case 0x03: case 0x13: case 0x23: case 0x33: setrp(c, rp, getrp(c, rp) + 1); break;   /* INX */
        case 0x0B: case 0x1B: case 0x2B: case 0x3B: setrp(c, rp, getrp(c, rp) - 1); break;   /* DCX */
        case 0x02: wr(c, BC, c->a); break;                                                   /* STAX */
        case 0x12: wr(c, DE, c->a); break;
        case 0x0A: c->a = rd(c, BC); break;                                                  /* LDAX */
        case 0x1A: c->a = rd(c, DE); break;
        case 0x22: t = fetch16(c); wr(c, t, c->l); wr(c, t + 1, c->h); break;                /* SHLD */
        case 0x2A: t = fetch16(c); c->l = rd(c, t); c->h = rd(c, t + 1); break;              /* LHLD */
        case 0x32: wr(c, fetch16(c), c->a); break;                                           /* STA */
        case 0x3A: c->a = rd(c, fetch16(c)); break;                                          /* LDA */
        case 0x04: case 0x0C: case 0x14: case 0x1C: case 0x24: case 0x2C: case 0x34: case 0x3C: { /* INR */
            uint8_t v = getr(c, r) + 1; c->fac = (v & 0xF) == 0; szp(c, v); setr(c, r, v); break; }
        case 0x05: case 0x0D: case 0x15: case 0x1D: case 0x25: case 0x2D: case 0x35: case 0x3D: { /* DCR */
            uint8_t v = getr(c, r) - 1; c->fac = (v & 0xF) != 0xF; szp(c, v); setr(c, r, v); break; }
        case 0x06: case 0x0E: case 0x16: case 0x1E: case 0x26: case 0x2E: case 0x36: case 0x3E: /* MVI */
            setr(c, r, fetch(c)); break;
        case 0x07: c->fcy = c->a >> 7; c->a = (uint8_t)(c->a << 1 | c->fcy); break;          /* RLC */
        case 0x0F: c->fcy = c->a & 1; c->a = (uint8_t)(c->a >> 1 | c->fcy << 7); break;      /* RRC */
        case 0x17: { int cy = c->fcy; c->fcy = c->a >> 7; c->a = (uint8_t)(c->a << 1 | cy); break; } /* RAL */
        case 0x1F: { int cy = c->fcy; c->fcy = c->a & 1; c->a = (uint8_t)(c->a >> 1 | cy << 7); break; } /* RAR */
        case 0x27: daa(c); break;
        case 0x2F: c->a = ~c->a; break;                                                       /* CMA */
        case 0x37: c->fcy = 1; break;                                                         /* STC */
        case 0x3F: c->fcy = !c->fcy; break;                                                   /* CMC */
        case 0xC6: case 0xCE: case 0xD6: case 0xDE: case 0xE6: case 0xEE: case 0xF6: case 0xFE:
            alu(c, r, fetch(c)); break;                                                       /* ALU imm */
        case 0xC3: case 0xCB: c->pc = fetch16(c); break;                                      /* JMP */
        case 0xC2: case 0xCA: case 0xD2: case 0xDA: case 0xE2: case 0xEA: case 0xF2: case 0xFA:
            t = fetch16(c); if (cond(c, r)) c->pc = t; break;                                 /* Jcc */
        case 0xCD: case 0xDD: case 0xED: case 0xFD:                                           /* CALL */
            t = fetch16(c); push16(c, c->pc); c->pc = t; break;
        case 0xC4: case 0xCC: case 0xD4: case 0xDC: case 0xE4: case 0xEC: case 0xF4: case 0xFC:
            t = fetch16(c); if (cond(c, r)) { push16(c, c->pc); c->pc = t; cyc += 6; } break; /* Ccc */
        case 0xC9: case 0xD9: c->pc = pop16(c); break;                                        /* RET */
        case 0xC0: case 0xC8: case 0xD0: case 0xD8: case 0xE0: case 0xE8: case 0xF0: case 0xF8:
            if (cond(c, r)) { c->pc = pop16(c); cyc += 6; } break;                            /* Rcc */
        case 0xC7: case 0xCF: case 0xD7: case 0xDF: case 0xE7: case 0xEF: case 0xF7: case 0xFF:
            push16(c, c->pc); c->pc = (uint16_t)(r << 3); break;                              /* RST */
        case 0xC5: case 0xD5: case 0xE5: push16(c, getrp(c, rp)); break;                     /* PUSH */
        case 0xF5: push16(c, (uint16_t)(c->a << 8 | cpu_flags(c))); break;
        case 0xC1: case 0xD1: case 0xE1: setrp(c, rp, pop16(c)); break;                      /* POP */
        case 0xF1: t = pop16(c); c->a = t >> 8; set_flags(c, (uint8_t)t); break;
        case 0xE3: t = pop16(c); push16(c, HL); set_hl(c, t); break;                         /* XTHL */
        case 0xE9: c->pc = HL; break;                                                         /* PCHL */
        case 0xF9: c->sp = HL; break;                                                         /* SPHL */
        case 0xEB: t = HL; set_hl(c, DE); set_de(c, t); break;                               /* XCHG */
        case 0xDB: { uint8_t p = fetch(c); c->a = bus_in(p); c->status |= ST_INP;            /* IN */
                     c->addr_bus = (uint16_t)(p << 8 | p); c->data_bus = c->a; break; }
        case 0xD3: { uint8_t p = fetch(c); bus_out(p, c->a); c->status |= ST_OUT;            /* OUT */
                     c->addr_bus = (uint16_t)(p << 8 | p); c->data_bus = c->a; break; }
        case 0xF3: c->inte = 0; break;                                                        /* DI */
        case 0xFB: c->inte = 1; break;                                                        /* EI */
        }
    }
    c->cycles += cyc;
    return cyc;
}
