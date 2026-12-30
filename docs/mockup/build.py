"""Writes the README picture's page as plain placeholders: Social on a phone, beside
Home on a big screen cut into the four colour themes. Usage: build.py OUT_DIR (needs sym.ttf, r.ttf and
m.ttf there: Material Symbols Rounded, and Roboto regular and medium)."""
import sys

# Background, surface and accent of each theme (lib/theme/mono_theme.dart).
THEMES = [('Plum', '#150D14', '#20141C', '#AE6B94'), ('Frost', '#0B0F14', '#141A21', '#0A84FF'),
          ('Crimson', '#0A0A0A', '#1A1010', '#E50914'), ('Amber', '#17130E', '#221D16', '#9C7C3D')]
NAV = [('home', 'Home'), ('video_library', 'Libraries'), ('explore', 'Discovery'), ('group', 'Social'),
       ('search', 'Search'), ('download', 'Downloads'), ('settings', 'Settings')]


def icon(n):
    return f'<i>{n}</i>'


def bar(w, h=9):
    return f'<span class="bar" style="width:{w}px;height:{h}px"></span>'


def poster(i):
    mark = {1: 'check', 4: 'schedule', 6: 'check'}.get(i)
    badge = f'<em>{icon(mark)}</em>' if mark else ''
    return (f'<div class="p"><div class="a t{i % 3}">{icon("movie")}{badge}</div>'
            f'{bar(70 + i * 23 % 60)}{bar(44, 7)}</div>')


def wide(i):
    done = [46, 72, 20, 85, 35, 60][i % 6]
    kind = ['movie', 'tv', 'tv', 'movie', 'tv', 'movie'][i % 6]
    return (f'<div class="w{" f" if i == 0 else ""}"><div class="a t{i % 3}">{icon(kind)}<u><b style="width:{done}%"></b></u></div>'
            f'{bar(110 + i * 29 % 70)}{bar(64, 7)}</div>')


def row(ic, title, cells):
    return f'<h2>{icon(ic)}{title}{icon("chevron_right")}</h2><div class="row">{cells}</div>'


side = ''.join(f'<div class="{"on" if b == "Home" else ""}">{icon(a)}{b}</div>' for a, b in NAV)
screen = f'''<div class="side">{side}</div><div class="main">
<div class="hero">{bar(430, 40)}<div class="line">{bar(58, 13)}{bar(44, 13)}{bar(90, 13)}</div>{bar(560)}{bar(480)}
<div class="play">{icon('play_arrow')}Play</div><div class="dots"><b></b><b class="now"></b><b></b><b></b><b></b></div></div>
{row('play_circle', 'Continue watching', ''.join(wide(i) for i in range(6)))}
{row('trending_up', 'Trending movies', ''.join(poster(i) for i in range(9)))}</div>'''

def person(i):
    return f'<div class="who"><div class="a t{i % 3}">{icon("person")}</div>{bar(40 + i * 17 % 24, 7)}</div>'


tabs = ''.join(f'<div class="{"on" if b == "Social" else ""}">{icon(a)}{b}</div>' for a, b in NAV[:5])
_, bg, surface, accent = THEMES[0]
phone = f'''<div class="phone" style="--bg:{bg};--sf:{surface};--ac:{accent}"><div class="top">Social<span>{icon("person")}</span></div>
{row('group', 'People you follow', ''.join(person(i) for i in range(5)))}
{row('movie', 'Friends watched: Movies', ''.join(poster(i) for i in range(4)))}
{row('tv', 'Friends watched: TV', ''.join(poster(i + 8).replace('>movie<', '>tv<') for i in range(4)))}
<div class="tabs">{tabs}</div></div>'''

# Four slanted slices of the same screen.
CUTS, SLANT = [0, 470, 850, 1225, 1700], 60
slices = ''
for n, (name, bg, surface, accent) in enumerate(THEMES):
    left, right = CUTS[n], CUTS[n + 1]
    a, b = (left - 200 if n == 0 else left), (right + 200 if n == 3 else right)
    clip = f'polygon({a + SLANT}px 0,{b + SLANT}px 0,{b - SLANT}px 100%,{a - SLANT}px 100%)'
    x = 40 if n == 0 else left - SLANT + 40
    slices += (f'<section style="--bg:{bg};--sf:{surface};--ac:{accent};clip-path:{clip}">{screen}'
               f'<label style="left:{x}px">{name}</label></section>')

html = f'''<!doctype html><meta charset="utf-8"><style>
@font-face{{font-family:S;src:url(sym.ttf);font-weight:100 700}}@font-face{{font-family:R;src:url(r.ttf)}}@font-face{{font-family:R;font-weight:500;src:url(m.ttf)}}
*{{box-sizing:border-box;margin:0}}body{{width:1600px;height:900px;overflow:hidden;position:relative;font-family:R;color:#ededed}}
.big{{position:absolute;left:14px;top:14px;width:1600px;height:900px;zoom:.89;border-radius:20px;overflow:hidden;background:#0c0b0c}}
section{{position:absolute;inset:0;background:var(--bg)}}i{{font:400 24px/1 S;font-feature-settings:'liga';font-variation-settings:'FILL' 1}}
.side{{position:absolute;left:24px;top:36px;width:200px}}.side div{{display:flex;gap:16px;align-items:center;height:48px;padding:0 16px;border-radius:12px;font-size:17px;color:#edededaa;margin-bottom:6px}}.side .on{{background:var(--ac);color:#fff;font-weight:500}}
.main{{position:absolute;left:262px;top:30px;white-space:nowrap}}h2{{display:flex;align-items:center;gap:9px;font-size:21px;font-weight:500;margin:0 0 14px}}h2 i:last-child{{font-size:20px;opacity:.5;margin-left:-6px}}
.row{{display:flex;gap:18px;margin-bottom:24px}}.p{{width:142px}}.a{{position:relative;display:grid;place-items:center;border-radius:10px;height:206px;background:color-mix(in srgb,var(--ac) 30%,var(--sf))}}
.t1{{background:color-mix(in srgb,var(--ac) 18%,var(--sf))}}.t2{{background:color-mix(in srgb,var(--ac) 46%,var(--sf))}}.a>i{{font-size:44px;color:#fff;opacity:.28}}
.bar{{display:block;border-radius:9px;background:#ffffff2e;margin-top:9px}}.f .a{{outline:3px solid var(--ac);outline-offset:3px}}
em{{position:absolute;right:8px;top:8px;width:26px;height:26px;border-radius:50%;background:var(--ac);display:grid;place-items:center}}em i{{font-size:17px}}
.w{{width:246px}}.w .a{{height:138px}}u{{position:absolute;left:10px;right:10px;bottom:10px;height:4px;border-radius:4px;background:#ffffff40}}u b{{display:block;height:100%;border-radius:4px;background:var(--ac)}}
section::before{{content:'';position:absolute;inset:0 0 auto 0;height:400px;background:radial-gradient(circle at 72% 0,color-mix(in srgb,var(--ac) 55%,var(--bg)),transparent 62%);-webkit-mask-image:linear-gradient(#000 40%,transparent)}}
.side,.main,label{{z-index:1}}.hero{{height:272px;padding-top:22px;position:relative}}.hero .bar{{background:#ffffff40}}.hero>.bar:first-child{{background:#ffffffd0;border-radius:12px}}.line{{display:flex;gap:10px;margin:8px 0 6px}}
.play{{display:inline-flex;align-items:center;gap:8px;height:44px;padding:0 24px 0 16px;border-radius:99px;background:var(--ac);font-size:16px;font-weight:500;margin-top:20px}}
.dots{{position:absolute;left:560px;bottom:14px;display:flex;gap:7px}}.dots b{{width:7px;height:7px;border-radius:9px;background:#ffffff55}}.dots .now{{width:22px;background:#fff}}
label{{position:absolute;bottom:16px;font-size:15px;font-weight:500;background:var(--ac);border-radius:99px;padding:6px 14px}}

.phone{{position:absolute;z-index:5;left:1236px;top:150px;box-shadow:0 0 0 2px #000,0 18px 60px #000c;width:350px;height:736px;border-radius:40px;border:5px solid #3d2d37;background:var(--bg);overflow:hidden;padding:26px 0 0 18px;white-space:nowrap}}
.top{{display:flex;align-items:center;justify-content:space-between;font-size:23px;font-weight:500;padding-right:18px;margin-bottom:18px}}.top span{{width:34px;height:34px;border-radius:50%;background:var(--ac);display:grid;place-items:center}}.top i{{font-size:21px}}
.phone h2{{font-size:17px;margin-bottom:10px}}.phone .row{{gap:12px;margin-bottom:16px}}.phone .p{{width:112px;flex:none}}.phone .p .bar{{max-width:104px}}.phone .p .a{{height:160px}}.phone .a>i{{font-size:34px}}.who{{flex:none;display:grid;justify-items:center}}.who .a{{width:72px;height:72px;border-radius:50%}}
.tabs{{position:absolute;left:0;right:0;bottom:0;height:68px;background:var(--sf);display:flex;justify-content:space-around;padding-top:9px;font-size:11px;color:#ededed99;text-align:center}}.tabs i{{display:block;width:48px;padding:3px 0;margin:0 auto 2px;font-size:22px;border-radius:99px}}.tabs .on{{color:#fff}}.tabs .on i{{background:var(--ac)}}
</style>{phone}<div class="big">{slices}</div>'''
open(sys.argv[1] + '/index.html', 'w').write(html)
