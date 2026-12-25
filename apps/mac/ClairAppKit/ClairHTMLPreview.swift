#if os(macOS)
  import ClairShared
  import AppKit
  import ClairDesignSystem
  import SwiftUI
  import UniformTypeIdentifiers
  import WebKit

  /// Renders an artifact from the editor buffer. Relative `<script src>` / `<link href>` / `fetch`
  /// references resolve against the file's own folder only (never elsewhere in the Project or the
  /// rest of the Mac); a file with no known folder falls back to no base URL.
  struct HTMLPreviewPane: View {
    let buffers: EditorBuffers
    let root: String?
    let path: String
    /// The pane it is shown in (⌘F's `WebFindBar` finds its web view by it); nil elsewhere.
    var pane: Int? = nil
    /// `WorkbenchState.previewReloads` for this pane: a bump loads the page (and its sibling files) again.
    var reload = 0
    var onFocus: () -> Void = {}
    /// Right-click › スマホ表示: the page laid out in an iPhone-sized viewport (390 × 844 pt = CSS px). Not saved.
    @State private var phone = false
    @State private var measured: CGSize?
    /// The viewport size shown mid-pane while the pane is being resized; cleared a moment after it settles.
    @State private var flash: CGSize?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    static let phoneSize = CGSize(width: 390, height: 844)

    var body: some View {
      if case .ready(let manager)? = buffers.peek(path) {
        let _ = buffers.edits[path]
        web(manager.buffer.snapshot.string())
      } else if let html = diskHTML {
        // Not open in an editor (an HTML tool's pane, ADR-0033): the file as saved.
        web(html)
      } else {
        Text(tr("HTML ファイルを開くとプレビューを表示します。"))
          .font(Typography.font(Typography.chrome)).foregroundStyle(DesignTokens.Color.textTertiary)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background(DesignTokens.Color.canvas)
      }
    }

    private func web(_ html: String) -> some View {
      HTMLWebView(html: html, directory: HTMLPreviewPane.directory(root: root, path: path), reload: reload, onFocus: onFocus,
        phone: phone, onPhone: { phone.toggle() }, pane: pane)
        .onGeometryChange(for: CGSize.self, of: { $0.size }) { size in
          // Only a change from a laid-out size: opening the pane is not a resize.
          if let m = measured, m.width > 0, m.height > 0, m != size { flash = size }
          measured = size
        }
        .frame(maxWidth: phone ? Self.phoneSize.width : .infinity, maxHeight: phone ? Self.phoneSize.height : .infinity)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DesignTokens.Color.canvas)
        .accessibilityLabel(tr("HTML プレビュー"))
        .overlay(alignment: .topTrailing) { if let pane { WebFindBar(pane: pane) } }
        .overlay {
          if let flash {
            Text("\(Int(flash.width.rounded())) × \(Int(flash.height.rounded()))")
              .font(Typography.font(Typography.chrome).monospacedDigit()).foregroundStyle(DesignTokens.Color.textPrimary)
              .padding(.horizontal, 10).padding(.vertical, 4)
              .background(DesignTokens.Color.overlayGround.opacity(0.8), in: Capsule())
              .allowsHitTesting(false).accessibilityHidden(true)
              .transition(.opacity)
          }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: Motion.overlayDuration), value: flash == nil)
        .task(id: flash) {
          guard flash != nil, (try? await Task.sleep(for: .milliseconds(800))) != nil else { return }
          flash = nil
        }
    }

    // ponytail: read on every body pass (HTMLWebView reloads only when the text changed); watch the file if tools get large.
    private var diskHTML: String? {
      guard let file = path.hasPrefix("/") ? path : root.map({ ($0 as NSString).appendingPathComponent(path) }) else { return nil }
      return try? String(contentsOfFile: file, encoding: .utf8)
    }

    /// The file's own containing folder (symlinks resolved). `path` is relative to `root`, or absolute; a file
    /// outside the Project (`../..`, an agent's artifact opened with `clair preview`) still gets its own folder.
    static func directory(root: String?, path: String) -> URL? {
      guard !path.isEmpty, let file = path.hasPrefix("/") ? path : root.map({ ($0 as NSString).appendingPathComponent(path) })
      else { return nil }
      return URL(fileURLWithPath: (file as NSString).deletingLastPathComponent, isDirectory: true)
        .standardizedFileURL.resolvingSymlinksInPath()
    }
  }

  /// Serves the preview's sibling files under `clair-preview://file/…`, confined to one folder. Clair reads the
  /// files itself instead of handing WebKit a file:// grant: the grant (`loadFileURL`) raced the live
  /// `loadHTMLString` and blanked the first load, and without it file:// pages could read `../` freely.
  /// Same-origin also makes `fetch('data.json')` and `<script type=module>` work.
  final class HTMLPreviewFiles: NSObject, WKURLSchemeHandler {
    static let scheme = "clair-preview"
    static let base = URL(string: "clair-preview://file/")!
    var directory: URL?

    /// The file under `directory` that `url` names, or nil when it would leave the folder (`..`, a symlink out).
    static func file(for url: URL, in directory: URL) -> URL? {
      let path = url.path.drop(while: { $0 == "/" })
      guard !path.isEmpty else { return nil }
      let file = directory.appendingPathComponent(String(path)).standardizedFileURL.resolvingSymlinksInPath()
      let top = directory.standardizedFileURL.resolvingSymlinksInPath().path
      return file.path.hasPrefix(top.hasSuffix("/") ? top : top + "/") ? file : nil
    }

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
      // ponytail: synchronous read on the main thread — preview siblings are small local files.
      guard let url = task.request.url, let directory, let file = Self.file(for: url, in: directory),
        let data = FileManager.default.contents(atPath: file.path)
      else {
        task.didFailWithError(URLError(.fileDoesNotExist))
        return
      }
      let mime = UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
      task.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
        headerFields: ["Content-Type": mime, "Content-Length": "\(data.count)", "Cache-Control": "no-store"])!)
      task.didReceive(data)
      task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}
  }

  struct HTMLWebView: NSViewRepresentable {
    let html: String
    let directory: URL?
    var reload = 0
    /// A card's preview: the page laid out 4× wider than the view and shrunk to fit, and never takes the mouse.
    var thumbnail = false
    var onFocus: () -> Void = {}
    var phone = false
    /// Set: the right-click menu gets a スマホ表示 toggle (the preview pane only, not cards or sheets).
    var onPhone: (() -> Void)? = nil
    /// Set: registered in `byPane` for the pane's ⌘F.
    var pane: Int? = nil
    @MainActor static let byPane = NSMapTable<NSNumber, WKWebView>.strongToWeakObjects()

    /// The web view takes the mouse, so the pane's SwiftUI tap never sees a click inside it.
    final class FocusingWebView: WKWebView {
      var onFocus: () -> Void = {}
      var passive = false
      var phone = false
      var onPhone: (() -> Void)?
      override func hitTest(_ point: NSPoint) -> NSView? { passive ? nil : super.hitTest(point) }
      /// WebKit's own menu (copy, reload, …) stays: the toggle is added to it, not a Clair menu in its place.
      override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        super.willOpenMenu(menu, with: event)
        guard onPhone != nil else { return }
        if !menu.items.isEmpty { menu.addItem(.separator()) }
        let item = NSMenuItem(title: tr("スマホ表示"), action: #selector(togglePhone), keyEquivalent: "")
        item.target = self
        item.state = phone ? .on : .off
        menu.addItem(item)
      }
      @objc private func togglePhone() { onPhone?() }
      override func mouseDown(with event: NSEvent) {
        onFocus()
        super.mouseDown(with: event)
      }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> FocusingWebView {
      let configuration = WKWebViewConfiguration()
      configuration.websiteDataStore = .nonPersistent()
      configuration.defaultWebpagePreferences.allowsContentJavaScript = true
      configuration.setURLSchemeHandler(context.coordinator.files, forURLScheme: HTMLPreviewFiles.scheme)
      let webView = FocusingWebView(frame: .zero, configuration: configuration)
      webView.navigationDelegate = context.coordinator
      return webView
    }

    func updateNSView(_ webView: FocusingWebView, context: Context) {
      if let pane { Self.byPane.setObject(webView, forKey: pane as NSNumber) }
      webView.onFocus = onFocus
      webView.phone = phone
      webView.onPhone = onPhone
      webView.passive = thumbnail
      webView.pageZoom = thumbnail ? 0.25 : 1
      let files = context.coordinator.files
      guard context.coordinator.loadedHTML != html || files.directory != directory || context.coordinator.reload != reload else { return }
      context.coordinator.loadedHTML = html
      context.coordinator.reload = reload
      files.directory = directory
      webView.loadHTMLString(html, baseURL: directory == nil ? nil : HTMLPreviewFiles.base)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
      var loadedHTML: String?
      var reload = 0
      let files = HTMLPreviewFiles()

      func webView(
        _ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
      ) {
        guard let url = navigationAction.request.url else {
          decisionHandler(.cancel)
          return
        }
        // The page itself (loadHTMLString), in-page `#anchor` jumps, and sibling-file iframes; no other navigation.
        let page = URL(string: url.absoluteString.components(separatedBy: "#")[0])
        if url.scheme == "about" || (navigationAction.targetFrame?.isMainFrame == false && url.scheme == HTMLPreviewFiles.scheme)
          || (page == HTMLPreviewFiles.base && (navigationAction.navigationType == .other || url.fragment != nil))
        {
          decisionHandler(.allow)
          return
        }
        if navigationAction.navigationType == .linkActivated,
           ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") {
          NSWorkspace.shared.open(url)
        }
        decisionHandler(.cancel)
      }
    }
  }

  // MARK: - Find

  /// ⌘F on an HTML preview: WebKit's `find`, which selects and scrolls to the next match. A new query starts from
  /// the top of the page. ponytail: WebKit reports found / not found only, so no count; count via JS if it is missed.
  struct WebFindBar: View {
    let pane: Int
    @State private var showReplace = false
    private var find: PaneFind { .shared }

    var body: some View {
      if let entry = find.open[pane] {
        FindPanel(
          query: Binding(get: { find.open[pane]?.query ?? "" }, set: { find.open[pane]?.query = $0 }),
          showReplace: $showReplace,
          status: entry.query.isEmpty || entry.total != 0 ? "" : tr("結果なし"),
          nonce: entry.nonce,
          step: { search(entry.query, backwards: $0 < 0) },
          close: {
            find.open[pane] = nil
            if let web = HTMLWebView.byPane.object(forKey: pane as NSNumber) { web.window?.makeFirstResponder(web) }
          })
        .task(id: entry.query) {
          guard !entry.query.isEmpty, let web = HTMLWebView.byPane.object(forKey: pane as NSNumber) else { return }
          _ = try? await web.evaluateJavaScript("getSelection().removeAllRanges()")
          search(entry.query, backwards: false)
        }
      }
    }

    private func search(_ query: String, backwards: Bool) {
      guard !query.isEmpty, let web = HTMLWebView.byPane.object(forKey: pane as NSNumber) else { return }
      let config = WKFindConfiguration()
      config.backwards = backwards
      web.find(query, configuration: config) { result in
        if find.open[pane]?.query == query { find.open[pane]?.total = result.matchFound ? nil : 0 }
      }
    }
  }
#endif
