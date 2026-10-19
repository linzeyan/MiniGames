"""Minimal streaming xlsx reader (no openpyxl here): yields rows as lists of strings.

Cells come back as stored: Excel's `_xHHHH_` character escapes (the MOE
dictionaries keep every line break as `_x000D_`) are left for the caller.
"""
import re
import zipfile
import xml.etree.ElementTree as ET

NS = '{http://schemas.openxmlformats.org/spreadsheetml/2006/main}'


def col_index(ref):
    letters = re.match(r'[A-Z]+', ref).group(0)
    n = 0
    for ch in letters:
        n = n * 26 + ord(ch) - 64
    return n - 1


def rows(path, sheet=None):
    z = zipfile.ZipFile(path)
    shared = []
    if 'xl/sharedStrings.xml' in z.namelist():
        for _, el in ET.iterparse(z.open('xl/sharedStrings.xml')):
            if el.tag == NS + 'si':
                shared.append(''.join(t.text or '' for t in el.iter(NS + 't')))
                el.clear()
    sheets = sorted(n for n in z.namelist() if n.startswith('xl/worksheets/sheet'))
    name = sheet or sheets[0]
    for _, el in ET.iterparse(z.open(name)):
        if el.tag == NS + 'row':
            out = {}
            for c in el.iter(NS + 'c'):
                v = c.find(NS + 'v')
                t = c.get('t')
                if t == 'inlineStr':
                    val = ''.join(x.text or '' for x in c.iter(NS + 't'))
                elif v is None:
                    val = ''
                elif t == 's':
                    val = shared[int(v.text)]
                else:
                    val = v.text
                out[col_index(c.get('r'))] = val
            el.clear()
            yield [out.get(i, '') for i in range(max(out) + 1)] if out else []


def sheet_names(path):
    return sorted(n for n in zipfile.ZipFile(path).namelist() if n.startswith('xl/worksheets/sheet'))
