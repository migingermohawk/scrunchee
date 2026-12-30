"""Writes the page for NFO Manager's README picture: its Tags area as placeholders, and
its Overview on a phone. Usage: nfo.py OUT_DIR (needs the same fonts there as build.py)."""
import sys

AREAS = [('dashboard', 'Overview'), ('sell', 'Tags'), ('auto_awesome', 'Enrichment'), ('image', 'Artwork'),
         ('description', 'NFO inspector'), ('settings', 'Settings'), ('info', 'About')]


def icon(n):
    return f'<i>{n}</i>'


def bar(w, h=9):
    return f'<span class="bar" style="width:{w}px;height:{h}px"></span>'


side = ''.join(f'<div class="{"on" if b == "Tags" else ""}">{icon(a)}{b}</div>' for a, b in AREAS)
ROWS = [('/media/movies/kids', ['Kids'], 210), ('/media/movies/christmas', ['Christmas', 'Family'], 250), ('/media/shows/anime', ['Anime'], 180),
        ('/media/movies/halloween', ['Halloween'], 230), ('/media/shows/documentaries', ['Documentary'], 200), ('/media/movies/classics', ['Classics'], 170)]


def mapping(path, tags, w):
    return (f'<div class="map">{icon("folder")}<div class="grow"><p>{path}{"".join(f"<span>{t}</span>" for t in tags)}</p>{bar(w, 8)}</div>'
            f'<div class="acts">{icon("visibility")}{icon("play_arrow")}{icon("edit")}</div></div>')


def run(kind, name, w):
    return f'<div class="line">{icon(kind)}<div>{name}{bar(w, 7)}</div></div>'


phone = f'''<div class="phone"><div class="top">NFO Manager</div><div class="menu">Overview{icon("expand_more")}</div>
<h3>Running now</h3><div class="now"><div class="line">{icon("image")}<div>Artwork{bar(150, 7)}</div><u>Stop</u></div><div class="run"><b></b></div></div>
<h3>Recent runs</h3>{run("sell", "Tags", 190)}{run("auto_awesome", "Enrichment", 160)}{run("image", "Artwork", 205)}
<h3>New items</h3>{bar(285)}<div style="height:9px"></div>{bar(190)}</div>'''

html = f'''<!doctype html><meta charset="utf-8"><style>
@font-face{{font-family:S;src:url(sym.ttf);font-weight:100 700}}@font-face{{font-family:R;src:url(r.ttf)}}@font-face{{font-family:R;font-weight:500;src:url(m.ttf)}}
*{{box-sizing:border-box;margin:0}}body{{width:1600px;height:900px;overflow:hidden;position:relative;font-family:R;color:#ededed}}
i{{font:400 24px/1 S;font-feature-settings:'liga';font-variation-settings:'FILL' 1}}.bar{{display:block;border-radius:9px;background:#ffffff33}}
.page{{position:absolute;left:14px;top:14px;width:1424px;height:800px;border-radius:18px;background:#101010;overflow:hidden}}
h2{{font-size:27px;font-weight:500}}.page>h2{{position:absolute;left:36px;top:26px}}
.side{{position:absolute;left:22px;top:92px;width:252px}}.side div{{display:flex;align-items:center;gap:16px;height:52px;padding:0 14px;font-size:17px;border-radius:5px;color:#edededcc}}.side i{{opacity:.85}}.side .on{{color:#00a4dc;background:#00a4dc1c}}
.main{{position:absolute;left:326px;top:92px;width:870px}}.head{{display:flex;align-items:center;gap:10px;margin-bottom:12px}}.head h2{{margin-right:auto;font-size:25px}}.btn{{display:flex;align-items:center;gap:8px;background:#2a2a2a;border-radius:5px;padding:10px 17px;font-size:15px;font-weight:500}}.btn i{{font-size:20px}}.btn.go{{background:#00a4dc}}
.map{{display:flex;align-items:center;gap:18px;height:92px;background:#1b1b1b;border-radius:6px;padding:0 20px;margin-top:10px}}.map>i{{color:#00a4dc;font-size:28px}}.grow{{flex:1}}.map p{{font-size:17.5px;display:flex;align-items:center;gap:9px;margin-bottom:12px}}.map p span{{font-size:13.5px;font-weight:500;background:#00a4dc2b;color:#7fd6f2;border-radius:99px;padding:4px 12px}}.map p span:first-of-type{{margin-left:7px}}
.acts{{display:flex;gap:20px;color:#ededed99}}
.phone{{position:absolute;z-index:5;left:1236px;top:150px;width:350px;height:736px;border-radius:40px;border:5px solid #333;background:#101010;overflow:hidden;padding:30px 20px 0;box-shadow:0 0 0 2px #000,0 18px 60px #000c}}
.top{{font-size:23px;font-weight:500;margin-bottom:14px}}.menu{{display:flex;justify-content:space-between;align-items:center;background:#2a2a2a;border-radius:5px;height:46px;padding:0 14px;font-size:16px;font-weight:500}}
h3{{font-size:17.5px;font-weight:500;margin:23px 0 9px}}.line{{display:flex;align-items:center;gap:15px;min-height:60px;border-bottom:1px solid #ffffff1c;font-size:16px}}.line i{{color:#00a4dc}}.line .bar{{margin-top:8px}}
.now{{background:#1b1b1b;border-radius:6px;padding:4px 14px 16px}}.now .line{{border:0}}.now u{{margin-left:auto;text-decoration:none;font-size:14.5px;font-weight:500;background:#333;border-radius:5px;padding:7px 14px}}
.run{{height:6px;border-radius:9px;background:#ffffff2b}}.run b{{display:block;width:64%;height:100%;border-radius:9px;background:#00a4dc}}
</style><div class="page"><h2>NFO Manager</h2><div class="side">{side}</div><div class="main"><div class="head"><h2>Tags</h2><span class="btn go">{icon("add")}Add mapping</span></div>{''.join(mapping(*r) for r in ROWS)}</div></div>{phone}'''
open(sys.argv[1] + '/index.html', 'w').write(html)
