#if os(macOS)
  import ClairDesignSystem
  import ClairShared
  import SwiftUI

  private typealias C = DesignTokens.Color
  private typealias L = DesignTokens.Line

  /// Mock `Settings.tsx` building blocks: a card of rows, each row a title (+ note) and one control.
  struct SettingsCard<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
      VStack(alignment: .leading, spacing: 16) {
        Text(title).font(Typography.font(Typography.title)).foregroundStyle(C.textPrimary)
        VStack(spacing: 0) { content }
      }
      .padding(24)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(C.chrome, in: RoundedRectangle(cornerRadius: Radius.card))
    }
  }

  struct SettingsRow<Control: View>: View {
    let title: String
    var note: String?
    @ViewBuilder var control: Control
    var body: some View {
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 2) {
          Text(title).font(Typography.font(Typography.sidebarStrong)).foregroundStyle(C.textPrimary)
          if let note { Text(note).font(Typography.font(Typography.sidebar)).foregroundStyle(C.textTertiary).fixedSize(horizontal: false, vertical: true) }
        }
        Spacer(minLength: 0)
        control
      }
      .frame(minHeight: RowHeight.control).padding(.vertical, 12)
      .overlay(alignment: .top) { Rectangle().fill(L.hairlineSoft).frame(height: 1) }
    }
  }

  /// A closed set of more than two values; selection is lightness only (`surfaceActive`), no new hue.
  struct SettingsSegmented: View {
    let options: [String]
    let value: String
    let onChange: (String) -> Void
    @Environment(\.clairGlass) private var glass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var thumb
    var body: some View {
      HStack(spacing: 0) {
        ForEach(options, id: \.self) { o in
          let on = o == value
          Button { onChange(o) } label: {
            Text(tr(o)).font(Typography.font(on ? Typography.sidebarStrong : Typography.sidebar))
              .foregroundStyle(on ? C.textPrimary : C.textSecondary)
              .padding(.horizontal, glass ? 12 : 10).frame(height: glass ? RowHeight.default : RowHeight.control)
              // Glass: a capsule thumb that glides between options inside a capsule track.
              .background {
                if on, glass { Capsule().fill(DesignTokens.Glass.capsuleSelected).matchedGeometryEffect(id: "thumb", in: thumb) }
                else if on { C.surfaceActive }
              }
          }.buttonStyle(HoverWashStyle(radius: Radius.pill(0)))
        }
      }
      .padding(glass ? 4 : 0)
      .background(glass ? DesignTokens.Glass.capsuleFill : .clear)
      .clipShape(RoundedRectangle(cornerRadius: Radius.pill(Radius.control)))
      .overlay(RoundedRectangle(cornerRadius: Radius.pill(Radius.control)).stroke(glass ? .clear : L.hairline))
      .animation(reduceMotion ? nil : .easeOut(duration: Motion.screenDuration), value: value)
    }
  }

  struct SettingsSwitch: View {
    let on: Bool
    let onChange: (Bool) -> Void
    var body: some View {
      Button { onChange(!on) } label: {
        Capsule().fill(on ? C.textSecondary : C.surfaceActive).frame(width: 34, height: 20)
          .overlay(alignment: on ? .trailing : .leading) {
            Circle().fill(on ? C.canvas : C.textTertiary).frame(width: 14, height: 14).padding(3)
          }
          .animation(.easeOut(duration: 0.12), value: on)
      }
      .buttonStyle(.plain).accessibilityAddTraits(.isButton).accessibilityValue(on ? tr("オン") : tr("オフ"))
    }
  }

  /// Read-only value box (the mock's `FieldValue`).
  struct SettingsField: View {
    let text: String
    var body: some View {
      Text(text).font(Typography.font(Typography.sidebar)).foregroundStyle(C.textSecondary).lineLimit(1)
        .padding(.horizontal, 8).frame(minHeight: RowHeight.control)
        .background(C.chrome, in: RoundedRectangle(cornerRadius: Radius.control))
        .overlay(RoundedRectangle(cornerRadius: Radius.control).stroke(L.hairline))
    }
  }
#endif

#if os(macOS)
  import AppKit
  import ClairDesignSystem
  import ClairEditorView
  import SwiftUI

  /// A fixed sample under the font picker, drawn in the chosen family and size.
  // ponytail: hand-tokenized sample, not the real highlighter or Ghostty; enough to judge a font.
  struct FontPreview: View {
    let terminal: Bool
    let family: String
    let size: CGFloat

    private typealias K = EditorTokenKind
    private static let go: [[(String, K)]] = [
      [("// Greet returns a friendly message.", .comment)],
      [("func ", .keyword), ("Greet", .function), ("(name ", .plain), ("string", .type), (") ", .plain), ("string", .type), (" {", .plain)],
      [("\tif ", .keyword), ("len", .function), ("(name) == ", .plain), ("0", .number), (" {", .plain)],
      [("\t\treturn ", .keyword), ("\"Hello, 世界\"", .string)],
      [("\t}", .plain)],
      [("\treturn ", .keyword), ("fmt", .plain), (".", .plain), ("Sprintf", .function), ("(", .plain), ("\"Hi %s\\n\"", .string), (", name)", .plain)],
      [("}", .plain), ("  // 0O 1lI {}[]", .comment)],
    ]
    private static let claude: [[(String, Color)]] = [
      [("> ", .gray), ("greet.go のテストを追加して", .white)],
      [("", .white)],
      [("⏺ ", .white), ("Update(", .white), ("greet_test.go", .gray), (")", .white)],
      [("  ⎿  ", .gray), ("Updated greet_test.go with 12 additions", .gray)],
      [("      1 ", .gray), ("+ func TestGreet(t *testing.T) {", .green)],
      [("      2 ", .gray), ("- // TODO", .red)],
      [("", .white)],
      [("✻ ", .orange), ("Thinking… ", .orange), ("(3s · esc to interrupt)", .gray)],
    ]

    private var font: Font {
      Font((family.isEmpty ? nil : NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: size))
        ?? .monospacedSystemFont(ofSize: size, weight: .regular))
    }

    private func line(_ runs: [(String, Color)]) -> Text {
      runs.reduce(Text(verbatim: "")) { $0 + Text(verbatim: $1.0).foregroundColor($1.1) }
    }

    var body: some View {
      let lines = terminal ? Self.claude : Self.go.map { $0.map { ($0.0, Color(nsColor: $0.1.defaultColor)) } }
      VStack(alignment: .leading, spacing: size * 0.35) {
        ForEach(lines.indices, id: \.self) { line(lines[$0]).font(font).lineLimit(1) }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(12)
      .background(terminal ? Color.black : Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
      .padding(.bottom, 12)
      .accessibilityHidden(true)
    }
  }
#endif
