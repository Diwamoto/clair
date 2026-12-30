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
    "chrome": "Settings cards and fields.",
    "canvas": "The reading ground: editor, terminal, diff and every pane card. Never see-through.",
    "surface": "Same as canvas: a surface inside the reading ground.",
    "chrome-raised": "The words on a primary button.",
    "surface-active": "An opaque chip or track.",
    "text-primary": "Names, what is read, buttons.",
    "text-quiet": "Notes, times, counts, icons, placeholders.",
    "line-number": "Editor gutter numbers only (2.3:1 on canvas, kept exact).",
    "success": "Meaning only: diff additions, an agent working, 推奨 in the decision sheet.",
    "attention": "Meaning only: an agent waiting on you, a decision pending, unsaved files.",
    "danger": "Meaning only: diff deletions, a breakpoint, an agent that stopped, destructive confirmations.",
    "debug-blue": "Debug: the current line and the selected stack frame. Also the blue tab group.",
    "debug-blue-text": "Debug: text on the current-line wash.",
    "line-separator": "Between things.",
    "line-edge": "Around a thing: a panel, a sheet, a card.",
    "line-focus": "Around the thing with the keyboard, and a drop target.",
    "wash-soft": "A resting control, a hovered row.",
    "wash-medium": "What is selected.",
    "wash-strong": "What is pressed, and a control that is on.",
}

# ponytail: the canvas screens still say the names ADR-0047 retired; each is the step that took its place. They go into
# tokens.css alone (the design system's page rebuilds that file from tokens.json), so nothing under design-system/ may
# use one: main() checks. Drop both tables once no canvas screen uses them.
ALIASES = {
    "text-secondary": "text-primary", "text-tertiary": "text-quiet", "text-muted": "text-quiet", "chrome-ink": "text-primary",
    "code-bright": "text-primary", "code-comment": "text-quiet",
    "line-hairline": "line-separator", "line-hairline-soft": "line-separator", "line-hairline-faint": "line-separator",
    "line-pane-divider": "line-separator", "line-strong": "line-edge", "line-stronger": "line-edge", "line-ring": "line-focus",
    "wash-faint": "wash-soft", "wash-selected": "wash-soft", "wash-strongest": "wash-strong",
    "glass-edge": "line-edge", "glass-well-edge": "line-separator", "glass-guide": "line-separator",
    "glass-card-fill": "wash-soft", "glass-card-selected": "wash-medium",
    "glass-capsule-fill": "wash-soft", "glass-capsule-selected": "wash-strong",
    "radius-overlay": "radius-card", "glass-panel-radius": "radius-panel", "glass-palette-radius": "radius-panel",
    "glass-card-radius": "radius-card", "glass-sheet-radius": "radius-card",
    "row-default": "row-compact",
}
TYPE_ALIASES = {"chrome-strong": "detail-strong", "chrome": "detail", "micro": "detail", "sidebar-strong": "label-strong", "sidebar": "label",
                "sidebar-micro": "detail", "chat-strong": "title", "chat": "body", "chat-detail-strong": "label-strong",
                "chat-detail": "label", "chat-note": "detail"}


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
                r"\s*public static let (\w+) = SwiftUI\.Color\(dark: \.white\.opacity\(([\d.]+)\), light: \.black\.opacity\(([\d.]+)\)\)", line)):
            out.append({"name": f"{enum.lower()}-{kebab(m.group(1))}",
                        "value": {"dark": rgba(255, 255, 255, float(m.group(2))), "light": rgba(0, 0, 0, float(m.group(3)))},
                        "usage": f"{enum}: alpha over whatever sits underneath."})
    for key, h in re.findall(r'case \.(\w+): return "(#\w+)"', src):
        out.append({"name": f"group-{key}", "value": h, "usage": "Tab-group identity (titlebar vessel, vertical tab line)."})
    out.append({"name": "group-gray", "value": "{line-edge}", "usage": "Tab-group identity: the uncoloured default."})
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
    color.append({"name": "minimize", "value": "#febc2e", "usage": "The traffic light the app leaves to macOS."})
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
            "usage": {"control": "Controls, rows, fields.", "card": "Cards and overlays (menus, notices, dialogs).", "panel": "Panels, panes and the palette.",
                      "pill": "Capsules: anything you press."}.get(k, "")}
           for k, v in statics(spacing, "Radius")]
    rad += gradii
    rad += [{"name": f"mobile-radius-{kebab(k)}", "value": f"{float(v):g}px", "usage": "Mobile (iOS) only."}
            for k, v in re.findall(r"static let (\w+): CGFloat = ([\d.]+)", mob.split("enum Radius")[1])]

    sizes = {}
    for n, s, w in re.findall(r"static let (\w+) = TypeSpec\(size: (\d+), weight: \.\w+, numericWeight: (\d+)\)", typo):
        sizes[n] = (int(s), int(w))
    def style(n: str, usage: str, **kw) -> dict:
        d, w = sizes[n]
        return {"name": kebab(n), "fontSize": f"{d}px", "lineHeight": 1.35, "fontWeight": w, "usage": usage, **kw}
    groups = [{"name": "Type", "family": "sans", "styles": [
        style("title", "A page's or a conversation's own name."),
        style("body", "What is read: a conversation's text.") | {"lineHeight": 1.75},
        style("labelStrong", "A selected row, a button."),
        style("label", "What names a thing: rows, buttons, section titles."),
        style("detailStrong", "A section heading, a state word."),
        style("detail", "What annotates it: times, counts, hints, the status bar."),
        {"name": "sidebar-heading", "fontSize": f"{sizes['detailStrong'][0]}px", "lineHeight": 1.35, "fontWeight": 600,
         "letterSpacing": "0.6px", "usage": "Section heading in every panel, in text-quiet. The only tracked text."},
    ]}]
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
            {"name": "shadow-overlay", "value": "0 16px 48px rgba(0, 0, 0, 0.48)", "usage": "Elevation.overlay: palette, menu, popover, notice (SwiftUI radius 24 = CSS blur 48)."},
            {"name": "shadow-panel", "value": "0 4px 12px rgba(0, 0, 0, 0.24)", "usage": "glassPanel: a floating chrome panel."},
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
    # On every themed element, not only :root: a var() resolves where it is declared.
    dark += [f"  --{old}: var(--{new});" for old, new in ALIASES.items()]
    light += [f"  --{old}: var(--{new});" for old, new in ALIASES.items()]
    root += [f"  --font-{k}: {v};" for k, v in t["type"]["families"].items()]
    styles = []
    for g in t["type"]["groups"]:
        for s in g["styles"]:
            extra = f" letter-spacing: {s['letterSpacing']};" if "letterSpacing" in s else ""
            names = ", ".join("." + n for n in [s["name"], *(o for o, n in TYPE_ALIASES.items() if n == s["name"])])
            styles.append(f"{names} {{ font-family: var(--font-{g['family']}); font-size: {s['fontSize']}; line-height: {s['lineHeight']}; font-weight: {s['fontWeight']};{extra} }}")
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
    used = "".join(f.read_text() for f in proj.rglob("*") if f.suffix in (".css", ".js", ".html", ".md") and f.name != "tokens.css")
    old = [n for n in ALIASES if re.search(rf"(var\(--|`){n}\b(?!-)", used)]
    assert not old, f"retired token names in design-system/: {old}"
    print(f"{len(tokens['color']['tokens'])} colours, {len(tokens['spacing']['tokens'])} lengths, "
          f"{len(tokens['radius']['tokens'])} radii, {len(names)} components → {proj}")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
