import CoreGraphics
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
    // `mate`: a request's conversation, until it left the panes (2026-12-24); `WorkspaceLayout` closes the leaf.
    guard let kind = raw == "agent" ? .terminal : raw == "mate" ? .editor : Self(rawValue: raw) else {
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
    /// Panes stacked in one frame behind a tab row; only `selected` shows. `panes` are 2+ leaves.
    case stack(selected: Int, panes: [Node])
  }

  public static let ratioRange: ClosedRange<Double> = 0.08...0.92

  public private(set) var root: Node
  /// Focusing a stacked pane selects it in its stack.
  public private(set) var focused: Int { didSet { root = Self.select(root, focused) } }
  public private(set) var maximized: Int?
  /// The id the next pane takes. An id is never used twice in a window: a terminal's shell and card are found by it.
  private(set) var nextID: Int
  /// Terminals that live out of sight (a Mate's agent, and what it launches; owner, 2026-12-23). One is in `root` only
  /// while the owner has it open: `focus` puts it there and `close` takes it back out, still in the background.
  /// Optional so a tree saved before this field still decodes.
  private var backgroundIDs: [Int]?

  /// editor (left, 0.62) | terminal for an agent (top right) / terminal (bottom right, 0.55).
  /// Not the default: Clair opens on a single editor showing the home screen (`init(single:)`).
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
    case .stack(_, let panes): return panes.flatMap(leaves)
    }
  }

  public var background: [Int] { backgroundIDs ?? [] }
  /// In the background and not opened by the owner.
  public func isHidden(_ id: Int) -> Bool { background.contains(id) && !leaves.contains { $0.id == id } }
  /// Every terminal, on screen or not.
  public var terminals: [Int] { leaves.filter { $0.kind == .terminal }.map(\.id) + background.filter(isHidden) }
  /// `id` is a pane or a background terminal.
  public func holds(_ id: Int) -> Bool { background.contains(id) || leaves.contains { $0.id == id } }

  /// A new terminal in the background; the panes, the focus and what is maximized stay. Returns its id.
  public mutating func addBackground() -> Int {
    defer { nextID += 1 }
    backgroundIDs = background + [nextID]
    return nextID
  }

  /// Every pane makes room for a single one of `kind`; the background terminals stay.
  mutating func clear(_ kind: PaneKind) {
    root = .leaf(id: nextID, kind: kind)
    focused = nextID
    maximized = nil
    nextID += 1
  }

  /// A new pane of `kind` behind the first of its kind, else behind the focused one; what is on screen stays. Returns its id.
  mutating func addBehind(_ kind: PaneKind) -> Int {
    let host = leaves.first { $0.kind == kind }?.id ?? focused, new = Node.leaf(id: nextID, kind: kind)
    root = Self.map(root) { n in
      guard Self.isFrame(n, of: host) else { return nil }
      if case .stack(let selected, let panes) = n { return .stack(selected: selected, panes: panes + [new]) }
      return .stack(selected: host, panes: [n, new])
    }
    defer { nextID += 1 }
    return nextID
  }

  /// The next pane's id is at least `id`.
  mutating func reserve(_ id: Int) { nextID = max(nextID, id) }

  /// An open terminal goes to the background, out of the panes.
  public mutating func sendToBackground(_ id: Int) {
    guard !background.contains(id), leaves.contains(where: { $0.id == id && $0.kind == .terminal }) else { return }
    if leaves.count == 1 { ensureEditorAtLeft() }
    close(id)
    backgroundIDs = background + [id]
  }

  /// `id` is no longer a background terminal: closing its pane ends it, and one without a pane is gone.
  public mutating func endBackground(_ id: Int) {
    let rest = background.filter { $0 != id }
    backgroundIDs = rest.isEmpty ? nil : rest
  }

  /// Puts a background terminal among the panes, stacked where a conversation's files open so the conversation keeps its
  /// width: onto a terminal, else a preview, an editor or another pane.
  private mutating func reveal(_ id: Int) {
    let hosts = leaves
    let target = ([PaneKind.terminal, .preview, .editor].lazy.compactMap { k in hosts.first { $0.kind == k } }.first ?? hosts[0]).id
    let leaf = Node.leaf(id: id, kind: .terminal)
    maximized = nil
    root = Self.map(root) { n in
      guard Self.isFrame(n, of: target) else { return nil }
      if case .stack(_, let panes) = n { return .stack(selected: id, panes: panes + [leaf]) }
      return .stack(selected: id, panes: [n, leaf])
    }
  }

  /// Panes side by side across the widest row: what the pane area needs room for before it scrolls sideways.
  public static func columns(_ n: Node) -> Int {
    switch n {
    case .leaf, .stack: return 1
    case .split(.horizontal, _, let a, let b): return columns(a) + columns(b)
    case .split(.vertical, _, let a, let b): return max(columns(a), columns(b))
    }
  }

  /// While the pane area scrolls sideways (owner, 2026-12-11): each side-by-side split's ratio moved just enough that every
  /// column keeps `pane` points in `width`. Stored ratios stay; they come back once the area is wide enough again.
  public static func scrolling(_ n: Node, width: Double, pane: Double, gap: Double) -> Node {
    guard case .split(let axis, let ratio, let a, let b) = n else { return n }
    guard axis == .horizontal else {
      return .split(axis: axis, ratio: ratio, first: scrolling(a, width: width, pane: pane, gap: gap),
                    second: scrolling(b, width: width, pane: pane, gap: gap))
    }
    func need(_ n: Node) -> Double { Double(columns(n)) * (pane + gap) - gap }
    let r = min(max(ratio, need(a) / width), (width - gap - need(b)) / width)
    return .split(axis: axis, ratio: r, first: scrolling(a, width: width * r, pane: pane, gap: gap),
                  second: scrolling(b, width: width * (1 - r) - gap, pane: pane, gap: gap))
  }

  /// Each shown pane (a stack's selected one) as its share of `r`, gaps ignored: what the pane area's minimap draws.
  public static func frames(_ n: Node, in r: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)) -> [(id: Int, kind: PaneKind, frame: CGRect)] {
    switch n {
    case .leaf(let id, let kind): return [(id, kind, r)]
    case .stack(let selected, let panes): return leaves(.stack(selected: selected, panes: panes)).filter { $0.id == selected }.map { ($0.id, $0.kind, r) }
    case .split(let axis, let ratio, let a, let b):
      let (ra, rb) = axis == .horizontal
        ? r.divided(atDistance: r.width * ratio, from: .minXEdge) : r.divided(atDistance: r.height * ratio, from: .minYEdge)
      return frames(a, in: ra) + frames(b, in: rb)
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
    guard let kind = leaves.first(where: { $0.id == target })?.kind else { return new }
    let added = Node.leaf(id: new, kind: newKind ?? kind)
    root = Self.map(root) { n in
      guard Self.isFrame(n, of: target) else { return nil }
      return .split(axis: axis, ratio: 0.5, first: before ? added : n, second: before ? n : added)
    }
    maximized = nil
    return new
  }

  /// V16: closes `id` wherever it is; focus moves only if it was on `id`. The last pane cannot be closed.
  /// Never routed through focus: that would pick `id`'s tab in its stack first.
  public mutating func close(_ id: Int) {
    guard id != focused else { return closeFocused() }
    guard leaves.count > 1, leaves.contains(where: { $0.id == id }) else { return }
    root = Self.remove(root, id) ?? root
    if maximized == id { maximized = nil }
  }

  /// Closes the focused pane; the last pane cannot be closed. Focus stays in its stack, else goes to the pane shown
  /// before it — never to a hidden tab, which would switch another stack (2026-12-07 owner report).
  public mutating func closeFocused() {
    let target = focused, mates = stack(of: target), shown = Self.shown(root)
    guard leaves.count > 1, let i = shown.firstIndex(where: { $0 == target || mates?.contains($0) == true }) else { return }
    root = Self.remove(root, target) ?? root
    focused = mates.flatMap { m in Self.shown(root).first(where: m.contains) } ?? shown[i == 0 ? 1 : i - 1]
    if maximized == target { maximized = nil }
  }

  /// With no file open every editor is the same empty pane (split editors keep files only while tabs are open):
  /// keep only the main one.
  public mutating func closeExtraEditors() {
    for extra in leaves.filter({ $0.kind == .editor }).dropFirst() { close(extra.id) }
  }

  /// The editor that shows `active` when no other claims it: the first editor in leaf order. Tab closes never close it.
  public var mainEditor: Int? { leaves.first { $0.kind == .editor }?.id }

  /// Closing the main editor when it is the only pane replaces it, keeping an editor for files.
  public mutating func replaceFocusedEditor() {
    guard mainEditor == focused else { return }
    let old = focused
    let replacement = nextID
    nextID += 1
    root = Self.mapLeaves(root) { id, kind in id == old && kind == .editor ? (replacement, .editor) : nil }
    focused = replacement
    if maximized == old { maximized = replacement }
  }

  /// A new pane on the left edge, one column wide. Takes focus; returns its id.
  @discardableResult
  public mutating func openAtLeft(_ kind: PaneKind) -> Int {
    let new = nextID
    nextID += 1
    root = .split(axis: .horizontal, ratio: 1 / Double(Self.columns(root) + 1), first: .leaf(id: new, kind: kind), second: root)
    focused = new
    maximized = nil
    return new
  }

  /// An editor opens on the left edge; once open it moves and stacks like any pane (2026-12-07 owner request).
  /// It takes one column's share, as wide as each column beside it, not 62% (2026-12-15 owner: too large).
  public mutating func ensureEditorAtLeft() {
    if mainEditor == nil { openAtLeft(.editor) }
  }

  /// False for a decoded tree that could crash or mislead the UI (restore degrades to the default layout).
  public var isValid: Bool {
    let ids = leaves.map(\.id)
    return Self.stacksValid(root) && Set(ids).count == ids.count && ids.contains(focused) && (maximized.map(ids.contains) ?? true)
      && nextID > ((ids + background).max() ?? 0)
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
    case .stack(_, let panes): panes.contains { contains($0, id) }
    }
  }

  private static func weight(_ n: Node, _ axis: Axis, _ id: Int, _ w: Double) -> Double {
    switch n {
    case .leaf, .stack: return contains(n, id) ? w : 1
    case .split(let ax, _, let a, let b):
      return ax == axis ? weight(a, axis, id, w) + weight(b, axis, id, w) : max(weight(a, axis, id, w), weight(b, axis, id, w))
    }
  }

  /// Panes side by side along `axis`: a chain of three same-axis splits equalizes to thirds, not 50/25/25.
  private static func span(_ n: Node, _ axis: Axis) -> Int {
    guard case .split(let ax, _, let a, let b) = n else { return 1 }
    return ax == axis ? span(a, axis) + span(b, axis) : max(span(a, axis), span(b, axis))
  }

  /// Cycles focus through the shown panes in appearance order; a stack counts once, by its selected tab (⌥⌘→ goes inside).
  public mutating func focusNext() {
    let all = Self.shown(root)
    guard let i = all.firstIndex(of: focused) else { return }
    focused = all[(i + 1) % all.count]
    if maximized != nil { maximized = focused }
  }

  /// `focusNext` in reverse.
  public mutating func focusPrevious() {
    let all = Self.shown(root)
    guard let i = all.firstIndex(of: focused) else { return }
    focused = all[(i + all.count - 1) % all.count]
    if maximized != nil { maximized = focused }
  }

  /// The panes on screen in appearance order: every leaf, and one selected tab per stack.
  public var shown: [Int] { Self.shown(root) }

  private static func shown(_ n: Node) -> [Int] {
    switch n {
    case .leaf(let id, _): [id]
    case .split(_, _, let a, let b): shown(a) + shown(b)
    case .stack(let selected, _): [selected]
    }
  }

  /// A background terminal is opened by its focus.
  public mutating func focus(_ id: Int) {
    guard holds(id) else { return }
    if isHidden(id) { reveal(id) }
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
    root = Self.mapLeaves(root) { id, _ in id == idA ? (idA, kindB) : id == idB ? (idB, kindA) : nil }
    backgroundIDs = backgroundIDs?.map { $0 == idA ? idB : $0 == idB ? idA : $0 }
  }

  /// Moves `id` into `target`'s place in appearance order and shifts the panes between them by one, whatever frames they
  /// are in: a tab dragged onto another one. Shape, ratios and focus stay; every pane keeps its id (so its session).
  public mutating func reorder(_ id: Int, to target: Int) {
    var order = leaves
    guard let from = order.firstIndex(where: { $0.id == id }), let to = order.firstIndex(where: { $0.id == target }), from != to else { return }
    order.insert(order.remove(at: from), at: to)
    var next = order.makeIterator()
    root = Self.select(Self.mapLeaves(root) { _, _ in next.next().map { ($0.id, $0.kind) } }, focused)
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
    root = Self.map(pruned) { n in
      guard Self.isFrame(n, of: target) else { return nil }
      return .split(axis: edge.axis, ratio: 0.5, first: edge.before ? moved : n, second: edge.before ? n : moved)
    }
    focused = id
    maximized = nil
  }

  private static func clamp(_ r: Double) -> Double { min(max(r, ratioRange.lowerBound), ratioRange.upperBound) }

  /// Bottom-up rewrite of leaves, splits and stacks (not a stack's members); `f` returns a replacement or nil to keep the node.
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
    case .stack(let selected, let panes):
      let rest = panes.filter { !contains($0, id) }
      if rest.count == panes.count { return n }
      if rest.count == 1 { return rest[0] }
      // The pane before the removed one shows next.
      let shown = selected != id ? selected : leaves(rest[max(0, (panes.firstIndex { contains($0, id) } ?? 0) - 1)])[0].id
      return .stack(selected: shown, panes: rest)
    case .split(let ax, let r, let a, let b):
      switch (remove(a, id), remove(b, id)) {
      case (nil, let s?), (let s?, nil): return s
      case (let x?, let y?): return .split(axis: ax, ratio: r, first: x, second: y)
      default: return nil
      }
    }
  }

  // MARK: - Stacks (pane-internal tabs)

  /// The frame `id` shows in: its stack, or the leaf itself (a maximized stacked pane keeps its tab row).
  public func frame(of id: Int) -> Node? { Self.frame(root, id) }

  private static func frame(_ n: Node, _ id: Int) -> Node? {
    switch n {
    case .leaf(let i, _): return i == id ? n : nil
    case .stack: return contains(n, id) ? n : nil
    case .split(_, _, let a, let b): return frame(a, id) ?? frame(b, id)
    }
  }

  /// The ids stacked with `id` (itself included), in tab order; nil when it is not stacked.
  public func stack(of id: Int) -> [Int]? {
    guard case .stack(_, let panes)? = frame(of: id) else { return nil }
    return panes.flatMap(Self.leaves).map(\.id)
  }

  /// Stacks leaf `id` onto `target`'s frame (a lone pane becomes a stack of two); `id` is selected and focused.
  /// The moved pane keeps its id (so its terminal session). Already stacked with `target`, `id` takes `target`'s
  /// slot in the tab order instead (a tab dragged along its own tab row); selection and focus stay.
  public mutating func stackLeaf(_ id: Int, onto target: Int) {
    if id != target, stack(of: target)?.contains(id) == true {
      root = Self.map(root) { n in
        guard case .stack(let selected, var panes) = n, Self.contains(n, target),
          let from = panes.firstIndex(where: { Self.contains($0, id) }),
          let to = panes.firstIndex(where: { Self.contains($0, target) })
        else { return nil }
        panes.insert(panes.remove(at: from), at: to)
        return .stack(selected: selected, panes: panes)
      }
      return
    }
    guard id != target, let kind = leaves.first(where: { $0.id == id })?.kind,
      leaves.contains(where: { $0.id == target }), let pruned = Self.remove(root, id)
    else { return }
    let moved = Node.leaf(id: id, kind: kind)
    root = Self.map(pruned) { n in
      switch n {
      case .leaf(target, _): return .stack(selected: id, panes: [n, moved])
      case .stack(_, let panes) where Self.contains(n, target): return .stack(selected: id, panes: panes + [moved])
      default: return nil
      }
    }
    focused = id
    maximized = nil
  }

  /// ⌃⌘S: a stacked pane leaves its stack to the right (the first tab to the left);
  /// a lone pane joins the pane before it (the first pane takes in the one after it instead).
  public mutating func toggleStack() {
    let id = focused
    if let mates = stack(of: id) {
      moveLeaf(id, to: mates.first { $0 != id }!, mates.first == id ? .left : .right)
      return
    }
    let all = leaves
    guard all.count > 1, let i = all.firstIndex(where: { $0.id == id }) else { return }
    if i == 0 { stackLeaf(all[1].id, onto: id) } else { stackLeaf(id, onto: all[i - 1].id) }
  }

  /// ⌥⌘→ / ⌥⌘←: the next / previous tab of the focused pane's stack.
  public mutating func cycleStack(_ delta: Int) {
    guard let mates = stack(of: focused), let i = mates.firstIndex(of: focused) else { return }
    focused = mates[(i + delta + mates.count) % mates.count]
    if maximized != nil { maximized = focused }
  }

  /// `n` is the frame showing `target`: the leaf itself or the stack holding it.
  private static func isFrame(_ n: Node, of target: Int) -> Bool {
    switch n {
    case .leaf(let i, _): return i == target
    case .stack: return contains(n, target)
    case .split: return false
    }
  }

  private static func select(_ n: Node, _ id: Int) -> Node {
    map(n) { n in
      guard case .stack(let selected, let panes) = n, selected != id, contains(n, id) else { return nil }
      return .stack(selected: id, panes: panes)
    }
  }

  /// Rewrites leaves anywhere, stack members included; `f` returns the new (id, kind) or nil to keep the leaf.
  private static func mapLeaves(_ n: Node, _ f: (Int, PaneKind) -> (Int, PaneKind)?) -> Node {
    switch n {
    case .leaf(let id, let kind): return f(id, kind).map { .leaf(id: $0.0, kind: $0.1) } ?? n
    case .split(let ax, let r, let a, let b): return .split(axis: ax, ratio: r, first: mapLeaves(a, f), second: mapLeaves(b, f))
    case .stack(let selected, let panes):
      let mapped = panes.map { mapLeaves($0, f) }
      // The selected pane stays selected; one replaced or moved out leaves its slot selected.
      let index = mapped.firstIndex { contains($0, selected) } ?? panes.firstIndex { contains($0, selected) } ?? 0
      return .stack(selected: leaves(mapped[index])[0].id, panes: mapped)
    }
  }

  /// Every stack holds 2+ leaves and shows one of them.
  private static func stacksValid(_ n: Node) -> Bool {
    switch n {
    case .leaf: return true
    case .split(_, _, let a, let b): return stacksValid(a) && stacksValid(b)
    case .stack(let selected, let panes):
      return panes.count > 1 && panes.allSatisfy { if case .leaf = $0 { true } else { false } } && contains(n, selected)
    }
  }
}
