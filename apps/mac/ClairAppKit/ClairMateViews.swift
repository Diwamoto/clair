#if os(macOS)
  import AppKit
  import ClairDesignSystem
  import ClairShared
  import ClairWorkspace
  import SwiftUI

  private typealias C = DesignTokens.Color
  private typealias L = DesignTokens.Line
  private typealias W = DesignTokens.Wash

  // ADR-0044 / ADR-0045: the sidebar's list of requests, a request's conversation as a pane, and the ⌘⇧I request bar.
  // A conversation is drawn from its card's own files (the request, the decision sheet, the 4-line report) and transcript.

  /// A Mate's face (canvas round 6, 「目だけ」, plus a mouth, owner 2026-12-18): a rounded square in its group colour, cut
  /// like the owner's own tile beside it (8 at 36; owner 2026-12-23), and eyes and mouth that say the state. Working bobs,
  /// asking tilts.
  struct MateFace: View {
    let project: String
    /// The Project's group colour; nil wears the name's colour.
    let color: Color?
    let face: Mate.Face
    var size: CGFloat = 28
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let ink = Color(red: 0x1e / 255, green: 0x22 / 255, blue: 0x27 / 255)

    var body: some View {
      let fill = color ?? DesignTokens.GroupColor(rawValue: Mate.fallbackColor(project))?.color ?? C.textMuted
      let shape = Mate.eyeShape(project)
      Canvas { g, _ in
        g.scaleBy(x: size / 40, y: size / 40)
        g.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: 40, height: 40), cornerRadius: 9, style: .continuous), with: .color(fill))
        let y: CGFloat = 18.5
        for x in [13.5, 26.5] as [CGFloat] {
          var p = Path()
          switch face {
          case .ask:
            let rx = [4, 3.2, 4.6][shape] as CGFloat, ry = [4, 5.2, 3.4][shape] as CGFloat
            g.fill(Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2)), with: .color(Self.ink))
            g.fill(Path(ellipseIn: CGRect(x: x, y: y - 3, width: 2.8, height: 2.8)), with: .color(.white))
            continue
          case .done: p.move(to: CGPoint(x: x - 4.25, y: y + 2)); p.addLine(to: CGPoint(x: x, y: y - 2.25)); p.addLine(to: CGPoint(x: x + 4.25, y: y + 2))
          case .work: p.move(to: CGPoint(x: x - 4.25, y: y)); p.addLine(to: CGPoint(x: x + 4.25, y: y))
          case .fail:
            p.move(to: CGPoint(x: x - 3.25, y: y - 3.25)); p.addLine(to: CGPoint(x: x + 3.25, y: y + 3.25))
            p.move(to: CGPoint(x: x + 3.25, y: y - 3.25)); p.addLine(to: CGPoint(x: x - 3.25, y: y + 3.25))
          case .idle: p.move(to: CGPoint(x: x - 3.75, y: y)); p.addQuadCurve(to: CGPoint(x: x + 3.75, y: y), control: CGPoint(x: x, y: y + 3.25))
          }
          let width: CGFloat = face == .work ? 3.5 : face == .done ? 3 : 2.8
          g.stroke(p, with: .color(Self.ink), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }
        var mouth = Path()
        switch face {
        case .done:
          mouth.move(to: CGPoint(x: 14.5, y: 25.5)); mouth.addQuadCurve(to: CGPoint(x: 25.5, y: 25.5), control: CGPoint(x: 20, y: 33)); mouth.closeSubpath()
          g.fill(mouth, with: .color(Self.ink))
          for x in [8.5, 31.5] as [CGFloat] {
            g.fill(Path(ellipseIn: CGRect(x: x - 2.75, y: 25.6 - 2.75, width: 5.5, height: 5.5)), with: .color(DesignTokens.GroupColor.red.color.opacity(0.55)))
          }
        case .ask: g.fill(Path(ellipseIn: CGRect(x: 18, y: 26.1, width: 4, height: 4.8)), with: .color(Self.ink))
        case .work:
          mouth.move(to: CGPoint(x: 17, y: 28)); mouth.addLine(to: CGPoint(x: 23, y: 28))
          var drop = Path()
          drop.move(to: CGPoint(x: 33, y: 8)); drop.addQuadCurve(to: CGPoint(x: 33, y: 12.5), control: CGPoint(x: 35, y: 11))
          drop.addQuadCurve(to: CGPoint(x: 33, y: 8), control: CGPoint(x: 31, y: 11))
          g.fill(drop, with: .color(Color(red: 0x9f / 255, green: 0xd0 / 255, blue: 1)))
        case .fail:
          mouth.move(to: CGPoint(x: 14.5, y: 29)); mouth.addQuadCurve(to: CGPoint(x: 20, y: 29), control: CGPoint(x: 17.25, y: 26.5))
          mouth.addQuadCurve(to: CGPoint(x: 25.5, y: 29), control: CGPoint(x: 22.75, y: 31.5))
        case .idle: mouth.move(to: CGPoint(x: 18, y: 27.5)); mouth.addQuadCurve(to: CGPoint(x: 22, y: 27.5), control: CGPoint(x: 20, y: 29))
        }
        if face == .work || face == .fail || face == .idle {
          g.stroke(mouth, with: .color(Self.ink), style: StrokeStyle(lineWidth: face == .idle ? 2.2 : 2.4, lineCap: .round))
        }
      }
      .frame(width: size, height: size)
      .modifier(Motion(face: reduceMotion ? .idle : face, size: size))
      .accessibilityHidden(true)
    }

    /// Bob and tilt are read off the clock, not animated: a phaseAnimator's transaction also animated the face's own
    /// layout, so a face glided in late behind its row on appear, scroll and resize (owner, 2026-12-16).
    private struct Motion: ViewModifier {
      let face: Mate.Face
      let size: CGFloat
      func body(content: Content) -> some View {
        switch face {
        case .work:
          TimelineView(.animation) { t in content.offset(y: size / 28 * wave(t.date, half: 0.8)) }
        case .ask:
          TimelineView(.animation) { t in content.rotationEffect(.degrees(6 * wave(t.date, half: 1.4))) }
        default: content
        }
      }

      /// -1…1 and back, `half` seconds each way.
      private func wave(_ d: Date, half: Double) -> CGFloat { CGFloat(sin(d.timeIntervalSinceReferenceDate * .pi / half)) }
    }
  }

  /// A thread's time: 09:31 today, 昨日 18:02, else 12/3.
  func mateTime(_ d: Date?, now: Date = .now) -> String {
    guard let d else { return "" }
    let cal = Calendar.current
    let f = DateFormatter()
    f.dateFormat = cal.isDate(d, inSameDayAs: now) ? "HH:mm" : cal.isDateInYesterday(d) ? "'\(tr("昨日"))' HH:mm" : "M/d"
    return f.string(from: d)
  }

  /// An archive group's day: 今日, 昨日, else the date with its weekday; 日付なし when there is none.
  func mateDay(_ d: Date?, now: Date = .now) -> String {
    guard let d else { return tr("日付なし") }
    let cal = Calendar.current
    if cal.isDate(d, inSameDayAs: now) { return tr("今日") }
    if cal.isDateInYesterday(d) { return tr("昨日") }
    let style = Date.FormatStyle.dateTime.month().day().weekday(.abbreviated)
    return d.formatted(cal.isDate(d, equalTo: now, toGranularity: .year) ? style : style.year())
  }

  /// A list row's age: いま, 18 分, 3 時間, 昨日, 12/3.
  func mateAgo(_ d: Date?, now: Date = .now) -> String {
    guard let d else { return "" }
    let s = now.timeIntervalSince(d)
    if s < 60 { return tr("いま") }
    if s < 3600 { return tr("%@ 分", Int(s / 60)) }
    if Calendar.current.isDate(d, inSameDayAs: now) { return tr("%@ 時間", Int(s / 3600)) }
    return Calendar.current.isDateInYesterday(d) ? tr("昨日") : mateTime(d, now: now)
  }

  private func modified(_ path: String) -> Date? { (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date }
  private func created(_ path: String) -> Date? { (try? FileManager.default.attributesOfItem(atPath: path))?[.creationDate] as? Date }

  /// A capsule to press: a question's answers, a list row's choices, a notice's.
  private struct Pill: ViewModifier {
    var on = false
    /// In a list row or a notice, which keep chrome's type.
    var small = false
    @State private var hover = false
    func body(content: Content) -> some View {
      content.font(Typography.font(small ? Typography.chromeStrong : Typography.chatDetailStrong)).foregroundStyle(on || hover ? C.textPrimary : C.textSecondary).lineLimit(1)
        .padding(.horizontal, small ? 12 : 14).frame(height: small ? RowHeight.default : RowHeight.control)
        .background(on ? W.strongest : hover ? W.strong : W.soft, in: Capsule())
        .contentShape(Capsule()).onHover { hover = $0 }
        .animation(.easeOut(duration: Motion.overlayDuration), value: hover)
    }
  }

  /// `.plain` with a press: Mate's pills and icons sink and dim under the click, so it reads as taken.
  private struct Press: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
      configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
        .scaleEffect(configuration.isPressed && !reduceMotion ? CGFloat(Motion.pressScale) : 1)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: configuration.isPressed)
    }
  }

  private struct Kbd: View {
    let keys: String
    var body: some View {
      Text(verbatim: keys).font(Typography.font(Typography.micro, family: .mono)).foregroundStyle(C.textTertiary)
        .padding(.horizontal, 5).frame(height: 16).overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(L.strong))
    }
  }

  /// Comes into place as it appears: fades in from a few points off within a screen change's time, so what takes a moment
  /// to build arrives instead of popping (owner, 2026-12-22). Only drawn: no layout runs per frame, and nothing inside takes
  /// the animation (a Mate's face would glide in behind its row).
  struct Arrive: ViewModifier {
    var x: CGFloat = 0
    var y: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var here = false
    func body(content: Content) -> some View {
      content.transaction(value: here) { $0.animation = nil }
        .modifier(Come(t: here || reduceMotion ? 1 : 0, x: x, y: y))
        .animation(reduceMotion ? nil : .easeOut(duration: Motion.screenDuration), value: here)
        .onAppear { here = true }
    }

    /// Both read off one interpolated `t`: an offset animated by itself has no start yet when the view appears, and jumped.
    private struct Come: ViewModifier, Animatable {
      var t: Double
      let x: CGFloat, y: CGFloat
      nonisolated var animatableData: Double { get { t } set { t = newValue } }
      func body(content: Content) -> some View { content.opacity(t).offset(x: (1 - t) * x, y: (1 - t) * y) }
    }
  }

  /// Draws a frame after what stands around it: laying out a long conversation holds the main thread, and the click that
  /// opened it should light its row first.
  private struct NextFrame: ViewModifier {
    @State private var on = false
    func body(content: Content) -> some View {
      // The sleep lets the run loop draw first: a task alone still ran inside the click's own frame.
      if on { content } else { Color.clear.task { try? await Task.sleep(for: .milliseconds(1)); on = true } }
    }
  }

  /// Shows only once a wait can be felt, so a quick read does not flash it.
  private struct LateSpinner: View {
    @State private var on = false
    var body: some View {
      ProgressView().controlSize(.small).opacity(on ? 1 : 0).accessibilityLabel(tr("読み込み中…"))
        .task { try? await Task.sleep(for: .milliseconds(150)); on = true }
    }
  }

  /// A row picked as the mouse goes down, as Mail and Finder do, not once it is back up; a button on the row keeps its click.
  /// `held`: where the row is dragged to in the panel (`RowDrag.space`) once 6pt from the press; nil once let go or called off.
  private struct PickOnPress: ViewModifier {
    let pick: () -> Void
    var held: (_ at: CGPoint?, _ dropped: Bool) -> Void = { _, _ in }
    @GestureState private var down = false
    func body(content: Content) -> some View {
      content.gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(RowDrag.space)).updating($down) { _, down, _ in down = true }
          .onChanged { if hypot($0.translation.width, $0.translation.height) >= 6 { held($0.location, false) } }
          .onEnded { _ in held(nil, true) })
        .onChange(of: down) { _, on in if on { pick() } else { held(nil, false) } }
        .onDisappear { held(nil, false) }
        .accessibilityAction { pick() }
    }
  }

  /// The request the owner just wrote in goes to the back of the line (owner, 2026-12-24): the list's foot is the near end
  /// and its top the far one, so on its way up the row sinks behind the others, and comes up again there. Already at the
  /// top, it only sinks and comes up: the Mate has it.
  private struct ToTheBack: ViewModifier {
    let said: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
      content.keyframeAnimator(initialValue: 0.0, trigger: reduceMotion ? nil : said) { row, depth in
        row.scaleEffect(1 - 0.1 * depth).opacity(1 - 0.5 * depth)
      } keyframes: { _ in
        CubicKeyframe(1, duration: 0.18)
        CubicKeyframe(0, duration: 0.32)
      }
    }
  }

  /// A request dragged between the list, 「後で見る」 and 過去 (canvas OneDrag; owner 2026-12-23). A class, so that a move of
  /// the pointer redraws only what follows it, not the list.
  /// ponytail: the row's own gesture, not `.onDrag`: that one and a row picked on the press each want the mouse. Move to
  /// `.onDrag` once a request can be dropped outside the panel.
  @MainActor @Observable private final class RowDrag {
    enum Place { case list, later, past }
    static let space = "mateList"
    var card: TodoBoardCard?
    /// Where it would land; nil where letting go does nothing.
    var over: Place?
    /// 「後で見る」 was out of sight as the drag began: a bar over 過去 stands in for it.
    var laterBar = false
    var at = CGPoint.zero
    @ObservationIgnored var frames: [Place: CGRect] = [:]
    @ObservationIgnored var bar = CGRect.zero

    /// The place under `p`. What is neither 過去 nor 「後で見る」 is the list, the panel's head too.
    func place(_ p: CGPoint) -> Place {
      if frames[.past]?.contains(p) == true { return .past }
      if laterBar ? bar.contains(p) : frames[.later]?.contains(p) == true && frames[.list]?.contains(p) == true { return .later }
      return .list
    }
  }

  /// What is dragged, under the pointer: the tab drag's card.
  private struct RowGhost: View {
    let drag: RowDrag
    let color: Color?
    var body: some View {
      if let c = drag.card {
        HStack(spacing: 6) {
          MateFace(project: c.project ?? "", color: color, face: Mate.face(c.state), size: 16)
          Text(c.todo.title).font(Typography.font(Typography.chromeStrong)).foregroundStyle(C.textPrimary).lineLimit(1)
        }
        .padding(.horizontal, 10).frame(height: RowHeight.control).frame(maxWidth: 200).fixedSize(horizontal: true, vertical: false)
        .background(C.surface, in: RoundedRectangle(cornerRadius: Radius.card))
        .overlay(RoundedRectangle(cornerRadius: Radius.card).stroke(L.ring, lineWidth: 1))
        .opacity(0.9).offset(x: drag.at.x + 10, y: drag.at.y - 14)
        .allowsHitTesting(false).accessibilityHidden(true)
      }
    }
  }

  private extension View {
    /// The pane drop's ring and wash, while a dragged request would land here.
    func dropRing(_ on: Bool) -> some View {
      overlay {
        if on {
          RoundedRectangle(cornerRadius: Radius.card).fill(L.ring.opacity(0.18))
            .overlay(RoundedRectangle(cornerRadius: Radius.card).strokeBorder(L.ring, lineWidth: 1.5)).allowsHitTesting(false)
        }
      }
    }
    /// Tells `set` where the view is in the panel, and nil once it is gone.
    func placed(_ set: @escaping (CGRect?) -> Void) -> some View {
      onGeometryChange(for: CGRect.self) { $0.frame(in: .named(RowDrag.space)) } action: { set($0) }.onDisappear { set(nil) }
    }
  }

  /// What the threads' transcripts said when last read, kept while Clair runs: a thread opened again draws at once, and is
  /// read again only if its file changed (a first read takes 25 ms to most of a second).
  @MainActor @Observable final class MateLogs {
    static let shared = MateLogs()
    /// Each request's conversation, by card. A resumed one (a new session) stays until the new file is read.
    // ponytail: all but the open thread are dropped past 30; drop the least recent instead if reopening old ones feels slow.
    var logs: [String: (session: String, at: Date?, items: [AgentHistory.ChatItem], context: Int?)] = [:]
    /// The conversations being compacted, by card: when `/compact` was sent.
    var compacting: [String: Date] = [:]

    /// `read`: what the session has read since then. Claude Code writes the `/compact` down only once it is over, done or not.
    /// Five minutes at most, for a Mate that ended meanwhile (the longest on record took 98 s).
    func settle(_ card: String, read: [String], now: Date = .now) {
      guard let at = compacting[card] else { return }
      if now.timeIntervalSince(at) > 300 || read.contains(where: { $0.hasPrefix("/compact") }) { compacting[card] = nil }
    }

    /// Whether `card`'s conversation has to be read: another session than the one kept, or a file written since.
    func stale(_ card: String, session: String, at: Date?) -> Bool {
      guard let kept = logs[card] else { return true }
      return kept.session != session || kept.at != at
    }
    func keep(_ card: String, session: String, at: Date?, _ items: [AgentHistory.ChatItem], context: Int? = nil) {
      if logs.count >= 30, logs[card] == nil { logs = [:] }
      logs[card] = (session, at, items, context)
    }
  }

  // MARK: - The list and the conversation

  /// A wash while the pointer is on a thread's message, as in Slack.
  private struct HoverWash: ViewModifier {
    var radius: CGFloat = 0
    /// A message's words: under the pointer a button copies them whole (canvas OneMate). A drag selects one paragraph at a time.
    var copy: String?
    @State private var on = false
    @State private var copied = false
    func body(content: Content) -> some View {
      content.background(on ? W.faint : .clear, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(alignment: .topTrailing) {
          if let copy, !copy.isEmpty {
            let shape = RoundedRectangle(cornerRadius: Radius.control, style: .continuous), label = copied ? tr("コピーしました") : tr("コピー")
            Button {
              copyToPasteboard(copy); copied = true
              DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
            } label: { Image(systemName: copied ? "checkmark" : "doc.on.doc").font(.system(size: 12)).frame(width: 28, height: 28) }
              .buttonStyle(HoverWashStyle(radius: Radius.control)).foregroundStyle(C.textSecondary)
              .background(C.panel, in: shape).overlay(shape.strokeBorder(L.strong).allowsHitTesting(false))
              .help(label).accessibilityLabel(label)
              .padding(.top, 6).padding(.trailing, 16).opacity(on ? 1 : 0)
          }
        }
        .onHover { on = $0 }
        .animation(.easeOut(duration: Motion.overlayDuration), value: on)
    }
  }

  /// What stands beside a Mate's name: its Project, or 専任 for a specialist (owner, 2026-12-17).
  func matePlace(_ project: String) -> String { project.hasPrefix(Mate.Specialist.prefix) ? tr("専任") : project }

  /// Every Mate session's reply count, kept for the app's life and shared by the list and the conversation:
  /// kept in a view, each opening of it read every transcript again before a single row had its count.
  @MainActor @Observable final class MateTallies {
    struct Count: Equatable { let at: Date, count: Int, said: Date?, word: Date? }
    static let shared = MateTallies()
    private(set) var counts: [String: Count] = [:]
    @ObservationIgnored private var tallies: [String: AgentHistoryReader.ReplyTally] = [:]
    @ObservationIgnored private var busy: Set<String> = []

    /// Keeps `sessions` (the first row's first) counted until cancelled.
    func follow(_ sessions: [String]) async {
      while !Task.isCancelled { await look(sessions); try? await Task.sleep(for: .seconds(1)) }
    }

    /// Reads what the transcripts gained since last time, off the main thread, four at once; each count shows as it is read.
    // ponytail: one stat per listed session a second; watch ~/.claude/projects if thousands of requests are listed.
    private func look(_ sessions: [String]) async {
      let mine = sessions.filter { busy.insert($0).inserted }
      defer { busy.subtract(mine) }
      typealias Tally = AgentHistoryReader.ReplyTally
      // A first read is a whole file, so each goes alone; the rest are a stat and a few new lines, all together.
      var chunks: [[(String, Tally?)]] = [mine.compactMap { s in tallies[s].map { (s, $0) } }]
      chunks += mine.filter { tallies[$0] == nil }.map { [($0, nil)] }
      var rest = chunks[...]
      await withTaskGroup(of: [(String, Tally)].self) { group in
        func next() {
          guard !Task.isCancelled, let chunk = rest.popFirst() else { return }
          group.addTask(priority: .userInitiated) {
            chunk.compactMap { s, old in
              var t = old ?? Tally()
              return t.update(session: s) || old == nil ? (s, t) : nil
            }
          }
        }
        for _ in 0..<4 { next() }
        var fresh = counts, shown = ContinuousClock.now
        for await read in group {
          for (s, t) in read {
            tallies[s] = t
            guard let at = t.at else { continue }
            let new = Count(at: at, count: t.replies, said: t.lastSaid, word: t.lastWord), old = fresh[s]
            // A working Mate writes many times a second; its row's clock only counts minutes.
            if old == nil || old?.count != new.count || old?.said != new.said || old?.word != new.word || abs(at.timeIntervalSince(old!.at)) > 15 { fresh[s] = new }
          }
          next()
          if fresh != counts, shown.duration(to: .now) > .milliseconds(100) { publish(fresh); shown = .now }
        }
        publish(fresh)
      }
    }

    /// Another pane's look may have counted other sessions meanwhile: only newer counts go in.
    private func publish(_ fresh: [String: Count]) {
      let now = counts.merging(fresh) { $0.at > $1.at ? $0 : $1 }
      if now != counts { counts = now }
    }
  }

  /// Redrawn only when its data changes: the closures only reach the store. Without it every render of the shell (a
  /// keystroke, a paste or a tab change in the files column) re-ran the screen's body and re-parsed the open thread.
  /// Around the screen, not on it: SwiftUI also compares the `self` its body's closures capture, and an `==` that does not
  /// see `@State` made it skip what only that changes (an opened 途中経過, a read thread's dot).
  private struct MateScreenGate: View, @MainActor Equatable {
    let screen: MateScreen
    static func == (a: Self, b: Self) -> Bool {
      let l = a.screen, r = b.screen
      return l.cards == r.cards && l.archived == r.archived && l.projects == r.projects && l.colors == r.colors && l.roots == r.roots
        && l.previewing == r.previewing && l.selected == r.selected && l.poll == r.poll && l.sent == r.sent
        && l.pane?.focused == r.pane?.focused && l.side?.agents == r.side?.agents && l.side?.current == r.side?.current
        && l.side?.keys == r.side?.keys && l.side?.folded == r.side?.folded && l.side?.doing == r.side?.doing && l.subagents == r.subagents
    }
    var body: some View { screen }
  }

  struct MateScreen: View {
    /// See `MateScreenGate`.
    func equatable() -> some View { EquatableView(content: MateScreenGate(screen: self)) }
    let cards: [TodoBoardCard]
    let archived: [TodoBoardCard]
    let agent: (TodoBoardCard) -> BoardAgent?
    /// The open Projects, most recent first.
    let projects: [String]
    /// Project → group colour (none for gray).
    let colors: [String: Color]
    /// Project → its folder, for the `/` skill suggestions.
    let roots: [String: String]
    let run: (String, CommandInput) -> Result<CommandResult, CommandError>
    let confirm: (ClairDialog) -> Void
    let reload: () -> Void
    /// Esc in a Mate's terminal (its 止める), settled as stopped at once (`ClairWorkbenchStore.interruptAgent`).
    let interrupt: (String) -> Bool
    /// What the owner sent into each thread, shown as on its way until the transcript has it (owner, 2026-12-15), and how
    /// more is sent (`ClairWorkbenchStore.sendToMate`).
    let sent: [String: [Mate.Sent]]
    let send: (_ card: String, _ text: String, _ settled: @escaping @MainActor (String?) -> Void) -> Void
    let openAgent: (AgentSession) -> Void
    let openFile: (String) -> Void
    /// A page, picture or note the Mate made, in a pane left of the conversation; and the one a pane shows now.
    let openPreview: (_ path: String) -> Void
    let previewing: String?
    @Binding var selected: String?
    /// The TODO poll's count: the body also reads the cards' sheets and times itself, so each poll still redraws it.
    var poll = 0
    /// ADR-0045: set, this is the window's Mate column and shows only `selected`'s conversation (`cards` holds just that
    /// request); × closes it by clearing `selected`.
    struct Pane {
      let focused: Bool
      let onFocus: () -> Void
    }
    var pane: Pane? = nil
    /// ADR-0045 stage 2: set, this is the sidebar's Mate panel — the one list of requests, agents started by hand and past
    /// chats. `selected` is then the request whose conversation the column shows, and setting it opens that conversation.
    struct Side {
      /// The agents started by hand (`Mate.byHand`).
      let agents: [AgentSession]
      /// What each request's agent does now (`Bash swift test`), by session.
      let doing: [String: String]
      /// The agent or past chat in the focused pane, lit instead of a request.
      let current: String?
      /// ⌥↑↓ walk the list: only while a conversation has the keyboard, as an editor moves its lines with them.
      let keys: Bool
      /// The sidebar is folded (ADR-0046): the faces stay where they are, with only the time beside them.
      var folded = false
      let focus: (AgentSession) -> Void
      let beside: (AgentSession) -> Void
      let close: (AgentSession) -> Void
      let terminal: (AgentSession) -> Void
      let openChat: (AgentHistory) -> Void
      let ask: () -> Void
    }
    var side: Side? = nil
    /// Claude Code's subagents by session, opened from a conversation's header or a row's menu.
    var subagents: [String: [ClaudeSubagent]] = [:]
    var openSubagent: (ClaudeSubagent) -> Void = { _ in }
    /// The sidebar's past chats: the last 30 days, and the older ones once asked for; and those the search words match.
    @State private var chats: [AgentHistory] = []
    @State private var chatsRead = false
    @State private var older = false
    /// The last finished search: it stays on screen until the next one is done.
    @State private var found: Mate.Found?
    @AppStorage("clair.matePastGroup") private var pastGroup = Mate.ArchiveGrouping.day
    /// The search words.
    @State private var query = ""
    /// The archive is pulled up from the list's foot (closed by default).
    @State private var showArchived = false
    /// 「後で見る」 at the list's end is unfolded, kept on this Mac.
    @AppStorage("clair.mateLaterOpen") private var showLater = true
    /// 「ほかの agent」 under it is unfolded, kept on this Mac.
    @AppStorage("clair.mateAgentsOpen") private var showAgents = true
    @State private var drag = RowDrag()
    @State private var links = Links()
    /// The open thread's reply box has the cursor.
    @FocusState private var replying: Bool
    /// The threads the owner has opened and how many replies each had then (the unread dot, `Mate.seen`).
    @AppStorage("clair.mateRead") private var readList = ""
    /// The open thread and the reply count it was last marked seen at.
    @State private var openSeen: String?
    /// The options picked and the words typed under a question, by "<card>#<question id>": a text question's answer, or
    /// the 補足 that goes with a choice as `ask.answer`'s `notes` (ADR-0030).
    @State private var choice: [String: [String]] = [:]
    @State private var notes: [String: String] = [:]
    /// Questions answered in the owner's own words instead of an option (「自分の答え」, owner 2026-12-21): the field is the answer.
    @State private var own: Set<String> = []
    /// The questions folded to one line above the reply box, by `choice`'s key and the prompt: a new or rewritten one comes unfolded.
    @State private var folded: Set<String> = []
    /// The question whose 「この問について聞く」 field is open, and what is typed in it.
    @State private var consulting: String?
    @State private var consultText = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The open field under a question sends it back (`ask.return` with the reason) instead of asking about it.
    @State private var sendingBack = false
    /// A card whose terminal is asked for before its agent is back: opened once its pane shows up.
    @State private var openWhenLive: String?
    /// The open thread's conversation as Claude Code recorded it (its session's transcript).
    private var log: [AgentHistory.ChatItem] { selected.flatMap { MateLogs.shared.logs[$0]?.items } ?? [] }
    /// The steps and the folded files the owner opened.
    @State private var unfolded: Set<String> = []
    /// How far up from its foot the thread is drawn, by `Mate.height`: laying out all of a long one at once held the window
    /// for up to half a second on every opening, so what fills the column comes first and the rest after it (`drawOlder`).
    /// Not a LazyVStack: it guesses the heights out of sight, and the thread jumped as it was read.
    @State private var drawn = 1600.0
    /// The 「ファイル N」 list is open.
    @State private var filesOpen = false
    /// The open thread's context sheet (canvas MateContext).
    @State private var contextOpen = false
    /// Each session's 「N 件の返信」 and its transcript's time when counted (owner, 2026-12-16).
    private var replyCounts: [String: MateTallies.Count] { MateTallies.shared.counts }

    private func unread(_ c: TodoBoardCard) -> Bool { Mate.unread(c, replies: replies(c), seen: seen) }
    /// `readList` parsed once, not once per row.
    private static var seenMemo: (list: String, seen: [String: Int?]) = ("", [:])
    private var seen: [String: Int?] {
      if Self.seenMemo.list != readList { Self.seenMemo = (readList, Mate.seen(readList)) }
      return Self.seenMemo.seen
    }
    /// Its reply count has been read (a thread without a session has nothing more to count).
    private func counted(_ c: TodoBoardCard) -> Bool { c.todo.session.map { replyCounts[$0] != nil } ?? true }
    /// Records the thread as seen up to `replies` (nil: up to now, its count not read yet), the latest 500 kept.
    private func markSeen(_ path: String, _ replies: Int?) {
      let kept = readList.split(separator: "\n").filter { $0 != path && !$0.hasPrefix(path + "\t") }.map(String.init)
      let now = (kept + [replies.map { "\(path)\t\($0)" } ?? path]).suffix(500).joined(separator: "\n")
      if now != readList { readList = now }
    }
    /// The open thread, kept seen as it gets new replies (so 「未読にする」 on it holds until it does); a path whose count
    /// was not read yet gets it once read.
    private func markOpenSeen() {
      let all = cards + archived
      if let path = selected, let c = all.first(where: { $0.todo.path == path }) {
        let n = counted(c) ? replies(c) : nil, mark = "\(path)\t\(n.map(String.init) ?? "")"
        if mark != openSeen { openSeen = mark; markSeen(path, n) }
      } else { openSeen = nil }
      for c in all where c.todo.path != selected && seen[c.todo.path] == .some(nil) && counted(c) { markSeen(c.todo.path, replies(c)) }
    }
    private func color(_ p: String?) -> Color? { p.flatMap { colors[$0] } }
    /// An unread thread (`Mate.unread`): a red dot, as an unread badge (2026-12-16 owner).
    private var unreadDot: some View { Circle().fill(C.danger).frame(width: 8, height: 8).accessibilityLabel(tr("未読")) }

    var body: some View {
      if let side { sideList(side) } else { paneThread }
    }

    /// The conversation alone, as the Mate column (`pane`). The keyboard follows its focus, and a click in its box focuses it.
    @ViewBuilder private var paneThread: some View {
      let session = current?.todo.session
      Group {
        if current == nil {
          // Not read yet (a restored layout), or its card is gone.
          Text(poll == 0 ? "" : tr("この依頼は見つかりません")).font(Typography.font(Typography.sidebar)).foregroundStyle(C.textTertiary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          // Held to the column's width: a picture shrinks with it instead of spilling over the panes.
          GeometryReader { g in
            thread.frame(width: g.size.width, alignment: .leading).environment(\.matePictureWidth, min(360, max(g.size.width - 96, 120)))
          }
        }
      }
      .background(C.canvas).clipped()
      .task(id: session) { if let session { await MateTallies.shared.follow([session]) } }
      .onChange(of: replyCounts) { markOpenSeen() }
      .onChange(of: cards) { _, now in openLive(now); markOpenSeen() }
      .onChange(of: selected, initial: true) { markOpenSeen() }
      .onChange(of: pane?.focused) { _, on in if on == true { replying = true } }
      .onChange(of: replying) { _, on in if on, pane?.focused == false { pane?.onFocus() } }
    }

    /// Goes to the terminal asked for before its agent was back (`openWhenLive`).
    private func openLive(_ now: [TodoBoardCard]) {
      guard let path = openWhenLive, let a = now.first(where: { $0.todo.path == path }).flatMap(agent) else { return }
      openWhenLive = nil; openAgent(a.session)
    }

    // MARK: List

    /// The 「アーカイブ済み」 box: what the owner put away (`archived: true`, still in `cards`) and the done ones past `board.doneDays`.
    private var shelved: [TodoBoardCard] { (cards.filter { $0.todo.mate && $0.todo.archived }) + archived.filter(\.todo.mate) }

    /// The requests in one list, the latest at the top (owner 2026-12-18). A search reaches archived ones too.
    private var requests: [TodoBoardCard] {
      let all = cards + archived
      return Mate.recent(searching ? all.filter { found?.cards.contains($0.todo.path) == true } : Mate.visible(all, query: ""), when: when)
    }

    /// Since when 「後で見る」 holds the request, nil when it is in the list.
    private func aside(_ c: TodoBoardCard) -> Date? {
      guard c.todo.later != nil else { return nil }
      let t = c.todo.session.flatMap { replyCounts[$0] }
      // A prompt in the terminal leaves no words, only the tool call in the transcript.
      let prompt = c.state == .blocked && c.asking == 0 ? t?.at : nil
      let asked = c.asking > 0 ? modified(DecisionSheet.folder(card: c.todo.path) + "/ask.json") : nil
      return Mate.aside(c, moved: [t?.word, t?.said, prompt, asked, sent[c.todo.path]?.last?.at].compactMap { $0 }.max())
    }

    private typealias Later = (card: TodoBoardCard, since: Date)
    /// The list, and what was put aside for later, the last put first. A search takes them all as one list.
    private func split(_ all: [TodoBoardCard]) -> (now: [TodoBoardCard], later: [Later]) {
      guard !searching else { return (all, []) }
      var now: [TodoBoardCard] = [], later: [Later] = []
      for c in all { if let since = aside(c) { later.append((c, since)) } else { now.append(c) } }
      return (now, later.sorted { $0.since > $1.since })
    }
    private func laterShown(_ later: [Later]) -> [TodoBoardCard] { showLater ? later.map(\.card) : [] }

    /// 「後で見る N」 at the list's end (canvas OneMate): quiet rows, each with how long ago it was put there.
    /// One view, not rows of the lazy list: a request is dropped on it as a whole.
    @ViewBuilder private func laterSection(_ later: [Later]) -> some View {
      if !later.isEmpty {
        VStack(alignment: .leading, spacing: 4) {
          heading(tr("後で見る"), later.count, $showLater)
          if showLater { ForEach(later, id: \.card.todo.path) { row($0.card, clock: mateAgo($0.since)).id($0.card.todo.path) } }
        }.dropRing(drag.over == .later && !drag.laterBar).placed { drag.frames[.later] = $0 }
      }
    }

    // MARK: Dragging a request

    private func place(_ c: TodoBoardCard) -> RowDrag.Place {
      c.todo.archived || archived.contains { $0.todo.path == c.todo.path } ? .past : aside(c) != nil ? .later : .list
    }

    /// The row's menu by hand: nothing for the place it is in, nor 「後で見る」 for one that still works.
    private func hold(_ c: TodoBoardCard, _ at: CGPoint?, _ dropped: Bool) {
      guard let at else {
        guard drag.card?.todo.path == c.todo.path else { return }
        let to = drag.over
        drag.card = nil; drag.over = nil; drag.laterBar = false
        if dropped, let to { move(c, to) }
        return
      }
      guard !searching, !narrow else { return }  // one list then, with no 「後で見る」 or 過去 to drop on
      if drag.card == nil {
        let list = drag.frames[.list] ?? .zero
        // The heading and a row's worth of it, or it is no target to aim at.
        drag.laterBar = place(c) != .later && c.state != .running && !(drag.frames[.later].map { $0.minY + 60 < list.maxY && $0.maxY > list.minY + 30 } ?? false)
        drag.card = c
      }
      guard drag.card?.todo.path == c.todo.path else { return }
      drag.at = at
      let to = drag.place(at), over = to == place(c) || (to == .later && c.state == .running) ? nil : to
      if drag.over != over { drag.over = over }
    }

    private func move(_ c: TodoBoardCard, _ to: RowDrag.Place) {
      switch to {
      case .past: archive([c], true)
      case .later: putAside(c, true)
      case .list: if place(c) == .past { archive([c], false) } else { putAside(c, false) }
      }
    }

    /// 「後で見る」 while a request is held and the section is out of sight or empty.
    @ViewBuilder private var laterBar: some View {
      if drag.laterBar {
        HStack(spacing: 6) {
          Image(systemName: "clock").font(.system(size: 9, weight: .semibold)).frame(width: 10)
          Text(tr("後で見る")).font(Typography.font(Typography.sidebarStrong))
          Spacer(minLength: 0)
        }.foregroundStyle(C.textTertiary).padding(.horizontal, 16).frame(height: 36)
        .overlay(alignment: .top) { Rectangle().fill(L.hairline).frame(height: 1) }
        .dropRing(drag.over == .later).placed { drag.bar = $0 ?? .zero }
      }
    }

    private var narrow: Bool { side?.folded == true }
    /// What folding takes away goes in its first half; what it puts there comes in the second, so they are never over each other.
    private static let secondHalf = AnyTransition.opacity.animation(.easeOut(duration: Motion.screenDuration / 2).delay(Motion.screenDuration / 2))
    private static let words = AnyTransition.asymmetric(insertion: secondHalf, removal: .opacity.animation(.easeOut(duration: Motion.screenDuration / 2)))

    /// A section's heading; folded, a line stands for it.
    @ViewBuilder private func heading(_ title: String, _ count: Int, _ open: Binding<Bool>) -> some View {
      if narrow { Rectangle().fill(L.hairline).frame(height: 1).padding(.horizontal, 10).padding(.vertical, 6).accessibilityLabel(title) }
      else { SidebarHeading(title, count: count, open: open).padding(.horizontal, -5).transition(Self.words) }
    }

    /// 「ほかの agent N」 under the requests (canvas OneMate; owner 2026-12-23): the agents started by hand, not mixed with them.
    @ViewBuilder private func agentSection(_ agents: [Mate.Entry]) -> some View {
      if !agents.isEmpty {
        heading(tr("ほかの agent"), agents.count, $showAgents)
        if showAgents { ForEach(agents) { entry($0, clock: nil).id($0.id) } }
      }
    }

    /// Slack's keys, also while typing: ⌥↑ / ⌥↓ open the request above / below, ⌥⇧↑ / ⌥⇧↓ the nearest one that waits
    /// on you or is unread (2026-12-16 owner).
    /// ponytail: they also win over a focused ⌘J shell, as the diff's ⌥↑↓ do; gate on the shell's focus if a shell needs them.
    private func listKeys(_ order: [TodoBoardCard]) -> some View {
      let paths = order.map(\.todo.path)
      let flagged = Set(order.filter { (Mate.needsYou($0) || unread($0)) && aside($0) == nil }.map(\.todo.path))
      return ZStack {
        ForEach([(KeyEquivalent.upArrow, -1), (.downArrow, 1)], id: \.1) { key, d in
          Button("") { if let p = Mate.step(paths, from: selected, by: d) { selected = p } }
            .keyboardShortcut(key, modifiers: .option)
          Button("") { if let p = Mate.step(paths, from: selected, by: d, where: flagged.contains) { selected = p } }
            .keyboardShortcut(key, modifiers: [.option, .shift])
        }
      }.opacity(0).frame(width: 0, height: 0).accessibilityHidden(true)
    }

    private func searchBox(_ prompt: String) -> some View {
      HStack(spacing: 6) {
        Image(systemName: "magnifyingglass").font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted)
        TextField(prompt, text: $query).textFieldStyle(.plain)
          .font(Typography.font(Typography.chrome)).foregroundStyle(C.textPrimary)
          .onExitCommand { query = "" }.accessibilityLabel(prompt)
        if !query.isEmpty {
          Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(C.textMuted) }
            .buttonStyle(Press()).accessibilityLabel(tr("検索を消す"))
        }
      }.padding(.horizontal, 10).frame(height: 28).fieldWell()
    }

    /// 「新しい依頼」 on top of the list; folded, its ＋ alone, over the faces.
    private func askRow(_ action: @escaping () -> Void) -> some View {
      Button(action: action) {
        HStack(spacing: 8) {
          Image(systemName: "plus").font(.system(size: 14, weight: .medium)).foregroundStyle(C.textSecondary).frame(width: 16)
          if !narrow {
            Text(tr("新しい依頼")).font(Typography.font(Typography.sidebarStrong)).foregroundStyle(C.textPrimary).transition(Self.words)
            Spacer(minLength: 4)
            Text(verbatim: "⌘⇧I").font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted).transition(Self.words)
          }
        }.lineLimit(1).padding(.leading, narrow ? 32 : 12).padding(.trailing, narrow ? 0 : 12)
        .frame(maxWidth: .infinity, alignment: .leading).frame(height: RowHeight.control).contentShape(Rectangle())
      }.buttonStyle(HoverWashStyle(radius: Radius.card)).help(tr("新しい依頼")).accessibilityLabel(tr("新しい依頼"))
    }

    private func groupMenu(_ group: Binding<Mate.ArchiveGrouping>) -> some View {
      Menu {
        Picker(tr("まとめ方"), selection: group) {
          ForEach(Mate.ArchiveGrouping.allCases, id: \.self) { Text(groupName($0)).tag($0) }
        }.pickerStyle(.inline).labelsHidden()
      } label: {
        Text(groupName(group.wrappedValue)).font(Typography.font(Typography.chrome))
      }.menuStyle(.button).buttonStyle(HoverWashStyle(radius: Radius.control)).menuIndicator(.visible).fixedSize()
        .foregroundStyle(C.textTertiary).help(tr("まとめ方")).accessibilityLabel(tr("まとめ方"))
    }

    private func groupName(_ g: Mate.ArchiveGrouping) -> String {
      switch g { case .none: tr("まとめない"); case .mate: tr("Mate ごと"); case .day: tr("日ごと") }
    }

    /// A group's heading in the open archive: the Mate's face, name and Project, or the day (今日, 昨日, 12月20日(日)).
    @ViewBuilder private func groupHead(_ by: Mate.ArchiveGrouping, _ project: String?, _ day: Date?) -> some View {
      Group {
        if narrow {
          Rectangle().fill(L.hairline).frame(height: 1)
        } else if by == .mate {
          HStack(spacing: 6) {
            MateFace(project: project ?? "", color: color(project), face: .idle, size: 16)
            Text(verbatim: Mate.name(project)).font(Typography.font(Typography.sidebarStrong)).foregroundStyle(C.textSecondary)
            if let p = project { Text(verbatim: matePlace(p)).font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted) }
          }
        } else {
          Text(verbatim: mateDay(day)).font(Typography.font(Typography.sidebarStrong)).foregroundStyle(C.textSecondary)
        }
      }.lineLimit(1).padding(.horizontal, 10).padding(.top, 8).accessibilityAddTraits(.isHeader)
    }

    // MARK: The sidebar's list (ADR-0045)

    private var asked: Bool { !query.allSatisfy(\.isWhitespace) }
    /// The list shows a search's result: from the first one done until the field is empty.
    private var searching: Bool { asked && found != nil }
    /// What a search depends on.
    private struct SearchKey: Equatable { let query: String, chats: Int, cards: [TodoBoardCard], archived: [TodoBoardCard] }
    /// The Project of a past chat: the open one at its folder, else the folder's name.
    private func place(_ h: AgentHistory) -> String? {
      h.project.map { p in roots.first { $0.value == p }?.key ?? URL(filePath: p).lastPathComponent }
    }
    private func project(_ e: Mate.Entry) -> String? {
      switch e { case .request(let c): c.project; case .agent(let s): s.project; case .chat(let h): place(h) }
    }
    private func date(_ e: Mate.Entry) -> Date? {
      switch e {
      case .request(let c): return when(c)
      case .chat(let h): return h.date
      case .agent(let s):
        // As a request's: when the owner last spoke. One that says nothing about its time was just opened, or is not Claude
        // Code: at the top, where it is not missed.
        let t = s.sessionID.flatMap { replyCounts[$0] }
        return t?.said ?? s.since ?? t?.at ?? .distantFuture
      }
    }
    private func matches(_ s: AgentSession) -> Bool {
      guard searching, let words = found?.query.lowercased().split(whereSeparator: \.isWhitespace) else { return true }
      let text = [s.title, s.activity, s.detail, s.project, s.cwd].compactMap { $0 }.joined(separator: "\n").lowercased()
      return words.allSatisfy { text.contains($0) }
    }

    /// The Mate panel (canvas OneMate / OnePast): the requests, the latest first, the agents started by hand under them, and
    /// 過去 pulled up from its foot. One search reaches the requests, the agents and the past chats at once.
    private func sideList(_ side: Side) -> some View {
      let (reqs, later) = split(requests)
      let past = Mate.past(searching ? found?.chats ?? [] : chats, cards: cards + archived, agents: side.agents)
      let now = Mate.grouped(reqs.map(Mate.Entry.request) + (searching ? past.map(Mate.Entry.chat) : []),
                             by: .none, project: project, when: date).first ?? []
      let others = Mate.grouped(side.agents.filter(matches).map(Mate.Entry.agent), by: .none, project: project, when: date).first ?? []
      let drawer = showArchived && !searching
        ? Mate.grouped(shelved.map(Mate.Entry.request) + past.map(Mate.Entry.chat), by: pastGroup, project: project, when: date) : []
      func requestsIn(_ e: [Mate.Entry]) -> [TodoBoardCard] { e.compactMap { if case .request(let c) = $0 { c } else { nil } } }
      let put = requestsIn(drawer.flatMap { $0 }), order = requestsIn(now) + laterShown(later) + put
      // Those under a folded 「後で見る」 too: what is said in one brings it back.
      let sessions = (requestsIn(now) + later.map(\.card) + put).compactMap(\.todo.session) + side.agents.compactMap(\.sessionID)
      return VStack(alignment: .leading, spacing: 0) {
        askRow(side.ask).padding(.horizontal, narrow ? 0 : 5).padding(.top, 6).padding(.bottom, 3)
        if !narrow { searchBox(tr("依頼・過去を検索")).padding(.horizontal, 10).padding(.bottom, 6).transition(Self.words) }
        ScrollViewReader { proxy in
          VStack(spacing: 0) {
            ScrollView {
              LazyVStack(alignment: .leading, spacing: 3) {
                ForEach(now) { e in
                  let said = sent[e.id]?.last?.at
                  entry(e, clock: nil).id(e.id).modifier(ToTheBack(said: said)).zIndex(said == nil ? 0 : -1)
                }
                laterSection(later)
                agentSection(others)
                if now.isEmpty, later.isEmpty, others.isEmpty, poll > 0, !narrow {
                  Text(searching ? tr("見つかりません") : tr("まだありません"))
                    .font(Typography.font(Typography.sidebar)).foregroundStyle(C.textTertiary).padding(14)
                }
                if searching { olderRow(tr("1 か月以上前のチャットも探す")) }
              }.padding(.horizontal, 5).padding(.bottom, 8)
              // Only what the owner sends moves rows: a search, the poll and a drop reorder at once.
              .animation(reduceMotion ? nil : .smooth, value: sent.compactMapValues { $0.last?.at })
              .clairScroller()
            }.dropRing(drag.over == .list).placed { drag.frames[.list] = $0 }
            laterBar
            VStack(spacing: 0) {
              if !searching { pastBar(reqs) }
              if showArchived, !searching {
                ScrollView {
                  LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(drawer, id: \.first?.id) { group in
                      if pastGroup != .none, let first = group.first { groupHead(pastGroup, project(first), date(first)) }
                      ForEach(group) { e in entry(e, clock: pastGroup == .day ? date(e)?.formatted(date: .omitted, time: .shortened) : date(e).map { listTime($0) }).id(e.id) }
                    }
                    if !narrow { olderRow(tr("1 か月以上前のチャットも表示")) }
                  }.padding(.horizontal, 5).padding(.bottom, 8).clairScroller()
                }.transition(.move(edge: .bottom))
              }
            }.dropRing(drag.over == .past).placed { drag.frames[.past] = $0 }
          }.clipped()
          .onChange(of: selected) { _, p in if let p { withAnimation(.snappy) { proxy.scrollTo(p) } } }
        }
      }
      .overlay(alignment: .topLeading) { RowGhost(drag: drag, color: color(drag.card?.project)) }
      .coordinateSpace(name: RowDrag.space)
      .background { if side.keys { listKeys(order) } }
      .onChange(of: narrow) { if narrow { query = "" } }  // its field is out of sight
      .task(id: Set(sessions)) { await MateTallies.shared.follow(sessions) }
      // Read again as 過去 opens: a chat that just ended is there.
      .task(id: [showArchived, older]) { await readChats(fresh: showArchived) }
      .task(id: SearchKey(query: query, chats: chats.count, cards: cards, archived: archived)) {
        guard asked else { found = nil; return }
        guard let hits = await Mate.search(cards + archived, chats: chats, query: query), !Task.isCancelled else { return }
        found = hits
      }
      .onChange(of: replyCounts) { markOpenSeen() }
      .onChange(of: cards) { _, now in openLive(now); markOpenSeen() }
      .onChange(of: selected, initial: true) { markOpenSeen() }
    }

    private func readChats(fresh: Bool) async {
      let store = AgentHistoryStore.shared
      func read(_ recent: [AgentHistory]) async {
        let all = older ? await recent + store.load(.archive) : recent
        if !Task.isCancelled { chats = all; chatsRead = true }
      }
      await read(store.load(.recent))
      if fresh, !Task.isCancelled { await read(store.refresh(.recent)) }
    }

    /// At the foot of 過去 or of a search: the chats past 30 days are read only when asked for.
    @ViewBuilder private func olderRow(_ title: String) -> some View {
      if !chatsRead {
        Text(tr("読み込み中…")).font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted).padding(10)
      } else if !older {
        Button { older = true; chatsRead = false } label: { Text(verbatim: title).padding(.horizontal, 10).frame(height: RowHeight.control) }
          .buttonStyle(HoverWashStyle(radius: Radius.control)).font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary)
      }
    }

    /// The bar at the panel's foot: 「過去」 pulls up what was put away and every past chat. No count: it only ever grows (owner 2026-12-23).
    private func pastBar(_ requests: [TodoBoardCard]) -> some View {
      let done = requests.filter { $0.state == .done && !$0.todo.archived && !unread($0) }
      return HStack(spacing: 6) {
        Button { withAnimation(.snappy) { showArchived.toggle() } } label: {
          HStack(spacing: 6) {
            Image(systemName: showArchived ? "chevron.down" : "chevron.up").font(.system(size: 9, weight: .semibold)).frame(width: 10)
            Text(tr("過去")).font(Typography.font(Typography.sidebarStrong))
          }.foregroundStyle(C.textTertiary).contentShape(Rectangle())
        }.buttonStyle(Press()).help(tr("アーカイブした依頼と過去のチャット"))
        Spacer(minLength: 0)
        if narrow { EmptyView() } else if showArchived { groupMenu($pastGroup) } else if !done.isEmpty {
          Button { archive(done, true) } label: { Text(tr("すべてアーカイブ")).lineLimit(1).padding(.horizontal, 6) }
            .buttonStyle(HoverWashStyle(radius: Radius.control)).font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary)
            .help(tr("完了をすべてアーカイブ"))
        }
      }.padding(.leading, 16).padding(.trailing, 10).frame(height: 36)
      .overlay(alignment: .top) { Rectangle().fill(L.hairline).frame(height: 1) }
      .overlay(alignment: .bottom) { if showArchived { Rectangle().fill(L.hairline).frame(height: 1) } }
    }

    @ViewBuilder private func entry(_ e: Mate.Entry, clock: String?) -> some View {
      switch e {
      case .request(let c): if clock == nil, Mate.needsYou(c) { waiting(c) } else { row(c, clock: clock) }
      case .agent(let s): agentRow(s)
      case .chat(let h): chatRow(h, clock: clock ?? listTime(h.date))
      }
    }

    /// An agent started by hand (a terminal's, or a chat pane): its provider's icon, its title, and what it is at.
    private func agentRow(_ s: AgentSession) -> some View {
      let (trailing, tint): (String, Color) = switch s.status {
      case .running: (tr("作業中 %@", mateAgo(s.since)).trimmingCharacters(in: .whitespaces), C.success)
      case .attention: (tr("入力待ち"), C.attention)
      case .blocked: (tr("あなた待ち"), C.attention)
      case .done: (tr("完了"), C.textSecondary)
      case .idle: (tr("待機中"), C.textMuted)
      case .exited(let code): code == 0 ? (tr("正常終了"), C.textMuted) : (tr("止まった"), C.danger)
      }
      let sub = [s.title, s.detail ?? s.doing ?? (s.chat ? tr("チャット") : tr("ターミナル")), s.project].joined(separator: " · ")
      return providerRow(AgentHistory.Provider(rawValue: s.title), title: s.activity ?? s.title, sub: sub, clock: trailing, time: mateAgo(s.since), tint: tint,
                         on: side?.current == s.id, fresh: s.status == .done, ink: C.textPrimary) {
        NSEvent.modifierFlags.contains(.command) ? side?.beside(s) : side?.focus(s)
      }.contextMenu {
        Button(tr("右に並べて開く")) { side?.beside(s) }
        if s.chat { Button(tr("ターミナルで開く")) { side?.terminal(s) } }
        subagentMenu(s.sessionID)
        Divider()
        Button(tr("閉じる")) { side?.close(s) }
      }
    }

    /// A past chat of Claude Code, Codex or OpenCode.
    private func chatRow(_ h: AgentHistory, clock: String) -> some View {
      providerRow(h.provider, title: h.title, sub: [h.provider.rawValue, place(h)].compactMap { $0 }.joined(separator: " · "), clock: clock, time: clock,
                  tint: C.textMuted, on: side?.current == h.id, fresh: false, ink: C.textSecondary) { side?.openChat(h) }
    }

    /// A list row's face: the same folded or open, 5pt from the row's edge (owner 2026-12-25; the conversation's stay 36).
    private let rowFace: CGFloat = 28

    /// A list row: the face, then its words; folded, the time alone (canvas RepoTopFolded).
    private func faceRow<Words: View>(_ face: some View, title: String, time: String, tint: Color, fresh: Bool, top: Bool = false,
                                      @ViewBuilder words: () -> Words) -> some View {
      HStack(alignment: top && !narrow ? .top : .center, spacing: narrow ? 2 : 10) {
        face.overlay(alignment: .topTrailing) {
          if narrow, fresh { unreadDot.overlay(Circle().stroke(C.canvas, lineWidth: 2).padding(-1)).offset(x: 3, y: -3) }
        }
        if narrow {
          Text(verbatim: time.replacingOccurrences(of: " ", with: "")).font(.system(size: 11)).foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: 36).accessibilityLabel(title + " " + time)
            .transition(.asymmetric(insertion: Self.secondHalf, removal: .identity))
        } else {
          words().transition(Self.words)
        }
      }
      .padding(.leading, 5).padding(.trailing, narrow ? 1 : 10).padding(.vertical, 5)
      .help(narrow ? title : "")
    }

    private func providerRow(_ provider: AgentHistory.Provider?, title: String, sub: String, clock: String, time: String, tint: Color, on: Bool, fresh: Bool,
                             ink: Color, pick: @escaping () -> Void) -> some View {
      faceRow(
        Group {
          if let provider { ProviderAvatar(provider: provider, size: 20) } else { Image(systemName: "terminal").font(.system(size: 13)).foregroundStyle(C.textTertiary) }
        }.frame(width: rowFace, height: rowFace).background(provider?.tint.opacity(0.16) ?? C.surfaceActive, in: RoundedRectangle(cornerRadius: 6, style: .continuous)),
        title: title, time: time, tint: tint, fresh: fresh) {
        VStack(alignment: .leading, spacing: 4) {
          HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(verbatim: title).font(Typography.font(fresh || on ? Typography.sidebarStrong : Typography.sidebar)).foregroundStyle(on ? C.textPrimary : ink).lineLimit(1)
            Spacer(minLength: 4)
            if fresh { unreadDot }
            Text(verbatim: clock).font(Typography.font(Typography.chrome)).foregroundStyle(tint).lineLimit(1).fixedSize()
          }
          Text(verbatim: sub).font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted).lineLimit(1)
        }
      }
      .sidebarSelection(on).modifier(HoverWash(radius: Radius.card))
      .contentShape(Rectangle())
      .modifier(PickOnPress(pick: pick))
      .accessibilityElement(children: .combine).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder private func subagentMenu(_ session: String?) -> some View {
      if let n = session.flatMap({ subagents[$0]?.count }) { Menu(tr("サブエージェント %@", n)) { subagentItems(session) } }
    }
    private func subagentItems(_ session: String?) -> some View {
      ForEach(session.flatMap { subagents[$0] } ?? []) { a in
        Button { openSubagent(a) } label: { Label("\(a.description) · \(a.type)", systemImage: a.finished ? "checkmark" : "circle.dotted") }
      }
    }

    /// あなたへ: what the Mate asks or where it stopped, framed in its colour, with the answers right on it.
    private func waiting(_ c: TodoBoardCard) -> some View {
      let on = selected == c.todo.path && side?.current == nil, (summary, tint) = line(c)
      let lead = c.state != .blocked ? tr("止まった") : c.asking > 0 ? tr("%@ が質問", Mate.name(c.project)) : tr("%@ が確認待ち", Mate.name(c.project))
      let box = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
      return faceRow(MateFace(project: c.project ?? "", color: color(c.project), face: Mate.face(c.state), size: rowFace),
                     title: c.todo.title, time: mateAgo(lastWrite(c)), tint: tint, fresh: false, top: true) {
        VStack(alignment: .leading, spacing: 6) {
          HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(c.todo.title).font(Typography.font(Typography.sidebarStrong)).foregroundStyle(C.textPrimary).lineLimit(1)
            Spacer(minLength: 4)
            Image(systemName: c.state == .blocked ? "questionmark.circle.fill" : "exclamationmark.triangle.fill").font(Typography.font(Typography.chrome)).foregroundStyle(tint)
              .accessibilityHidden(true)
            Text(verbatim: mateAgo(lastWrite(c))).font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted)
          }
          (Text(lead).fontWeight(.semibold).foregroundStyle(tint) + Text(verbatim: summary.map { " " + $0 } ?? "").foregroundStyle(C.textSecondary))
            .font(Typography.font(Typography.sidebar)).lineLimit(3)
          chips(c)
        }.padding(.vertical, 4)
      }
      .background(on ? DesignTokens.Glass.cardSelected : tint.opacity(0.07), in: box)
      .overlay(box.strokeBorder(tint.opacity(on ? 0.8 : 0.45)))
      .contentShape(Rectangle())
      .modifier(PickOnPress(pick: { selected = c.todo.path }, held: { hold(c, $0, $1) }))
      .contextMenu { menu(c) }
      .accessibilityElement(children: .contain).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    /// A request that does not wait on the owner, or an archived one: one compact row — the Mate's face, the title, and what it is at.
    /// `clock`: the time a row of the sidebar's 過去 or of 「後で見る」 shows instead.
    private func row(_ c: TodoBoardCard, clock: String? = nil) -> some View {
      let on = selected == c.todo.path && side?.current == nil, fresh = unread(c)
      // The face and the colour already say the state.
      let (trailing, tint): (String, Color) = switch c.state {
      case .running: (tr("作業中 %@", mateAgo(lastWrite(c))), C.success)
      case .idle: (tr("未着手"), C.textMuted)
      default: (mateAgo(lastWrite(c)), fresh && c.state == .done ? C.textSecondary : C.textMuted)
      }
      let detail = c.state == .done ? line(c).summary.flatMap { $0.isEmpty ? nil : $0 } : c.project.map(matePlace)
      let doing = c.state == .running ? c.todo.session.flatMap { side?.doing[$0] } : nil
      let sub = [Mate.name(c.project), doing ?? detail].compactMap { $0 }.joined(separator: " · ")
      return faceRow(MateFace(project: c.project ?? "", color: color(c.project), face: Mate.face(c.state), size: rowFace),
                     title: c.todo.title, time: clock ?? mateAgo(lastWrite(c)), tint: tint, fresh: fresh) {
        VStack(alignment: .leading, spacing: 4) {
          HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(c.todo.title).font(Typography.font(fresh || on ? Typography.sidebarStrong : Typography.sidebar))
              .foregroundStyle(c.state == .done && !fresh && !on ? C.textSecondary : C.textPrimary).lineLimit(1)
            Spacer(minLength: 4)
            if fresh { unreadDot }
            Text(verbatim: clock ?? trailing).font(Typography.font(Typography.chrome)).foregroundStyle(tint).lineLimit(1).fixedSize()
          }
          Text(verbatim: sub).font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted).lineLimit(1)
        }
      }
      .sidebarSelection(on).modifier(HoverWash(radius: Radius.card))
      .contentShape(Rectangle())
      .modifier(PickOnPress(pick: { selected = c.todo.path }, held: { hold(c, $0, $1) }))
      .contextMenu { menu(c) }
      .accessibilityElement(children: .contain).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    /// Slack's 「N 件の返信」: the thread's words from its transcript, plus the Mate's report or question.
    private func replies(_ c: TodoBoardCard) -> Int {
      (c.todo.session.flatMap { replyCounts[$0]?.count } ?? 0) + (statusAt(c) == nil ? 0 : 1)
    }

    /// The row's line under the title: what the request is at, and its colour.
    private func line(_ c: TodoBoardCard) -> (summary: String?, color: Color) {
      let q = c.asking > 0 ? DecisionSheet.load(card: c.todo.path)?.current?.prompt : nil
      switch c.state {
      case .blocked: return (q ?? tr("ターミナルで確認を待っています"), C.attention)
      case .failed: return (c.note, C.danger)
      case .unreported: return (c.note ?? tr("報告せずに止まりました"), C.danger)
      case .done: return ([c.note, c.todo.checked].compactMap { $0 }.joined(separator: " · "), C.textSecondary)
      case .running: return (tr("進めています"), C.textSecondary)
      case .idle: return (tr("まだ始めていません"), C.textSecondary)
      }
    }

    // ponytail: the card's own files and the owner's words date a request; the transcript's mtime would reorder the list
    // on every tool call.
    private func when(_ c: TodoBoardCard) -> Date? {
      let own = c.doneAt ?? (c.asking > 0 ? modified(DecisionSheet.folder(card: c.todo.path) + "/ask.json") : nil) ?? modified(c.todo.path)
      // What the owner just sent jumps the thread to the top at once; the transcript keeps it there (owner 2026-12-21).
      return [own, c.todo.session.flatMap { replyCounts[$0]?.said }, sent[c.todo.path]?.last?.at].compactMap { $0 }.max()
    }
    /// The row's clock (owner 2026-12-17): how long since the card or its transcript was last written — for a request
    /// waiting on the owner, how long it has waited. `when` stays the sort key.
    private func lastWrite(_ c: TodoBoardCard) -> Date? {
      [when(c), c.todo.session.flatMap { replyCounts[$0]?.at }].compactMap { $0 }.max()
    }
    /// Answers right on the row: a single-choice question's options and 任せる; a stopped request's 再開する. They wrap:
    /// a line of them would cut their words.
    @ViewBuilder private func chips(_ c: TodoBoardCard) -> some View {
      if c.asking > 0, let sheet = DecisionSheet.load(card: c.todo.path), let q = sheet.current, q.kind == .single, let options = q.options {
        MateFlow(spacing: 6) {
          ForEach(options.prefix(3), id: \.id) { o in
            Button { answer(c, q, [o.id]) } label: {
              HStack(spacing: 5) {
                if q.recommended?.contains(o.id) == true { Circle().fill(C.success).frame(width: 5, height: 5) }
                Text(verbatim: o.label)
              }.modifier(Pill(small: true))
            }.buttonStyle(Press())
          }
          Button { delegate(c, q) } label: { Text(tr("任せる")).modifier(Pill(small: true)) }.buttonStyle(Press())
        }.padding(.top, 4)
      } else if c.state == .failed || c.state == .unreported {
        HStack(spacing: 6) {
          Button { resume(c, message: nil) } label: { Text(tr("再開する")).modifier(Pill(small: true)) }.buttonStyle(Press())
        }.padding(.top, 4)
      }
    }

    @ViewBuilder private func menu(_ c: TodoBoardCard) -> some View {
      subagentMenu(c.todo.session)
      Button(tr("TODO を開く")) { openFile(c.todo.path) }
      // ~/.clair is hidden in Finder: open the card folder (Mate's HTML/CSV live there), or reveal the TODO without one.
      Button(tr("Finder で表示")) { reveal(c) }
      if !c.artifacts.isEmpty {
        Menu(tr("この依頼のファイル")) {
          ForEach(c.artifacts, id: \.self) { path in
            Button((path as NSString).lastPathComponent) { selected = c.todo.path; openPreview(path) }
          }
        }
      }
      if let pr = c.todo.pr, let url = URL(string: pr), url.scheme == "https" { Button(tr("PR を開く")) { NSWorkspace.shared.open(url) } }
      // Slack's 「未読にする」: the red dot comes back until the thread is opened again or the Mate says more.
      if !unread(c), !c.todo.archived, !Mate.needsYou(c), replies(c) > 0 {
        Button(tr("未読にする")) { markSeen(c.todo.path, replies(c) - 1) }
      }
      Divider()
      if aside(c) != nil {
        Button(tr("一覧に戻す")) { putAside(c, false) }
      } else if !c.todo.archived, c.state != .running {
        Button(tr("後で見る")) { putAside(c, true) }
      }
      if c.todo.archived {
        Button(tr("アーカイブから戻す")) { archive([c], false) }
      } else {
        if c.state != .done {
          Button(tr("完了にする")) {
            if case .failure(let e) = run("todo.update", ["path": .string(c.todo.path), "done": .bool(true)]) {
              return confirm(ClairDialog(title: tr("完了にできません"), message: e.message) { _ in })
            }
            markSeen(c.todo.path, nil)  // the owner knows it is done: 「すべてアーカイブ」 takes it too
            reload()
          }
        }
        // At any time (owner, 2026-12-22): what still runs ends there, and its conversation resumes once brought back.
        Button(tr("アーカイブ")) { archive([c], true) }
      }
    }

    private func reveal(_ c: TodoBoardCard) {
      let dir = (c.todo.path as NSString).deletingPathExtension
      if FileManager.default.fileExists(atPath: dir) { NSWorkspace.shared.open(URL(fileURLWithPath: dir)) }
      else { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: c.todo.path)]) }
    }

    // MARK: Thread

    /// The open card's files and when the owner wrote, which says the round each file was made in.
    private struct Files {
      let all: [Mate.Made]
      let replies: [Date]
      func round(_ n: Int) -> [Mate.Made] { all.filter { Mate.round($0.at, replies: replies) == n } }
    }

    private var current: TodoBoardCard? { (cards + archived).first { $0.todo.path == selected } }

    @ViewBuilder private var thread: some View {
      if let c = current {
        let a = agent(c)
        // ponytail: one stat per file of the open card per render (every 2 s); cache with the card's poll if folders grow to hundreds.
        let files = Files(all: Mate.made(c.artifacts.compactMap { p in modified(p).map { (path: p, at: $0) } }), replies: Mate.replies(log))
        let sheet = c.state == .blocked && c.asking > 0 ? DecisionSheet.load(card: c.todo.path) : nil, q = sheet?.current
        VStack(alignment: .leading, spacing: 0) {
          header(c)
          Rectangle().fill(L.hairline).frame(height: 1)
          // The frame and the box show at once, the messages once they are read: they come in whole and at their end
          // instead of growing under the eye (owner, 2026-12-22).
          if c.todo.session == nil || MateLogs.shared.logs[c.todo.path] != nil {
            ScrollViewReader { proxy in
              ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                  // The report sits where it happened, so what was said after it reads below it.
                  let status = (q == nil ? statusAt(c) : nil).map { d in log.firstIndex { $0.anchor.date > d } ?? log.count }
                  let rows = Mate.rows(log, status: status, reported: [.done, .failed, .unreported].contains(c.state), running: c.state == .running, asking: q != nil)
                  let below = Mate.tail(rows.below, height: drawn)
                  let above = Mate.tail(rows.above, height: below.count < rows.below.count ? 0 : drawn - Mate.height(below))
                  if above.count + below.count == rows.above.count + rows.below.count { ownerMessage(c) }
                  // What the question points at (a query to run, a draft) is a file the Mate left: its words show it.
                  conversation(c, above, files, asking: [sheet?.background, q?.prompt, q?.context, q?.impact].compactMap { $0 }.joined(separator: " "))
                  mateMessages(c, a, rows, files, asked: q != nil)
                  conversation(c, below, files)
                  pending(c, live: a.map { !$0.session.status.isExited } ?? false, after: (rows.below.last ?? rows.above.last)?.owner ?? true && (status == nil || !rows.below.isEmpty))
                  if c.state == .running { working(c, rows, files) }
                  Color.clear.frame(height: 1).id("end")
                }.padding(.vertical, 14).frame(maxWidth: .infinity, alignment: .leading).clairScroller()
              }.defaultScrollAnchor(.bottom)
              .task { await drawOlder() }
              .background { if drawn < .infinity { BeforeScroll { drawn = .infinity } } }
              .onChange(of: log.count) { toEnd(proxy) }
              .onChange(of: sent[c.todo.path]?.count) { toEnd(proxy) }
            }.modifier(Arrive(y: 10)).modifier(NextFrame())
          } else {
            // Only a long conversation, read for the first time, takes long enough to show this.
            LateSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
          }
          if let sheet, let q { decision(c, sheet, q).layoutPriority(1) }
          standing(c, a, files)
          composer(c, a)
        }.id(c.todo.path)
        // A click anywhere on the thread puts the cursor in its box, as opening it does (owner, 2026-12-17).
        .background(ClickToFocus { replying = true })
        // A link in the Mate's words: a page opens in the browser, a file it names opens in Clair at its line.
        .environment(\.openURL, links.action { url in
          switch Mate.link(url, folder: c.todo.worktree ?? c.project.flatMap { roots[$0] } ?? WorkbenchState.workdir) {
          case .web(let u): NSWorkspace.shared.open(u)
          case .file(let path, let line): _ = run("file.open", ["path": .string(path)].merging(line.map { ["line": .int($0)] } ?? [:]) { $1 })
          case nil: break
          }
        })
        .task(id: c.todo.path + (c.todo.session ?? "")) { await follow(c.todo.path, c.todo.session) }
      }
    }

    /// The branch and the times go before the title is cut.
    private func header(_ c: TodoBoardCard) -> some View {
      ViewThatFits(in: .horizontal) { header(c, narrow: false); header(c, narrow: true) }
    }

    private func header(_ c: TodoBoardCard, narrow: Bool) -> some View {
      let sub = [mateTime(created(c.todo.path)).isEmpty ? nil : tr("%@ に依頼", mateTime(created(c.todo.path))),
                 c.state == .done ? tr("%@ に完了", mateTime(c.doneAt)) : nil].compactMap { $0 }.joined(separator: " · ")
      let ink = color(c.project) ?? C.debugBlue
      return HStack(spacing: narrow ? 6 : 10) {
        MateFace(project: c.project ?? "", color: color(c.project), face: Mate.face(c.state), size: 36).padding(.trailing, narrow ? 4 : 2)
        VStack(alignment: .leading, spacing: 4) {
          Text(c.todo.title).font(Typography.font(Typography.chatStrong)).foregroundStyle(C.textPrimary).lineLimit(1)
          // canvas MateRichA: the Mate and Project, the branch, then when it was asked and done.
          HStack(spacing: 6) {
            Text(verbatim: ([Mate.name(c.project)] + [c.project.map(matePlace)].compactMap { $0 }).joined(separator: " · "))
              .font(Typography.font(Typography.chatNote).weight(.semibold)).foregroundStyle(ink)
              .padding(.horizontal, 8).frame(height: RowHeight.compact).background(ink.opacity(0.18), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            // A narrow pane has room for whose it is, not for the rest as three "…".
            if !narrow, let b = c.todo.branch, !b.isEmpty {
              Label(b, systemImage: "arrow.triangle.branch").font(Typography.font(Typography.chatNote, family: .mono)).foregroundStyle(C.textSecondary)
                .padding(.horizontal, 8).frame(height: RowHeight.compact).background(W.medium, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            if !narrow { Text(verbatim: sub).font(Typography.font(Typography.chatNote)).foregroundStyle(C.textMuted) }
          }.lineLimit(1)
        }.help([c.todo.title, c.todo.branch, sub].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n"))
        Spacer(minLength: 8)
        Button { selected = nil } label: { Image(systemName: "xmark").font(Typography.font(Typography.chatNote)).frame(width: 32, height: 32) }
          .buttonStyle(HoverWashStyle(radius: Radius.control)).foregroundStyle(C.textTertiary).help(tr("閉じる")).accessibilityLabel(tr("閉じる"))
      }.padding(.leading, 24).padding(.trailing, narrow ? 12 : 16).frame(height: 72)
    }

    /// Where the request stands and what opens of it, in one row right on the box: the last reply and the box are what one
    /// looks at, seldom the top (owner, 2026-12-28; canvas OneMate). The buttons drop their words in a narrow pane.
    private func standing(_ c: TodoBoardCard, _ a: BoardAgent?, _ files: Files) -> some View {
      ViewThatFits(in: .horizontal) { standing(c, a, files, narrow: false); standing(c, a, files, narrow: true) }
    }

    private func standing(_ c: TodoBoardCard, _ a: BoardAgent?, _ files: Files, narrow: Bool) -> some View {
      let (label, tint): (String, Color) = switch c.state {
      case .blocked: (tr("あなた待ち"), C.attention)
      case .running: (tr("作業中"), C.success)
      case .done: (tr("完了"), C.textSecondary)
      case .failed, .unreported: (tr("止まった"), C.danger)
      case .idle: (tr("未着手"), C.textMuted)
      }
      return HStack(spacing: 4) {
        MateStateChip(label: label, tint: tint).padding(.trailing, 4)
        if !files.all.isEmpty {
          Button { filesOpen.toggle() } label: {
            let n = files.all.reduce(0) { $0 + $1.paths.count }
            Label(narrow ? "\(n)" : tr("ファイル %@", n), systemImage: "folder").fixedSize().accessibilityLabel(tr("ファイル %@", n))
              .padding(.horizontal, narrow ? 8 : 10).frame(height: RowHeight.control)
          }.buttonStyle(HoverWashStyle(radius: Radius.control)).font(Typography.font(Typography.chatNote)).foregroundStyle(C.textSecondary)
            .help(tr("この依頼のファイル")).popover(isPresented: $filesOpen, arrowEdge: .top) { fileList(c, files) }
        }
        if let n = c.todo.session.flatMap({ subagents[$0]?.count }) {
          Menu { subagentItems(c.todo.session) } label: {
            Label(narrow ? "\(n)" : tr("サブエージェント %@", n), systemImage: "arrow.turn.down.right").fixedSize()
          }.menuStyle(.button).buttonStyle(HoverWashStyle(radius: Radius.control)).menuIndicator(.hidden).fixedSize()
            .font(Typography.font(Typography.chatNote)).foregroundStyle(C.textSecondary)
            .help(tr("サブエージェント %@", n)).accessibilityLabel(tr("サブエージェント %@", n))
        }
        Spacer(minLength: 0)
        contextButton(c, a)
        if a != nil || c.todo.session != nil {
          Button { openTerminal(c, a) } label: {
            HStack(spacing: 6) { Image(systemName: "terminal"); if !narrow { Text(tr("ターミナルで開く")).fixedSize() } }
              .padding(.horizontal, narrow ? 8 : 10).frame(height: RowHeight.control)
          }.buttonStyle(HoverWashStyle(radius: Radius.control)).font(Typography.font(Typography.chatNote)).foregroundStyle(C.textSecondary)
            .help(tr("ターミナルで開く")).accessibilityLabel(tr("ターミナルで開く"))
        }
      }.padding(.horizontal, 20).frame(height: RowHeight.control)
    }

    /// How much context the conversation holds (owner, 2026-12-24; canvas MateContext), and 「今すぐ要約する」 under it. In tokens:
    /// the transcript does not say how large the window is. Hidden until a reply has told it.
    @ViewBuilder private func contextButton(_ c: TodoBoardCard, _ a: BoardAgent?) -> some View {
      let compacting = MateLogs.shared.compacting[c.todo.path] != nil
      if let n = MateLogs.shared.logs[c.todo.path]?.context {
        // Claude Code compacted by itself at about 367k (every Opus session on record, 2026-12).
        let count = "\(n / 1000)k", tint = n >= 300_000 ? C.attention : C.textSecondary
        // Only while it is free: words typed at a permission dialog would answer it.
        let free = a.map { [.idle, .done].contains($0.session.status) } ?? false
        Button { contextOpen.toggle() } label: {
          HStack(spacing: 6) {
            if compacting { ProgressView().controlSize(.mini); Text(tr("要約中")) } else {
              Image(systemName: "gauge.with.dots.needle.33percent"); Text(verbatim: count).monospacedDigit()
            }
          }.fixedSize().padding(.horizontal, 8).frame(height: RowHeight.control)
        }.buttonStyle(HoverWashStyle(radius: Radius.control)).font(Typography.font(Typography.chatNote)).foregroundStyle(tint)
          .help(tr("文脈")).accessibilityLabel(compacting ? tr("要約中") : tr("文脈 %@", count))
          .popover(isPresented: $contextOpen, arrowEdge: .top) {
            VStack(alignment: .leading, spacing: 10) {
              HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(verbatim: count).font(.system(size: 20, weight: .semibold).monospacedDigit()).foregroundStyle(n >= 300_000 ? C.attention : C.textPrimary)
                Text(tr("トークンの文脈")).foregroundStyle(C.textTertiary)
              }
              Text(tr("ここまでの会話を短い要約に置き換えます。続きはそのまま頼めます。")).foregroundStyle(C.textSecondary)
              Button { if let a { compact(c, a) } } label: {
                Text(tr("今すぐ要約する")).font(Typography.font(Typography.chatDetailStrong)).foregroundStyle(C.textPrimary)
                  .frame(maxWidth: .infinity).frame(height: RowHeight.control)
                  .background(W.strongest, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous)).contentShape(Rectangle())
              }.buttonStyle(Press()).disabled(!free || compacting).opacity(!free || compacting ? 0.5 : 1)
              Text(compacting ? tr("要約しています。1 分ほどかかります。") : free ? tr("一杯に近づくと Claude Code が自動で要約する。")
                   : a?.session.status.isExited ?? true ? tr("Mate が動いていないので要約できません。") : tr("作業が終わると要約できます。"))
                .foregroundStyle(C.textTertiary)
            }.font(Typography.font(Typography.chatNote)).fixedSize(horizontal: false, vertical: true).padding(16).frame(width: 300)
          }
      }
    }

    /// `/compact`, typed straight into the Mate's terminal: as a reply (`sendToMate`) it would stop a turn that began
    /// meanwhile and take back a 完了.
    private func compact(_ c: TodoBoardCard, _ a: BoardAgent) {
      contextOpen = false
      let at = Date.now
      if case .failure(let e) = run("agent.send", ["key": .string(a.key), "text": .string("/compact")]) {
        return confirm(ClairDialog(title: tr("要約できません"), message: e.message) { _ in })
      }
      MateLogs.shared.compacting[c.todo.path] = at
    }

    /// Slack's message: a 36pt avatar column, then the name and time; `head: false` continues the sender's run under it.
    /// `work` is what the Mate did to get here, folded into one quiet word beside the time.
    private func message<Content: View>(mate: String?, face: Mate.Face, time: Date?, head: Bool = true, work: [AgentHistory.Message] = [], copy: String? = nil,
                                        @ViewBuilder _ content: () -> Content) -> some View {
      HStack(alignment: .top, spacing: 12) {
        Group {
          if !head {
            Color.clear
          } else if let mate {
            MateFace(project: mate, color: color(mate), face: face, size: 36)
          } else {
            Text(verbatim: String(NSUserName().prefix(1)).uppercased()).font(.system(size: 15, weight: .semibold)).foregroundStyle(C.textSecondary)
              .frame(width: 36, height: 36).background(W.strongest, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
          }
        }.frame(width: 36, height: head ? 36 : 1)
        VStack(alignment: .leading, spacing: 6) {
          if head {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
              Text(verbatim: mate.map { Mate.name($0) } ?? NSUserName()).font(.system(size: 15, weight: .semibold)).foregroundStyle(C.textPrimary)
              Text(verbatim: mateTime(time)).font(Typography.font(Typography.chatNote)).foregroundStyle(C.textMuted)
              if !work.isEmpty { worked(work, until: time) }
            }
          } else if !work.isEmpty {
            worked(work, until: time)
          }
          steps(work)
          content()
        }
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 24).padding(.top, head ? 16 : 6).padding(.bottom, 8)
      .modifier(HoverWash(copy: copy))
    }

    /// What someone wrote in the thread, as Markdown (headings, lists, `code`, tables), at the chat apps' 16pt (2026-12-24 owner).
    private func markdown(_ text: String) -> some View { MateWords(text: text) }

    /// A message's text, with its links.
    private func words(_ text: String) -> some View {
      Text(inline(text)).font(Typography.font(Typography.chat)).lineSpacing(Typography.chatLeading(16)).foregroundStyle(C.textPrimary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
    }

    private func toEnd(_ proxy: ScrollViewProxy) {
      withAnimation(reduceMotion ? nil : .easeOut(duration: Motion.screenDuration)) { proxy.scrollTo("end", anchor: .bottom) }
    }

    private func drawOlder() async {
      // Once what came first has faded in; then a pause between two, for what is typed meanwhile.
      try? await Task.sleep(for: .seconds(Motion.screenDuration))
      while drawn < Mate.height(log) {
        do { try await Task.sleep(for: .milliseconds(30)) } catch { return }
        drawn += 2400
      }
      drawn = .infinity
    }

    /// Re-reads the thread's transcript every 2 seconds while it changes. Claude Code writes it; Clair only reads. A
    /// conversation read before draws at once and is brought up to date behind it.
    private func follow(_ card: String, _ session: String?) async {
      let logs = MateLogs.shared
      guard let session else {
        // Kept empty, so the thread stays up when its Mate starts and the session's file is still to be read.
        if logs.logs[card] == nil { logs.keep(card, session: "", at: nil, []) }
        return
      }
      while !Task.isCancelled {
        if let file = AgentHistoryReader.claudeTranscript(session: session) {
          let changed = modified(file.path)
          if logs.stale(card, session: session, at: changed) {
            let (items, context) = await Task.detached(priority: logs.logs[card] == nil ? .userInitiated : .utility) {
              // `chat` keeps the tool calls (for 途中経過); the first item is the card's opening.
              (Array(AgentHistory.chatItems(AgentHistoryReader.chat(file: file)?.messages ?? []).dropFirst()),
               AgentContext.claude(session: session, cwd: "").tokens)  // the folder only tells the window, not used here
            }.value
            logs.keep(card, session: session, at: changed, items, context: context)
          }
          if let since = logs.compacting[card] {
            logs.settle(card, read: await Task.detached { AgentHistoryReader.prompts(file: file, since: since) }.value)
          }
        } else if logs.logs[card] == nil {
          logs.keep(card, session: session, at: nil, [])  // no file yet: the request itself still shows
        }
        try? await Task.sleep(for: .seconds(2))
      }
    }

    /// What the Mate said and what the owner typed since the request, from the transcript. Only words are messages (owner,
    /// 2026-12-15); a round's files stand under its last words, and only the latest face says the state: an old message
    /// does not start working again (owner, 2026-12-22).
    @ViewBuilder private func conversation(_ c: TodoBoardCard, _ rows: [Mate.Row], _ files: Files, asking: String = "") -> some View {
      let last = rows.last { $0.files != nil }?.id
      ForEach(rows) { r in
        if let m = r.message, r.owner {
          message(mate: nil, face: .idle, time: m.date, head: r.head, copy: m.text) { markdown(m.text) }
        } else if r.message != nil || !r.work.isEmpty || r.files.map({ !files.round($0).isEmpty }) == true {
          message(mate: c.project ?? "", face: .idle, time: r.message?.date ?? r.work.last?.date, head: r.head, work: r.work, copy: r.message?.text) {
            if let m = r.message {
              if let reply = Mate.reply(m.text) { replyLines(reply, files) } else { markdown(m.text) }
            }
            if let n = r.files { made(c, files, round: n, words: (r.message?.text ?? "") + (r.id == last ? " " + asking : "")) }
          }
        }
      }
    }

    /// What the owner sent that the transcript does not show yet: it is on its way, and says so.
    @ViewBuilder private func pending(_ c: TodoBoardCard, live: Bool, after you: Bool) -> some View {
      let seen = log.compactMap { item -> AgentHistory.Message? in if case .message(let m) = item, m.role == "user" { m } else { nil } }
      let waiting = (sent[c.todo.path] ?? []).filter { s in !s.read && !seen.contains { $0.date >= s.at && s.isIn($0.text) } }
      ForEach(waiting.indices, id: \.self) { i in
        message(mate: nil, face: .idle, time: waiting[i].at, head: i == 0 && !you, copy: waiting[i].text) {
          words(waiting[i].text).opacity(0.7)
          HStack(spacing: 6) {
            ProgressView().controlSize(.mini)
            Text(live && Mate.bash(waiting[i].text) != nil ? tr("%@ の手が空いたらコマンドを実行します", Mate.name(c.project)) : live && !waiting[i].recalled ? tr("%@ に届けました。今の作業を止めて読みます", Mate.name(c.project)) : tr("%@ を呼び戻して渡しています", Mate.name(c.project)))
          }.font(Typography.font(Typography.chatNote)).foregroundStyle(C.textTertiary)
        }.modifier(Arrive(y: 12))
      }
    }

    /// The tools and narration behind a reply as one word, 「15 分の作業」; a click opens them (`steps`).
    private func worked(_ work: [AgentHistory.Message], until: Date?) -> some View {
      let id = "work:" + work[0].id, s = (until ?? work[work.count - 1].date).timeIntervalSince(work[0].date)
      let took = s < 60 ? tr("1 分未満の作業") : s < 3600 ? tr("%@ 分の作業", Int(s / 60)) : tr("%@ 時間の作業", Int(s / 3600))
      return Button { toggle(id) } label: {
        HStack(alignment: .firstTextBaseline, spacing: 5) { Text(took); chevron(unfolded.contains(id)) }
          .font(Typography.font(Typography.chatNote)).foregroundStyle(C.textMuted).contentShape(Rectangle())
      }.buttonStyle(Press()).help(tr("途中経過 %@ 件", work.count))
    }

    @ViewBuilder private func steps(_ work: [AgentHistory.Message]) -> some View {
      if let first = work.first, unfolded.contains("work:" + first.id) {
        VStack(alignment: .leading, spacing: 4) { ForEach(work) { step($0) } }
          .padding(.leading, 10).overlay(alignment: .leading) { Rectangle().fill(L.strong).frame(width: 1) }
          .modifier(Arrive(y: -6))
      }
    }

    private func toggle(_ id: String) { if unfolded.remove(id) == nil { unfolded.insert(id) } }
    private func chevron(_ open: Bool) -> some View {
      Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).rotationEffect(.degrees(open ? 90 : 0))
        .animation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration), value: open)
    }

    /// What the Mate is doing now, from the tool it called last: 「plan.md を書いています」.
    static func doing(_ tool: String) -> String {
      let parts = tool.split(separator: "\t", maxSplits: 1).map(String.init)
      guard parts.count == 2 else { return tool }
      switch parts[0] {
      case "Edit", "Write", "MultiEdit", "NotebookEdit": return tr("%@ を書いています", parts[1])
      case "Read": return tr("%@ を読んでいます", parts[1])
      case "Grep", "Glob", "WebSearch": return tr("%@ を探しています", parts[1])
      case "Bash": return tr("%@ を実行しています", parts[1])
      default: return parts.joined(separator: " ")
      }
    }

    static func toolIcon(_ tool: String) -> String {
      switch tool.prefix { $0 != "\t" && $0 != " " } {
      case "Read", "Edit", "Write", "MultiEdit", "NotebookEdit": "doc.text"
      case "Grep", "Glob", "LS": "magnifyingglass"
      case "Bash": "terminal"
      case "WebFetch", "WebSearch": "globe"
      default: "wrench.and.screwdriver"
      }
    }

    private func step(_ m: AgentHistory.Message) -> some View {
      let tool = m.role == "tool"
      let ink: Color = m.role == "thinking" ? C.textMuted : C.textSecondary
      return Text(verbatim: tool ? "› " + m.text.replacing("\t", with: " ") : m.text).font(Typography.font(Typography.chatNote, family: tool ? .mono : .sans))
        .foregroundStyle(ink).lineLimit(4).textSelection(.enabled)
    }

    private func ownerMessage(_ c: TodoBoardCard) -> some View {
      let text = c.body.isEmpty ? c.todo.title : c.body
      return message(mate: nil, face: .idle, time: created(c.todo.path), copy: text) { markdown(text) }
    }

    /// When the Mate's report was made or it stopped to ask in its terminal: where it sits among the messages. nil while it
    /// works or before it starts.
    private func statusAt(_ c: TodoBoardCard) -> Date? {
      switch c.state {
      case .idle, .running: nil
      case .blocked: .distantFuture
      case .done, .failed, .unreported: c.doneAt ?? modified(c.todo.path) ?? .distantFuture
      }
    }

    /// The live row at the thread's foot: who works, for how long, and on what; a click opens the steps so far.
    private func working(_ c: TodoBoardCard, _ rows: Mate.Rows, _ files: Files) -> some View {
      let work = rows.work
      let since = log.last(where: Mate.fromOwner)?.anchor.date ?? work.first?.date
      let tool = work.last { $0.role == "tool" }?.text
      return HStack(alignment: .top, spacing: 12) {
        MateFace(project: c.project ?? "", color: color(c.project), face: .work, size: 36)
        VStack(alignment: .leading, spacing: 4) {
          HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(tr("%@ が進めています", Mate.name(c.project))).font(Typography.font(Typography.chatDetailStrong)).foregroundStyle(C.textPrimary)
            if let since { Text(verbatim: mateAgo(since)).font(Typography.font(Typography.chatNote)).foregroundStyle(C.textMuted) }
          }
          if let first = work.first {
            let id = "work:" + first.id
            Button { toggle(id) } label: {
              HStack(spacing: 6) {
                Image(systemName: tool.map(Self.toolIcon) ?? "sparkles").font(.system(size: 10)).foregroundStyle(C.success)
                Text(verbatim: tool.map(Self.doing) ?? tr("途中経過 %@ 件", work.count)).lineLimit(1)
                chevron(unfolded.contains(id))
              }.font(Typography.font(Typography.chatNote)).foregroundStyle(C.textTertiary).contentShape(Rectangle())
            }.buttonStyle(Press())
          }
          steps(work)
          made(c, files, round: rows.round, words: "")
        }
        Spacer(minLength: 0)
      }.padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 8)
    }

    @ViewBuilder private func mateMessages(_ c: TodoBoardCard, _ a: BoardAgent?, _ rows: Mate.Rows, _ files: Files, asked: Bool) -> some View {
      let p = c.project ?? ""
      let head = rows.above.last?.owner ?? true
      switch c.state {
      case .idle, .running, .blocked where asked:  // the question itself is the sheet above the reply box
        // Its files stand in the conversation, round by round, and on the live row; with neither to stand on, here.
        let loose = (c.state == .idle || asked) && log.isEmpty && !files.all.isEmpty
        if c.todo.pr != nil || loose {
          message(mate: p, face: .idle, time: nil, head: head) {
            pullRequest(c)
            if loose { made(c, files, round: 0, words: "") }
          }
        }
      case .blocked:
        message(mate: p, face: .ask, time: nil, head: head, work: rows.work) {
          if let a { approval(a) } else { words(tr("ターミナルで確認を待っています。")) }
          pullRequest(c)
          made(c, files, round: rows.round, words: "")
        }
      case .done, .failed, .unreported:
        let t = c.todo
        message(mate: p, face: Mate.face(c.state), time: c.doneAt ?? modified(t.path), head: head, work: rows.work,
                copy: Mate.reportText(note: c.note, rows: [(tr("確認"), t.checked), (tr("成果物"), t.output), (tr("残り"), t.pending)])) {
          report(c, files, round: rows.round)
        }
      }
    }

    /// ADR-0041's one question, kept above the reply box while the thread scrolls, and folded to its first line by its head
    /// (owner, 2026-12-24; canvas MateQuestion). A Mate's questions do not go to the floating decision sheet (owner,
    /// 2026-12-16). Pick (one or several) or write, decide, ask about it right here, or leave it to the Mate.
    private func decision(_ c: TodoBoardCard, _ sheet: DecisionSheet, _ q: DecisionSheet.Question) -> some View {
      let key = c.todo.path + "#" + q.id
      let mine = own.contains(key)
      let picked = mine ? [] : choice[key] ?? q.recommended ?? []
      let typed = notes[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      let ready = q.kind == .text || mine ? !typed.isEmpty : !picked.isEmpty
      let fold = key + "\n" + q.prompt, open = !folded.contains(fold)
      return UpTo(share: 0.75) {
        VStack(alignment: .leading, spacing: 12) {
          decisionHead(sheet, q, open: open) { if folded.remove(fold) == nil { folded.insert(fold) } }
          // Out of the view while folded, so ⌘↩ cannot decide a question that is not on screen.
          if open {
            // What goes on below fades out at the buttons; the room under the last line keeps it clear at the end.
            ScrollView { decisionBody(c, sheet, q, key: key, mine: mine, picked: picked).frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 20).clairScroller() }
              .scrollBounceBehavior(.basedOnSize).scrollIndicatorsFlash(onAppear: true)
              .mask { VStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 24) } }
              .padding(.bottom, -12)
            Rectangle().fill(L.hairline).frame(height: 1)
            decisionFoot(c, q, key: key, mine: mine, ready: ready) { answer(c, q, q.kind == .text ? [typed] : picked) }
          }
        }
        .padding(.horizontal, 16).padding(.vertical, open ? 16 : 10).background(W.soft, in: RoundedRectangle(cornerRadius: Radius.overlay, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.overlay, style: .continuous).strokeBorder(L.strong))
        .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 4)
      }.id(fold)
    }

    /// The question and where it is in the sheet; a click folds the rest away and back.
    private func decisionHead(_ sheet: DecisionSheet, _ q: DecisionSheet.Question, open: Bool, toggle: @escaping () -> Void) -> some View {
      Button { withAnimation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration), toggle) } label: {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Circle().fill(C.attention).frame(width: 6, height: 6)
          Text(q.prompt).font(Typography.font(Typography.chatStrong)).lineSpacing(Typography.chatLeading(16)).foregroundStyle(C.textPrimary)
            .lineLimit(open ? nil : 1).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
          Spacer(minLength: 6)
          if sheet.questions.count > 1, let i = sheet.questions.firstIndex(where: { $0.id == q.id }) {
            Text(verbatim: "\(i + 1) / \(sheet.questions.count)").font(Typography.font(Typography.chatNote)).foregroundStyle(C.textMuted).fixedSize()
          }
          chevron(open).foregroundStyle(C.textTertiary)
        }.contentShape(Rectangle())
      }.buttonStyle(Press()).help(open ? tr("折りたたむ") : tr("展開する"))
    }

    /// A text question's answer, the owner's own answer, or a choice's 補足 (`ask.answer`'s `notes`, ADR-0030).
    private func answerField(_ key: String, _ prompt: String) -> some View {
      TextField(prompt, text: Binding(get: { notes[key] ?? "" }, set: { notes[key] = $0 }), axis: .vertical)
        .lineLimit(1...6).textFieldStyle(.plain).font(Typography.font(Typography.chatDetail)).foregroundStyle(C.textPrimary)
        .modifier(ShiftReturnNewline()).modifier(SheetField())
    }

    private func decisionBody(_ c: TodoBoardCard, _ sheet: DecisionSheet, _ q: DecisionSheet.Question, key: String, mine: Bool, picked: [String]) -> some View {
      let card = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
      return VStack(alignment: .leading, spacing: 12) {
        let why = [q.context, q.impact].compactMap { $0 }.joined(separator: " ")
        if !why.isEmpty { Text(why).font(Typography.font(Typography.chatDetail)).lineSpacing(4).foregroundStyle(C.textTertiary).fixedSize(horizontal: false, vertical: true) }
        if let b = sheet.background, !b.isEmpty {
          Text(inline(tr("経緯: %@", b))).font(Typography.font(Typography.chatDetail)).lineSpacing(4).foregroundStyle(C.textMuted).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
        if let html = q.html {
          Button { openPreview(html) } label: { Label(tr("資料を開く"), systemImage: MateArtifactView.icon(html)).modifier(Pill(on: previewing == html)) }.buttonStyle(Press())
        }
        ForEach(q.options ?? [], id: \.id) { o in
          let on = picked.contains(o.id)
          Button {
            own.remove(key)
            choice[key] = q.kind == .multi ? (on ? picked.filter { $0 != o.id } : picked + [o.id]) : [o.id]
          } label: {
            VStack(alignment: .leading, spacing: 3) {
              HStack(spacing: 6) {
                if q.kind == .multi { Image(systemName: on ? "checkmark.square.fill" : "square").foregroundStyle(on ? C.textPrimary : C.textTertiary) }
                Text(verbatim: o.label).font(Typography.font(Typography.chatDetailStrong)).foregroundStyle(C.textPrimary)
                if q.recommended?.contains(o.id) == true {
                  Text(tr("推奨")).font(Typography.font(Typography.chromeStrong)).foregroundStyle(C.success)
                    .padding(.horizontal, 8).frame(height: 20).background(C.success.opacity(0.14), in: Capsule())
                }
              }
              if let d = o.detail { Text(d).font(Typography.font(Typography.chatDetail)).lineSpacing(3).foregroundStyle(C.textTertiary).fixedSize(horizontal: false, vertical: true) }
              if q.recommended?.first == o.id, let r = q.reason {
                Text(tr("推奨の理由: %@", r)).font(Typography.font(Typography.chatDetail)).lineSpacing(3).foregroundStyle(C.success).fixedSize(horizontal: false, vertical: true)
              }
            }
            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
            .background(on ? W.strongest : .clear, in: card)
            .overlay(card.strokeBorder(on ? L.ring : .clear))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: on)
            .contentShape(Rectangle())
          }.buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
          // A choice's look opens beside the thread, as an attachment does.
          .overlay(alignment: .topTrailing) {
            if let html = o.html {
              Button { openPreview(html) } label: { Image(systemName: MateArtifactView.icon(html)).frame(width: 24, height: 24) }
                .buttonStyle(HoverWashStyle(radius: Radius.control)).foregroundStyle(C.textSecondary).padding(6)
                .help(tr("見た目を開く")).accessibilityLabel(tr("見た目を開く"))
            }
          }
        }
        // The third answer: none of the Mate's options, the owner's own (sent as `notes` with no option picked).
        if q.kind != .text {
          Button { own.insert(key) } label: {
            VStack(alignment: .leading, spacing: 3) {
              Label(tr("自分の答え"), systemImage: "pencil").font(Typography.font(Typography.chatDetailStrong)).foregroundStyle(C.textPrimary)
              Text(tr("どの選択肢でもない答えを下に書く")).font(Typography.font(Typography.chatNote)).foregroundStyle(C.textTertiary)
            }
            .padding(.horizontal, 14).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
            .background(mine ? W.strongest : .clear, in: card)
            .overlay(card.strokeBorder(mine ? L.ring : .clear))
            .contentShape(Rectangle())
          }.buttonStyle(Press()).accessibilityAddTraits(mine ? .isSelected : [])
        }
        if q.kind != .text, !mine { answerField(key, tr("補足(任意)")) }
        // ADR-0041's exchange on this question: the owner's asks and the Mate's replies.
        ForEach(q.thread.indices, id: \.self) { i in
          let m = q.thread[i]
          Text(verbatim: (m.owner ? NSUserName() : Mate.name(c.project)) + ": " + m.text)
            .font(Typography.font(Typography.chatDetail)).lineSpacing(4).foregroundStyle(m.owner ? C.textSecondary : C.textPrimary).fixedSize(horizontal: false, vertical: true)
        }
        if q.status == .waiting {
          Text(tr("%@ の返事を待っています", Mate.name(c.project))).font(Typography.font(Typography.chatNote)).foregroundStyle(C.textMuted)
        }
      }
    }

    /// The field a decision needs and the buttons, always on screen under what scrolls.
    private func decisionFoot(_ c: TodoBoardCard, _ q: DecisionSheet.Question, key: String, mine: Bool, ready: Bool, decide: @escaping () -> Void) -> some View {
      VStack(alignment: .leading, spacing: 12) {
        if q.kind == .text || mine { answerField(key, tr("答えを書く")) }
        if consulting == key {
          HStack(alignment: .bottom, spacing: 6) {
            TextField(sendingBack ? tr("突き返す理由(agent が問を書き直して出し直します)") : tr("この問について聞く"), text: $consultText, axis: .vertical)
              .lineLimit(1...6).textFieldStyle(.plain).font(Typography.font(Typography.chatDetail)).foregroundStyle(C.textPrimary)
              .modifier(ShiftReturnNewline(sends: { sendingBack ? sendBack(c, q) : consult(c, q) })).modifier(SheetField(autofocus: true))
            // The reason is optional when sending back (`ask.return`'s `reason`); a question needs words.
            let ready = sendingBack || !consultText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            Button { sendingBack ? sendBack(c, q) : consult(c, q) } label: { Text(tr(sendingBack ? "突き返す" : "送る")).modifier(Pill(on: true)) }.buttonStyle(Press())
              .disabled(!ready)
              .scaleEffect(ready || reduceMotion ? 1 : 0.86).animation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0.45), value: ready)
          }
        }
        // The column is too narrow for one row at its usual width: 「これで決める」 then has a row of its own instead of being cut.
        let asking = consulting == key && !sendingBack, returning = consulting == key && sendingBack
        let others = Group {
          Button { consulting = asking ? nil : key; sendingBack = false } label: { Text(tr("この問について聞く")).modifier(Pill(on: asking)) }.buttonStyle(Press())
          Button { consulting = returning ? nil : key; sendingBack = true } label: { Text(tr("突き返す")).modifier(Pill(on: returning)) }.buttonStyle(Press())
            .help(tr("前提が違う・選択肢が足りない・何を決めたいか分からない問を Mate に書き直させる"))
          Button { delegate(c, q) } label: { Text(tr("任せる")).modifier(Pill()) }.buttonStyle(Press())
          Button { setAside(c) } label: { Text(tr("見送る")).modifier(Pill()) }.buttonStyle(Press())
            .help(tr("答えずにシートを片付ける(agent には何も送らない)"))
        }.fixedSize()
        let decideButton =
          Button(action: decide) {
            HStack(spacing: 6) { Text(tr("これで決める")); Text(verbatim: "⌘↩").foregroundStyle(Color.black.opacity(0.45)) }
              .font(Typography.font(Typography.chatDetailStrong)).foregroundStyle(.black)
              .padding(.horizontal, 16).frame(height: RowHeight.control).background(Color.white.opacity(ready ? 0.92 : 0.4), in: Capsule())
          }.buttonStyle(Press()).keyboardShortcut(.return, modifiers: .command).disabled(!ready)
            .scaleEffect(ready || reduceMotion ? 1 : 0.92).animation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0.45), value: ready).fixedSize()
        ViewThatFits(in: .horizontal) {
          HStack(spacing: 6) { others; Spacer(minLength: 6); decideButton }
          VStack(alignment: .trailing, spacing: 8) { MateFlow { others }.frame(maxWidth: .infinity, alignment: .leading); decideButton }
        }
      }
    }

    /// Claude Code asks in its terminal: the screen's last lines (what it wants to do) and the ⌥⌘Y / ⌥⌘N answers.
    private func approval(_ a: BoardAgent) -> some View {
      VStack(alignment: .leading, spacing: 12) {
        Text(tr("これを実行してよいか聞いています。")).font(Typography.font(Typography.chat)).foregroundStyle(C.textPrimary)
        TimelineView(.periodic(from: .now, by: 1)) { _ in
          Text(verbatim: CardScreen.tail(ClairGhosttySurfaceView.screenText(key: a.key) ?? "", lines: 12))
            .font(.system(size: 13, design: .monospaced)).foregroundStyle(C.textSecondary).lineLimit(12)
            .frame(maxWidth: .infinity, alignment: .leading).padding(10)
            .background(C.panel, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        HStack(spacing: 6) {
          Button { _ = ClairGhosttySurfaceView.pressEscape(key: a.key) || ClairDaemonLauncher.pressEscape(key: a.key) } label: { Text(tr("拒否")).modifier(Pill()) }.buttonStyle(Press())
          Button { openAgent(a.session) } label: { Text(tr("ターミナルで開く")).modifier(Pill()) }.buttonStyle(Press())
          Spacer(minLength: 0)
          Button { ClairGhosttySurfaceView.pressYes(key: a.key) } label: {
            Text(tr("許可")).font(Typography.font(Typography.chatDetailStrong)).foregroundStyle(.black)
              .padding(.horizontal, 18).frame(height: RowHeight.control).background(Color.white.opacity(0.92), in: Capsule())
          }.buttonStyle(Press())
        }
      }
      .padding(16).background(W.soft, in: RoundedRectangle(cornerRadius: Radius.overlay, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: Radius.overlay, style: .continuous).strokeBorder(L.strong))
    }

    /// ADR-0042's report as the Mate's message, as a card (canvas MateRichA): what came of it, then how it was checked, what it made and what is left,
    /// then the PR and the files it left.
    private func report(_ c: TodoBoardCard, _ files: Files, round: Int) -> some View {
      let t = c.todo, done = c.state == .done, tint = done ? C.success : C.danger
      let rows = reportRows(checked: t.checked, output: t.output, pending: t.pending, files)
      let title = done ? tr("完了の報告") : c.state == .unreported ? tr("報告せずに止まった") : tr("止まった")
      return VStack(alignment: .leading, spacing: 0) {
        reportBar(title, icon: done ? "checkmark" : "xmark", tint: tint)
        Rectangle().fill(L.hairlineFaint).frame(height: 1)
        VStack(alignment: .leading, spacing: 12) {
          if let note = c.note {
            Text(inline(note)).font(Typography.font(Typography.chatStrong)).lineSpacing(Typography.chatLeading(16)).foregroundStyle(C.textPrimary).fixedSize(horizontal: false, vertical: true)
          } else if rows.isEmpty {
            Text(tr("報告はありません")).font(Typography.font(Typography.chatDetail)).foregroundStyle(C.textTertiary)
          }
          if !rows.isEmpty { reportRows(rows) }
          pullRequest(c)
          made(c, files, round: round, words: [t.note, t.checked, t.output].compactMap { $0 }.joined(separator: " "))
        }.padding(16)
      }
      .frame(maxWidth: 720, alignment: .leading)
      .background(W.soft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
      .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(L.strong))
      .textSelection(.enabled)
    }

    private func reportBar(_ title: String, icon: String, tint: Color) -> some View {
      HStack(spacing: 8) {
        Image(systemName: icon).font(.system(size: 9, weight: .heavy)).foregroundStyle(C.canvas)
          .frame(width: 18, height: 18).background(tint, in: Circle())
        Text(title).font(Typography.font(Typography.chatDetailStrong)).foregroundStyle(tint)
        Spacer(minLength: 8)
      }.padding(.horizontal, 16).frame(height: 44).background(tint.opacity(0.1))
    }

    /// 成果物 that only names a file is left to the file itself, shown below.
    private func reportRows(checked: String?, output: String?, pending: String?, _ files: Files) -> [(String, String)] {
      let isFile = output.map { o in files.all.contains { $0.paths.contains { $0 == o || ($0 as NSString).lastPathComponent == o } } } ?? false
      let pairs: [(String, String?)] = [(tr("確認"), checked), (tr("成果物"), isFile ? nil : output), (tr("残り"), pending == "なし" ? nil : pending)]
      return pairs.compactMap { p in p.1.map { (p.0, $0) } }
    }

    /// An earlier round's report, as the Mate wrote it in its words (結果 / 確認 / 成果物 / 未了): a message, not a card, so
    /// the one report card is the latest.
    private func replyLines(_ r: Mate.Reply, _ files: Files) -> some View {
      HStack(alignment: .firstTextBaseline, spacing: 7) {
        Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(C.success)
        VStack(alignment: .leading, spacing: 6) {
          Text(inline(r.note)).font(Typography.font(Typography.chatStrong)).lineSpacing(Typography.chatLeading(16)).foregroundStyle(C.textPrimary).fixedSize(horizontal: false, vertical: true)
          let rows = reportRows(checked: r.checked, output: r.output, pending: r.pending, files)
          if !rows.isEmpty { reportRows(rows) }
        }
      }.frame(maxWidth: 720, alignment: .leading).textSelection(.enabled)
    }

    private func reportRows(_ rows: [(String, String)]) -> some View {
      // A fixed label column, not a Grid: the Grid wrapped the values narrow and measured them shorter than it drew them,
      // so the next message overlapped the card.
      VStack(alignment: .leading, spacing: 8) {
        ForEach(rows.indices, id: \.self) { i in
          HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(rows[i].0).font(Typography.font(Typography.chatNote).weight(.semibold)).foregroundStyle(C.textTertiary).frame(width: 56, alignment: .leading)
            Text(inline(rows[i].1)).font(Typography.font(Typography.chatDetail)).foregroundStyle(rows[i].0 == tr("残り") ? C.attention : C.textSecondary)
              .lineSpacing(4).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
          }
        }
      }
    }

    /// The PR with its CI (canvas MateRichA).
    @ViewBuilder private func pullRequest(_ c: TodoBoardCard) -> some View {
      let pr = c.todo.pr.flatMap(URL.init(string:)).flatMap { $0.scheme == "https" ? $0 : nil }
      if let pr {
        let (ci, dot): (String?, Color) = switch c.todo.ci {
        case "passing": (tr("CI 通過"), C.success)
        case "failing": (tr("CI 失敗"), C.danger)
        case "pending": (tr("CI 実行中"), C.attention)
        case "merged": (tr("マージ済み"), C.debugBlue)
        case "closed": (tr("閉じた"), C.textMuted)
        default: (nil, C.textMuted)
        }
        Button { NSWorkspace.shared.open(pr) } label: {
          HStack(spacing: 6) {
            Circle().fill(dot).frame(width: 6, height: 6)
            Text(verbatim: (["PR " + (pr.lastPathComponent.isEmpty ? pr.absoluteString : "#" + pr.lastPathComponent)] + [ci].compactMap { $0 }).joined(separator: " · "))
            Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .semibold))
          }.font(Typography.font(Typography.chatNote).weight(.semibold)).foregroundStyle(C.textPrimary)
          .padding(.horizontal, 12).frame(height: RowHeight.control).background(W.strong, in: Capsule())
        }.buttonStyle(Press()).help(tr("PR を開く"))
      }
    }

    /// What one round made (canvas MateThreadTidy): pictures as pictures, the rest as cards, and everything else it left folded.
    @ViewBuilder private func made(_ c: TodoBoardCard, _ files: Files, round: Int, words: String) -> some View {
      let (main, rest) = Mate.shown(files.round(round), all: files.all, words: words)
      ForEach(main.filter(\.isPicture)) { m in
        MatePicture(path: m.paths[0], at: m.at, on: m.paths.contains { $0 == previewing }) { openPreview(m.paths[0]) } caption: {
          Text(verbatim: m.name).font(Typography.font(Typography.chatNote).weight(.semibold)).foregroundStyle(C.textSecondary).lineLimit(1).truncationMode(.middle)
          kinds(m, c)
        }
      }
      let cards = main.filter { !$0.isPicture }
      if !cards.isEmpty {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 10)], alignment: .leading, spacing: 10) {
          ForEach(cards) { fileCard($0.paths[0], c) }
        }.frame(maxWidth: 720)
      }
      if !rest.isEmpty {
        let id = "files:\(c.todo.path):\(round)", open = unfolded.contains(id)
        Button { toggle(id) } label: {
          HStack(spacing: 5) { chevron(open); Text(tr("ほかのファイル %@ 件", rest.reduce(0) { $0 + $1.paths.count })) }
            .font(Typography.font(Typography.chatNote)).foregroundStyle(C.textTertiary).contentShape(Rectangle())
        }.buttonStyle(Press())
        if open { VStack(spacing: 0) { ForEach(rest) { fileRow($0, c) } }.frame(maxWidth: 420) }
      }
    }

    /// The file's icon, kind and colour.
    private func look(_ path: String) -> (kind: String, tint: Color) {
      let ext = (path as NSString).pathExtension.lowercased()
      return switch ext {
      case "html", "htm": ("HTML", C.codeNumber)
      case "md": ("Markdown", C.debugBlue)
      case "png", "jpg", "jpeg", "gif", "webp", "svg": (ext.uppercased(), C.codeString)
      default: (ext.isEmpty ? tr("ファイル") : ext.uppercased(), C.textSecondary)
      }
    }

    /// 「PNG · DRAWIO」: a picture and its source, each opening itself.
    private func kinds(_ m: Mate.Made, _ c: TodoBoardCard) -> some View {
      HStack(spacing: 4) {
        ForEach(m.paths, id: \.self) { path in
          if path != m.paths[0] { Text(verbatim: "·") }
          Button { filesOpen = false; openPreview(path) } label: { Text(verbatim: look(path).kind).contentShape(Rectangle()) }
            .buttonStyle(Press()).help((path as NSString).lastPathComponent)
        }
      }.font(Typography.font(Typography.chatNote)).foregroundStyle(C.textMuted).fixedSize()
    }

    /// A file as one line, in the folded rest and the header's list.
    private func fileRow(_ m: Mate.Made, _ c: TodoBoardCard) -> some View {
      HStack(spacing: 8) {
        Button { filesOpen = false; openPreview(m.paths[0]) } label: {
          HStack(spacing: 8) {
            Image(systemName: MateArtifactView.icon(m.paths[0])).font(.system(size: 11)).foregroundStyle(look(m.paths[0]).tint).frame(width: 14)
            Text(verbatim: m.name).font(Typography.font(Typography.chatDetail)).foregroundStyle(C.textPrimary).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 0)
          }.contentShape(Rectangle())
        }.buttonStyle(Press()).help(tr("ペインで開く"))
        kinds(m, c)
      }
      .padding(.horizontal, 10).frame(height: RowHeight.control)
      .background(m.paths.contains { $0 == previewing } ? W.strong : .clear, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
      .modifier(HoverWash())
    }

    /// Everything the thread's Mate left, latest round first, under the words that asked for it (canvas MateThreadTidyDone).
    private func fileList(_ c: TodoBoardCard, _ files: Files) -> some View {
      let asks = [c.body.isEmpty ? c.todo.title : c.body] + log.compactMap { item in
        if case .message(let m) = item, m.role == "user" { m.text } else { nil }
      }
      let rounds = asks.indices.reversed().filter { !files.round($0).isEmpty }
      return VStack(alignment: .leading, spacing: 0) {
        ScrollView {
          VStack(alignment: .leading, spacing: 0) {
            ForEach(rounds, id: \.self) { n in
              HStack(spacing: 6) {
                Text(verbatim: Mate.title(asks[n])).font(Typography.font(Typography.chatNote).weight(.semibold)).foregroundStyle(C.textSecondary).lineLimit(1)
                Spacer(minLength: 6)
                Text(verbatim: mateTime(files.round(n).first?.at)).font(Typography.font(Typography.chatNote)).foregroundStyle(C.textMuted).fixedSize()
              }.padding(.horizontal, 8).padding(.top, 10).padding(.bottom, 4)
              ForEach(files.round(n)) { fileRow($0, c) }
            }
          }.clairScroller()
        }.frame(height: min(CGFloat(files.all.count * 32 + rounds.count * 32), 440))
        Rectangle().fill(L.hairlineFaint).frame(height: 1).padding(.vertical, 6)
        Button { filesOpen = false; reveal(c) } label: {
          Text(tr("Finder で表示")).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).frame(height: RowHeight.control)
        }.buttonStyle(HoverWashStyle(radius: Radius.control)).font(Typography.font(Typography.chatNote)).foregroundStyle(C.textSecondary)
      }.padding(8).frame(width: 380)
    }

    private func fileCard(_ path: String, _ c: TodoBoardCard) -> some View {
      let (kind, tint) = look(path)
      let on = previewing == path
      return Button { openPreview(path) } label: {
        HStack(spacing: 10) {
          Image(systemName: MateArtifactView.icon(path)).font(.system(size: 16)).foregroundStyle(tint)
            .frame(width: 36, height: 36).background(tint.opacity(0.22), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
          VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: (path as NSString).lastPathComponent).font(Typography.font(Typography.chatDetailStrong)).foregroundStyle(C.textPrimary)
              .lineLimit(1).truncationMode(.middle)
            Text(verbatim: kind).font(Typography.font(Typography.chatNote)).foregroundStyle(C.textMuted)
          }
          Spacer(minLength: 0)
        }.padding(.horizontal, 12).frame(height: 60)
        .background(on ? W.strongest : W.soft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(on ? L.stronger : L.strong))
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
      }.buttonStyle(Press()).help(tr("ペインで開く"))
    }

    /// Slack's message box: the text, then a row with the hint and the send button.
    @ViewBuilder private func composer(_ c: TodoBoardCard, _ a: BoardAgent?) -> some View {
      if c.todo.archived {
        // An archived thread takes no more words: bring it back first.
        HStack(spacing: 8) {
          Image(systemName: "archivebox").foregroundStyle(C.textMuted)
          Text(tr("アーカイブ済み")).foregroundStyle(C.textTertiary)
          Spacer(minLength: 8)
          Button(tr("アーカイブから戻す")) { archive([c], false) }.buttonStyle(HoverWashStyle(radius: Radius.control)).foregroundStyle(C.textSecondary)
        }.font(Typography.font(Typography.chatDetail)).padding(.horizontal, 24).frame(height: 56)
      } else {
        liveComposer(c, a)
      }
    }

    private func liveComposer(_ c: TodoBoardCard, _ a: BoardAgent?) -> some View {
      // A Mate whose Claude Code has exited takes no input: calling it back is what answers.
      let a = a.flatMap { $0.session.status.isExited ? nil : $0 }
      let hint = a != nil ? tr("%@ に返信", Mate.name(c.project)) : c.state == .idle ? tr("頼む内容を足して始める") : tr("続けて頼む（同じスレッドで再開）")
      func deliver(_ text: String) -> Bool {
        send(c.todo.path, text) { failed in
          if let failed { confirm(ClairDialog(title: tr("送れません"), message: failed + "\n" + tr("文は依頼の本文に残しました。")) { _ in }) }
          reload()
        }
        return true
      }
      // 止める: a Mate mid-turn stops where it is (Esc), as in the terminal (owner, 2026-12-16).
      let stop: (() -> Void)? = a.flatMap { a in
        [.idle, .done].contains(a.session.status) ? nil : { _ = interrupt(a.key) }
      }
      return MateReply(card: c.todo.path, placeholder: hint, focused: $replying, autofocus: pane?.focused ?? true, root: c.project.flatMap { roots[$0] }, deliver: deliver, stop: stop,
                       clear: { clear(c) }, mate: Mate.name(c.project), terminal: a.map { ($0.key, $0.session.cwd) })
    }

    /// `/clear` in a thread (Mate only, owner 2026-12-17): the thread goes to the Trash and a new request to the same Mate opens.
    private func clear(_ c: TodoBoardCard) {
      if case .failure(let e) = run("todo.update", ["path": .string(c.todo.path), "archived": .bool(true)]) {
        return confirm(ClairDialog(title: tr("消せません"), message: e.message) { _ in })
      }
      do { try FileManager.default.trashItem(at: URL(fileURLWithPath: c.todo.path), resultingItemURL: nil) } catch {
        return confirm(ClairDialog(title: tr("消せません"), message: error.localizedDescription) { _ in })
      }
      reload()
      // The pane closes, and ⌘⇧I's bar asks for the next request.
      selected = nil; _ = run("mate.ask", [:])
    }

    // MARK: Actions

    private func answer(_ c: TodoBoardCard, _ q: DecisionSheet.Question, _ values: [String]) {
      let key = c.todo.path + "#" + q.id
      let json = (try? String(data: JSONEncoder().encode([q.id: values]), encoding: .utf8)) ?? "{}"
      var input: CommandInput = ["card": .string(c.todo.path), "answers": .string(json)]
      // A text question's field is its answer; anything else's is the 補足.
      if q.kind != .text, let n = notes[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty,
        let data = try? JSONEncoder().encode([q.id: n]) {
        input["notes"] = .string(String(decoding: data, as: UTF8.self))
      }
      if case .failure(let e) = run("ask.answer", input) {
        return confirm(ClairDialog(title: tr("回答できません"), message: e.message) { _ in })
      }
      choice[key] = nil; notes[key] = nil; own.remove(key); reload()
    }

    /// 「この問について聞く」 in the thread: `ask.consult` types it into the Mate's pane; the reply comes back on the question.
    private func consult(_ c: TodoBoardCard, _ q: DecisionSheet.Question) {
      let t = consultText.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !t.isEmpty else { return }
      if case .failure(let e) = run("ask.consult", ["card": .string(c.todo.path), "question": .string(q.id), "text": .string(t)]) {
        return confirm(ClairDialog(title: tr("聞けません"), message: e.message) { _ in })
      }
      consultText = ""; consulting = nil; reload()
    }

    /// Puts requests away (or back): they leave the lists, and a search still finds them.
    private func archive(_ list: [TodoBoardCard], _ on: Bool) {
      for c in list {
        if case .failure(let e) = run("todo.update", ["path": .string(c.todo.path), "archived": .bool(on)]) {
          confirm(ClairDialog(title: tr("アーカイブできません"), message: e.message) { _ in })
          break
        }
        // An archived thread leaves the screen with its row (owner, 2026-12-16).
        if on, c.todo.path == selected { selected = nil }
      }
      reload()
    }

    /// Puts a request aside for later, or back in the list. Its agent and its open thread stay as they are.
    private func putAside(_ c: TodoBoardCard, _ on: Bool) {
      if case .failure(let e) = run("todo.update", ["path": .string(c.todo.path), "later": .bool(on)]) {
        return confirm(ClairDialog(title: on ? tr("「後で見る」に置けません") : tr("一覧に戻せません"), message: e.message) { _ in })
      }
      reload()
    }

    /// 「突き返す」: `ask.return` with the reason; the question leaves the queue until the Mate rewrites it.
    private func sendBack(_ c: TodoBoardCard, _ q: DecisionSheet.Question) {
      let t = consultText.trimmingCharacters(in: .whitespacesAndNewlines)
      if case .failure(let e) = run("ask.return", ["card": .string(c.todo.path), "question": .string(q.id), "reason": .string(t)]) {
        return confirm(ClairDialog(title: tr("突き返せません"), message: e.message) { _ in })
      }
      consultText = ""; consulting = nil; sendingBack = false; reload()
    }

    /// 「見送る」: `ask.dismiss` sets the whole sheet aside unanswered; nothing reaches the Mate.
    private func setAside(_ c: TodoBoardCard) {
      if case .failure(let e) = run("ask.dismiss", ["card": .string(c.todo.path)]) {
        confirm(ClairDialog(title: tr("見送れません"), message: e.message) { _ in })
      }
      reload()
    }

    private func delegate(_ c: TodoBoardCard, _ q: DecisionSheet.Question) {
      if case .failure(let e) = run("ask.return", ["card": .string(c.todo.path), "question": .string(q.id), "delegate": .bool(true)]) {
        confirm(ClairDialog(title: tr("任せられません"), message: e.message) { _ in })
      }
      reload()
    }

    /// `todo.run`: the card's agent again, on its own conversation, with the owner's next words when given.
    private func resume(_ c: TodoBoardCard, message: String?) {
      var input = MateModel.input
      input["path"] = .string(c.todo.path)
      if let message { input["message"] = .string(message) }
      if case .failure(let e) = run("todo.run", input) {
        confirm(ClairDialog(title: tr("agent を起動できません"), message: e.message) { _ in })
      }
      reload()
    }

    private func openTerminal(_ c: TodoBoardCard, _ a: BoardAgent?) {
      if let a { return openAgent(a.session) }
      openWhenLive = c.todo.path
      resume(c, message: nil)
    }
  }

  /// One link action for the thread's life, doing what the latest render says: a new action on each render redrew every
  /// text in the thread.
  @MainActor private final class Links {
    private var open: (URL) -> Void = { _ in }
    private lazy var kept = OpenURLAction { [weak self] url in self?.open(url); return .handled }
    func action(_ open: @escaping (URL) -> Void) -> OpenURLAction { self.open = open; return kept }
  }

  /// A message's Markdown. A view of its own, so it is parsed again only when its words change: the thread is redrawn
  /// every 2 seconds, and parsing all of a long one each time held up what was being typed.
  private struct MateWords: View {
    let text: String
    var body: some View {
      VStack(alignment: .leading, spacing: 12) {
        ForEach(Array(MarkdownPreview.parse(text).enumerated()), id: \.offset) { _, b in ChatBlock(block: b.block, size: Typography.chat.size) }
      }.textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  /// The thread header's state; in the narrowest panes only its dot, so the title and the buttons keep their room.
  private struct MateStateChip: View {
    let label: String
    let tint: Color
    @Environment(\.matePictureWidth) private var width

    var body: some View {
      HStack(spacing: 5) { Circle().fill(tint).frame(width: 5, height: 5); if width >= 280 { Text(label).fixedSize() } }
        .font(Typography.font(Typography.chatNote).weight(.semibold)).foregroundStyle(tint == C.textMuted ? C.textTertiary : tint)
        .padding(.horizontal, 12).frame(height: RowHeight.default).background(tint.opacity(0.12), in: Capsule())
        .accessibilityElement(children: .ignore).accessibilityLabel(label)
    }
  }

  private extension EnvironmentValues {
    /// The widest a picture in a thread gets: less than 360 in a narrow pane.
    @Entry var matePictureWidth: CGFloat = 360
  }

  /// A picture the Mate made, in the thread itself (owner, 2026-12-22): its thumbnail over its name.
  private struct MatePicture<Caption: View>: View {
    let path: String
    let at: Date
    let on: Bool
    let open: () -> Void
    @ViewBuilder let caption: () -> Caption
    @Environment(\.matePictureWidth) private var width
    @State private var image: NSImage?
    /// Read, whether or not it could be drawn: a broken picture keeps only its name.
    @State private var read = false

    var body: some View {
      let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
      VStack(alignment: .leading, spacing: 0) {
        if image != nil || !read {
          Button(action: open) {
            Group {
              if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                  .frame(maxWidth: min(width, image.size.width), maxHeight: min(260, image.size.height * min(1, width / image.size.width)))
              } else { Color.clear.frame(width: width, height: 160) }
            }.frame(minWidth: min(200, width)).background(C.panel).contentShape(Rectangle())
          }.buttonStyle(Press()).help(tr("ペインで開く")).accessibilityLabel((path as NSString).lastPathComponent)
        }
        HStack(spacing: 8) { caption() }.padding(.horizontal, 12).frame(height: 36)
          .frame(maxWidth: width < 360 ? width : nil, alignment: .leading)
      }
      .fixedSize(horizontal: true, vertical: false)
      .background(on ? W.strongest : W.soft).clipShape(shape).overlay(shape.strokeBorder(on ? L.stronger : L.strong))
      .task(id: "\(path)\n\(at.timeIntervalSince1970)") {
        let file = path
        image = await Task.detached(priority: .utility) { Self.thumbnail(file) }.value.map { NSImage(cgImage: $0, size: NSSize(width: $0.width / 2, height: $0.height / 2)) }
          ?? ((file as NSString).pathExtension.lowercased() == "svg" ? NSImage(contentsOfFile: file) : nil)
        read = true
      }
    }

    /// At most 720 px on its long side (360 pt on a Retina screen), so a thread of large screenshots stays light.
    nonisolated private static func thumbnail(_ path: String) -> CGImage? {
      guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { return nil }
      return CGImageSourceCreateThumbnailAtIndex(source, 0, [
        kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 720,
      ] as CFDictionary)
    }
  }

  // MARK: - ⌘⇧I

  /// ADR-0044: ask a Mate from anywhere. `@` picks the Mate (none chosen, nothing is sent); the selected lines or the
  /// open file can go along. Return asks; ⌘⇧Return asks and opens the thread.
  /// A file a Mate made, in a preview pane: a page in the HTML preview's sandbox, a picture
  /// at its size, a note rendered, any other text as it is. The corner button opens it in the editor.
  struct MateArtifactView: View {
    let path: String
    let openInEditor: () -> Void
    /// A Markdown file shown as its code instead of rendered (the corner button switches).
    @State private var source = false
    @State private var code: AttributedString?

    static func icon(_ path: String) -> String {
      switch (path as NSString).pathExtension.lowercased() {
      case "html", "htm": "chevron.left.forwardslash.chevron.right"
      case "md": "doc.text"
      case "png", "jpg", "jpeg", "gif", "webp", "svg": "photo"
      default: "doc.plaintext"
      }
    }

    var body: some View {
      let name = (path as NSString).lastPathComponent, ext = (path as NSString).pathExtension.lowercased()
      let folder = (path as NSString).deletingLastPathComponent
      Group {
        if ext == "md", !source, let text = try? String(contentsOfFile: path, encoding: .utf8) {
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
              ForEach(Array(MarkdownPreview.parse(text).enumerated()), id: \.offset) { _, b in
                MarkdownBlockView(block: b.block, root: folder, path: path, scale: Typography.chat.size / 13)
              }
            }.padding(24).frame(maxWidth: .infinity, alignment: .leading).clairScroller()
          }.textSelection(.enabled)
        } else if ext == "html" || ext == "htm", let text = try? String(contentsOfFile: path, encoding: .utf8) {
          HTMLWebView(html: text, directory: URL(fileURLWithPath: folder, isDirectory: true))
        } else if ext == "svg" {
          // NSImage's SVG support varies by macOS; the page draws it the same everywhere.
          // Encoded: a Mate names the file, and a quote in it must not become markup.
          let encoded = name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
          HTMLWebView(html: "<body style=\"margin:0;display:grid;place-items:center;min-height:100vh\"><img src=\"\(encoded)\" style=\"max-width:100%\"></body>",
                      directory: URL(fileURLWithPath: folder, isDirectory: true))
        } else if let image = NSImage(contentsOfFile: path) {
          ImagePreview(image: image, label: name).id(path)
        } else if let text = try? String(contentsOfFile: path, encoding: .utf8) {
          // Any other text the Mate left (a query, a diff, a log), coloured as the editor colours it.
          // ponytail: the first `CodeReviewView.maxLines` lines in one Text; open it in the editor (top right) for more.
          let rows = text.components(separatedBy: "\n").prefix(CodeReviewView.maxLines)
          let shown = code ?? AttributedString(rows.joined(separator: "\n"))
          GeometryReader { viewport in
            ScrollView([.vertical, .horizontal]) {
              HStack(alignment: .top, spacing: 12) {
                Text(verbatim: (1...rows.count).map(String.init).joined(separator: "\n"))
                  .foregroundStyle(C.lineNumber).multilineTextAlignment(.trailing)
                Text(shown).foregroundStyle(C.code).fixedSize().textSelection(.enabled)
              }
              .font(.system(size: 12, design: .monospaced)).padding(16)
              .frame(minWidth: viewport.size.width, minHeight: viewport.size.height, alignment: .topLeading)
              .clairScroller()
            }
          }
          .task(id: path) {
            let lines = Array(rows), file = path
            let colored = await Task.detached(priority: .userInitiated) { CodeReviewView.highlight(lines, path: file) }.value
            code = colored.dropFirst().reduce(into: colored.first ?? AttributedString()) { $0 += AttributedString("\n"); $0 += $1 }
          }
        } else {
          Text(tr("開けません")).font(Typography.font(Typography.sidebar)).foregroundStyle(C.textTertiary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity).background(C.canvas)
      .accessibilityLabel(name)
      .overlay(alignment: .topTrailing) {
        HStack(spacing: 0) {
          if ext == "md" {
            let label = source ? tr("プレビューを表示") : tr("コードを表示")
            Button { source.toggle() } label: {
              Image(systemName: source ? "eye" : "chevron.left.forwardslash.chevron.right").frame(width: 26, height: 26)
            }.buttonStyle(HoverWashStyle(radius: 13)).help(label).accessibilityLabel(label)
          }
          Button(action: openInEditor) { Image(systemName: "pencil").frame(width: 26, height: 26) }
            .buttonStyle(HoverWashStyle(radius: 13))
            .help(tr("エディタで開く")).accessibilityLabel(tr("エディタで開く"))
        }.foregroundStyle(C.textSecondary).padding(8)
      }
    }
  }

  struct MateAskBar: View {
    let projects: [String]
    let open: String?
    let colors: [String: Color]
    let roots: [String: String]
    let cards: [TodoBoardCard]
    let selection: EditorContext?
    let file: String?
    let preset: String?
    /// Mate's Project, the request, what goes along, whether to open the thread; false when it could not be made.
    let send: (_ project: String, _ body: String, _ title: String, _ openThread: Bool, _ images: [ClaudeChat.Image]) -> Bool
    let openCard: (String) -> Void
    let close: () -> Void
    /// Whether the bar is still the one to type in (`MateTextView.holds`).
    var holds: (() -> Bool)? = nil
    @State private var mate: String?
    /// Kept until sent, with its Mate: closing the bar does not lose a half-written request.
    @AppStorage("clair.mateDraft") private var text = ""
    @AppStorage("clair.mateDraftTo") private var draftTo = ""
    @State private var highlight = 0
    @State private var withSelection = true
    @State private var withFile = false
    @State private var images: [ClaudeChat.Image] = []
    @State private var editor = MateEditor()
    @FocusState private var focused: Bool

    /// The Mate's name being typed at the start, with or without `@`.
    private var picking: (word: String, picks: [String])? { mate == nil ? Mate.picking(text, projects: projects, open: open) : nil }
    private var picks: [String] { picking?.picks ?? Mate.picks(projects: projects, open: open, query: "") }
    /// The chosen Mate's repository skills matching the `/` word being typed (owner, 2026-12-16).
    private var skills: [Mate.Skill] {
      guard let mate, let root = roots[mate], let q = Mate.skillQuery(text) else { return [] }
      return Mate.skillPicks(Mate.skills(root: root), query: q)
    }
    private var hasSelection: Bool { selection.map { $0.endLine > $0.startLine || $0.selectedText?.isEmpty == false } ?? false }

    var body: some View {
      VStack(alignment: .leading, spacing: 0) {
        field.padding(10)
        if picking != nil { pickList } else if !skills.isEmpty {
          MateSkillList(skills: skills, highlight: highlight) { text = Mate.insertSkill($0.name, into: text); focused = true }
            .padding(.horizontal, 6).padding(.bottom, 8)
        } else if mate == nil { start } else { along }
        Rectangle().fill(L.hairline).frame(height: 1)
        footer
      }
      .frame(width: 640)
      .onAppear { mate = [preset, text.isEmpty ? nil : draftTo].compactMap { $0 }.first(where: projects.contains); focused = true }
      .onChange(of: text) { highlight = 0 }
      .onChange(of: mate) { _, p in draftTo = p ?? "" }
    }

    private var field: some View {
      VStack(alignment: .leading, spacing: 0) {
        if mate != nil { MateFormatBar(editor: editor) }
        HStack(alignment: .top, spacing: 8) {
          if let mate {
            HStack(spacing: 5) {
              MateFace(project: mate, color: colors[mate], face: .idle, size: 16)
              Text(verbatim: "@\(Mate.name(mate))").font(Typography.font(Typography.chromeStrong)).foregroundStyle(C.textPrimary)
            }.padding(.horizontal, 6).frame(height: 22).background(W.strongest, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
          }
          MateTextView(text: $text, placeholder: mate == nil ? tr("@ で相手を選んで、頼むことを書く") : tr("頼むことを書く"), lines: 1...8, editor: editor, holds: holds)
            .focused($focused)
            .modifier(ShiftReturnNewline(sends: { submit(openThread: false) }))
            .onKeyPress(.downArrow) { move(1) }
            .onKeyPress(.upArrow) { move(-1) }
            // The Mac's Delete key sends U+007F; `.delete` is U+0008. Not on repeat: clearing the words must not let the Mate go.
            .onKeyPress(keys: ["\u{7f}"], phases: .down) { _ in
              guard text.isEmpty, mate != nil else { return .ignored }
              mate = nil; return .handled
            }
            .onExitCommand(perform: close)
            .padding(.vertical, 2)
        }.padding(.horizontal, 12).padding(.vertical, 10)
      }
      .frame(minHeight: 42).fieldWell()
      .modifier(MateImageInput(images: $images, text: $text, active: focused))
    }

    private func move(_ d: Int) -> KeyPress.Result {
      let n = picking != nil ? picks.count : skills.count
      guard n > 0 else { return .ignored }
      highlight = (highlight + d + n) % n
      return .handled
    }

    private func choose(_ p: String) {
      // Before `mate` is set: with one chosen nothing is being picked, and the name would stay in the request.
      if let p = picking { text = String(text.dropFirst(p.word.count)).trimmingCharacters(in: .whitespaces) }
      mate = p
      focused = true
    }

    private func submit(openThread: Bool) {
      if picking != nil { if picks.indices.contains(highlight) { choose(picks[highlight]) }; return }
      if skills.indices.contains(highlight) { text = Mate.insertSkill(skills[highlight].name, into: text); return }
      let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
      guard let mate, !t.isEmpty else { return }
      var body = [t]
      if withSelection, hasSelection, let s = selection {
        body += ["", tr("選んだ行: %@:%@-%@", s.path, s.startLine, s.endLine)]
        if let code = s.selectedText, !code.isEmpty { body += ["```", code, "```"] }
      }
      if withFile, let file { body += ["", tr("今のファイル: %@", file)] }
      if send(mate, body.joined(separator: "\n"), Mate.title(t), openThread, images) { text = ""; draftTo = "" }
    }

    private func status(_ p: String) -> String {
      let t = Mate.totals(cards)[p] ?? (0, 0)
      return [t.working > 0 ? tr("作業中 %@", t.working) : nil, t.waiting > 0 ? tr("あなた待ち %@", t.waiting) : nil].compactMap { $0 }.joined(separator: " · ")
    }

    private func heading(_ s: String, trailing: String? = nil) -> some View {
      HStack {
        Text(s).font(Typography.font(Typography.sidebarMicro)).foregroundStyle(C.textTertiary)
        Spacer(minLength: 0)
        if let trailing { Text(trailing).font(Typography.font(Typography.micro)).foregroundStyle(C.textMuted) }
      }.padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 6)
    }

    private var pickList: some View {
      VStack(alignment: .leading, spacing: 0) {
        heading("Mate")
        ScrollViewReader { proxy in
        ScrollView { VStack(spacing: 0) {
        ForEach(Array(picks.enumerated()), id: \.element) { i, p in
          Button { choose(p) } label: {
            HStack(spacing: 10) {
              MateFace(project: p, color: colors[p], face: .idle, size: 20)
              Text(verbatim: Mate.name(p)).font(Typography.font(Typography.sidebarStrong)).foregroundStyle(C.textPrimary)
              Text(verbatim: [p, status(p)].filter { !$0.isEmpty }.joined(separator: " · ")).font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary)
              Spacer(minLength: 0)
              if i == highlight { Kbd(keys: "↩") }
            }
            .padding(.horizontal, 10).frame(height: 36)
            .background(i == highlight ? W.strongest : .clear, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .contentShape(Rectangle())
          }.buttonStyle(Press())
        }
        } }
        // Ten rows; the rest of ~/Projects scrolls.
        .scrollIndicators(.never).frame(height: CGFloat(min(picks.count, 10)) * 36)
        .onChange(of: highlight) { _, i in if picks.indices.contains(i) { proxy.scrollTo(picks[i]) } }
        }
        if picks.isEmpty { Text(tr("その名前の Mate はいません")).font(Typography.font(Typography.sidebar)).foregroundStyle(C.textTertiary).padding(16) }
      }.padding(.horizontal, 6).padding(.bottom, 8)
    }

    /// Nothing typed yet: the Mates as chips, and the recent requests to go back to.
    private var start: some View {
      VStack(alignment: .leading, spacing: 0) {
        heading(tr("相手"), trailing: tr("開いている Project の Mate が先頭"))
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 6) {
            ForEach(picks, id: \.self) { p in
              Button { choose(p) } label: {
                HStack(spacing: 6) {
                  MateFace(project: p, color: colors[p], face: .idle, size: 18)
                  Text(verbatim: "@\(Mate.name(p))")
                  Text(verbatim: p).font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted)
                }.font(Typography.font(Typography.chromeStrong)).foregroundStyle(C.textPrimary)
                  .padding(.horizontal, 8).frame(height: 28).background(p == open ? W.strongest : W.soft, in: Capsule())
              }.buttonStyle(Press())
            }
          }.padding(.horizontal, 14)
        }
        let recent = cards.filter { $0.state != .done && $0.state != .idle }.prefix(3)
        if !recent.isEmpty {
          heading(tr("最近の依頼")).padding(.top, 8)
          ForEach(Array(recent), id: \.todo.path) { c in
            Button { openCard(c.todo.path) } label: {
              HStack(spacing: 10) {
                MateFace(project: c.project ?? "", color: c.project.flatMap { colors[$0] }, face: Mate.face(c.state), size: 18)
                Text(c.todo.title).font(Typography.font(Typography.sidebarStrong)).foregroundStyle(C.textPrimary).lineLimit(1)
                Text(verbatim: Mate.name(c.project)).font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary)
                Spacer(minLength: 0)
              }.padding(.horizontal, 16).frame(height: 32).contentShape(Rectangle())
            }.buttonStyle(HoverWashStyle(radius: Radius.control))
          }
        }
      }.padding(.bottom, 8)
    }

    /// A Mate chosen: what goes along with the request.
    private var along: some View {
      VStack(alignment: .leading, spacing: 0) {
        if hasSelection || file != nil { heading(tr("添える")) }
        if hasSelection, let s = selection {
          toggle($withSelection, tr("選んだ %@〜%@ 行", s.startLine, s.endLine), (s.path as NSString).lastPathComponent)
        }
        if let file { toggle($withFile, tr("今のファイル"), (file as NSString).lastPathComponent) }
      }.padding(.horizontal, 6).padding(.bottom, 8)
    }

    private func toggle(_ on: Binding<Bool>, _ title: String, _ detail: String) -> some View {
      Button { on.wrappedValue.toggle() } label: {
        HStack(spacing: 10) {
          Image(systemName: on.wrappedValue ? "checkmark.square.fill" : "square").foregroundStyle(on.wrappedValue ? C.textPrimary : C.textTertiary)
          Text(title).font(Typography.font(Typography.sidebarStrong)).foregroundStyle(C.textPrimary)
          Text(verbatim: detail).font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary)
          Spacer(minLength: 0)
        }.padding(.horizontal, 10).frame(height: 32).contentShape(Rectangle())
      }.buttonStyle(HoverWashStyle(radius: Radius.control)).accessibilityAddTraits(on.wrappedValue ? .isSelected : [])
    }

    private var footer: some View {
      HStack(spacing: 6) {
        if picking != nil || !skills.isEmpty {
          Kbd(keys: "↑↓"); Text(tr("選ぶ")); Kbd(keys: "↩"); Text(tr("決める")); Kbd(keys: "esc"); Text(tr("戻る"))
        } else if mate == nil {
          Kbd(keys: "@"); Text(tr("相手を選ぶ")); Kbd(keys: "↩"); Text(tr("頼む")); Kbd(keys: "esc"); Text(tr("閉じる"))
        } else {
          Kbd(keys: "/"); Text(tr("skill")); Kbd(keys: "⌘V"); Text(tr("画像を貼る")); Kbd(keys: "↩"); Text(tr("頼む")); Kbd(keys: "⇧↩"); Text(tr("改行")); Kbd(keys: "⌘⇧↩"); Text(tr("頼んでスレッドを開く")); Kbd(keys: "esc"); Text(tr("閉じる"))
        }
        Spacer(minLength: 0)
        // ⌘⇧Return: ask and open the conversation.
        Button("") { submit(openThread: true) }.keyboardShortcut(.return, modifiers: [.command, .shift]).opacity(0).frame(width: 0, height: 0)
          .accessibilityHidden(true)
      }
      .font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary).padding(.horizontal, 14).frame(height: 36)
    }
  }

  /// Its one child at the height it wants, up to `share` of what the column offers (a short column gives it 300 or all it
  /// has); past that the child scrolls inside.
  private struct UpTo: Layout {
    let share: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
      let want = subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
      let room = proposal.height ?? .infinity
      return CGSize(width: proposal.width ?? want.width, height: min(want.height, room, max(room * share, 300)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
      subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
  }

  /// The `/` list in a request to a Mate: the skills in its repository, the one ↩ picks marked (owner, 2026-12-16).
  /// Lays its children in rows, wrapping at the proposed width (the answers on a row).
  struct MateFlow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
      let rows = arrange(proposal.width ?? .infinity, subviews)
      return CGSize(width: rows.map(\.width).max() ?? 0, height: rows.last.map { $0.y + $0.height } ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
      for row in arrange(bounds.width, subviews) {
        for (i, x) in row.items { subviews[i].place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + row.y), proposal: .unspecified) }
      }
    }

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> [(items: [(Int, CGFloat)], y: CGFloat, width: CGFloat, height: CGFloat)] {
      var rows: [(items: [(Int, CGFloat)], y: CGFloat, width: CGFloat, height: CGFloat)] = []
      var x: CGFloat = 0, y: CGFloat = 0, line: [(Int, CGFloat)] = [], h: CGFloat = 0
      for (i, v) in subviews.enumerated() {
        let size = v.sizeThatFits(.unspecified)
        if !line.isEmpty, x + size.width > width {
          rows.append((line, y, x - spacing, h)); y += h + spacing; x = 0; line = []; h = 0
        }
        line.append((i, x)); x += size.width + spacing; h = max(h, size.height)
      }
      if !line.isEmpty { rows.append((line, y, x - spacing, h)) }
      return rows
    }
  }

  struct MateSkillList: View {
    let skills: [Mate.Skill]
    let highlight: Int
    let choose: (Mate.Skill) -> Void

    var body: some View {
      VStack(alignment: .leading, spacing: 2) {
        Text(tr("このリポジトリの skill")).font(Typography.font(Typography.micro)).foregroundStyle(C.textTertiary).padding(.horizontal, 10).padding(.vertical, 4)
        ForEach(Array(skills.enumerated()), id: \.element) { i, s in
          Button { choose(s) } label: {
            HStack(spacing: 8) {
              Text(verbatim: "/\(s.name)").font(Typography.font(Typography.sidebarStrong)).foregroundStyle(C.textPrimary).fixedSize()
              Text(verbatim: s.description).font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted).lineLimit(1)
              Spacer(minLength: 0)
              if i == highlight { Kbd(keys: "↩") }
            }
            .padding(.horizontal, 10).frame(height: 32)
            .background(i == highlight ? W.strongest : .clear, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
            .contentShape(Rectangle())
          }.buttonStyle(Press()).help(s.description)
        }
      }
    }
  }

  /// After ⌘⇧I: 「<Mate> が受けました」 in the corner, without leaving the screen.
  struct MateSentToast: View {
    let project: String
    let title: String
    let color: Color?
    let show: () -> Void
    let undo: () -> Void
    var body: some View {
      HStack(alignment: .top, spacing: 10) {
        MateFace(project: project, color: color, face: .work, size: 26)
        VStack(alignment: .leading, spacing: 6) {
          HStack(spacing: 6) {
            Circle().fill(C.success).frame(width: 6, height: 6)
            Text(tr("%@ が受けました", Mate.name(project))).font(Typography.font(Typography.chromeStrong)).foregroundStyle(C.textPrimary)
            Spacer(minLength: 0)
            Text(tr("いま")).font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted)
          }
          Text(verbatim: "\(project) · \(title) · \(tr("新しいセッション"))").font(Typography.font(Typography.chrome)).foregroundStyle(C.textTertiary).lineLimit(1)
          HStack(spacing: 6) {
            Button(action: show) { Text(tr("Mate で見る")).modifier(Pill(on: true, small: true)) }.buttonStyle(Press())
            Button(action: undo) { Text(tr("取り消す")).modifier(Pill(small: true)) }.buttonStyle(Press())
          }.padding(.top, 2)
        }
      }
      .padding(12).frame(width: 340, alignment: .leading).sheetSurface()
    }
  }

  /// Images given to a Mate: saved in the card folder, and the request names their paths (Claude Code reads them there).
  enum MateImages {
    static func save(_ images: [ClaudeChat.Image], card: String) -> String {
      let dir = URL(fileURLWithPath: DecisionSheet.folder(card: card))
      try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
      let taken = (try? FileManager.default.contentsOfDirectory(atPath: dir.path))?.filter { $0.hasPrefix("image-") }.count ?? 0
      return images.enumerated().compactMap { i, image in
        let url = dir.appending(path: "image-\(taken + i + 1).\(image.mediaType == "image/jpeg" ? "jpg" : "png")")
        guard let data = Data(base64Encoded: image.base64), (try? data.write(to: url)) != nil else { return nil }
        return tr("添付画像: %@", url.path)
      }.joined(separator: "\n")
    }
  }

  /// The model and effort a Mate's request starts with: the last chosen in any Mate box (2026-12-16 owner request).
  enum MateModel {
    static let modelKey = "clair.mate.model", effortKey = "clair.mate.effort"
    /// `todo.run`'s `model` / `effort`, empty when Claude Code's own default is wanted.
    static var input: CommandInput {
      let d = UserDefaults.standard
      var i: CommandInput = [:]
      if let m = d.string(forKey: modelKey) { i["model"] = .string(m) }
      if let e = d.string(forKey: effortKey) { i["effort"] = .string(e) }
      return i
    }
  }

  /// A thread's reply box. Its words live here, not in `MateScreen`, so a keystroke redraws the box alone instead of
  /// the whole list and thread (owner: 入力しづらい, 2026-12-16). Each thread keeps its unsent words; opening one puts the
  /// cursor in its box.
  private struct MateReply: View {
    let card: String
    let placeholder: String
    var focused: FocusState<Bool>.Binding
    /// Takes the cursor as it appears; not in a pane beside the focused one.
    let autofocus: Bool
    /// The Mate's folder, for the `/` skill suggestions.
    let root: String?
    let deliver: (String) -> Bool
    let stop: (() -> Void)?
    /// `/clear`: delete this thread and open a new request.
    let clear: () -> Void
    let mate: String
    /// The Mate's running terminal, whose own input can stand in for the box (owner, 2026-12-24).
    let terminal: (key: String, cwd: String)?
    @State private var inTerminal = false
    @State private var text = ""
    @State private var images: [ClaudeChat.Image] = []
    @State private var pick = 0
    /// Unsent words by card, while Clair runs.
    @MainActor private static var drafts: [String: (text: String, images: [ClaudeChat.Image])] = [:]

    private var skills: [Mate.Skill] {
      guard let root, let q = Mate.skillQuery(text) else { return [] }
      return Mate.skillPicks(Mate.skills(root: root), query: q)
    }

    var body: some View {
      let empty = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && images.isEmpty
      let skills = skills
      VStack(alignment: .leading, spacing: 0) {
        if !skills.isEmpty {
          MateSkillList(skills: skills, highlight: pick) { text = Mate.insertSkill($0.name, into: text); focused.wrappedValue = true }
            .padding(6).frame(width: 420, alignment: .leading)
            .background(C.overlayGround, in: RoundedRectangle(cornerRadius: Radius.overlay, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.overlay, style: .continuous).strokeBorder(L.strong))
            .padding(.horizontal, 20).padding(.bottom, 6)
        }
        if inTerminal, let terminal {
          MateTerminalInput(mate: mate, key: terminal.key, cwd: terminal.cwd, shortcut: shortcut) { inTerminal = false }
            .modifier(Arrive(y: 12))
        } else {
          MateBox(placeholder: placeholder, text: $text, images: $images, focus: focused, canSend: !empty, send: send, stop: stop,
                  terminal: terminal.map { t in { if ClairGhosttySurfaceView.canBorrow(key: t.key) { inTerminal = true } else { NSSound.beep() } } },
                  terminalShortcut: shortcut) { EmptyView() }
            .onKeyPress(.downArrow) { guard !skills.isEmpty else { return .ignored }; pick = min(pick + 1, skills.count - 1); return .handled }
            .onKeyPress(.upArrow) { guard !skills.isEmpty else { return .ignored }; pick = max(pick - 1, 0); return .handled }
        }
      }
        .onChange(of: Mate.skillQuery(text)) { pick = 0 }
        .onChange(of: terminal?.key) { inTerminal = false }
        .onAppear { if let d = Self.drafts[card] { text = d.text; images = d.images } }
        .onDisappear { Self.drafts[card] = empty ? nil : (text, images) }
        .task(id: inTerminal) { if autofocus, !inTerminal { focused.wrappedValue = true } }
    }

    /// Only while the conversation has the keyboard, so it stays free elsewhere.
    private var shortcut: KeyboardShortcut? { autofocus ? KeyboardShortcut("j", modifiers: [.command, .shift]) : nil }

    private func send() {
      if text.trimmingCharacters(in: .whitespacesAndNewlines) == "/clear" { text = ""; images = []; return clear() }
      let skills = skills
      if skills.indices.contains(pick) { text = Mate.insertSkill(skills[pick].name, into: text); return }
      // Bash mode takes the command alone; pictures stay in the box for the next words.
      if Mate.bash(text) != nil { if deliver(text.trimmingCharacters(in: .whitespacesAndNewlines)) { text = "" }; return }
      let pics = MateImages.save(images, card: card)
      let words = [text.trimmingCharacters(in: .whitespacesAndNewlines), pics].filter { !$0.isEmpty }.joined(separator: "\n")
      guard !words.isEmpty, deliver(words) else { return }
      text = ""; images = []
    }
  }

  /// The Mate's own terminal input in place of the reply box (canvas MateTerminal): the last rows of its live terminal,
  /// with the keyboard in it, for what the box cannot do (menus, pickers, history).
  private struct MateTerminalInput: View {
    let mate: String
    let key: String
    let cwd: String
    let shortcut: KeyboardShortcut?
    let close: () -> Void

    var body: some View {
      let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
      VStack(spacing: 0) {
        // ponytail: 8 rows at the default font; a larger terminal font shows fewer. Take the surface's cell height if that matters.
        BorrowedGhosttySurface(key: key, cwd: cwd, onSubmit: close).frame(height: 152)
        HStack(spacing: 12) {
          Text(tr("%@ のターミナル · Return で送ると戻る", mate)).font(Typography.font(Typography.chatNote)).foregroundStyle(C.textMuted)
            .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
          Button(action: close) {
            Label(tr("戻る"), systemImage: "terminal").font(Typography.font(Typography.chatDetailStrong)).foregroundStyle(C.textPrimary)
              .padding(.horizontal, 12).frame(height: 32).background(W.strongest, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
          }.buttonStyle(Press()).keyboardShortcut(shortcut).help(tr("入力欄に戻る") + " ⌘⇧J")
        }.padding(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 10))
      }
      .background(C.canvas).clipShape(shape).overlay(shape.strokeBorder(L.ring, lineWidth: 1.5))
      .padding(.horizontal, 20).padding(.bottom, 20).padding(.top, 6)
    }
  }

  /// A question sheet's field: it fills in and its edge brightens while you write in it, as the message box does.
  private struct SheetField: ViewModifier {
    var autofocus = false
    @FocusState private var on: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
      let shape = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
      content.focused($on).padding(.horizontal, 14).padding(.vertical, 10)
        .background(shape.fill(C.panel.opacity(on ? 0.92 : 0)).animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: on))
        .overlay(shape.strokeBorder(on ? L.ring : L.strong, lineWidth: on ? 1.5 : 1).animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: on))
        .task { if autofocus { on = true } }
    }
  }

  /// Does `finish` and lays it out before the first scroll in this window goes on, by the wheel or a scroller's knob: rows
  /// added above a thread already being read would push it away.
  /// ponytail: a scroll in another pane counts too, one layout early; check the event is over this view if that is felt.
  private struct BeforeScroll: NSViewRepresentable {
    let finish: () -> Void
    final class Probe: NSView {
      var finish: () -> Void = {}
      private var monitor: Any?
      override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = window == nil ? nil : NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .leftMouseDown]) { [weak self] e in
          if let self, let window, e.window === window,
             e.type == .scrollWheel || window.contentView?.superview?.hitTest(e.locationInWindow) is NSScroller {
            finish()
            window.contentView?.layoutSubtreeIfNeeded()
          }
          return e
        }
      }
      override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ nsView: Probe, context: Context) { nsView.finish = finish }
  }

  /// Calls `focus` after a plain click inside this view's frame that left the keyboard where it was: not a drag or a
  /// double-click (selecting words), and not one that moved the cursor into a field, an editor or a terminal.
  /// ponytail: a 0.1s wait for the click's own focus change; a button whose target takes focus later than that loses it.
  private struct ClickToFocus: NSViewRepresentable {
    let focus: () -> Void

    final class Probe: NSView {
      var focus: () -> Void = {}
      private var monitor: Any?
      private var down: (at: NSPoint, responder: NSResponder?)?

      override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
        guard window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) { [weak self] e in
          self?.take(e)
          return e
        }
      }

      private func take(_ e: NSEvent) {
        guard let window, e.window === window, bounds.contains(convert(e.locationInWindow, from: nil)) else { down = nil; return }
        if e.type == .leftMouseDown { down = (e.locationInWindow, window.firstResponder); return }
        guard let d = down, e.clickCount == 1, hypot(e.locationInWindow.x - d.at.x, e.locationInWindow.y - d.at.y) < 4 else { return }
        down = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
          guard let self, let window = self.window else { return }
          let now = window.firstResponder
          if let t = now as? NSTextView, t.isEditable { return }  // a field (or the box itself) has it
          // Something the click opened took the keyboard; a click on a message's words (no selection) does not count.
          if now !== d.responder, now !== window, (now as? NSTextView)?.selectedRange().length != 0 { return }
          self.focus()
        }
      }
    }

    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ nsView: Probe, context: Context) { nsView.focus = focus }
  }

  /// ⌘V of an image or files, and a drop of files, into a Mate's input: images wait as thumbnails, other files go in as paths.
  /// The box you write to a Mate in (canvas MateComposer10 #10): what you attach waits as a tray above the words.
  struct MateBox<Extra: View>: View {
    let placeholder: String
    @Binding var text: String
    @Binding var images: [ClaudeChat.Image]
    var focus: FocusState<Bool>.Binding
    let canSend: Bool
    let send: () -> Void
    /// Set while the Mate is mid-turn: a stop button beside send.
    var stop: (() -> Void)? = nil
    /// Set while the Mate's terminal runs: swaps the box for the terminal's own input.
    var terminal: (() -> Void)? = nil
    var terminalShortcut: KeyboardShortcut? = nil
    /// How many lines of words the box shows at least, and at most before it scrolls (owner, 2026-12-23: taller).
    var lines: ClosedRange<Int> = 3...12
    /// Beside + in the foot row.
    @ViewBuilder var extra: () -> Extra
    @AppStorage(MateModel.modelKey) private var model: String?
    @AppStorage(MateModel.effortKey) private var effort: String?
    @State private var editor = MateEditor()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
      let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
      VStack(alignment: .leading, spacing: 0) {
        MateFormatBar(editor: editor)
        if !images.isEmpty {
          MateImageInput.tray($images).padding(.horizontal, 16).padding(.top, 14)
        }
        // One row, Slack-like (owner, 2026-12-16): + and the 宛先 left of the words, send on the right; the row grows with the words.
        HStack(alignment: .bottom, spacing: 6) {
          Button(action: attach) { Image(systemName: "plus").font(.system(size: 15)).frame(width: 32, height: 32) }
            .buttonStyle(HoverWashStyle(radius: Radius.control)).foregroundStyle(C.textTertiary)
            .help(tr("ファイルを添える") + " · " + tr("⌘V で画像 · ドロップでファイル")).accessibilityLabel(tr("ファイルを添える"))
          // Every first-line item is 32 tall so the bottom-aligned row lines them up on one center.
          extra().frame(height: 32)
          MateTextView(text: $text, placeholder: placeholder, lines: lines, editor: editor)
            .focused(focus).modifier(ShiftReturnNewline(sends: send))
            .padding(.horizontal, 4).padding(.vertical, 6).frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
          ModelButton(
            settings: ClaudeChat.Settings(model: model, effort: effort.flatMap(ClaudeChat.Effort.init)), fontSize: Typography.chat.size, narrow: false,
            note: tr("次の依頼から効く"), setModel: { model = $0 }, setEffort: { effort = $0?.rawValue })
          if let terminal {
            Button(action: terminal) { Image(systemName: "terminal").font(.system(size: 15)).frame(width: 32, height: 32) }
              .buttonStyle(HoverWashStyle(radius: Radius.control)).foregroundStyle(C.textTertiary).keyboardShortcut(terminalShortcut)
              .help(tr("ターミナルの入力欄を出す") + " ⌘⇧J").accessibilityLabel(tr("ターミナルの入力欄を出す"))
          }
          if let stop {
            Button(action: stop) {
              Image(systemName: "stop.fill").font(.system(size: 12, weight: .bold)).frame(width: 32, height: 32)
                .background(W.medium, in: RoundedRectangle(cornerRadius: 8, style: .continuous)).foregroundStyle(C.textPrimary)
            }.buttonStyle(Press()).help(tr("止める")).accessibilityLabel(tr("止める"))
          }
          Button(action: send) {
            Image(systemName: "arrow.up").font(.system(size: 15, weight: .bold)).frame(width: 32, height: 32)
              .background(canSend ? Color.white.opacity(0.92) : W.medium, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
              .foregroundStyle(canSend ? Color.black : C.textMuted)
          }.buttonStyle(Press()).disabled(!canSend).help(tr("送る") + " ↩").accessibilityLabel(tr("送る"))
            .scaleEffect(canSend || reduceMotion ? 1 : 0.86).animation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0.45), value: canSend)
        }.padding(10)
      }
      .modifier(MateImageInput(images: $images, text: $text, active: focus.wrappedValue, tray: false))
      // A click anywhere on the box, not only on the line of words, puts the cursor in it.
      .background {
        shape.fill(C.panel.opacity(focus.wrappedValue ? 0.92 : 0.6)).shadow(color: .black.opacity(focus.wrappedValue ? 0.28 : 0), radius: 12, y: 3)
          .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: focus.wrappedValue).onTapGesture { focus.wrappedValue = true }
      }
      .overlay(
        shape.strokeBorder(focus.wrappedValue ? L.ring : L.strong, lineWidth: focus.wrappedValue ? 1.5 : 1)
          .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: focus.wrappedValue))
      .padding(.horizontal, 20).padding(.bottom, 20).padding(.top, 6)
      .overlay(alignment: .bottomTrailing) {
        Text(tr("⇧↩ で改行")).font(Typography.font(Typography.chrome)).foregroundStyle(C.textMuted)
          .frame(height: 18).padding(.trailing, 32)
          .opacity(text.isEmpty ? 0 : 1).animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: text.isEmpty)
      }
    }

    private func attach() {
      let panel = NSOpenPanel()
      panel.allowsMultipleSelection = true
      guard panel.runModal() == .OK else { return }
      MateImageInput.take(panel.urls, images: &images, text: &text)
    }
  }

  /// Shift+Return breaks the line in a Mate's request instead of sending it, as in the chat (owner, 2026-12-16).
  /// The IME's own Return (marked text) only commits. With `sends` (the boxes that ask a Mate) Return and ⌘Return send
  /// (owner, 2026-12-16: back from Slack's ⌘Return, which made typing awkward); without it Return is left to the field.
  struct ShiftReturnNewline: ViewModifier {
    var sends: (() -> Void)? = nil
    func body(content: Content) -> some View {
      content.onKeyPress(.return, phases: .down) { press in
        let editor = NSApp.keyWindow?.firstResponder as? NSTextView
        guard editor?.hasMarkedText() != true else { return .ignored }
        let keys = press.modifiers.subtracting([.capsLock, .numericPad, .function])  // CapsLock/fn bits must not change the key
        if keys == .shift, let editor { editor.insertNewlineIgnoringFieldEditor(nil); return .handled }
        if let sends, keys.isEmpty || keys == .command { sends(); return .handled }
        return .ignored
      }
    }
  }

  struct MateImageInput: ViewModifier {
    @Binding var images: [ClaudeChat.Image]
    @Binding var text: String
    let active: Bool
    /// Shows the pasted pictures under the content; off when the content draws its own tray (`MateBox`).
    var tray = true
    @State private var monitor: Any?

    func body(content: Content) -> some View {
      VStack(alignment: .leading, spacing: 6) {
        content
        if tray, !images.isEmpty {
          Self.tray($images)
        }
      }
      .onDrop(of: [.fileURL], isTargeted: nil) { providers in
        for provider in providers {
          _ = provider.loadObject(ofClass: URL.self) { url, _ in
            guard let url else { return }
            Task { @MainActor in take([url]) }
          }
        }
        return true
      }
      .onChange(of: active, initial: true) {
        if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
        guard active else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
          guard e.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, e.charactersIgnoringModifiers == "v" else { return e }
          let pb = NSPasteboard.general, files = ChatImage.files(pb)
          if !files.isEmpty { take(files); return nil }
          if let image = ChatImage.from(pb) { images.append(image); return nil }
          return e
        }
      }
      .onDisappear { if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil } }
    }

    private func take(_ urls: [URL]) { Self.take(urls, images: &images, text: &text) }

    static func tray(_ images: Binding<[ClaudeChat.Image]>) -> some View {
      ScrollView(.horizontal) {
        HStack(spacing: 10) {
          ForEach(images.wrappedValue.indices, id: \.self) { i in
            ImageChip(image: images.wrappedValue[i], height: 120) { images.wrappedValue.remove(at: i) }
          }
        }
      }.scrollIndicators(.never)
    }

    /// Pictures join the images; any other file goes into the words as its path.
    static func take(_ urls: [URL], images: inout [ClaudeChat.Image], text: inout String) {
      for url in urls {
        if let image = ChatImage.from(url) { images.append(image) } else { text += (text.isEmpty ? "" : " ") + url.path }
      }
    }
  }
#endif
