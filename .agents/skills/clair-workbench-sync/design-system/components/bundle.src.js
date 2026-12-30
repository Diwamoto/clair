// Clair components, hand-written from the SwiftUI sources named in each one's README.
// Classic script: build_design_system.py wraps it in an IIFE after SIMPLE_ICONS / FILE_EXT / FILE_NAME.
// React is read at render time (window.React), so the bundle can load before or after it.
var C = (window.Clair = window.Clair || {});
function h() { return window.React.createElement.apply(null, arguments); }
function cx() { return Array.prototype.filter.call(arguments, Boolean).join(" "); }
function useHover() {
  var s = window.React.useState(false);
  return [s[0], { onMouseEnter: function () { s[1](true); }, onMouseLeave: function () { s[1](false); } }];
}

// ---- Icons ---------------------------------------------------------------------------------------
// SF Symbols cannot ship outside Apple platforms: these are stroke stand-ins at the same size and
// weight (README › Iconography). The git branch is GitBranchGlyph's own path.
var GLYPH = {
  "chevron.left": "M15 5l-7 7 7 7",
  "iphone": "M8 3h8a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2zM11 18h2",
  "chart.bar": "M5 20v-8M12 20V5M19 20v-5",
  "arrow.down.circle": "M12 4a8 8 0 1 0 0 16a8 8 0 1 0 0-16zM12 8v8M8.5 12.5L12 16l3.5-3.5",
  "chevron.up": "M5 15l7-7 7 7",
  "asterisk": "M12 4v16M5 8l14 8M19 8L5 16",
  "checkmark": "M5 12.5l4.5 4.5L19 7",
  "exclamationmark.circle": "M12 4a8 8 0 1 0 0 16a8 8 0 1 0 0-16zM12 8v5M12 16v.5",
  "arrow.up": "M12 19V5M6 11l6-6 6 6",
  "ellipsis": "M6 12h.01M12 12h.01M18 12h.01",
  "rectangle": "M5 6h14a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2z",
  "photo": "M5 5h14a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2zM3 16l5-5 4 4 3-3 6 6M15.5 9h.01",
  "hand.raised": "M8 13V6.5a1.5 1.5 0 0 1 3 0V12M11 11V4.5a1.5 1.5 0 0 1 3 0V12M14 11V5.5a1.5 1.5 0 0 1 3 0V14M8 12.5V10a1.5 1.5 0 0 0-3 0v4.5c0 3.6 2.9 6.5 6.5 6.5h.5c3.3 0 5-2.4 5-5.5",
  "wrench.adjustable": "M14.5 4a4.5 4.5 0 0 0-4.2 6.1L4 16.4a1.9 1.9 0 0 0 2.7 2.7l6.3-6.3A4.5 4.5 0 0 0 19.4 8l-2.6 2.6-2.4-.6-.6-2.4L16.4 5A4.5 4.5 0 0 0 14.5 4z",
  "lightbulb": "M9 18h6M10 21h4M12 3a6 6 0 0 0-3.5 10.9c.6.5 1 1.2 1 2.1h5c0-.9.4-1.6 1-2.1A6 6 0 0 0 12 3z",
  "arrow.up.right": "M7 17L17 7M9 7h8v8",
  "square": "M6 4h12a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2z",
  "checkmark.square.fill": "M6 4h12a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2zM8 12.5l2.7 2.7L16 9.5",
  "circle": "M12 4a8 8 0 1 0 0 16a8 8 0 1 0 0-16z",
  "largecircle.fill.circle": "M12 4a8 8 0 1 0 0 16a8 8 0 1 0 0-16zM12 9a3 3 0 1 0 0 6a3 3 0 1 0 0-6z",
  "magnifyingglass": "M10.5 4.5a6 6 0 1 0 0 12a6 6 0 1 0 0-12zM15 15l5 5",
  "command": "M9 6a3 3 0 1 0-3 3h12a3 3 0 1 0-3-3v12a3 3 0 1 0 3-3H6a3 3 0 1 0 3 3z",
  "gearshape": "M12 9a3 3 0 1 0 0 6a3 3 0 1 0 0-6zM12 3v3M12 18v3M3 12h3M18 12h3M5.6 5.6l2.1 2.1M16.3 16.3l2.1 2.1M5.6 18.4l2.1-2.1M16.3 7.7l2.1-2.1",
  "plus": "M12 5v14M5 12h14",
  "xmark": "M6 6l12 12M18 6L6 18",
  "chevron.right": "M9 5l7 7-7 7",
  "chevron.down": "M5 9l7 7 7-7",
  "folder": "M3 7.5A2.5 2.5 0 0 1 5.5 5H9l2 2.5h7.5A2.5 2.5 0 0 1 21 10v7.5a2.5 2.5 0 0 1-2.5 2.5h-13A2.5 2.5 0 0 1 3 17.5z",
  "rectangle.split.3x1": "M5 5h14a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2zM9 5v14M15 5v14",
  "hammer": "M13 6l5 5-2.5 2.5-5-5zM10.5 8.5L4 15a1.4 1.4 0 0 0 2 2l6.5-6.5M13 6c1-1.5 3-2 5-1.5",
  "branch": "M6 3v12M9 18a3 3 0 1 1-6 0a3 3 0 1 1 6 0M18 9c0 5-4 9-9 9M21 6a3 3 0 1 1-6 0a3 3 0 1 1 6 0",
  "bubble.left.and.bubble.right": "M4 5h10a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2H9l-3 3v-3H4a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2zM18 9h2a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2h-1v3l-3-3h-4",
  "play.circle": "M12 3a9 9 0 1 0 0 18a9 9 0 1 0 0-18zM10 8.5v7l6-3.5z",
  "terminal": "M4 5h16a1.5 1.5 0 0 1 1.5 1.5v11A1.5 1.5 0 0 1 20 19H4a1.5 1.5 0 0 1-1.5-1.5v-11A1.5 1.5 0 0 1 4 5zM7 10l3 2.5L7 15M12 15h5",
  "person.crop.rectangle.stack": "M6 3h12M4 6h16M5 9h14a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-8a2 2 0 0 1 2-2zM12 12a2 2 0 1 0 0 4a2 2 0 1 0 0-4zM8 21c.5-2 2-3 4-3s3.5 1 4 3",
  "curlybraces": "M9 4c-2 0-2.5 1-2.5 3v2c0 1.5-.7 2.5-2.5 3c1.8.5 2.5 1.5 2.5 3v2c0 2 .5 3 2.5 3M15 4c2 0 2.5 1 2.5 3v2c0 1.5.7 2.5 2.5 3c-1.8.5-2.5 1.5-2.5 3v2c0 2-.5 3-2.5 3",
  "plusminus": "M12 4v8M8 8h8M7 18h10",
  "arrow.triangle.2.circlepath": "M4 12a8 8 0 0 1 14-5.3M20 12a8 8 0 0 1-14 5.3M18 3v4h-4M6 21v-4h4",
  "sidebar.left": "M5 4h14a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2zM9 4v16",
  "clock": "M12 4a8 8 0 1 0 0 16a8 8 0 1 0 0-16zM12 8v4l3 2",
  "bell": "M6 16V11a6 6 0 0 1 12 0v5l1.5 2h-15zM10 20.5a2 2 0 0 0 4 0",
  "bell.slash": "M6 16V11a6 6 0 0 1 9.5-4.9M18 11v5l1.5 2H8M10 20.5a2 2 0 0 0 4 0M4 4l16 16",
  "checkmark.circle": "M12 4a8 8 0 1 0 0 16a8 8 0 1 0 0-16zM8.5 12.2l2.4 2.4 4.6-4.8",
  "trash": "M4 7h16M10 7V4.5h4V7M6.5 7l1 13h9l1-13M10 11v5.5M14 11v5.5",
  "doc.text": "M7 3h7l5 5v11a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2zM14 3v5h5M8.5 13h7M8.5 16.5h7",
  "sparkles": "M10 3l1.6 4.4L16 9l-4.4 1.6L10 15l-1.6-4.4L4 9l4.4-1.6zM18 14l.8 2.2L21 17l-2.2.8L18 20l-.8-2.2L15 17l2.2-.8z",
  "square.split.2x1": "M5 4h14a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2zM12 4v16",
  "point.3.connected.trianglepath.dotted": "M6 4a2 2 0 1 0 0 4a2 2 0 1 0 0-4zM18 10a2 2 0 1 0 0 4a2 2 0 1 0 0-4zM6 16a2 2 0 1 0 0 4a2 2 0 1 0 0-4zM6 8v8M7.7 7l8.6 4M7.7 17l8.6-4",
  "exclamationmark.triangle": "M12 4l9 16H3zM12 10v4.5M12 17.5v.5",
  "brain.head.profile": "M9 21v-3H6.5A1.5 1.5 0 0 1 5 16.5V14l-2-1 2-3.5A7 7 0 0 1 19 9c0 2.5-1 4.5-3 5.5V21",
  "arrow.up.arrow.down": "M8 20V5M4 9l4-4 4 4M16 4v15M12 15l4 4 4-4",
  "gauge.with.dots.needle.33percent": "M4.5 17a8.5 8.5 0 1 1 15 0M12 13l-3.5-4M12 12.5a1 1 0 1 0 0 1M7 13h.01M17 13h.01M12 7h.01",
  "square.grid.2x2": "M4 4h6.5v6.5H4zM13.5 4H20v6.5h-6.5zM4 13.5h6.5V20H4zM13.5 13.5H20V20h-6.5z",
  "chevron.left.forwardslash.chevron.right": "M8 7l-5 5 5 5M16 7l5 5-5 5M14 4l-4 16",
  "arrow.clockwise": "M19 12a7 7 0 1 1-2.1-5M19 4v4h-4",
  "folder.fill": "M3 7.5A2.5 2.5 0 0 1 5.5 5H9l2 2.5h7.5A2.5 2.5 0 0 1 21 10v7.5a2.5 2.5 0 0 1-2.5 2.5h-13A2.5 2.5 0 0 1 3 17.5z"
};
// SF Symbol names the app uses for a file icon map onto the stand-ins above.
var GLYPH_ALIAS = { "cylinder": "doc.text", "tablecells": "doc.text", "shippingbox": "doc.text", "key": "doc.text", "list.bullet.rectangle": "doc.text", "plus.forwardslash.minus": "plusminus", "bell.badge": "bell", "wand.and.stars": "sparkles" };

C.Icon = function Icon(p) {
  var size = p.size || 16, name = GLYPH_ALIAS[p.name] || p.name;
  var d = GLYPH[name] || GLYPH["doc.text"];
  // The drawings fill about 18 of their 24 units, but an SF Symbol of N points is wider than N (folder at 16 is 18 wide):
  // measured over the table, 1.36 times larger. The box stays `size`, so no layout moves. `branch` is the app's own 24-unit path.
  return h("svg", { width: size, height: size, viewBox: name === "branch" ? "0 0 24 24" : "3.18 3.18 17.64 17.64", overflow: "visible", fill: name === "folder.fill" ? "currentColor" : "none", stroke: "currentColor",
    strokeWidth: (p.weight || 1.8) / (name === "branch" ? 1 : 1.13), strokeLinecap: "round", strokeLinejoin: "round", "aria-hidden": p.label ? undefined : "true",
    role: p.label ? "img" : undefined, "aria-label": p.label, style: Object.assign({ display: "block", flexShrink: 0 }, p.style) },
    h("path", { d: d }));
};

// FileIcon: the one table that maps a file name to its icon (FileIcon.swift). Languages get their
// Simple Icons logo (CC0, the app's own copy), everything else a glyph, all in the caller's ink.
C.FileIcon = function FileIcon(p) {
  var size = p.size || 11, name = String(p.path || "").split("/").pop().toLowerCase();
  var slug = FILE_NAME[name];
  if (!slug) {
    var parts = name.split(".").slice(1);
    for (var i = 0; i < parts.length && !slug; i++) slug = FILE_EXT[parts.slice(i).join(".")];
  }
  if (p.folder) slug = p.open ? "folder" : "folder.fill";
  var ink = p.ink || "currentColor";
  if (slug && SIMPLE_ICONS[slug]) {
    var side = size * 1.4;
    return h("svg", { width: side, height: side, viewBox: "0 0 24 24", "aria-hidden": "true", style: { display: "block", flexShrink: 0, color: ink } },
      h("path", { d: SIMPLE_ICONS[slug], fill: "currentColor" }));
  }
  return h("span", { style: { color: ink, display: "inline-flex" } }, h(C.Icon, { name: slug || "doc.text", size: size + 3, weight: 1.6 }));
};

// The provider mark (ProviderBrandIcon). The app draws Claude's installed tray symbol; outside the app the
// letter fallback stands in, as the code does when the symbol is missing.
C.ProviderIcon = function ProviderIcon(p) {
  var size = p.size || 13, isClaude = /claude/i.test(p.provider || "");
  return h("span", { "aria-hidden": "true", className: "cl-provider", style: { width: size, height: size, fontSize: size * 0.7,
    color: isClaude ? "var(--provider-claude)" : "var(--text-quiet)" } }, isClaude ? "✳" : String(p.provider || "?").charAt(0));
};

// ---- Surfaces ------------------------------------------------------------------------------------
C.Wallpaper = function Wallpaper(p) {
  return h("div", { className: cx("cl-wallpaper", p.className), style: p.style }, p.children);
};

// glassPanel / sheetSurface / readingPanel / paneCard (Material.swift).
C.GlassPanel = function GlassPanel(p) {
  var v = p.variant || "panel";
  return h("div", { className: cx("cl-glass", "cl-glass-" + v, p.focused && "is-focused", p.className), style: p.style }, p.children);
};

// ---- Controls ------------------------------------------------------------------------------------
// HoverWashStyle + controlFill: a capsule; primary wash-strong, normal wash-soft, solid = the one filled button (Primary); destructive is weight 600.
C.Button = function Button(p) {
  var v = p.variant || "normal";
  return h("button", { type: "button", disabled: p.disabled, onClick: p.onClick, "aria-label": p.ariaLabel,
    className: cx("cl-btn", "cl-btn-" + v, p.destructive && "is-destructive", p.className), style: p.style },
    p.icon ? h(C.Icon, { name: p.icon, size: 14 }) : null, p.children);
};

// titlebarAction: a 32 pt circle; `on` fills it (wash-strong) and lifts the ink to text-primary.
C.IconButton = function IconButton(p) {
  return h("button", { type: "button", onClick: p.onClick, "aria-label": p.label, title: p.label,
    className: cx("cl-iconbtn", p.on && "is-on", p.className), style: p.style }, h(C.Icon, { name: p.icon, size: p.size || 15 }));
};

// SettingsSegmented: lightness only — a capsule thumb in a capsule track.
C.Segmented = function Segmented(p) {
  var R = window.React, s = R.useState(p.value != null ? p.value : p.options[0]);
  var value = p.onChange ? p.value : s[0];
  return h("div", { role: "radiogroup", "aria-label": p.label, className: "cl-seg" }, p.options.map(function (o) {
    var on = o === value;
    return h("button", { key: o, type: "button", role: "radio", "aria-checked": on, className: cx("cl-seg-item", on && "is-on"),
      onClick: function () { p.onChange ? p.onChange(o) : s[1](o); } }, o);
  }));
};

// SettingsSwitch: 34×20 capsule, 14 pt knob.
C.Switch = function Switch(p) {
  var R = window.React, st = R.useState(!!p.on), on = p.onChange ? !!p.on : st[0];
  return h("button", { type: "button", role: "switch", "aria-checked": on, "aria-label": p.label, className: cx("cl-switch", on && "is-on"),
    onClick: function () { p.onChange ? p.onChange(!on) : st[1](!on); } }, h("span", { className: "cl-switch-knob" }));
};

// fieldWell: somewhere you type is a well cut into the glass. `sidebar` uses the control radius.
C.TextField = function TextField(p) {
  var props = { className: cx("cl-field", p.sidebar && "is-sidebar", p.className), placeholder: p.placeholder, defaultValue: p.value,
    "aria-label": p.label || p.placeholder, rows: p.rows || 3, style: p.style };
  return p.multiline ? h("textarea", props) : h("input", Object.assign({ type: "text" }, props));
};

// searchField (titlebar): a 32 pt pill well that names what it finds and its key.
C.SearchField = function SearchField(p) {
  return h("button", { type: "button", className: "cl-search", style: p.style, "aria-label": "検索" },
    h(C.Icon, { name: "magnifyingglass", size: 14 }),
    h("span", { className: "cl-search-text" }, p.placeholder || "ファイル、シンボル"),
    h("span", { className: "cl-search-key" }, p.shortcut || "⌘⇧F"));
};

// ---- Titlebar ------------------------------------------------------------------------------------
// FileTabButton: a 26 pt capsule, 200 wide (fixed), fill in the vertical column, 32 when folded to icons.
C.FileTab = function FileTab(p) {
  var hv = useHover(), hovered = p.hovered || hv[0], width = p.width || "fixed";
  var tint = p.selected ? "var(--text-primary)" : "var(--text-quiet)";
  var icon = p.provider ? h(C.ProviderIcon, { provider: p.provider, size: 14 })
    : p.icon ? h("span", { style: { color: tint } }, h(C.Icon, { name: p.icon, size: 14 }))
    : h(C.FileIcon, { path: p.path || p.name, size: 12, ink: tint });
  return h("div", Object.assign({ role: "tab", "aria-selected": !!p.selected, title: p.path || p.name,
    className: cx("cl-tab", "is-" + width, p.selected && "is-selected", hovered && "is-hovered"), style: { color: tint } }, hv[1]),
    icon,
    width === "icon" ? null : h(window.React.Fragment, null,
      h("span", { className: cx("cl-tab-name", p.selected ? "detail-strong" : "detail") }, p.name),
      p.repo ? h("span", { className: "cl-tab-repo detail", style: { color: p.repo.color === "gray" ? "var(--text-quiet)" : "color-mix(in srgb, " + groupColor(p.repo.color, 1) + " 60%, white)" } }, p.repo.name) : null,
      p.dirty ? h("span", { className: "cl-dot", style: { background: p.selected ? "var(--text-quiet)" : "var(--text-quiet)" } }) : null,
      h("button", { type: "button", className: "cl-tab-close", "aria-label": "閉じる", style: { opacity: p.selected || hovered ? 1 : 0 } },
        h(C.Icon, { name: "xmark", size: 11, weight: 2 }))));
};

function groupColor(key, alpha) {
  var hex = { blue: "#5b88f7", green: "#8acb94", amber: "#e5c07b", red: "#f0a0a6", purple: "#c678dd" }[key] || (/^#/.test(key || "") ? key : null);
  if (!hex) return "rgba(255, 255, 255, " + (0.16 * alpha).toFixed(3) + ")";
  var n = parseInt(hex.slice(1), 16);
  return "rgba(" + (n >> 16 & 255) + ", " + (n >> 8 & 255) + ", " + (n & 255) + ", " + alpha + ")";
}
C.groupColor = groupColor;

// projectGroup: a tinted capsule vessel (h36) holds the chip and its tabs. Vertical: no vessel; the chip
// keeps the colour and a 2 pt line runs down the tabs.
C.TabGroup = function TabGroup(p) {
  var color = p.color || "gray", active = !!p.active, vertical = !!p.vertical;
  var chip = h("span", { className: cx("cl-chip", "detail-strong"), style: {
      color: active ? "var(--text-primary)" : "var(--text-primary)",
      background: vertical ? groupColor(color, active ? 0.22 : 0.1) : "transparent",
      boxShadow: vertical ? "inset 0 0 0 1px " + groupColor(color, active ? 0.55 : 0.28) : "none" } },
    p.name,
    p.waiting ? h("span", { className: "cl-chip-badge", style: { background: groupColor(color, 1) } }, p.waiting) : null);
  var tabs = p.folded ? null : h("div", { className: cx("cl-group-tabs", vertical && "is-vertical"),
      style: vertical ? { borderLeftColor: groupColor(color, 0.6) } : null },
    (p.tabs || []).map(function (t, i) { return h(C.FileTab, Object.assign({ key: i, width: vertical ? "fill" : "fixed" }, t)); }));
  return h("div", { role: "tablist", "aria-label": p.name, className: cx("cl-group", vertical && "is-vertical"), style: vertical ? null : {
      background: groupColor(color, active ? 0.16 : 0.07), boxShadow: "inset 0 0 0 1px " + groupColor(color, active ? 0.5 : 0.24) } },
    chip, tabs);
};

// ScreenSwitch: board ⇄ IDE. A lens slides between the two icons; a dot on the board side while an agent waits.
C.ScreenSwitch = function ScreenSwitch(p) {
  var board = !!p.board;
  function icon(name, on, dot) {
    return h("span", { className: cx("cl-switch-lens", on && "is-on") }, h(C.Icon, { name: name, size: 14 }),
      dot ? h("span", { className: "cl-dot cl-lens-dot", style: { background: "var(--attention)" } }) : null);
  }
  return h("button", { type: "button", className: "cl-screen-switch", "aria-label": board ? "IDE に切り替え" : "ボードに切り替え" },
    !p.compact || board ? icon("person.crop.rectangle.stack", board, p.waiting && !board) : null,
    !p.compact || !board ? icon("curlybraces", !board, p.compact && p.waiting) : null);
};

function TrafficLights() {
  return h("span", { className: "cl-lights", "aria-hidden": "true" },
    h("i", { style: { background: "var(--close)" } }), h("i", { style: { background: "var(--minimize)" } }), h("i", { style: { background: "var(--zoom)" } }));
};

// tabColumn (the only layout since 2026-12-15, fa364cc2): Chrome's vertical tabs at the window's left edge, 240 pt wide,
// left of the activity bar. The traffic lights sit in its 48 pt top; then search, the Project groups (vertical TabGroup)
// and +, and at the bottom the screen switch, fold, palette and settings. No titlebar strip: the panels rise to the top.
// With `tabs` (ADR-0046) there are no groups: one flat list in on-screen order, each tab naming its repository.
C.TabColumn = function TabColumn(p) {
  return h("nav", { className: "cl-tabcolumn", "aria-label": "タブ", style: p.style },
    h("div", { className: "cl-tabcolumn-top" }, h(TrafficLights)),
    h(C.SearchField, { style: { width: "100%" } }),
    p.tabs ? h("div", { className: "cl-tabcolumn-flat", role: "tablist", "aria-label": "タブ" },
      p.tabs.map(function (t, i) { return h(C.FileTab, Object.assign({ key: i, width: "fill" }, t)); })) :
    h("div", { className: "cl-tabcolumn-groups" },
      (p.groups || []).map(function (g, i) { return h(C.TabGroup, Object.assign({ key: i }, g, { vertical: true })); }),
      h(C.IconButton, { icon: "plus", label: "フォルダを開く", className: "is-bare" })),
    h("div", { className: "cl-tabcolumn-tail" },
      p.tabs ? null : h(C.ScreenSwitch, { board: p.board, waiting: p.waiting }),
      h(C.IconButton, { icon: "sidebar.left", label: "タブ列をたたむ" }),
      h(C.IconButton, { icon: "command", label: "コマンドパレット", on: p.palette }),
      h(C.IconButton, { icon: "gearshape", label: "設定", on: p.settings })));
};
// Screens mount `Clair.Titlebar` as the window chrome; it is the tab column now, so every screen draws it.
C.Titlebar = C.TabColumn;

// ---- Activity bar --------------------------------------------------------------------------------
var ACTIVITY = [
  ["folder", "folder", "ファイル"], ["browser", "rectangle.split.3x1", "ファイルブラウザ"], ["tools", "hammer", "HTML ツール"],
  ["changes", "branch", "変更"], ["agents", "bubble.left.and.bubble.right", "エージェント"], ["debug", "play.circle", "実行とデバッグ"]
];
C.ACTIVITY = ACTIVITY;
// activityBar: a 48 pt column; the icons float in a 38 pt glass capsule only as tall as they are.
C.ActivityBar = function ActivityBar(p) {
  return h("nav", { className: "cl-activity", "aria-label": "サイドバー" },
    h("div", { className: "cl-glass cl-glass-panel cl-activity-rail" }, ACTIVITY.map(function (a) {
      var on = p.active === a[0];
      return h("button", { key: a[0], type: "button", title: a[2], "aria-label": a[2], "aria-pressed": on, className: cx("cl-activity-btn", on && "is-on") },
        h(C.Icon, { name: a[1], size: 17 }));
    })));
};

// ---- Status bar ----------------------------------------------------------------------------------
// footerItem: bare text. What you press has 8 pt sides and a wash while the pointer is on it; nothing is filled at rest.
C.StatusItem = function StatusItem(p) {
  return h(p.capsule ? "button" : "span", { type: p.capsule ? "button" : undefined, className: cx("cl-status-item", p.capsule && "is-capsule"),
    style: p.tone ? { color: "var(--" + p.tone + ")" } : null },
    p.dot ? h("span", { className: "cl-dot", style: { background: "var(--" + (p.tone || "text-tertiary") + ")" } }) : null,
    p.provider ? h(C.ProviderIcon, { provider: p.provider, size: 15 }) : null,
    p.icon ? h(C.Icon, { name: p.icon, size: 13, weight: p.icon === "branch" ? 2 : 1.8 }) : null, p.children,
    p.meter != null ? quotaMeter(p.meter) : null);
};
// The quota capsule's bar and figure (ClairAppShell quotaMeter): 48 × 5, filled by what is left; success up to half used,
// attention up to 90 %, then danger.
function quotaMeter(left) {
  var used = 100 - left, tint = used <= 50 ? "var(--success)" : used <= 90 ? "var(--attention)" : "var(--danger)";
  return h(React.Fragment, null, h("span", { className: "cl-quota-bar" }, h("span", { style: { width: left + "%", background: tint } })),
    h("span", { style: { color: tint, fontWeight: 600 } }, "残り" + left + "%"));
}
C.StatusBar = function StatusBar(p) {
  function items(list) { return (list || []).map(function (it, i) { return h(C.StatusItem, Object.assign({ key: i }, it), it.text); }); }
  return h("footer", { className: "cl-statusbar", style: p.style }, items(p.left), h("span", { style: { flex: 1 } }), items(p.right));
};

// ---- Sidebar -------------------------------------------------------------------------------------
// SidebarRow: inset 8, a rounded 24 pt row with 8 pt inner padding (text at 16), 16 pt per level, a 1 pt guide per level.
C.SidebarRow = function SidebarRow(p) {
  var depth = p.depth || 0, guides = [];
  for (var i = 0; i < depth; i++) guides.push(h("i", { key: i, style: { left: 16 + 5 + i * 16 } }));
  return h("div", { className: "cl-row-wrap" }, guides,
    h("button", { type: "button", className: cx("cl-row", p.selected && "is-selected", p.tall && "is-tall"),
      style: { paddingLeft: 8 + depth * 16 }, "aria-current": p.selected ? "true" : undefined },
      p.chevron != null ? h(Chevron, { open: p.chevron }) : p.leaf ? h("span", { className: "cl-chevron" }) : null,
      p.avatar ? h("span", { className: "cl-row-icon" }, h(C.MateAvatar, { name: p.avatar.name, color: p.avatar.color, state: p.avatar.state, size: 18 })) :
      p.icon ? h("span", { className: "cl-row-icon", style: { color: p.iconInk || "var(--text-quiet)" } },
        p.file ? h(C.FileIcon, { path: p.file, folder: p.folder, open: p.chevron, size: 12, ink: p.iconInk || "var(--text-quiet)" }) : h(C.Icon, { name: p.icon, size: 14 })) : null,
      h("span", { className: "cl-row-label", style: { color: p.ink || "var(--text-primary)", fontWeight: p.strong ? 600 : 400 } }, p.label),
      p.detail ? h("span", { className: "cl-row-detail" }, p.detail) : null,
      p.trailing ? h("span", { className: "cl-row-trailing" }, p.trailing) : null));
};
function Chevron(p) {
  return h("span", { className: "cl-chevron", style: { transform: p.open ? "rotate(90deg)" : "none" } }, h(C.Icon, { name: "chevron.right", size: 11, weight: 2.6 }));
};
// SidebarHeading: sidebar-heading in text-quiet, its `count` as a plain number beside it. With `open`, it folds its section and is label-strong.
C.SidebarHeading = function SidebarHeading(p) {
  return h("div", { role: "heading", "aria-level": 3, className: cx("cl-heading", p.open != null && "has-chevron") },
    p.open != null ? h(Chevron, { open: p.open }) : null,
    h("span", { className: cx("cl-heading-title", p.open != null ? "label-strong" : "sidebar-heading") }, p.title),
    p.count ? h("span", { className: "cl-count detail" }, p.count) : null,
    h("span", { style: { flex: 1 } }),
    p.accessory ? h("span", { className: "cl-heading-acc detail" }, p.accessory) : null);
};
C.SidebarNote = function SidebarNote(p) { return h("p", { className: "cl-note detail" }, p.children); };
// SidebarState: an empty section as the Popover's state line (tile, strong line, quieter line) on a wash-faint card.
C.SidebarState = function SidebarState(p) {
  return h("div", { className: "cl-sidebar-state detail" },
    h("span", { className: "cl-popover-tile", style: { color: p.tint ? "var(--" + p.tint + ")" : "var(--text-primary)" } }, h(C.Icon, { name: p.icon, size: 14 })),
    h("span", { className: "cl-sidebar-state-text" }, h("b", null, p.title), p.detail ? h("span", null, p.detail) : null));
};
C.SidebarAction = function SidebarAction(p) {
  return h(C.SidebarRow, { icon: p.icon, label: p.title, ink: "var(--text-primary)" });
};
// SidebarViews (sidebarTop): what stands over every panel. The traffic lights and the fold button share the first 48 pt; the views are one
// row of 32 pt squares, 40 apart, over a rule. Folded, the fold button and the views stand as a column under the lights.
var VIEWS = [["mate", "person.crop.rectangle.stack", "依頼の一覧"], ["files", "folder", "ファイル"], ["search", "magnifyingglass", "検索 ⌘⇧F"], ["changes", "branch", "変更"],
  ["tools", "hammer", "HTML ツール"], ["more", "ellipsis", "ほか: ファイルブラウザ、実行とデバッグ"], ["settings", "gearshape", "設定 ⌘,"]];
C.SidebarViews = function SidebarViews(p) {
  function view(id, name, label, on, dot) {
    return h("button", { key: id, type: "button", title: label, "aria-label": dot ? label + ", あなた待ち" : label, "aria-pressed": on, className: cx("cl-view-btn", on && "is-on") },
      h(C.Icon, { name: name, size: 16, weight: name === "ellipsis" ? 3 : 1.8 }), dot ? h("i") : null);
  }
  var fold = view("fold", "sidebar.left", (p.folded ? "サイドバーを広げる" : "サイドバーをたたむ") + " ⌘B");
  return h("nav", { className: cx("cl-views", p.folded && "is-folded"), "aria-label": "サイドバー" },
    h("div", { className: "cl-views-top" }, h(TrafficLights), p.folded ? null : fold),
    h("div", { className: "cl-views-row" }, p.folded ? fold : null, VIEWS.map(function (v) { return view(v[0], v[1], v[2], p.on === v[0], v[0] === "mate" && p.waiting && p.on !== "mate"); })));
};
// A sidebar panel: the glass panel, sidebar-width wide unless `width` or its slot on a canvas says otherwise. Its head is the Popover's head band (tile, title, badge,
// chip or trailing control over a faint hairline); `foot` is the Popover's foot band under the list.
C.SidebarPanel = function SidebarPanel(p) {
  var head = p.title ? h("div", { className: "cl-sidebar-head" },
    h("span", { className: "cl-popover-tile" }, h(C.Icon, { name: p.icon || "folder", size: 14 })),
    h("span", { className: "label-strong cl-ellipsis", style: { color: "var(--text-primary)" } }, p.title),
    p.badge ? h("span", { className: "cl-count detail" }, p.badge) : null,
    h("span", { style: { flex: 1 } }),
    p.chip ? h("span", { className: "cl-popover-chip detail" }, p.chip) : null, p.trailing) : null;
  return h(C.GlassPanel, { variant: "panel", className: cx("cl-sidebar", p.folded && "is-folded"), style: Object.assign(p.width ? { width: p.width } : {}, p.style) },
    p.view ? h(C.SidebarViews, { on: p.view, folded: p.folded, waiting: p.waiting }) : null, head, h("div", { className: "cl-sidebar-list" }, p.children), p.foot ? h("div", { className: "cl-sidebar-foot" }, p.foot) : null);
};

// ---- Panes ---------------------------------------------------------------------------------------
// PaneHeaderView: 30 pt on canvas, what runs there, a grip on hover, close on hover or focus.
C.PaneHeader = function PaneHeader(p) {
  var hv = useHover(), hovered = p.hovered || hv[0], ink = p.focused ? "var(--text-quiet)" : "var(--text-quiet)";
  return h("div", Object.assign({ className: "cl-pane-header" }, hv[1]),
    h("span", { className: "cl-pane-grip", style: { opacity: hovered ? 1 : 0 } }),
    h("span", { className: "cl-pane-icon", style: { color: ink } }, p.provider ? h(C.ProviderIcon, { provider: p.provider, size: 13 })
      : p.path ? h(C.FileIcon, { path: p.path, size: 12, ink: ink }) : h(C.Icon, { name: p.icon || "terminal", size: 13 })),
    h("span", { className: "cl-pane-label detail", style: { color: p.focused ? "var(--text-primary)" : "var(--text-quiet)", fontWeight: p.focused ? 600 : 400 } }, p.label),
    h("button", { type: "button", className: "cl-pane-close", "aria-label": "パネルを閉じる", style: { opacity: hovered || p.focused ? 1 : 0 } },
      h(C.Icon, { name: "xmark", size: 11, weight: 2.4 })));
};
// PaneStackHeader: one 22 pt capsule tab per stacked pane in the 30 pt row.
C.PaneStackHeader = function PaneStackHeader(p) {
  return h("div", { className: "cl-pane-header is-stack", role: "tablist" }, (p.tabs || []).map(function (t, i) {
    var on = i === (p.selected || 0), ink = on ? "var(--text-primary)" : "var(--text-quiet)";
    return h("div", { key: i, role: "tab", "aria-selected": on, className: "cl-stack-tab", style: {
        background: on ? (p.focused ? "var(--wash-medium)" : "var(--wash-soft)") : "transparent", color: ink } },
      h("span", { className: "cl-pane-icon" }, t.provider ? h(C.ProviderIcon, { provider: t.provider, size: 13 }) : t.path ? h(C.FileIcon, { path: t.path, size: 12, ink: ink }) : h(C.Icon, { name: t.icon || "terminal", size: 13 })),
      h("span", { className: "cl-pane-label detail", style: { fontWeight: on && p.focused ? 600 : 400 } }, t.label),
      h("span", { className: "cl-stack-close", style: { opacity: on ? 1 : 0 } }, h(C.Icon, { name: "xmark", size: 10, weight: 2.4 })));
  }));
};
// A pane: its own rounded canvas card (paneCard), rim-lit while focused, with a header.
C.Pane = function Pane(p) {
  return h(C.GlassPanel, { variant: "pane", focused: p.focused, className: "cl-pane", style: p.style },
    p.header === false ? null : h(C.PaneHeader, { label: p.label, icon: p.icon, path: p.path, provider: p.provider, focused: p.focused }),
    h("div", { className: "cl-pane-body" }, p.children));
};

// ---- Settings ------------------------------------------------------------------------------------
// ClairSettingsViews.swift (ADR-0040): a sidebar-heading over a glass-card-fill box (radius 12, 12 pt sides) of rows.
C.SettingsCard = function SettingsCard(p) {
  return h("section", { className: "cl-settings-card" }, h("div", { className: "sidebar-heading cl-settings-heading" }, p.title),
    h("div", { className: "cl-settings-box" }, p.children));
};
// A row: title (sidebar, text-primary) and note (chrome, text-muted) on the left, one control on the right; 36 min, a glass-guide rule on top.
// A control that would leave the label under 150 pt (a three-option segmented) wraps under the label (Swift: ViewThatFits).
C.SettingsRow = function SettingsRow(p) {
  return h("div", { className: "cl-settings-row" },
    h("div", { className: "cl-settings-text" }, h("div", { className: "label", style: { color: "var(--text-primary)" } }, p.title),
      p.note ? h("div", { className: "detail", style: { color: "var(--text-quiet)" } }, p.note) : null),
    p.children ? h("div", { className: "cl-settings-control" }, p.children) : null);
};
// SettingsSectionIcon: a rounded square (size / 4) in a GROUP colour, or surface-active, with a white glyph (panel-deep on green / amber).
var SECTION_ICON = { "一般": ["gearshape"], "エディタ": ["chevron.left.forwardslash.chevron.right", "blue"], "ターミナル": ["terminal"],
  "AIプロバイダー": ["sparkles", "purple"], "通知": ["bell", "red"], "スケジュール": ["clock"], "モバイル": ["iphone", "blue"], "使用状況": ["chart.bar", "green"],
  "アップデート": ["arrow.down.circle", "amber"] };
C.SettingsSectionIcon = function SettingsSectionIcon(p) {
  var g = SECTION_ICON[p.section] || ["gearshape"], size = p.size || 24, light = g[1] === "green" || g[1] === "amber";
  return h("span", { className: "cl-section-icon", "aria-hidden": true, style: { width: size, height: size, borderRadius: size / 4,
    background: g[1] ? "var(--group-" + g[1] + ")" : "var(--surface-active)", color: light ? "var(--panel-deep)" : "#fff" } },
    h(C.Icon, { name: g[0], size: size * 0.5, weight: 2.2 }));
};
// Settings. `panel`: as the app has it now, inside the sidebar at 400 wide, with no sheet and no ✕. Without it, the floating
// inspector of ADR-0040, for the older canvas screens.
// Header 44 (‹ and the section's icon inside a section, the title, ✕), the 30 pt pill search well, then the section list
// (groups of 44 pt rows in glass-card-fill boxes) or the section's cards (children).
var SETTINGS_GROUPS = [["一般", "エディタ", "ターミナル"], ["AIプロバイダー", "通知", "スケジュール", "モバイル"], ["使用状況", "アップデート"]];
C.SettingsInspector = function SettingsInspector(p) {
  var section = p.section;
  return h("aside", { className: p.panel ? "cl-inspector is-panel" : "cl-glass cl-glass-palette cl-inspector", style: p.style },
    h("div", { className: "cl-inspector-head" },
      section ? [h("span", { key: "b", className: "cl-inspector-back" }, h(C.Icon, { name: "chevron.left", size: 12, weight: 2.4 })),
        h(C.SettingsSectionIcon, { key: "i", section: section, size: 20 })] : null,
      h("span", { className: "label-strong", style: { flex: 1, color: "var(--text-primary)" } }, section || "設定"),
      p.panel ? null : h("span", { className: "cl-inspector-close" }, h(C.Icon, { name: "xmark", size: 14 }))),
    h("div", { className: "cl-inspector-search detail" }, h(C.Icon, { name: "magnifyingglass", size: 12 }),
      h("span", { style: { color: p.query ? "var(--text-primary)" : "var(--text-quiet)" } }, p.query || "設定を検索")),
    h("div", { className: "cl-inspector-body" }, section || p.children ? p.children : SETTINGS_GROUPS.map(function (g, i) {
      return h("div", { key: i, className: "cl-settings-box is-list" }, g.map(function (name) {
        return h("div", { key: name, className: "cl-inspector-section" }, h(C.SettingsSectionIcon, { section: name }),
          h("span", { className: "label", style: { flex: 1, color: "var(--text-primary)" } }, name),
          h("span", { style: { color: "var(--text-quiet)" } }, h(C.Icon, { name: "chevron.right", size: 11, weight: 2.4 })));
      }));
    })));
};
// SettingsModeBadge (ADR-0040 追記): while settings is open, a glass capsule at the top centre of the workbench — a blue gear that
// turns half a turn once, 設定中, the live-preview hint and 「Esc で閉じる」. Drops in from the top; not pressable.
C.SettingsModeBadge = function SettingsModeBadge(p) {
  return h("div", { className: "cl-glass cl-glass-sheet cl-mode-badge", role: "status", style: p.style },
    h("span", { className: "cl-mode-badge-gear" }, h(C.Icon, { name: "gearshape", size: 13, weight: 2.2 })),
    h("span", { className: "detail-strong", style: { color: "var(--text-primary)" } }, "設定中"),
    h("span", { className: "detail", style: { color: "var(--text-quiet)" } }, "変更はすぐ作業画面に反映されます"),
    h("span", { className: "detail cl-mode-badge-key" }, "Esc で閉じる"));
};
C.SettingsField = function SettingsField(p) { return h("span", { className: "cl-settings-field label" }, p.children); };


// ==== Overlays (pass 2) ===========================================================================
// Every Clair overlay opens from 0.97 scale over duration-overlay near where it was asked for; closing is not animated.

// Scrim behind the centred overlays: the palette and search use rgb(8,10,12) at 68 %, dialogs and Quick Look black 32 %.
C.Scrim = function Scrim(p) {
  return h("div", { className: cx("cl-scrim", p.strong && "is-strong"), style: p.style }, p.children);
};

// ClairContextMenu.swift MenuPanel: a sheet, 4 pt padding, 24 pt rows, hover = wash-medium at radius-card.
// entries: {label, shortcut, disabled, destructive, submenu:true, active} | "-" (rule) | {color:"#hex"} (the 色を変更 row).
C.Menu = function Menu(p) {
  return h(C.GlassPanel, { variant: "sheet", className: "cl-menu", style: p.style },
    p.title ? h("div", { className: "cl-menu-title" }, h("div", { className: "detail-strong", style: { color: "var(--text-primary)" } }, p.title),
      p.sub ? h("div", { className: "detail cl-menu-sub" }, h("bdi", { dir: "ltr" }, p.sub)) : null) : null,
    p.title ? h("div", { className: "cl-menu-rule" }) : null,
    (p.entries || []).map(function (e, i) {
      if (e === "-") return h("div", { key: i, className: "cl-menu-rule", role: "separator" });
      if (e.color) return h("div", { key: i, className: "cl-menu-color" }, h("span", { className: "cl-menu-swatch", style: { background: e.color } }),
        h("span", { className: "detail", style: { flex: 1, color: "var(--text-primary)" } }, "色を変更"), h(C.Icon, { name: "chevron.down", size: 10, weight: 2.6 }));
      var on = e.active && !e.disabled;
      return h("div", { key: i, role: "menuitem", "aria-disabled": e.disabled || undefined, className: cx("cl-menu-row", on && "is-on") },
        h("span", { className: e.destructive ? "detail-strong" : "detail", style: { flex: 1, color: "var(--text-primary)" } }, e.label),
        e.shortcut ? h("span", { className: "detail cl-menu-key" }, e.shortcut) : null,
        e.submenu ? h("span", { style: { color: "var(--text-quiet)", paddingLeft: 12 } }, h(C.Icon, { name: "chevron.right", size: 10, weight: 2.6 })) : null);
    }));
};

// DialogLayer: a 360 pt sheet, 16 pt padding: title, message, an optional name field, キャンセル and the confirm.
C.Dialog = function Dialog(p) {
  return h(C.GlassPanel, { variant: "sheet", className: "cl-dialog", style: p.style },
    h("div", { className: "title", style: { color: "var(--text-primary)" } }, p.title),
    p.message ? h("div", { className: "detail", style: { color: "var(--text-primary)" } }, p.message) : null,
    p.initial != null ? h("input", { className: "cl-dialog-field detail", defaultValue: p.initial, "aria-label": p.title }) : null,
    h("div", { className: "cl-dialog-actions" }, h(C.Button, { variant: "quiet" }, "キャンセル"),
      h(C.Button, { variant: "primary", className: "detail-strong" }, p.confirm || "OK")));
};

// paletteView: 560 wide, palette sheet. A 32 pt well, 32 pt rows behind one wash-medium highlight, plain-text shortcuts, and
// the コマンド / ファイルへ移動 chips.
// rows: {title, detail, path (file modes show name + path), icon, keys:"⌘P", hint, slug}. A command row has one name, its
// `title`, and shows `slug` (what the `clair` CLI calls it) while selected. A picker's row (repositories, branches) keeps `detail` and `hint`.
C.CommandPalette = function CommandPalette(p) {
  var rows = p.rows || [], sel = p.selected || 0, mode = p.mode || "commands";
  return h(C.GlassPanel, { variant: "palette", className: "cl-palette", style: p.style },
    h("div", { className: "cl-palette-field" }, h("span", { style: { color: "var(--text-quiet)" } }, h(C.Icon, { name: "magnifyingglass", size: 14 })),
      h("span", { className: "label", style: { flex: 1, color: p.query ? "var(--text-primary)" : "var(--text-quiet)" } }, p.query || (mode === "commands" ? "コマンドを探す" : ""))),
    h("div", { className: "cl-palette-list", role: "listbox" }, rows.map(function (r, i) {
      var on = i === sel;
      return h("div", { key: i, role: "option", "aria-selected": on, className: cx("cl-palette-row", on && "is-on") },
        r.path ? h("span", { className: "cl-palette-icon" }, h(C.FileIcon, { path: r.path, size: 12, ink: "var(--text-quiet)" }))
          : r.icon ? h("span", { className: "cl-palette-icon", style: { color: "var(--text-quiet)" } }, h(C.Icon, { name: r.icon, size: 12 })) : null,
        h("span", { className: "label cl-ellipsis", style: { color: "var(--text-primary)" } }, r.path ? r.path.split("/").pop() : r.title),
        r.detail ? h("span", { className: "detail cl-ellipsis", style: { color: "var(--text-quiet)" } }, r.detail) : null,
        h("span", { style: { flex: 1 } }),
        r.path ? h("span", { className: "detail cl-ellipsis cl-head", style: { color: "var(--text-quiet)" } }, h("bdi", { dir: "ltr" }, r.path)) : null,
        r.hint ? h("span", { className: "detail", style: { color: "var(--text-quiet)" } }, r.hint) : null,
        r.slug && on ? h("span", { className: "cl-palette-slug" }, r.slug) : null,
        r.keys || r.slug ? h("span", { className: "cl-palette-key detail" }, r.keys) : null);
    })),
    h("div", { className: "cl-palette-foot" }, [["commands", "コマンド"], ["files", "ファイルへ移動"]].map(function (m) {
      return h("span", { key: m[0], className: cx("cl-palette-mode detail-strong", mode === m[0] && "is-on") }, m[1]); })));
};

// noticeContent + noticeStackView: a 340 pt sheet card in the bottom-right corner. The dot is attention (unread) or
// danger (a terminal that exited non-zero); the second line is Project · agent/terminal · fact.
C.NoticeCard = function NoticeCard(p) {
  var failed = p.failed;
  var body = h("div", { className: "cl-notice detail" },
    h("div", { className: "cl-notice-head" },
      h("span", { className: "cl-dot", style: { background: p.read ? "transparent" : failed ? "var(--danger)" : "var(--attention)" } }),
      h("span", { className: "title cl-ellipsis", style: { flex: 1, color: "var(--text-primary)" } }, p.title),
      h("span", { style: { color: "var(--text-quiet)" } }, p.time),
      p.closable === false ? null : h("span", { className: "cl-notice-close" }, h(C.Icon, { name: "xmark", size: 10, weight: 2.6 }))),
    h("div", { className: "cl-notice-indent" },
      h("div", { className: "cl-ellipsis", style: { color: failed ? "var(--attention)" : "var(--text-quiet)" } }, p.fact),
      p.body ? h("div", { className: "cl-clamp3", style: { color: "var(--text-primary)" } }, p.body) : null));
  return p.bare ? body : h(C.GlassPanel, { variant: "sheet", className: "cl-notice-card" }, body);
};
// The chip over a stack of more than four: 「ほか N 件 · ⇧⌘H で一覧」.
C.NoticeMore = function NoticeMore(p) {
  return h("span", { className: "cl-notice-more detail" }, "ほか " + p.count + " 件 · ⇧⌘H で一覧");
};

// noticePanel: a 360 pt glass panel (SidebarPanel) at the window's right edge. Head: bell tile, 通知, the unread count as
// a badge, then すべて既読 / 消去 as icon buttons (muted when there is nothing to do). Rows are NoticeCard content on the
// sidebar's inset, hover-washed rows; empty is a SidebarState.
C.NoticePanel = function NoticePanel(p) {
  var items = p.items || [], unread = items.filter(function (n) { return !n.read; }).length;
  var act = function (icon, label, off) { return h(C.IconButton, { icon: icon, label: label, size: 14, className: "is-bare", style: off ? { color: "var(--text-quiet)" } : null }); };
  return h(C.SidebarPanel, { title: "通知", icon: "bell", badge: unread || null, width: 360, style: p.style,
    trailing: h("span", { className: "cl-row-gap" }, act("checkmark.circle", "すべて既読", !unread), act("trash", "消去", !items.length)) },
    items.length ? items.map(function (n, i) {
      return h("div", { key: i, className: "cl-notice-panel-row" }, h(C.NoticeCard, Object.assign({ bare: true, closable: false }, n)));
    }) : h(C.SidebarState, { icon: "bell.slash", title: "通知はありません" }));
};

// updateToast: a 300 pt sheet in the bottom-right: 「Clair X が利用できます」 with あとで / 適用して再起動, or the installing note.
C.UpdateToast = function UpdateToast(p) {
  return h(C.GlassPanel, { variant: "sheet", className: "cl-toast" },
    h("div", { className: "title", style: { color: "var(--text-primary)" } }, p.installing ? "更新を適用しています" : "Clair " + (p.version || "0.21.0") + " が利用できます"),
    p.installing ? h("div", { className: "label", style: { color: "var(--text-quiet)" } }, "完了後に再起動します。") :
      h("div", { className: "cl-row-gap" }, h(C.Button, null, "あとで"), h(C.Button, { variant: "primary" }, "適用して再起動")));
};

// FooterPopover / FooterCard: hovering a status bar item opens a sheet 6 pt above it (no arrow), 360 wide. Three bands:
// a head (icon in a 24 pt tile, title, count badge, a trailing chip), the body, and a foot on wash-faint with the
// click hint (a 「クリック」 key cap and what it does), buttons, and a muted note on the right.
C.Popover = function Popover(p) {
  var head = p.title ? h("div", { className: "cl-popover-head" },
    h("span", { className: "cl-popover-tile", style: { color: p.tint ? "var(--" + p.tint + ")" : "var(--text-primary)" } }, p.provider ? h(C.ProviderIcon, { provider: p.provider, size: 16 }) : h(C.Icon, { name: p.icon || "doc.text", size: 14 })),
    h("span", { className: "title", style: { color: "var(--text-primary)" } }, p.title),
    p.badge != null ? h("span", { className: "cl-popover-badge detail" }, p.badge) : null,
    h("span", { style: { flex: 1 } }),
    p.chip ? h("span", { className: "cl-popover-chip" }, p.chipDot ? h("span", { className: "cl-dot", style: { background: "var(--" + p.chipDot + ")" } }) : null, p.chip) : null) : null;
  var foot = p.hint || p.meta || p.actions ? h("div", { className: "cl-popover-foot" },
    p.hint ? h("span", { className: "cl-popover-key detail" }, "クリック") : null, p.hint ? h("span", null, p.hint) : null, p.actions,
    h("span", { style: { flex: 1 } }), p.meta ? h("span", { style: { color: "var(--text-quiet)" } }, p.meta) : null) : null;
  return h(C.GlassPanel, { variant: "sheet", className: "cl-popover detail", style: p.style }, head, h("div", { className: "cl-popover-body" }, p.children), foot);
};
// A body section label with its count, and a row: a muted mono lead (hash, line), the text, a trailing note.
C.PopoverSection = function PopoverSection(p) {
  return h("div", { className: "cl-popover-section" }, p.icon ? h(C.Icon, { name: p.icon, size: 13 }) : null, h("span", { className: "detail-strong" }, p.label),
    p.count != null ? h("span", { className: "cl-popover-badge detail" }, p.count) : null);
};
C.PopoverRow = function PopoverRow(p) {
  return h("div", { className: "cl-popover-row" }, p.icon ? h("span", { style: { color: p.tint ? "var(--" + p.tint + ")" : "inherit", display: "inline-flex" } }, h(C.Icon, { name: p.icon, size: 13 })) : null,
    p.lead ? h("span", { className: "cl-popover-lead" }, p.lead) : null, h("span", { className: "cl-popover-text" }, p.children),
    p.trail ? h("span", { style: { color: p.tint ? "var(--" + p.tint + ")" : "var(--text-quiet)", flex: "none" } }, p.trail) : null);
};

// ApprovalCard (ClairReviewViews.swift): 380 pt, canvas card with a line-stronger edge. Title and countdown, the command
// in a canvas box (mono), the risk (danger from destructive up), then 拒否 / 許可して実行 (text-secondary fill).
C.ApprovalCard = function ApprovalCard(p) {
  var args = p.input || {};
  return h("div", { className: "cl-approval" },
    h("div", { className: "cl-approval-head" }, h("span", { className: "title", style: { flex: 1, color: "var(--text-primary)" } }, "AI が実行を求めています"),
      h("span", { className: "detail cl-tabular", style: { color: "var(--text-quiet)" } }, "残り " + (p.seconds != null ? p.seconds : 42) + " 秒")),
    h("div", { className: "cl-approval-body" },
      h("div", { className: "cl-approval-cmd" }, h("div", { style: { color: "var(--text-primary)" } }, p.id),
        Object.keys(args).sort().map(function (k) { return h("div", { key: k, style: { color: "var(--text-quiet)" } }, k + ": " + args[k]); })),
      h("div", { className: "detail", style: { color: p.destructive ? "var(--danger)" : "var(--text-quiet)" } }, "リスク " + (p.risk || "write"))),
    h("div", { className: "cl-approval-foot" }, h("button", { type: "button", className: "cl-approval-btn detail" }, "拒否"),
      h("button", { type: "button", className: "cl-approval-btn is-primary detail-strong" }, "許可して実行")));
};

// PermissionCard (ClairClaudeChatView.swift): a tool permission inside the chat transcript. Pending: attention edge and hand;
// the answer buttons tint their text and a 14 % wash with success / danger. Answered: the verdict replaces the buttons.
C.PermissionCard = function PermissionCard(p) {
  var pending = !p.verdict;
  return h("div", { className: "cl-permission", style: { borderColor: pending ? "color-mix(in srgb, var(--attention) 70%, transparent)" : "color-mix(in srgb, var(--divider) 60%, transparent)" } },
    h("div", { className: "cl-permission-head" }, h("span", { style: { color: pending ? "var(--attention)" : "var(--text-quiet)" } }, h(C.Icon, { name: "hand.raised", size: 13 })),
      h("span", { style: { flex: 1, fontWeight: 600, color: "var(--text-primary)" } }, (p.tool || "Bash") + " の許可"),
      p.verdict ? h("span", { style: { fontSize: 13, color: "var(--text-quiet)" } }, p.verdict) : null),
    h("pre", { className: "cl-permission-detail" }, p.detail),
    pending ? h("div", { className: "cl-row-gap" }, h("span", { className: "cl-tint-btn", style: { "--tint": "var(--success)" } }, "許可"),
      h("span", { className: "cl-tint-btn", style: { "--tint": "var(--danger)" } }, "拒否"),
      p.canAlways === false ? null : h("span", { className: "cl-tint-btn", style: { "--tint": "var(--text-quiet)" } }, "このセッションでは常に許可")) : null);
};

// DecisionSheetView (ClairDecisionSheet.swift, ADR-0041): one question at a time, floating bottom-right, titlebar to status bar
// tall, canvas ground at radius-card with a line-strong edge. It reads top to bottom in the order a question is understood
// (owner, 2026-12-15): the header across the whole sheet (the dot, attention while a question is yours, the title,
// 「残り N 問」, 見送る, close; the sheet's background — そもそも — in chrome text-secondary; the queue as 20 pt chips), then
// the 440 reading column: a kicker, the prompt (title 600), なぜいま / 変わること as labelled lines, the options with
// 推奨 and, under the first recommended one, 「推奨の理由: …」 in success, 補足, the consult thread and the consult /
// send-back form, and the footer (52) right under it: この問について聞く · 突き返す … これで決める. Pictures — the
// question's material (資料, HTML 520 tall) and the picked option's real look (320 tall) — sit on panel to the right, up to
// 1120 in all; a question with no pictures is the reading column alone, 440 wide.
// Pointer (owner, 2026-12-07): options, buttons, reason chips and the queue chips still in the queue take the hover wash; a queue
// chip opens its question. A hovered option with a look shows that look on the right instead of the picked one's (下見).
// Progress (owner, 2026-12-15, 「ドーパミン出る感じ」): under the title a bar of one segment per question — settled fills
// success, the current one is text-primary, waiting attention, being rewritten danger — and 「N / M 決めた」. `decided` is
// the beat after これで決める: the picked row turns success with a check and the button reads 決めました, before the next
// question crosses in. When all are settled, 回答済み is a payoff: a success check, 「M 問すべて決めました」 and each
// decision as a ✓ row (`decisions`).
// queue: [{prompt, status: open|waiting|replied|returned|answered|delegated, current}]. background: the sheet's そもそも.
// question: {prompt, kicker, context, impact, kind, reason, material, own (自分の答え picked), options:[{label, detail, recommended, picked, hovered, look}], thread:[{owner, text}]}.
// mode: consult | sendBack (the answer controls are shaded and unpicked — asking is not answering); reason: the picked send-back chip; draft. finished: answered | rewriting, with summary.
var DQ_TAG = { answered: ["✓", "var(--success)"], delegated: ["任せた", "var(--success)"], returned: ["書き直し中", "var(--danger)"],
  waiting: ["相談中", "var(--attention)"], replied: ["返事あり", "var(--code-func)"] };
var DQ_REASONS = ["前提が違う", "選択肢が足りない", "何を決めたいか分からない"], DQ_DELEGATE = "それは任せる(聞かずに決めて)";
C.DecisionSheet = function DecisionSheet(p) {
  var qs = p.queue || [], q = p.finished ? null : p.question, mode = p.mode;
  var owed = qs.some(function (x) { return !x.status || x.status === "open" || x.status === "replied"; });
  var done = qs.filter(function (x) { return x.status === "answered" || x.status === "delegated"; }).length + (p.decided ? 1 : 0);
  var SEG = { answered: "var(--success)", delegated: "var(--success)", waiting: "var(--attention)", returned: "var(--danger)" };
  function seg(x, i) {
    var fill = x.current && p.decided ? "var(--success)" : SEG[x.status] || (x.current ? "var(--text-primary)" : null);
    return h("span", { key: i, className: cx("cl-dq-seg", fill && "is-on"), style: fill ? { background: fill } : null });
  }
  function chip(x, i) {
    var t = DQ_TAG[x.status], tint = t && t[1];
    var label = x.status === "answered" ? "✓ " + x.prompt : t ? x.prompt + " · " + t[0] : x.prompt;
    var open = x.status !== "answered" && x.status !== "delegated" && x.status !== "returned";
    return h("span", { key: i, className: cx("cl-dq-chip detail", x.current && "is-now", open && "is-link"),
      style: { color: x.current ? "var(--text-primary)" : tint || "var(--text-quiet)",
        backgroundColor: tint ? "color-mix(in srgb, " + tint + " 16%, transparent)" : "var(--surface-hover)" } }, label);
  }
  function btn(t, fill) { return h("span", { key: t, className: cx("cl-dq-btn", fill ? "detail-strong is-fill" : "detail"), style: fill ? { background: fill } : null }, t); }
  function rchip(r) { return h("span", { key: r, className: cx("cl-dq-reason detail", p.reason === r && "is-on") }, r); }
  function note(t, text, tint) {
    return [h("span", { key: t + "l", className: "detail", style: { color: tint || "var(--text-quiet)" } }, t),
      h("span", { key: t + "t", className: "detail", style: { color: tint || "var(--text-primary)", lineHeight: 1.55 } }, text)];
  }
  var body, pictures = null;
  if (!q) {
    var rewriting = p.finished === "rewriting";
    body = rewriting ? [h("div", { key: 1, className: "title", style: { fontWeight: 600, color: "var(--text-primary)" } }, "agent が問を書き直しています"),
      h("div", { key: 2, className: "detail", style: { color: "var(--text-primary)" } }, "書き直した問が届くと、この窓の列に戻ります。答えた問は1問ずつ agent に届いています。")]
      : [h("div", { key: 1, className: "cl-dq-done" },
          h("span", { className: "cl-dq-done-mark" }, h(C.Icon, { name: "checkmark", size: 22, weight: 2.6 })),
          h("div", { className: "title", style: { fontWeight: 600, color: "var(--text-primary)" } }, qs.length + " 問すべて決めました"),
          h("div", { className: "detail", style: { color: "var(--text-primary)" } }, p.summary || "agent が続きを進めています。")),
        (p.decisions || []).length ? h("div", { key: 2, className: "cl-dq-decisions" }, p.decisions.map(function (d, i) {
          return h("div", { key: i, className: "cl-dq-decision" },
            h("span", { style: { color: "var(--success)", paddingTop: 2 } }, h(C.Icon, { name: "checkmark", size: 11, weight: 2.6 })),
            h("div", { style: { minWidth: 0, display: "flex", flexDirection: "column", gap: 2 } },
              h("span", { className: "detail", style: { color: "var(--text-quiet)" } }, d.prompt),
              h("span", { className: "detail", style: { color: "var(--text-primary)" } }, d.choice)));
        })) : null];
  } else {
    // Written like a message to a colleague (owner, 2026-12-15): 「〇〇の件について」, then 「質問です。〇〇は××していいですか？」,
    // then 「こういう背景があって、こういうことが問題になっているためです」 as one paragraph — no labels — then the options.
    // The sheet's そもそも closes the message in a muted line (経緯).
    // The recommendation's reason sits under the first recommended option, where the choice is made.
    var recIdx = q.kind === "text" || !q.reason ? -1 : (q.options || []).findIndex(function (o) { return o.recommended; });
    var peek = mode ? null : (q.options || []).filter(function (o) { return o.hovered && o.look; })[0];
    var looks = peek ? [peek] : (q.options || []).filter(function (o) { return o.look && (o.picked != null ? o.picked : !!o.recommended); });
    function section(t, k, child, ht) {
      return h("div", { key: k, className: "cl-dq-section" }, h("div", { className: "detail", style: { color: "var(--text-quiet)" } }, t),
        h("div", { className: "cl-dq-look", style: { minHeight: ht } }, child));
    }
    if (q.material || looks.length) pictures = [
      q.material ? section("資料", "m", q.material, 520) : null,
      looks.map(function (o, j) { return section("「" + o.label + "」の見た目", "l" + j, o.look, 320); })];
    var because = [q.context, q.impact].filter(Boolean).join("");
    body = [h("div", { key: "msg", className: "cl-dq-message" },
        q.kicker ? h("div", { className: "detail", style: { color: "var(--text-quiet)" } }, q.kicker) : null,
        h("div", { className: "detail-strong", style: { color: "var(--text-primary)" } }, p.title || "判断"),
        h("div", { className: "title", style: { fontWeight: 600, color: "var(--text-primary)", lineHeight: 1.5 } },
          h("span", { style: { color: "var(--text-quiet)", fontWeight: 400 } }, "質問です。"), q.prompt),
        because ? h("div", { className: "detail", style: { color: "var(--text-primary)", lineHeight: 1.7 } }, because) : null,
        p.background ? h("div", { className: "detail cl-dq-history" }, "経緯: " + p.background) : null),
      q.kind === "text" ? h("div", { key: "t", className: cx("cl-decision-field detail", mode && "is-shaded") }, "任意(空なら agent が決める)") :
        (q.options || []).map(function (o, j) {
          var on = !mode && !q.own && (o.picked != null ? o.picked : !!o.recommended);
          var glyph = p.decided && on ? "checkmark" : q.kind === "multi" ? (on ? "checkmark.square.fill" : "square") : (on ? "largecircle.fill.circle" : "circle");
          return h("div", { key: j, className: cx("cl-decision-option", on && "is-on", on && p.decided && "is-decided", p.decided && !on && "is-shaded", o.hovered && !mode && "is-hover", mode && "is-shaded") },
            h("span", { style: { color: p.decided && on ? "var(--success)" : on ? "var(--text-primary)" : "var(--text-quiet)", paddingTop: 1 } }, h(C.Icon, { name: glyph, size: 12, weight: p.decided && on ? 2.6 : undefined })),
            h("div", { style: { flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 8 } },
              h("div", { className: "cl-row-gap", style: { gap: 8 } }, h("span", { className: "detail", style: { color: "var(--text-primary)" } }, o.label),
                o.recommended ? h("span", { className: "cl-recommend" }, "推奨") : null),
              o.detail ? h("div", { className: "detail", style: { color: "var(--text-quiet)" } }, o.detail) : null,
              j === recIdx ? h("div", { className: "detail", style: { color: "var(--success)" } }, "推奨の理由: " + q.reason) : null));
        }),
      // The third answer (owner, 2026-12-21): none of the agent's options; picking it turns 補足 into the answer field.
      q.kind === "text" ? null : h("div", { key: "own", className: cx("cl-decision-option", q.own && !mode && "is-on", (mode || p.decided && !q.own) && "is-shaded") },
        h("span", { style: { color: q.own && !mode ? "var(--text-primary)" : "var(--text-quiet)", paddingTop: 1 } }, h(C.Icon, { name: q.own && !mode ? "largecircle.fill.circle" : "circle", size: 12 })),
        h("div", { style: { flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 8 } },
          h("span", { className: "detail", style: { color: "var(--text-primary)" } }, "自分の答え"),
          h("div", { className: "detail", style: { color: "var(--text-quiet)" } }, "どの選択肢でもない答えを下に書く"))),
      q.kind === "text" ? null : h("div", { key: "n", className: cx("cl-decision-field detail", mode && "is-shaded") }, q.own && !mode ? "答えを書く" : "補足(任意)"),
      q.reason && recIdx < 0 ? h("div", { key: "r", className: "cl-dq-why" }, note("推奨の理由", q.reason, "var(--success)")) : null,
      q.thread && q.thread.length ? h("div", { key: "th", className: "cl-dq-thread" }, q.thread.map(function (m, i) {
        return h("div", { key: i, className: cx("cl-dq-msg", m.owner && "is-owner") },
          h("div", { className: "detail", style: { color: "var(--text-quiet)" } }, m.owner ? "あなた" : "agent"),
          h("div", { className: "detail", style: { color: "var(--text-primary)" } }, m.text));
      })) : null,
      mode === "consult" ? h("div", { key: "f", className: "detail", style: { color: "var(--text-quiet)" } }, "この問について agent に聞く(送ると列の最後に回ります)") : null,
      mode === "sendBack" ? [h("div", { key: "f", className: "detail", style: { color: "var(--text-quiet)" } }, "突き返す理由(agent が問を書き直して出し直します)"),
        h("div", { key: "rc", className: "cl-row-gap", style: { gap: 8, flexWrap: "wrap" } }, DQ_REASONS.map(rchip), rchip(DQ_DELEGATE))] : null,
      mode ? h("div", { key: "d", className: "cl-decision-field detail", style: p.draft ? { color: "var(--text-primary)" } : null },
        p.draft || (mode === "consult" ? "例: B にしたら何が変わる?" : "理由(任意)")) : null];
  }
  var foot = !q ? null : mode === "consult" ? [btn("やめる"), h("span", { key: "s", style: { flex: 1 } }), btn("送って次の問へ", "var(--text-primary)")]
    : mode === "sendBack" ? [btn("やめる"), h("span", { key: "s", style: { flex: 1 } }), btn("突き返して次の問へ", "var(--danger)")]
    : p.decided ? [h("span", { key: "s", style: { flex: 1 } }), h("span", { key: "d", className: "cl-dq-btn detail-strong is-fill is-decided" }, h(C.Icon, { name: "checkmark", size: 11, weight: 2.6 }), "決めました")]
    : [btn("この問について聞く"), btn("突き返す"), h("span", { key: "s", style: { flex: 1 } }),
      h("span", { key: "go", className: "cl-dq-btn detail-strong is-fill", style: { background: "var(--text-primary)" } }, "これで決める", h("span", { className: "cl-dq-key" }, "⌘↩"))];
  return h("div", { className: cx("cl-decision", pictures && "has-pictures"), style: p.style },
    h("div", { className: "cl-decision-head" },
      h("div", { className: "cl-row-gap", style: { gap: 8 } }, h("span", { className: "cl-dot", style: { background: owed ? "var(--attention)" : "var(--text-quiet)" } }),
        h("span", { className: "detail cl-tabular", style: { flex: 1, color: "var(--text-quiet)" } }, done + " / " + qs.length + " 決めた"),
        p.finished ? null : h("span", { className: "detail", style: { color: "var(--text-quiet)", padding: "0 6px" } }, "見送る"),
        h("span", { style: { color: "var(--text-quiet)" } }, h(C.Icon, { name: "xmark", size: 11 }))),
      qs.length ? h("div", { className: "cl-dq-progress" }, qs.map(seg)) : null,
      qs.length ? h("div", { className: "cl-dq-queue" }, qs.map(chip)) : null),
    h("div", { className: "cl-decision-row" },
      h("div", { className: "cl-decision-main" },
        h("div", { className: "cl-decision-body" }, body),
        foot ? h("div", { className: "cl-decision-foot" }, foot) : null),
      pictures ? h("div", { className: "cl-decision-pictures" }, pictures) : null));
};

// FindPanel (ClairFindBar.swift): chrome-raised card at radius-card with a line-strong edge, 8 pt in from the pane's corner.
// 200 pt canvas inputs (ring when focused), Aa / .* toggles, the count, ↑ ↓ ×, and the replace row.
C.FindBar = function FindBar(p) {
  function tog(t, on) { return h("span", { className: cx("cl-find-toggle", on && "is-on") }, t); }
  function btn(n) { return h("span", { className: "cl-find-btn" }, h(C.Icon, { name: n, size: 12 })); }
  return h("div", { className: "cl-find detail" },
    p.replace != null ? h("span", { className: "cl-find-chevron" }, h(C.Icon, { name: p.replaceOpen ? "chevron.down" : "chevron.right", size: 11, weight: 2.2 })) : null,
    h("div", { className: "cl-find-rows" },
      h("div", { className: "cl-row-gap", style: { gap: 4 } },
        h("span", { className: "cl-find-input is-focused", style: { color: p.query ? "var(--text-primary)" : "var(--text-quiet)" } }, p.query || "検索"),
        p.options === false ? null : tog("Aa", p.caseSensitive), p.options === false ? null : tog(".*", p.regex),
        h("span", { className: "cl-tabular", style: { minWidth: 56, color: "var(--text-quiet)" } }, p.status || ""),
        btn("chevron.up"), btn("chevron.down"), btn("xmark")),
      p.replace != null && p.replaceOpen ? h("div", { className: "cl-row-gap", style: { gap: 4 } },
        h("span", { className: "cl-find-input", style: { color: p.replace ? "var(--text-primary)" : "var(--text-quiet)" } }, p.replace || "置換"),
        h("span", { className: "cl-find-text" }, "置換"), h("span", { className: "cl-find-text" }, "すべて置換")) : null));
};

// The editor's raised popups (LanguagePopupView, CompletionList): chrome-raised at radius-card with a line-strong edge.
// kind: completion | hover | signature | actions | rename. Lists use 22 pt rows with a surface-active selection.
C.EditorPopup = function EditorPopup(p) {
  var k = p.kind || "completion", body;
  if (k === "hover") body = h("pre", { className: "cl-popup-hover" }, p.text);
  else if (k === "signature") {
    body = h("div", { className: "cl-popup-sig" }, h("div", { className: "mono" }, h("span", { style: { color: "var(--text-primary)" } }, p.head),
        h("span", { style: { color: "var(--text-primary)", fontWeight: 600 } }, p.param), h("span", { style: { color: "var(--text-primary)" } }, p.tail)),
      p.doc ? h("div", { className: "detail cl-clamp4", style: { color: "var(--text-quiet)" } }, p.doc) : null);
  } else if (k === "rename") body = h("div", { className: "cl-popup-rename mono" }, p.value);
  else body = h("div", { className: "cl-popup-list" }, (p.items || []).map(function (it, i) {
    var on = i === (p.selected || 0);
    return h("div", { key: i, className: cx("cl-popup-row", on && "is-on") },
      k === "actions" ? h("span", { style: { color: "var(--text-quiet)", width: 14 } }, h(C.Icon, { name: it.icon || "lightbulb", size: 12 })) : null,
      h("span", { className: cx(k === "completion" ? "mono" : "detail", "cl-ellipsis"), style: { color: on ? "var(--text-primary)" : "var(--text-primary)" } }, it.label),
      h("span", { style: { flex: 1 } }), it.detail ? h("span", { className: "detail cl-ellipsis", style: { color: "var(--text-quiet)" } }, it.detail) : null);
  }));
  return h("div", { className: "cl-popup is-" + k, style: p.style, role: k === "hover" || k === "signature" ? "tooltip" : undefined }, body);
};

// Concierge Quick Look: a pane's live terminal over the board. Black 32 % scrim; a canvas card at radius-overlay with a
// line-strong edge; a 40 pt header (status dot, title, status · Project, ターミナルを開く, close); the terminal below.
C.QuickLook = function QuickLook(p) {
  return h("div", { className: "cl-quicklook", style: p.style },
    h("div", { className: "cl-quicklook-head" }, h("span", { className: "cl-dot", style: { width: 7, height: 7, background: p.color || "var(--attention)" } }),
      h("span", { className: "label cl-ellipsis", style: { color: "var(--text-primary)" } }, p.title),
      h("span", { className: "detail cl-ellipsis", style: { color: "var(--text-quiet)" } }, (p.status || "あなた待ち") + " · " + (p.project || "clair")),
      h("span", { style: { flex: 1 } }),
      h("span", { className: "cl-quicklook-open detail" }, h(C.Icon, { name: "arrow.up.right", size: 12 }), "ターミナルを開く"),
      h("span", { className: "cl-quicklook-close" }, h(C.Icon, { name: "xmark", size: 11, weight: 2.4 }))),
    h("div", { className: "cl-quicklook-body" }, p.live === false ? h("div", { className: "label cl-center", style: { color: "var(--text-quiet)" } }, "このペインのターミナルはもう動いていません") : p.children));
};

// CodeReviewView: comments inline under a code line. kind: thread (chrome-raised card, 解決する) | add (the 22 pt 「+ コメント」) | compose.
C.ReviewComment = function ReviewComment(p) {
  var k = p.kind || "thread";
  if (k === "add") return h("span", { className: "cl-review-add detail", style: p.style }, h(C.Icon, { name: "plus", size: 12, weight: 2.4 }), "コメント");
  if (k === "compose") return h("div", { className: "cl-review-card is-compose detail", style: p.style },
    h("span", { className: "cl-review-input", style: { color: p.draft ? "var(--text-primary)" : "var(--text-quiet)" } }, p.draft || "コメント"),
    h("span", { className: "cl-find-text" }, "追加"), h("span", { className: "cl-find-text", style: { color: "var(--text-quiet)" } }, "キャンセル"));
  return h("div", { className: "cl-review-card detail", style: p.style }, (p.comments || []).map(function (c, i) {
    return h("div", { key: i, style: { color: "var(--text-primary)" } }, c); }), h("span", { className: "cl-find-text", style: { color: "var(--text-quiet)", alignSelf: "flex-start" } }, "解決する"));
};

// ClairCrashReport.swift: after a crash the app shows a native NSAlert (system look, not Clair glass) offering a prefilled
// GitHub issue. This is a stand-in for that system alert, for laying out screens only.
C.SystemAlert = function SystemAlert(p) {
  return h("div", { className: "cl-alert", role: "alertdialog" }, h("div", { className: "cl-alert-icon" }),
    h("div", { className: "cl-alert-title" }, p.title), p.message ? h("div", { className: "cl-alert-msg" }, p.message) : null,
    h("div", { className: "cl-alert-actions" }, (p.buttons || ["OK"]).map(function (b, i) {
      return h("span", { key: i, className: cx("cl-alert-btn", i === 0 && "is-default") }, b); })));
};

// ClairPairingBootstrapView: the Mac side of pairing — a 180 pt QR code, the code, fingerprint and expiry in chrome type.
// Its strings are English in the code today (not yet localized).
C.PairingPanel = function PairingPanel(p) {
  var issued = p.issued !== false;
  return h("div", { className: "cl-pairing" }, h("div", { className: "title" }, "Pair a device"),
    h(C.Button, { variant: issued ? "normal" : "primary" }, issued ? "Issue a new code" : "Pair a device"),
    issued ? [h("div", { key: 1, className: "cl-qr", role: "img", "aria-label": "QR code" }),
      h("div", { key: 2, className: "detail mono" }, p.code || "clair-pair-7F3K-29QD"),
      h("div", { key: 3, className: "detail mono", style: { color: "var(--text-quiet)" } }, "Fingerprint: " + (p.fingerprint || "9a4c1e07b2d85f13") + "…"),
      h("div", { key: 4, className: "detail", style: { color: "var(--text-quiet)" } }, "Expires " + (p.expires || "14:32:05")),
      h("div", { key: 5, className: "detail", style: { color: "var(--text-quiet)", maxWidth: 280, textAlign: "center" } }, "Confirm this fingerprint matches the pairing device before trusting it.")] : null);
};


// ==== Content (pass 3) ============================================================================

// Editor breadcrumb (ClairEditorPane.swift `breadcrumb`): 24 pt on canvas, directories text-quiet, the file detail-strong
// text-secondary, joined by a muted ›. A click copies the relative path.
C.Breadcrumb = function Breadcrumb(p) {
  var parts = (p.path || "").split("/");
  return h("div", { className: "cl-breadcrumb detail" }, h("span", { className: "cl-breadcrumb-path" }, parts.map(function (part, i) {
    var last = i === parts.length - 1;
    return [i ? h("span", { key: "s" + i, style: { color: "var(--text-quiet)" } }, "›") : null,
      h("span", { key: i, className: last ? "detail-strong" : "", style: { color: last ? "var(--text-primary)" : "var(--text-quiet)" } }, part)];
  })), h("span", { style: { flex: 1 } }), p.closable ? h("span", { style: { color: "var(--text-primary)" } }, h(C.Icon, { name: "xmark", size: 12 })) : null);
};

// One line of code: a string, or a list of [token, text] where token is kw | type | func | string | number | comment | bright.
function codeSpans(line) {
  if (typeof line === "string") return line;
  return line.map(function (seg, i) { return h("span", { key: i, className: seg[0] ? "cl-tok-" + seg[0] : undefined }, seg[1]); });
}

// The editor (ClairEditorPane.swift EditorStyle + ClairEditorView): 12 pt mono on 19 pt rows, on canvas. The gutter is a
// 16 pt breakpoint column (danger dots) and a 54 pt number column (line-number, the caret's line text-tertiary).
// The debugger's stopped line is debug-blue at 14 %; a selection is debug-blue at 30 %. Diagnostics underline in
// danger / attention. lines: string | [token, text][]; marks: {line: "error"|"warning"} ; breakpoints: [line].
// minimap (EditorMinimapView, on by default): 76 pt on the right, 2 pt per line, each run of non-blank text a bar in its
// token colour at 55 %, the caret's row white 40 %, the viewport slider white 6 %.
function Minimap(p) {
  var bars = [];
  (p.lines || []).forEach(function (l, i) {
    var col = 0;
    (typeof l === "string" ? [["", l]] : l).forEach(function (seg) {
      String(seg[1]).replace(/\S+/g, function (run, at) {
        var x = col + at; if (x < 64) bars.push(h("i", { key: bars.length, className: seg[0] ? "cl-tok-" + seg[0] : undefined,
          style: { top: i * 2, left: 6 + x, width: Math.min(run.length, 64 - x) } }));
        return run;
      });
      col += String(seg[1]).length;
    });
  });
  var caret = p.caret ? h("b", { style: { top: (p.caret - (p.start || 1)) * 2, left: 6, width: 64 } }) : null;
  return h("div", { className: "cl-minimap", "aria-hidden": "true" }, h("div", { className: "cl-minimap-bars" }, bars), caret,
    h("span", { className: "cl-minimap-slider", style: { height: (p.visible || 40) * 2 } }));
}
C.CodeView = function CodeView(p) {
  var start = p.start || 1, bps = p.breakpoints || [], marks = p.marks || {};
  return h("div", { className: cx("cl-code", p.minimap && "has-minimap"), style: p.style }, p.minimap ? h(Minimap, p) : null, (p.lines || []).map(function (l, i) {
    var n = start + i, cur = n === p.caret, stopped = n === p.debugLine, sel = (p.selected || []).indexOf(n) >= 0;
    return h("div", { key: i, className: cx("cl-code-row", stopped && "is-stopped", sel && "is-selected") },
      h("span", { className: "cl-code-bp" }, bps.indexOf(n) >= 0 ? h("span", { className: "cl-code-bp-dot" }) : null),
      p.numbers === false ? null : h("span", { className: "cl-code-num", style: { color: cur ? "var(--text-quiet)" : "var(--line-number)" } }, n),
      h("span", { className: cx("cl-code-text", marks[n] && "is-" + marks[n]) }, codeSpans(l), cur && p.caretCol != null ? h("span", { className: "cl-caret" }) : null));
  }));
};

// DiffView (ClairReviewViews.swift): a 32 pt header (file icon, mono path, +N −N, the side pill, then actions) over editor
// metrics — 19 pt rows, two 44 pt number gutters, a coloured + / − and the line wash at 10 % (success / danger).
// rows: {k: "+"|"-"|" "|"@@"|"fold", old, new, text}.
C.DiffView = function DiffView(p) {
  var rows = p.rows || [], add = rows.filter(function (r) { return r.k === "+"; }).length, del = rows.filter(function (r) { return r.k === "-"; }).length;
  var side = p.side || "変更", staged = p.staged;
  return h("div", { className: "cl-diff", style: p.style },
    p.header === false ? null : h("div", { className: "cl-diff-head" },
      h(C.FileIcon, { path: p.path || "", size: 12, ink: "var(--text-quiet)" }),
      h("span", { className: "mono cl-ellipsis", style: { color: "var(--text-primary)" } }, p.path),
      add + del ? h("span", { className: "mono" }, h("span", { style: { color: "var(--success)" } }, "+" + add), " ", h("span", { style: { color: "var(--danger)" } }, "−" + del)) : null,
      h("span", { style: { flex: 1 } }),
      h("span", { className: "cl-side-pill", style: { "--tint": staged ? "var(--success)" : "var(--text-quiet)" } }, side),
      h("span", { className: "cl-find-text detail" }, h(C.Icon, { name: "square.split.2x1", size: 13 })), h("span", { className: "cl-find-text detail" }, "全文脈"),
      h("span", { className: "detail", style: { color: "var(--text-quiet)" } }, "1/" + Math.max(1, rows.filter(function (r) { return r.k === "@@"; }).length)),
      h("span", { className: "cl-find-btn", style: { color: "var(--text-primary)" } }, h(C.Icon, { name: "chevron.up", size: 12 })),
      h("span", { className: "cl-find-btn", style: { color: "var(--text-primary)" } }, h(C.Icon, { name: "chevron.down", size: 12 })),
      h("span", { className: "cl-find-btn", style: { color: "var(--text-primary)" } }, h(C.Icon, { name: "xmark", size: 12 }))),
    h("div", { className: "cl-diff-body" }, rows.map(function (r, i) {
      if (r.k === "fold") return h("div", { key: i, className: "cl-diff-fold detail" }, "⋯ 変更のない " + r.count + " 行を表示");
      var tint = r.k === "+" ? "cl-diff-add" : r.k === "-" ? "cl-diff-del" : "";
      return h("div", { key: i, className: cx("cl-diff-row", tint) },
        h("span", { className: "cl-diff-num", style: { background: r.k === "-" ? "transparent" : "var(--canvas)" } }, r.old || ""),
        h("span", { className: "cl-diff-num" }, r.new || ""),
        r.k === "@@" ? h("span", { className: "cl-diff-text", style: { color: "var(--text-quiet)" } }, r.text) :
          h("span", { className: "cl-diff-text" }, h("span", { className: "cl-diff-sign", style: { color: r.k === "+" ? "var(--success)" : "var(--danger)" } }, r.k === "+" ? "+" : r.k === "-" ? "−" : " "), codeSpans(r.text)));
    })));
};

// The terminal (Ghostty): the user's terminal font on canvas. A stand-in that renders lines as given.
C.Terminal = function Terminal(p) {
  return h("pre", { className: "cl-terminal", style: p.style }, (p.lines || []).map(function (l, i) {
    return h("div", { key: i }, typeof l === "string" ? l : l.map(function (s, j) { return h("span", { key: j, style: { color: s[0] } }, s[1]); }));
  }));
};

// Chat transcript (ClairClaudeChatView.swift ChatTranscriptView): 13 pt (editor size + 1) on chat-ground, as wide as the pane,
// everything left-aligned like an IDE agent panel. kind: user (a chat-card at radius-card with a chat-line edge) |
// assistant (bubble-less Markdown) | tools (one plain line, no card) |
// thinking (folded) | status (a chat-island capsule) | working (the ✳ line while a turn runs).
C.ChatTurn = function ChatTurn(p) {
  var k = p.kind || "assistant";
  if (k === "user") return h("div", { className: "cl-chat-user" }, h("div", { className: "cl-chat-bubble" }, p.text));
  if (k === "status") return h("div", { className: "cl-chat-status" }, h("span", { style: { color: p.error ? "var(--danger)" : "var(--text-quiet)" } }, p.text));
  if (k === "thinking") return h("div", { className: "cl-chat-fold" }, h(C.Icon, { name: "chevron.right", size: 8, weight: 2.6 }), p.title || "途中経過 1 件");
  if (k === "working") return h("div", { className: "cl-chat-working" }, h("span", { style: { color: "var(--attention)" } }, h(C.Icon, { name: "asterisk", size: 15, weight: 2.6 })),
    h("span", { style: { color: "var(--text-primary)" } }, p.text || "考えています…"), h("span", { className: "cl-tabular", style: { color: "var(--text-quiet)" } }, (p.elapsed || "12秒") + " · Esc で止める"));
  if (k === "tools") {
    var failed = (p.tools || []).some(function (t) { return t.error; });
    return h("div", { className: "cl-chat-tools" },
      h("div", { className: "cl-chat-tools-head" }, h("span", { style: { width: 14, color: failed ? "var(--danger)" : "var(--success)" } }, h(C.Icon, { name: failed ? "exclamationmark.circle" : "checkmark", size: 10, weight: 3 })),
        h("span", { style: { flex: 1, color: "var(--text-primary)" } }, p.summary || "ツールを使いました"), h(C.Icon, { name: p.open ? "chevron.down" : "chevron.right", size: 8, weight: 2.6, style: { color: "var(--text-quiet)" } })),
      p.open ? (p.tools || []).map(function (t, i) {
        return h("div", { key: i, className: "cl-chat-tool" }, h("span", { style: { width: 14, color: t.error ? "var(--danger)" : "var(--text-quiet)" } }, h(C.Icon, { name: t.icon || "terminal", size: 11 })),
          h("span", { style: { fontWeight: 600, color: "var(--text-primary)" } }, t.name), h("span", { className: "cl-ellipsis cl-chat-tool-arg" }, t.summary));
      }) : null);
  }
  return h("div", { className: "cl-chat-assistant" }, (p.paragraphs || [p.text]).map(function (t, i) { return h("p", { key: i }, t); }));
};

// The chat composer: a chat-well at radius-card with a chat-line edge. The input (16 pt, the chat type), then + (attach), the mode,
// context, model and the send circle (chat-ink, or a stop square while a turn runs).
C.ChatComposer = function ChatComposer(p) {
  return h("div", { className: "cl-composer", style: p.style },
    h("div", { className: "cl-composer-input", style: { color: p.text ? "var(--text-primary)" : "var(--text-quiet)" } }, p.text || p.placeholder || "何を進めますか？"),
    h("div", { className: "cl-composer-row" },
      h("span", { className: "cl-composer-plus" }, h(C.Icon, { name: "plus", size: 15, weight: 2.2 })),
      h("span", { className: "cl-composer-chip" }, h(C.Icon, { name: "hand.raised", size: 13 }), p.mode || "毎回聞く", h("span", { className: "cl-composer-kbd" }, "⇧⇥")),
      h("span", { style: { flex: 1 } }),
      h("span", { className: "cl-composer-chip", style: { color: "var(--text-quiet)" } }, p.context || "12%"),
      h("span", { className: "cl-composer-chip" }, p.model || "Opus", h("span", { style: { color: "var(--text-quiet)" } }, "·"), p.effort || "高", h(C.Icon, { name: "chevron.down", size: 8, weight: 3 })),
      p.running ? h("span", { className: "cl-composer-send is-stop" }, h("span", null)) :
        h("span", { className: cx("cl-composer-send", p.text && "is-ok") }, h(C.Icon, { name: "arrow.up", size: 14, weight: 3 }))));
};

// An agent row in the エージェント panel (ADR-0036, ReviewViews sessionRow): a 30 pt rounded tile with the provider's mark
// (its tint at 16 %), a 10 pt state dot ringed in panel — あなた待ち attention, 作業中 success (pulsing), 完了・未読 white
// (title bold), 止まった danger, 待機 none — then what it is doing, the elapsed time and a detail line.
C.AgentRow = function AgentRow(p) {
  var st = p.state || "idle";
  var dot = { waiting: "var(--attention)", working: "var(--success)", done: "var(--text-primary)", stopped: "var(--danger)" }[st];
  var detailInk = st === "waiting" ? "var(--attention)" : st === "stopped" ? "var(--danger)" : "var(--text-quiet)";
  return h("div", { className: cx("cl-agent-row", p.selected && "is-selected") },
    h("span", { className: "cl-agent-tile", style: { background: p.provider ? "color-mix(in srgb, var(--provider-claude) 16%, transparent)" : "var(--surface-active)" } },
      p.provider ? h(C.ProviderIcon, { provider: p.provider, size: 16 }) : h("span", { style: { color: "var(--text-quiet)" } }, h(C.Icon, { name: "terminal", size: 14 })),
      dot ? h("span", { className: cx("cl-agent-dot", st === "working" && "is-pulse"), style: { background: dot } }) : null),
    h("span", { className: "cl-agent-text" },
      h("span", { className: "cl-row-gap", style: { gap: 8 } }, h("span", { className: cx(st === "done" ? "label-strong" : "label", "cl-ellipsis"), style: { flex: 1, color: "var(--text-primary)" } }, p.title),
        p.elapsed ? h("span", { className: "detail cl-tabular", style: { color: "var(--text-quiet)" } }, p.elapsed) : null),
      h("span", { className: "detail cl-ellipsis", style: { color: detailInk } }, p.detail)));
};

// The board (ClairConciergeViews.swift TodoBoardView). A column: a mono head and count, cards 6 apart in a wash-soft well
// at radius-overlay. Columns: Inbox, 実行中, 判断待ち, 完了, 未完了.
C.BoardColumn = function BoardColumn(p) {
  var kids = window.React.Children.toArray(p.children);
  return h("section", { className: "cl-board-col", style: Object.assign({ width: p.width || 260 }, p.style) },
    h("div", { className: "cl-board-head" }, h("span", { className: "detail mono-face", style: { color: "var(--text-quiet)" } }, p.title),
      h("span", { className: "mono", style: { color: "var(--text-quiet)" } }, p.count != null ? p.count : kids.length)),
    h("div", { className: "cl-board-well" }, kids));
};

// A card: the title (sidebar), its state dot and label · Project, the agent's last screen lines (9 pt mono in a wash-soft
// box) or, when finished, 結果 / 理由 / 判断, then 判断する(N 問) or 実行. Waiting cards wear a 2 pt attention ring;
// the selected card is surface-active with a line-ring edge.
// What Clair read of the card's PR (`gh pr view`): the label and colour of its CI, or that it merged or closed.
var CI = { passing: ["CI 通過", "var(--success)"], failing: ["CI 失敗", "var(--danger)"], pending: ["CI 実行中", "var(--attention)"],
  none: ["CI なし", "var(--text-quiet)"], merged: ["マージ済み", "var(--debug-blue)"], closed: ["閉じた", "var(--text-quiet)"] };
C.BoardCard = function BoardCard(p) {
  var lab = { running: ["実行中", "var(--success)"], blocked: [p.asking ? "判断待ち" : "承認待ち", "var(--attention)"], done: ["完了", "var(--text-quiet)"], failed: ["未完了", "var(--danger)"] }[p.state];
  var finished = p.state === "done" || p.state === "failed";
  return h("div", { className: cx("cl-board-card", p.selected && "is-selected", p.state === "blocked" && "is-waiting") },
    h("div", { className: "cl-row-gap", style: { alignItems: "flex-start", gap: 8 } },
      h("span", { className: "label", style: { flex: 1, color: p.state === "done" ? "var(--text-quiet)" : "var(--text-primary)" } }, p.title),
      p.agent ? h("span", { className: "cl-board-open" }, h(C.Icon, { name: "arrow.up.right", size: 12 })) : null),
    h("div", { className: "detail cl-row-gap", style: { gap: 8, color: "var(--text-quiet)" } },
      lab ? [h("span", { key: 1, className: "cl-dot", style: { background: lab[1] } }), h("span", { key: 2, style: { color: lab[1] === "var(--text-quiet)" ? "var(--text-quiet)" : lab[1] } }, lab[0])] : null,
      p.project ? h("span", null, lab ? "· " + p.project : p.project) : null),
    finished ? h("div", { className: "cl-board-result detail" }, [
      ["結果", p.state === "done" ? "完了" : "未完了", p.state === "done" ? "var(--text-primary)" : "var(--danger)"],
      [p.state === "done" ? "内容" : "理由", p.note || "—", p.note ? "var(--text-primary)" : "var(--text-quiet)"],
      p.checked ? ["確認", p.checked, "var(--text-primary)"] : null,
      p.output ? ["成果物", p.output, "var(--text-primary)"] : null,
      p.pr ? ["PR", p.pr + " · " + (CI[p.ci] || CI.none)[0], (CI[p.ci] || CI.none)[1]] : null,
      p.pending != null ? ["未了", p.pending || "なし", p.pending ? "var(--attention)" : "var(--text-quiet)"] : null,
      ["判断", p.asking ? "要(" + p.asking + " 問)" : "不要", p.asking ? "var(--attention)" : "var(--text-quiet)"]
    ].filter(Boolean).map(function (r) { return [h("span", { key: r[0] }, r[0]), h("span", { key: r[0] + "v", style: { color: r[2] } }, r[1])]; }))
      : p.screen ? h("pre", { className: "cl-board-screen" }, p.screen) : null,
    p.asking && !finished ? h("span", { className: "cl-board-action detail" }, "判断する(" + p.asking + " 問)") : null,
    !p.state ? h("span", { className: "cl-board-action detail" }, "実行") : null);
};

// The board's header filter chip: a hairline chip, filled (wash-strongest, line-ring) while it narrows the board.
C.BoardChip = function BoardChip(p) {
  return h("span", { className: cx("cl-board-chip detail", p.on && "is-on") }, p.dot ? h("span", { className: "cl-dot", style: { background: p.dot } }) : null, p.children,
    p.count != null ? h("span", { className: "mono", style: { color: "var(--text-quiet)" } }, p.count) : null,
    p.menu ? h(C.Icon, { name: "chevron.down", size: 8, weight: 3, style: { color: "var(--text-quiet)" } }) : null);
};

// CommitGraphPane: 32 pt rows; 12 pt lanes coloured from debug-blue and the code palette; the node 3.5 (4.5 and ringed in
// text-primary for HEAD); the short hash mono muted; refs in surface-active chips (tags in code-type); subject; author · date.
var LANES = ["var(--debug-blue)", "var(--code-string)", "var(--code-keyword)", "var(--code-type)", "var(--code-func)", "var(--code-number)", "var(--danger)"];
C.CommitRow = function CommitRow(p) {
  var lanes = p.lanes || 1, lane = p.lane || 0, w = lanes * 12, mid = 16;
  function x(l) { return l * 12 + 6; }
  var paths = [];
  (p.passing || []).forEach(function (l) { paths.push(h("line", { key: "p" + l, x1: x(l), y1: 0, x2: x(l), y2: 32, stroke: LANES[l % 7], strokeWidth: 1.5 })); });
  if (!p.first) paths.push(h("line", { key: "in", x1: x(lane), y1: 0, x2: x(lane), y2: mid, stroke: LANES[lane % 7], strokeWidth: 1.5 }));
  (p.merges || []).forEach(function (l) { paths.push(h("line", { key: "f" + l, x1: x(l), y1: 0, x2: x(lane), y2: mid, stroke: LANES[l % 7], strokeWidth: 1.5 })); });
  (p.parents || (p.last ? [] : [lane])).forEach(function (l) { paths.push(h("line", { key: "o" + l, x1: x(lane), y1: mid, x2: x(l), y2: 32, stroke: LANES[l % 7], strokeWidth: 1.5 })); });
  var r = p.head ? 4.5 : 3.5;
  return h("div", { className: cx("cl-commit", p.selected && "is-selected") },
    h("svg", { width: w, height: 32, "aria-hidden": "true", style: { flexShrink: 0 } }, paths,
      h("circle", { cx: x(lane), cy: mid, r: r, fill: LANES[lane % 7] }), p.head ? h("circle", { cx: x(lane), cy: mid, r: r + 2, fill: "none", stroke: "var(--text-primary)", strokeWidth: 1 }) : null),
    h("span", { className: "mono", style: { color: "var(--text-quiet)" } }, p.hash),
    (p.refs || []).map(function (ref) { return h("span", { key: ref, className: "cl-ref detail-strong", style: { color: ref.indexOf("tag: ") === 0 ? "var(--code-type)" : "var(--text-primary)" } }, ref); }),
    h("span", { className: cx(p.head ? "detail-strong" : "detail", "cl-ellipsis"), style: { color: p.selected ? "var(--text-primary)" : "var(--text-primary)" } }, p.subject),
    h("span", { style: { flex: 1, minWidth: 8 } }),
    h("span", { className: "detail cl-ellipsis", style: { color: "var(--text-quiet)" } }, p.author + " · " + p.date));
};

// FileBrowserView: 260 pt columns split by line-hairline-faint; 26 pt rows inset 6 with the file icon, the name (sidebar),
// the short date and a folder chevron. Selected is surface-active; the folder on the open path is surface-hover.
// rows: {name, folder, date, selected, trail, hidden}.
C.FileColumn = function FileColumn(p) {
  return h("div", { className: "cl-fb-col" }, (p.rows || []).map(function (r, i) {
    return h("div", { key: i, className: "cl-fb-row", style: { background: r.selected ? "var(--surface-active)" : r.trail ? "var(--surface-hover)" : "transparent" } },
      h("span", { style: { width: 14, display: "inline-flex", justifyContent: "center" } }, h(C.FileIcon, { path: r.name, folder: r.folder, size: 12, ink: "var(--text-quiet)" })),
      h("span", { className: "label cl-ellipsis", style: { flex: 1, color: r.hidden ? "var(--text-quiet)" : r.selected || r.trail ? "var(--text-primary)" : "var(--text-primary)" } }, r.name),
      r.date ? h("span", { className: "detail cl-tabular", style: { color: "var(--text-quiet)" } }, r.date) : null,
      h("span", { style: { color: "var(--text-quiet)", opacity: r.folder ? 1 : 0 } }, h(C.Icon, { name: "chevron.right", size: 8, weight: 3 })));
  }), p.note ? h("div", { className: "detail", style: { padding: "0 16px", height: 26, display: "flex", alignItems: "center", color: "var(--text-quiet)" } }, p.note) : null);
};

// HTMLToolsGallery: an adaptive grid of cards (min 240, 16 apart). A card: the live page at 150 pt, a hairline-soft rule,
// then the mode glyph, the name (sidebar) and 標準 / マイツール, on canvas at radius-card with a line-strong edge.
C.HTMLToolCard = function HTMLToolCard(p) {
  return h("div", { className: "cl-tool-card", style: p.style },
    h("div", { className: "cl-tool-preview" }, p.children || h("div", { className: "detail cl-center", style: { color: "var(--text-quiet)" } }, "HTML")),
    h("div", { className: "cl-tool-foot" }, h("span", { style: { color: "var(--text-quiet)" } }, h(C.Icon, { name: "hammer", size: 13 })),
      h("span", { className: "label cl-ellipsis", style: { flex: 1, color: "var(--text-primary)" } }, p.name),
      h("span", { className: "detail", style: { color: "var(--text-quiet)" } }, p.builtin ? "標準" : "マイツール")));
};

// HomeView: an editor pane with nothing open. The app mark (88 pt, the icon's four squares in its three blues) and
// the shortcut rows (title right-aligned 150, keys text-tertiary 60).
C.Home = function Home(p) {
  var rows = p.rows || [["コマンドパレット", "⇧⌘P"], ["ファイルを開く", "⌘P"], ["フォルダを開く", "⌘O"], ["新しいターミナル", "⌃`"], ["新しいチャット", "⌃⌘N"]];
  return h("div", { className: "cl-home", style: p.style },
    h("svg", { width: 88, height: 88, viewBox: "0 0 20 20", "aria-hidden": "true" },
      h("rect", { x: 0, y: 0, width: 10, height: 10, rx: 2.2, fill: "rgb(46,158,255)" }), h("rect", { x: 13, y: 0, width: 7, height: 6, rx: 1.32, fill: "rgb(13,120,217)" }),
      h("rect", { x: 0, y: 14, width: 7, height: 6, rx: 1.32, fill: "rgb(13,120,217)" }), h("rect", { x: 10, y: 10, width: 10, height: 10, rx: 2.2, fill: "rgb(105,196,255)" })),
    h("div", { className: "detail" }, rows.map(function (r) {
      return h("div", { key: r[0], className: "cl-home-row" }, h("span", { style: { width: 150, textAlign: "right", color: "var(--text-primary)" } }, r[0]),
        h("span", { style: { width: 60, color: "var(--text-quiet)" } }, r[1]));
    })));
};

// PaneMinimap: when the pane area is wider than the window (panes held at 280 pt), the bottom scroller is hidden and this
// takes its place. A pointer at the window's top-right edge slides a glass tab in from the right ("peek"); a click opens the
// map ("open"): every pane drawn to scale as a canvas tile, the visible part framed. Drag the frame, or swipe / wheel over
// the map, to scroll the area; once scrolling stops it slides back out to the right.
// panes: [{x, y, w, h, icon, focused}] as fractions of the whole pane area; view: {x, w} likewise.
C.PaneMinimap = function PaneMinimap(p) {
  var open = p.state === "open", ratio = p.ratio || 0.6, view = p.view || { x: 0, w: 0.5 };
  var tab = h("span", { className: "cl-pminimap-tab", "aria-label": "ペインの全体を見る", role: "button" },
    h(C.Icon, { name: "rectangle.split.3x1", size: 13 }));
  if (!open) return h("div", { className: "cl-pminimap", style: p.style }, h(C.GlassPanel, { variant: "sheet", className: "cl-pminimap-peek" }, tab));
  return h("div", { className: "cl-pminimap", style: p.style },
    h(C.GlassPanel, { variant: "sheet", className: "cl-pminimap-sheet" },
      h("div", { className: "cl-pminimap-map", style: { height: Math.round(220 * ratio) } },
        (p.panes || []).map(function (q, i) {
          return h("div", { key: i, className: cx("cl-pminimap-pane", q.focused && "is-focused"),
            style: { left: q.x * 100 + "%", top: q.y * 100 + "%", width: q.w * 100 + "%", height: q.h * 100 + "%" } },
            q.icon ? h(C.Icon, { name: q.icon, size: 13 }) : null);
        }),
        h("div", { className: "cl-pminimap-view", style: { left: view.x * 100 + "%", width: view.w * 100 + "%" } }))));
};

// ---- Mate (ClairMateViews.swift) ------------------------------------------------------------------
// MateAvatar: a Project's Mate (canvas round 6, 48 目だけ). A rounded square in the Project's group colour with eyes only: no mouth,
// no ornament. The eyes say the state (done ^ ^ with blush, blocked open, running lines, failed ×, idle closed); the name's
// FNV-1a hash picks the open eyes' shape (round, tall, wide) and, with no group colour, one of the five colours.
function nameHash(s) { var n = 2166136261; for (var i = 0; i < s.length; i++) { n ^= s.charCodeAt(i); n = Math.imul(n, 16777619); } return n >>> 0; }
var MATE_INK = "#1e2227";
C.MateAvatar = function MateAvatar(p) {
  var size = p.size || 32, name = p.name || "";
  if (p.person) return h("span", { className: "cl-mate-avatar is-person", "aria-hidden": "true",
    style: { width: size, height: size, fontSize: Math.round(size * 0.42) } }, name.slice(0, 1).toUpperCase());
  var n = nameHash(name), color = p.color || ["blue", "green", "amber", "red", "purple"][n % 5], shape = n % 3;
  var st = { running: "work", blocked: "ask", failed: "fail", done: "done" }[p.state] || "idle";
  var line = { stroke: MATE_INK, fill: "none", strokeLinecap: "round", strokeLinejoin: "round" };
  var eyes = [13.5, 26.5].map(function (x) {
    if (st === "ask") return h("g", { key: x }, h("ellipse", { cx: x, cy: 20, rx: [4, 3.2, 4.6][shape], ry: [4, 5.2, 3.4][shape], fill: MATE_INK }),
      h("circle", { cx: x + 1.4, cy: 18.4, r: 1.4, fill: "#fff" }));
    var d = st === "done" ? "M" + (x - 4.25) + " 22l4.25 -4.25 4.25 4.25" : st === "work" ? "M" + (x - 4.25) + " 20h8.5"
      : st === "fail" ? "M" + (x - 3.25) + " 16.75l6.5 6.5m0 -6.5l-6.5 6.5" : "M" + (x - 3.75) + " 20q3.75 3.25 7.5 0";
    return h("path", Object.assign({ key: x, d: d, strokeWidth: st === "work" ? 3.5 : st === "done" ? 3 : 2.8 }, line));
  });
  var blush = st === "done" ? [8.5, 31.5].map(function (x) { return h("circle", { key: "b" + x, cx: x, cy: 25.6, r: 2.75, fill: "#f0a0a6", opacity: 0.55 }); }) : null;
  return h("span", { className: "cl-mate-avatar", "aria-hidden": "true", style: { width: size, height: size } },
    h("svg", { width: size, height: size, viewBox: "0 0 40 40" }, h("rect", { width: 40, height: 40, rx: 9, fill: groupColor(color, 1) }), eyes, blush));
};

// The words for where a request stands, each in its colour. Nothing else carries the state: no ground, no frame.
var MATE_STATE = { inbox: ["未着手", "var(--text-quiet)"], running: ["作業中", "var(--success)"], blocked: ["あなた待ち", "var(--attention)"],
  done: ["完了", "var(--text-quiet)"], failed: ["止まった", "var(--danger)"] };
function quiet(cls, text) { return h("span", { className: cls }, text); }
C.MateState = function MateState(p) {
  var s = MATE_STATE[p.state] || MATE_STATE.inbox;
  return h("span", { className: "cl-mate-state detail-strong", style: { color: s[1] } }, s[0]);
};

// faceRow: a request in the list. `ask` ({lead, text, options}) is a row that waits on the owner or stopped: the lead in its
// colour, up to three lines, and the answers under it. `provider` is an agent started by hand; `folded` is the narrow list.
C.MateRow = function MateRow(p) {
  var ask = p.ask, s = MATE_STATE[p.state], tint = p.unread ? "var(--text-primary)" : p.state === "blocked" || p.state === "failed" ? s[1] : null;
  var face = p.provider ? h("span", { className: "cl-mate-provider", style: { background: /claude/i.test(p.provider) ? "color-mix(in srgb, var(--provider-claude) 16%, transparent)" : "var(--wash-soft)" } }, h(C.ProviderIcon, { provider: p.provider, size: 20 }))
    : h(C.MateAvatar, { name: p.project || p.who || "", color: p.color, state: p.state, size: 32 });
  return h("div", { role: ask ? "group" : "button", tabIndex: 0, "aria-current": p.selected ? "true" : undefined, "aria-label": p.folded ? p.title + " " + (p.time || "") : undefined,
    className: cx("cl-mate-row", p.selected && "is-selected", ask && "is-ask", p.folded && "is-folded") },
    h("span", { className: "cl-mate-face" }, face, p.folded && tint ? h("i", { style: { background: tint } }) : null),
    p.folded ? null : h("div", { className: "cl-mate-words" },
      h("div", { className: "cl-mate-title" }, h("span", { className: cx("cl-ellipsis", p.unread || ask ? "label-strong" : "label") }, p.title),
        h("span", { style: { flex: 1 } }), p.unread ? h("i", { className: "cl-mate-unread", role: "img", "aria-label": "未読" }) : null, quiet("cl-mate-time detail", p.time)),
      ask ? h("div", { className: "cl-mate-ask detail" }, h("b", { style: { color: s ? s[1] : undefined } }, ask.lead), " " + (ask.text || ""))
        : h("div", { className: "cl-mate-line detail cl-ellipsis" }, p.who, p.state && p.state !== "done" ? h("span", { style: { color: s[1] } }, " " + s[0]) : null, p.detail ? " · " + p.detail : null),
      ask && ask.options ? h("div", { className: "cl-mate-chips" }, ask.options.map(function (o) { return h("button", { key: o, type: "button", className: "cl-btn cl-btn-normal is-strong" }, o); })) : null));
};

// header: one line. The face is already in the list and beside every message.
C.MateThreadHeader = function MateThreadHeader(p) {
  return h("div", { className: "cl-mate-header", style: p.style },
    h("span", { className: "title cl-ellipsis", role: "heading", "aria-level": 2 }, p.title), quiet("detail cl-mate-who", p.who), h("span", { style: { flex: 1 } }),
    h("button", { type: "button", className: "cl-mate-icon", "aria-label": "閉じる", title: "閉じる" }, h(C.Icon, { name: "xmark", size: 12, weight: 2.2 })));
};

// message: one message in a thread. `worked` folds the steps before it; without `author` it goes on from the one above.
// `text` is a string (a blank line starts a paragraph); a card (MateReport, MateApproval, MateFile) goes in `children`.
C.MessageRow = function MessageRow(p) {
  var fold = p.worked ? h("span", { className: "cl-mate-fold detail" }, p.worked, h(Chevron, { open: !!p.steps })) : null;
  return h("div", { className: cx("cl-msg", !p.author && "is-more") },
    p.author ? h(C.MateAvatar, { name: p.mate ? p.project || p.author : p.author, color: p.color, person: !p.mate, state: p.mate ? p.state || "done" : undefined, size: 32 }) : h("span"),
    h("div", { className: "cl-msg-body" },
      p.author ? h("div", { className: "cl-msg-head" }, h("span", { className: "label-strong" }, p.author), quiet("detail cl-tabular cl-msg-quiet", p.time), fold) : fold,
      p.steps ? h("div", { className: "cl-mate-steps detail" }, p.steps.map(function (s, i) { return h("span", { key: i }, s); })) : null,
      p.text ? String(p.text).split("\n\n").map(function (s, i) { return h("p", { key: i, className: "cl-msg-text" }, s); }) : null,
      p.children));
};

// working: the live row at the thread's foot.
C.MateWorking = function MateWorking(p) {
  return h("div", { className: "cl-msg" }, h(C.MateAvatar, { name: p.project || p.who, color: p.color, state: "running", size: 32 }),
    h("div", { className: "cl-msg-body", style: { gap: 4 } },
      h("div", { className: "cl-msg-head" }, h("span", { className: "label-strong" }, p.who + " が進めています"), quiet("detail cl-tabular cl-msg-quiet", p.time)),
      p.doing ? h("span", { className: "cl-mate-fold detail", style: { gap: 8 } }, h("span", { style: { color: "var(--success)" } }, h(C.Icon, { name: p.icon || "sparkles", size: 10 })), p.doing, h(Chevron, { open: false })) : null));
};

// fileCard: what a request made. 60 high, its kind's colour on the tile alone.
var MATE_KIND = { html: ["HTML", "var(--code-number)", "chevron.left.forwardslash.chevron.right"], md: ["Markdown", "var(--debug-blue)", "doc.text"], png: ["PNG", "var(--code-string)", "photo"], svg: ["SVG", "var(--code-string)", "photo"] };
C.MateFile = function MateFile(p) {
  var ext = p.name.split(".").pop().toLowerCase(), k = MATE_KIND[ext] || [ext.toUpperCase(), "var(--text-quiet)", "doc.text"];
  return h("button", { type: "button", className: cx("cl-mate-file", p.on && "is-on"), title: "ペインで開く" },
    h("span", { className: "cl-mate-file-tile", style: { color: k[1], background: "color-mix(in srgb, " + k[1] + " 22%, transparent)" } }, h(C.Icon, { name: k[2], size: 16 })),
    h("span", { className: "cl-mate-file-words" }, h("span", { className: "label-strong cl-ellipsis" }, p.name), quiet("detail cl-msg-quiet", k[0])));
};

// report (ADR-0042): what came of it, how it was checked, what it made and what is left, then the PR and the files.
C.MateReport = function MateReport(p) {
  var tint = p.failed ? "var(--danger)" : "var(--success)", ci = p.ci !== "none" && CI[p.ci];
  var rows = [["確認", p.checked], ["成果物", p.output], ["残り", p.pending]].filter(function (r) { return r[1]; });
  return h("section", { className: "cl-mate-report" },
    h("div", { className: "cl-mate-report-bar", style: { background: "color-mix(in srgb, " + tint + " 10%, transparent)" } },
      h("span", { className: "cl-mate-report-mark", style: { background: tint } }, h(C.Icon, { name: p.failed ? "xmark" : "checkmark", size: 9, weight: 4 })),
      h("span", { className: "label-strong", style: { color: tint } }, p.title || (p.failed ? "止まった" : "完了の報告"))),
    h("div", { className: "cl-mate-report-body" }, p.note ? h("div", { className: "title cl-mate-report-note" }, p.note) : null,
      rows.length ? h("dl", { className: "cl-mate-report-rows" }, rows.map(function (r) {
        return h("div", { key: r[0] }, h("dt", { className: "detail-strong" }, r[0]), h("dd", { className: "label", style: r[0] === "残り" ? { color: "var(--attention)" } : null }, r[1])); })) : null,
      p.pr ? h("button", { type: "button", className: "cl-mate-pr detail-strong", title: "PR を開く" }, h("span", { className: "cl-dot", style: { background: ci ? ci[1] : "var(--text-quiet)" } }),
        "PR " + p.pr + (ci ? " · " + ci[0] : ""), h(C.Icon, { name: "arrow.up.right", size: 11, weight: 2.4 })) : null,
      p.files ? h("div", { className: "cl-mate-files" }, p.files.map(function (f) { return h(C.MateFile, { key: f, name: f }); })) : null));
};

// approval: the agent asks in its terminal; the screen's last lines and the answers.
C.MateApproval = function MateApproval(p) {
  return h("section", { className: "cl-mate-card" }, h("p", { className: "cl-msg-text" }, "これを実行してよいか聞いています。"),
    h("pre", { className: "cl-mate-screen" }, p.screen),
    h("div", { className: "cl-row-gap" }, h(C.Button, { className: "is-tall is-strong" }, "拒否"), h(C.Button, { className: "is-tall is-strong" }, "ターミナルで開く"),
      h("span", { style: { flex: 1 } }), h(C.Button, { variant: "solid" }, "許可")));
};

// decision: the question right above the reply box (it took the floating DecisionSheet's place). A click on its head folds it.
C.MateQuestion = function MateQuestion(p) {
  var many = p.kind === "multi", own = !!p.own, text = p.kind === "text", first = true;
  var ready = p.ready != null ? p.ready : text || own ? !!p.answer : (p.options || []).some(function (o) { return o.picked; });
  function field(value, placeholder) { return h("div", { className: "cl-mate-field label", style: { color: value ? "var(--text-primary)" : "var(--text-quiet)" } }, value || placeholder); }
  function row(key, on, words, look) {
    return h("div", { key: key, role: many && key !== "own" ? "checkbox" : "radio", "aria-checked": on, tabIndex: 0, className: cx("cl-mate-choice", on && "is-on") },
      h("span", { style: { color: on ? "var(--text-primary)" : "var(--text-quiet)" } }, h(C.Icon, { name: many && key !== "own" ? (on ? "checkmark.square.fill" : "square") : on ? "largecircle.fill.circle" : "circle", size: 16 })),
      h("div", { className: "cl-mate-choice-words detail" }, words),
      look ? h("span", { className: "cl-mate-look", role: "button", tabIndex: 0, "aria-label": "見た目を開く", title: "見た目を開く" }, h(C.Icon, { name: "chevron.left.forwardslash.chevron.right", size: 13 })) : null);
  }
  var head = h("button", { type: "button", className: "cl-mate-q-head", "aria-expanded": !p.folded }, h("span", { className: cx("title", p.folded && "cl-ellipsis") }, p.prompt),
    p.of ? quiet("detail cl-msg-quiet cl-tabular", p.of) : null, h(Chevron, { open: !p.folded }));
  if (p.folded) return h("section", { className: "cl-mate-card cl-mate-q is-folded", style: p.style }, head);
  var why = [p.context, p.impact].filter(Boolean).join(" ");
  return h("section", { className: "cl-mate-card cl-mate-q", style: p.style }, head,
    h("div", { className: "cl-mate-q-body" }, why ? h("p", { className: "label" }, why) : null, p.background ? h("p", { className: "label" }, "経緯: " + p.background) : null,
      p.material ? h("div", null, h(C.Button, { icon: "chevron.left.forwardslash.chevron.right", className: "is-tall is-strong" }, "資料を開く")) : null,
      (p.options || []).map(function (o) {
        var reason = o.recommended && first && p.reason; if (o.recommended) first = false;
        return row(o.label, !own && !!o.picked, [h("div", { key: "l", className: "cl-row-gap" }, h("span", { className: "label-strong" }, o.label), o.recommended ? h("span", { style: { color: "var(--success)" } }, "推奨") : null),
          o.detail ? h("span", { key: "d" }, o.detail) : null, reason ? h("span", { key: "r" }, "推奨の理由: " + p.reason) : null], o.look);
      }),
      text ? null : row("own", own, [h("span", { key: "l", className: "label-strong" }, "自分の答え"), h("span", { key: "d" }, "どの選択肢でもない答えを下に書く")]),
      text || own ? null : field(p.note, "補足(任意)"),
      (p.thread || []).map(function (m, i) { return h("p", { key: i, className: "label", style: m.owner ? null : { color: "var(--text-primary)" } }, m.name + ": " + m.text); }),
      p.waiting ? h("span", { className: "detail" }, p.waiting + " の返事を待っています") : null),
    text || own ? field(p.answer, "答えを書く") : null,
    p.mode ? h("div", { className: "cl-row-gap", style: { alignItems: "flex-end" } }, field(p.draft, p.mode === "sendBack" ? "突き返す理由(agent が問を書き直して出し直します)" : "この問について聞く"),
      h(C.Button, { variant: "primary", className: "is-tall is-strong", disabled: p.mode !== "sendBack" && !p.draft }, p.mode === "sendBack" ? "突き返す" : "送る")) : null,
    h("div", { className: "cl-mate-q-foot label" }, h("button", { type: "button", className: "cl-mate-word", style: p.mode === "consult" ? { color: "var(--text-primary)" } : null }, "質問する"),
      h("button", { type: "button", className: "cl-mate-icon is-round", "aria-label": "任せる・突き返す・見送る", title: "任せる・突き返す・見送る" }, h(C.Icon, { name: "ellipsis", size: 15, weight: 2.6 })),
      h("span", { style: { flex: 1 } }), h(C.Button, { variant: "solid", disabled: !ready }, "これで決める", h("span", { className: "detail" }, "⌘↩"))));
};

// standing: where the request stands and what opens of it, right on the box. All words.
C.MateStanding = function MateStanding(p) {
  function word(t, ink) { return h("button", { key: t, type: "button", className: "cl-mate-word detail", style: ink ? { color: ink } : null }, t); }
  return h("div", { className: "cl-mate-standing", style: p.style }, h(C.MateState, { state: p.state }), h("span", { style: { flex: 1 } }),
    p.files ? word("ファイル " + p.files) : null, p.subagents ? word("サブエージェント " + p.subagents) : null,
    p.context ? word("文脈 " + p.context + "k", p.context >= 300 ? "var(--attention)" : null) : null, p.terminal === false ? null : word("ターミナル"));
};

// MateBox: the reply box. The words look as they will be sent; there is no format strip.
C.MateReply = function MateReply(p) {
  return h("div", { className: "cl-mate-reply", style: p.style }, h("div", { className: cx("cl-mate-box", p.focused && "is-focused") },
    h("button", { type: "button", className: "cl-mate-icon", "aria-label": "ファイルを添える", title: "ファイルを添える" }, h(C.Icon, { name: "plus", size: 15 })),
    h("div", { className: "cl-mate-input body", style: { color: p.text || p.children ? "var(--text-primary)" : "var(--text-quiet)" } }, p.children || p.text || p.placeholder || "Sage に返信"),
    h("span", { className: "cl-mate-model" }, p.model || "Opus", h("span", { className: "cl-msg-quiet" }, "· " + (p.effort || "高"))),
    p.terminal ? h("button", { type: "button", className: "cl-mate-icon", "aria-label": "ターミナルの入力欄を出す", title: "ターミナルの入力欄を出す" }, h(C.Icon, { name: "terminal", size: 15 })) : null,
    p.running ? h("button", { type: "button", className: "cl-mate-icon is-stop", "aria-label": "止める", title: "止める" }, h("i")) : null,
    h("button", { type: "button", className: cx("cl-mate-send", (p.text || p.children) && "is-ok"), disabled: !(p.text || p.children), "aria-label": "送る", title: "送る" }, h(C.Icon, { name: "arrow.up", size: 15, weight: 3 }))),
    p.text || p.children ? quiet("cl-mate-hint detail", "⇧↩ で改行") : null);
};

// MateAskBar (⌘⇧I, 640 wide): one bar over any screen to ask any Mate. Nobody chosen: the Mates as chips and the recent requests. `picks`: the
// names that match what is typed. `mate`: chosen, with what goes `along`. mates, picks: {name, project, color, status}; recent: {title, name, color, state}.
C.MateAskBar = function MateAskBar(p) {
  var sel = p.selected || 0, to = p.mate;
  function keys(list) { return h("div", { className: "cl-ask-foot detail" }, list.map(function (k) { return h(React.Fragment, { key: k[0] }, h("kbd", null, k[0]), h("span", null, k[1])); })); }
  function head(title, note) { return h("div", { className: "cl-ask-head detail" }, title, note ? h("span", null, note) : null); }
  function face(m, size, state) { return h(C.MateAvatar, { name: m.name, color: m.color, state: state || "idle", size: size }); }
  return h(C.GlassPanel, { variant: "palette", className: "cl-ask", style: p.style },
    h("div", { className: "cl-ask-field" }, to ? h("span", { className: "cl-ask-to detail-strong" }, face(to, 16), "@" + to.name) : null,
      h("div", { className: "cl-ask-text body", style: { color: p.text ? "var(--text-primary)" : "var(--text-quiet)" } }, p.text || (to ? "頼むことを書く" : "@ で相手を選んで、頼むことを書く"))),
    p.picks ? h("div", { className: "cl-ask-list" }, head("Mate"), p.picks.map(function (m, i) {
      return h("div", { key: m.project, className: cx("cl-ask-row", i === sel && "is-on") }, face(m, 20), h("span", { className: "label-strong" }, m.name),
        h("span", { className: "detail cl-msg-quiet", style: { flex: 1 } }, [m.project, m.status].filter(Boolean).join(" · ")), i === sel ? h("kbd", null, "↩") : null); }))
    : to ? (p.along || []).length ? h("div", { className: "cl-ask-list" }, head("添える"), p.along.map(function (a) {
      return h("div", { key: a.title, role: "checkbox", "aria-checked": !!a.on, className: "cl-ask-row" }, h("span", { style: { color: a.on ? "var(--text-primary)" : "var(--text-quiet)" } }, h(C.Icon, { name: a.on ? "checkmark.square.fill" : "square", size: 14 })),
        h("span", { className: "label-strong" }, a.title), h("span", { className: "detail cl-msg-quiet" }, a.detail)); })) : null
    : h("div", { className: "cl-ask-list" }, head("相手", "開いている Project の Mate が先頭"),
      h("div", { className: "cl-ask-chips" }, (p.mates || []).map(function (m, i) { return h("span", { key: m.project, className: cx("cl-ask-chip detail-strong", !i && "is-on") }, face(m, 18), "@" + m.name, h("span", { className: "detail cl-msg-quiet" }, m.project)); })),
      (p.recent || []).length ? head("最近の依頼") : null, (p.recent || []).map(function (r) {
        return h("div", { key: r.title, className: "cl-ask-row" }, face(r, 18, r.state), h("span", { className: "label-strong" }, r.title), h("span", { className: "detail cl-msg-quiet" }, r.name)); })),
    keys(p.picks ? [["↑↓", "選ぶ"], ["↩", "決める"], ["esc", "戻る"]] : to ? [["/", "skill"], ["⌘V", "画像を貼る"], ["↩", "頼む"], ["⇧↩", "改行"], ["⌘⇧↩", "頼んでスレッドを開く"]] : [["@", "相手を選ぶ"], ["↩", "頼む"], ["esc", "閉じる"]]));
};
// MateSentToast: 340 wide at the bottom right for 8 s after a request is sent from the bar.
C.MateSentToast = function MateSentToast(p) {
  return h(C.GlassPanel, { variant: "sheet", className: "cl-ask-sent", style: p.style }, h(C.MateAvatar, { name: p.name, color: p.color, state: "running", size: 26 }),
    h("div", null, h("div", { className: "cl-row-gap" }, h("span", { className: "cl-dot", style: { background: "var(--success)" } }), h("span", { className: "detail-strong", style: { flex: 1 } }, p.name + " が受けました"), h("span", { className: "detail cl-msg-quiet" }, "いま")),
      h("div", { className: "detail cl-msg-quiet cl-ellipsis" }, p.project + " · " + p.title + " · 新しいセッション"),
      h("div", { className: "cl-row-gap" }, h(C.Button, { className: "is-strong" }, "Mate で見る"), h(C.Button, null, "取り消す"))));
};

// ---- Changes (ClairReviewViews.swift ChangesList, CommitBox) -------------------------------------
// Two lists, what the next commit takes and what it leaves. A file is one line with its folder beside the name.
// files: {path, badge: "U" | "A" | "M" | "D", selected}.
C.ChangesList = function ChangesList(p) {
  var staged = p.staged || [], ok = staged.length > 0 && !!p.message;
  function list(title, sign, files) {
    return files.length ? [h(C.SidebarHeading, { key: title, title: title, count: files.length, accessory: sign })].concat(files.map(function (f) {
      var parts = f.path.split("/"), name = parts.pop(), ink = f.badge === "D" ? "danger" : f.badge === "M" ? "attention" : "success";
      return h("div", { key: title + f.path, className: "cl-row-wrap" }, h("button", { type: "button", className: cx("cl-row cl-change", f.selected && "is-selected"), "aria-current": f.selected ? "true" : undefined },
        h("span", { className: "cl-row-icon" }, h(C.FileIcon, { path: name, size: 10, ink: f.selected ? "var(--text-primary)" : "var(--text-quiet)" })), h("span", { className: "cl-change-name" }, name),
        h("span", { className: "cl-row-detail cl-ellipsis", style: { flex: 1 } }, parts.slice(-2).join("/")), h("span", { className: "detail-strong", style: { color: "var(--" + ink + ")" } }, f.badge || "M")));
    })) : null;
  }
  return h("div", { className: "cl-changes" },
    h("div", { className: "cl-changes-commit" }, h(C.TextField, { multiline: true, sidebar: true, value: p.message, placeholder: "コミットメッセージ" }),
      h(C.Button, { variant: "solid", disabled: !ok }, staged.length ? staged.length + " 件をコミット" : "コミット")),
    h("div", { className: "cl-changes-list" }, list("ステージ済み", "−", staged), list("変更", "+", p.changes || [])),
    h("button", { type: "button", className: "cl-changes-foot label-strong", "aria-label": "コミットグラフを開く" }, "履歴", h("span", { style: { flex: 1 } }), h(C.Icon, { name: "chevron.right", size: 11, weight: 2.6 })));
};
