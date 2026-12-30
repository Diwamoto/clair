import ClairEditorCore
import CoreGraphics

/// The half of caret movement, deletion and drawing that macOS and iOS share. Each platform keeps its own
/// `applyLocalSelection` (AppKit scrolls to the caret, UIKit tells `inputDelegate`) and its own event routing.
/// Everything steps by extended grapheme cluster (`INV-COORD-004`).
extension ClairEditorView {
  func offsetByGrapheme(_ offset: UTF8Offset, delta: Int) throws -> UTF8Offset {
    let grapheme = try snapshot.convert(offset, to: GraphemeUnit.self)
    let clamped = min(max(0, grapheme.value + delta), snapshot.graphemeCount)
    return try snapshot.convert(GraphemeOffset(clamped), to: UTF8Unit.self)
  }

  func lineUTF16Length(_ index: TextLineIndex) throws -> Int {
    let line = try snapshot.line(at: index)
    let start = try snapshot.convert(line.contentRange.lowerBound, to: UTF16Unit.self).value
    let end = try snapshot.convert(line.contentRange.upperBound, to: UTF16Unit.self).value
    return end - start
  }

  func mapSelections(_ transform: (TextSelection) throws -> TextSelection) throws
    -> TextSelectionSet
  {
    try TextSelectionSet(selection.selections.map(transform))
  }

  func moveCaret(direction: Int, extend: Bool) {
    let transform: (TextSelection) throws -> TextSelection = { [self] cursor in
      if extend {
        let newHead = try self.offsetByGrapheme(cursor.head, delta: direction)
        return TextSelection(anchor: cursor.anchor, head: newHead)
      }
      if !cursor.isEmpty {
        let bound = direction < 0 ? cursor.range.lowerBound : cursor.range.upperBound
        return TextSelection(cursor: bound)
      }
      let newOffset = try self.offsetByGrapheme(cursor.head, delta: direction)
      return TextSelection(cursor: newOffset)
    }
    guard let updated = try? mapSelections(transform) else { return }
    applyLocalSelection(updated)
  }

  /// Up/down by logical line, keeping the UTF-16 column.
  func moveByLine(_ lineDelta: Int, extend: Bool) {
    let transform: (TextSelection) throws -> TextSelection = { [self] cursor in
      let position = try self.snapshot.position(at: cursor.head, columnUnit: UTF16Unit.self)
      let targetLine = TextLineIndex(
        min(max(0, position.line.value + lineDelta), self.snapshot.lineCount - 1))
      let column = min(position.column.value, try self.lineUTF16Length(targetLine))
      let newHead = try self.snapshot.offset(
        at: TextLinePosition<UTF16Unit>(line: targetLine, column: UTF16Offset(column)),
        rounding: .down)
      return extend
        ? TextSelection(anchor: cursor.anchor, head: newHead) : TextSelection(cursor: newHead)
    }
    guard let updated = try? mapSelections(transform) else { return }
    applyLocalSelection(updated)
  }

  func moveToLineBoundary(end: Bool, extend: Bool) {
    let transform: (TextSelection) throws -> TextSelection = { [self] cursor in
      let position = try self.snapshot.position(at: cursor.head, columnUnit: UTF8Unit.self)
      let line = try self.snapshot.line(at: position.line)
      let newHead = end ? line.contentRange.upperBound : line.contentRange.lowerBound
      return extend
        ? TextSelection(anchor: cursor.anchor, head: newHead) : TextSelection(cursor: newHead)
    }
    guard let updated = try? mapSelections(transform) else { return }
    applyLocalSelection(updated)
  }

  func selectAllText() {
    guard
      let updated = try? TextSelectionSet([
        TextSelection(anchor: UTF8Offset(0), head: UTF8Offset(snapshot.utf8Count))
      ])
    else { return }
    applyLocalSelection(updated)
  }

  /// Every non-empty selection's text, joined by newlines; nil when nothing is selected.
  var selectedText: String? {
    let texts = selection.selections.filter { !$0.isEmpty }.compactMap {
      try? snapshot.text(in: $0.range)
    }
    return texts.isEmpty ? nil : texts.joined(separator: "\n")
  }

  /// One grapheme at every empty cursor, and the full range of every non-empty selection.
  func graphemeDeletions(direction: Int) -> [TextEdit] {
    selection.selections.compactMap { selection in
      if !selection.isEmpty {
        return TextEdit(range: selection.range, replacement: "")
      }
      guard let bound = try? offsetByGrapheme(selection.head, delta: direction) else {
        return nil
      }
      let range =
        direction < 0
        ? TextUTF8Range(bound, selection.head) : TextUTF8Range(selection.head, bound)
      guard range.lowerBound.value != range.upperBound.value else { return nil }
      return TextEdit(range: range, replacement: "")
    }
  }

  func drawSquiggle(
    from x1: CGFloat, to x2: CGFloat, baseline: CGFloat, color: PlatformColor, context: CGContext
  ) {
    guard x2 > x1 else { return }
    let amplitude: CGFloat = 1.5
    let period: CGFloat = 4
    context.setStrokeColor(color.cgColor)
    context.setLineWidth(1)
    context.beginPath()
    context.move(to: CGPoint(x: x1, y: baseline))
    var x = x1
    var up = true
    while x < x2 {
      let next = min(x + period, x2)
      context.addLine(to: CGPoint(x: next, y: baseline + (up ? -amplitude : amplitude)))
      up.toggle()
      x = next
    }
    context.strokePath()
  }
}
