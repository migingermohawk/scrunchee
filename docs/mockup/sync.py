"""Writes the page for Scrunchee Sync's README picture: its settings page (People) as
placeholders, and the app on a phone showing what the plugin set. Usage: sync.py OUT_DIR
(needs the same fonts there as build.py)."""
import sys

AREAS = [('dashboard', 'Overview'), ('palette', 'Look & feel'), ('home', 'Home and navigation'), ('play_circle', 'Playback'),
         ('download', 'Downloads'), ('manage_accounts', 'Accounts and services'), ('system_update', 'Updates'),
         ('admin_panel_settings', 'Who can do what'), ('group', 'People'), ('settings', 'Settings'), ('info', 'About')]


def icon(n):
    return f'<i>{n}</i>'


def bar(w, h=9):
    return f'<span class="bar" style="width:{w}px;height:{h}px"></span>'


def pick(label, value, own=False):
    return f'<div class="pick"><label>{label}</label><div class="{"own" if own else ""}">{value}{icon("expand_more")}</div></div>'


side = ''.join(f'<div class="{"on" if b == "People" else ""}">{icon(a)}{b}</div>' for a, b in AREAS)
people = ''.join(f'<div class="{"on" if n == 1 else ""}"><em class="c{n % 3}">{icon("person")}</em>{bar(w)}</div>' for n, w in enumerate([92, 74, 110, 66, 98, 80]))
SERVER = 'Server default '
settings = f'''<div class="head"><em class="c1">{icon("person")}</em>{bar(150, 18)}<span class="btn">{icon("visibility")}Preview</span></div>
<div class="filter"><span class="on">All settings</span><span>Only their own (3)</span></div>
<h3>Look &amp; feel</h3>{pick('Hide spoilers', 'On', True)}{pick('Focus pop-out', SERVER + '(Small)')}
<h3>Home and navigation</h3>{pick('Titles per row', '20', True)}{pick('Sidebar style on TV and desktop', SERVER + '(Faded)')}
<h3>Playback</h3>{pick('Skipping', 'Set for them', True)}'''

MANAGED = [('tv', 'Content'), ('view_week', 'Titles per row'), ('gradient', 'Navigation style'), ('fast_forward', 'Auto skip'),
           ('zoom_in_map', 'Focus pop-out'), ('comment', 'Comments &amp; ratings'), ('download', 'Downloads on this device')]
phone = f'''<div class="phone"><div class="top">{icon("arrow_back")}Managed by Scrunchee plugin</div>
<div class="sync">{icon("sync")}<div>Sync from Jellyfin plugin{bar(150, 7)}</div></div>
<div class="list">{''.join(f'<div>{icon(a)}<div>{b}{bar(70 + n * 31 % 80, 7)}</div><u></u></div>' for n, (a, b) in enumerate(MANAGED))}</div></div>'''

html = f'''<!doctype html><meta charset="utf-8"><style>
@font-face{{font-family:S;src:url(sym.ttf);font-weight:100 700}}@font-face{{font-family:R;src:url(r.ttf)}}@font-face{{font-family:R;font-weight:500;src:url(m.ttf)}}
*{{box-sizing:border-box;margin:0}}body{{width:1600px;height:900px;overflow:hidden;position:relative;font-family:R;color:#ededed}}
i{{font:400 24px/1 S;font-feature-settings:'liga';font-variation-settings:'FILL' 1}}.bar{{display:block;border-radius:9px;background:#ffffff33}}
.page{{position:absolute;left:14px;top:14px;width:1424px;height:800px;border-radius:18px;background:#101010;overflow:hidden}}
h2{{position:absolute;left:36px;top:26px;font-size:27px;font-weight:500}}
.side{{position:absolute;left:22px;top:84px;width:252px}}.side div,.ppl>div{{display:flex;align-items:center;gap:16px;height:50px;padding:0 14px;font-size:16.5px;border-radius:5px;color:#edededcc}}.side i{{font-size:23px;opacity:.85}}.side .on{{color:#00a4dc;background:#00a4dc1c}}
.ppl{{position:absolute;left:316px;top:84px;width:216px}}.ppl>div{{height:62px}}.ppl .on{{background:#00a4dc1c}}.ppl .on .bar{{background:#00a4dc}}
em{{width:40px;height:40px;border-radius:50%;display:grid;place-items:center;flex:none}}em i{{font-size:24px;color:#fff;opacity:.6}}.c0{{background:#4e3044}}.c1{{background:#0b5470}}.c2{{background:#4d3f22}}
.set{{position:absolute;left:576px;top:84px;width:620px}}.head{{display:flex;align-items:center;gap:16px}}.head .bar{{background:#ffffffc8;margin-right:auto}}.btn,.filter span{{display:flex;align-items:center;gap:8px;background:#2a2a2a;border-radius:5px;padding:9px 16px;font-size:15px;font-weight:500}}.btn i{{font-size:20px}}
.filter{{display:flex;gap:10px;margin:18px 0 4px}}.filter .on{{background:#00a4dc}}h3{{font-size:18px;font-weight:500;border-bottom:1px solid #ffffff24;padding-bottom:7px;margin:21px 0 13px}}
.pick{{margin-bottom:12px}}.pick label{{font-size:13.5px;color:#ededed99}}.pick div{{display:flex;justify-content:space-between;align-items:center;height:42px;background:#242424;border-radius:5px;padding:0 12px 0 14px;margin-top:5px;font-size:16px;color:#ededed99}}.pick .own{{color:#fff;box-shadow:inset 3px 0 #00a4dc}}
.phone{{position:absolute;z-index:5;left:1236px;top:150px;width:350px;height:736px;border-radius:40px;border:5px solid #3d2d37;background:#150d14;overflow:hidden;padding:28px 14px 0;box-shadow:0 0 0 2px #000,0 18px 60px #000c}}
.top{{display:flex;align-items:center;gap:12px;font-size:19px;font-weight:500;padding:0 6px;margin-bottom:20px}}.sync,.list>div{{display:flex;align-items:center;gap:15px;background:#20141c;padding:0 15px;font-size:15.5px;height:70px}}.sync{{border-radius:18px;margin-bottom:14px}}.sync i{{color:#d893bb}}
.phone .bar{{margin-top:8px}}.list>div{{margin-bottom:3px;border-radius:5px}}.list>div:first-child{{border-radius:18px 18px 5px 5px}}.list>div:last-child{{border-radius:5px 5px 18px 18px}}.list i{{color:#edededb0}}
u{{margin-left:auto;width:42px;height:24px;border-radius:99px;border:2px solid #ffffff55;position:relative;flex:none}}u::after{{content:'';position:absolute;left:4px;top:4px;width:12px;height:12px;border-radius:50%;background:#ffffff77}}
</style><div class="page"><h2>Scrunchee Sync</h2><div class="side">{side}</div><div class="ppl">{people}</div><div class="set">{settings}</div></div>{phone}'''
open(sys.argv[1] + '/index.html', 'w').write(html)
