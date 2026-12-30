"""Draws the two diagrams in architecture.md. Usage: architecture.py OUT_DIR
(needs the same fonts there as build.py). Writes overview.html and inside.html."""
import sys

PLUM, BLUE, GREY, GOLD = '#ae6b94', '#00a4dc', '#8b8b93', '#b8924a'
CSS = '''@font-face{font-family:S;src:url(sym.ttf);font-weight:100 700}@font-face{font-family:R;src:url(r.ttf)}@font-face{font-family:R;font-weight:500;src:url(m.ttf)}
*{margin:0}body{background:transparent}svg{display:block;font-family:R}.i{font-family:S;font-feature-settings:'liga';font-variation-settings:'FILL' 1}'''
out = []


def text(x, y, s, size=26, fill='#ededed', weight=400, anchor='start'):
    out.append(f'<text x="{x}" y="{y}" font-size="{size}" fill="{fill}" font-weight="{weight}" text-anchor="{anchor}">{s}</text>')


def icon(x, y, n, size=40, fill='#fff'):
    out.append(f'<text class="i" x="{x}" y="{y}" font-size="{size}" fill="{fill}" text-anchor="middle">{n}</text>')


def rect(x, y, w, h, fill, stroke='none', r=20, extra=''):
    out.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{fill}" stroke="{stroke}" stroke-width="2.5" {extra}/>')


def card(x, y, w, h, colour, ic, title, *lines):
    rect(x, y, w, h, '#1d1a1f', colour)
    rect(x + 20, y + 20, 60, 60, colour, r=16)
    icon(x + 50, y + 69, ic, 38)
    top = y + (43 if len(lines) > 1 else 47)
    text(x + 98, top, title, 29, '#fff', 500)
    for n, line in enumerate(lines):
        text(x + 98, top + 32 + n * 27, line, 22, '#b9b5bd')


def arrow(d, colour, label=None, lx=0, ly=0, dash=False, anchor='middle'):
    m = {PLUM: 'p', BLUE: 'b', GREY: 'g', GOLD: 'o'}[colour]
    out.append(f'<path d="{d}" fill="none" stroke="{colour}" stroke-width="4" stroke-linecap="round" marker-end="url(#{m})" {"stroke-dasharray=\'3 11\'" if dash else ""}/>')
    if label:
        w = len(label) * 11.4 + 22
        x = lx - w / 2 if anchor == 'middle' else lx
        rect(x, ly - 23, w, 34, '#121014', r=10)
        text(x + w / 2, ly + 2, label, 22, '#dcd8df', anchor='middle')


def save(name, w, h):
    marks = ''.join(f'<marker id="{i}" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="5" markerHeight="5" orient="auto-start-reverse"><path d="M0 0L10 5L0 10z" fill="{c}"/></marker>' for i, c in (('p', PLUM), ('b', BLUE), ('g', GREY), ('o', GOLD)))
    open(f'{sys.argv[1]}/{name}.html', 'w').write(f'<!doctype html><meta charset="utf-8"><style>{CSS}</style><svg width="{w}" height="{h}" viewBox="0 0 {w} {h}"><defs>{marks}</defs>{"".join(out)}</svg>')
    out.clear()


# 1. What talks to what.
rect(4, 4, 1592, 892, '#121014', r=28)
rect(36, 290, 330, 300, '#2a1b26', PLUM)
text(201, 348, 'Scrunchee', 36, '#fff', 500, 'middle')
for n, (ic, label) in enumerate([('smartphone', 'Phone'), ('tv', 'TV'), ('computer', 'PC')]):
    icon(96 + n * 105, 446, ic, 62, '#e3b9d2')
    text(96 + n * 105, 486, label, 22, '#d8c5d0', anchor='middle')
text(201, 548, 'The app', 23, '#b9a3b0', anchor='middle')

rect(560, 40, 640, 820, '#17151a', '#3b3740', 26)
icon(604, 98, 'home', 36, '#dcd8df')
text(634, 94, 'Your server at home', 28, '#fff', 500)
rect(596, 128, 568, 392, '#0c2029', BLUE)
rect(616, 148, 60, 60, BLUE, r=16)
icon(646, 197, 'dns', 38)
text(694, 175, 'Jellyfin', 31, '#fff', 500)
text(694, 206, 'Your films and shows. The only thing you need.', 21, '#a9c8d4')
card(620, 236, 520, 122, BLUE, 'sync', 'Scrunchee Sync', 'Plugin. Settings for everyone,', 'and keeps your keys safe')
card(620, 376, 520, 122, BLUE, 'sell', 'NFO Manager', 'Plugin. Tags, details and artwork.', 'Works without the app')
card(596, 556, 568, 122, GOLD, 'add_circle', 'Seerr', 'Finding and requesting', 'new things')
card(596, 706, 568, 122, GOLD, 'group', 'Scrob', 'Friends, ratings', 'and comments')

rect(1330, 40, 240, 780, '#17151a', '#3b3740', 26)
icon(1450, 104, 'public', 40, '#dcd8df')
text(1450, 144, 'The internet', 27, '#fff', 500, 'middle')
for n, (a, b, c) in enumerate([('TMDB', 'Pictures', 'and details'), ('Trakt', 'Comments', 'and ratings'), ('Simkl', 'Ratings', 'and history')]):
    y = 207 + n * 200
    rect(1352, y, 196, 180, '#232126', GREY)
    text(1450, y + 62, a, 30, '#fff', 500, 'middle')
    text(1450, y + 106, b, 22, '#b9b5bd', anchor='middle')
    text(1450, y + 135, c, 22, '#b9b5bd', anchor='middle')

arrow('M366 350C470 350 480 186 588 186', PLUM, 'watch', 472, 262)
arrow('M366 410C470 410 500 297 612 297', PLUM, 'settings', 480, 372, True)
arrow('M366 470C480 470 480 610 588 610', PLUM, 'request', 478, 536, True)
arrow('M366 530C470 530 440 767 588 767', PLUM, 'friends', 456, 668, True)
arrow('M1140 297H1344', BLUE, 'pictures', 1266, 303, True)
arrow('M201 590V872H1430C1444 872 1450 866 1450 852V830', GREY, 'comments and ratings', 380, 880, True)
save('overview', 1600, 900)

# 2. Inside the app.
rect(4, 4, 1592, 792, '#121014', r=28)
LAYERS = [(40, 'What you see', PLUM, [('web_asset', 'Pages', 'Home, Discovery, Search'), ('view_carousel', 'Shared parts', 'Rows, cards, buttons'), ('play_circle', 'Player', 'mpv or ExoPlayer')]),
          (292, 'What it knows', GOLD, [('inventory_2', 'Providers', 'Load and refresh things'), ('settings', 'Settings', 'Kept for each person'), ('download', 'Downloads', 'And what you\'ve watched')]),
          (544, 'Who it talks to', BLUE, [('dns', 'Media server', 'Jellyfin (and Plex for now)'), ('add_circle', 'Requests', 'Seerr'), ('group', 'Social', 'Scrob, Trakt, Simkl')])]
for y, name, colour, cells in LAYERS:
    rect(36, y, 1528, 212, '#17151a', '#3b3740', 24)
    rect(36, y, 12, 212, colour, r=6)
    text(78, y + 116, name, 30, '#fff', 500)
    for n, (ic, title, line) in enumerate(cells):
        card(330 + n * 408, y + 52, 388, 108, colour, ic, title, line)
for y in (252, 504):
    arrow(f'M700 {y + 2}V{y + 32}', GREY)
    arrow(f'M1040 {y + 38}V{y + 8}', GREY)
    text(724, y + 27, 'asks', 22, '#b9b5bd')
    text(1064, y + 27, 'answers', 22, '#b9b5bd')
save('inside', 1600, 800)
