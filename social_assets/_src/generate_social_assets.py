#!/usr/bin/env python3
"""Generate Instagram (1080x1350) and LinkedIn (1920x1080) UI/UX showcase graphics for SpeedShare."""

import math
import subprocess
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SOCIAL_DIR = ROOT / "social_assets"
IG_DIR = SOCIAL_DIR / "instagram"
LI_DIR = SOCIAL_DIR / "linkedin"
TPL_DIR = SOCIAL_DIR / "_src" / "templates"
RAW_DIR = SOCIAL_DIR / "_src" / "raw"

CHROME_BIN = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

for d in (IG_DIR, LI_DIR, TPL_DIR, RAW_DIR):
    d.mkdir(parents=True, exist_ok=True)


def make_qr_svg(size_px=150, fg="#0E1726"):
    """Deterministic 21x21 QR-style SVG with authentic finder patterns."""
    n = 21
    rects = []
    for y in range(n):
        for x in range(n):
            in_tl = x < 7 and y < 7
            in_tr = x > 13 and y < 7
            in_bl = x < 7 and y > 13
            if in_tl or in_tr or in_bl:
                lx = x if x < 7 else x - 14
                ly = y if y < 7 else y - 14
                on = lx in (0, 6) or ly in (0, 6) or (2 <= lx <= 4 and 2 <= ly <= 4)
            elif x == 6 or y == 6:
                on = (x + y) % 2 == 0
            elif (x < 8 and y < 8) or (x > 12 and y < 8) or (x < 8 and y > 12):
                on = False
            else:
                h = ((x * 73856093) ^ (y * 19349663) ^ (x * y * 83492791) ^ 0x5A3C) % 11
                on = h < 5
            if on:
                rects.append(f'<rect x="{x}" y="{y}" width="1" height="1" rx="0.14"/>')
    return (
        f'<svg width="{size_px}" height="{size_px}" viewBox="0 0 {n} {n}" '
        f'fill="{fg}" xmlns="http://www.w3.org/2000/svg">{"".join(rects)}</svg>'
    )


def app_logo_svg(size=44, rounded=True):
    """Crisp SpeedShare geometric transfer mark."""
    rx = '28' if rounded else '0'
    return f'''<svg width="{size}" height="{size}" viewBox="0 0 128 128" xmlns="http://www.w3.org/2000/svg">
  <defs>
    <linearGradient id="ssg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#3556FF"/>
      <stop offset="55%" stop-color="#2540E8"/>
      <stop offset="100%" stop-color="#13228F"/>
    </linearGradient>
    <radialGradient id="ssglow" cx="0.82" cy="0.85" r="0.65">
      <stop offset="0%" stop-color="#4CD39B" stop-opacity="0.38"/>
      <stop offset="100%" stop-color="#4CD39B" stop-opacity="0"/>
    </radialGradient>
  </defs>
  <rect width="128" height="128" rx="{rx}" fill="url(#ssg)"/>
  <rect width="128" height="128" rx="{rx}" fill="url(#ssglow)"/>
  <circle cx="64" cy="64" r="52" fill="none" stroke="rgba(255,255,255,0.16)" stroke-width="2"/>
  <circle cx="64" cy="64" r="40" fill="none" stroke="rgba(255,255,255,0.10)" stroke-width="1.5"/>
  <path d="M35 45V75H65" fill="none" stroke="#FFFFFF" stroke-width="8.5" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M51 34V59H76" fill="none" stroke="rgba(255,255,255,0.75)" stroke-width="7.5" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M93 83V53H63" fill="none" stroke="#4CD39B" stroke-width="8.5" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M77 94V69H52" fill="none" stroke="rgba(255,255,255,0.92)" stroke-width="7.5" stroke-linecap="round" stroke-linejoin="round"/>
</svg>'''


ICONS = {
    "nearby": '<circle cx="12" cy="12" r="2"/><path d="M16.2 7.8a6 6 0 0 1 0 8.4M7.8 16.2a6 6 0 0 1 0-8.4M19 5a10 10 0 0 1 0 14M5 19A10 10 0 0 1 5 5"/>',
    "activity": '<path d="M7 7h12l-3-3M17 17H5l3 3"/>',
    "browse": '<path d="M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>',
    "settings": '<circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3M4.9 4.9 7 7M17 17l2.1 2.1M4.9 19.1 7 17M17 7l2.1-2.1"/>',
    "upload": '<path d="M12 16V4m-5 5 5-5 5 5M4 20h16"/>',
    "down": '<path d="M12 4v11m-5-4 5 5 5-5M5 20h14"/>',
    "up": '<path d="M12 20V9m-5 4 5-5 5 5M5 4h14"/>',
    "send": '<path d="m22 2-7 20-4-9-9-4zM22 2 11 13"/>',
    "plus": '<path d="M12 5v14M5 12h14"/>',
    "x": '<path d="M6 6l12 12M18 6 6 18"/>',
    "qr": '<rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/><path d="M14 14h3v3h-3zM20 14v7M14 20h3"/>',
    "play": '<path d="M7 4v16l13-8z" fill="currentColor" stroke="none"/>',
    "pause": '<path d="M8 5v14M16 5v14"/>',
    "phone": '<rect x="7" y="2" width="10" height="20" rx="2"/><path d="M11 18h2"/>',
    "pc": '<rect x="3" y="4" width="18" height="12" rx="2"/><path d="M8 20h8M12 16v4"/>',
    "laptop": '<path d="M4 6a2 2 0 0 1 2-2h12a2 2 0 0 1 2 2v9H4z"/><path d="M2 18h20"/>',
    "tablet": '<rect x="4" y="2" width="16" height="20" rx="2"/><path d="M11 18h2"/>',
    "film": '<rect x="2" y="5" width="14" height="14" rx="2"/><path d="m22 7-6 4 6 4z"/>',
    "music": '<path d="M9 18V5l12-2v13"/><circle cx="6" cy="18" r="3"/><circle cx="18" cy="16" r="3"/>',
    "file": '<path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8zM14 2v6h6"/>',
    "image": '<rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="9" cy="10" r="1.5"/><path d="m21 16-5-5-9 9"/>',
    "lock": '<rect x="4" y="11" width="16" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/>',
    "search": '<circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/>',
    "refresh": '<path d="M21 12a9 9 0 1 1-2.64-6.36"/><path d="M21 3v6h-6"/>',
    "copy": '<rect x="9" y="9" width="11" height="11" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/>',
    "external": '<path d="M14 3h7v7M10 14 21 3M19 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2h6"/>',
    "shield": '<path d="M12 2 4 5v6c0 5.2 3.4 9.9 8 11 4.6-1.1 8-5.8 8-11V5z"/><path d="m9 12 2 2 4-4"/>',
    "wifi": '<path d="M5 12.55a11 11 0 0 1 14.08 0"/><path d="M1.42 9a16 16 0 0 1 21.16 0"/><path d="M8.53 16.11a6 6 0 0 1 6.95 0"/><circle cx="12" cy="20" r="1" fill="currentColor"/>',
    "check": '<path d="M20 6 9 17l-5-5"/>',
    "folder": '<path d="M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>',
    "globe": '<circle cx="12" cy="12" r="10"/><path d="M2 12h20M12 2a15.3 15.3 0 0 1 4 10 15.3 15.3 0 0 1-4 10 15.3 15.3 0 0 1-4-10 15.3 15.3 0 0 1 4-10z"/>',
    "bolt": '<path d="M13 2 3 14h9l-1 8 10-12h-9z"/>',
    "sparkles": '<path d="M12 3l1.6 4.4L18 9l-4.4 1.6L12 15l-1.6-4.4L6 9l4.4-1.6z"/>',
    "layers": '<path d="m12 2 10 5-10 5-10-5zM2 12l10 5 10-5M2 17l10 5 10-5"/>',
    "arrow_right": '<path d="M5 12h14m-6-6 6 6-6 6"/>',
    "moon": '<path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/>',
    "sun": '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.93 4.93l1.41 1.41M17.66 17.66l1.41 1.41M2 12h2M20 12h2M4.93 19.07l1.41-1.41M17.66 6.34l1.41-1.41"/>',
}


def ic(name, size=18, stroke=1.9):
    return (
        f'<svg width="{size}" height="{size}" viewBox="0 0 24 24" fill="none" '
        f'stroke="currentColor" stroke-width="{stroke}" stroke-linecap="round" '
        f'stroke-linejoin="round">{ICONS[name]}</svg>'
    )


BASE_CSS = """
* { box-sizing: border-box; margin: 0; padding: 0; }
html, body {
  width: 100%; height: 100%; overflow: hidden;
  font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", "Segoe UI", "Inter", "Helvetica Neue", Arial, sans-serif;
  -webkit-font-smoothing: antialiased;
}
.theme-light {
  --bg: #EEF2F6; --s: #FFFFFF; --s2: #E3E9F0; --ink: #0E1726;
  --mut: #566478; --line: #D5DDE7; --ac: #2540E8; --acs: #E1E7FF;
  --on: #FFFFFF; --ok: #0E7F5A; --oks: #DCF2E8; --er: #C62828;
}
.theme-dark {
  --bg: #0D131B; --s: #151D28; --s2: #1E2835; --ink: #E8EDF4;
  --mut: #93A1B5; --line: #263140; --ac: #7F94FF; --acs: #1D2646;
  --on: #0A0F1E; --ok: #4CD39B; --oks: #12332A; --er: #FF8A80;
}

.ig-canvas {
  width: 1080px; height: 1350px; position: relative; overflow: hidden;
  display: flex; flex-direction: column;
}
.li-canvas {
  width: 1920px; height: 1080px; position: relative; overflow: hidden;
  display: flex; flex-direction: column;
}

/* Architectural subtle background grid */
.bg-grid-dark::before {
  content: ""; position: absolute; inset: 0; pointer-events: none;
  background-image: linear-gradient(rgba(255,255,255,0.035) 1px, transparent 1px),
                    linear-gradient(90deg, rgba(255,255,255,0.035) 1px, transparent 1px);
  background-size: 48px 48px;
}
.bg-grid-light::before {
  content: ""; position: absolute; inset: 0; pointer-events: none;
  background-image: linear-gradient(rgba(14,23,38,0.04) 1px, transparent 1px),
                    linear-gradient(90deg, rgba(14,23,38,0.04) 1px, transparent 1px);
  background-size: 48px 48px;
}

/* Header typography */
.ig-top {
  padding: 46px 56px 0; display: flex; justify-content: space-between; align-items: center; z-index: 4;
}
.brand-pill {
  display: inline-flex; align-items: center; gap: 10px;
  padding: 7px 14px 7px 8px; border-radius: 999px;
  font-size: 15px; font-weight: 700; letter-spacing: 0.04em;
}
.slide-num {
  padding: 7px 14px; border-radius: 999px;
  font-size: 14px; font-weight: 700; font-variant-numeric: tabular-nums;
}
.ig-head {
  padding: 22px 56px 0; z-index: 4;
}
.eyebrow {
  display: inline-flex; align-items: center; gap: 7px;
  padding: 6px 14px; border-radius: 999px;
  font-size: 13px; font-weight: 700; letter-spacing: 0.08em; text-transform: uppercase;
  margin-bottom: 12px;
}
.ig-h1 {
  font-size: 52px; line-height: 1.05; font-weight: 800; letter-spacing: -0.035em;
}
.ig-sub {
  font-size: 21px; line-height: 1.38; font-weight: 500; margin-top: 10px; max-width: 920px;
}

/* Phone Mockup (exact SpeedShare proportions ~390x810 logical, crisp 1:1 CSS px) */
.phone-frame {
  width: 396px; height: 780px; border-radius: 46px;
  background: linear-gradient(155deg, #273042, #090D16);
  padding: 10px; position: relative; flex: none;
  box-shadow: 0 34px 80px rgba(4, 10, 26, 0.44), 0 0 0 1.5px rgba(255,255,255,0.16);
}
.phone-screen {
  width: 100%; height: 100%; border-radius: 37px; overflow: hidden;
  background: var(--bg); color: var(--ink);
  display: flex; flex-direction: column; position: relative;
}
.phone-status {
  height: 36px; padding: 12px 24px 0; display: flex; align-items: center; justify-content: space-between;
  font-size: 12.5px; font-weight: 600; color: var(--ink); position: relative; flex: none;
}
.phone-cam {
  width: 14px; height: 14px; border-radius: 50%; background: #0A0E17;
  position: absolute; left: 50%; top: 11px; transform: translateX(-50%);
  box-shadow: inset 0 0 0 1.5px rgba(255,255,255,0.12);
}
.status-r { display: flex; align-items: center; gap: 6px; font-size: 11.5px; }
.bat {
  width: 22px; height: 11px; border-radius: 3px; border: 1.5px solid currentColor;
  padding: 1.5px; display: inline-flex; align-items: center; position: relative;
}
.bat::after {
  content: ""; position: absolute; right: -3.5px; width: 2px; height: 5px;
  border-radius: 0 1px 1px 0; background: currentColor;
}
.bat i { width: 82%; height: 100%; background: currentColor; border-radius: 1px; display: block; }

.p-head {
  padding: 10px 20px 10px; display: flex; align-items: flex-end; justify-content: space-between; flex: none;
}
.p-head h2 { font-size: 27px; line-height: 1.08; font-weight: 700; letter-spacing: -0.03em; }
.p-head p { font-size: 12.5px; color: var(--mut); margin-top: 2px; }
.p-gear {
  width: 36px; height: 36px; border-radius: 50%; background: var(--s2);
  display: grid; place-items: center; color: var(--ink);
}
.p-body {
  flex: 1; padding: 0 15px 10px; display: flex; flex-direction: column; gap: 10px; overflow: hidden;
}

/* True curved notched bottom bar matching _NotchedBottomBarPainter */
.p-nav-wrap {
  position: relative; height: 80px; flex: none; margin-top: auto;
}
.p-nav-svg {
  position: absolute; left: 0; right: 0; bottom: 0; width: 100%; height: 80px; display: block;
}
.p-nav-items {
  position: absolute; left: 0; right: 0; bottom: 0; height: 60px;
  display: grid; grid-template-columns: 1fr 1fr 70px 1fr 1fr;
  align-items: center; padding: 0 6px 6px; z-index: 2;
}
.p-tab {
  display: flex; flex-direction: column; align-items: center; gap: 2px;
  font-size: 11px; font-weight: 500; color: var(--mut);
}
.p-tab.on { color: var(--ac); font-weight: 700; }
.p-fab {
  position: absolute; left: 50%; top: 1px; transform: translateX(-50%);
  width: 50px; height: 50px; border-radius: 50%;
  background: var(--s); border: 1.2px solid var(--line);
  box-shadow: 0 4px 14px rgba(10, 18, 36, 0.16);
  display: grid; place-items: center; color: var(--ac); z-index: 3;
}
.p-fab-badge {
  position: absolute; right: -3px; top: -3px;
  background: var(--ac); color: #fff; font-size: 10px; font-weight: 700;
  padding: 1.5px 5.5px; border-radius: 99px; border: 2px solid var(--s);
}

/* Mobile UI cards */
.card {
  background: var(--s); border: 1px solid var(--line); border-radius: 15px; padding: 12px;
}
.card.ok { background: var(--oks); border-color: var(--ok); }
.card.ac { background: var(--acs); border-color: var(--ac); }
.row {
  background: var(--s); border: 1px solid var(--line); border-radius: 12px;
  padding: 9px 11px; display: flex; align-items: center; gap: 10px;
}
.row.sel { background: var(--acs); border-color: var(--ac); }
.ico {
  width: 34px; height: 34px; border-radius: 9px; background: var(--s2);
  color: var(--ac); display: grid; place-items: center; flex: none;
}
.ico.ok { background: var(--oks); color: var(--ok); }
.meta { flex: 1; min-width: 0; }
.meta b { display: block; font-size: 13.5px; font-weight: 600; color: var(--ink); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.meta small { display: block; font-size: 11.5px; color: var(--mut); margin-top: 1px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.btn {
  display: inline-flex; align-items: center; justify-content: center; gap: 5px;
  padding: 8px 13px; border-radius: 9px; font-size: 12.5px; font-weight: 600;
  background: var(--s2); color: var(--ink); white-space: nowrap;
}
.btn.pri { background: var(--ac); color: var(--on); }
.btn.ok { background: var(--ok); color: #fff; }
.btn.sm { padding: 5px 10px; font-size: 11.5px; border-radius: 8px; }
.track { height: 7px; border-radius: 4px; background: var(--s2); overflow: hidden; margin: 8px 0 6px; }
.track i { display: block; height: 100%; background: var(--ac); border-radius: 4px; }
.track i.ok { background: var(--ok); }
.chip {
  padding: 4.5px 11px; border-radius: 99px; font-size: 11.5px; font-weight: 600;
  background: var(--s); border: 1px solid var(--line); color: var(--ink); white-space: nowrap;
}
.chip.on { background: var(--ink); color: var(--bg); border-color: var(--ink); }

/* Mobile Radar */
.p-radar {
  position: relative; width: 226px; height: 226px; margin: 2px auto 0; flex: none;
}
.r-ring {
  position: absolute; left: 50%; top: 50%; transform: translate(-50%, -50%);
  border-radius: 50%; border: 1px solid var(--line);
}
.r-ping {
  position: absolute; left: 50%; top: 50%; width: 72%; height: 72%;
  transform: translate(-50%, -50%); border-radius: 50%;
  border: 1.8px solid var(--ac); opacity: 0.35;
}
.r-you {
  position: absolute; left: 50%; top: 50%; transform: translate(-50%, -50%);
  width: 14px; height: 14px; border-radius: 50%; background: var(--ac);
  box-shadow: 0 0 0 6px var(--acs);
}
.r-node {
  position: absolute; transform: translate(-50%, -50%);
  width: 42px; height: 42px; border-radius: 50%;
  background: var(--s); border: 1.5px solid var(--line);
  display: grid; place-items: center; color: var(--ink);
  box-shadow: 0 4px 12px rgba(14,23,38,0.10);
}
.r-node.sel { background: var(--acs); border-color: var(--ac); color: var(--ac); }
.r-node span {
  position: absolute; top: 100%; margin-top: 3px; white-space: nowrap;
  font-size: 11px; font-weight: 600; color: var(--ink);
}
.r-scan {
  position: absolute; right: 2px; top: 2px;
  padding: 4px 9px; border-radius: 8px; font-size: 11px; font-weight: 600;
  background: var(--s2); color: var(--ink); border: 1px solid var(--line);
  display: inline-flex; align-items: center; gap: 4px;
}

/* Audio Mini Player Bar */
.mini-bar {
  display: flex; align-items: center; gap: 9px; padding: 8px 14px;
  background: var(--s); border-top: 1px solid var(--line); flex: none;
}

/* Desktop Window Frame */
.win-frame {
  border-radius: 16px; background: var(--bg); color: var(--ink);
  border: 1px solid var(--line); overflow: hidden;
  box-shadow: 0 36px 90px rgba(4, 10, 28, 0.42), 0 0 0 1px rgba(255,255,255,0.08);
  display: flex; flex-direction: column; position: relative;
}
.win-bar {
  height: 36px; padding: 0 14px; background: var(--s2); border-bottom: 1px solid var(--line);
  display: flex; align-items: center; justify-content: space-between; flex: none;
}
.mac-dots { display: flex; gap: 7px; align-items: center; }
.mac-dots i { width: 11px; height: 11px; border-radius: 50%; display: block; }
.win-body { flex: 1; display: flex; min-height: 0; }
.win-side {
  width: 196px; padding: 14px 10px; background: var(--s);
  border-right: 1px solid var(--line); display: flex; flex-direction: column; gap: 4px; flex: none;
}
.w-brand {
  display: flex; align-items: center; gap: 9px; padding: 2px 10px 14px;
  font-size: 16px; font-weight: 700; letter-spacing: -0.02em;
}
.w-nav {
  display: flex; align-items: center; gap: 10px; padding: 9px 11px;
  border-radius: 10px; font-size: 13.5px; font-weight: 500; color: var(--mut);
}
.w-nav.on { background: var(--acs); color: var(--ac); font-weight: 600; }
.w-me {
  margin-top: auto; padding: 10px 12px; border-radius: 11px; background: var(--s2);
  display: flex; flex-direction: column; gap: 1px;
}
.w-me small { font-size: 11.5px; color: var(--mut); }
.w-me b { font-size: 13.5px; font-weight: 600; color: var(--ink); }
.win-main {
  flex: 1; display: flex; flex-direction: column; min-width: 0; background: var(--bg);
}
.w-head { padding: 18px 24px 12px; }
.w-head h2 { font-size: 24px; font-weight: 700; letter-spacing: -0.025em; }
.w-head p { font-size: 13px; color: var(--mut); margin-top: 2px; }
.w-cols {
  flex: 1; padding: 0 24px 20px; display: grid; gap: 22px; align-items: start;
}

/* Switch */
.sw {
  width: 40px; height: 24px; border-radius: 12px; background: var(--s2); border: 1px solid var(--line);
  position: relative; flex: none;
}
.sw::after {
  content: ""; position: absolute; top: 3px; left: 3px; width: 16px; height: 16px;
  border-radius: 50%; background: var(--mut);
}
.sw.on { background: var(--ac); border-color: var(--ac); }
.sw.on::after { left: 19px; background: var(--on); }

/* Feature annotation pills */
.anno-grid {
  display: grid; gap: 14px; z-index: 4;
}
.anno-card {
  border-radius: 18px; padding: 16px 18px;
  display: flex; flex-direction: column; gap: 6px;
}
.anno-card b { font-size: 16px; font-weight: 700; letter-spacing: -0.01em; }
.anno-card p { font-size: 13.5px; line-height: 1.38; }
"""


def notched_nav_html(active_tab="nearby", badge=None, theme="light"):
    if theme == "light":
        fill = "#FFFFFF"
        line = "#D5DDE7"
    else:
        fill = "#151D28"
        line = "#263140"

    # SVG path matching MainScreen.dart _NotchedBottomBarPainter smoothly across 376px viewBox
    # Bar top is at y=20, height=80 (so body is y=20..80), center x=188, notch radius=31
    notch_svg = f'''
    <svg class="p-nav-svg" viewBox="0 0 376 80" preserveAspectRatio="none" xmlns="http://www.w3.org/2000/svg">
      <defs>
        <filter id="navsh_{theme}" x="-10%" y="-30%" width="120%" height="150%">
          <feDropShadow dx="0" dy="-2" stdDeviation="4" flood-color="#000000" flood-opacity="0.08"/>
        </filter>
      </defs>
      <path d="M 0,20 L 143,20 C 154,20 156,22 159,28 C 166,44 176,51 188,51 C 200,51 210,44 217,28 C 220,22 222,20 233,20 L 376,20 L 376,80 L 0,80 Z"
            fill="{fill}" filter="url(#navsh_{theme})"/>
      <path d="M 0,20 L 143,20 C 154,20 156,22 159,28 C 166,44 176,51 188,51 C 200,51 210,44 217,28 C 220,22 222,20 233,20 L 376,20"
            fill="none" stroke="{line}" stroke-width="1.2"/>
    </svg>'''

    tabs = [
        ("nearby", "Nearby", "nearby"),
        ("activity", "Activity", "activity"),
        ("browse", "Browse", "browse"),
        ("settings", "Settings", "settings"),
    ]
    cells = []
    for tid, lbl, ico_n in tabs[:2]:
        cls = "p-tab on" if active_tab == tid else "p-tab"
        cells.append(f'<div class="{cls}">{ic(ico_n, 19, 2.0)}<span>{lbl}</span></div>')
    cells.append("<div></div>")
    for tid, lbl, ico_n in tabs[2:]:
        cls = "p-tab on" if active_tab == tid else "p-tab"
        cells.append(f'<div class="{cls}">{ic(ico_n, 19, 2.0)}<span>{lbl}</span></div>')

    badge_html = f'<span class="p-fab-badge">{badge}</span>' if badge else ""
    return f"""
    <div class="p-nav-wrap">
      {notch_svg}
      <div class="p-nav-items">{"".join(cells)}</div>
      <div class="p-fab">{ic("upload", 21, 2.1)}{badge_html}</div>
    </div>"""


def phone_shell(theme="light", title="Nearby", subtitle="Visible as Swift Falcon", active_tab="nearby",
                body_html="", badge=None, mini_html="", modal_html="", is_settings=False, style_attr=""):
    theme_cls = f"theme-{theme}"
    gear = "" if is_settings else f'<div class="p-gear">{ic("settings", 17, 1.9)}</div>'
    return f"""
    <div class="phone-frame" style="{style_attr}">
      <div class="phone-screen {theme_cls}">
        <div class="phone-status">
          <span>10:24</span>
          <div class="phone-cam"></div>
          <div class="status-r">
            {ic("wifi", 13, 2.2)}
            <span>5G</span>
            <span class="bat"><i></i></span>
          </div>
        </div>
        <div class="p-head">
          <div><h2>{title}</h2><p>{subtitle}</p></div>
          {gear}
        </div>
        <div class="p-body">{body_html}</div>
        {mini_html}
        {notched_nav_html(active_tab, badge, theme)}
        {modal_html}
      </div>
    </div>"""


def desktop_shell(theme="light", active_tab="nearby", title="Nearby", subtitle="Visible as Navin’s PC",
                  content_html="", cols="1fr 310px", mini_html="", overlay_html="",
                  me_label="This PC", me_name="Navin’s PC", me_ip="192.168.1.105",
                  width=880, height=580, style_attr=""):
    theme_cls = f"theme-{theme}"
    navs = [
        ("nearby", "Nearby", "nearby"),
        ("activity", "Activity", "activity"),
        ("browse", "Browse", "browse"),
        ("settings", "Settings", "settings"),
    ]
    nav_html = "".join(
        f'<div class="w-nav {"on" if active_tab == nid else ""}">{ic(icon_n, 17, 2.0)}<span>{lbl}</span></div>'
        for nid, lbl, icon_n in navs
    )
    return f"""
    <div class="win-frame {theme_cls}" style="width:{width}px;height:{height}px;{style_attr}">
      <div class="win-bar">
        <div class="mac-dots">
          <i style="background:#FF5F57;"></i>
          <i style="background:#FEBC2E;"></i>
          <i style="background:#28C840;"></i>
        </div>
        <div style="display:flex;align-items:center;gap:7px;font-size:12px;font-weight:600;color:var(--mut);">
          {app_logo_svg(16)}<span>SpeedShare</span>
        </div>
        <div style="width:42px;"></div>
      </div>
      <div class="win-body">
        <aside class="win-side">
          <div class="w-brand">{app_logo_svg(23)}<span>SpeedShare</span></div>
          {nav_html}
          <div class="w-me">
            <small>{me_label}</small>
            <b>{me_name}</b>
            <small style="font-variant-numeric:tabular-nums;">{me_ip}</small>
          </div>
        </aside>
        <main class="win-main">
          <div class="w-head"><h2>{title}</h2><p>{subtitle}</p></div>
          <div class="w-cols" style="grid-template-columns:{cols};">{content_html}</div>
          {mini_html}
        </main>
      </div>
      {overlay_html}
    </div>"""


def radar_html(nodes, size=226):
    # nodes: list of (label, icon_name, selected, r_pct, angle_rad)
    rings = ""
    for pct in (34, 60, 86, 100):
        rings += f'<div class="r-ring" style="width:{pct}%;height:{pct}%;"></div>'
    node_divs = ""
    for label, icon_name, selected, r_pct, ang in nodes:
        rad = (size * 0.44) * r_pct
        cx = size / 2 + rad * math.cos(ang)
        cy = size / 2 + rad * math.sin(ang)
        cls = "r-node sel" if selected else "r-node"
        node_divs += (
            f'<div class="{cls}" style="left:{cx:.1f}px;top:{cy:.1f}px;">'
            f'{ic(icon_name, 19, 1.9)}<span>{label}</span></div>'
        )
    return f"""
    <div class="p-radar" style="width:{size}px;height:{size}px;">
      {rings}
      <div class="r-ping"></div>
      <div class="r-you"></div>
      <div class="r-scan">{ic("refresh", 11, 2.2)}Scan</div>
      {node_divs}
    </div>"""


def wrap_doc(body_html, extra_css=""):
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<style>{BASE_CSS}
{extra_css}</style>
</head>
<body>
{body_html}
</body>
</html>"""


def render_html_to_png(html_str, out_raw_path, width, height, final_path):
    # Use zoom:0.5 + device-scale-factor=2 so Chrome captures exact retina crispness within screen bounds
    html_str = html_str.replace("<head>", "<head><style>html{zoom:0.5;}</style>", 1)
    win_w = math.ceil(width / 2)
    win_h = math.ceil(height / 2) + 48
    html_file = TPL_DIR / (out_raw_path.stem + ".html")
    html_file.write_text(html_str, encoding="utf-8")
    cmd = [
        CHROME_BIN,
        "--headless=new",
        "--disable-gpu",
        "--no-sandbox",
        "--user-data-dir=/tmp/ss_social_chrome",
        "--default-background-color=00000000",
        "--hide-scrollbars",
        "--force-device-scale-factor=2",
        f"--window-size={win_w},{win_h}",
        f"--screenshot={str(out_raw_path)}",
        html_file.as_uri(),
    ]
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    with Image.open(out_raw_path) as im:
        if im.size[0] >= width and im.size[1] >= height:
            im = im.crop((0, 0, width, height))
        else:
            im = im.resize((width, height), Image.Resampling.LANCZOS)
        im = im.convert("RGB")
        im.save(final_path, format="PNG", optimize=True)


# -----------------------------------------------------------------------------
# REUSABLE SCREEN BODIES (100% faithful to SpeedShare v1.2.5 Dart code)
# -----------------------------------------------------------------------------
def mobile_nearby_light_body():
    radar = radar_html([
        ("Navin’s PC", "pc", True, 0.60, -0.68),
        ("MacBook Air", "laptop", False, 0.72, 2.35),
        ("iPad Air", "tablet", False, 0.80, 0.72),
    ], size=220)
    return f"""
    {radar}
    <div class="row" style="margin-top:4px;">
      <div class="ico ok">{ic("wifi", 17, 2.0)}</div>
      <div class="meta"><b>Wi-Fi connected</b><small>192.168.1.42 · port 8080</small></div>
      <div class="btn sm">No Wi-Fi?</div>
    </div>
    <div class="card">
      <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:9px;">
        <div><b style="font-size:14px;">Send files</b><div style="font-size:11.5px;color:var(--mut);">2 files · 262 MB ready</div></div>
        <div class="btn pri sm">{ic("send", 12, 2.2)}Send to PC</div>
      </div>
      <div class="row" style="padding:8px 10px;">
        <div class="ico">{ic("film", 16, 2.0)}</div>
        <div class="meta"><b>Vacation_4K.mp4</b><small>248 MB · Original 4K</small></div>
      </div>
    </div>
    <div style="font-size:12px;font-weight:600;color:var(--mut);padding-left:2px;">Devices</div>
    <div class="row sel">
      <div class="ico" style="background:#fff;">{ic("pc", 17, 2.0)}</div>
      <div class="meta"><b>Navin’s PC</b><small>192.168.1.105</small></div>
      <span style="font-size:12.5px;font-weight:700;color:var(--ac);">Send</span>
    </div>
    """


def mobile_transfer_dark_body():
    return f"""
    <div class="card" style="border-color:var(--ac);">
      <div style="display:flex;justify-content:space-between;align-items:center;">
        <b style="font-size:14px;">Sending to Navin’s PC</b>
        <b style="font-size:14px;color:var(--ac);font-variant-numeric:tabular-nums;">72%</b>
      </div>
      <div class="track"><i style="width:72%;"></i></div>
      <div style="display:flex;justify-content:space-between;font-size:11.5px;color:var(--mut);margin-bottom:10px;">
        <span>Vacation_4K.mp4 · 1 of 3</span>
        <span style="color:var(--ok);font-weight:600;">64.2 MB/s · 4s left</span>
      </div>
      <div class="btn" style="width:100%;color:var(--er);padding:7px;">Cancel</div>
    </div>
    <div class="card ok">
      <div style="display:flex;justify-content:space-between;align-items:center;">
        <b style="font-size:13.5px;">Received 2 files from MacBook Pro</b>
        <b style="font-size:13.5px;color:var(--ok);">100%</b>
      </div>
      <div class="track"><i class="ok" style="width:100%;"></i></div>
      <div style="display:flex;justify-content:space-between;font-size:11.5px;color:var(--mut);">
        <span>Saved to Downloads/speedshare</span><span>Done</span>
      </div>
    </div>
    <div style="font-size:12px;font-weight:600;color:var(--mut);padding-left:2px;">Send queue (268.8 MB)</div>
    <div class="row">
      <div class="ico">{ic("film", 16, 2.0)}</div>
      <div class="meta"><b>Vacation_4K.mp4</b><small>248.0 MB · Sending now</small></div>
      <span style="font-size:12px;font-weight:700;color:var(--ac);">72%</span>
    </div>
    <div class="row">
      <div class="ico">{ic("file", 16, 2.0)}</div>
      <div class="meta"><b>Pitch_deck.pdf</b><small>14.0 MB · Queued</small></div>
      <span style="font-size:11.5px;color:var(--mut);">Waiting</span>
    </div>
    <div class="row">
      <div class="ico">{ic("image", 16, 2.0)}</div>
      <div class="meta"><b>IMG_0412_RAW.jpg</b><small>6.8 MB · Queued</small></div>
      <span style="font-size:11.5px;color:var(--mut);">Waiting</span>
    </div>
    """


def mobile_qr_modal_shell(theme="light"):
    bg_body = f"""
    <div class="row">
      <div class="ico">{ic("globe", 17, 2.0)}</div>
      <div class="meta"><b>Send to any browser</b><small>Active · Two-way QR sharing</small></div>
      <div class="sw on"></div>
    </div>
    """
    modal = f"""
    <div style="position:absolute;inset:0;background:rgba(6,10,22,0.58);display:flex;align-items:center;justify-content:center;padding:18px;z-index:10;">
      <div class="card" style="width:100%;border-radius:22px;padding:18px;box-shadow:0 24px 50px rgba(0,0,0,0.4);">
        <div style="display:flex;justify-content:space-between;align-items:flex-start;margin-bottom:12px;">
          <div>
            <b style="font-size:17px;display:block;">Open in a browser</b>
            <small style="font-size:12px;color:var(--mut);">Send or download files with zero app installed</small>
          </div>
          <div style="width:28px;height:28px;border-radius:50%;background:var(--s2);display:grid;place-items:center;">{ic("x", 14, 2.2)}</div>
        </div>
        <div style="width:154px;height:154px;margin:0 auto 12px;background:#fff;border-radius:14px;border:1px solid var(--line);display:grid;place-items:center;padding:10px;">
          {make_qr_svg(132, "#0E1726")}
        </div>
        <div style="display:flex;align-items:center;justify-content:space-between;gap:8px;padding:8px 8px 8px 11px;border-radius:11px;background:var(--s2);margin-bottom:10px;">
          <b style="font-size:12.5px;font-variant-numeric:tabular-nums;">http://192.168.1.42:8085</b>
          <div class="btn pri sm">{ic("copy", 11, 2.0)}Copy</div>
        </div>
        <div style="display:flex;gap:5px;flex-wrap:wrap;margin-bottom:8px;">
          <span class="chip on">iOS</span>
          <span class="chip">Windows</span>
          <span class="chip">macOS</span>
          <span class="chip">Android</span>
        </div>
        <p style="font-size:11.5px;line-height:1.38;color:var(--mut);">Open Safari or Chrome, scan the QR code, and download or upload files both ways.</p>
      </div>
    </div>
    """
    return phone_shell(theme, "Nearby", "Visible as Swift Falcon", "nearby", bg_body, modal_html=modal)


def mobile_browse_dark_shell():
    body = f"""
    <div style="display:flex;justify-content:space-between;align-items:center;">
      <div>
        <b style="font-size:15px;display:block;">Navin’s PC</b>
        <small style="font-size:11.5px;color:var(--ok);">4-digit PIN unlocked · 42 items</small>
      </div>
      <div class="btn sm">{ic("lock", 12, 2.0)}Lock</div>
    </div>
    <div style="display:flex;gap:5px;">
      <span class="chip on">All</span><span class="chip">Video</span><span class="chip">Music</span><span class="chip">Photos</span>
    </div>
    <div class="row">
      <div class="ico ok">{ic("film", 16, 2.0)}</div>
      <div class="meta"><b>Coastline_4K.mkv</b><small>310 MB · Seekable HTTP 206</small></div>
      <span style="color:var(--ac);">{ic("play", 15, 2.0)}</span>
    </div>
    <div class="row sel">
      <div class="ico">{ic("music", 16, 2.0)}</div>
      <div class="meta"><b>Midnight Horizon.mp3</b><small>8.7 MB · Playing live</small></div>
      <span style="color:var(--ac);">{ic("pause", 15, 2.0)}</span>
    </div>
    <div class="card">
      <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:8px;">
        <div><b style="font-size:13.5px;display:block;">Video Stream Player</b><small style="font-size:11px;color:var(--mut);">Coastline_4K.mkv · No download wait</small></div>
        <span style="background:var(--oks);color:var(--ok);padding:2px 7px;border-radius:6px;font-size:10.5px;font-weight:700;">4K HD</span>
      </div>
      <div style="height:88px;border-radius:11px;background:radial-gradient(circle at 75% 30%, rgba(76,211,155,0.22), transparent 55%), linear-gradient(135deg,#0D1322,#1A2444);padding:10px;display:flex;flex-direction:column;justify-content:space-between;margin-bottom:9px;">
        <div style="display:flex;justify-content:space-between;font-size:10px;font-weight:600;color:#E8EDF4;">
          <span style="background:rgba(0,0,0,0.45);padding:2px 7px;border-radius:99px;">Streaming from Navin’s PC</span>
          <span style="background:rgba(127,148,255,0.24);color:#A5B4FC;padding:2px 7px;border-radius:99px;">Instant Seek</span>
        </div>
        <div style="width:32px;height:32px;border-radius:50%;background:var(--ac);color:var(--on);display:grid;place-items:center;margin:0 auto;">{ic("play", 14, 2.0)}</div>
        <div style="display:flex;align-items:center;gap:6px;font-size:10px;color:#cbd5e1;">
          <span>14:22</span>
          <div style="flex:1;height:4px;border-radius:2px;background:rgba(255,255,255,0.2);overflow:hidden;"><i style="display:block;width:52%;height:100%;background:var(--ac);"></i></div>
          <span>27:40</span>
        </div>
      </div>
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:8px;">
        <div class="btn sm">{ic("external", 12, 2.0)}Open in VLC</div>
        <div class="btn pri sm">{ic("play", 12, 2.0)}Stream Now</div>
      </div>
    </div>
    """
    mini = f"""
    <div class="mini-bar">
      <div class="ico" style="width:32px;height:32px;">{ic("music", 15, 2.0)}</div>
      <div class="meta"><b>Midnight Horizon.mp3</b><small>Streaming · 01:42 / 03:56</small></div>
      <div class="btn pri sm">{ic("pause", 11, 2.0)}Pause</div>
    </div>"""
    return phone_shell("dark", "Browse", "Open files and media nearby", "browse", body, mini_html=mini)


def desktop_nearby_content():
    radar = radar_html([
        ("Pixel 9 Pro", "phone", True, 0.58, -0.68),
        ("iPad Air", "tablet", False, 0.70, 2.35),
        ("MacBook Air", "laptop", False, 0.80, 0.72),
    ], size=246)
    left = f"""
    <div style="display:flex;flex-direction:column;gap:14px;align-items:center;padding-top:4px;">
      {radar}
      <div class="row" style="width:100%;">
        <div class="ico ok">{ic("wifi", 17, 2.0)}</div>
        <div class="meta"><b>Wi-Fi connected</b><small>192.168.1.105 · port 8080</small></div>
        <div class="btn sm">No Wi-Fi?</div>
      </div>
    </div>"""
    right = f"""
    <div style="display:flex;flex-direction:column;gap:9px;min-width:0;">
      <div class="card" style="border-color:var(--ac);">
        <div style="display:flex;justify-content:space-between;align-items:center;">
          <b style="font-size:13.5px;">Sending to Pixel 9 Pro</b>
          <b style="font-size:13.5px;color:var(--ac);font-variant-numeric:tabular-nums;">74%</b>
        </div>
        <div class="track"><i style="width:74%;"></i></div>
        <div style="display:flex;justify-content:space-between;font-size:11px;color:var(--mut);">
          <span>Vacation_4K.mp4 · 1 of 3</span>
          <span style="color:var(--ok);font-weight:600;">64.2 MB/s · 3s left</span>
        </div>
      </div>
      <div style="display:flex;justify-content:space-between;align-items:center;font-size:12px;font-weight:600;color:var(--mut);">
        <span>Devices nearby</span><span>{ic("refresh", 14, 2.0)}</span>
      </div>
      <div class="row sel">
        <div class="ico" style="background:#fff;">{ic("phone", 16, 2.0)}</div>
        <div class="meta"><b>Pixel 9 Pro</b><small>Android 15 · 192.168.1.58</small></div>
        <span style="font-size:11.5px;font-weight:700;color:var(--ac);">Sending</span>
      </div>
      <div class="row">
        <div class="ico">{ic("tablet", 16, 2.0)}</div>
        <div class="meta"><b>iPad Air</b><small>iPadOS · 192.168.1.63</small></div>
        <span style="font-size:11.5px;color:var(--mut);">Ready</span>
      </div>
      <div class="row">
        <div class="ico">{ic("laptop", 16, 2.0)}</div>
        <div class="meta"><b>MacBook Air</b><small>macOS · 192.168.1.77</small></div>
        <span style="font-size:11.5px;color:var(--mut);">Ready</span>
      </div>
      <div class="row">
        <div class="ico">{ic("globe", 16, 2.0)}</div>
        <div class="meta"><b>Send to any browser</b><small>No app needed on device</small></div>
        <div class="sw"></div>
      </div>
    </div>"""
    return left + right


# -----------------------------------------------------------------------------
# GENERATE ALL 6 INSTAGRAM IMAGES (1080x1350) + 4 LINKEDIN IMAGES (1920x1080)
# -----------------------------------------------------------------------------
def build_social_pack():
    # =========================================================================
    # IG 01: COVER HERO — MOBILE + DESKTOP REDESIGN (1080x1350)
    # =========================================================================
    ig1_desktop = desktop_shell(
        theme="light", active_tab="nearby", title="Nearby", subtitle="Visible as Navin’s Mac",
        content_html=desktop_nearby_content(), cols="minmax(0,1fr) 280px",
        me_label="This Mac", me_name="MacBook Pro", me_ip="192.168.1.77",
        width=850, height=535,
        style_attr="position:absolute;right:46px;top:308px;z-index:2;"
    )
    ig1_phone = phone_shell(
        theme="dark", title="Nearby", subtitle="Visible as Pixel 9 Pro", active_tab="nearby",
        body_html=mobile_transfer_dark_body(), badge="3",
        style_attr="position:absolute;left:46px;top:450px;transform:scale(0.87);transform-origin:top left;z-index:3;"
    )
    ig1 = wrap_doc(f"""
    <div class="ig-canvas bg-grid-dark" style="background:radial-gradient(circle at 82% 24%, rgba(76,211,155,0.22), transparent 44%), radial-gradient(circle at 18% 72%, rgba(37,64,232,0.40), transparent 52%), linear-gradient(155deg, #070C1A 0%, #101A3B 54%, #1A2D7A 100%); color:#FFFFFF;">
      <div class="ig-top">
        <div class="brand-pill" style="background:rgba(255,255,255,0.10);border:1px solid rgba(255,255,255,0.18);">
          {app_logo_svg(28)}<span>SPEEDSHARE v1.2.5</span>
        </div>
        <div class="slide-num" style="background:rgba(76,211,155,0.16);border:1px solid rgba(76,211,155,0.40);color:#7AF0BD;">01 / 06 · NEW UI &amp; UX</div>
      </div>
      <div class="ig-head">
        <div class="eyebrow" style="background:rgba(127,148,255,0.18);border:1px solid rgba(127,148,255,0.42);color:#C3CEFF;">CROSS-PLATFORM REDESIGN</div>
        <h1 class="ig-h1">SpeedShare, Redesigned.</h1>
        <p class="ig-sub" style="color:rgba(232,237,244,0.88);">One calm, local-first UI/UX across Mobile &amp; Desktop — move gigabytes over Wi-Fi with zero internet.</p>
      </div>
      {ig1_desktop}
      {ig1_phone}
      <div style="position:absolute;right:56px;bottom:146px;z-index:5;background:rgba(13,19,27,0.88);backdrop-filter:blur(12px);border:1px solid rgba(76,211,155,0.45);border-radius:16px;padding:12px 18px;display:flex;align-items:center;gap:12px;box-shadow:0 20px 44px rgba(0,0,0,0.45);">
        <div style="width:12px;height:12px;border-radius:50%;background:#4CD39B;box-shadow:0 0 0 5px rgba(76,211,155,0.22);"></div>
        <div>
          <b style="font-size:17px;display:block;color:#FFFFFF;">64.2 MB/s · Bit-for-Bit Original</b>
          <small style="font-size:13px;color:#93A1B5;">Direct P2P Wi-Fi &amp; Hotspot · 0 MB Mobile Data</small>
        </div>
      </div>
      <div style="position:absolute;left:56px;right:56px;bottom:42px;z-index:5;display:flex;justify-content:space-between;align-items:center;padding:14px 20px;border-radius:16px;background:rgba(255,255,255,0.08);border:1px solid rgba(255,255,255,0.16);">
        <span style="font-size:15px;font-weight:600;color:#E8EDF4;">Android · iOS · Windows · macOS · Linux · Browser</span>
        <span style="font-size:14px;font-weight:700;color:#7AF0BD;display:inline-flex;align-items:center;gap:6px;">Swipe for Mobile &amp; Desktop {ic("arrow_right", 16, 2.2)}</span>
      </div>
    </div>""")
    render_html_to_png(ig1, RAW_DIR / "ig_01.png", 1080, 1350, IG_DIR / "01_redesign_hero_mobile_desktop.png")

    # =========================================================================
    # IG 02: MOBILE UI/UX — LIGHT + DARK & NOTCHED NAV (1080x1350)
    # =========================================================================
    ig2_p1 = phone_shell(
        theme="light", title="Nearby", subtitle="Visible as Swift Falcon", active_tab="nearby",
        body_html=mobile_nearby_light_body(), badge="2",
        style_attr="position:absolute;left:94px;top:310px;transform:scale(0.95);transform-origin:top left;z-index:2;"
    )
    ig2_p2 = phone_shell(
        theme="dark", title="Nearby", subtitle="Visible as Swift Falcon", active_tab="nearby",
        body_html=mobile_transfer_dark_body(), badge="3",
        style_attr="position:absolute;right:94px;top:368px;transform:scale(0.95);transform-origin:top right;z-index:3;"
    )
    ig2 = wrap_doc(f"""
    <div class="ig-canvas bg-grid-light" style="background:radial-gradient(circle at 20% 20%, rgba(37,64,232,0.14), transparent 45%), radial-gradient(circle at 85% 75%, rgba(14,127,90,0.14), transparent 45%), linear-gradient(165deg, #F5F8FC 0%, #E3EAF3 100%); color:#0E1726;">
      <div class="ig-top">
        <div class="brand-pill" style="background:#FFFFFF;border:1px solid #D5DDE7;color:#0E1726;">
          {app_logo_svg(28)}<span>SPEEDSHARE · MOBILE UI</span>
        </div>
        <div class="slide-num" style="background:#E1E7FF;border:1px solid #C5D1FF;color:#2540E8;">02 / 06 · MOBILE</div>
      </div>
      <div class="ig-head">
        <div class="eyebrow" style="background:#DCF2E8;border:1px solid #AEE3CB;color:#0E7F5A;">ANDROID &amp; IOS EXPERIENCE</div>
        <h1 class="ig-h1">Built for One-Thumb Speed.</h1>
        <p class="ig-sub" style="color:#475569;">Tokenized Light &amp; Dark Material 3 palettes, live Nearby Radar, and a curved notched quick-send dock.</p>
      </div>
      {ig2_p1}
      {ig2_p2}
      <div class="anno-grid" style="position:absolute;left:56px;right:56px;bottom:40px;grid-template-columns:repeat(3,1fr);">
        <div class="anno-card" style="background:#FFFFFF;border:1px solid #D5DDE7;box-shadow:0 12px 30px rgba(14,23,38,0.08);">
          <b style="color:#2540E8;display:flex;align-items:center;gap:6px;">{ic("upload", 16, 2.2)}Notched Send FAB</b>
          <p style="color:#475569;">Floating center action button with live file queue badge on every tab.</p>
        </div>
        <div class="anno-card" style="background:#FFFFFF;border:1px solid #D5DDE7;box-shadow:0 12px 30px rgba(14,23,38,0.08);">
          <b style="color:#0E7F5A;display:flex;align-items:center;gap:6px;">{ic("nearby", 16, 2.2)}Concentric Radar</b>
          <p style="color:#475569;">Auto-discovers PCs, Macs, tablets &amp; phones—just tap a node to send.</p>
        </div>
        <div class="anno-card" style="background:#0E1726;border:1px solid #263140;color:#E8EDF4;box-shadow:0 12px 30px rgba(14,23,38,0.16);">
          <b style="color:#7F94FF;display:flex;align-items:center;gap:6px;">{ic("moon", 16, 2.2)}Light &amp; Dark Tokens</b>
          <p style="color:#93A1B5;">Crisp hairline cards &amp; tabular speeds designed for daylight and night.</p>
        </div>
      </div>
    </div>""")
    render_html_to_png(ig2, RAW_DIR / "ig_02.png", 1080, 1350, IG_DIR / "02_mobile_light_dark_notched_ui.png")

    # =========================================================================
    # IG 03: MOBILE UX FLOWS — QR BROWSER & 4K STREAM / PIN (1080x1350)
    # =========================================================================
    ig3_p1 = mobile_qr_modal_shell("light").replace(
        'style=""',
        'style="position:absolute;left:94px;top:312px;transform:scale(0.95);transform-origin:top left;z-index:2;"'
    )
    ig3_p2 = mobile_browse_dark_shell().replace(
        'style=""',
        'style="position:absolute;right:94px;top:364px;transform:scale(0.95);transform-origin:top right;z-index:3;"'
    )
    ig3 = wrap_doc(f"""
    <div class="ig-canvas bg-grid-dark" style="background:radial-gradient(circle at 22% 26%, rgba(14,127,90,0.34), transparent 46%), radial-gradient(circle at 82% 76%, rgba(127,148,255,0.22), transparent 48%), linear-gradient(160deg, #061A18 0%, #0A1527 58%, #0E1726 100%); color:#FFFFFF;">
      <div class="ig-top">
        <div class="brand-pill" style="background:rgba(255,255,255,0.09);border:1px solid rgba(255,255,255,0.16);">
          {app_logo_svg(28)}<span>SPEEDSHARE · MOBILE UX</span>
        </div>
        <div class="slide-num" style="background:rgba(76,211,155,0.16);border:1px solid rgba(76,211,155,0.40);color:#7AF0BD;">03 / 06 · MOBILE FLOWS</div>
      </div>
      <div class="ig-head">
        <div class="eyebrow" style="background:rgba(76,211,155,0.16);border:1px solid rgba(76,211,155,0.40);color:#7AF0BD;">ZERO FRICTION SHARING &amp; MEDIA</div>
        <h1 class="ig-h1">Scan QR. Or Stream 4K Live.</h1>
        <p class="ig-sub" style="color:rgba(232,237,244,0.86);">Two-way browser transfers with zero install on the other device, plus PIN-locked storage &amp; seekable media streaming.</p>
      </div>
      {ig3_p1}
      {ig3_p2}
      <div class="anno-grid" style="position:absolute;left:56px;right:56px;bottom:40px;grid-template-columns:repeat(3,1fr);">
        <div class="anno-card" style="background:rgba(21,29,40,0.92);border:1px solid #263140;">
          <b style="color:#4CD39B;display:flex;align-items:center;gap:6px;">{ic("qr", 16, 2.2)}2-Way Browser QR</b>
          <p style="color:#93A1B5;">Download from or upload back to phone in Safari/Chrome with no app.</p>
        </div>
        <div class="anno-card" style="background:rgba(21,29,40,0.92);border:1px solid #263140;">
          <b style="color:#7F94FF;display:flex;align-items:center;gap:6px;">{ic("lock", 16, 2.2)}4-Digit PIN &amp; Privacy</b>
          <p style="color:#93A1B5;">Lock shared folders &amp; restrict camera photos by date range.</p>
        </div>
        <div class="anno-card" style="background:rgba(21,29,40,0.92);border:1px solid #263140;">
          <b style="color:#FFFFFF;display:flex;align-items:center;gap:6px;">{ic("music", 16, 2.2)}Mini Player + VLC</b>
          <p style="color:#93A1B5;">Persistent audio mini player &amp; instant HTTP 206 video seeking.</p>
        </div>
      </div>
    </div>""")
    render_html_to_png(ig3, RAW_DIR / "ig_03.png", 1080, 1350, IG_DIR / "03_mobile_qr_stream_ux.png")

    # =========================================================================
    # IG 04: DESKTOP UI/UX — ADAPTIVE RAIL & 2-COLUMN WORKSPACE (1080x1350)
    # =========================================================================
    ig4_win = desktop_shell(
        theme="light", active_tab="nearby", title="Nearby", subtitle="Visible as Navin’s PC",
        content_html=desktop_nearby_content(), cols="minmax(0,1fr) 320px",
        me_label="This PC", me_name="Navin’s PC", me_ip="192.168.1.105",
        width=968, height=640,
        style_attr="margin:30px auto 0;z-index:3;"
    )
    ig4 = wrap_doc(f"""
    <div class="ig-canvas bg-grid-dark" style="background:radial-gradient(circle at 75% 20%, rgba(37,64,232,0.34), transparent 46%), radial-gradient(circle at 18% 85%, rgba(76,211,155,0.18), transparent 46%), linear-gradient(155deg, #070C1B 0%, #101A3B 60%, #142252 100%); color:#FFFFFF;">
      <div class="ig-top">
        <div class="brand-pill" style="background:rgba(255,255,255,0.10);border:1px solid rgba(255,255,255,0.18);">
          {app_logo_svg(28)}<span>SPEEDSHARE · DESKTOP UI</span>
        </div>
        <div class="slide-num" style="background:rgba(127,148,255,0.18);border:1px solid rgba(127,148,255,0.40);color:#C3CEFF;">04 / 06 · DESKTOP</div>
      </div>
      <div class="ig-head">
        <div class="eyebrow" style="background:rgba(76,211,155,0.16);border:1px solid rgba(76,211,155,0.40);color:#7AF0BD;">WINDOWS · MACOS · LINUX</div>
        <h1 class="ig-h1">Desktop Workspace That Breathes.</h1>
        <p class="ig-sub" style="color:rgba(232,237,244,0.88);">Above 720px, SpeedShare adapts into a 212px navigation rail with live device IP card and dual-column radar + transfer dock.</p>
      </div>
      {ig4_win}
      <div style="margin:22px 56px 0;padding:12px 18px;border-radius:14px;background:rgba(255,255,255,0.07);border:1px solid rgba(255,255,255,0.14);display:flex;justify-content:space-between;align-items:center;z-index:4;">
        <span style="font-size:14px;font-weight:600;color:#E8EDF4;">Responsive Breakpoints: &lt;720px Mobile Notched Bar → ≥720px Sidebar Rail → ≥780px 2-Column Spatial View</span>
        <span style="font-size:13px;font-weight:700;color:#7AF0BD;">v1.2.5</span>
      </div>
      <div class="anno-grid" style="position:absolute;left:56px;right:56px;bottom:42px;grid-template-columns:repeat(3,1fr);">
        <div class="anno-card" style="background:rgba(21,29,40,0.92);border:1px solid #263140;">
          <b style="color:#7F94FF;display:flex;align-items:center;gap:6px;">{ic("layers", 16, 2.2)}Adaptive Sidebar Rail</b>
          <p style="color:#93A1B5;">Persistent left nav + “This PC / This Mac” identity &amp; local IP badge.</p>
        </div>
        <div class="anno-card" style="background:rgba(21,29,40,0.92);border:1px solid #263140;">
          <b style="color:#4CD39B;display:flex;align-items:center;gap:6px;">{ic("nearby", 16, 2.2)}2-Column Spatial View</b>
          <p style="color:#93A1B5;">Radar discovery &amp; Wi-Fi status side-by-side with live transfer queue.</p>
        </div>
        <div class="anno-card" style="background:rgba(21,29,40,0.92);border:1px solid #263140;">
          <b style="color:#FFFFFF;display:flex;align-items:center;gap:6px;">{ic("bolt", 16, 2.2)}No Cable Needed</b>
          <p style="color:#93A1B5;">Move 4K footage, builds &amp; RAW folders between PC and phone at 64 MB/s.</p>
        </div>
      </div>
    </div>""")
    render_html_to_png(ig4, RAW_DIR / "ig_04.png", 1080, 1350, IG_DIR / "04_desktop_adaptive_workspace_ui.png")

    # =========================================================================
    # IG 05: DESKTOP UX POWER — DRAG-DROP + DARK STREAM (1080x1350)
    # =========================================================================
    drop_overlay = f"""
    <div style="position:absolute;inset:36px 0 0 0;background:rgba(238,242,246,0.90);padding:16px;display:grid;place-items:center;z-index:10;">
      <div style="width:100%;height:100%;border-radius:14px;border:2px dashed #2540E8;background:rgba(225,231,255,0.88);display:flex;flex-direction:column;align-items:center;justify-content:center;gap:8px;text-align:center;">
        <div style="width:46px;height:46px;border-radius:13px;background:#2540E8;color:#fff;display:grid;place-items:center;">{ic("upload", 22, 2.2)}</div>
        <b style="font-size:21px;color:#0E1726;">Drop to add files</b>
        <span style="font-size:13px;color:#2540E8;font-weight:600;">Then pick a device to send them to</span>
        <div style="display:flex;gap:8px;margin-top:6px;">
          <span class="chip">Coastline_4K.mkv · 310 MB</span>
          <span class="chip">Project_Assets.zip · 148 MB</span>
        </div>
      </div>
    </div>"""
    ig5_drop_win = desktop_shell(
        theme="light", active_tab="nearby", title="Nearby", subtitle="Visible as Navin’s PC",
        content_html=desktop_nearby_content(), cols="1fr 290px",
        overlay_html=drop_overlay,
        width=840, height=340,
        style_attr="position:absolute;left:56px;top:308px;z-index:2;"
    )

    browse_left = f"""
    <div style="display:flex;flex-direction:column;gap:9px;">
      <div style="display:flex;justify-content:space-between;align-items:center;">
        <div style="display:flex;gap:5px;"><span class="chip on">All</span><span class="chip">Video</span><span class="chip">Music</span><span class="chip">Photos</span></div>
        <div class="btn sm">{ic("lock", 11, 2.0)}Lock</div>
      </div>
      <div class="row">
        <div class="ico ok">{ic("film", 16, 2.0)}</div>
        <div class="meta"><b>Coastline_4K.mkv</b><small>310 MB · Instant Seekable Stream</small></div>
        <span style="color:var(--ac);">{ic("play", 15, 2.0)}</span>
      </div>
      <div class="row sel">
        <div class="ico">{ic("music", 16, 2.0)}</div>
        <div class="meta"><b>Midnight Horizon.mp3</b><small>8.7 MB · Playing now</small></div>
        <span style="color:var(--ac);">{ic("pause", 15, 2.0)}</span>
      </div>
      <div class="row">
        <div class="ico ok">{ic("film", 16, 2.0)}</div>
        <div class="meta"><b>Keynote_demo.mp4</b><small>142 MB · 1080p60</small></div>
        <span style="color:var(--ac);">{ic("play", 15, 2.0)}</span>
      </div>
    </div>"""
    browse_right = f"""
    <div class="card">
      <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:8px;">
        <b style="font-size:13.5px;">Now playing</b>
        <span style="font-size:11px;font-weight:700;color:var(--ok);">HTTP 206 Live</span>
      </div>
      <div style="height:82px;border-radius:11px;background:radial-gradient(circle at 75% 30%, rgba(76,211,155,0.22), transparent 55%), #0D131B;display:grid;place-items:center;margin-bottom:8px;color:var(--ac);">
        {ic("film", 24, 1.8)}
      </div>
      <b style="font-size:13px;display:block;">Coastline_4K.mkv</b>
      <small style="font-size:11px;color:var(--mut);">Streaming from Pixel 9 Pro · 310 MB</small>
      <div class="track" style="margin:8px 0;"><i style="width:52%;"></i></div>
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:7px;">
        <div class="btn sm">{ic("external", 11, 2.0)}Open in VLC</div>
        <div class="btn pri sm">{ic("play", 11, 2.0)}Play Stream</div>
      </div>
    </div>"""
    browse_mini = f"""
    <div class="mini-bar" style="padding:7px 20px;">
      <div class="ico" style="width:28px;height:28px;">{ic("music", 14, 2.0)}</div>
      <div class="meta"><b>Midnight Horizon.mp3</b><small>Streaming from Pixel 9 Pro · 01:42 / 03:56</small></div>
      <div style="width:160px;height:5px;border-radius:3px;background:var(--s2);overflow:hidden;"><i style="display:block;width:44%;height:100%;background:var(--ac);"></i></div>
      <div class="btn pri sm">{ic("pause", 11, 2.0)}Pause</div>
    </div>"""
    ig5_stream_win = desktop_shell(
        theme="dark", active_tab="browse", title="Browse", subtitle="Pixel 9 Pro · Unlocked with 4-digit PIN",
        content_html=browse_left + browse_right, cols="1fr 270px",
        mini_html=browse_mini,
        width=876, height=460,
        style_attr="position:absolute;right:56px;top:630px;z-index:3;"
    )
    ig5 = wrap_doc(f"""
    <div class="ig-canvas bg-grid-dark" style="background:radial-gradient(circle at 20% 28%, rgba(37,64,232,0.28), transparent 45%), radial-gradient(circle at 80% 78%, rgba(76,211,155,0.18), transparent 48%), linear-gradient(160deg, #070A12 0%, #101729 100%); color:#FFFFFF;">
      <div class="ig-top">
        <div class="brand-pill" style="background:rgba(255,255,255,0.09);border:1px solid rgba(255,255,255,0.16);">
          {app_logo_svg(28)}<span>SPEEDSHARE · DESKTOP UX</span>
        </div>
        <div class="slide-num" style="background:rgba(127,148,255,0.18);border:1px solid rgba(127,148,255,0.40);color:#C3CEFF;">05 / 06 · POWER UX</div>
      </div>
      <div class="ig-head">
        <div class="eyebrow" style="background:rgba(127,148,255,0.18);border:1px solid rgba(127,148,255,0.40);color:#C3CEFF;">DROP ANYWHERE · STREAM INSTANTLY</div>
        <h1 class="ig-h1">Drag &amp; Drop. Plus Dark Stream.</h1>
        <p class="ig-sub" style="color:rgba(232,237,244,0.86);">Drop files anywhere on the window to queue them—or browse a phone’s PIN-locked storage and stream 4K video in VLC.</p>
      </div>
      {ig5_drop_win}
      {ig5_stream_win}
      <div style="position:absolute;left:56px;right:56px;bottom:38px;z-index:5;display:flex;justify-content:space-between;align-items:center;padding:13px 20px;border-radius:16px;background:rgba(21,29,40,0.92);border:1px solid #263140;">
        <span style="font-size:14.5px;font-weight:600;color:#E8EDF4;">Global DropTarget · HTTP 206 Seeking · Audio Mini Player · Open in VLC</span>
        <span style="font-size:13.5px;font-weight:700;color:#4CD39B;">0% Cloud</span>
      </div>
    </div>""")
    render_html_to_png(ig5, RAW_DIR / "ig_05.png", 1080, 1350, IG_DIR / "05_desktop_drag_drop_stream_ux.png")

    # =========================================================================
    # IG 06: DESIGN SYSTEM, ACTIVITY & PRIVACY ARCHITECTURE (1080x1350)
    # =========================================================================
    ig6 = wrap_doc(f"""
    <div class="ig-canvas bg-grid-light" style="background:radial-gradient(circle at 84% 18%, rgba(37,64,232,0.10), transparent 44%), radial-gradient(circle at 12% 84%, rgba(14,127,90,0.10), transparent 44%), linear-gradient(165deg, #F5F8FC 0%, #E7EEF7 100%); color:#0E1726;">
      <div class="ig-top">
        <div class="brand-pill" style="background:#FFFFFF;border:1px solid #D5DDE7;color:#0E1726;">
          {app_logo_svg(28)}<span>SPEEDSHARE · DESIGN SYSTEM</span>
        </div>
        <div class="slide-num" style="background:#DCF2E8;border:1px solid #AEE3CB;color:#0E7F5A;">06 / 06 · SYSTEM &amp; PRIVACY</div>
      </div>
      <div class="ig-head">
        <div class="eyebrow" style="background:#E1E7FF;border:1px solid #C5D1FF;color:#2540E8;">TOKENS · ACTIVITY · LOCAL PRIVACY</div>
        <h1 class="ig-h1">Calm Craft. 100% Local.</h1>
        <p class="ig-sub" style="color:#475569;">Built on a single tokenized Material 3 palette, searchable Sent/Received Activity, and zero cloud tracking.</p>
      </div>

      <div style="padding:26px 56px 0;display:grid;grid-template-columns:1fr 1fr;gap:18px;z-index:3;">
        <!-- Card 1: Design Tokens -->
        <div style="background:#FFFFFF;border:1px solid #D5DDE7;border-radius:22px;padding:22px;box-shadow:0 16px 36px rgba(14,23,38,0.06);">
          <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:14px;">
            <b style="font-size:18px;">SpeedShareColors Tokens</b>
            <span style="font-size:12px;font-weight:700;color:#2540E8;background:#E1E7FF;padding:4px 10px;border-radius:99px;">Light &amp; Dark</span>
          </div>
          <div style="font-size:12px;font-weight:700;color:#566478;margin-bottom:8px;">LIGHT PALETTE</div>
          <div style="display:grid;grid-template-columns:repeat(4,1fr);gap:8px;margin-bottom:14px;">
            <div><div style="height:44px;border-radius:10px;background:#EEF2F6;border:1px solid #D5DDE7;"></div><small style="font-size:11px;font-weight:600;display:block;margin-top:4px;">#EEF2F6</small></div>
            <div><div style="height:44px;border-radius:10px;background:#FFFFFF;border:1px solid #D5DDE7;"></div><small style="font-size:11px;font-weight:600;display:block;margin-top:4px;">#FFFFFF</small></div>
            <div><div style="height:44px;border-radius:10px;background:#2540E8;"></div><small style="font-size:11px;font-weight:600;display:block;margin-top:4px;">#2540E8</small></div>
            <div><div style="height:44px;border-radius:10px;background:#0E7F5A;"></div><small style="font-size:11px;font-weight:600;display:block;margin-top:4px;">#0E7F5A</small></div>
          </div>
          <div style="font-size:12px;font-weight:700;color:#566478;margin-bottom:8px;">DARK PALETTE</div>
          <div style="display:grid;grid-template-columns:repeat(4,1fr);gap:8px;">
            <div><div style="height:44px;border-radius:10px;background:#0D131B;"></div><small style="font-size:11px;font-weight:600;display:block;margin-top:4px;">#0D131B</small></div>
            <div><div style="height:44px;border-radius:10px;background:#151D28;"></div><small style="font-size:11px;font-weight:600;display:block;margin-top:4px;">#151D28</small></div>
            <div><div style="height:44px;border-radius:10px;background:#7F94FF;"></div><small style="font-size:11px;font-weight:600;display:block;margin-top:4px;">#7F94FF</small></div>
            <div><div style="height:44px;border-radius:10px;background:#4CD39B;"></div><small style="font-size:11px;font-weight:600;display:block;margin-top:4px;">#4CD39B</small></div>
          </div>
        </div>

        <!-- Card 2: Activity Screen Preview -->
        <div class="theme-light" style="background:#FFFFFF;border:1px solid #D5DDE7;border-radius:22px;padding:22px;box-shadow:0 16px 36px rgba(14,23,38,0.06);">
          <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:10px;">
            <b style="font-size:18px;">Activity History</b>
            <div class="btn sm">{ic("folder", 12, 2.0)}Downloads</div>
          </div>
          <div style="display:flex;gap:6px;margin-bottom:12px;">
            <span class="chip on">All</span><span class="chip">Sent</span><span class="chip">Received</span>
          </div>
          <div style="display:flex;flex-direction:column;gap:8px;">
            <div class="row"><div class="ico ok">{ic("down", 15, 2.0)}</div><div class="meta"><b>Build_v2.apk</b><small>42.6 MB · From Navin’s PC · 2 min ago</small></div></div>
            <div class="row"><div class="ico ok">{ic("down", 15, 2.0)}</div><div class="meta"><b>UI_mockups.zip</b><small>118 MB · From MacBook Air · 18 min ago</small></div></div>
            <div class="row"><div class="ico">{ic("up", 15, 2.0)}</div><div class="meta"><b>Invoice_Dec.pdf</b><small>1.8 MB · To Navin’s PC · 1 hr ago</small></div></div>
          </div>
        </div>

        <!-- Card 3: Settings & Privacy UX -->
        <div class="theme-dark" style="background:#151D28;color:#E8EDF4;border:1px solid #263140;border-radius:22px;padding:22px;box-shadow:0 16px 36px rgba(14,23,38,0.12);">
          <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:12px;">
            <b style="font-size:18px;">Privacy &amp; Controls</b>
            <span style="font-size:12px;font-weight:700;color:#4CD39B;background:#12332A;padding:4px 10px;border-radius:99px;">Zero Telemetry</span>
          </div>
          <div style="display:flex;flex-direction:column;gap:8px;">
            <div class="row"><div class="ico">{ic("image", 15, 2.0)}</div><div class="meta"><b>Camera Photos Privacy</b><small>Limit shared photos by date range</small></div></div>
            <div class="row"><div class="ico">{ic("sparkles", 15, 2.0)}</div><div class="meta"><b>Interactive Spotlight Tour</b><small>5-step guided coachmarks on first run</small></div></div>
            <div style="padding:11px 13px;border-radius:12px;background:#12332A;border:1px solid #4CD39B;display:flex;align-items:center;gap:10px;">
              <span style="color:#4CD39B;">{ic("shield", 19, 2.1)}</span>
              <div><b style="font-size:13px;display:block;color:#E8EDF4;">100% Local Network Only</b><small style="font-size:11.5px;color:#93A1B5;">No cloud servers · No sign-in · MIT Open Source</small></div>
            </div>
          </div>
        </div>

        <!-- Card 4: Under the Hood -->
        <div style="background:#0E1726;color:#E8EDF4;border:1px solid #263140;border-radius:22px;padding:22px;box-shadow:0 16px 36px rgba(14,23,38,0.14);display:flex;flex-direction:column;justify-content:space-between;">
          <div>
            <b style="font-size:18px;display:block;margin-bottom:6px;">One Flutter Codebase. 5 OS Targets.</b>
            <p style="font-size:13px;color:#93A1B5;line-height:1.45;">Built with local UDP peer discovery, embedded HTTP transfer servers, and HTTP 206 range streaming.</p>
          </div>
          <div style="display:grid;grid-template-columns:1fr 1fr;gap:8px;margin:14px 0;">
            <div style="background:#151D28;border:1px solid #263140;border-radius:12px;padding:10px;"><b style="font-size:15px;color:#7F94FF;display:block;">UDP 8083</b><small style="font-size:11.5px;color:#93A1B5;">Auto-discovery</small></div>
            <div style="background:#151D28;border:1px solid #263140;border-radius:12px;padding:10px;"><b style="font-size:15px;color:#4CD39B;display:block;">HTTP 8080/82</b><small style="font-size:11.5px;color:#93A1B5;">Chunked transfer</small></div>
            <div style="background:#151D28;border:1px solid #263140;border-radius:12px;padding:10px;"><b style="font-size:15px;color:#7F94FF;display:block;">HTTP 206</b><small style="font-size:11.5px;color:#93A1B5;">4K Seek Stream</small></div>
            <div style="background:#151D28;border:1px solid #263140;border-radius:12px;padding:10px;"><b style="font-size:15px;color:#4CD39B;display:block;">4-Digit PIN</b><small style="font-size:11.5px;color:#93A1B5;">Remote Browse lock</small></div>
          </div>
          <div style="display:flex;justify-content:space-between;align-items:center;font-size:13px;font-weight:700;color:#4CD39B;">
            <span>Android · iOS · Windows · macOS · Linux</span>
            <span>v1.2.5</span>
          </div>
        </div>
      </div>

      <div style="margin:18px 56px 0;background:#FFFFFF;border:1px solid #D5DDE7;border-radius:20px;padding:18px 22px;display:grid;grid-template-columns:repeat(3,1fr);gap:14px;box-shadow:0 12px 28px rgba(14,23,38,0.05);z-index:4;">
        <div style="background:#EEF2F6;border-radius:14px;padding:12px 14px;">
          <b style="font-size:14px;color:#2540E8;display:block;">&lt; 720px · Mobile Shell</b>
          <small style="font-size:12.5px;color:#566478;">Curved notched bottom tabs + floating center Send FAB</small>
        </div>
        <div style="background:#EEF2F6;border-radius:14px;padding:12px 14px;">
          <b style="font-size:14px;color:#0E7F5A;display:block;">≥ 720px · Desktop Rail</b>
          <small style="font-size:12.5px;color:#566478;">Persistent 212px sidebar with live “This Device” IP card</small>
        </div>
        <div style="background:#EEF2F6;border-radius:14px;padding:12px 14px;">
          <b style="font-size:14px;color:#0E1726;display:block;">≥ 780px · Spatial Grid</b>
          <small style="font-size:12.5px;color:#566478;">2-column Nearby Radar + live transfer dock side-by-side</small>
        </div>
      </div>

      <div style="position:absolute;left:56px;right:56px;bottom:38px;z-index:5;display:flex;justify-content:space-between;align-items:center;padding:14px 22px;border-radius:16px;background:#FFFFFF;border:1px solid #D5DDE7;box-shadow:0 12px 28px rgba(14,23,38,0.06);">
        <span style="font-size:15px;font-weight:700;color:#0E1726;">Open-Source by Navin Kumar Verma · github.com/navin280123/speedsharemob</span>
        <span style="font-size:14px;font-weight:700;color:#2540E8;">Google Play · Microsoft Store · DMG · DEB</span>
      </div>
    </div>""")
    render_html_to_png(ig6, RAW_DIR / "ig_06.png", 1080, 1350, IG_DIR / "06_design_system_activity_privacy.png")

    # =========================================================================
    # LINKEDIN 01: CROSS-PLATFORM REDESIGN HERO (1920x1080)
    # =========================================================================
    li1_desktop = desktop_shell(
        theme="light", active_tab="nearby", title="Nearby", subtitle="Visible as Navin’s Mac",
        content_html=desktop_nearby_content(), cols="minmax(0,1fr) 295px",
        me_label="This Mac", me_name="MacBook Pro", me_ip="192.168.1.77",
        width=900, height=580,
        style_attr="position:absolute;right:58px;top:140px;z-index:2;"
    )
    li1_phone = phone_shell(
        theme="dark", title="Nearby", subtitle="Visible as Pixel 9 Pro", active_tab="nearby",
        body_html=mobile_transfer_dark_body(), badge="3",
        style_attr="position:absolute;left:760px;top:300px;transform:scale(0.86);transform-origin:top left;z-index:4;"
    )
    li1 = wrap_doc(f"""
    <div class="li-canvas bg-grid-dark" style="background:radial-gradient(circle at 82% 24%, rgba(76,211,155,0.20), transparent 44%), radial-gradient(circle at 20% 78%, rgba(37,64,232,0.42), transparent 52%), linear-gradient(148deg, #070C1A 0%, #0F1938 56%, #182C78 100%); color:#FFFFFF;">
      <div style="width:680px;padding:86px 0 70px 80px;display:flex;flex-direction:column;justify-content:space-between;height:100%;z-index:5;">
        <div>
          <div style="display:flex;align-items:center;gap:14px;margin-bottom:32px;">
            {app_logo_svg(56)}
            <div>
              <div style="font-size:26px;font-weight:800;letter-spacing:-0.02em;">SpeedShare v1.2.5</div>
              <div style="font-size:13.5px;font-weight:700;letter-spacing:0.08em;color:#7AF0BD;">UI &amp; UX REDESIGN · MOBILE &amp; DESKTOP</div>
            </div>
          </div>
          <div class="eyebrow" style="background:rgba(127,148,255,0.18);border:1px solid rgba(127,148,255,0.42);color:#C3CEFF;margin-bottom:16px;">OFFLINE WI-FI TRANSFER &amp; MEDIA STREAM</div>
          <h1 style="font-size:60px;line-height:1.05;font-weight:800;letter-spacing:-0.035em;margin-bottom:20px;">One Calm UX Across Every Screen.</h1>
          <p style="font-size:21px;line-height:1.42;color:rgba(232,237,244,0.88);margin-bottom:32px;">
            Redesigned SpeedShare from the ground up with tokenized Light &amp; Dark Material 3 themes, a notched Mobile Send dock, an adaptive 212px Desktop rail, and two-way Browser QR sharing.
          </p>
          <div style="display:grid;grid-template-columns:1fr 1fr;gap:12px;">
            <div style="background:rgba(255,255,255,0.08);border:1px solid rgba(255,255,255,0.16);border-radius:14px;padding:14px 16px;">
              <b style="font-size:16px;color:#7AF0BD;display:block;">64.2 MB/s Local Wi-Fi</b>
              <small style="font-size:13px;color:#CBD5E1;">Original 4K quality · Zero internet</small>
            </div>
            <div style="background:rgba(255,255,255,0.08);border:1px solid rgba(255,255,255,0.16);border-radius:14px;padding:14px 16px;">
              <b style="font-size:16px;color:#A5B4FC;display:block;">5 Native Platforms</b>
              <small style="font-size:13px;color:#CBD5E1;">Android · iOS · Win · macOS · Linux</small>
            </div>
            <div style="background:rgba(255,255,255,0.08);border:1px solid rgba(255,255,255,0.16);border-radius:14px;padding:14px 16px;">
              <b style="font-size:16px;color:#FFFFFF;display:block;">Two-Way Browser QR</b>
              <small style="font-size:13px;color:#CBD5E1;">Upload &amp; download with no app</small>
            </div>
            <div style="background:rgba(255,255,255,0.08);border:1px solid rgba(255,255,255,0.16);border-radius:14px;padding:14px 16px;">
              <b style="font-size:16px;color:#7AF0BD;display:block;">4K Seek Stream + PIN</b>
              <small style="font-size:13px;color:#CBD5E1;">HTTP 206 playback &amp; Open in VLC</small>
            </div>
          </div>
        </div>
        <div style="display:flex;align-items:center;gap:10px;font-size:15px;font-weight:600;color:#93A1B5;">
          <span style="padding:7px 14px;border-radius:99px;background:#0E7F5A;color:#fff;font-weight:700;">100% Local &amp; Private</span>
          <span>Zero Cloud · Zero Accounts · Open Source</span>
        </div>
      </div>
      {li1_desktop}
      {li1_phone}
      <div style="position:absolute;right:74px;bottom:92px;z-index:5;background:rgba(13,19,27,0.92);border:1px solid rgba(76,211,155,0.5);border-radius:16px;padding:14px 20px;display:flex;align-items:center;gap:12px;box-shadow:0 24px 48px rgba(0,0,0,0.45);">
        <div style="width:11px;height:11px;border-radius:50%;background:#4CD39B;box-shadow:0 0 0 5px rgba(76,211,155,0.24);"></div>
        <div>
          <b style="font-size:16px;display:block;">PC ↔ Phone Sync Live</b>
          <small style="font-size:13px;color:#93A1B5;">Vacation_4K.mp4 · 64.2 MB/s · 0 MB Mobile Data</small>
        </div>
      </div>
    </div>""")
    render_html_to_png(li1, RAW_DIR / "li_01.png", 1920, 1080, LI_DIR / "01_linkedin_crossplatform_redesign_hero.png")

    # =========================================================================
    # LINKEDIN 02: MOBILE UI & UX TRIO (1920x1080)
    # =========================================================================
    m_p1 = phone_shell(
        theme="light", title="Nearby", subtitle="Visible as Swift Falcon", active_tab="nearby",
        body_html=mobile_nearby_light_body(), badge="2",
        style_attr="transform:scale(0.86);transform-origin:top center;"
    )
    m_p2 = mobile_qr_modal_shell("light").replace(
        'style=""',
        'style="transform:scale(0.86);transform-origin:top center;"'
    )
    m_p3 = mobile_browse_dark_shell().replace(
        'style=""',
        'style="transform:scale(0.86);transform-origin:top center;"'
    )
    li2 = wrap_doc(f"""
    <div class="li-canvas bg-grid-light" style="background:radial-gradient(circle at 18% 20%, rgba(37,64,232,0.12), transparent 42%), radial-gradient(circle at 82% 80%, rgba(14,127,90,0.12), transparent 44%), linear-gradient(160deg, #F6F9FD 0%, #E5ECF6 100%); color:#0E1726;padding:48px 76px;">
      <div style="display:flex;justify-content:space-between;align-items:flex-end;margin-bottom:30px;z-index:3;">
        <div>
          <div class="eyebrow" style="background:#E1E7FF;border:1px solid #C5D1FF;color:#2540E8;">MOBILE UI &amp; UX REDESIGN · ANDROID &amp; IOS</div>
          <h1 style="font-size:48px;line-height:1.06;font-weight:800;letter-spacing:-0.032em;">Designed for Speed, Clarity &amp; One-Thumb Flow.</h1>
          <p style="font-size:20px;color:#475569;margin-top:8px;">Concentric Nearby Radar, curved notched quick-send dock, two-way Browser QR, and PIN-locked 4K streaming.</p>
        </div>
        <div style="display:flex;align-items:center;gap:10px;background:#FFFFFF;border:1px solid #D5DDE7;border-radius:14px;padding:10px 16px;">
          {app_logo_svg(34)}
          <div><b style="font-size:15px;display:block;">SpeedShare Mobile</b><small style="font-size:12.5px;color:#566478;">Light &amp; Dark Material 3</small></div>
        </div>
      </div>

      <div style="display:grid;grid-template-columns:repeat(3,1fr);gap:34px;z-index:3;align-items:start;">
        <div style="display:flex;flex-direction:column;align-items:center;">
          <div style="height:680px;display:flex;justify-content:center;">{m_p1}</div>
          <div style="margin-top:12px;text-align:center;background:#FFFFFF;border:1px solid #D5DDE7;border-radius:16px;padding:13px 20px;width:100%;">
            <b style="font-size:16px;color:#2540E8;display:block;">1. Nearby Radar &amp; Notched Dock</b>
            <small style="font-size:13px;color:#566478;">Auto-discover devices + floating center Send FAB with live badge</small>
          </div>
        </div>
        <div style="display:flex;flex-direction:column;align-items:center;">
          <div style="height:680px;display:flex;justify-content:center;">{m_p2}</div>
          <div style="margin-top:12px;text-align:center;background:#FFFFFF;border:1px solid #D5DDE7;border-radius:16px;padding:13px 20px;width:100%;">
            <b style="font-size:16px;color:#0E7F5A;display:block;">2. Two-Way Browser QR Share</b>
            <small style="font-size:13px;color:#566478;">Scan from Safari or Chrome to download &amp; upload with no app</small>
          </div>
        </div>
        <div style="display:flex;flex-direction:column;align-items:center;">
          <div style="height:680px;display:flex;justify-content:center;">{m_p3}</div>
          <div style="margin-top:12px;text-align:center;background:#0E1726;border:1px solid #263140;border-radius:16px;padding:13px 20px;width:100%;color:#E8EDF4;">
            <b style="font-size:16px;color:#7F94FF;display:block;">3. Browse, PIN &amp; 4K Media Stream</b>
            <small style="font-size:13px;color:#93A1B5;">4-digit PIN lock, persistent Audio Mini Player &amp; Open in VLC</small>
          </div>
        </div>
      </div>
    </div>""")
    render_html_to_png(li2, RAW_DIR / "li_02.png", 1920, 1080, LI_DIR / "02_linkedin_mobile_ui_ux_trio.png")

    # =========================================================================
    # LINKEDIN 03: DESKTOP UI & UX SHOWCASE (1920x1080)
    # =========================================================================
    li3_main_win = desktop_shell(
        theme="light", active_tab="nearby", title="Nearby", subtitle="Visible as Navin’s PC",
        content_html=desktop_nearby_content(), cols="1fr 330px",
        me_label="This PC", me_name="Navin’s PC", me_ip="192.168.1.105",
        width=1120, height=740,
        style_attr=""
    )
    li3_drop_mini = desktop_shell(
        theme="light", active_tab="nearby", title="Nearby", subtitle="Visible as Navin’s PC",
        content_html=desktop_nearby_content(), cols="minmax(0,1fr) 295px",
        overlay_html=drop_overlay,
        width=900, height=510,
        style_attr="transform:scale(0.67);transform-origin:top left;"
    )
    li3_stream_mini = desktop_shell(
        theme="dark", active_tab="browse", title="Browse", subtitle="Pixel 9 Pro · 4-digit PIN unlocked",
        content_html=browse_left + browse_right, cols="minmax(0,1fr) 270px",
        mini_html=browse_mini,
        width=900, height=555,
        style_attr="transform:scale(0.67);transform-origin:top left;"
    )
    li3 = wrap_doc(f"""
    <div class="li-canvas bg-grid-dark" style="background:radial-gradient(circle at 20% 25%, rgba(37,64,232,0.34), transparent 45%), radial-gradient(circle at 82% 80%, rgba(76,211,155,0.20), transparent 46%), linear-gradient(155deg, #070B17 0%, #0F1833 58%, #13224A 100%); color:#FFFFFF;padding:44px 72px;">
      <div style="display:flex;justify-content:space-between;align-items:flex-end;margin-bottom:28px;z-index:3;">
        <div>
          <div class="eyebrow" style="background:rgba(76,211,155,0.16);border:1px solid rgba(76,211,155,0.42);color:#7AF0BD;">DESKTOP UI &amp; UX REDESIGN · WINDOWS · MACOS · LINUX</div>
          <h1 style="font-size:48px;line-height:1.06;font-weight:800;letter-spacing:-0.032em;">Adaptive Desktop Rail, Global Drag-Drop &amp; Dark Stream.</h1>
          <p style="font-size:20px;color:rgba(232,237,244,0.86);margin-top:8px;">Scales cleanly past 720px into a 212px sidebar rail, 2-column radar + transfer dock, and window-wide file drop.</p>
        </div>
        <div style="display:flex;gap:10px;">
          <span style="padding:9px 16px;border-radius:99px;background:rgba(255,255,255,0.10);border:1px solid rgba(255,255,255,0.18);font-size:14.5px;font-weight:600;">≥720px Sidebar Rail</span>
          <span style="padding:9px 16px;border-radius:99px;background:#0E7F5A;font-size:14.5px;font-weight:700;">64 MB/s Local Wi-Fi</span>
        </div>
      </div>

      <div style="display:flex;gap:28px;align-items:flex-start;z-index:3;">
        <div>{li3_main_win}</div>
        <div style="display:flex;flex-direction:column;gap:26px;">
          <div style="width:603px;height:342px;">{li3_drop_mini}</div>
          <div style="width:603px;height:372px;">{li3_stream_mini}</div>
        </div>
      </div>
    </div>""")
    render_html_to_png(li3, RAW_DIR / "li_03.png", 1920, 1080, LI_DIR / "03_linkedin_desktop_ui_ux_showcase.png")

    # =========================================================================
    # LINKEDIN 04: DESIGN SYSTEM & UX ARCHITECTURE (1920x1080)
    # =========================================================================
    li4 = wrap_doc(f"""
    <div class="li-canvas bg-grid-light" style="background:radial-gradient(circle at 86% 18%, rgba(37,64,232,0.12), transparent 42%), radial-gradient(circle at 12% 84%, rgba(14,127,90,0.12), transparent 44%), linear-gradient(160deg, #F6F9FD 0%, #E6EEF8 100%); color:#0E1726;padding:48px 76px;">
      <div style="display:flex;justify-content:space-between;align-items:flex-end;margin-bottom:28px;z-index:3;">
        <div>
          <div class="eyebrow" style="background:#E1E7FF;border:1px solid #C5D1FF;color:#2540E8;">DESIGN SYSTEM &amp; PRODUCT ARCHITECTURE · v1.2.5</div>
          <h1 style="font-size:48px;line-height:1.06;font-weight:800;letter-spacing:-0.032em;">Tokenized Clarity. Local-First Engineering.</h1>
          <p style="font-size:20px;color:#475569;margin-top:8px;">Unified Flutter ThemeExtension tokens, responsive shell breakpoints, Activity history, and zero-telemetry local protocols.</p>
        </div>
        <div style="display:flex;align-items:center;gap:10px;background:#FFFFFF;border:1px solid #D5DDE7;border-radius:14px;padding:10px 16px;">
          {app_logo_svg(34)}
          <div><b style="font-size:15px;display:block;">SpeedShare System</b><small style="font-size:12.5px;color:#566478;">MIT Open Source</small></div>
        </div>
      </div>

      <div style="display:grid;grid-template-columns:1.05fr 1fr 1fr;gap:24px;z-index:3;height:750px;">
        <!-- Col 1: Tokens + Breakpoints -->
        <div style="display:flex;flex-direction:column;gap:20px;">
          <div style="background:#FFFFFF;border:1px solid #D5DDE7;border-radius:22px;padding:24px;box-shadow:0 16px 36px rgba(14,23,38,0.06);">
            <b style="font-size:19px;display:block;margin-bottom:4px;">SpeedShareColors Palette</b>
            <small style="font-size:13.5px;color:#566478;display:block;margin-bottom:16px;">High-contrast Light &amp; Dark Material 3 tokens with 1px hairline borders</small>
            <div style="font-size:12px;font-weight:700;color:#566478;margin-bottom:8px;">LIGHT MODE</div>
            <div style="display:grid;grid-template-columns:repeat(4,1fr);gap:10px;margin-bottom:16px;">
              <div><div style="height:50px;border-radius:11px;background:#EEF2F6;border:1px solid #D5DDE7;"></div><small style="font-size:11.5px;font-weight:600;display:block;margin-top:5px;">#EEF2F6</small></div>
              <div><div style="height:50px;border-radius:11px;background:#FFFFFF;border:1px solid #D5DDE7;"></div><small style="font-size:11.5px;font-weight:600;display:block;margin-top:5px;">#FFFFFF</small></div>
              <div><div style="height:50px;border-radius:11px;background:#2540E8;"></div><small style="font-size:11.5px;font-weight:600;display:block;margin-top:5px;">#2540E8</small></div>
              <div><div style="height:50px;border-radius:11px;background:#0E7F5A;"></div><small style="font-size:11.5px;font-weight:600;display:block;margin-top:5px;">#0E7F5A</small></div>
            </div>
            <div style="font-size:12px;font-weight:700;color:#566478;margin-bottom:8px;">DARK MODE</div>
            <div style="display:grid;grid-template-columns:repeat(4,1fr);gap:10px;">
              <div><div style="height:50px;border-radius:11px;background:#0D131B;"></div><small style="font-size:11.5px;font-weight:600;display:block;margin-top:5px;">#0D131B</small></div>
              <div><div style="height:50px;border-radius:11px;background:#151D28;"></div><small style="font-size:11.5px;font-weight:600;display:block;margin-top:5px;">#151D28</small></div>
              <div><div style="height:50px;border-radius:11px;background:#7F94FF;"></div><small style="font-size:11.5px;font-weight:600;display:block;margin-top:5px;">#7F94FF</small></div>
              <div><div style="height:50px;border-radius:11px;background:#4CD39B;"></div><small style="font-size:11.5px;font-weight:600;display:block;margin-top:5px;">#4CD39B</small></div>
            </div>
          </div>

          <div style="background:#0E1726;color:#E8EDF4;border-radius:22px;padding:24px;flex:1;display:flex;flex-direction:column;justify-content:space-between;box-shadow:0 16px 36px rgba(14,23,38,0.12);">
            <div>
              <b style="font-size:19px;display:block;margin-bottom:6px;">Responsive Breakpoints</b>
              <p style="font-size:13.5px;color:#93A1B5;margin-bottom:14px;">Single adaptive shell cleanly transitions between phone, tablet, and desktop.</p>
              <div style="display:flex;flex-direction:column;gap:9px;">
                <div style="background:#151D28;border:1px solid #263140;border-radius:12px;padding:11px 14px;display:flex;justify-content:space-between;align-items:center;">
                  <b style="font-size:14px;">&lt; 720px · Mobile</b><small style="color:#7F94FF;font-weight:600;">Notched Bar + Center FAB</small>
                </div>
                <div style="background:#151D28;border:1px solid #263140;border-radius:12px;padding:11px 14px;display:flex;justify-content:space-between;align-items:center;">
                  <b style="font-size:14px;">≥ 720px · Desktop</b><small style="color:#4CD39B;font-weight:600;">212px Sidebar + IP Card</small>
                </div>
                <div style="background:#151D28;border:1px solid #263140;border-radius:12px;padding:11px 14px;display:flex;justify-content:space-between;align-items:center;">
                  <b style="font-size:14px;">≥ 780px · Spatial</b><small style="color:#7F94FF;font-weight:600;">2-Column Radar + Dock</small>
                </div>
              </div>
            </div>
            <div style="font-size:13px;color:#93A1B5;">Plus 5-Step Interactive Spotlight Onboarding Tour</div>
          </div>
        </div>

        <!-- Col 2: Activity & Settings -->
        <div style="display:flex;flex-direction:column;gap:20px;">
          <div class="theme-light" style="background:#FFFFFF;border:1px solid #D5DDE7;border-radius:22px;padding:24px;box-shadow:0 16px 36px rgba(14,23,38,0.06);">
            <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:10px;">
              <b style="font-size:19px;">Activity History</b>
              <div class="btn sm">{ic("folder", 12, 2.0)}Open folder</div>
            </div>
            <div style="display:flex;gap:6px;margin-bottom:12px;"><span class="chip on">All</span><span class="chip">Sent</span><span class="chip">Received</span></div>
            <div style="display:flex;flex-direction:column;gap:9px;">
              <div class="row"><div class="ico ok">{ic("down", 15, 2.0)}</div><div class="meta"><b>Build_v2.apk</b><small>42.6 MB · From Navin’s PC · 2m ago</small></div></div>
              <div class="row"><div class="ico ok">{ic("down", 15, 2.0)}</div><div class="meta"><b>UI_mockups.zip</b><small>118 MB · From MacBook Air · 18m ago</small></div></div>
              <div class="row"><div class="ico">{ic("up", 15, 2.0)}</div><div class="meta"><b>Invoice_Dec.pdf</b><small>1.8 MB · To Navin’s PC · 1h ago</small></div></div>
            </div>
          </div>

          <div class="theme-dark" style="background:#151D28;color:#E8EDF4;border:1px solid #263140;border-radius:22px;padding:24px;flex:1;box-shadow:0 16px 36px rgba(14,23,38,0.12);">
            <b style="font-size:19px;display:block;margin-bottom:12px;">Settings &amp; Camera Privacy</b>
            <div style="display:flex;flex-direction:column;gap:10px;">
              <div class="row"><div class="ico">{ic("settings", 15, 2.0)}</div><div class="meta"><b>Device name</b><small>Swift Falcon</small></div><span style="font-size:12px;color:#7F94FF;font-weight:600;">Edit</span></div>
              <div class="row"><div class="ico">{ic("moon", 15, 2.0)}</div><div class="meta"><b>Dark theme</b><small>Material 3 Light &amp; Dark</small></div><div class="sw on"></div></div>
              <div class="row"><div class="ico ok">{ic("image", 15, 2.0)}</div><div class="meta"><b>Camera Photos Privacy</b><small>Share only selected date ranges</small></div></div>
              <div class="row"><div class="ico ok">{ic("shield", 15, 2.0)}</div><div class="meta"><b>Background Lock</b><small>Unrestricted battery transfer keepalive</small></div></div>
            </div>
          </div>
        </div>

        <!-- Col 3: Local P2P Engine & Availability -->
        <div style="display:flex;flex-direction:column;gap:20px;">
          <div style="background:linear-gradient(155deg, #162678 0%, #2540E8 100%);color:#FFFFFF;border-radius:22px;padding:26px;box-shadow:0 20px 44px rgba(37,64,232,0.28);">
            <div style="font-size:12px;font-weight:700;letter-spacing:0.08em;color:#7AF0BD;margin-bottom:8px;">LOCAL NETWORK STACK</div>
            <b style="font-size:22px;display:block;margin-bottom:12px;">Zero Cloud. Zero Data Usage.</b>
            <div style="display:flex;flex-direction:column;gap:10px;">
              <div style="background:rgba(255,255,255,0.12);border:1px solid rgba(255,255,255,0.20);border-radius:12px;padding:12px 14px;">
                <b style="font-size:14.5px;display:block;">UDP Broadcast Discovery (8083)</b>
                <small style="font-size:12.5px;color:#E1E7FF;">Finds peers instantly without manual IP typing</small>
              </div>
              <div style="background:rgba(255,255,255,0.12);border:1px solid rgba(255,255,255,0.20);border-radius:12px;padding:12px 14px;">
                <b style="font-size:14.5px;display:block;">Embedded HTTP Servers (8080 / 8082)</b>
                <small style="font-size:12.5px;color:#E1E7FF;">Two-way Browser QR portal &amp; file transfer</small>
              </div>
              <div style="background:rgba(255,255,255,0.12);border:1px solid rgba(255,255,255,0.20);border-radius:12px;padding:12px 14px;">
                <b style="font-size:14.5px;display:block;">HTTP 206 Media Stream (8084)</b>
                <small style="font-size:12.5px;color:#E1E7FF;">Instant seekable 4K video, M3U &amp; VLC support</small>
              </div>
            </div>
          </div>

          <div class="theme-light" style="background:#FFFFFF;border:1px solid #D5DDE7;border-radius:22px;padding:24px;flex:1;display:flex;flex-direction:column;justify-content:space-between;box-shadow:0 16px 36px rgba(14,23,38,0.06);">
            <div>
              <b style="font-size:19px;display:block;margin-bottom:6px;">Available Across Platforms</b>
              <p style="font-size:13.5px;color:#566478;margin-bottom:14px;">Built by Navin Kumar Verma · MIT Open Source</p>
              <div style="display:flex;flex-wrap:wrap;gap:8px;margin-bottom:16px;">
                <span class="chip on">Android (Play Store)</span>
                <span class="chip on">Windows (MS Store)</span>
                <span class="chip">macOS (.dmg)</span>
                <span class="chip">Linux (.deb)</span>
                <span class="chip">iOS / iPadOS</span>
                <span class="chip">Any Web Browser</span>
              </div>
              <div style="background:#EEF2F6;border:1px solid #D5DDE7;border-radius:14px;padding:12px 14px;display:flex;align-items:center;gap:10px;">
                <div class="ico" style="background:#E1E7FF;">{ic("sparkles", 16, 2.0)}</div>
                <div class="meta"><b>Interactive Onboarding Tour</b><small>5-step guided spotlight walkthrough across all tabs</small></div>
              </div>
            </div>
            <div style="padding-top:12px;border-top:1px solid #D5DDE7;display:flex;justify-content:space-between;align-items:center;font-size:13.5px;font-weight:700;color:#2540E8;">
              <span>github.com/navin280123/speedsharemob</span>
              <span>v1.2.5</span>
            </div>
          </div>
        </div>
      </div>
    </div>""")
    render_html_to_png(li4, RAW_DIR / "li_04.png", 1920, 1080, LI_DIR / "04_linkedin_design_system_architecture.png")

    print("Social media assets generated successfully!")


if __name__ == "__main__":
    build_social_pack()
