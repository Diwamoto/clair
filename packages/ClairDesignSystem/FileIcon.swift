import SwiftUI

/// The one table that maps a file name to its icon and tint (spec §5.11,
/// 2026-09-26 owner decision). File tree, editor tab, search results, quick
/// open and review file rows all read it. Monochrome: languages get their
/// Simple Icons logo, everything else an SF Symbol, all in the caller's ink.
public struct FileIcon: Equatable, Sendable {
  /// A `SimpleIcons` slug when one exists, otherwise an SF Symbol name.
  public let symbol: String

  /// The icon at `size` in `ink`.
  @ViewBuilder public func image(size: CGFloat, ink: SwiftUI.Color) -> some View {
    if let logo = SimpleIcons.paths[symbol] {
      // Logos fill their whole 24×24 box; SF Symbols at the same point size read larger.
      let side = size * 1.4
      logo.applying(CGAffineTransform(scaleX: side / 24, y: side / 24)).fill(ink).frame(width: side, height: side)
    } else {
      Image(systemName: symbol).font(.system(size: size)).foregroundStyle(ink)
    }
  }

  #if os(macOS)
  /// The icon as a template `Image`, for `Menu` items (an `NSMenu` draws images, not shapes).
  public func menuImage(size: CGFloat = 14) -> Image {
    guard let logo = SimpleIcons.paths[symbol] else { return Image(systemName: symbol) }
    let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { rect in
      guard let cg = NSGraphicsContext.current?.cgContext else { return false }
      cg.addPath(logo.applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 24)).cgPath)
      cg.fillPath()
      return true
    }
    image.isTemplate = true
    return Image(nsImage: image)
  }
  #endif

  public static let generic = FileIcon(symbol: "doc.text")

  /// The icon for an editor language id (`EditorLanguageID.rawValue`): its logo when the id is a
  /// Simple Icons slug, else the table below, else generic.
  public static func forLanguage(_ id: String) -> FileIcon {
    FileIcon(symbol: byLanguage[id] ?? (SimpleIcons.paths[id] != nil ? id : generic.symbol))
  }

  private static let byLanguage: [String: String] = [
    "bash": "gnubash", "sh": "gnubash", "html": "html5", "java": "openjdk", "sql": "cylinder", "csv": "tablecells",
    "tsv": "tablecells", "cpp": "cplusplus", "csharp": "dotnet", "vue": "vuedotjs", "nix": "nixos", "fish": "fishshell",
    "powershell": "terminal", "proto": "shippingbox", "jsonc": "json", "json5": "json", "ini": "gearshape",
    "properties": "gearshape", "sshconfig": "key", "requirements": "pypi", "dockerfile": "docker", "makefile": "hammer",
    "just": "list.bullet.rectangle", "gitignore": "git", "gitattributes": "git", "gitconfig": "git", "gomod": "go",
    "gosum": "go", "diff": "plus.forwardslash.minus",
  ]

  public static func folder(open: Bool) -> FileIcon {
    FileIcon(symbol: open ? "folder" : "folder.fill")
  }

  public static func forPath(_ path: String) -> FileIcon {
    let name = (path.split(separator: "/").last.map(String.init) ?? path).lowercased()
    if let hit = byName[name] { return FileIcon(symbol: hit) }
    if name.hasPrefix("dockerfile") || name.hasSuffix(".dockerfile") { return FileIcon(symbol: "docker") }
    // Longest compound extension first: `a.d.ts` → `d.ts`, then `ts`.
    let parts = name.split(separator: ".", omittingEmptySubsequences: false).dropFirst()
    for i in parts.indices {
      if let hit = byExtension[parts[i...].joined(separator: ".")] { return FileIcon(symbol: hit) }
    }
    return generic
  }

  private static let byName: [String: String] = [
    "makefile": "hammer", "go.mod": "go", "go.sum": "go", "package.json": "npm",
    ".gitignore": "git", ".gitattributes": "git", ".editorconfig": "gearshape", ".env": "dotenv",
    ".zshrc": "zsh", ".bashrc": "gnubash", "cmakelists.txt": "cmake", "requirements.txt": "pypi",
  ]

  private static let byExtension: [String: String] = [
    "go": "go", "swift": "swift", "ts": "typescript", "tsx": "typescript",
    "js": "javascript", "jsx": "javascript", "mjs": "javascript", "cjs": "javascript",
    "py": "python", "rs": "rust", "md": "markdown", "markdown": "markdown", "json": "json", "jsonc": "json",
    "yaml": "yaml", "yml": "yaml", "toml": "toml", "html": "html5", "css": "css",
    "sh": "gnubash", "bash": "gnubash", "zsh": "zsh", "dockerfile": "docker",
    "rb": "ruby", "rake": "ruby", "gemspec": "ruby", "java": "openjdk", "php": "php",
    "tf": "terraform", "tfvars": "terraform", "hcl": "terraform", "c": "c", "h": "c",
    "sql": "cylinder", "csv": "tablecells", "tsv": "tablecells",
    "cpp": "cplusplus", "cc": "cplusplus", "cxx": "cplusplus", "hpp": "cplusplus", "hh": "cplusplus",
    "cs": "dotnet", "kt": "kotlin", "kts": "kotlin", "dart": "dart", "lua": "lua", "ex": "elixir", "exs": "elixir",
    "zig": "zig", "hs": "haskell", "graphql": "graphql", "gql": "graphql", "proto": "shippingbox", "vue": "vuedotjs",
    "svelte": "svelte", "scala": "scala", "sbt": "scala", "nix": "nixos", "pl": "perl", "pm": "perl", "r": "r",
    "fish": "fishshell", "ps1": "terminal", "xml": "xml", "plist": "xml", "cmake": "cmake", "ini": "gearshape",
    "cfg": "gearshape", "conf": "gearshape", "properties": "gearshape", "env": "dotenv", "diff": "plus.forwardslash.minus",
    "patch": "plus.forwardslash.minus", "json5": "json",
  ]
}
