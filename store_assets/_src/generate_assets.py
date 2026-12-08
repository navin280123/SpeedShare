#!/usr/bin/env python3
"""Generate crisp Google Play Store and Microsoft Store visual assets for SpeedShare."""

import base64
import math
import os
import subprocess
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "store_assets"
PLAY_DIR = OUT_DIR / "google_play"
MS_DIR = OUT_DIR / "microsoft_store"
TPL_DIR = OUT_DIR / "_src" / "templates"
RAW_DIR = OUT_DIR / "_src" / "raw"

CHROME_BIN = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

for d in (PLAY_DIR, MS_DIR, TPL_DIR, RAW_DIR):
    d.mkdir(parents=True, exist_ok=True)


def make_qr_svg(size_px=180, fg="#0E1726"):
    """Generate a crisp deterministic 21x21 QR-style SVG with authentic finder patterns."""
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
                rects.append(f'<rect x="{x}" y="{y}" width="1" height="1" rx="0.12"/>')
    return (
        f'<svg width="{size_px}" height="{size_px}" viewBox="0 0 {n} {n}" '
        f'fill="{fg}" xmlns="http://www.w3.org/2000/svg">{"".join(rects)}</svg>'
    )


def app_logo_svg(size=44, variant="indigo", rounded=True):
    """Crisp SpeedShare geometric opposing dual-chevron transfer logo."""
    rx = '28' if rounded else '0'
    if variant == "light":
        return f'''<svg width="{size}" height="{size}" viewBox="0 0 128 128" xmlns="http://www.w3.org/2000/svg">
  <rect width="128" height="128" rx="{rx}" fill="#F5F7FB"/>
  <circle cx="64" cy="64" r="52" fill="#FFFFFF" stroke="#2540E8" stroke-width="6"/>
  <path d="M36 48V74H62" fill="none" stroke="#2540E8" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M50 38V60H72" fill="none" stroke="#687DFF" stroke-width="7.5" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M92 80V54H66" fill="none" stroke="#0E7F5A" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M78 90V68H56" fill="none" stroke="#34C793" stroke-width="7.5" stroke-linecap="round" stroke-linejoin="round"/>
</svg>'''
    return f'''<svg width="{size}" height="{size}" viewBox="0 0 128 128" xmlns="http://www.w3.org/2000/svg">
  <defs>
    <linearGradient id="ssg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#3556FF"/>
      <stop offset="55%" stop-color="#2540E8"/>
      <stop offset="100%" stop-color="#13228F"/>
    </linearGradient>
    <radialGradient id="ssglow" cx="0.82" cy="0.85" r="0.65">
      <stop offset="0%" stop-color="#4CD39B" stop-opacity="0.34"/>
      <stop offset="100%" stop-color="#4CD39B" stop-opacity="0"/>
    </radialGradient>
  </defs>
  <rect width="128" height="128" rx="{rx}" fill="url(#ssg)"/>
  <rect width="128" height="128" rx="{rx}" fill="url(#ssglow)"/>
  <circle cx="64" cy="64" r="52" fill="none" stroke="rgba(255,255,255,0.14)" stroke-width="2"/>
  <circle cx="64" cy="64" r="40" fill="none" stroke="rgba(255,255,255,0.10)" stroke-width="1.5"/>
  <path d="M35 45V75H65" fill="none" stroke="#FFFFFF" stroke-width="8.5" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M51 34V59H76" fill="none" stroke="rgba(255,255,255,0.72)" stroke-width="7.5" stroke-linecap="round" stroke-linejoin="round"/>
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
}


def ic(name, size=20, stroke=1.9):
    return (
        f'<svg width="{size}" height="{size}" viewBox="0 0 24 24" fill="none" '
        f'stroke="currentColor" stroke-width="{stroke}" stroke-linecap="round" '
        f'stroke-linejoin="round">{ICONS[name]}</svg>'
    )


BASE_CSS = """
* { box-sizing: border-box; margin: 0; padding: 0; }
html, body {
  width: 100%; height: 100%; overflow: hidden;
  font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", "Segoe UI", "Helvetica Neue", Arial, sans-serif;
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

/* Marketing Stage */
.canvas-mobile {
  width: 1080px; height: 1920px; position: relative; overflow: hidden;
  display: flex; flex-direction: column; align-items: center;
}
.canvas-desktop {
  width: 1920px; height: 1080px; position: relative; overflow: hidden;
  display: flex; flex-direction: column;
}
.m-header {
  width: 100%; padding: 72px 72px 0; text-align: center; z-index: 2;
}
.eyebrow {
  display: inline-flex; align-items: center; gap: 8px;
  padding: 9px 18px; border-radius: 999px;
  font-size: 18px; font-weight: 700; letter-spacing: 0.08em; text-transform: uppercase;
  margin-bottom: 20px;
}
.m-title {
  font-size: 72px; line-height: 1.04; font-weight: 800; letter-spacing: -0.035em;
}
.m-sub {
  font-size: 30px; line-height: 1.32; font-weight: 500; margin-top: 16px;
  max-width: 880px; margin-left: auto; margin-right: auto;
}
.d-header {
  padding: 46px 86px 26px; display: flex; align-items: flex-end; justify-content: space-between; gap: 32px; z-index: 2;
}
.d-eyebrow {
  display: inline-flex; align-items: center; gap: 8px;
  padding: 7px 15px; border-radius: 999px;
  font-size: 15px; font-weight: 700; letter-spacing: 0.08em; text-transform: uppercase;
  margin-bottom: 12px;
}
.d-title {
  font-size: 56px; line-height: 1.06; font-weight: 800; letter-spacing: -0.032em;
}
.d-sub {
  font-size: 24px; line-height: 1.3; font-weight: 500; margin-top: 10px;
}
.d-pills {
  display: flex; gap: 10px; flex-wrap: wrap; justify-content: flex-end; padding-bottom: 6px;
}
.pill-badge {
  display: inline-flex; align-items: center; gap: 8px;
  padding: 10px 18px; border-radius: 999px; font-size: 18px; font-weight: 600;
  white-space: nowrap;
}

/* Android Flagship Mockup Frame (scale 2x inside 830px frame -> ~415px logical width) */
.android-phone {
  width: 824px; height: 1540px; border-radius: 68px;
  background: linear-gradient(145deg, #1E2533, #090D16);
  padding: 15px; margin-top: 40px; position: relative; z-index: 2;
  box-shadow: 0 42px 96px rgba(4, 9, 24, 0.45), 0 0 0 2px rgba(255,255,255,0.12);
}
.android-screen {
  width: 100%; height: 100%; border-radius: 54px; overflow: hidden;
  background: var(--bg); color: var(--ink);
  display: flex; flex-direction: column; position: relative;
}
.android-status {
  height: 60px; padding: 18px 36px 0; display: flex; align-items: center; justify-content: space-between;
  font-size: 23px; font-weight: 600; color: var(--ink); position: relative; flex: none;
}
.punch-hole {
  width: 24px; height: 24px; border-radius: 50%; background: #0B0F18;
  position: absolute; left: 50%; top: 18px; transform: translateX(-50%);
  box-shadow: inset 0 0 0 2px rgba(255,255,255,0.12);
}
.status-icons { display: flex; align-items: center; gap: 12px; font-size: 20px; }
.bat-pill {
  width: 38px; height: 19px; border-radius: 5px; border: 2px solid currentColor;
  padding: 2px; display: inline-flex; align-items: center; position: relative;
}
.bat-pill::after {
  content: ""; position: absolute; right: -5px; width: 3px; height: 8px;
  border-radius: 0 2px 2px 0; background: currentColor;
}
.bat-fill { width: 82%; height: 100%; background: currentColor; border-radius: 2px; }

.mob-head {
  padding: 18px 36px 20px; display: flex; align-items: flex-end; justify-content: space-between; flex: none;
}
.mob-head h1 { font-size: 52px; line-height: 1.08; font-weight: 700; letter-spacing: -0.03em; }
.mob-head p { font-size: 24px; color: var(--mut); margin-top: 4px; }
.mob-gear {
  width: 68px; height: 68px; border-radius: 50%; background: var(--s2);
  display: grid; place-items: center; color: var(--ink);
}
.mob-body {
  flex: 1; padding: 0 28px 20px; display: flex; flex-direction: column; gap: 20px; overflow: hidden;
}

/* Mobile Notched Bottom Nav matching MainScreen.dart */
.mob-nav-wrap {
  position: relative; height: 148px; flex: none; margin-top: auto;
}
.mob-nav-bar {
  position: absolute; left: 0; right: 0; bottom: 0; height: 112px;
  background: var(--s); border-top: 1.5px solid var(--line);
  display: grid; grid-template-columns: 1fr 1fr 130px 1fr 1fr;
  align-items: center; padding: 0 10px 14px;
}
.mob-tab {
  display: flex; flex-direction: column; align-items: center; gap: 5px;
  font-size: 21px; font-weight: 500; color: var(--mut);
}
.mob-tab.on { color: var(--ac); font-weight: 700; }
.mob-fab {
  position: absolute; left: 50%; top: 0; transform: translateX(-50%);
  width: 96px; height: 96px; border-radius: 50%;
  background: var(--s); border: 2px solid var(--line);
  box-shadow: 0 10px 26px rgba(14, 23, 38, 0.16);
  display: grid; place-items: center; color: var(--ac);
}
.mob-fab-badge {
  position: absolute; right: -4px; top: -4px;
  background: var(--ac); color: #fff; font-size: 19px; font-weight: 700;
  padding: 3px 10px; border-radius: 99px; border: 3px solid var(--s);
}

/* Shared App UI Cards inside Mobile (2x scaled) */
.m-card {
  background: var(--s); border: 1.8px solid var(--line); border-radius: 28px; padding: 24px;
}
.m-card.ok { background: var(--oks); border-color: var(--ok); }
.m-card.ac { background: var(--acs); border-color: var(--ac); }
.m-row {
  background: var(--s); border: 1.8px solid var(--line); border-radius: 22px;
  padding: 18px 22px; display: flex; align-items: center; gap: 20px;
}
.m-row.sel { background: var(--acs); border-color: var(--ac); }
.m-ico {
  width: 68px; height: 68px; border-radius: 18px; background: var(--s2);
  color: var(--ac); display: grid; place-items: center; flex: none;
}
.m-ico.ok { background: var(--oks); color: var(--ok); }
.m-meta { flex: 1; min-width: 0; }
.m-meta b { display: block; font-size: 26px; font-weight: 600; color: var(--ink); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.m-meta small { display: block; font-size: 22px; color: var(--mut); margin-top: 2px; }
.m-btn {
  display: inline-flex; align-items: center; justify-content: center; gap: 10px;
  padding: 16px 26px; border-radius: 18px; font-size: 24px; font-weight: 600;
  background: var(--s2); color: var(--ink);
}
.m-btn.pri { background: var(--ac); color: var(--on); }
.m-btn.ok { background: var(--ok); color: #FFFFFF; }
.m-btn.sm { padding: 11px 18px; font-size: 21px; border-radius: 14px; }
.m-track { height: 14px; border-radius: 7px; background: var(--s2); overflow: hidden; margin: 16px 0 12px; }
.m-track i { display: block; height: 100%; background: var(--ac); border-radius: 7px; }
.m-track i.ok { background: var(--ok); }

/* Radar */
.m-radar {
  position: relative; width: 470px; height: 470px; margin: 0 auto; flex: none;
}
.r-ring {
  position: absolute; left: 50%; top: 50%; transform: translate(-50%, -50%);
  border-radius: 50%; border: 2px solid var(--line);
}
.r-ping {
  position: absolute; left: 50%; top: 50%; width: 72%; height: 72%;
  transform: translate(-50%, -50%); border-radius: 50%;
  border: 3px solid var(--ac); opacity: 0.35;
}
.r-you {
  position: absolute; left: 50%; top: 50%; transform: translate(-50%, -50%);
  width: 28px; height: 28px; border-radius: 50%; background: var(--ac);
  box-shadow: 0 0 0 12px var(--acs);
}
.r-node {
  position: absolute; transform: translate(-50%, -50%);
  width: 84px; height: 84px; border-radius: 50%;
  background: var(--s); border: 2.5px solid var(--line);
  display: grid; place-items: center; color: var(--ink);
  box-shadow: 0 8px 20px rgba(14, 23, 38, 0.08);
}
.r-node.sel { background: var(--acs); border-color: var(--ac); color: var(--ac); }
.r-node span {
  position: absolute; top: 100%; margin-top: 6px; white-space: nowrap;
  font-size: 21px; font-weight: 600; color: var(--ink);
}

/* Desktop Windows 11 App Window (scaled ~1.28x for crisp 1920x1080) */
.win-stage {
  flex: 1; padding: 0 86px 46px; display: flex; align-items: center; justify-content: center;
  position: relative; z-index: 2;
}
.win-frame {
  width: 100%; height: 100%; max-height: 785px; border-radius: 18px;
  background: var(--bg); color: var(--ink);
  border: 1.5px solid rgba(255,255,255,0.16);
  box-shadow: 0 36px 90px rgba(4, 10, 28, 0.42);
  display: flex; flex-direction: column; overflow: hidden; position: relative;
}
.win-titlebar {
  height: 46px; background: var(--s2); border-bottom: 1px solid var(--line);
  padding: 0 0 0 18px; display: flex; align-items: center; justify-content: space-between;
  font-size: 15px; font-weight: 600; color: var(--ink); flex: none;
}
.win-ctrls { display: flex; height: 100%; }
.win-ctrls span {
  width: 54px; display: grid; place-items: center; font-size: 14px; color: var(--mut);
}
.win-body { flex: 1; display: flex; min-height: 0; }
.win-side {
  width: 256px; background: var(--s); border-right: 1px solid var(--line);
  padding: 18px 14px; display: flex; flex-direction: column; gap: 6px; flex: none;
}
.win-brand {
  display: flex; align-items: center; gap: 11px; padding: 6px 12px 18px;
  font-size: 21px; font-weight: 700; letter-spacing: -0.02em; color: var(--ink);
}
.w-nav {
  display: flex; align-items: center; gap: 12px; padding: 12px 14px;
  border-radius: 12px; font-size: 17px; font-weight: 500; color: var(--mut);
}
.w-nav.on { background: var(--acs); color: var(--ac); font-weight: 600; }
.w-me {
  margin-top: auto; background: var(--s2); border-radius: 14px; padding: 14px 16px;
}
.w-me small { display: block; font-size: 14px; color: var(--mut); }
.w-me b { display: block; font-size: 17px; color: var(--ink); margin: 2px 0; }
.win-main { flex: 1; display: flex; flex-direction: column; min-width: 0; }
.win-head { padding: 24px 34px 16px; display: flex; justify-content: space-between; align-items: flex-end; }
.win-head h2 { font-size: 34px; font-weight: 700; letter-spacing: -0.03em; line-height: 1.1; }
.win-head p { font-size: 16px; color: var(--mut); margin-top: 4px; }
.win-content { flex: 1; padding: 0 34px 26px; display: grid; gap: 28px; min-height: 0; }
.w-card {
  background: var(--s); border: 1.2px solid var(--line); border-radius: 18px; padding: 18px;
}
.w-row {
  background: var(--s); border: 1.2px solid var(--line); border-radius: 14px;
  padding: 12px 14px; display: flex; align-items: center; gap: 14px;
}
.w-row.sel { background: var(--acs); border-color: var(--ac); }
.w-ico {
  width: 44px; height: 44px; border-radius: 12px; background: var(--s2);
  color: var(--ac); display: grid; place-items: center; flex: none;
}
.w-ico.ok { background: var(--oks); color: var(--ok); }
.w-meta { flex: 1; min-width: 0; }
.w-meta b { display: block; font-size: 17px; font-weight: 600; color: var(--ink); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.w-meta small { display: block; font-size: 14px; color: var(--mut); }
.w-btn {
  display: inline-flex; align-items: center; justify-content: center; gap: 8px;
  padding: 11px 18px; border-radius: 11px; font-size: 16px; font-weight: 600;
  background: var(--s2); color: var(--ink);
}
.w-btn.pri { background: var(--ac); color: var(--on); }
.w-btn.sm { padding: 7px 13px; font-size: 14px; border-radius: 9px; }
.w-track { height: 10px; border-radius: 5px; background: var(--s2); overflow: hidden; margin: 12px 0 9px; }
.w-track i { display: block; height: 100%; background: var(--ac); border-radius: 5px; }
.w-track i.ok { background: var(--ok); }
.w-chip {
  display: inline-flex; padding: 6px 14px; border-radius: 999px;
  border: 1px solid var(--line); background: var(--s); font-size: 14px; font-weight: 600; color: var(--ink);
}
.w-chip.on { background: var(--ink); color: var(--bg); border-color: var(--ink); }
.w-switch {
  width: 50px; height: 30px; border-radius: 15px; background: var(--ac); position: relative; flex: none;
}
.w-switch::after {
  content: ""; position: absolute; right: 4px; top: 4px; width: 22px; height: 22px;
  border-radius: 50%; background: var(--on);
}
.w-switch.off { background: var(--s2); border: 1px solid var(--line); }
.w-switch.off::after { right: auto; left: 4px; background: var(--mut); }

.floating-badge {
  position: absolute; z-index: 5; border-radius: 24px;
  box-shadow: 0 24px 60px rgba(4, 10, 28, 0.30);
}
"""


def render_html_to_png(html_str, out_raw_path, width, height, final_path=None, strip_alpha=False):
    use_2x = height >= 1000
    if use_2x:
        html_str = html_str.replace("<head>", "<head><style>html{zoom:0.5;}</style>", 1)
        win_w = math.ceil(width / 2)
        win_h = math.ceil(height / 2) + 48
        scale = 2
    else:
        win_w = width
        win_h = height + 48
        scale = 1

    html_file = TPL_DIR / (out_raw_path.stem + ".html")
    html_file.write_text(html_str, encoding="utf-8")
    cmd = [
        CHROME_BIN,
        "--headless=new",
        "--disable-gpu",
        "--no-sandbox",
        "--user-data-dir=/tmp/ss_chrome_profile",
        "--default-background-color=00000000",
        "--hide-scrollbars",
        f"--force-device-scale-factor={scale}",
        f"--window-size={win_w},{win_h}",
        f"--screenshot={str(out_raw_path)}",
        html_file.as_uri(),
    ]
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    dest = final_path or out_raw_path
    with Image.open(out_raw_path) as im:
        if im.size[0] >= width and im.size[1] >= height:
            im = im.crop((0, 0, width, height))
        else:
            im = im.resize((width, height), Image.Resampling.LANCZOS)
        if strip_alpha:
            im = im.convert("RGB")
        else:
            im = im.convert("RGBA")
        im.save(dest, format="PNG", optimize=True)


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


def android_shell(theme_class, title, subtitle, active_tab, body_html, nav_badge=None, mini_player_html="", modal_html="", is_settings=False):
    tabs = [
        ("nearby", "Nearby", "nearby"),
        ("activity", "Activity", "activity"),
        ("browse", "Browse", "browse"),
        ("settings", "Settings", "settings"),
    ]
    tab_cells = []
    for tid, lbl, icon_name in tabs[:2]:
        cls = "mob-tab on" if active_tab == tid else "mob-tab"
        tab_cells.append(f'<div class="{cls}">{ic(icon_name, 38, 2.0)}<span>{lbl}</span></div>')
    tab_cells.append("<div></div>")
    for tid, lbl, icon_name in tabs[2:]:
        cls = "mob-tab on" if active_tab == tid else "mob-tab"
        tab_cells.append(f'<div class="{cls}">{ic(icon_name, 38, 2.0)}<span>{lbl}</span></div>')

    badge_html = f'<span class="mob-fab-badge">{nav_badge}</span>' if nav_badge else ""
    gear_html = "" if is_settings else f'<div class="mob-gear">{ic("settings", 34, 2.0)}</div>'

    return f"""
<div class="android-phone">
  <div class="android-screen {theme_class}">
    <div class="android-status">
      <span>10:24</span>
      <div class="punch-hole"></div>
      <div class="status-icons">
        {ic("wifi", 24, 2.3)}
        <span style="font-size:20px;">5G</span>
        <span class="bat-pill"><span class="bat-fill"></span></span>
      </div>
    </div>
    <div class="mob-head">
      <div><h1>{title}</h1><p>{subtitle}</p></div>
      {gear_html}
    </div>
    <div class="mob-body">{body_html}</div>
    {mini_player_html}
    <div class="mob-nav-wrap">
      <div class="mob-nav-bar">{"".join(tab_cells)}</div>
      <div class="mob-fab">{ic("upload", 40, 2.3)}{badge_html}</div>
    </div>
    {modal_html}
  </div>
</div>"""


def win_shell(theme_class, active_tab, title, subtitle, content_html, cols="1fr 400px", mini_player_html="", overlay_html=""):
    navs = [
        ("nearby", "Nearby", "nearby"),
        ("activity", "Activity", "activity"),
        ("browse", "Browse", "browse"),
        ("settings", "Settings", "settings"),
    ]
    nav_html = "".join(
        f'<div class="w-nav {"on" if active_tab == nid else ""}">{ic(icon_n, 22, 2.0)}<span>{lbl}</span></div>'
        for nid, lbl, icon_n in navs
    )
    return f"""
<div class="win-frame {theme_class}">
  <div class="win-titlebar">
    <div style="display:flex;align-items:center;gap:9px;">{app_logo_svg(20)}<span>SpeedShare</span></div>
    <div class="win-ctrls"><span>–</span><span>▢</span><span>✕</span></div>
  </div>
  <div class="win-body">
    <aside class="win-side">
      <div class="win-brand">{app_logo_svg(30)}<span>SpeedShare</span></div>
      {nav_html}
      <div class="w-me">
        <small>This PC</small>
        <b>Navin’s PC</b>
        <small style="font-variant-numeric:tabular-nums;">192.168.1.105</small>
      </div>
    </aside>
    <main class="win-main">
      <div class="win-head">
        <div><h2>{title}</h2><p>{subtitle}</p></div>
      </div>
      <div class="win-content" style="grid-template-columns:{cols};">
        {content_html}
      </div>
      {mini_player_html}
    </main>
  </div>
  {overlay_html}
</div>"""


def build_all():
    # -------------------------------------------------------------------------
    # 1. STORE ICONS (512x512 Play Store + 300x300 Microsoft Store)
    # -------------------------------------------------------------------------
    icon_primary = wrap_doc(
        f'<div style="width:512px;height:512px;display:grid;place-items:center;">{app_logo_svg(512, rounded=False)}</div>',
        "body{background:transparent;}",
    )
    render_html_to_png(
        icon_primary, RAW_DIR / "icon_512.png", 512, 512, PLAY_DIR / "icon_512x512.png", strip_alpha=False
    )

    icon_light = wrap_doc(
        f'<div style="width:512px;height:512px;display:grid;place-items:center;">{app_logo_svg(512, "light", rounded=False)}</div>',
        "body{background:transparent;}",
    )
    render_html_to_png(
        icon_light,
        RAW_DIR / "icon_512_light.png",
        512,
        512,
        PLAY_DIR / "icon_512x512_light_brand.png",
        strip_alpha=False,
    )

    ms_logo = wrap_doc(
        f'<div style="width:300px;height:300px;display:grid;place-items:center;">{app_logo_svg(300, rounded=False)}</div>',
        "body{background:transparent;}",
    )
    render_html_to_png(
        ms_logo, RAW_DIR / "ms_logo_300.png", 300, 300, MS_DIR / "store_logo_300x300.png", strip_alpha=False
    )

    # -------------------------------------------------------------------------
    # 2. PLAY STORE FEATURE GRAPHIC (1024x500, 24-bit RGB NO ALPHA)
    # -------------------------------------------------------------------------
    fg_html = wrap_doc(
        f"""
        <div style="width:1024px;height:500px;position:relative;overflow:hidden;
          background:radial-gradient(circle at 82% 28%, rgba(76,211,155,0.22), transparent 46%),
                     radial-gradient(circle at 20% 85%, rgba(127,148,255,0.28), transparent 50%),
                     linear-gradient(135deg, #091124 0%, #142264 55%, #1E36B8 100%);
          display:flex;align-items:center;justify-content:space-between;padding:42px 62px;color:#fff;">
          <div style="position:absolute;right:120px;top:50%;width:420px;height:420px;transform:translateY(-50%);
            border-radius:50%;border:1.5px solid rgba(255,255,255,0.12);"></div>
          <div style="position:absolute;right:185px;top:50%;width:290px;height:290px;transform:translateY(-50%);
            border-radius:50%;border:1.5px solid rgba(76,211,155,0.26);"></div>

          <div style="max-width:500px;z-index:2;">
            <div style="display:flex;align-items:center;gap:14px;margin-bottom:18px;">
              {app_logo_svg(56)}
              <span style="font-size:30px;font-weight:800;letter-spacing:-0.02em;">SpeedShare</span>
            </div>
            <div style="font-size:44px;line-height:1.08;font-weight:800;letter-spacing:-0.03em;margin-bottom:14px;">
              Wi-Fi File Transfer<br>&amp; Media Streaming
            </div>
            <div style="font-size:19px;line-height:1.4;color:rgba(232,237,244,0.88);margin-bottom:22px;">
              Send files between Phone, PC &amp; Mac offline at full Wi-Fi speed. No cables. No internet.
            </div>
            <div style="display:flex;gap:10px;flex-wrap:wrap;">
              <span style="padding:8px 14px;border-radius:999px;background:rgba(76,211,155,0.18);border:1px solid rgba(76,211,155,0.45);color:#7AF0BD;font-size:14px;font-weight:700;">Zero Mobile Data</span>
              <span style="padding:8px 14px;border-radius:999px;background:rgba(255,255,255,0.12);border:1px solid rgba(255,255,255,0.22);font-size:14px;font-weight:600;">QR Browser Share</span>
              <span style="padding:8px 14px;border-radius:999px;background:rgba(255,255,255,0.12);border:1px solid rgba(255,255,255,0.22);font-size:14px;font-weight:600;">Android · PC · Mac · iOS</span>
            </div>
          </div>

          <div style="position:relative;width:360px;height:360px;z-index:2;display:flex;align-items:center;justify-content:center;">
            <!-- Mini Windows card -->
            <div style="position:absolute;right:0;top:36px;width:276px;background:#FFFFFF;color:#0E1726;
              border-radius:16px;padding:14px;box-shadow:0 24px 60px rgba(0,0,0,0.38);border:1px solid #D5DDE7;">
              <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:10px;">
                <span style="display:flex;align-items:center;gap:6px;font-weight:700;font-size:13px;">{app_logo_svg(18)} Navin’s PC</span>
                <span style="font-size:11px;font-weight:700;color:#0E7F5A;background:#DCF2E8;padding:3px 8px;border-radius:99px;">Wi-Fi Ready</span>
              </div>
              <div style="background:#EEF2F6;border-radius:11px;padding:10px;">
                <div style="display:flex;justify-content:space-between;font-size:12px;font-weight:700;">
                  <span>Sending Vacation_4K.mp4</span><span style="color:#2540E8;">76%</span>
                </div>
                <div style="height:7px;background:#D5DDE7;border-radius:4px;margin:8px 0 6px;overflow:hidden;">
                  <div style="width:76%;height:100%;background:#2540E8;border-radius:4px;"></div>
                </div>
                <div style="display:flex;justify-content:space-between;font-size:11px;color:#566478;">
                  <span>248 MB · 0 compression</span><span>68 MB/s</span>
                </div>
              </div>
            </div>

            <!-- Mini Phone card -->
            <div style="position:absolute;left:0;bottom:24px;width:196px;background:#151D28;color:#E8EDF4;
              border-radius:26px;padding:14px;border:3px solid #2B394D;box-shadow:0 24px 60px rgba(0,0,0,0.45);">
              <div style="display:flex;align-items:center;gap:8px;margin-bottom:10px;">
                <span style="width:30px;height:30px;border-radius:9px;background:#12332A;color:#4CD39B;display:grid;place-items:center;">{ic("down", 16)}</span>
                <div><div style="font-size:12px;font-weight:700;">Pixel 9 Pro</div><div style="font-size:10px;color:#93A1B5;">Receiving offline</div></div>
              </div>
              <div style="background:#12332A;border:1px solid #4CD39B;border-radius:12px;padding:9px;">
                <div style="font-size:11px;font-weight:700;color:#4CD39B;">184 MB saved</div>
                <div style="font-size:10px;color:#E8EDF4;margin-top:2px;">Downloads/speedshare</div>
              </div>
            </div>
          </div>
        </div>
        """
    )
    render_html_to_png(
        fg_html,
        RAW_DIR / "feature_graphic.png",
        1024,
        500,
        PLAY_DIR / "feature_graphic_1024x500.png",
        strip_alpha=True,
    )

    # -------------------------------------------------------------------------
    # 3. MOBILE PHONE SCREENSHOTS (Google Play 1080x1920, 24-bit RGB NO ALPHA)
    # -------------------------------------------------------------------------

    # Phone 01: Nearby Radar Hero
    p1_body = f"""
    <div class="m-radar">
      <div class="r-ring" style="width:94%;height:94%;"></div>
      <div class="r-ring" style="width:66%;height:66%;"></div>
      <div class="r-ring" style="width:38%;height:38%;"></div>
      <div class="r-ping"></div>
      <div class="r-you"></div>
      <div class="r-node sel" style="left:75%;top:28%;">{ic("pc", 38)}<span>Navin’s PC</span></div>
      <div class="r-node" style="left:22%;top:72%;">{ic("laptop", 36)}<span>MacBook Air</span></div>
      <div class="r-node" style="left:79%;top:70%;">{ic("tablet", 36)}<span>iPad Air</span></div>
      <div style="position:absolute;right:6px;top:6px;">
        <div class="m-btn sm">{ic("refresh", 22)} Scan</div>
      </div>
    </div>
    <div class="m-row">
      <div class="m-ico ok">{ic("nearby", 36)}</div>
      <div class="m-meta"><b>Wi-Fi connected</b><small>192.168.1.42 · port 8080</small></div>
      <div class="m-btn sm">No Wi-Fi?</div>
    </div>
    <div class="m-card">
      <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:14px;">
        <div><b style="font-size:27px;">Send files</b><div style="font-size:22px;color:var(--mut);margin-top:2px;">2 files · 262 MB ready</div></div>
        <div class="m-btn pri sm">{ic("send", 22)} Send to Navin’s PC</div>
      </div>
      <div class="m-row" style="padding:14px 18px;">
        <div class="m-ico">{ic("film", 32)}</div>
        <div class="m-meta"><b>Vacation_4K.mp4</b><small>248 MB · Original 4K</small></div>
      </div>
    </div>
    <div style="font-size:23px;font-weight:700;padding-left:4px;">Nearby devices</div>
    <div class="m-row sel">
      <div class="m-ico">{ic("pc", 34)}</div>
      <div class="m-meta"><b>Navin’s PC</b><small>Windows 11 · 192.168.1.105</small></div>
      <span style="font-size:23px;font-weight:700;color:var(--ac);">Send</span>
    </div>
    """
    p1_html = wrap_doc(
        f"""
        <div class="canvas-mobile" style="background:radial-gradient(circle at 80% 18%, rgba(76,211,155,0.22), transparent 44%), linear-gradient(165deg, #091124 0%, #142264 55%, #2137B5 100%); color:#FFFFFF;">
          <div class="m-header">
            <div class="eyebrow" style="background:rgba(76,211,155,0.18);border:1.5px solid rgba(76,211,155,0.45);color:#7AF0BD;">OFFLINE WI-FI &amp; HOTSPOT</div>
            <div class="m-title">Send Files<br>Without Internet</div>
            <div class="m-sub" style="color:rgba(232,237,244,0.88);">Transfer Phone to PC, Mac &amp; Android at full Wi-Fi speed.</div>
          </div>
          {android_shell("theme-light", "Nearby", "Visible as Swift Falcon", "nearby", p1_body, nav_badge="2")}
          <div class="floating-badge" style="right:54px;top:362px;background:#0E7F5A;color:#FFFFFF;padding:13px 22px;border:2px solid rgba(255,255,255,0.28);display:flex;align-items:center;gap:10px;font-size:21px;font-weight:700;">
            {ic("wifi", 24, 2.3)} 0 MB Mobile Data
          </div>
        </div>
        """
    )
    render_html_to_png(p1_html, RAW_DIR / "p1.png", 1080, 1920, PLAY_DIR / "phone_01_nearby_radar.png", strip_alpha=True)

    # Phone 02: Fast Transfer & Batch Send
    p2_body = f"""
    <div class="m-card" style="border-width:2.5px;border-color:var(--ac);">
      <div style="display:flex;justify-content:space-between;align-items:center;">
        <b style="font-size:28px;">Sending to Navin’s PC</b>
        <b style="font-size:32px;color:var(--ac);font-variant-numeric:tabular-nums;">72%</b>
      </div>
      <div class="m-track"><i style="width:72%;"></i></div>
      <div style="display:flex;justify-content:space-between;font-size:23px;color:var(--mut);">
        <span>Vacation_4K.mp4 · 1 of 3</span>
        <span style="font-weight:700;color:var(--ok);">64.2 MB/s · 4s left</span>
      </div>
      <div style="margin-top:18px;display:flex;justify-content:center;">
        <div class="m-btn" style="width:100%;color:var(--er);">Cancel transfer</div>
      </div>
    </div>

    <div class="m-card ok">
      <div style="display:flex;justify-content:space-between;align-items:center;">
        <b style="font-size:26px;">Received 2 files from MacBook Air</b>
        <b style="font-size:26px;">100%</b>
      </div>
      <div class="m-track"><i class="ok" style="width:100%;"></i></div>
      <div style="display:flex;justify-content:space-between;font-size:21px;color:var(--mut);">
        <span>Saved to Downloads/speedshare</span><span>Done</span>
      </div>
    </div>

    <div style="font-size:23px;font-weight:700;padding-left:4px;">Queued files (268.8 MB)</div>
    <div class="m-row">
      <div class="m-ico">{ic("film", 32)}</div>
      <div class="m-meta"><b>Vacation_4K.mp4</b><small>248.0 MB · Sending now…</small></div>
      <span style="color:var(--ac);font-weight:700;font-size:21px;">72%</span>
    </div>
    <div class="m-row">
      <div class="m-ico">{ic("file", 32)}</div>
      <div class="m-meta"><b>Pitch_deck.pdf</b><small>14.0 MB · Queued</small></div>
      <span style="color:var(--mut);font-size:21px;">Waiting</span>
    </div>
    <div class="m-row">
      <div class="m-ico">{ic("image", 32)}</div>
      <div class="m-meta"><b>IMG_0412_RAW.jpg</b><small>6.8 MB · Queued</small></div>
      <span style="color:var(--mut);font-size:21px;">Waiting</span>
    </div>
    """
    p2_html = wrap_doc(
        f"""
        <div class="canvas-mobile" style="background:linear-gradient(170deg, #E8EEFF 0%, #D5E0FF 100%); color:#0E1726;">
          <div class="m-header">
            <div class="eyebrow" style="background:#FFFFFF;border:1.5px solid #C5D1F8;color:#2540E8;">NO COMPRESSION · ORIGINAL QUALITY</div>
            <div class="m-title">Share 4K Videos<br>in Seconds</div>
            <div class="m-sub" style="color:#46556B;">Up to 10× faster than Bluetooth with live MB/s speed &amp; ETA.</div>
          </div>
          {android_shell("theme-light", "Nearby", "Visible as Swift Falcon", "nearby", p2_body, nav_badge="3")}
          <div class="floating-badge" style="left:54px;top:362px;background:#2540E8;color:#FFFFFF;padding:13px 22px;display:flex;align-items:center;gap:10px;font-size:22px;font-weight:700;">
            64.2 MB/s · Bit-for-Bit
          </div>
        </div>
        """
    )
    render_html_to_png(p2_html, RAW_DIR / "p2.png", 1080, 1920, PLAY_DIR / "phone_02_fast_transfer.png", strip_alpha=True)

    # Phone 03: Send to Any Browser (QR Code)
    p3_modal = f"""
    <div style="position:absolute;inset:0;background:rgba(10,15,30,0.62);display:grid;place-items:center;padding:34px;z-index:20;">
      <div style="width:100%;background:var(--s);border-radius:36px;padding:34px;border:2px solid var(--line);box-shadow:0 30px 80px rgba(0,0,0,0.4);">
        <div style="display:flex;justify-content:space-between;align-items:flex-start;margin-bottom:22px;">
          <div>
            <b style="font-size:32px;display:block;">Open in a browser</b>
            <span style="font-size:21px;color:var(--mut);">Download or upload files from any device</span>
          </div>
          <div style="width:52px;height:52px;border-radius:50%;background:var(--s2);display:grid;place-items:center;">{ic("x", 26)}</div>
        </div>
        <div style="width:310px;height:310px;margin:0 auto 22px;background:#FFFFFF;border-radius:24px;padding:22px;border:2px solid var(--line);display:grid;place-items:center;">
          {make_qr_svg(264, "#0E1726")}
        </div>
        <div style="background:var(--s2);border-radius:18px;padding:16px 20px;display:flex;justify-content:space-between;align-items:center;font-size:25px;font-weight:700;margin-bottom:20px;">
          <span style="font-variant-numeric:tabular-nums;">http://192.168.1.42:8085</span>
          <span class="m-btn sm pri">{ic("copy", 20)} Copy</span>
        </div>
        <div style="display:flex;gap:10px;margin-bottom:16px;">
          <span style="padding:10px 18px;border-radius:99px;background:var(--ink);color:var(--bg);font-size:21px;font-weight:600;">iOS</span>
          <span style="padding:10px 18px;border-radius:99px;border:1.5px solid var(--line);font-size:21px;font-weight:500;">Windows</span>
          <span style="padding:10px 18px;border-radius:99px;border:1.5px solid var(--line);font-size:21px;font-weight:500;">macOS</span>
          <span style="padding:10px 18px;border-radius:99px;border:1.5px solid var(--line);font-size:21px;font-weight:500;">Android</span>
        </div>
        <p style="font-size:22px;color:var(--mut);line-height:1.35;">Open Safari or Chrome, scan the QR code, and download or upload files both ways—no app needed.</p>
      </div>
    </div>
    """
    p3_body = f"""
    <div class="m-card">
      <div style="display:flex;justify-content:space-between;align-items:center;">
        <div><b style="font-size:26px;">Send to any browser</b><small style="display:block;font-size:21px;color:var(--mut);">Active · 2 sent · 1 received</small></div>
        <div class="w-switch" style="transform:scale(1.3);"></div>
      </div>
    </div>
    """
    p3_html = wrap_doc(
        f"""
        <div class="canvas-mobile" style="background:radial-gradient(circle at 20% 25%, rgba(76,211,155,0.28), transparent 45%), linear-gradient(165deg, #052E24 0%, #0A5A42 58%, #0E7F5A 100%); color:#FFFFFF;">
          <div class="m-header">
            <div class="eyebrow" style="background:rgba(255,255,255,0.16);border:1.5px solid rgba(255,255,255,0.3);color:#D1FAE5;">ZERO INSTALL ON OTHER DEVICE</div>
            <div class="m-title">Send to Any<br>Browser via QR</div>
            <div class="m-sub" style="color:rgba(236,253,245,0.9);">Share files two-way with any iPhone, PC, Mac or Smart TV browser.</div>
          </div>
          {android_shell("theme-light", "Nearby", "Visible as Swift Falcon", "nearby", p3_body, modal_html=p3_modal)}
        </div>
        """
    )
    render_html_to_png(p3_html, RAW_DIR / "p3.png", 1080, 1920, PLAY_DIR / "phone_03_browser_qr.png", strip_alpha=True)

    # Phone 04: Stream Videos & Music Live (Dark Theme Showcase!)
    p4_mini = f"""
    <div style="background:var(--s);border-top:1.8px solid var(--line);padding:16px 28px;display:flex;align-items:center;gap:18px;flex:none;">
      <div class="m-ico" style="width:62px;height:62px;">{ic("music", 30)}</div>
      <div class="m-meta">
        <b style="font-size:24px;">Midnight Horizon.mp3</b>
        <small style="font-size:20px;">Streaming from Navin’s PC · 01:42 / 03:56</small>
      </div>
      <div class="m-btn pri sm" style="padding:12px 20px;">{ic("pause", 22)} Pause</div>
    </div>
    """
    p4_body = f"""
    <div style="display:flex;justify-content:space-between;align-items:center;">
      <b style="font-size:28px;">Navin’s PC</b>
      <div class="m-btn sm">{ic("lock", 20)} Lock</div>
    </div>
    <div style="display:flex;gap:12px;">
      <span style="padding:10px 22px;border-radius:99px;background:var(--ink);color:var(--bg);font-size:22px;font-weight:600;">All</span>
      <span style="padding:10px 22px;border-radius:99px;border:1.5px solid var(--line);background:var(--s);font-size:22px;">Video</span>
      <span style="padding:10px 22px;border-radius:99px;border:1.5px solid var(--line);background:var(--s);font-size:22px;">Music</span>
      <span style="padding:10px 22px;border-radius:99px;border:1.5px solid var(--line);background:var(--s);font-size:22px;">Photos</span>
    </div>
    <div style="font-size:22px;font-weight:600;color:var(--mut);">Media stream (3)</div>
    <div class="m-row">
      <div class="m-ico ok">{ic("film", 32)}</div>
      <div class="m-meta"><b>Coastline_4K.mkv</b><small>MKV · 310 MB · Seekable HD</small></div>
      <div style="color:var(--ac);padding:8px;">{ic("play", 30)}</div>
      <div style="color:var(--mut);padding:8px;">{ic("external", 26)}</div>
    </div>
    <div class="m-row sel">
      <div class="m-ico">{ic("music", 32)}</div>
      <div class="m-meta"><b>Midnight Horizon.mp3</b><small>MP3 · 8.7 MB · Playing live</small></div>
      <div style="color:var(--ac);padding:8px;">{ic("pause", 30)}</div>
      <div style="color:var(--mut);padding:8px;">{ic("external", 26)}</div>
    </div>
    <div class="m-row">
      <div class="m-ico ok">{ic("film", 32)}</div>
      <div class="m-meta"><b>Keynote_demo.mp4</b><small>MP4 · 142 MB · 1080p60</small></div>
      <div style="color:var(--ac);padding:8px;">{ic("play", 30)}</div>
      <div style="color:var(--mut);padding:8px;">{ic("external", 26)}</div>
    </div>
    <div class="m-card" style="padding:22px 24px;">
      <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:14px;">
        <div>
          <b style="font-size:26px;">Video Stream Player</b>
          <small style="display:block;font-size:20px;color:var(--mut);margin-top:2px;">Coastline_4K.mkv · Instant HTTP 206 seeking</small>
        </div>
        <span style="padding:6px 14px;border-radius:99px;background:var(--oks);color:var(--ok);font-size:19px;font-weight:700;">4K HD</span>
      </div>
      <div style="height:210px;border-radius:20px;background:radial-gradient(circle at 72% 28%, rgba(76,211,155,0.35), transparent 52%), linear-gradient(135deg,#182347 0%, #0E1726 100%);display:flex;flex-direction:column;justify-content:space-between;padding:18px;border:1.5px solid var(--line);">
        <div style="display:flex;justify-content:space-between;align-items:center;">
          <span style="background:rgba(0,0,0,0.45);padding:6px 12px;border-radius:10px;font-size:19px;font-weight:600;color:#fff;">Streaming from Navin’s PC</span>
          <span style="background:rgba(127,148,255,0.22);padding:6px 12px;border-radius:10px;font-size:18px;font-weight:700;color:#A5B4FC;">No buffer</span>
        </div>
        <div style="width:74px;height:74px;border-radius:50%;background:rgba(127,148,255,0.92);color:#0A0F1E;display:grid;place-items:center;margin:0 auto;box-shadow:0 10px 28px rgba(0,0,0,0.4);">{ic("play", 34)}</div>
        <div>
          <div style="height:8px;border-radius:4px;background:rgba(255,255,255,0.18);overflow:hidden;margin-bottom:6px;"><div style="width:52%;height:100%;background:#7F94FF;border-radius:4px;"></div></div>
          <div style="display:flex;justify-content:space-between;font-size:18px;color:rgba(255,255,255,0.8);"><span>14:22</span><span>27:40</span></div>
        </div>
      </div>
      <div style="display:flex;gap:12px;margin-top:16px;">
        <div class="m-btn" style="flex:1;">{ic("external", 22)} Open in VLC</div>
        <div class="m-btn pri" style="flex:1;">{ic("play", 22)} Stream Now</div>
      </div>
    </div>
    """
    p4_html = wrap_doc(
        f"""
        <div class="canvas-mobile" style="background:radial-gradient(circle at 80% 30%, rgba(127,148,255,0.20), transparent 45%), linear-gradient(165deg, #090E17 0%, #121C33 100%); color:#FFFFFF;">
          <div class="m-header">
            <div class="eyebrow" style="background:rgba(127,148,255,0.18);border:1.5px solid rgba(127,148,255,0.45);color:#A5B4FC;">INSTANT SEEKABLE STREAMING</div>
            <div class="m-title">Stream Videos<br>&amp; Music Live</div>
            <div class="m-sub" style="color:rgba(232,237,244,0.85);">Watch 4K movies &amp; play audio over Wi-Fi without waiting to download.</div>
          </div>
          {android_shell("theme-dark", "Browse", "Open files & media on nearby devices", "browse", p4_body, mini_player_html=p4_mini)}
        </div>
        """
    )
    render_html_to_png(p4_html, RAW_DIR / "p4.png", 1080, 1920, PLAY_DIR / "phone_04_stream_media.png", strip_alpha=True)

    # Phone 05: Browse Folders with PIN Lock + Camera Photos Privacy
    p5_body = f"""
    <div class="m-card">
      <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:14px;">
        <div><b style="font-size:27px;">Share this device</b><small style="display:block;font-size:21px;color:var(--mut);">Files &amp; media, protected by a PIN</small></div>
        <div class="w-switch" style="transform:scale(1.25);"></div>
      </div>
      <div style="display:flex;justify-content:space-between;align-items:center;padding:12px 0;border-top:1.5px solid var(--line);border-bottom:1.5px solid var(--line);">
        <span style="font-size:22px;color:var(--mut);">PIN to unlock</span>
        <span style="font-size:34px;font-weight:800;letter-spacing:0.25em;color:var(--ac);">4829</span>
      </div>
      <div style="display:flex;justify-content:space-between;align-items:center;margin-top:14px;">
        <div><b style="font-size:23px;">Camera photos privacy</b><small style="display:block;font-size:20px;color:var(--ok);font-weight:600;">Limited to Last 7 days</small></div>
        <div class="m-btn sm">Change</div>
      </div>
    </div>

    <div style="display:flex;justify-content:space-between;align-items:center;">
      <b style="font-size:25px;">Root › DCIM › Camera</b>
      <span style="font-size:21px;color:var(--ac);font-weight:600;">Today · Photos</span>
    </div>

    <div class="m-row">
      <div class="m-ico" style="background:linear-gradient(135deg,#3B82F6,#10B981);color:#fff;">{ic("image", 32)}</div>
      <div class="m-meta"><b>PXL_101422_Sunset.jpg</b><small>4.9 MB · Today</small></div>
      <div style="color:var(--ac);">{ic("down", 30)}</div>
    </div>
    <div class="m-row">
      <div class="m-ico" style="background:linear-gradient(135deg,#F59E0B,#EF4444);color:#fff;">{ic("image", 32)}</div>
      <div class="m-meta"><b>Studio_Shot_084.jpg</b><small>6.2 MB · Today</small></div>
      <div style="color:var(--ac);">{ic("down", 30)}</div>
    </div>
    <div class="m-row">
      <div class="m-ico">{ic("file", 32)}</div>
      <div class="m-meta"><b>Trip_itinerary.pdf</b><small>2.1 MB · 3 days ago</small></div>
      <div style="color:var(--ac);">{ic("down", 30)}</div>
    </div>
    """
    p5_html = wrap_doc(
        f"""
        <div class="canvas-mobile" style="background:linear-gradient(170deg, #EEF2F6 0%, #DBE4FF 100%); color:#0E1726;">
          <div class="m-header">
            <div class="eyebrow" style="background:#FFFFFF;border:1.5px solid #C5D1F8;color:#2540E8;">PIN-PROTECTED LOCAL DRIVE</div>
            <div class="m-title">Browse Folders<br>Safely with PIN</div>
            <div class="m-sub" style="color:#46556B;">Search, filter by date &amp; file type, and limit shared camera photos.</div>
          </div>
          {android_shell("theme-light", "Browse", "Open files and media on nearby devices", "browse", p5_body)}
          <div class="floating-badge" style="right:54px;top:362px;background:#0E1726;color:#FFFFFF;padding:13px 22px;display:flex;align-items:center;gap:10px;font-size:21px;font-weight:700;">
            {ic("lock", 22, 2.2)} 4-Digit PIN Security
          </div>
        </div>
        """
    )
    render_html_to_png(p5_html, RAW_DIR / "p5.png", 1080, 1920, PLAY_DIR / "phone_05_browse_pin.png", strip_alpha=True)

    # Phone 06: No Wi-Fi? Hotspot + Activity History
    p6_modal = f"""
    <div style="position:absolute;left:0;right:0;bottom:0;background:var(--s);border-radius:42px 42px 0 0;
      padding:36px 34px 42px;border-top:2px solid var(--line);box-shadow:0 -22px 60px rgba(10,15,30,0.28);z-index:20;">
      <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:22px;">
        <b style="font-size:32px;">No Wi-Fi? Use a hotspot</b>
        <div style="width:52px;height:52px;border-radius:50%;background:var(--s2);display:grid;place-items:center;">{ic("x", 26)}</div>
      </div>
      <div style="display:flex;flex-direction:column;gap:14px;">
        <div class="m-row"><div class="m-ico" style="font-size:26px;font-weight:800;">1</div><div class="m-meta"><b>Turn on the hotspot on one device.</b></div></div>
        <div class="m-row"><div class="m-ico" style="font-size:26px;font-weight:800;">2</div><div class="m-meta"><b>Connect the other device to it.</b></div></div>
        <div class="m-row"><div class="m-ico" style="font-size:26px;font-weight:800;">3</div><div class="m-meta"><b>Open SpeedShare on both devices.</b><small>They find each other automatically.</small></div></div>
      </div>
      <p style="font-size:22px;color:var(--ok);font-weight:600;margin:18px 0 20px;">Hotspot transfers don’t use mobile data.</p>
      <div class="m-btn pri" style="width:100%;padding:20px;font-size:25px;">Open hotspot settings</div>
    </div>
    """
    p6_body = f"""
    <div style="background:var(--s2);border-radius:18px;padding:7px;display:grid;grid-template-columns:1fr 1fr 1fr;gap:6px;text-align:center;font-size:22px;font-weight:600;">
      <div style="background:var(--s);color:var(--ink);padding:12px;border-radius:14px;">All</div>
      <div style="color:var(--mut);padding:12px;">Sent</div>
      <div style="color:var(--mut);padding:12px;">Received</div>
    </div>
    <div class="m-row">
      <div class="m-ico ok">{ic("down", 32)}</div>
      <div class="m-meta"><b>Build_v2.apk</b><small>From Navin’s PC · 2 min ago</small></div>
      <span style="font-size:21px;color:var(--mut);">42.6 MB</span>
    </div>
    <div class="m-row">
      <div class="m-ico ok">{ic("down", 32)}</div>
      <div class="m-meta"><b>UI_mockups.zip</b><small>From MacBook Air · 18 min ago</small></div>
      <span style="font-size:21px;color:var(--mut);">118 MB</span>
    </div>
    """
    p6_html = wrap_doc(
        f"""
        <div class="canvas-mobile" style="background:linear-gradient(165deg, #1B2FB8 0%, #2540E8 100%); color:#FFFFFF;">
          <div class="m-header">
            <div class="eyebrow" style="background:rgba(255,255,255,0.16);border:1.5px solid rgba(255,255,255,0.3);color:#E1E7FF;">WORKS ANYWHERE OFF-GRID</div>
            <div class="m-title">No Wi-Fi?<br>Use Hotspot</div>
            <div class="m-sub" style="color:rgba(255,255,255,0.9);">Transfer anywhere using a phone hotspot plus full Sent &amp; Received history.</div>
          </div>
          {android_shell("theme-light", "Activity", "Everything you’ve sent and received", "activity", p6_body, modal_html=p6_modal)}
        </div>
        """
    )
    render_html_to_png(p6_html, RAW_DIR / "p6.png", 1080, 1920, PLAY_DIR / "phone_06_hotspot_activity.png", strip_alpha=True)

    # Phone 07: Clean, Private, Light & Dark Themes
    p7_body = f"""
    <div class="m-card" style="padding:10px 26px;">
      <div style="display:flex;justify-content:space-between;align-items:center;padding:20px 0;border-bottom:1.5px solid var(--line);">
        <div><b style="font-size:25px;">Device name</b><small style="display:block;font-size:20px;color:var(--mut);">How others see you</small></div>
        <span style="background:var(--bg);border:1.5px solid var(--line);padding:10px 18px;border-radius:14px;font-size:22px;font-weight:600;">Swift Falcon</span>
      </div>
      <div style="display:flex;justify-content:space-between;align-items:center;padding:20px 0;border-bottom:1.5px solid var(--line);">
        <div><b style="font-size:25px;">Receive files</b><small style="display:block;font-size:20px;color:var(--mut);">Stay visible so others can send</small></div>
        <div class="w-switch" style="transform:scale(1.25);"></div>
      </div>
      <div style="display:flex;justify-content:space-between;align-items:center;padding:20px 0;border-bottom:1.5px solid var(--line);">
        <div><b style="font-size:25px;">Dark theme</b><small style="display:block;font-size:20px;color:var(--mut);">Light &amp; Dark Material 3 UI</small></div>
        <div class="w-switch" style="transform:scale(1.25);"></div>
      </div>
      <div style="display:flex;justify-content:space-between;align-items:center;padding:20px 0;border-bottom:1.5px solid var(--line);">
        <div><b style="font-size:25px;">Save to</b><small style="display:block;font-size:20px;color:var(--mut);">Downloads/speedshare</small></div>
        <div class="m-btn sm">Change</div>
      </div>
      <div style="display:flex;justify-content:space-between;align-items:center;padding:20px 0;">
        <div><b style="font-size:25px;">Battery</b><small style="display:block;font-size:20px;color:var(--mut);">Keep transfers alive on lock</small></div>
        <span style="font-size:22px;font-weight:700;color:var(--ok);">Unrestricted</span>
      </div>
    </div>
    <div class="m-card ok" style="display:flex;align-items:center;gap:18px;">
      <div class="m-ico ok">{ic("shield", 34)}</div>
      <div class="m-meta"><b>100% Local &amp; Private</b><small>Zero cloud servers · Zero accounts · Zero tracking</small></div>
    </div>
    """
    p7_html = wrap_doc(
        f"""
        <div class="canvas-mobile" style="background:linear-gradient(165deg, #0D131B 0%, #1B2538 100%); color:#FFFFFF;">
          <div class="m-header">
            <div class="eyebrow" style="background:rgba(76,211,155,0.16);border:1.5px solid rgba(76,211,155,0.4);color:#4CD39B;">ZERO CLOUD · ZERO TRACKING</div>
            <div class="m-title">Simple, Private<br>&amp; Custom</div>
            <div class="m-sub" style="color:rgba(232,237,244,0.85);">Dark &amp; Light themes, custom folders &amp; uninterrupted background transfers.</div>
          </div>
          {android_shell("theme-dark", "Settings", "This device", "settings", p7_body, is_settings=True)}
        </div>
        """
    )
    render_html_to_png(p7_html, RAW_DIR / "p7.png", 1080, 1920, PLAY_DIR / "phone_07_themes_privacy.png", strip_alpha=True)

    # -------------------------------------------------------------------------
    # 4. MICROSOFT STORE DESKTOP SCREENSHOTS (1920x1080)
    # -------------------------------------------------------------------------

    # Desktop 01: Hero PC <-> Phone Bridge
    d1_win_content = f"""
    <div style="display:flex;flex-direction:column;gap:16px;">
      <div style="position:relative;width:380px;height:380px;margin:0 auto;">
        <div class="r-ring" style="width:94%;height:94%;"></div>
        <div class="r-ring" style="width:66%;height:66%;"></div>
        <div class="r-ring" style="width:38%;height:38%;"></div>
        <div class="r-ping"></div>
        <div class="r-you" style="width:20px;height:20px;"></div>
        <div class="r-node sel" style="width:58px;height:58px;left:76%;top:28%;">{ic("phone", 24)}<span style="font-size:15px;">Pixel 9 Pro</span></div>
        <div class="r-node" style="width:58px;height:58px;left:22%;top:72%;">{ic("tablet", 24)}<span style="font-size:15px;">iPad Air</span></div>
        <div class="r-node" style="width:58px;height:58px;left:80%;top:70%;">{ic("laptop", 24)}<span style="font-size:15px;">MacBook Air</span></div>
      </div>
      <div class="w-row" style="margin-top:auto;">
        <div class="w-ico ok">{ic("nearby", 22)}</div>
        <div class="w-meta"><b>Wi-Fi connected</b><small>192.168.1.105 · port 8080</small></div>
        <div class="w-btn sm">No Wi-Fi?</div>
      </div>
    </div>
    <div style="display:flex;flex-direction:column;gap:12px;">
      <div class="w-card">
        <div style="display:flex;justify-content:space-between;align-items:center;">
          <b>Sending to Pixel 9 Pro</b><b style="color:var(--ac);">74%</b>
        </div>
        <div class="w-track"><i style="width:74%;"></i></div>
        <div style="display:flex;justify-content:space-between;font-size:14px;color:var(--mut);">
          <span>Vacation_4K.mp4 · 1 of 3</span><span style="color:var(--ok);font-weight:700;">64 MB/s · 3s left</span>
        </div>
      </div>
      <div style="font-size:14px;font-weight:700;color:var(--mut);margin-top:4px;">Devices nearby</div>
      <div class="w-row sel">
        <div class="w-ico">{ic("phone", 20)}</div>
        <div class="w-meta"><b>Pixel 9 Pro</b><small>Android 15 · 192.168.1.58</small></div>
        <span style="color:var(--ac);font-weight:700;font-size:15px;">Sending</span>
      </div>
      <div class="w-row">
        <div class="w-ico">{ic("tablet", 20)}</div>
        <div class="w-meta"><b>iPad Air</b><small>iPadOS · 192.168.1.63</small></div>
      </div>
      <div class="w-row">
        <div class="w-ico">{ic("laptop", 20)}</div>
        <div class="w-meta"><b>MacBook Air</b><small>macOS · 192.168.1.77</small></div>
      </div>
      <div class="w-card" style="display:flex;justify-content:space-between;align-items:center;">
        <div><b style="font-size:15px;">Send to any browser</b><small style="display:block;font-size:13px;color:var(--mut);">No app needed on other device</small></div>
        <div class="w-switch off"></div>
      </div>
    </div>
    """
    d1_html = wrap_doc(
        f"""
        <div class="canvas-desktop" style="background:radial-gradient(circle at 82% 28%, rgba(76,211,155,0.22), transparent 46%), linear-gradient(155deg, #091124 0%, #142264 58%, #2137B5 100%); color:#FFFFFF;">
          <div class="d-header">
            <div>
              <div class="d-eyebrow" style="background:rgba(76,211,155,0.18);border:1px solid rgba(76,211,155,0.45);color:#7AF0BD;">PC ↔ PHONE WI-FI TRANSFER</div>
              <div class="d-title">Send Files Between PC &amp; Phone</div>
              <div class="d-sub" style="color:rgba(232,237,244,0.88);">No USB cables, no cloud limits, and zero internet—works over Wi-Fi or hotspot.</div>
            </div>
            <div class="d-pills">
              <span class="pill-badge" style="background:rgba(255,255,255,0.12);border:1px solid rgba(255,255,255,0.22);">Windows · Android · iOS · Mac</span>
              <span class="pill-badge" style="background:#0E7F5A;">0 MB Internet</span>
            </div>
          </div>
          <div class="win-stage" style="padding-right:330px;">
            {win_shell("theme-light", "nearby", "Nearby", "Visible as Navin’s PC", d1_win_content, cols="1fr 370px")}
          </div>

          <!-- Floating Companion Phone on Right -->
          <div style="position:absolute;right:68px;bottom:62px;width:330px;border-radius:42px;background:linear-gradient(145deg,#1E2533,#090D16);padding:11px;box-shadow:0 34px 80px rgba(0,0,0,0.52);border:1.5px solid rgba(255,255,255,0.18);z-index:6;">
            <div class="theme-light" style="background:var(--bg);color:var(--ink);border-radius:32px;padding:18px;display:flex;flex-direction:column;gap:14px;">
              <div style="display:flex;justify-content:space-between;font-size:14px;font-weight:700;"><span>10:24</span><span>Wi-Fi · 92%</span></div>
              <div style="font-size:24px;font-weight:700;letter-spacing:-0.02em;">Nearby</div>
              <div style="background:var(--oks);border:1.5px solid var(--ok);border-radius:16px;padding:14px;">
                <div style="display:flex;justify-content:space-between;font-size:15px;font-weight:700;"><span>Receiving from Navin’s PC</span><span>74%</span></div>
                <div class="w-track"><i class="ok" style="width:74%;"></i></div>
                <div style="display:flex;justify-content:space-between;font-size:13px;color:var(--mut);"><span>Vacation_4K.mp4</span><span>64 MB/s</span></div>
              </div>
              <div style="background:var(--s);border:1px solid var(--line);border-radius:14px;padding:12px;display:flex;align-items:center;gap:10px;">
                <div class="w-ico ok" style="width:36px;height:36px;">{ic("check", 18)}</div>
                <div><b style="font-size:14px;display:block;">Original 4K Quality</b><small style="font-size:12px;color:var(--mut);">Saved to Downloads/speedshare</small></div>
              </div>
            </div>
          </div>
        </div>
        """
    )
    render_html_to_png(d1_html, RAW_DIR / "d1.png", 1920, 1080, MS_DIR / "desktop_01_hero_pc_phone.png", strip_alpha=False)

    # Desktop 02: Drag & Drop + Batch Speed
    d2_overlay = f"""
    <div style="position:absolute;inset:46px 0 0 256px;background:rgba(238,242,246,0.90);padding:34px;display:grid;place-items:center;z-index:10;">
      <div style="width:100%;height:100%;border:3px dashed #2540E8;border-radius:24px;background:rgba(225,231,255,0.88);display:flex;flex-direction:column;align-items:center;justify-content:center;gap:14px;text-align:center;">
        <div style="width:92px;height:92px;border-radius:26px;background:#2540E8;color:#fff;display:grid;place-items:center;box-shadow:0 16px 36px rgba(37,64,232,0.3);">{ic("upload", 44, 2.2)}</div>
        <div style="font-size:34px;font-weight:800;color:#0E1726;letter-spacing:-0.02em;">Drop to add files</div>
        <div style="font-size:20px;color:#2540E8;font-weight:600;">Then click Pixel 9 Pro, MacBook Air, or iPad to send at full Wi-Fi speed</div>
        <div style="display:flex;gap:14px;margin-top:16px;">
          <div style="background:#FFFFFF;border:1.5px solid #C5D1F8;border-radius:14px;padding:12px 18px;display:flex;align-items:center;gap:10px;box-shadow:0 10px 26px rgba(14,23,38,0.08);">
            <span style="color:#2540E8;">{ic("film", 22)}</span><b style="font-size:16px;color:#0E1726;">Coastline_4K.mkv</b><small style="color:#566478;">310 MB</small>
          </div>
          <div style="background:#FFFFFF;border:1.5px solid #C5D1F8;border-radius:14px;padding:12px 18px;display:flex;align-items:center;gap:10px;box-shadow:0 10px 26px rgba(14,23,38,0.08);">
            <span style="color:#0E7F5A;">{ic("file", 22)}</span><b style="font-size:16px;color:#0E1726;">Project_Assets.zip</b><small style="color:#566478;">148 MB</small>
          </div>
          <div style="background:#FFFFFF;border:1.5px solid #C5D1F8;border-radius:14px;padding:12px 18px;display:flex;align-items:center;gap:10px;box-shadow:0 10px 26px rgba(14,23,38,0.08);">
            <span style="color:#2540E8;">{ic("image", 22)}</span><b style="font-size:16px;color:#0E1726;">Photos_RAW (24)</b><small style="color:#566478;">182 MB</small>
          </div>
        </div>
      </div>
    </div>
    """
    d2_html = wrap_doc(
        f"""
        <div class="canvas-desktop" style="background:linear-gradient(165deg, #E8EEFF 0%, #D5E0FF 100%); color:#0E1726;">
          <div class="d-header">
            <div>
              <div class="d-eyebrow" style="background:#FFFFFF;border:1px solid #C5D1F8;color:#2540E8;">BUILT FOR WINDOWS DESKTOP</div>
              <div class="d-title">Drag, Drop &amp; Send in Seconds</div>
              <div class="d-sub" style="color:#46556B;">Drop photos, 4K videos, ZIPs or APKs anywhere in SpeedShare and send with zero compression.</div>
            </div>
            <div class="d-pills">
              <span class="pill-badge" style="background:#FFFFFF;border:1px solid #C5D1F8;">Multi-Gigabyte Support</span>
              <span class="pill-badge" style="background:#2540E8;color:#FFFFFF;">Up to 10× Faster than Bluetooth</span>
            </div>
          </div>
          <div class="win-stage">
            {win_shell("theme-light", "nearby", "Nearby", "Visible as Navin’s PC", d1_win_content, cols="1fr 370px", overlay_html=d2_overlay)}
          </div>
        </div>
        """
    )
    render_html_to_png(d2_html, RAW_DIR / "d2.png", 1920, 1080, MS_DIR / "desktop_02_drag_drop_send.png", strip_alpha=False)

    # Desktop 03: Browser QR Sharing
    d3_overlay = f"""
    <div style="position:absolute;inset:46px 0 0 0;background:rgba(10,15,30,0.48);display:flex;align-items:center;justify-content:center;gap:34px;padding:34px;z-index:10;">
      <div style="width:460px;background:#FFFFFF;color:#0E1726;border-radius:24px;padding:28px;border:1.5px solid #D5DDE7;box-shadow:0 30px 70px rgba(0,0,0,0.35);">
        <div style="display:flex;justify-content:space-between;align-items:flex-start;margin-bottom:16px;">
          <div><b style="font-size:21px;display:block;">Open in a browser</b><small style="color:#566478;font-size:14px;">Send or download files with no app installed</small></div>
          <span style="width:32px;height:32px;border-radius:50%;background:#E3E9F0;display:grid;place-items:center;">{ic("x", 16)}</span>
        </div>
        <div style="width:196px;height:196px;margin:0 auto 16px;background:#fff;border-radius:16px;padding:14px;border:1.5px solid #D5DDE7;display:grid;place-items:center;">
          {make_qr_svg(166, "#0E1726")}
        </div>
        <div style="background:#E3E9F0;border-radius:12px;padding:10px 14px;display:flex;justify-content:space-between;align-items:center;font-weight:700;font-size:15px;margin-bottom:14px;">
          <span>http://192.168.1.105:8085</span>
          <span class="w-btn sm pri">{ic("copy", 14)} Copy</span>
        </div>
        <div style="display:flex;gap:8px;flex-wrap:wrap;margin-bottom:10px;">
          <span class="w-chip on">iOS</span><span class="w-chip">Android</span><span class="w-chip">Windows</span><span class="w-chip">macOS</span>
        </div>
        <small style="color:#566478;font-size:14px;line-height:1.4;display:block;">Open Safari or Chrome on any phone, scan the code, and transfer files both ways offline.</small>
      </div>

      <!-- Companion Browser Card -->
      <div style="width:360px;background:#0F111A;color:#F0F3FA;border-radius:24px;padding:22px;border:1.5px solid rgba(255,255,255,0.16);box-shadow:0 30px 70px rgba(0,0,0,0.45);">
        <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:14px;">
          <span style="font-size:14px;font-weight:700;color:#7F94FF;">Safari / Chrome · Web Portal</span>
          <span style="font-size:12px;background:rgba(76,211,155,0.2);color:#4CD39B;padding:3px 10px;border-radius:99px;font-weight:700;">Two-Way</span>
        </div>
        <div style="background:rgba(255,255,255,0.06);border:1px solid rgba(255,255,255,0.1);border-radius:14px;padding:14px;margin-bottom:12px;">
          <div style="font-size:15px;font-weight:700;margin-bottom:8px;">Ready to download (3 files)</div>
          <div style="display:flex;justify-content:space-between;font-size:13px;color:#93A1B5;padding:6px 0;border-bottom:1px solid rgba(255,255,255,0.08);"><span>Vacation_4K.mp4</span><span style="color:#4CD39B;font-weight:700;">Download</span></div>
          <div style="display:flex;justify-content:space-between;font-size:13px;color:#93A1B5;padding:6px 0;"><span>Pitch_deck.pdf</span><span style="color:#4CD39B;font-weight:700;">Download</span></div>
        </div>
        <div style="background:#2540E8;border-radius:12px;padding:12px;text-align:center;font-weight:700;font-size:15px;">Upload Files Back to PC</div>
      </div>
    </div>
    """
    d3_html = wrap_doc(
        f"""
        <div class="canvas-desktop" style="background:radial-gradient(circle at 18% 30%, rgba(76,211,155,0.28), transparent 46%), linear-gradient(155deg, #052E24 0%, #0A5A42 58%, #0E7F5A 100%); color:#FFFFFF;">
          <div class="d-header">
            <div>
              <div class="d-eyebrow" style="background:rgba(255,255,255,0.16);border:1px solid rgba(255,255,255,0.28);color:#D1FAE5;">ZERO APP NEEDED ON PHONE</div>
              <div class="d-title">Share with Any Phone via QR</div>
              <div class="d-sub" style="color:rgba(236,253,245,0.9);">Scan the QR code in Safari or Chrome to download from your PC or upload files back.</div>
            </div>
            <div class="d-pills">
              <span class="pill-badge" style="background:rgba(255,255,255,0.16);border:1px solid rgba(255,255,255,0.28);">Works on iPhone, Android &amp; TV</span>
            </div>
          </div>
          <div class="win-stage">
            {win_shell("theme-light", "nearby", "Nearby", "Visible as Navin’s PC", d1_win_content, cols="1fr 370px", overlay_html=d3_overlay)}
          </div>
        </div>
        """
    )
    render_html_to_png(d3_html, RAW_DIR / "d3.png", 1920, 1080, MS_DIR / "desktop_03_browser_qr.png", strip_alpha=False)

    # Desktop 04: Stream 4K Videos & Music Live (Dark Mode!)
    d4_mini = f"""
    <div style="background:var(--s);border-top:1px solid var(--line);padding:12px 34px;display:flex;align-items:center;gap:14px;flex:none;">
      <div class="w-ico">{ic("music", 20)}</div>
      <div class="w-meta"><b>Midnight Horizon.mp3</b><small>Streaming from Pixel 9 Pro · 01:42 / 03:56</small></div>
      <div style="width:260px;height:6px;background:var(--s2);border-radius:3px;overflow:hidden;"><div style="width:44%;height:100%;background:var(--ac);"></div></div>
      <div class="w-btn pri sm">{ic("pause", 16)} Pause</div>
      <span style="color:var(--mut);padding:6px;">{ic("x", 18)}</span>
    </div>
    """
    d4_left = f"""
    <div style="display:flex;flex-direction:column;gap:11px;min-width:0;">
      <div style="display:flex;justify-content:space-between;align-items:center;">
        <b style="font-size:20px;">Pixel 9 Pro</b>
        <div class="w-btn sm">{ic("lock", 15)} Lock</div>
      </div>
      <div style="display:flex;gap:8px;">
        <span class="w-chip on">All</span><span class="w-chip">Video</span><span class="w-chip">Music</span><span class="w-chip">Photos</span>
      </div>
      <div style="font-size:14px;font-weight:600;color:var(--mut);margin-top:4px;">Media stream (4)</div>
      <div class="w-row">
        <div class="w-ico ok">{ic("film", 20)}</div>
        <div class="w-meta"><b>Coastline_4K.mkv</b><small>MKV · 310 MB · Instant Seekable Stream</small></div>
        <span style="color:var(--ac);">{ic("play", 20)}</span>
        <span style="color:var(--mut);">{ic("external", 18)}</span>
      </div>
      <div class="w-row sel">
        <div class="w-ico">{ic("music", 20)}</div>
        <div class="w-meta"><b>Midnight Horizon.mp3</b><small>MP3 · 8.7 MB · Playing now</small></div>
        <span style="color:var(--ac);">{ic("pause", 20)}</span>
        <span style="color:var(--mut);">{ic("external", 18)}</span>
      </div>
      <div class="w-row">
        <div class="w-ico ok">{ic("film", 20)}</div>
        <div class="w-meta"><b>Keynote_demo.mp4</b><small>MP4 · 142 MB · 1080p60</small></div>
        <span style="color:var(--ac);">{ic("play", 20)}</span>
        <span style="color:var(--mut);">{ic("external", 18)}</span>
      </div>
      <div class="w-row">
        <div class="w-ico">{ic("music", 20)}</div>
        <div class="w-meta"><b>Podcast_Episode_14.wav</b><small>WAV · 68 MB · Lossless Audio</small></div>
        <span style="color:var(--ac);">{ic("play", 20)}</span>
        <span style="color:var(--mut);">{ic("external", 18)}</span>
      </div>
    </div>
    """
    d4_right = f"""
    <div style="display:flex;flex-direction:column;gap:14px;">
      <div class="w-card">
        <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:12px;">
          <b style="font-size:18px;">Now playing</b>
          <span style="font-size:13px;color:var(--ok);font-weight:700;">Zero Download Wait</span>
        </div>
        <div style="height:120px;border-radius:14px;background:linear-gradient(135deg,#1D2646,#12332A);display:grid;place-items:center;color:var(--ac);margin-bottom:14px;">
          {ic("film", 46, 1.7)}
        </div>
        <b style="font-size:16px;display:block;">Coastline_4K.mkv</b>
        <small style="color:var(--mut);font-size:13px;">Streaming from Pixel 9 Pro · 310 MB</small>
        <div class="w-track"><i style="width:52%;"></i></div>
        <div style="display:flex;justify-content:space-between;font-size:12px;color:var(--mut);margin-bottom:14px;">
          <span>14:22</span><span>27:40</span>
        </div>
        <div style="display:flex;gap:10px;">
          <div class="w-btn" style="flex:1;">{ic("external", 17)} Open in VLC</div>
          <div class="w-btn pri" style="flex:1;">{ic("play", 17)} Play Stream</div>
        </div>
      </div>
    </div>
    """
    d4_html = wrap_doc(
        f"""
        <div class="canvas-desktop" style="background:radial-gradient(circle at 80% 30%, rgba(127,148,255,0.20), transparent 46%), linear-gradient(155deg, #080D16 0%, #131D36 100%); color:#FFFFFF;">
          <div class="d-header">
            <div>
              <div class="d-eyebrow" style="background:rgba(127,148,255,0.18);border:1px solid rgba(127,148,255,0.45);color:#A5B4FC;">INSTANT HTTP RANGE STREAMING</div>
              <div class="d-title">Stream 4K Videos &amp; Music Live</div>
              <div class="d-sub" style="color:rgba(232,237,244,0.85);">Play movies and songs directly from your phone on your PC—plus one-click Open in VLC.</div>
            </div>
            <div class="d-pills">
              <span class="pill-badge" style="background:rgba(255,255,255,0.10);border:1px solid rgba(255,255,255,0.2);">Seekable Playback</span>
              <span class="pill-badge" style="background:rgba(76,211,155,0.18);color:#4CD39B;border:1px solid rgba(76,211,155,0.4);">VLC &amp; M3U Ready</span>
            </div>
          </div>
          <div class="win-stage">
            {win_shell("theme-dark", "browse", "Browse", "Open files and media on nearby devices", d4_left + d4_right, cols="1fr 390px", mini_player_html=d4_mini)}
          </div>
        </div>
        """
    )
    render_html_to_png(d4_html, RAW_DIR / "d4.png", 1920, 1080, MS_DIR / "desktop_04_stream_media.png", strip_alpha=False)

    # Desktop 05: Browse Phone Folders Safely with PIN
    d5_left = f"""
    <div style="display:flex;flex-direction:column;gap:11px;min-width:0;">
      <div style="display:flex;justify-content:space-between;align-items:center;">
        <div><b style="font-size:20px;">Pixel 9 Pro</b> <span style="color:var(--mut);font-size:15px;margin-left:10px;">Root › DCIM › Camera</span></div>
        <div class="w-btn sm">{ic("lock", 15)} Lock</div>
      </div>
      <div style="background:var(--s);border:1.2px solid var(--line);border-radius:12px;padding:10px 14px;display:flex;align-items:center;gap:10px;color:var(--mut);font-size:15px;">
        {ic("search", 18)} <span>Search files and media…</span>
      </div>
      <div style="display:flex;gap:8px;flex-wrap:wrap;">
        <span class="w-chip">Any time</span><span class="w-chip on">Last 7 days</span><span class="w-chip">Today</span>
        <span style="width:1px;background:var(--line);margin:0 4px;"></span>
        <span class="w-chip on">All</span><span class="w-chip">Photos</span><span class="w-chip">Video</span><span class="w-chip">Files</span>
      </div>
      <div class="w-row">
        <div class="w-ico" style="background:linear-gradient(135deg,#3B82F6,#10B981);color:#fff;">{ic("image", 20)}</div>
        <div class="w-meta"><b>PXL_101422_Sunset.jpg</b><small>4.9 MB · Today</small></div>
        <span style="color:var(--ac);">{ic("down", 20)}</span>
      </div>
      <div class="w-row">
        <div class="w-ico" style="background:linear-gradient(135deg,#F59E0B,#EF4444);color:#fff;">{ic("image", 20)}</div>
        <div class="w-meta"><b>Studio_Shot_084.jpg</b><small>6.2 MB · Today</small></div>
        <span style="color:var(--ac);">{ic("down", 20)}</span>
      </div>
      <div class="w-row">
        <div class="w-ico ok">{ic("film", 20)}</div>
        <div class="w-meta"><b>Beach_Drone_4K.mp4</b><small>184 MB · 2 days ago</small></div>
        <span style="color:var(--ac);">{ic("play", 19)}</span>
        <span style="color:var(--ac);">{ic("down", 20)}</span>
      </div>
      <div class="w-row">
        <div class="w-ico">{ic("file", 20)}</div>
        <div class="w-meta"><b>Trip_notes.pdf</b><small>2.1 MB · 4 days ago</small></div>
        <span style="color:var(--ok);">{ic("check", 20)}</span>
      </div>
    </div>
    """
    d5_right = f"""
    <div style="display:flex;flex-direction:column;gap:12px;">
      <div class="w-card">
        <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:12px;">
          <div><b style="font-size:17px;">Share this device</b><small style="display:block;font-size:13px;color:var(--mut);">Files &amp; media, protected by a PIN</small></div>
          <div class="w-switch"></div>
        </div>
        <div style="display:flex;justify-content:space-between;align-items:center;padding:10px 0;border-top:1px solid var(--line);border-bottom:1px solid var(--line);">
          <span style="font-size:14px;color:var(--mut);">PIN to unlock</span>
          <span style="font-size:24px;font-weight:800;letter-spacing:0.25em;color:var(--ac);">4829</span>
        </div>
        <div style="background:var(--s2);border-radius:11px;padding:9px 12px;display:flex;justify-content:space-between;align-items:center;margin:12px 0;">
          <span style="font-size:14px;font-weight:600;">http://192.168.1.105:8082</span>
          <span class="w-btn sm">{ic("qr", 14)} QR</span>
        </div>
        <div style="font-size:13px;font-weight:700;color:var(--mut);margin-bottom:8px;">Connected now</div>
        <div class="w-row" style="padding:10px 12px;">
          <div class="w-ico ok" style="width:36px;height:36px;">{ic("phone", 18)}</div>
          <div class="w-meta"><b style="font-size:14px;">Pixel 9 Pro</b><small style="font-size:12px;">Browsing Downloads · 14 requests</small></div>
        </div>
        <div style="display:flex;justify-content:space-between;align-items:center;margin-top:14px;padding-top:12px;border-top:1px solid var(--line);">
          <div><b style="font-size:14px;">Camera photos privacy</b><small style="display:block;font-size:12px;color:var(--ok);font-weight:600;">Last 7 days only</small></div>
          <span class="w-btn sm">Change</span>
        </div>
      </div>
    </div>
    """
    d5_html = wrap_doc(
        f"""
        <div class="canvas-desktop" style="background:linear-gradient(165deg, #EEF2F6 0%, #DCE4FF 100%); color:#0E1726;">
          <div class="d-header">
            <div>
              <div class="d-eyebrow" style="background:#FFFFFF;border:1px solid #C5D1F8;color:#2540E8;">PRIVATE LOCAL NETWORK ACCESS</div>
              <div class="d-title">Browse Phone Folders Safely with PIN</div>
              <div class="d-sub" style="color:#46556B;">Search files, filter by date or category, and protect shared folders with a PIN lock.</div>
            </div>
            <div class="d-pills">
              <span class="pill-badge" style="background:#0E1726;color:#FFFFFF;">{ic("lock", 18)} 4-Digit PIN Lock</span>
              <span class="pill-badge" style="background:#FFFFFF;border:1px solid #C5D1F8;">Camera Date Privacy</span>
            </div>
          </div>
          <div class="win-stage">
            {win_shell("theme-light", "browse", "Browse", "Open files and media on nearby devices", d5_left + d5_right, cols="1fr 390px")}
          </div>
        </div>
        """
    )
    render_html_to_png(d5_html, RAW_DIR / "d5.png", 1920, 1080, MS_DIR / "desktop_05_browse_pin.png", strip_alpha=False)

    # Desktop 06: Activity History + Settings & Privacy
    d6_left = f"""
    <div style="display:flex;flex-direction:column;gap:11px;min-width:0;">
      <div style="background:var(--s2);border-radius:12px;padding:4px;display:grid;grid-template-columns:1fr 1fr 1fr;gap:4px;text-align:center;font-size:15px;font-weight:600;">
        <div style="background:var(--s);color:var(--ink);padding:8px;border-radius:9px;">All</div>
        <div style="color:var(--mut);padding:8px;">Sent</div>
        <div style="color:var(--mut);padding:8px;">Received</div>
      </div>
      <div class="w-row">
        <div class="w-ico ok">{ic("down", 20)}</div>
        <div class="w-meta"><b>PXL_101422_Sunset.jpg</b><small>From Pixel 9 Pro · 2 min ago</small></div>
        <span style="font-size:14px;color:var(--mut);">4.9 MB</span>
      </div>
      <div class="w-row">
        <div class="w-ico">{ic("upload", 20)}</div>
        <div class="w-meta"><b>Project_Assets.zip</b><small>To MacBook Air · 18 min ago</small></div>
        <span style="font-size:14px;color:var(--mut);">148 MB</span>
      </div>
      <div class="w-row">
        <div class="w-ico ok">{ic("down", 20)}</div>
        <div class="w-meta"><b>Invoice_Dec.pdf</b><small>From iPad Air · 1 hr ago</small></div>
        <span style="font-size:14px;color:var(--mut);">1.8 MB</span>
      </div>
      <div class="w-row">
        <div class="w-ico">{ic("upload", 20)}</div>
        <div class="w-meta"><b>Vacation_4K.mp4</b><small>To Pixel 9 Pro · Yesterday</small></div>
        <span style="font-size:14px;color:var(--mut);">248 MB</span>
      </div>
      <div class="w-card" style="background:var(--oks);border-color:var(--ok);display:flex;align-items:center;gap:14px;margin-top:auto;">
        <div class="w-ico ok">{ic("shield", 22)}</div>
        <div class="w-meta"><b>Zero Cloud · Zero Accounts · Zero Telemetry</b><small>All transfers remain strictly on your private Wi-Fi network.</small></div>
      </div>
    </div>
    """
    d6_right = f"""
    <div style="display:flex;flex-direction:column;gap:12px;">
      <div class="w-card" style="padding:8px 18px;">
        <div style="font-size:15px;font-weight:700;padding:10px 0;border-bottom:1px solid var(--line);">Quick Settings</div>
        <div style="display:flex;justify-content:space-between;align-items:center;padding:12px 0;border-bottom:1px solid var(--line);">
          <div><b style="font-size:15px;">Device name</b><small style="display:block;font-size:13px;color:var(--mut);">Navin’s PC</small></div>
          <span class="w-btn sm">Shuffle</span>
        </div>
        <div style="display:flex;justify-content:space-between;align-items:center;padding:12px 0;border-bottom:1px solid var(--line);">
          <div><b style="font-size:15px;">Receive files</b><small style="display:block;font-size:13px;color:var(--mut);">Stay visible on Wi-Fi</small></div>
          <div class="w-switch"></div>
        </div>
        <div style="display:flex;justify-content:space-between;align-items:center;padding:12px 0;border-bottom:1px solid var(--line);">
          <div><b style="font-size:15px;">Dark theme</b><small style="display:block;font-size:13px;color:var(--mut);">Light &amp; Dark support</small></div>
          <div class="w-switch off"></div>
        </div>
        <div style="display:flex;justify-content:space-between;align-items:center;padding:12px 0;border-bottom:1px solid var(--line);">
          <div><b style="font-size:15px;">Save to</b><small style="display:block;font-size:13px;color:var(--mut);">C:\\Users\\Navin\\Downloads\\speedshare</small></div>
        </div>
        <div style="display:flex;justify-content:space-between;align-items:center;padding:12px 0;">
          <div><b style="font-size:15px;">Transfer port</b><small style="display:block;font-size:13px;color:var(--mut);">Local HTTP / UDP</small></div>
          <span style="font-weight:700;font-size:15px;">8080</span>
        </div>
      </div>
    </div>
    """
    d6_html = wrap_doc(
        f"""
        <div class="canvas-desktop" style="background:linear-gradient(160deg, #0E1726 0%, #1C2942 100%); color:#FFFFFF;">
          <div class="d-header">
            <div>
              <div class="d-eyebrow" style="background:rgba(76,211,155,0.16);border:1px solid rgba(76,211,155,0.4);color:#4CD39B;">100% PRIVATE &amp; LOCAL</div>
              <div class="d-title">Fast, Private &amp; Easy to Customize</div>
              <div class="d-sub" style="color:rgba(232,237,244,0.86);">Review Sent &amp; Received history, switch Light/Dark themes, and pick your save folder.</div>
            </div>
            <div class="d-pills">
              <span class="pill-badge" style="background:rgba(255,255,255,0.12);border:1px solid rgba(255,255,255,0.22);">No Login Needed</span>
              <span class="pill-badge" style="background:#0E7F5A;">Zero Telemetry</span>
            </div>
          </div>
          <div class="win-stage">
            {win_shell("theme-light", "activity", "Activity", "Everything you’ve sent and received", d6_left + d6_right, cols="1fr 390px")}
          </div>
        </div>
        """
    )
    render_html_to_png(d6_html, RAW_DIR / "d6.png", 1920, 1080, MS_DIR / "desktop_06_activity_settings.png", strip_alpha=False)

    # -------------------------------------------------------------------------
    # 5. BONUS: TABLET / CHROMEBOOK LANDSCAPE (Play Store 1920x1080 24-bit RGB)
    #    & MICROSOFT PROMO HERO BANNER (1280x720)
    # -------------------------------------------------------------------------
    def tablet_shell(theme_class, active_tab, title, subtitle, content_html, cols="1fr 390px", mini_html=""):
        navs = [("nearby", "Nearby", "nearby"), ("activity", "Activity", "activity"), ("browse", "Browse", "browse"), ("settings", "Settings", "settings")]
        nav_html = "".join(
            f'<div class="w-nav {"on" if active_tab == nid else ""}">{ic(icon_n, 22, 2.0)}<span>{lbl}</span></div>'
            for nid, lbl, icon_n in navs
        )
        return f"""
        <div style="width:100%;height:100%;max-height:790px;border-radius:36px;background:#090D16;padding:14px;box-shadow:0 36px 90px rgba(4,10,28,0.42);">
          <div class="{theme_class}" style="width:100%;height:100%;border-radius:24px;background:var(--bg);color:var(--ink);display:flex;overflow:hidden;">
            <aside class="win-side">
              <div class="win-brand">{app_logo_svg(30)}<span>SpeedShare</span></div>
              {nav_html}
              <div class="w-me"><small>This tablet</small><b>Galaxy Tab S9</b><small>192.168.1.63</small></div>
            </aside>
            <main class="win-main">
              <div class="win-head"><div><h2>{title}</h2><p>{subtitle}</p></div></div>
              <div class="win-content" style="grid-template-columns:{cols};">{content_html}</div>
              {mini_html}
            </main>
          </div>
        </div>"""

    t1_html = wrap_doc(
        f"""
        <div class="canvas-desktop" style="background:radial-gradient(circle at 80% 25%, rgba(76,211,155,0.22), transparent 46%), linear-gradient(155deg, #091124 0%, #142264 58%, #2137B5 100%); color:#FFFFFF;">
          <div class="d-header">
            <div>
              <div class="d-eyebrow" style="background:rgba(76,211,155,0.18);border:1px solid rgba(76,211,155,0.45);color:#7AF0BD;">TABLET &amp; CHROMEBOOK READY</div>
              <div class="d-title">Fast Offline Wi-Fi Sharing on Large Screens</div>
              <div class="d-sub" style="color:rgba(232,237,244,0.88);">Adaptive navigation rail, Nearby Radar, and full-speed transfers with PC, Mac &amp; phones.</div>
            </div>
          </div>
          <div class="win-stage">{tablet_shell("theme-light", "nearby", "Nearby", "Visible as Galaxy Tab S9", d1_win_content, cols="1fr 370px")}</div>
        </div>
        """
    )
    render_html_to_png(t1_html, RAW_DIR / "t1.png", 1920, 1080, PLAY_DIR / "tablet_01_overview.png", strip_alpha=True)

    t2_html = wrap_doc(
        f"""
        <div class="canvas-desktop" style="background:linear-gradient(165deg, #080D16 0%, #131D36 100%); color:#FFFFFF;">
          <div class="d-header">
            <div>
              <div class="d-eyebrow" style="background:rgba(127,148,255,0.18);border:1px solid rgba(127,148,255,0.45);color:#A5B4FC;">PIN-PROTECTED BROWSE &amp; STREAM</div>
              <div class="d-title">Browse Folders &amp; Stream 4K Media</div>
              <div class="d-sub" style="color:rgba(232,237,244,0.85);">Play videos and music instantly across local devices with one-tap VLC support.</div>
            </div>
          </div>
          <div class="win-stage">{tablet_shell("theme-dark", "browse", "Browse", "Open files and media on nearby devices", d4_left + d4_right, cols="1fr 390px", mini_html=d4_mini)}</div>
        </div>
        """
    )
    render_html_to_png(t2_html, RAW_DIR / "t2.png", 1920, 1080, PLAY_DIR / "tablet_02_browse_stream.png", strip_alpha=True)

    # Promo Banner 1280x720 for Microsoft Store Promo / GitHub
    promo_html = wrap_doc(
        f"""
        <div style="width:1280px;height:720px;position:relative;overflow:hidden;
          background:radial-gradient(circle at 82% 28%, rgba(76,211,155,0.24), transparent 46%),
                     radial-gradient(circle at 15% 85%, rgba(127,148,255,0.28), transparent 48%),
                     linear-gradient(145deg, #091124 0%, #142264 56%, #2137B5 100%);
          display:flex;align-items:center;justify-content:space-between;padding:64px 72px;color:#FFFFFF;">
          <div style="max-width:560px;z-index:2;">
            <div style="display:flex;align-items:center;gap:16px;margin-bottom:24px;">
              {app_logo_svg(64)}
              <div>
                <div style="font-size:34px;font-weight:800;letter-spacing:-0.02em;">SpeedShare</div>
                <div style="font-size:15px;color:#7AF0BD;font-weight:700;letter-spacing:0.06em;">WIFI FILE TRANSFER &amp; MEDIA STREAM</div>
              </div>
            </div>
            <div style="font-size:54px;line-height:1.06;font-weight:800;letter-spacing:-0.03em;margin-bottom:18px;">
              Share Files Offline<br>Between PC &amp; Phone
            </div>
            <div style="font-size:22px;line-height:1.4;color:rgba(232,237,244,0.88);margin-bottom:28px;">
              Move photos, 4K videos, and folders over Wi-Fi or hotspot. Scan a QR code in any browser or stream media live—with zero internet.
            </div>
            <div style="display:flex;gap:12px;flex-wrap:wrap;">
              <span style="padding:10px 18px;border-radius:999px;background:#0E7F5A;font-size:16px;font-weight:700;">Zero Internet Required</span>
              <span style="padding:10px 18px;border-radius:999px;background:rgba(255,255,255,0.14);border:1px solid rgba(255,255,255,0.24);font-size:16px;font-weight:600;">Windows · Android · iOS · Mac · Linux</span>
            </div>
          </div>

          <div style="position:relative;width:540px;height:520px;z-index:2;">
            <div style="position:absolute;right:0;top:18px;width:460px;background:#FFFFFF;color:#0E1726;border-radius:20px;padding:20px;box-shadow:0 30px 80px rgba(0,0,0,0.45);">
              <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:14px;">
                <b style="font-size:17px;">Nearby Radar · Navin’s PC</b>
                <span style="background:#DCF2E8;color:#0E7F5A;padding:4px 10px;border-radius:99px;font-size:12px;font-weight:700;">64 MB/s</span>
              </div>
              <div style="background:#EEF2F6;border-radius:14px;padding:14px;margin-bottom:12px;">
                <div style="display:flex;justify-content:space-between;font-size:14px;font-weight:700;"><span>Sending Vacation_4K.mp4</span><span style="color:#2540E8;">74%</span></div>
                <div class="w-track"><i style="width:74%;"></i></div>
                <div style="display:flex;justify-content:space-between;font-size:12px;color:#566478;"><span>248 MB · Original 4K</span><span>3s left</span></div>
              </div>
              <div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;">
                <div style="background:#E1E7FF;border:1px solid #2540E8;border-radius:12px;padding:10px;font-size:13px;font-weight:700;color:#2540E8;">Pixel 9 Pro · Ready</div>
                <div style="background:#FFFFFF;border:1px solid #D5DDE7;border-radius:12px;padding:10px;font-size:13px;font-weight:600;">MacBook Air · Ready</div>
              </div>
            </div>
            <div style="position:absolute;left:0;bottom:14px;width:270px;background:#151D28;color:#E8EDF4;border-radius:28px;padding:18px;border:3px solid #2B394D;box-shadow:0 28px 70px rgba(0,0,0,0.5);">
              <div style="font-size:14px;font-weight:700;margin-bottom:10px;">QR Browser Share</div>
              <div style="width:126px;height:126px;background:#fff;border-radius:14px;padding:10px;margin:0 auto 10px;display:grid;place-items:center;">{make_qr_svg(104, "#0E1726")}</div>
              <div style="font-size:12px;text-align:center;color:#4CD39B;font-weight:700;">No app needed on receiver</div>
            </div>
          </div>
        </div>
        """
    )
    render_html_to_png(promo_html, RAW_DIR / "promo.png", 1280, 720, MS_DIR / "promo_banner_1280x720.png", strip_alpha=False)

    print("All assets rendered successfully!")


if __name__ == "__main__":
    build_all()
