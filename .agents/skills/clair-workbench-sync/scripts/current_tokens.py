#!/usr/bin/env python3
"""Write the canvas `CurrentTokens.dc.html` board from packages/ClairDesignSystem.

    current_tokens.py <repo-root> <out.dc.html>

Reads the Swift token sources as text (no build) so the board always states
what the code ships. The Mac draws dark only (Liquid Glass, 2026-12-01), so
the board shows the dark value of each scheme-aware colour.
"""

from __future__ import annotations

import html
import pathlib
import re
import sys


def swatch(css: str) -> str:
    return (f'<i style="display:inline-block;width:14px;height:14px;border-radius:3px;background:{css};'
            f'border:1px solid #fff3;vertical-align:-3px;margin-right:6px"></i>{html.escape(css)}')


def colors(src: str) -> list[tuple[str, list[tuple[str, str]]]]:
    """(section, [(token, css)]) for enum Color (hex) and Line / Wash (rgba), dark side."""
    sections: list[tuple[str, list[tuple[str, str]]]] = []
    enum = None
    for line in src.splitlines():
        if m := re.match(r"\s*public enum (\w+)", line):
            enum = m.group(1)
            if enum in ("Line", "Wash"):
                sections.append((enum, []))
            continue
        if enum == "Color" and (m := re.match(r"\s*// (.+)", line)):
            sections.append((m.group(1).rstrip("."), []))
        elif m := re.match(r'\s*public static let (\w+) = SwiftUI\.Color\(hex: "(#\w+)"', line):
            if enum == "Color" and sections:
                sections[-1][1].append((m.group(1), m.group(2)))
        elif m := re.match(r"\s*public static let (\w+) = SwiftUI\.Color\(dark: SwiftUI\.Color\(rgb255: ([\d, .]+), alpha: ([\d.]+)\)", line):
            if enum in ("Line", "Wash"):
                rgb = ", ".join(x.strip() for x in m.group(2).split(","))
                sections[-1][1].append((f"{enum}.{m.group(1)}", f"rgba({rgb}, {m.group(3)})"))
    return [s for s in sections if s[1]]


def statics(src: str, enum: str) -> list[tuple[str, str]]:
    """`static let name = value` pairs inside `enum <enum>` (first level only)."""
    block = re.search(rf"enum {enum}\b[^{{]*\{{(.*?)\n\s*\}}", src, re.S)
    if not block:
        return []
    return re.findall(r"static let `?(\w+)`?(?:: ?\w+)? ?= ?([^\n/]+)", block.group(1))


def main(root: pathlib.Path, out: pathlib.Path) -> None:
    ds = root / "packages/ClairDesignSystem"
    color_src = (ds / "Color+Tokens.swift").read_text()
    material = (ds / "Material.swift").read_text()
    spacing = (ds / "Spacing.swift").read_text()
    typo = (ds / "Typography.swift").read_text()
    motion = (ds / "Motion.swift").read_text()
    shell = (root / "apps/mac/ClairAppKit/ClairAppShell.swift").read_text()
    chat = (root / "apps/mac/ClairAppKit/ClairClaudeChatView.swift").read_text()

    rows = ['<tr><th>token</th><th>dark</th></tr>']
    for name, tokens in colors(color_src):
        rows.append(f"<tr><th colspan=2>{html.escape(name)}</th></tr>")
        rows += [f"<tr><td>{t}</td><td>{swatch(c)}</td></tr>" for t, c in tokens]
    if m := re.search(r"static let ground = rgb\(0x(\w+)\)", chat):
        rows.append("<tr><th colspan=2>CHAT (ClairClaudeChatView のローカル定数)</th></tr>")
        rows.append(f"<tr><td>chat ground</td><td>{swatch('#' + m.group(1))}</td></tr>")

    def items(pairs: list[tuple[str, str]]) -> str:
        return "".join(f"<li>{html.escape(k)} {html.escape(v.strip().replace('SwiftUI.Color', 'Color'))}</li>" for k, v in pairs)

    type_rows = re.findall(r"static let (\w+) = TypeSpec\(size: (\d+), weight: \.\w+, numericWeight: (\d+)\)", typo)
    # Typography.chromeSize: every TypeSpec is drawn through it; Liquid Glass draws 11 as 12 and 9 as 10.
    bump = {"11": "12", "9": "10"} if "size == 11 || size == 9 ? size + 1" in typo else {}
    type_li = "".join(f"<li>{n} {s}/{w}" + (f" → 描画 {bump[s]}" if s in bump else "") + "</li>" for n, s, w in type_rows)
    glass = [(k, v) for k, v in statics(material, "Glass")]
    elevation = statics(material, "Elevation")
    scale = re.search(r"static let scale: \[CGFloat\] = \[([^\]]+)\]", spacing).group(1)
    names = {'"folder"': "ファイル", "Self.browserMode": "ファイルブラウザ", "HTMLToolsSidebar.mode": "HTML ツール",
             '"shield"': "変更", '"terminal"': "エージェント", '"ladybug"': "実行とデバッグ"}
    icons = [names.get(i.strip(), i.strip()) for i in re.search(r'ForEach\(\[("folder"[^\]]+)\]', shell).group(1).split(",")]
    width = re.search(r'clair\.sidebarWidth"\) private var sidebarWidth = ([\d.]+)', shell).group(1)
    durations = re.findall(r"static let (\w+(?:Duration|Scale)): \w+ = ([\d.]+)", motion)

    right = f"""<div>
<h2>Type — Typography.swift</h2><ul>{type_li}<li>sans = SF Pro / mono = SF Mono。本文の editor / terminal のフォントは利用者設定</li></ul>
<h2>Radius / Spacing / Row — Spacing.swift</h2><ul>{items(statics(spacing, 'Radius'))}<li>spacing {scale}</li>{items([('row ' + k, v) for k, v in statics(spacing, 'RowHeight')])}</ul>
<h2>Chrome — ChromeBudget</h2><ul>{items(statics(spacing, 'ChromeBudget'))}<li>sidebar 既定幅 {width}</li><li>activity bar {len(icons)} 項目: {html.escape(" / ".join(icons))}</li></ul>
<h2>Liquid Glass — Material.swift (唯一の素材、常に dark)</h2><ul>{items(glass)}{items([('Elevation.' + k, v) for k, v in elevation])}</ul>
<h2>Motion — Motion.swift</h2><ul>{items(durations)}<li>視差効果を減らす設定では止める</li></ul>
<h2>Mobile — MobileMetrics</h2><ul>{items(statics(spacing, 'MobileMetrics'))}</ul>
</div>"""

    out.write_text(f"""<!doctype html>
<html>
<head>
  <meta charset="utf-8">
  <script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet><style>body{{margin:0}}th{{text-align:left;padding:14px 8px 6px;color:#9b9fa6;font-size:11px}}td{{padding:4px 8px;border-top:1px solid #fff1;font-family:"SF Mono",ui-monospace,Menlo,monospace;font-size:11px}}h1{{font-size:25px;margin:0 0 4px}}h2{{font-size:13px;margin:18px 0 6px}}li{{margin:4px 0;font-size:12px;color:#caccd2;font-family:"SF Mono",ui-monospace,Menlo,monospace}}ul{{padding-left:16px;margin:0}}</style></helmet>
<div style="width:1120px;height:1610px;box-sizing:border-box;padding:32px;background:#282c34;color:#f1f2f6;font-family:-apple-system,BlinkMacSystemFont,'Hiragino Sans',sans-serif;display:grid;grid-template-columns:520px 1fr;gap:32px;overflow:hidden">
<div><h1>現行トークン</h1><div style="color:#9b9fa6;font-size:12px">packages/ClairDesignSystem から自動生成(scripts/current_tokens.py)。Mac は Liquid Glass で常に dark を描くので dark の値だけ</div><table style="border-collapse:collapse;width:100%;margin-top:10px">{''.join(rows)}</table></div>
{right}
</div>
</x-dc>
</body>
</html>
""")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
