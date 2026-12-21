# SPDX-License-Identifier: GPL-3.0-or-later
# GHDL 4.1's Verilog output names the net of an instance's port
# <label>_<port>.  That name can also be a port of the enclosing module
# (diskemu: instance fde, port ramaddr -> fde_ramaddr, an output port too)
# or one of its signals (instance sasi, port lba -> sasi_lba, a signal too),
# and Verilog sees two declarations.  The instance's net is renamed
# <name>__i: its declaration (the last one of that name), its connection
# .<port>(<name>) in instance <label>, and GHDL's copy of it,
# assign <label>_n<k> = <name>.  Every other use keeps the original.
# usage: python3 ghdl_dupnames.py in.v out.v
import re
import sys

DECL = re.compile(r'^\s*(?:wire|reg)\s*(?:signed\s*)?(?:\[[^\]]*\]\s*)?(\w+)\s*;')
INST = re.compile(r'^\s*(\w+)\s+(\w+)\s*\($')
CONN = re.compile(r'^(\s*\.(\w+)\()(\w+)(\)[,)]?;?\s*)$')
COPY = re.compile(r'^(\s*assign\s+(\w+)\s*=\s*)(\w+)(\s*;.*)$')

src = open(sys.argv[1]).read()
out = []
pos = 0
nren = 0
for m in re.finditer(r'(?ms)^module\s+(\w+)\s*\((.*?)\);(.*?)^endmodule', src):
    ports = set(re.findall(r'\b(?:input|output|inout)\b\s*(?:signed\s*)?(?:\[[^\]]*\]\s*)?(\w+)', m.group(2)))
    lines = m.group(3).split('\n')
    decls = {}
    for i, line in enumerate(lines):
        d = DECL.match(line)
        if d:
            decls.setdefault(d.group(1), []).append(i)
    dup = {n: v[-1] for n, v in decls.items() if n in ports or len(v) > 1}
    if dup:
        label = None
        for i, line in enumerate(lines):
            n = None
            if i in dup.values():
                n = DECL.match(line).group(1)
            else:
                g = INST.match(line)
                if g:
                    label = g.group(2)
                c = CONN.match(line)
                if c and label and c.group(3) in dup and c.group(3) == label + '_' + c.group(2):
                    n = c.group(3)
                c = COPY.match(line)
                if c and c.group(3) in dup:
                    lab = re.fullmatch(r'(\w+)_n\d+', c.group(2))
                    if lab and c.group(3).startswith(lab.group(1) + '_'):
                        n = c.group(3)
            if n:
                lines[i] = re.sub(r'\b' + n + r'\b', n + '__i', line)
        nren += len(dup)
        for n in sorted(dup):
            print('  %s.%s (%s)' % (m.group(1), n, 'port' if n in ports else 'signal'))
    out.append(src[pos:m.start(3)])
    out.append('\n'.join(lines))
    pos = m.end(3)
out.append(src[pos:])
open(sys.argv[2], 'w').write(''.join(out))
print('ghdl_dupnames: %d instance nets renamed' % nren)
