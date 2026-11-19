"""Loads a .jsfx (plus its imports) into the mini EEL2 interpreter, and checks
the rules REAPER's compiler enforces but the interpreter would not notice:
functions may only call functions declared earlier (no recursion or forward
references), and must be called with the right number of arguments.

Adapted from the Midular project's test harness."""
import os, re
from eel2 import tokenize, Parser
from runtime import Interp, truthy, RAW, BUILTIN

SECT = re.compile(r'^@(init|slider|block|sample|serialize|gfx)\b(.*)$')

def split_sections(src):
    header, sections, cur = [], {}, None
    for line in src.splitlines():
        m = SECT.match(line.strip())
        if m:
            cur = m.group(1)
            sections.setdefault(cur, [])
            continue
        (sections[cur] if cur else header).append(line)
    return '\n'.join(header), {k: '\n'.join(v) for k, v in sections.items()}

SLIDER_NUM = re.compile(r'^slider(\d+)\s*:\s*([-+0-9.eE]+)\s*<')
SLIDER_FILE = re.compile(r'^slider(\d+)\s*:\s*/')

def parse_header(header, ip):
    imports = []
    for line in header.splitlines():
        line = line.split('//')[0].strip()
        if line.startswith('import '):
            imports.append(line[7:].strip())
            continue
        m = SLIDER_NUM.match(line)
        if m:
            ip.g['slider%s' % m.group(1)] = float(m.group(2))
            continue
        m = SLIDER_FILE.match(line)
        if m:
            ip.g['slider%s' % m.group(1)] = 0.0
    return imports

class Plugin:
    def __init__(self, path):
        self.ip = Interp()
        self.dir = os.path.dirname(os.path.abspath(path))
        src = open(path).read()
        header, self.sect = split_sections(src)
        imports = parse_header(header, self.ip)
        self.inc = []
        for imp in imports:
            isrc = open(os.path.join(self.dir, imp)).read()
            _, isect = split_sections(isrc)
            self.inc.append((imp, isect))

    def compile(self):
        self.ast = {}
        for name, isect in self.inc:
            for sname, body in isect.items():
                self.ast.setdefault(sname, []).append((name, Parser(tokenize(body)).parse_program()))
        for sname, body in self.sect.items():
            self.ast.setdefault(sname, []).append(('main', Parser(tokenize(body)).parse_program()))

    def run(self, section):
        for _, tree in self.ast.get(section, []):
            self.ip.ev(tree, None)

    def declare_funcs(self):
        """Register every function definition (imports first, main last)."""
        for sname in ('init',):
            for _, tree in self.ast.get(sname, []):
                for node in tree[1]:
                    if node[0] == 'func':
                        self.ip.funcs[node[1]] = node


def _calls(node, out):
    if isinstance(node, tuple):
        if node and node[0] == 'call':
            out.append((node[1], len(node[2])))
        for x in node[1:]:
            if isinstance(x, (tuple, list)):
                _calls(x, out)
    elif isinstance(node, list):
        for x in node:
            _calls(x, out)

def static_check(plugin):
    """Returns a list of problems (empty = fine)."""
    problems, known = [], {}
    order = []
    for name, isect in plugin.inc:
        order.append(name)
    def check_calls(where, body, allowed):
        calls = []
        _calls(body, calls)
        for fn, n in calls:
            if fn in RAW or fn in BUILTIN or fn.startswith('gfx_'):
                continue
            if fn not in allowed:
                problems.append('%s calls %s() which is not declared before it' % (where, fn))
            elif fn in known and n != len(known[fn]):
                problems.append('%s calls %s() with %d args, expects %d' % (where, fn, n, len(known[fn])))
    for sname in ('init',):
        for src, tree in plugin.ast.get(sname, []):
            for node in tree[1]:
                if node[0] == 'func':
                    check_calls('%s:%s' % (src, node[1]), node[4], dict(known))
                    known[node[1]] = node[2]
    for sname, trees in plugin.ast.items():
        for src, tree in trees:
            for node in tree[1]:
                if node[0] != 'func':
                    check_calls('%s:@%s' % (src, sname), node, known)
    return problems


def _strip(src):
    """Code only: comments, strings and the header's declaration lines gone."""
    src = re.sub(r'/\*.*?\*/', ' ', src, flags=re.S)
    src = re.sub(r'//[^\n]*', ' ', src)
    src = re.sub(r'"(?:\\.|[^"\\])*"', '""', src)
    return '\n'.join(l for l in src.split('\n')
                     if not re.match(r'\s*(slider\d+:|desc:|tags:|options:|import |in_pin:|out_pin:|@\w+)', l))


_NAME = re.compile(r'(?<![\w.#$])[A-Za-z_]\w*')


def case_clashes(sources):
    """Names that differ only by case, where it matters. EEL2 ignores case, in
    REAPER as here: `P_ST` and `p_st` are one variable, and a function whose
    parameter is `S` and whose local is `s` has one variable for both. Looks
    inside each function (its parameters, locals and everything it names) and
    across every global, wherever it's named. Returns a list of (where, spellings)."""
    found, outside = [], []
    for src in sources:
        code, i = _strip(src), 0
        while True:
            m = re.search(r'\bfunction\s+(\w+)', code[i:])
            if not m:
                outside.append(code[i:])
                break
            start = i + m.start()
            outside.append(code[i:start])
            # the body: the last bracket group of the header, matched to its close
            j, depth, groups = i + m.end(), 0, 0
            while j < len(code):
                if code[j] == '(':
                    if depth == 0: groups += 1; open_at = j
                    depth += 1
                elif code[j] == ')':
                    depth -= 1
                    if depth == 0:
                        nxt = re.match(r'\s*(local|instance|global|globals)?\s*\(', code[j + 1:])
                        if not nxt: break
                j += 1
            text = code[start:j + 1]
            # Its own names (parameters and locals); the rest it names are globals.
            head = text[:open_at - start] if groups else ''
            own = {w.lower() for w in _NAME.findall(re.sub(r'^\s*function\s+\w+', '', head))
                   if w not in ('local', 'instance', 'global', 'globals')}
            outside.append(' '.join(w for w in _NAME.findall(text[open_at - start:]) if w.lower() not in own))
            spellings = {}
            for w in _NAME.findall(text):
                spellings.setdefault(w.lower(), set()).add(w)
            for k, v in spellings.items():
                if len(v) > 1: found.append((m.group(1), sorted(v)))
            i = j + 1
    spellings = {}
    for w in _NAME.findall(' '.join(outside)):
        spellings.setdefault(w.lower(), set()).add(w)
    for k, v in spellings.items():
        if len(v) > 1: found.append(('globals', sorted(v)))
    return found
