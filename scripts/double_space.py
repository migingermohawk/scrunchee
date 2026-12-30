#!/usr/bin/env python3
"""Two spaces after a full stop (also ! and ?) in the public Markdown files (user, 2026-12-26).

GitHub shows two ordinary spaces as one, so the first is a no-break space.
Code blocks, inline code and list numbers are left alone. Safe to run again.
Usage: double_space.py FILE.md...
"""
import re
import sys

NBSP = '\u00a0'
# A sentence end, any closing marks, spaces, then the start of the next sentence.
END = re.compile(r'(?<=[\w)\]"”’`*%])([.!?])([)"”’*_]*)[ \u00a0]+(?=["“(\[*_`]*[A-Z0-9`])')
ABBREVIATION = re.compile(r'\b(?:e\.g|i\.e|etc|vs|approx)$')


def fix_line(line):
    number = re.match(r'\s*(?:>\s*)*\d+\.\s+', line)
    start = number.end() if number else 0
    code = [m.span() for m in re.finditer(r'`[^`]*`', line)]

    def swap(m):
        if m.start() < start or any(a < m.start() < b - 1 for a, b in code) or ABBREVIATION.search(line[:m.start()]):
            return m.group(0)
        return m.group(1) + m.group(2) + NBSP + ' '

    return END.sub(swap, line)


def fix(text):
    out, fenced = [], False
    for line in text.split('\n'):
        if line.lstrip().startswith('```'):
            fenced = not fenced
        out.append(line if fenced else fix_line(line))
    return '\n'.join(out)


if __name__ == '__main__':
    for path in sys.argv[1:]:
        old = open(path, encoding='utf-8').read()
        new = fix(old)
        assert fix(new) == new and new.replace(NBSP, '').split() == old.replace(NBSP, '').split()
        if new != old:
            open(path, 'w', encoding='utf-8').write(new)
        print(f'{path}: {new.count(NBSP)} double spaces')
