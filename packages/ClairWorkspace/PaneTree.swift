import Foundation

/// Pane layout model for the Mac AppShell (checklist §3.1). Pure value type so
/// split/close/maximize/equalize/focus rules are testable without any UI.
public enum PaneKind: String, Sendable, Equatable, Codable {
  /// E15: `preview` renders the active Markdown file beside the editor. V17: `graph` is the commit graph.
  /// ADR-0036: `chat` is a Claude Code chat (its session id is `WorkbenchState.chats[pane]`).
  case editor, terminal, preview, graph, chat

  /// U06: the Agent panel is gone — an agent is a raw terminal session (ADR-0002), so a saved
  /// `agent` leaf restores as a terminal instead of failing the whole workspace restore.
  public init(from decoder: Decoder) throws {
    let raw = try decoder.singleValueContainer().decode(String.self)
    guard let kind = raw == "agent" ? .terminal : Self(rawValue: raw) else {
      throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "unknown pane kind \(raw)"))
    }
    self = kind
  }
}

public struct PaneTree: Sendable, Equatable, Codable {
  public enum Axis: String, Sendable, Equatable, Codable { case horizontal, vertical }

  public indirect enum Node: Sendable, Equatable, Codable {
    case leaf(id: Int, kind: PaneKind)
    case split(axis: Axis, ratio: Double, first: Node, second: Node)
  }

  public static let ratioRange: ClosedRange<Double> = 0.08...0.92

  public private(set) var root: Node
  public private(set) var focused: Int
  public private(set) var maximized: Int?
  private var nextID: Int

  /// editor (left, 0.62) | terminal for an agent (top right) / terminal (bottom right, 0.55).
  /// Not the default: a Project opens on `recommended` or a single editor showing the home screen (`init(single:)`).
  public init() {
    root = .split(
      axis: .horizontal, ratio: 0.62,
      first: .leaf(id: 1, kind: .editor),
      second: .split(
        axis: .vertical, ratio: 0.55,
        first: .leaf(id: 2, kind: .terminal),
        second: .leaf(id: 3, kind: .terminal)))
    focused = 1
    nextID = 4
  }

  /// A newly opened Project (setting `projectLayout` おすすめ): editor (left, 0.6) | terminal in the Project root, focused.
  public static var recommended: PaneTree {
    var t = PaneTree(single: .editor)
    t.focus(t.split(1, .horizontal, kind: .terminal))
    t.setRatio(splitContaining: 1, 0.6)
    return t
  }

  /// One pane of `kind`: what the empty workspace reopens into.
  public init(single kind: PaneKind) {
    root = .leaf(id: 1, kind: kind)
    focused = 1
    nextID = 2
  }

  /// Leaves in first-to-last (appearance) order.
  public var leaves: [(id: Int, kind: PaneKind)] { Self.leaves(root) }

  private static func leaves(_ n: Node) -> [(id: Int, kind: PaneKind)] {
    switch n {
    case .leaf(let id, let kind): return [(id, kind)]
    case .split(_, _, let a, let b): return leaves(a) + leaves(b)
    }
  }

  /// Panes side by side across the widest row: what the pane area needs room for before it scrolls sideways.
  public static func columns(_ n: Node) -> Int {
    switch n {
    case .leaf: return 1
    case .split(.horizontal, _, let a, let b): return columns(a) + columns(b)
    case .split(.vertical, _, let a, let b): return max(columns(a), columns(b))
    }
  }

  /// `id` names the divider by the pane just before it: the split whose first child ends with that pane.
  /// That split is unique; "first child contains id" also matched every enclosing split, so nested dividers moved together.
  public mutating func setRatio(splitContaining id: Int, _ ratio: Double) {
    root = Self.map(root) { n in
      guard case .split(let ax, _, let a, let b) = n, Self.leaves(a).last?.id == id
      else { return nil }
      return .split(axis: ax, ratio: Self.clamp(ratio), first: a, second: b)
    }
  }

  /// Splits the focused pane; the new pane copies its kind (or takes `kind`) and takes focus.
  public mutating func splitFocused(_ axis: Axis, kind newKind: PaneKind? = nil) {
    focused = split(focused, axis, kind: newKind)
  }

  /// V16: splits `target` without moving focus (an agent fanning out must not steal the user's pane). Returns the new id.
  /// `before` puts the new pane left of / above `target` instead of after it.
  @discardableResult
  public mutating func split(_ target: Int, _ axis: Axis, kind newKind: PaneKind? = nil, before: Bool = false) -> Int {
    let new = nextID
    nextID += 1
    root = Self.map(root) { n in
      guard case .leaf(let id, let kind) = n, id == target else { return nil }
      let added = Node.leaf(id: new, kind: newKind ?? kind)
      return .split(axis: axis, ratio: 0.5, first: before ? added : n, second: before ? n : added)
    }
    maximized = nil
    return new
  }

  /// V16: closes `id` wherever it is; focus moves only if it was on `id`. The last pane cannot be closed.
  public mutating func close(_ id: Int) {
    let saved = focused
    focused = id
    closeFocused()
    if saved != id, leaves.contains(where: { $0.id == saved }) { focused = saved }
  }

  /// Closes the focused pane; the last pane cannot be closed.
  public mutating func closeFocused() {
    let all = leaves
    guard all.count > 1, let i = all.firstIndex(where: { $0.id == focused }) else { return }
    let target = focused
    root = Self.remove(root, target) ?? root
    focused = all[i == 0 ? 1 : i - 1].id
    if maximized == target { maximized = nil }
  }

  /// With no file open every editor is the same empty pane (split editors keep files only while tabs are open):
  /// keep only the leftmost one.
  public mutating func closeExtraEditors() {
    for extra in leaves.filter({ $0.kind == .editor }).dropFirst() { close(extra.id) }
  }

  /// Closing the anchored editor replaces its pane, keeping the left edge available for files.
  public mutating func replaceFocusedEditor() {
    guard leaves.first?.id == focused, leaves.first?.kind == .editor else { return }
    let old = focused
    let replacement = nextID
    nextID += 1
    root = Self.map(root) { n in
      guard case .leaf(let id, .editor) = n, id == old else { return nil }
      return .leaf(id: replacement, kind: .editor)
    }
    focused = replacement
    if maximized == old { maximized = replacement }
  }

  public mutating func ensureEditorAtLeft() {
    guard leaves.first?.kind != .editor else { return }
    let editor = nextID
    nextID += 1
    root = .split(axis: .horizontal, ratio: 0.62, first: .leaf(id: editor, kind: .editor), second: root)
    focused = editor
    maximized = nil
  }

  /// False for a decoded tree that could crash or mislead the UI (restore degrades to the default layout).
  public var isValid: Bool {
    let ids = leaves.map(\.id)
    return Self.anchored(leaves) && Set(ids).count == ids.count && ids.contains(focused) && (maximized.map(ids.contains) ?? true)
      && nextID > (ids.max() ?? 0)
  }

  public mutating func toggleMaximize() { maximized = maximized == nil ? focused : nil }

  public mutating func equalize() {
    root = Self.map(root) { n in
      guard case .split(let ax, _, let a, let b) = n else { return nil }
      let wa = Double(Self.span(a, ax)), wb = Double(Self.span(b, ax))
      return .split(axis: ax, ratio: wa / (wa + wb), first: a, second: b)
    }
  }

  /// `focusExpand`: the focused pane takes `share` of each axis it sits on; every other pane on that axis splits the rest evenly.
  public mutating func expandFocused(_ share: Double) {
    root = Self.expand(root, focused, share, [:])
  }

  private static func expand(_ n: Node, _ id: Int, _ share: Double, _ weights: [Axis: Double]) -> Node {
    guard case .split(let ax, _, let a, let b) = n else { return n }
    guard contains(n, id) else { return map(n) { if case .split(let ax, _, let a, let b) = $0 { .split(axis: ax, ratio: Double(span(a, ax)) / Double(span(a, ax) + span(b, ax)), first: a, second: b) } else { nil } } }
    var weights = weights
    // The focused leaf's weight is fixed by the outermost split on this axis, so nested same-axis splits agree.
    let w = weights[ax] ?? share * Double(span(n, ax) - 1) / (1 - share)
    weights[ax] = w
    let wa = weight(a, ax, id, w), wb = weight(b, ax, id, w)
    return .split(axis: ax, ratio: wa / (wa + wb), first: expand(a, id, share, weights), second: expand(b, id, share, weights))
  }

  private static func contains(_ n: Node, _ id: Int) -> Bool {
    switch n {
    case .leaf(let i, _): i == id
    case .split(_, _, let a, let b): contains(a, id) || contains(b, id)
    }
  }

  private static func weight(_ n: Node, _ axis: Axis, _ id: Int, _ w: Double) -> Double {
    switch n {
    case .leaf(let i, _): return i == id ? w : 1
    case .split(let ax, _, let a, let b):
      return ax == axis ? weight(a, axis, id, w) + weight(b, axis, id, w) : max(weight(a, axis, id, w), weight(b, axis, id, w))
    }
  }

  /// Panes side by side along `axis`: a chain of three same-axis splits equalizes to thirds, not 50/25/25.
  private static func span(_ n: Node, _ axis: Axis) -> Int {
    guard case .split(let ax, _, let a, let b) = n else { return 1 }
    return ax == axis ? span(a, axis) + span(b, axis) : max(span(a, axis), span(b, axis))
  }

  /// Cycles focus through leaves in appearance order (`⌃⌘→`).
  public mutating func focusNext() {
    let all = leaves
    guard let i = all.firstIndex(where: { $0.id == focused }) else { return }
    focused = all[(i + 1) % all.count].id
    if maximized != nil { maximized = focused }
  }

  /// Cycles focus through leaves in reverse appearance order (`⌃⌘←`).
  public mutating func focusPrevious() {
    let all = leaves
    guard let i = all.firstIndex(where: { $0.id == focused }) else { return }
    focused = all[(i + all.count - 1) % all.count].id
    if maximized != nil { maximized = focused }
  }

  public mutating func focus(_ id: Int) {
    guard leaves.contains(where: { $0.id == id }) else { return }
    focused = id
    if maximized != nil { maximized = id }  // a titlebar tab must show its pane, not keep the old one maximized
  }

  /// Swaps what two leaves show (their `kind`); tree shape, ratios and focus are untouched
  /// (checklist §3.1, 2026-09-20 amendment; mirrors the mock's `swapPanes`).
  public mutating func swapLeaves(_ idA: Int, _ idB: Int) {
    guard idA != idB else { return }
    let all = leaves
    guard let kindA = all.first(where: { $0.id == idA })?.kind, let kindB = all.first(where: { $0.id == idB })?.kind
    else { return }
    let swapped = Self.map(root) { n in
      guard case .leaf(let id, _) = n else { return nil }
      if id == idA { return .leaf(id: idA, kind: kindB) }
      if id == idB { return .leaf(id: idB, kind: kindA) }
      return nil
    }
    guard Self.anchored(Self.leaves(swapped)) else { return }
    root = swapped
  }

  public enum Edge: String, Sendable, CaseIterable {
    case left, right, top, bottom
    public var axis: Axis { self == .left || self == .right ? .horizontal : .vertical }
    public var before: Bool { self == .left || self == .top }
  }

  /// Moves leaf `id` beside `target`, splitting `target` in half on `edge`; the moved pane keeps its id
  /// (so its terminal session) and takes focus.
  public mutating func moveLeaf(_ id: Int, to target: Int, _ edge: Edge) {
    guard id != target, let kind = leaves.first(where: { $0.id == id })?.kind,
      leaves.contains(where: { $0.id == target }), let pruned = Self.remove(root, id)
    else { return }
    let moved = Node.leaf(id: id, kind: kind)
    let candidate = Self.map(pruned) { n in
      guard case .leaf(let i, _) = n, i == target else { return nil }
      return .split(axis: edge.axis, ratio: 0.5, first: edge.before ? moved : n, second: edge.before ? n : moved)
    }
    guard Self.anchored(Self.leaves(candidate)) else { return }
    root = candidate
    focused = id
    maximized = nil
  }

  /// An editor, when present, is leftmost; none at all is a closed empty editor (`pane.close`),
  /// and then terminals move freely.
  private static func anchored(_ leaves: [(id: Int, kind: PaneKind)]) -> Bool {
    leaves.first?.kind == .editor || !leaves.contains { $0.kind == .editor }
  }

  private static func clamp(_ r: Double) -> Double { min(max(r, ratioRange.lowerBound), ratioRange.upperBound) }

  /// Bottom-up rewrite; `f` returns a replacement or nil to keep the node.
  private static func map(_ n: Node, _ f: (Node) -> Node?) -> Node {
    var n = n
    if case .split(let ax, let r, let a, let b) = n {
      n = .split(axis: ax, ratio: r, first: map(a, f), second: map(b, f))
    }
    return f(n) ?? n
  }

  private static func remove(_ n: Node, _ id: Int) -> Node? {
    switch n {
    case .leaf(let i, _): return i == id ? nil : n
    case .split(let ax, let r, let a, let b):
      switch (remove(a, id), remove(b, id)) {
      case (nil, let s?), (let s?, nil): return s
      case (let x?, let y?): return .split(axis: ax, ratio: r, first: x, second: y)
      default: return nil
      }
    }
  }
}
