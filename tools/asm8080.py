#!/usr/bin/env python3
"""
asm8080 - two-pass Intel 8080 assembler for the ObjASM-8 project.

Features
  * Intel 8080 mnemonics (MOV, MVI, LXI, DAD, JMP, CALL, RST ...)
  * INCLUDE "file"            - source modules
  * MODULE name / ENDMODULE   - names the module that owns following symbols
  * .local labels             - scoped to the previous global label
  * ORG, EQU, DB, DW, DS, END
  * expressions: + - * / % & | ^ ~ << >> ( ), $ (location), 'c',
    LOW(x), HIGH(x); numbers 123, 0FFH, 0x1F, $1F, 1010B
Outputs: binary image (-o), Intel HEX (-x), listing (-l), symbol map (-s)
"""
import argparse
import os
import re
import sys

REGS = {'B': 0, 'C': 1, 'D': 2, 'E': 3, 'H': 4, 'L': 5, 'M': 6, 'A': 7}
RP = {'B': 0, 'D': 1, 'H': 2, 'SP': 3}
RP_STACK = {'B': 0, 'D': 1, 'H': 2, 'PSW': 3}

IMPLIED = {
    'NOP': 0x00, 'RLC': 0x07, 'RRC': 0x0F, 'RAL': 0x17, 'RAR': 0x1F,
    'DAA': 0x27, 'CMA': 0x2F, 'STC': 0x37, 'CMC': 0x3F, 'HLT': 0x76,
    'RET': 0xC9, 'XCHG': 0xEB, 'XTHL': 0xE3, 'PCHL': 0xE9, 'SPHL': 0xF9,
    'DI': 0xF3, 'EI': 0xFB,
    'RNZ': 0xC0, 'RZ': 0xC8, 'RNC': 0xD0, 'RC': 0xD8,
    'RPO': 0xE0, 'RPE': 0xE8, 'RP': 0xF0, 'RM': 0xF8,
}
ALU_REG = {'ADD': 0x80, 'ADC': 0x88, 'SUB': 0x90, 'SBB': 0x98,
           'ANA': 0xA0, 'XRA': 0xA8, 'ORA': 0xB0, 'CMP': 0xB8}
ALU_IMM = {'ADI': 0xC6, 'ACI': 0xCE, 'SUI': 0xD6, 'SBI': 0xDE,
           'ANI': 0xE6, 'XRI': 0xEE, 'ORI': 0xF6, 'CPI': 0xFE}
ADDR16 = {'JMP': 0xC3, 'JNZ': 0xC2, 'JZ': 0xCA, 'JNC': 0xD2, 'JC': 0xDA,
          'JPO': 0xE2, 'JPE': 0xEA, 'JP': 0xF2, 'JM': 0xFA,
          'CALL': 0xCD, 'CNZ': 0xC4, 'CZ': 0xCC, 'CNC': 0xD4, 'CC': 0xDC,
          'CPO': 0xE4, 'CPE': 0xEC, 'CP': 0xF4, 'CM': 0xFC,
          'LDA': 0x3A, 'STA': 0x32, 'LHLD': 0x2A, 'SHLD': 0x22}
RP_OPS = {'DAD': 0x09, 'INX': 0x03, 'DCX': 0x0B}

INSTR_SIZE = {}
for m in IMPLIED: INSTR_SIZE[m] = 1
for m in ALU_REG: INSTR_SIZE[m] = 1
for m in ALU_IMM: INSTR_SIZE[m] = 2
for m in ADDR16: INSTR_SIZE[m] = 3
for m in RP_OPS: INSTR_SIZE[m] = 1
INSTR_SIZE.update({'MOV': 1, 'MVI': 2, 'INR': 1, 'DCR': 1, 'LXI': 3,
                   'PUSH': 1, 'POP': 1, 'LDAX': 1, 'STAX': 1, 'RST': 1,
                   'IN': 2, 'OUT': 2})


class AsmError(Exception):
    pass


class Line:
    __slots__ = ('file', 'num', 'text', 'module')

    def __init__(self, file, num, text, module):
        self.file, self.num, self.text, self.module = file, num, text, module


def strip_comment(s):
    out, q = [], None
    for ch in s:
        if q:
            out.append(ch)
            if ch == q:
                q = None
        elif ch in "'\"":
            q = ch
            out.append(ch)
        elif ch == ';':
            break
        else:
            out.append(ch)
    return ''.join(out).rstrip()


def split_operands(s):
    parts, cur, q = [], [], None
    for ch in s:
        if q:
            cur.append(ch)
            if ch == q:
                q = None
        elif ch in "'\"":
            q = ch
            cur.append(ch)
        elif ch == ',':
            parts.append(''.join(cur).strip())
            cur = []
        else:
            cur.append(ch)
    if cur or parts:
        parts.append(''.join(cur).strip())
    return [p for p in parts if p != ''] if parts != [''] else []


def load_source(path, seen=None, module='main'):
    """Read a file, expanding INCLUDE directives into one line list."""
    seen = seen or []
    path = os.path.abspath(path)
    if path in seen:
        raise AsmError(f'recursive INCLUDE of {path}')
    lines = []
    with open(path) as f:
        for n, raw in enumerate(f, 1):
            text = strip_comment(raw.rstrip('\n'))
            m = re.match(r'\s*INCLUDE\s+["\']?([^"\']+)["\']?\s*$', text, re.I)
            if m:
                inc = os.path.join(os.path.dirname(path), m.group(1))
                lines.extend(load_source(inc, seen + [path], module))
                continue
            m = re.match(r'\s*MODULE\s+(\w+)\s*$', text, re.I)
            if m:
                module = m.group(1)
            lines.append(Line(path, n, text, module))
    return lines


TOKEN_RE = re.compile(r"""
    (?P<ws>\s+)
  | (?P<chr>'(?:[^'\\]|\\.)'|"(?:[^"\\]|\\.)")
  | (?P<hex1>0[xX][0-9A-Fa-f]+)
  | (?P<hex2>\$[0-9A-Fa-f]+)
  | (?P<hex3>[0-9][0-9A-Fa-f]*[Hh](?![\w]))
  | (?P<bin>[01]+[Bb](?![\w]))
  | (?P<dec>[0-9]+)
  | (?P<func>(?:LOW|HIGH)(?=\s*\())
  | (?P<ident>\.?[A-Za-z_][\w.]*)
  | (?P<pc>\$)
  | (?P<op><<|>>|[-+*/%&|^~()])
""", re.X | re.I)

ESCAPES = {'n': 10, 'r': 13, 't': 9, '0': 0, '\\': 92, "'": 39, '"': 34}


class Assembler:
    def __init__(self, lines):
        self.lines = lines
        self.symbols = {}         # name -> value
        self.sym_module = {}      # name -> module
        self.pc = 0
        self.scope = ''
        self.final = False
        self.unresolved = False
        self.image = {}
        self.listing = []

    # ---------------------------------------------------------- symbols --
    def qualify(self, name):
        if name.startswith('.'):
            return self.scope + name
        return name

    def define(self, name, value, line):
        name = self.qualify(name)
        key = name.upper()
        if not self.final and key in self.symbols and self.pass_no == 1:
            raise AsmError(f'duplicate symbol {name}')
        self.symbols[key] = value
        self.sym_module[key] = (line.module, name)

    # -------------------------------------------------------- expression --
    def eval(self, expr):
        expr = expr.strip()
        out = []
        pos = 0
        while pos < len(expr):
            m = TOKEN_RE.match(expr, pos)
            if not m:
                raise AsmError(f'bad expression: {expr}')
            pos = m.end()
            kind = m.lastgroup
            t = m.group()
            if kind == 'ws':
                continue
            if kind == 'chr':
                body = t[1:-1]
                v = ESCAPES.get(body[1], ord(body[1])) if body[0] == '\\' else ord(body)
                out.append(str(v))
            elif kind == 'hex1':
                out.append(str(int(t[2:], 16)))
            elif kind == 'hex2':
                out.append(str(int(t[1:], 16)))
            elif kind == 'hex3':
                out.append(str(int(t[:-1], 16)))
            elif kind == 'bin':
                out.append(str(int(t[:-1], 2)))
            elif kind == 'dec':
                out.append(str(int(t)))
            elif kind == 'func':
                out.append('_' + t.upper())
            elif kind == 'ident':
                key = self.qualify(t).upper()
                if key in self.symbols:
                    out.append(str(self.symbols[key]))
                elif self.final:
                    raise AsmError(f'undefined symbol {t}')
                else:
                    self.unresolved = True
                    out.append('0')
            elif kind == 'pc':
                out.append(str(self.pc))
            else:
                out.append({'/': '//'}.get(t, t))
        try:
            return int(eval(' '.join(out), {'__builtins__': {}},
                            {'_LOW': lambda v: v & 0xFF,
                             '_HIGH': lambda v: (v >> 8) & 0xFF}))
        except Exception:
            raise AsmError(f'bad expression: {expr}')

    def byte(self, expr):
        v = self.eval(expr)
        if self.final and not -128 <= v <= 255:
            raise AsmError(f'value out of byte range: {expr} = {v}')
        return v & 0xFF

    def word(self, expr):
        v = self.eval(expr)
        if self.final and not -32768 <= v <= 65535:
            raise AsmError(f'value out of word range: {expr} = {v}')
        return v & 0xFFFF

    # ---------------------------------------------------------- encoding --
    def reg(self, s):
        r = s.strip().upper()
        if r not in REGS:
            raise AsmError(f'bad register {s}')
        return REGS[r]

    def encode(self, mn, ops):
        def need(n):
            if len(ops) != n:
                raise AsmError(f'{mn} expects {n} operand(s)')
        if mn in IMPLIED:
            need(0); return [IMPLIED[mn]]
        if mn == 'MOV':
            need(2)
            d, s = self.reg(ops[0]), self.reg(ops[1])
            if d == 6 and s == 6:
                raise AsmError('MOV M,M is not valid')
            return [0x40 | d << 3 | s]
        if mn == 'MVI':
            need(2); return [0x06 | self.reg(ops[0]) << 3, self.byte(ops[1])]
        if mn == 'INR':
            need(1); return [0x04 | self.reg(ops[0]) << 3]
        if mn == 'DCR':
            need(1); return [0x05 | self.reg(ops[0]) << 3]
        if mn in ALU_REG:
            need(1); return [ALU_REG[mn] | self.reg(ops[0])]
        if mn in ALU_IMM:
            need(1); return [ALU_IMM[mn], self.byte(ops[0])]
        if mn in ADDR16:
            need(1); w = self.word(ops[0]); return [ADDR16[mn], w & 0xFF, w >> 8]
        if mn == 'LXI':
            need(2)
            rp = ops[0].upper()
            if rp not in RP: raise AsmError(f'bad register pair {ops[0]}')
            w = self.word(ops[1]); return [0x01 | RP[rp] << 4, w & 0xFF, w >> 8]
        if mn in RP_OPS:
            need(1)
            rp = ops[0].upper()
            if rp not in RP: raise AsmError(f'bad register pair {ops[0]}')
            return [RP_OPS[mn] | RP[rp] << 4]
        if mn in ('PUSH', 'POP'):
            need(1)
            rp = ops[0].upper()
            if rp not in RP_STACK: raise AsmError(f'bad register pair {ops[0]}')
            return [(0xC5 if mn == 'PUSH' else 0xC1) | RP_STACK[rp] << 4]
        if mn in ('LDAX', 'STAX'):
            need(1)
            rp = ops[0].upper()
            if rp not in ('B', 'D'): raise AsmError(f'{mn} needs B or D')
            base = 0x0A if mn == 'LDAX' else 0x02
            return [base | (0x10 if rp == 'D' else 0)]
        if mn == 'RST':
            need(1); n = self.eval(ops[0])
            if self.final and not 0 <= n <= 7: raise AsmError('RST 0..7')
            return [0xC7 | (n & 7) << 3]
        if mn == 'IN':
            need(1); return [0xDB, self.byte(ops[0])]
        if mn == 'OUT':
            need(1); return [0xD3, self.byte(ops[0])]
        raise AsmError(f'unknown mnemonic {mn}')

    def data_bytes(self, ops):
        out = []
        for op in ops:
            if len(op) >= 2 and op[0] in '"\'' and op[-1] == op[0] and len(op) != 3:
                body, i = op[1:-1], 0
                while i < len(body):
                    if body[i] == '\\' and i + 1 < len(body):
                        out.append(ESCAPES.get(body[i + 1], ord(body[i + 1]))); i += 2
                    else:
                        out.append(ord(body[i])); i += 1
            else:
                out.append(self.byte(op))
        return out

    # -------------------------------------------------------------- pass --
    def run_pass(self, pass_no, final):
        self.pass_no, self.final = pass_no, final
        self.pc, self.scope = 0, ''
        self.unresolved = False
        if final:
            self.image, self.listing = {}, []
        for line in self.lines:
            try:
                self.do_line(line)
            except AsmError as e:
                raise AsmError(f'{os.path.relpath(line.file)}:{line.num}: {e}')

    def do_line(self, line):
        text = line.text
        if not text.strip():
            if self.final: self.listing.append((None, [], line))
            return
        label = None
        m = re.match(r'^(\.?[A-Za-z_][\w.]*):', text)
        if m:
            label = m.group(1)
            text = text[m.end():]
        else:
            m = re.match(r'^(\.?[A-Za-z_][\w.]*)\s+(EQU|SET)\s+(.*)$', text, re.I)
            if m:
                v = self.eval(m.group(3))
                self.define(m.group(1), v, line)
                if self.final: self.listing.append((v, [], line))
                return
        if label:
            if not label.startswith('.'):
                self.scope = label
            self.define(label, self.pc, line)
        parts = text.strip().split(None, 1)
        if not parts:
            if self.final: self.listing.append((self.pc, [], line))
            return
        mn = parts[0].upper()
        ops = split_operands(parts[1]) if len(parts) > 1 else []
        start = self.pc
        code = []
        if mn == 'ORG':
            self.pc = self.word(ops[0]); start = self.pc
        elif mn in ('DB', 'DEFB', 'DEFM'):
            code = self.data_bytes(ops)
        elif mn in ('DW', 'DEFW'):
            for op in ops:
                w = self.word(op); code += [w & 0xFF, w >> 8]
        elif mn in ('DS', 'DEFS'):
            before, self.unresolved = self.unresolved, False
            n = self.eval(ops[0])
            if self.unresolved:
                raise AsmError('DS size must be known in pass 1')
            self.unresolved = before
            self.pc += n
        elif mn in ('MODULE', 'ENDMODULE'):
            pass
        elif mn == 'END':
            if self.final: self.listing.append((self.pc, [], line))
            return
        elif mn in INSTR_SIZE:
            code = self.encode(mn, ops) if self.final else [0] * INSTR_SIZE[mn]
        else:
            raise AsmError(f'unknown mnemonic {parts[0]}')
        if code:
            if self.final:
                for i, b in enumerate(code):
                    a = (self.pc + i) & 0xFFFF
                    if a in self.image:
                        raise AsmError(f'overlapping code at {a:04X}H')
                    self.image[a] = b
            self.pc += len(code)
        if self.final:
            self.listing.append((start, code, line))

    def assemble(self):
        self.run_pass(1, False)
        for _ in range(4):                      # settle forward EQUs
            self.run_pass(2, False)
            if not self.unresolved:
                break
        self.run_pass(3, True)

    # ----------------------------------------------------------- output --
    def binary(self):
        if not self.image: return b''
        top = max(self.image) + 1
        return bytes(self.image.get(a, 0) for a in range(top))

    def intel_hex(self):
        rows, addrs = [], sorted(self.image)
        i = 0
        while i < len(addrs):
            base, chunk = addrs[i], []
            while i < len(addrs) and addrs[i] == base + len(chunk) and len(chunk) < 16:
                chunk.append(self.image[addrs[i]]); i += 1
            rec = [len(chunk), base >> 8, base & 0xFF, 0] + chunk
            rows.append(':' + ''.join(f'{b:02X}' for b in rec) + f'{(-sum(rec)) & 0xFF:02X}')
        rows.append(':00000001FF')
        return '\n'.join(rows) + '\n'

    def listing_text(self):
        out, last = [], None
        for addr, code, line in self.listing:
            if line.file != last:
                out.append(f'\n;---- {os.path.relpath(line.file)} ----')
                last = line.file
            a = f'{addr:04X}' if addr is not None else '    '
            hexs = ' '.join(f'{b:02X}' for b in code[:4])
            out.append(f'{a}  {hexs:<12} {line.num:5}  {line.text}')
        return '\n'.join(out) + '\n'

    def symbol_text(self):
        by_mod = {}
        for key, v in self.symbols.items():
            mod, name = self.sym_module[key]
            by_mod.setdefault(mod, []).append((v, name))
        out = []
        for mod in sorted(by_mod):
            out.append(f'[{mod}]')
            for v, name in sorted(by_mod[mod]):
                out.append(f'  {v:04X}  {name}')
        return '\n'.join(out) + '\n'


def main():
    ap = argparse.ArgumentParser(description='Intel 8080 assembler')
    ap.add_argument('source')
    ap.add_argument('-o', '--out', help='binary image')
    ap.add_argument('-x', '--hex', help='Intel HEX file')
    ap.add_argument('-l', '--list', help='listing file')
    ap.add_argument('-s', '--sym', help='symbol map')
    a = ap.parse_args()
    try:
        asm = Assembler(load_source(a.source))
        asm.assemble()
    except (AsmError, OSError) as e:
        print(f'asm8080: error: {e}', file=sys.stderr)
        sys.exit(1)
    if a.out:
        open(a.out, 'wb').write(asm.binary())
    if a.hex:
        open(a.hex, 'w').write(asm.intel_hex())
    if a.list:
        open(a.list, 'w').write(asm.listing_text())
    if a.sym:
        open(a.sym, 'w').write(asm.symbol_text())
    size = len(asm.binary())
    print(f'asm8080: {len(asm.image)} bytes of code/data, image 0000H-{size - 1:04X}H')


if __name__ == '__main__':
    main()
