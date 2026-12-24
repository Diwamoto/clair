#if os(macOS)
  import ClairDesignSystem
  import ClairShared
  import SwiftUI

  /// v0.100's ornament (owner, 2026-12-24): a gold version in the status bar and its hover card through 0.100.x, and the
  /// number over the window once, on the first launch. Gold as decoration, and not drawn on the canvas, by the owner's
  /// choice for this release only.
  /// ponytail: tied to one version and off by itself from 0.101; delete this file, its test, its strings and its three
  /// uses in `ClairAppShell` then.
  enum ClairMilestone {
    static let gold = DesignTokens.Color.attention
    /// Published on GitHub before v0.100.0, v0.1.0 included (15 more tags never got a release).
    static let releases = 123

    /// 0.100 and 0.100.x, and an RC's 0.100.0.<commits>.
    static func matches(_ version: String) -> Bool { version.split(separator: ".").prefix(2) == ["0", "100"] }
  }

  /// The status bar's version: plain text, or a gold capsule light runs across once at launch.
  struct FooterVersion: View {
    let version: String
    var body: some View {
      if ClairMilestone.matches(version) {
        Text("v" + version).foregroundStyle(ClairMilestone.gold)
          .padding(.horizontal, 8).frame(height: RowHeight.compact)
          .background(ClairMilestone.gold.opacity(0.16), in: Capsule(style: .circular))
          .overlay(Capsule(style: .circular).strokeBorder(ClairMilestone.gold.opacity(0.5)))
          .modifier(MilestoneShine(delay: 1))
      } else {
        Text("v" + version)
      }
    }
  }

  /// The number and how far it came: in the version's hover card, and larger over the window.
  struct MilestoneFigure: View {
    var size: CGFloat = 56
    var body: some View {
      VStack(spacing: size / 14) {
        Text(verbatim: "0.100").font(.system(size: size, weight: .semibold)).monospacedDigit()
          .foregroundStyle(LinearGradient(colors: [.white, ClairMilestone.gold], startPoint: .top, endPoint: .bottom))
          .modifier(MilestoneShine(delay: 0.2))
          .shadow(color: ClairMilestone.gold.opacity(0.35), radius: size / 5)
        Text(tr("v0.1.0 から %@ 回のリリース", ClairMilestone.releases)).foregroundStyle(DesignTokens.Color.textPrimary)
        Text(tr("2026-09-26 に v0.1.0 を公開")).foregroundStyle(DesignTokens.Color.textTertiary)
      }
      .frame(maxWidth: .infinity).accessibilityElement(children: .combine)
    }
  }

  /// The number over the dimmed window, once per install: it leaves by itself, or on a click or Esc. Typing still
  /// reaches the terminal or editor under it.
  struct MilestoneSplash: View {
    static let shownKey = "clair.milestone0100Shown"
    let version: String
    var defaults = UserDefaults.standard
    @State private var visible = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
      ZStack {
        if visible {
          Color(red: 8 / 255, green: 10 / 255, blue: 12 / 255).opacity(0.92).contentShape(Rectangle()).onTapGesture { visible = false }
            .accessibilityHidden(true)
          Button("") { visible = false }.keyboardShortcut(.cancelAction).opacity(0).frame(width: 0, height: 0).accessibilityHidden(true)
          MilestoneFigure(size: 168).font(Typography.font(Typography.chat)).allowsHitTesting(false)
            .transition(reduceMotion ? .identity : .scale(scale: Motion.overlayOpenScale).combined(with: .opacity))
        }
      }
      .animation(reduceMotion ? nil : .easeOut(duration: 0.4), value: visible)
      .task {
        // A benchmark or the release smoke (even under a throwaway HOME) writes the owner's real defaults: not their first launch.
        guard ProcessInfo.processInfo.environment["CLAIR_STARTUP_TRACE"] == nil else { return }
        guard ClairMilestone.matches(version), !defaults.bool(forKey: Self.shownKey) else { return }
        defaults.set(true, forKey: Self.shownKey)  // first, so a second window or a quit midway does not show it again
        visible = true
        try? await Task.sleep(for: .seconds(4))
        visible = false
      }
    }
  }

  /// A band of light crossing `content` once when it appears; nothing under reduced motion.
  private struct MilestoneShine: ViewModifier {
    let delay: Double
    @State private var crossed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
      content.overlay {
        GeometryReader { g in
          LinearGradient(colors: [.clear, .white.opacity(0.9), .clear], startPoint: .leading, endPoint: .trailing)
            .frame(width: g.size.width * 0.4).offset(x: g.size.width * (crossed ? 1 : -0.4))
        }
        .mask(content).allowsHitTesting(false).accessibilityHidden(true)
      }
      .onAppear {
        if !reduceMotion { withAnimation(.easeInOut(duration: 1.2).delay(delay)) { crossed = true } }
      }
    }
  }
#endif
