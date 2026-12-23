#!/usr/bin/env python3
"""Build the Clair Design System artifact's files from the repository.

    build_design_system.py <repo-root> <out-dir>

Writes `<out-dir>/project/…`: `tokens.json` and the first `tokens.css` read from
packages/ClairDesignSystem (as text, no build), `components/bundle.js` (the
hand-written components in `design-system/bundle.src.js` plus the Simple Icons
paths the app ships), and every other file under `design-system/` copied as is.
The index (`project/design-system.json`) is the artifact's own state and is not
written here.
"""

from __future__ import annotations

import json
import pathlib
import re
import shutil
import sys

HERE = pathlib.Path(__file__).resolve().parent.parent / "design-system"


def rgba(r: float, g: float, b: float, a: float) -> str:
    return f"rgba({r:g}, {g:g}, {b:g}, {a:g})"


def hex_rgba(h: str, a: float) -> str:
    h = h.lstrip("#")
    return rgba(int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


# Where each token is used, from the call sites (the Swift comments only name the section).
USAGE = {
    "chrome": "Settings cards and fields (SettingsCard). The old flat chrome; glass panels replaced it elsewhere.",
    "canvas": "The reading ground: editor, terminal, diff and every pane card. Never see-through.",
    "surface": "Same as canvas: a surface inside the reading ground.",
    "chrome-raised": "Notice panel ground, the board's chips.",
    "surface-hover": "Old hover fill; hover is wash-selected now.",
    "surface-active": "Switch track off, a selected option in a list.",
    "chrome-ink": "Selected chrome glyphs: the selected tab, an on activity icon, the screen switch lens.",
    "text-primary": "Titles and selected labels. On canvas, chrome, glass and chat-ground.",
    "text-secondary": "Body text in chrome, sidebar rows, sidebar headings.",
    "text-tertiary": "Unselected tabs, status bar, icons beside rows, notes that still need reading.",
    "text-muted": "Hints, placeholders, counts, closed glyphs. 3.8:1 on canvas and 4.0:1 on glass: below 4.5:1, kept exact from the code; never for text someone must read to act.",
    "line-number": "Editor gutter numbers only (2.3:1 on canvas, kept exact).",
    "divider": "Rules inside menus and lists.",
    "success": "Meaning only: diff additions, an agent working, 推奨 in the decision sheet.",
    "attention": "Meaning only: an agent waiting on you, a decision pending, unread counts, context at 80% or more, unsaved files.",
    "danger": "Meaning only: diff deletions, a breakpoint, an agent that stopped, destructive confirmations.",
    "debug-blue": "Debug: the current line and the selected stack frame. Also the blue tab group.",
    "debug-blue-text": "Debug: text on the current-line wash.",
    "panel": "Grounds of a few legacy cards and footers.",
    "panel-deep": "Deepest legacy ground (terminal letterbox).",
    "overlay-ground": "Behind a modal when the wallpaper must not show.",
    "line-hairline": "Structural rules, a settings field's edge.",
    "line-hairline-soft": "The rule between settings rows.",
    "line-hairline-faint": "A pane header's bottom rule, the decision sheet's rules.",
    "line-strong": "Overlay edges in old surfaces, the pane drag grip, the notice panel's edge.",
    "line-stronger": "Uncoloured tab group (group-gray).",
    "line-ring": "Focus rings and drop targets (tab, group chip, pane header).",
    "line-pane-divider": "The gap line between split panes.",
    "wash-selected": "Hover on anything you press (HoverWashStyle), the focused pane stack tab.",
    "wash-strongest": "Pressed: a deeper wash plus scale 0.97.",
    "wash-medium": "An unfocused stack's selected tab.",
    "wash-soft": "A hovered stack tab.",
    "glass-well-edge": "The 1 pt edge of a well (glass-well-fill).",
    "glass-guide": "A sidebar tree's per-level guide line.",
    "glass-wallpaper-top": "Wallpaper gradient, top left.",
    "glass-wallpaper-bottom": "Wallpaper gradient, bottom right.",
    "glass-wallpaper-glow": "Wallpaper radial glow at 15% / 10%.",
    "glass-panel-fill": "A floating chrome panel (sidebar, activity rail), over a 28 pt blur.",
    "glass-card-fill": "A card inside a glass panel.",
    "glass-card-selected": "A selected sidebar row or card.",
    "glass-capsule-fill": "A capsule control at rest, a hovered tab, a status bar capsule.",
    "glass-capsule-selected": "A selected tab, an on control, a segmented thumb, a primary button.",
    "glass-edge": "The 1 pt edge of every glass panel, sheet and pane card.",
    "glass-rim": "The top highlight of glass; a focused pane card's edge.",
}


def kebab(name: str) -> str:
    return re.sub(r"(?<=[a-z0-9])([A-Z])", r"-\1", name).lower()


def colors(src: str) -> list[dict]:
    """enum Color (hex + light), Line / Wash (rgba pairs), GroupColor swatches."""
    out, enum, section = [], None, ""
    for line in src.splitlines():
        if m := re.match(r"\s*public enum (\w+)", line):
            enum = m.group(1)
            continue
        if enum == "Color" and (m := re.match(r"\s*// (.+)", line)):
            section = m.group(1).rstrip(".")
        elif enum == "Color" and (m := re.match(r'\s*public static let (\w+) = SwiftUI\.Color\(hex: "(#\w+)"(?:, light: "(#\w+)")?\)', line)):
            value = {"dark": m.group(2), "light": m.group(3)} if m.group(3) else m.group(2)
            out.append({"name": kebab(m.group(1)), "value": value, "usage": section})
        elif enum in ("Line", "Wash") and (m := re.match(
                r"\s*public static let `?(\w+)`? = SwiftUI\.Color\(dark: SwiftUI\.Color\(rgb255: ([\d, ]+), alpha: ([\d.]+)\), light: SwiftUI\.Color\(rgb255: ([\d, ]+), alpha: ([\d.]+)\)\)", line)):
            d = [int(x) for x in m.group(2).split(",")]
            l = [int(x) for x in m.group(4).split(",")]
            out.append({"name": f"{enum.lower()}-{kebab(m.group(1))}",
                        "value": {"dark": rgba(*d, float(m.group(3))), "light": rgba(*l, float(m.group(5)))},
                        "usage": f"{enum}: alpha wash over whatever sits underneath."})
    for key, h in re.findall(r'case \.(\w+): return "(#\w+)"', src):
        out.append({"name": f"group-{key}", "value": h, "usage": "Tab-group identity (titlebar vessel, vertical tab line)."})
    out.append({"name": "group-gray", "value": "{line-stronger}", "usage": "Tab-group identity: the uncoloured default."})
    return out


def glass(src: str) -> tuple[list[dict], list[dict], list[dict]]:
    """Glass colours, radii and lengths from Material.swift."""
    cols, radii, lengths = [], [], []
    block = re.search(r"public enum Glass \{(.*?)\n  \}", src, re.S).group(1)
    doc = ""
    for line in block.splitlines():
        if m := re.match(r"\s*/// (.+)", line):
            doc = (doc + " " + m.group(1)).strip()
            continue
        m = re.match(r"\s*public static let (\w+)(?:: CGFloat)? = (.+)", line)
        if not m:
            continue
        name, v = m.group(1), m.group(2).strip()
        usage, doc = doc or f"Glass.{name}", ""
        if c := re.match(r'SwiftUI\.Color\(hex: "(#\w+)"\)\.opacity\(([\d.]+)\)', v):
            cols.append({"name": f"glass-{kebab(name)}", "value": hex_rgba(c.group(1), float(c.group(2))), "usage": usage})
        elif c := re.match(r"SwiftUI\.Color\.(black|white)\.opacity\(([\d.]+)\)", v):
            ch = 0 if c.group(1) == "black" else 255
            cols.append({"name": f"glass-{kebab(name)}", "value": rgba(ch, ch, ch, float(c.group(2))), "usage": usage})
        elif c := re.match(r'SwiftUI\.Color\(hex: "(#\w+)"\)', v):
            cols.append({"name": f"glass-{kebab(name)}", "value": c.group(1), "usage": usage})
        elif re.fullmatch(r"[\d.]+", v):
            (radii if "Radius" in name else lengths).append({"name": f"glass-{kebab(name)}", "value": f"{float(v):g}px", "usage": usage})
    return cols, radii, lengths


def statics(src: str, enum: str) -> list[tuple[str, str]]:
    block = re.search(rf"enum {enum}\b[^{{]*\{{(.*?)\n\s*\}}", src, re.S)
    return re.findall(r"static let `?(\w+)`?(?:: ?\w+)? ?= ?([\d.]+)\b", block.group(1)) if block else []


def build_tokens(root: pathlib.Path) -> dict:
    ds = root / "packages/ClairDesignSystem"
    color_src = (ds / "Color+Tokens.swift").read_text()
    material = (ds / "Material.swift").read_text()
    spacing = (ds / "Spacing.swift").read_text()
    typo = (ds / "Typography.swift").read_text()
    motion = (ds / "Motion.swift").read_text()
    shell = (root / "apps/mac/ClairAppKit/ClairAppShell.swift").read_text()
    chat = (root / "apps/mac/ClairAppKit/ClairClaudeChatView.swift").read_text()
    sidebar = (root / "apps/mac/ClairAppKit/ClairSidebar.swift").read_text()

    color = colors(color_src)
    gcol, gradii, glen = glass(material)
    color += gcol
    for c in color:
        c["usage"] = USAGE.get(c["name"], c["usage"])
    for name, v in re.findall(r"static let (\w+) = rgb\(0x(\w+)\)", chat):
        color.append({"name": f"chat-{kebab(name)}", "value": f"#{v}", "usage": "Chat pane only (ClairClaudeChatView ChatTone): a step darker than canvas."})
    color.append({"name": "provider-claude", "value": "#d97757", "usage": "Claude Code's mark in tabs, pane headers and rows (ProviderBrandIcon). Never a UI accent."})

    sp = [{"name": f"space-{float(v):g}", "value": f"{float(v):g}px", "usage": "Spacing scale step."}
          for v in re.search(r"static let scale: \[CGFloat\] = \[([^\]]+)\]", spacing).group(1).split(",")]
    sp += [{"name": f"row-{kebab(k)}", "value": f"{float(v):g}px", "usage": "Row / control height: the only three a row or control takes."}
           for k, v in statics(spacing, "RowHeight")]
    budget = dict(statics(spacing, "ChromeBudget"))
    inset = dict(re.findall(r"static let (inset): CGFloat = ([\d.]+)", material))["inset"]
    for k, ref in re.findall(r"static let (\w+): CGFloat = (cell|DesignTokens\.Glass\.inset)\b", spacing):
        budget[k] = budget["cell"] if ref == "cell" else inset
    sp += [{"name": f"chrome-{kebab(k)}", "value": f"{float(v):g}px", "usage": "ChromeBudget: the window frame."}
           for k, v in budget.items()]
    sp += [{"name": f"sidebar-{k}", "value": f"{float(v):g}px", "usage": "SidebarStyle: every panel's rows and headings."}
           for k, v in re.findall(r"static let (inset|indent|lead): CGFloat = ([\d.]+)", sidebar)]
    if m := re.search(r'clair\.sidebarWidth"\) private var sidebarWidth = ([\d.]+)', shell):
        sp.append({"name": "sidebar-width", "value": f"{float(m.group(1)):g}px", "usage": "Default sidebar panel width (resizable)."})
    sp += [{"name": t["name"], "value": t["value"], "usage": t["usage"]} for t in glen]
    mob = re.search(r"enum MobileMetrics \{(.*)", spacing, re.S).group(1)
    sp += [{"name": f"mobile-{kebab(k)}", "value": f"{float(v):g}px", "usage": "Mobile (iOS) only."}
           for k, v in re.findall(r"static let (\w+): CGFloat = ([\d.]+)", mob.split("enum Radius")[0])]

    rad = [{"name": f"radius-{kebab(k)}", "value": f"{float(v):g}px",
            "usage": {"control": "Buttons, fields inside a card.", "card": "Cards, rows, fields.", "overlay": "Overlays (menus, notices, dialogs).",
                      "pill": "Capsules: anything you press."}.get(k, "")}
           for k, v in statics(spacing, "Radius")]
    rad += gradii
    rad += [{"name": f"mobile-radius-{kebab(k)}", "value": f"{float(v):g}px", "usage": "Mobile (iOS) only."}
            for k, v in re.findall(r"static let (\w+): CGFloat = ([\d.]+)", mob.split("enum Radius")[1])]

    sizes = {}
    for n, s, w in re.findall(r"static let (\w+) = TypeSpec\(size: (\d+), weight: \.\w+, numericWeight: (\d+)\)", typo):
        drawn = int(s) + 1 if "size == 11 || size == 9 ? size + 1" in typo and s in ("11", "9") else int(s)
        sizes[n] = (drawn, int(w), int(s))
    def style(n: str, usage: str, **kw) -> dict:
        d, w, s = sizes[n]
        note = f" Defined {s}, drawn {d} (Typography.chromeSize)." if d != s else ""
        return {"name": kebab(n), "fontSize": f"{d}px", "lineHeight": 1.35, "fontWeight": w, "usage": usage + note, **kw}
    groups = [
        {"name": "Chrome", "family": "sans", "styles": [
            style("title", "Panel and card titles, dialog titles."),
            style("chromeStrong", "Selected tab, group chip, emphasis in chrome.", sample="clair"),
            style("chrome", "Default chrome text: tabs, status bar, notes."),
            style("micro", "Smallest marks: close glyphs, badges."),
        ]},
        {"name": "Sidebar", "family": "sans", "styles": [
            style("sidebarStrong", "Selected sidebar row, settings row title."),
            style("sidebar", "Sidebar row text, settings note."),
            style("sidebarMicro", "Sidebar annotations."),
            {"name": "sidebar-heading", "fontSize": f"{sizes['micro'][0]}px", "lineHeight": 1.35, "fontWeight": 600,
             "letterSpacing": "0.6px", "usage": "Section heading in every panel, in text-secondary. The only tracked text."},
        ]},
        {"name": "Conversation", "family": "sans", "styles": [
            style("chatStrong", "A question, a report's result, a thread's title.") | {"lineHeight": 1.6},
            style("chat", "What is said and what you type, in a Mate's thread and the chat pane.") | {"lineHeight": 1.6},
            style("chatDetailStrong", "Buttons, options and file names in a conversation."),
            style("chatDetail", "Detail under what is said: a report's rows, an option's explanation."),
            style("chatNote", "Times, tags and hints in a conversation."),
        ]},
    ]
    durations = [{"name": f"duration-{kebab(k.replace('Duration', ''))}", "value": f"{float(v) * 1000:g}ms", "usage": "Motion budget."}
                 for k, v in re.findall(r"static let (\w+Duration): \w+ = ([\d.]+)", motion)]
    durations += [{"name": f"scale-{kebab(k.replace('Scale', ''))}", "value": v, "usage": "Overlay opens / a pressed control scales from this."}
                  for k, v in re.findall(r"static let (\w+Scale): \w+ = ([\d.]+)", motion)]
    return {
        "name": "Clair", "version": 1,
        "color": {"themes": [{"id": "dark", "name": "Dark (Mac, iOS)"}, {"id": "light", "name": "Light (iOS)"}], "tokens": color},
        "type": {"fonts": [],
                 "families": {"sans": "-apple-system, BlinkMacSystemFont, 'SF Pro Text', 'Hiragino Sans', system-ui, sans-serif",
                              "mono": "'SF Mono', ui-monospace, Menlo, monospace"},
                 "groups": groups},
        "spacing": {"tokens": sp},
        "radius": {"tokens": rad},
        "shadow": {"tokens": [
            {"name": "shadow-overlay", "value": "0 6px 24px rgba(0, 0, 0, 0.4)", "usage": "Elevation.overlay: palette, menu, popover, notice (SwiftUI radius 12 = CSS blur 24)."},
            {"name": "shadow-panel", "value": "0 10px 30px rgba(0, 0, 0, 0.28)", "usage": "glassPanel: a floating chrome panel."},
        ]},
        "duration": {"tokens": durations},
        "meta": {"source": "github", "package": "packages/ClairDesignSystem",
                 "paths": {"tokens": ["packages/ClairDesignSystem/Color+Tokens.swift", "packages/ClairDesignSystem/Material.swift",
                                      "packages/ClairDesignSystem/Spacing.swift", "packages/ClairDesignSystem/Typography.swift",
                                      "packages/ClairDesignSystem/Motion.swift"]}},
    }


def tokens_css(t: dict) -> str:
    def var(v: str) -> str:
        return re.sub(r"\{([\w.-]+)\}", r"var(--\1)", v)
    dark = [f"  --{c['name']}: {var(c['value']['dark'] if isinstance(c['value'], dict) else c['value'])};" for c in t["color"]["tokens"]]
    dark += [f"  --{s['name']}: {s['value']};" for s in t["shadow"]["tokens"]]
    light = [f"  --{c['name']}: {var(c['value']['light'])};" for c in t["color"]["tokens"] if isinstance(c["value"], dict)]
    root = [f"  --{s['name']}: {s['value']};" for fam in ("spacing", "radius", "duration") for s in t[fam]["tokens"]]
    root += [f"  --font-{k}: {v};" for k, v in t["type"]["families"].items()]
    styles = []
    for g in t["type"]["groups"]:
        for s in g["styles"]:
            extra = f" letter-spacing: {s['letterSpacing']};" if "letterSpacing" in s else ""
            styles.append(f".{s['name']} {{ font-family: var(--font-{g['family']}); font-size: {s['fontSize']}; line-height: {s['lineHeight']}; font-weight: {s['fontWeight']};{extra} }}")
    return ("/* Clair — generated from tokens.json */\n"
            ':root, [data-theme="dark"] {\n' + "\n".join(dark) + "\n}\n"
            '[data-theme="light"] {\n' + "\n".join(light) + "\n}\n"
            ":root {\n" + "\n".join(root) + "\n}\n" + "\n".join(styles) + "\n")


def icon_table(root: pathlib.Path) -> str:
    """Simple Icons paths (CC0) and the extension table, as the app ships them in FileIcon / SimpleIcons."""
    simple = (root / "packages/ClairDesignSystem/SimpleIcons.swift").read_text()
    paths = dict(re.findall(r'"(\w+)":\s*"([^"]+)"', simple.split("raw")[-1]))
    fi = (root / "packages/ClairDesignSystem/FileIcon.swift").read_text()
    ext = dict(re.findall(r'"([\w.+-]+)": "([\w.]+)"', fi.split("byExtension")[-1]))
    names = dict(re.findall(r'"([\w.+-]+)": "([\w.]+)"', fi.split("byName")[-1].split("byExtension")[0]))
    return f"var SIMPLE_ICONS = {json.dumps(paths)};\nvar FILE_EXT = {json.dumps(ext)};\nvar FILE_NAME = {json.dumps(names)};\n"


def main(root: pathlib.Path, out: pathlib.Path) -> None:
    proj = out / "project"
    tokens = build_tokens(root)
    for src in HERE.rglob("*"):
        rel = src.relative_to(HERE)
        if src.is_file() and src.name != "bundle.src.js":
            dst = proj / rel
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(src, dst)
    (proj / "tokens.json").write_text(json.dumps(tokens, ensure_ascii=False, indent=1) + "\n")
    (proj / "tokens.css").write_text(tokens_css(tokens))
    body = (HERE / "components/bundle.src.js").read_text()
    names = re.findall(r"^C\.([A-Z]\w+) = function", body, re.M)
    header = json.dumps({"format": 4, "namespace": "Clair", "components": [{"name": n} for n in names]})
    bundle = f"/* @ds-bundle: {header} */\n(function () {{\n{icon_table(root)}{body}\n}})();\n"
    assert "</script" not in bundle and "<!--" not in bundle
    (proj / "components/bundle.js").write_text(bundle)
    print(f"{len(tokens['color']['tokens'])} colours, {len(tokens['spacing']['tokens'])} lengths, "
          f"{len(tokens['radius']['tokens'])} radii, {len(names)} components → {proj}")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
