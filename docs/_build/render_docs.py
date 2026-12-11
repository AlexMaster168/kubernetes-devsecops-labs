"""Генерит картинки для README из реальных прогонов verify.ps1.

    python docs/_build/render_docs.py

Вход:   docs/runs/<lab>-<start|solution>.log   (вывод verify.ps1, см. docs/_build/collect-runs.ps1)
        docs/diagrams/*.mmd                    (исходники схем Mermaid)
Выход:  docs/img/term-<lab>.png     - "скриншоты" терминала: start слева, solution справа
        docs/img/diagram-<name>.png - отрендеренные схемы
        docs/img/chart-*.png        - графики

Нужно: Python + playwright (chromium). Mermaid грузится с jsdelivr.
"""
from __future__ import annotations

import html
import json
import re
from pathlib import Path

from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[2]
RUNS = ROOT / "docs" / "runs"
DIAG = ROOT / "docs" / "diagrams"
IMG = ROOT / "docs" / "img"

LABS = [
    ("01-image-scan", "Lab 01 · image scan"),
    ("02-manifest-hardening", "Lab 02 · manifest hardening"),
    ("03-pod-security-admission", "Lab 03 · Pod Security Admission"),
    ("04-kyverno-policies", "Lab 04 · Kyverno policies"),
    ("05-image-signing", "Lab 05 · image signing"),
    ("06-rbac", "Lab 06 · RBAC"),
    ("07-network-policies", "Lab 07 · NetworkPolicy"),
    ("08-falco-runtime", "Lab 08 · Falco runtime"),
    ("09-ci-pipeline", "Lab 09 · CI pipeline"),
]

# Замерено Trivy 0.58 на lab01-app:start / lab01-app:solution, 2026-12-11 (все уязвимости, не только с фиксом)
LAB01 = {
    "severity": ["CRITICAL", "HIGH", "MEDIUM", "LOW", "UNKNOWN"],
    "start": [232, 3331, 9589, 3344, 249],
    "solution": [0, 47, 56, 70, 17],
    "tiles": [
        ("CVE в образе", "16 745", "190"),
        ("Исправимых HIGH / CRITICAL", "2 916", "0"),
        ("Размер образа", "1 500 МБ", "214 МБ"),
    ],
}

MARKER = re.compile(r"^\s*(== (?!=)|\[(PASS|FAIL|INFO|STOP)\]|\*\*\*)")

# --------------------------------------------------------------------------- logs


def read_log(lab: str, variant: str) -> list[str]:
    p = RUNS / f"{lab}-{variant}.log"
    if not p.exists():
        return []
    text = p.read_text(encoding="utf-8-sig", errors="replace")
    out: list[str] = []
    for line in text.splitlines():
        if not MARKER.match(line):
            continue
        line = line.rstrip()
        if len(line) > 118:
            line = line[:115] + "..."
        if line.startswith("=="):
            out.append("")
        out.append(line)
    return out


def count(lines: list[str]) -> tuple[int, int]:
    p = sum(1 for l in lines if "[PASS]" in l)
    f = sum(1 for l in lines if "[FAIL]" in l)
    return p, f


# --------------------------------------------------------------------------- terminal

TERM_CSS = """
body{margin:0;background:#f9f9f9;font-family:system-ui,-apple-system,"Segoe UI",sans-serif}
.wrap{display:flex;gap:16px;padding:16px;align-items:flex-start;width:1368px}
.win{flex:1;min-width:0;background:#0c0c0c;border-radius:10px;overflow:hidden;
     box-shadow:0 1px 2px rgba(0,0,0,.12),0 4px 16px rgba(0,0,0,.10)}
.bar{display:flex;align-items:center;gap:8px;padding:9px 12px;background:#1f1f1f;color:#9c9c9c;font-size:12px}
.dot{width:11px;height:11px;border-radius:50%}
.bar .t{margin-left:8px;flex:1}
.badge{font-weight:600;font-size:11px;padding:2px 8px;border-radius:999px}
.badge.bad{background:#3a1414;color:#eb6263}.badge.good{background:#10301a;color:#53c556}
pre{margin:0;padding:12px 14px 14px;font:12.5px/1.5 "Cascadia Mono",Consolas,monospace;color:#cccccc;
    white-space:pre-wrap;word-break:break-all}
.ps{color:#e5e5e5}.ps b{color:#f2a600;font-weight:400}
.step{color:#6aabf1}.pass{color:#53c556}.fail{color:#eb6263}.info{color:#8a8a8a}.stop{color:#f2a600}
.sum-bad{color:#eb6263;font-weight:700}.sum-good{color:#53c556;font-weight:700}
"""


def colorize(line: str) -> str:
    e = html.escape(line)
    if line.lstrip().startswith("=="):
        return f'<span class="step">{e}</span>'
    if "[PASS]" in line:
        return e.replace("[PASS]", '<span class="pass">[PASS]</span>')
    if "[FAIL]" in line:
        return f'<span class="fail">{e}</span>'
    if "[STOP]" in line:
        return f'<span class="stop">{e}</span>'
    if "[INFO]" in line:
        return f'<span class="info">{e}</span>'
    if line.startswith("***"):
        cls = "sum-good" if "ЗЕЛЁН" in line else "sum-bad"
        return f'<span class="{cls}">{e}</span>'
    return e


def term_window(lab: str, variant: str, lines: list[str]) -> str:
    p, f = count(lines)
    badge = (f'<span class="badge good">{p}/{p + f} PASS</span>' if f == 0
             else f'<span class="badge bad">{f} FAIL · {p} PASS</span>')
    cmd = f'PS {lab}&gt; <b>.\\verify.ps1 -Dir {variant}</b>'
    body = "\n".join(colorize(l) for l in lines).strip("\n")
    return f"""<div class="win"><div class="bar">
      <span class="dot" style="background:#ec4647"></span><span class="dot" style="background:#f2a600"></span>
      <span class="dot" style="background:#0aac23"></span><span class="t">PowerShell · {variant}</span>{badge}</div>
      <pre><span class="ps">{cmd}</span>\n{body}</pre></div>"""


def render_terminals(page) -> dict:
    stats = {}
    for lab, _title in LABS:
        start, sol = read_log(lab, "start"), read_log(lab, "solution")
        if not start or not sol:
            print(f"skip terminal {lab}: нет логов")
            continue
        stats[lab] = {"start": count(start), "solution": count(sol)}
        doc = f"<html><head><meta charset='utf-8'><style>{TERM_CSS}</style></head><body><div class='wrap'>" \
              f"{term_window(lab, 'start', start)}{term_window(lab, 'solution', sol)}</div></body></html>"
        page.set_content(doc)
        page.locator(".wrap").screenshot(path=str(IMG / f"term-{lab}.png"))
        print(f"term-{lab}.png")
    return stats


# --------------------------------------------------------------------------- diagrams

MERMAID_PAGE = """<html><head><meta charset="utf-8">
<style>body{margin:0;background:#fff} #box{display:inline-block;padding:20px;background:#fff}</style>
<script type="module">
import mermaid from 'https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.esm.min.mjs';
mermaid.initialize({startOnLoad:false, theme:'base', securityLevel:'loose',
  flowchart:{curve:'basis', htmlLabels:true, useMaxWidth:false}, sequence:{mirrorActors:false, useMaxWidth:false},
  themeVariables:{fontFamily:'system-ui,-apple-system,"Segoe UI",sans-serif', fontSize:'15px',
    primaryColor:'#f4f4f4', primaryBorderColor:'#c2c2c2', primaryTextColor:'#191919',
    lineColor:'#666666', clusterBkg:'#fbfbfb', clusterBorder:'#d6d6d6',
    actorBkg:'#e8f1fc', actorBorder:'#257de0', noteBkgColor:'#fef6e6', noteBorderColor:'#f2a600'}});
const {svg} = await mermaid.render('d', document.getElementById('src').textContent);
document.getElementById('box').innerHTML = svg;
window.__done = true;
</script></head><body><pre id="src" style="display:none">__SRC__</pre><div id="box"></div></body></html>"""


def render_diagrams(page) -> None:
    for mmd in sorted(DIAG.glob("*.mmd")):
        src = html.escape(mmd.read_text(encoding="utf-8"))
        # set_content не пересоздаёт window: без сброса __done остаётся true от прошлой схемы
        # и скриншот снимается до рендера (пустая картинка)
        page.goto("about:blank")
        page.set_content(MERMAID_PAGE.replace("__SRC__", src))
        page.wait_for_function("window.__done === true", timeout=30000)
        page.locator("#box").screenshot(path=str(IMG / f"diagram-{mmd.stem}.png"))
        print(f"diagram-{mmd.stem}.png")


# --------------------------------------------------------------------------- charts

CHART_CSS = """
.viz-root{--surface-1:#ffffff;--page:#f9f9f9;--text-primary:#191919;--text-secondary:#666666;
  --grid:#e7e7e7;--axis:#c2c2c2;--series-1:#257de0;--series-2:#f47230;--good:#006c10}
body{margin:0;background:var(--page)}
.viz-root{font-family:system-ui,-apple-system,"Segoe UI",sans-serif;color:var(--text-primary);
  background:var(--surface-1);padding:24px 28px;width:900px;border-radius:12px;
  box-shadow:0 0 0 1px rgba(11,11,11,.10)}
h2{margin:0 0 4px;font-size:18px;font-weight:600}
.sub{margin:0 0 18px;color:var(--text-secondary);font-size:13px}
.tiles{display:flex;gap:12px;margin-bottom:22px}
.tile{flex:1;border-radius:10px;padding:14px 16px;box-shadow:0 0 0 1px rgba(11,11,11,.10)}
.tile .k{font-size:12px;color:var(--text-secondary);margin-bottom:6px}
.tile .v{font-size:26px;font-weight:600;display:flex;align-items:baseline;gap:10px}
.tile .from{font-size:15px;color:var(--text-secondary);font-weight:400;text-decoration:line-through}
.tile .arrow{font-size:15px;color:var(--text-secondary)}
.legend{display:flex;gap:18px;font-size:12px;color:var(--text-secondary);margin:0 0 10px}
.legend i{display:inline-block;width:10px;height:10px;border-radius:2px;margin-right:6px;vertical-align:-1px}
.row{position:relative;z-index:1;display:grid;grid-template-columns:210px 1fr;align-items:center;column-gap:12px;margin:0 0 12px}
.row .name{font-size:13px;text-align:right;color:var(--text-primary)}
.bars{display:flex;flex-direction:column;gap:2px}
.bar{display:flex;align-items:center;gap:8px;height:14px}
.bar .fill{height:14px;border-radius:0 4px 4px 0;min-width:2px}
.bar .val{font-size:11.5px;color:var(--text-secondary);font-variant-numeric:tabular-nums;white-space:nowrap}
.axis{display:grid;grid-template-columns:210px 1fr;column-gap:12px;margin-top:4px}
.ticks{position:relative;height:16px;border-top:1px solid var(--axis);font-size:11px;color:var(--text-secondary)}
.ticks span{position:absolute;top:3px;transform:translateX(-50%);white-space:nowrap;font-variant-numeric:tabular-nums}
.plot{position:relative}
.gridline{position:absolute;top:0;bottom:0;width:1px;background:var(--grid)}
.gridlayer{position:absolute;top:0;bottom:0;z-index:0}
.note{margin:14px 0 0;font-size:11.5px;color:var(--text-secondary)}
"""


def bar_rows(rows, maxv, ticks, fmt_tick, plot_w=620):
    grid = "".join(f'<div class="gridline" style="left:{t / maxv * plot_w}px"></div>' for t in ticks)
    body = ""
    for name, items in rows:
        bars = ""
        for color, value, label in items:
            w = max(2, value / maxv * plot_w) if value else 0
            fill = f'<div class="fill" style="width:{w}px;background:{color}"></div>' if value else ""
            bars += f'<div class="bar">{fill}<span class="val">{label}</span></div>'
        body += f'<div class="row"><div class="name">{name}</div><div class="bars">{bars}</div></div>'
    tick_html = "".join(f'<span style="left:{t / maxv * plot_w}px">{fmt_tick(t)}</span>' for t in ticks)
    return (f'<div class="plot">{body}<div class="gridlayer" style="left:222px;width:{plot_w}px">'
            f'{grid}</div></div><div class="axis"><div></div><div class="ticks" style="width:{plot_w}px">'
            f'{tick_html}</div></div>')


def legend():
    return ('<div class="legend"><span><i style="background:var(--series-2)"></i>start (как было)</span>'
            '<span><i style="background:var(--series-1)"></i>solution (эталон)</span></div>')


def render_charts(page, stats: dict) -> None:
    # --- Lab 01: плитки + уязвимости по severity
    tiles = "".join(
        f'<div class="tile"><div class="k">{k}</div><div class="v"><span class="from">{a}</span>'
        f'<span class="arrow">→</span><span>{b}</span></div></div>' for k, a, b in LAB01["tiles"])
    rows = [(sev, [("var(--series-2)", s, f"{s:,}".replace(",", " ")),
                   ("var(--series-1)", g, f"{g:,}".replace(",", " "))])
            for sev, s, g in zip(LAB01["severity"], LAB01["start"], LAB01["solution"])]
    chart = bar_rows(rows, 10000, [0, 2500, 5000, 7500, 10000], lambda t: f"{t:,}".replace(",", " "))
    doc = (f"<html><head><meta charset='utf-8'><style>{CHART_CSS}</style></head><body style='padding:16px'>"
           f"<div class='viz-root'><h2>Lab 01: образ до и после харденинга</h2>"
           f"<p class='sub'>Trivy 0.58, все найденные уязвимости по severity · lab01-app:start vs lab01-app:solution</p>"
           f"<div class='tiles'>{tiles}</div>{legend()}{chart}"
           f"<p class='note'>В эталоне остаются 47 HIGH без доступного фикса: гейт ломает билд только на исправимых "
           f"(--ignore-unfixed), иначе он красный всегда и его начинают игнорировать.</p></div></body></html>")
    page.set_content(doc)
    page.locator(".viz-root").screenshot(path=str(IMG / "chart-lab01-cve.png"))
    print("chart-lab01-cve.png")

    # --- все лабы: доля пройденных проверок
    rows = []
    for lab, title in LABS:
        if lab not in stats:
            continue
        (sp, sf), (gp, gf) = stats[lab]["start"], stats[lab]["solution"]
        rows.append((title, [("var(--series-2)", sp / (sp + sf) * 100, f"{sp}/{sp + sf}"),
                             ("var(--series-1)", gp / (gp + gf) * 100, f"{gp}/{gp + gf}")]))
    chart = bar_rows(rows, 100, [0, 25, 50, 75, 100], lambda t: f"{t}%")
    doc = (f"<html><head><meta charset='utf-8'><style>{CHART_CSS}</style></head><body style='padding:16px'>"
           f"<div class='viz-root'><h2>Проверки verify.ps1: start vs solution</h2>"
           f"<p class='sub'>Доля пройденных проверок, подпись: пройдено / всего · реальный прогон на Docker Desktop "
           f"k8s 1.36 (kind), Kyverno 1.20, Falco 0.45</p>{legend()}{chart}"
           f"<p class='note'>В start часть проверок зелёная специально: это то, что уже работает (приложение "
           f"отвечает, DNS ходит, пример-политика дана). Задача - дотянуть остальное, ничего не сломав.</p>"
           f"</div></body></html>")
    page.set_content(doc)
    page.locator(".viz-root").screenshot(path=str(IMG / "chart-checks.png"))
    print("chart-checks.png")
    (ROOT / "docs" / "_build" / "checks.json").write_text(json.dumps(stats, indent=1), encoding="utf-8")


def main() -> None:
    IMG.mkdir(parents=True, exist_ok=True)
    with sync_playwright() as pw:
        browser = pw.chromium.launch()
        page = browser.new_page(device_scale_factor=2, viewport={"width": 1500, "height": 900})
        stats = render_terminals(page)
        render_diagrams(page)
        render_charts(page, stats)
        browser.close()


if __name__ == "__main__":
    main()
