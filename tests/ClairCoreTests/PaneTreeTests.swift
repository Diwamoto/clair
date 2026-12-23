import XCTest

@testable import ClairWorkspace

final class PaneTreeTests: XCTestCase {
  func testInitialLayoutAndFocusOrder() {
    var t = PaneTree()
    XCTAssertEqual(t.leaves.map(\.kind), [.editor, .terminal, .terminal])
    t.focusNext(); XCTAssertEqual(t.focused, 2)
    t.focusNext(); t.focusNext(); XCTAssertEqual(t.focused, 1)  // wraps
    t.focusPrevious(); XCTAssertEqual(t.focused, 3)  // reverse wraps through terminal
    t.focusPrevious(); t.focusPrevious(); XCTAssertEqual(t.focused, 1)  // includes editor
  }

  func testColumnsCountPanesSideBySide() {
    var t = PaneTree()  // editor | (terminal / terminal)
    XCTAssertEqual(PaneTree.columns(t.root), 2)
    t.split(2, .horizontal)  // the top-right row now holds two
    XCTAssertEqual(PaneTree.columns(t.root), 3)
    XCTAssertEqual(PaneTree.columns(PaneTree(single: .editor).root), 1)
  }

  func testFramesFollowRatios() {
    let f = PaneTree.frames(PaneTree().root)  // editor 0.62 | (terminal 0.55 / terminal)
    XCTAssertEqual(f.map(\.id), [1, 2, 3])
    XCTAssertEqual(f[0].frame, CGRect(x: 0, y: 0, width: 0.62, height: 1))
    XCTAssertEqual(f[1].frame.minX, 0.62, accuracy: 1e-9)
    XCTAssertEqual(f[1].frame.height, 0.55, accuracy: 1e-9)
    XCTAssertEqual(f[2].frame.minY, 0.55, accuracy: 1e-9)
    let stacked = PaneTree.frames(.stack(selected: 5, panes: [.leaf(id: 4, kind: .terminal), .leaf(id: 5, kind: .chat)]))
    XCTAssertEqual(stacked.map(\.id), [5])  // only the shown tab
    XCTAssertEqual(stacked.first?.kind, .chat)
  }

  func testScrollingKeepsEveryColumnWide() {
    // ⌘D on the rightmost pane three times: 50% / 25% / 12.5% / 12.5%.
    var t = PaneTree(single: .editor)
    for _ in 0..<3 { t.splitFocused(.horizontal) }
    let width = 4 * 290.0 - 10  // just room for four 280pt columns with 10pt gaps
    let s = PaneTree.scrolling(t.root, width: width, pane: 280, gap: 10)
    let widths = PaneTree.frames(s).map { $0.frame.width * width }
    XCTAssertEqual(widths.count, 4)
    // `frames` ignores gaps, so each share is 280pt plus its part of the gaps.
    for w in widths { XCTAssertGreaterThanOrEqual(w, 280 - 0.001) }
    // A split that already leaves room keeps its ratio.
    var two = PaneTree(single: .editor); two.splitFocused(.horizontal)
    XCTAssertEqual(PaneTree.scrolling(two.root, width: 2000, pane: 280, gap: 10), two.root)
  }

  func testSplitCopiesKindAndFocusesNew() {
    var t = PaneTree()
    t.splitFocused(.vertical)
    XCTAssertEqual(t.leaves.map(\.kind), [.editor, .editor, .terminal, .terminal])
    XCTAssertEqual(t.focused, 4)
  }

  func testMoveLeafSplitsTargetOnEdge() {
    var t = PaneTree()
    t.moveLeaf(3, to: 1, .right)
    XCTAssertEqual(t.root, .split(axis: .horizontal, ratio: 0.62,
      first: .split(axis: .horizontal, ratio: 0.5, first: .leaf(id: 1, kind: .editor), second: .leaf(id: 3, kind: .terminal)),
      second: .leaf(id: 2, kind: .terminal)))
    XCTAssertEqual(t.focused, 3)
    t.moveLeaf(3, to: 3, .top)  // self: no-op
    t.moveLeaf(2, to: 1, .bottom)
    XCTAssertEqual(t.leaves.map(\.id), [1, 2, 3])
    XCTAssertTrue(t.isValid)
  }

  /// With the empty editor closed (⌘W), the header handle still moves terminals, leftmost included.
  func testMoveLeafWithoutAnEditor() {
    var t = PaneTree()
    t.focus(1); t.closeFocused()  // terminal 2 | terminal 3
    t.splitFocused(.vertical)  // (2 / 4) | 3
    t.moveLeaf(4, to: 2, .left)
    XCTAssertEqual(t.leaves.map(\.id), [4, 2, 3])
    XCTAssertEqual(t.focused, 4)
    XCTAssertTrue(t.isValid)
  }

  func testCloseKeepsSiblingAndLastPaneSurvives() {
    var t = PaneTree()
    t.focus(2); t.closeFocused()
    XCTAssertEqual(t.leaves.map(\.kind), [.editor, .terminal])
    t.closeFocused(); t.closeFocused(); t.closeFocused()
    XCTAssertEqual(t.leaves.count, 1)
  }

  func testRatioClampAndEqualize() {
    var t = PaneTree()
    t.setRatio(splitContaining: 1, 5)
    guard case .split(_, let r, _, _) = t.root else { return XCTFail() }
    XCTAssertEqual(r, 0.92)
    t.equalize()
    guard case .split(_, let r2, _, _) = t.root else { return XCTFail() }
    XCTAssertEqual(r2, 0.5)
  }

  func testEqualizeGivesEachPaneOnAnAxisAnEqualShare() {
    var t = PaneTree(single: .editor)
    t.splitFocused(.horizontal); t.splitFocused(.horizontal)  // 1 | (2 | 3) — split halves the focused pane
    t.equalize()
    guard case .split(_, let outer, _, .split(_, let inner, _, _)) = t.root else { return XCTFail() }
    XCTAssertEqual(outer, 1.0 / 3, accuracy: 1e-9)
    XCTAssertEqual(inner, 0.5)
  }

  func testExpandFocusedGivesTheFocusedPaneItsShareAndEvensTheRest() {
    var t = PaneTree(single: .editor)
    for _ in 0..<5 { t.splitFocused(.horizontal) }  // six columns, focus on the last
    t.focus(1); t.expandFocused(0.6)
    guard case .split(_, let first, _, .split(_, let second, _, _)) = t.root else { return XCTFail() }
    XCTAssertEqual(first, 0.6, accuracy: 1e-9)
    XCTAssertEqual(second, 0.2, accuracy: 1e-9)  // 0.08 of the whole, out of the remaining 0.4
  }

  func testFocusExpandSettingAppliesOnFocusChange() {
    var s = WorkbenchState()
    s.toggles["focusExpand"] = true
    s.choices["focusExpandRatio"] = "80"
    _ = CommandRegistry.workbench.execute("pane.splitRight", state: &s)
    _ = CommandRegistry.workbench.execute("pane.focusPrevious", state: &s)
    guard case .split(_, let r, _, _) = s.tree.root else { return XCTFail() }
    XCTAssertEqual(r, 0.8, accuracy: 1e-9)
  }

  func testAutoEqualizeSettingAppliesOnSplitAndClose() {
    var s = WorkbenchState()
    s.toggles["autoEqualize"] = true
    _ = CommandRegistry.workbench.execute("pane.splitRight", state: &s)
    _ = CommandRegistry.workbench.execute("pane.splitRight", state: &s)
    guard case .split(_, let r, _, _) = s.tree.root else { return XCTFail() }
    XCTAssertEqual(r, 1.0 / 3, accuracy: 1e-9)
    _ = CommandRegistry.workbench.execute("pane.close", confirmed: true, state: &s)
    guard case .split(_, let r2, _, _) = s.tree.root else { return XCTFail() }
    XCTAssertEqual(r2, 0.5)
  }

  func testRatioMovesOnlyThatDivider() {
    var t = PaneTree()  // editor 1 | (agent 2 / terminal 3)
    t.focus(1); t.splitFocused(.vertical)  // (1 / 4) | (2 / 3)
    t.setRatio(splitContaining: 1, 0.3)  // divider between 1 and 4
    guard case .split(_, let outer, .split(_, let inner, _, _), _) = t.root else { return XCTFail() }
    XCTAssertEqual(outer, 0.62)
    XCTAssertEqual(inner, 0.3)
    t.setRatio(splitContaining: 4, 0.7)  // divider between left column and right column
    guard case .split(_, let outer2, .split(_, let inner2, _, _), _) = t.root else { return XCTFail() }
    XCTAssertEqual(outer2, 0.7)
    XCTAssertEqual(inner2, 0.3)
  }

  func testMaximizeFollowsFocus() {
    var t = PaneTree()
    t.toggleMaximize(); XCTAssertEqual(t.maximized, 1)
    t.focusNext(); XCTAssertEqual(t.maximized, 2)
    t.focus(1); XCTAssertEqual(t.maximized, 1)
    t.toggleMaximize(); XCTAssertNil(t.maximized)
  }

  func testSwapLeavesExchangesKindButNotShapeOrFocus() {
    var t = PaneTree()
    t.focus(2)
    t.swapLeaves(1, 3)
    XCTAssertEqual(t.leaves.map(\.kind), [.terminal, .terminal, .editor])
    XCTAssertEqual(t.focused, 2)  // ids/focus stay put; only what they show moves
    guard case .split(_, let ratio, let left, let right) = t.root, case .split(_, _, _, let b) = right
    else { return XCTFail() }
    XCTAssertEqual(ratio, 0.62)
    guard case .leaf(1, .terminal) = left, case .leaf(3, .editor) = b else { return XCTFail() }
  }

  func testSwapLeavesIgnoresSelfOrUnknownID() {
    var t = PaneTree()
    t.swapLeaves(1, 1)
    XCTAssertEqual(t.leaves.map(\.kind), [.editor, .terminal, .terminal])
    t.swapLeaves(1, 99)
    XCTAssertEqual(t.leaves.map(\.kind), [.editor, .terminal, .terminal])
  }

  /// U06: a workspace saved with the removed Agent panel restores it as a terminal.
  func testSavedAgentLeafRestoresAsTerminal() throws {
    let json = #"{"leaf":{"id":2,"kind":"agent"}}"#
    XCTAssertEqual(try JSONDecoder().decode(PaneTree.Node.self, from: Data(json.utf8)), .leaf(id: 2, kind: .terminal))
    XCTAssertThrowsError(try JSONDecoder().decode(PaneKind.self, from: Data(#""nonsense""#.utf8)))
  }

  /// Stacked panes: a dropped pane joins the target's frame as a selected tab; focus picks the tab;
  /// closing down to one tab unstacks; splitting or moving onto a stacked pane splits the whole stack.
  func testStackLeafJoinsFrameAndCollapsesOnClose() throws {
    var t = PaneTree()  // editor 1 | (terminal 2 / terminal 3)
    t.stackLeaf(3, onto: 2)
    XCTAssertEqual(t.root, .split(axis: .horizontal, ratio: 0.62, first: .leaf(id: 1, kind: .editor),
      second: .stack(selected: 3, panes: [.leaf(id: 2, kind: .terminal), .leaf(id: 3, kind: .terminal)])))
    XCTAssertEqual(t.focused, 3)
    XCTAssertEqual(t.stack(of: 2), [2, 3])
    XCTAssertEqual(PaneTree.columns(t.root), 2)
    XCTAssertTrue(t.isValid)
    t.focus(2)
    guard case .split(_, _, _, .stack(let selected, _)) = t.root else { return XCTFail() }
    XCTAssertEqual(selected, 2)
    t.cycleStack(1); XCTAssertEqual(t.focused, 3)
    t.cycleStack(1); XCTAssertEqual(t.focused, 2)
    // A split on a stacked pane splits the stack's frame, never the inside of the stack.
    let new = t.split(3, .vertical)
    guard case .split(_, _, _, .split(.vertical, _, .stack(_, let panes), .leaf(new, .terminal))) = t.root else { return XCTFail() }
    XCTAssertEqual(panes.count, 2)
    t.close(3)
    XCTAssertNil(t.stack(of: 2))
    XCTAssertEqual(t.leaves.map(\.id), [1, 2, new])
    // Codable round trip keeps the stack.
    t.stackLeaf(new, onto: 2)
    XCTAssertEqual(try JSONDecoder().decode(PaneTree.self, from: JSONEncoder().encode(t)), t)
  }

  /// A tab dropped on another tab of its own stack takes that tab's slot; the selected tab and focus stay.
  func testStackLeafReordersWithinItsStack() {
    var t = PaneTree()  // editor 1 | (terminal 2 / terminal 3)
    t.stackLeaf(3, onto: 2)
    let four = t.split(3, .vertical)
    t.stackLeaf(four, onto: 2)  // [2, 3, 4], 4 selected
    t.stackLeaf(four, onto: 2)
    XCTAssertEqual(t.stack(of: 2), [four, 2, 3])
    t.focus(2)
    t.stackLeaf(four, onto: 3)
    XCTAssertEqual(t.stack(of: 2), [2, 3, four])
    XCTAssertEqual(t.focused, 2)
    guard case .split(_, _, _, .stack(let selected, _)) = t.root else { return XCTFail() }
    XCTAssertEqual(selected, 2)
    XCTAssertTrue(t.isValid)
  }

  func testToggleStackJoinsPreviousAndLeavesToTheSide() {
    var t = PaneTree()
    t.focus(3)
    t.toggleStack()  // joins pane 2, the pane before it
    XCTAssertEqual(t.stack(of: 3), [2, 3])
    t.toggleStack()  // leaves to the right of the stack it was in
    XCTAssertNil(t.stack(of: 3))
    XCTAssertEqual(t.leaves.map(\.id), [1, 2, 3])
    XCTAssertEqual(t.focused, 3)
    // The first pane takes in the next one, so a leftmost editor can host the stack.
    t.focus(1)
    t.toggleStack()
    XCTAssertEqual(t.stack(of: 1), [1, 2])
    XCTAssertEqual(t.leaves.first?.kind, .editor)
  }

  /// An editor opens on the left edge, then moves, stacks and swaps like any pane (2026-12-07 owner request).
  func testEditorMovesLikeAnyPaneButOpensOnTheLeft() {
    var t = PaneTree()
    t.moveLeaf(1, to: 3, .right)
    XCTAssertEqual(t.leaves.map(\.kind), [.terminal, .terminal, .editor])
    XCTAssertEqual(t.mainEditor, 1)
    XCTAssertTrue(t.isValid)
    t.ensureEditorAtLeft()  // an editor exists: nothing is added
    XCTAssertEqual(t.leaves.count, 3)
    t.stackLeaf(1, onto: 2)
    XCTAssertEqual(t.stack(of: 1), [2, 1])
    t.swapLeaves(1, 3)
    XCTAssertEqual(t.leaves.map(\.kind), [.terminal, .terminal, .editor])
    t.close(3)
    XCTAssertNil(t.mainEditor)
    t.ensureEditorAtLeft()
    XCTAssertEqual(t.leaves.first?.kind, .editor)
    // One column's share, not 62%: half beside the one stack, a third beside two columns.
    guard case .split(_, let ratio, _, _) = t.root else { return XCTFail() }
    XCTAssertEqual(ratio, 0.5, accuracy: 1e-9)
    var two = PaneTree(single: .terminal)
    two.split(1, .horizontal)
    two.ensureEditorAtLeft()
    guard case .split(_, let third, _, _) = two.root else { return XCTFail() }
    XCTAssertEqual(third, 1.0 / 3, accuracy: 1e-9)
  }

  /// A Mate's conversation is leftmost: it opens there, and an editor opens right of the ones there (owner, 2026-12-23).
  func testConversationsStayLeftOfTheEditor() {
    var t = PaneTree(single: .terminal)
    let a = t.openAtLeft(.mate)
    XCTAssertEqual(t.focused, a)
    let b = t.split(a, .horizontal)
    t.ensureEditorAtLeft()
    XCTAssertEqual(t.leaves.map(\.kind), [.mate, .mate, .editor, .terminal])
    XCTAssertEqual(PaneTree.frames(t.root).map(\.frame.width), [0.25, 0.25, 0.25, 0.25], "the conversations keep their width")
    XCTAssertTrue(t.isValid)
    // Only conversations, a stack and one over a terminal too: right of all of them.
    t.close(1); t.close(t.mainEditor!)
    t.stackLeaf(b, onto: a)
    t.ensureEditorAtLeft()
    XCTAssertEqual(t.leaves.map(\.kind), [.mate, .mate, .editor])
    var over = PaneTree(single: .mate)
    over.split(1, .vertical, kind: .terminal)
    over.split(1, .horizontal, kind: .terminal)
    over.ensureEditorAtLeft()
    XCTAssertEqual(over.leaves.first?.kind, .mate)
    // A conversation the owner moved elsewhere does not hold the editor back from the left edge.
    var moved = PaneTree(single: .terminal)
    moved.split(1, .horizontal, kind: .mate)
    moved.ensureEditorAtLeft()
    XCTAssertEqual(moved.leaves.map(\.kind), [.editor, .terminal, .mate])
  }

  /// Closing or moving focus across other panes never switches a stack's tab (2026-12-07 owner report: it jumped to the last).
  func testOtherPanesLeaveStackSelectionAlone() {
    var t = PaneTree()  // editor 1 | (terminal 2 / terminal 3)
    t.stackLeaf(3, onto: 1)  // [1, 3] | 2
    t.focus(1)
    let other = t.split(2, .horizontal)  // [1, 3] | 2 | other
    t.focus(2); t.closeFocused()  // the pane after the stack
    XCTAssertEqual(t.stack(of: 1), [1, 3])
    XCTAssertEqual(t.focused, 1)  // the stack's shown tab, not its last
    t.focusNext(); XCTAssertEqual(t.focused, other)  // the hidden tab 3 is skipped
    t.focusPrevious(); XCTAssertEqual(t.focused, 1)
    let hidden = t.split(other, .vertical)
    t.stackLeaf(hidden, onto: other); t.focus(other)  // [1, 3] | [other, hidden]
    t.focus(1)
    t.close(hidden)  // closing a hidden tab elsewhere keeps both stacks' tabs
    guard case .split(_, _, .stack(1, _), .leaf(other, _)) = t.root else { return XCTFail("\(t.root)") }
    // Closing the focused tab stays in its stack.
    t.closeFocused()
    XCTAssertEqual(t.focused, 3)
    XCTAssertTrue(t.isValid)
  }

  func testStackedEditorReplacementKeepsSelection() {
    var t = PaneTree()
    t.stackLeaf(2, onto: 1)
    t.focus(1)
    t.replaceFocusedEditor()
    XCTAssertEqual(t.stack(of: 2), [4, 2])
    XCTAssertEqual(t.focused, 4)
    XCTAssertTrue(t.isValid)
  }
}
