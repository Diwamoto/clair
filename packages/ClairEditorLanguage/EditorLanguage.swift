import ClairEditorLanguageC
import ClairEditorLanguageCMake
import ClairEditorLanguageCSS
import ClairEditorLanguageCSV
import ClairEditorLanguageCSharp
import ClairEditorLanguageCpp
import ClairEditorLanguageDart
import ClairEditorLanguageDiff
import ClairEditorLanguageDockerfile
import ClairEditorLanguageElixir
import ClairEditorLanguageFish
import ClairEditorLanguageGitConfig
import ClairEditorLanguageGitattributes
import ClairEditorLanguageGitignore
import ClairEditorLanguageGo
import ClairEditorLanguageGoMod
import ClairEditorLanguageGoSum
import ClairEditorLanguageGraphQL
import ClairEditorLanguageHTML
import ClairEditorLanguageHaskell
import ClairEditorLanguageINI
import ClairEditorLanguageJSON
import ClairEditorLanguageJSON5
import ClairEditorLanguageJava
import ClairEditorLanguageJavaScript
import ClairEditorLanguageJust
import ClairEditorLanguageKotlin
import ClairEditorLanguageLua
import ClairEditorLanguageMake
import ClairEditorLanguageMarkdown
import ClairEditorLanguageNginx
import ClairEditorLanguageNix
import ClairEditorLanguagePHP
import ClairEditorLanguagePerl
import ClairEditorLanguagePowerShell
import ClairEditorLanguageProperties
import ClairEditorLanguageProto
import ClairEditorLanguagePython
import ClairEditorLanguageR
import ClairEditorLanguageRequirements
import ClairEditorLanguageRuby
import ClairEditorLanguageRust
import ClairEditorLanguageSQL
import ClairEditorLanguageSSHConfig
import ClairEditorLanguageScala
import ClairEditorLanguageShell
import ClairEditorLanguageSvelte
import ClairEditorLanguageSwift
import ClairEditorLanguageTOML
import ClairEditorLanguageTSV
import ClairEditorLanguageTerraform
import ClairEditorLanguageTypeScript
import ClairEditorLanguageVue
import ClairEditorLanguageXML
import ClairEditorLanguageYAML
import ClairEditorLanguageZig
import ClairEditorLanguageZsh
import Foundation
import SwiftTreeSitter

/// E11 §5.11: the languages Clair highlights, each backed by a vendored tree-sitter grammar
/// (bash/sh/dotenv share bash's, jsonc json's). Detected from the file name, extension or
/// shebang — see `detect(path:shebangLine:)`.
public enum EditorLanguageID: String, Sendable, CaseIterable {
  case swift, go, typescript, javascript, python, json, jsonc, json5, markdown, rust, ruby, java, kotlin, scala,
    php, c, cpp, csharp, dart, lua, elixir, zig, haskell, perl, r, nix,
    bash, zsh, sh, fish, powershell,
    html, xml, vue, svelte, css, graphql, proto, sql, terraform,
    yaml, toml, ini, properties, dotenv, csv, tsv,
    dockerfile, makefile, cmake, just, nginx, sshconfig,
    gitignore, gitattributes, gitconfig, requirements, gomod, gosum, diff

  /// The status-bar language menu's submenus (titles are `tr` keys). Every case is in exactly one.
  public static let menuGroups: [(title: String, ids: [EditorLanguageID])] = [
    ("プログラミング言語", [.swift, .go, .typescript, .javascript, .python, .rust, .ruby, .java, .kotlin, .scala, .php,
      .c, .cpp, .csharp, .dart, .lua, .elixir, .zig, .haskell, .perl, .r, .nix, .sql]),
    ("シェル", [.bash, .zsh, .sh, .fish, .powershell]),
    ("Web・マークアップ", [.html, .css, .xml, .vue, .svelte, .markdown, .graphql, .proto]),
    ("データ・設定", [.json, .jsonc, .json5, .yaml, .toml, .ini, .properties, .dotenv, .csv, .tsv, .terraform, .nginx,
      .sshconfig]),
    ("ビルド・Git", [.dockerfile, .makefile, .cmake, .just, .requirements, .gomod, .gosum, .gitignore, .gitattributes,
      .gitconfig, .diff]),
  ]

  /// A stored language name: the case's raw value, or `shell` (the pre-2026-11-30 name of `bash`).
  public static func named(_ name: String) -> EditorLanguageID? {
    name == "shell" ? .bash : EditorLanguageID(rawValue: name)
  }

  /// The grammar + query pair for this language, built once and cached
  /// (`Query` compilation is expensive — E05's `SyntaxParser` doc comment on
  /// `Language` makes the same point for parser construction).
  var grammar: EditorGrammar {
    EditorGrammar.cached(for: self)
  }

  /// User extension → language overrides (設定 › エディタ «拡張子の言語»), consulted
  /// before the built-in table. The app pushes `WorkbenchState.fileAssociations` here.
  public static var associations: [String: String] {
    get { associationLock.withLock { associationStore } }
    set { associationLock.withLock { associationStore = newValue } }
  }
  private static let associationLock = NSLock()
  nonisolated(unsafe) private static var associationStore: [String: String] = [:]

  /// Per-file language the user picked in the status bar: absolute path → language id. Wins over everything else.
  /// The app pushes `WorkbenchState.languageOverrides` here.
  public static var overrides: [String: String] {
    get { associationLock.withLock { overrideStore } }
    set { associationLock.withLock { overrideStore = newValue } }
  }
  nonisolated(unsafe) private static var overrideStore: [String: String] = [:]

  /// Command line the user set for a language's server (設定 › エディタ «言語サーバー»): language id → "exe arg…".
  /// Replaces the built-in `languageServer`. The app pushes `WorkbenchState.languageServers` here.
  public static var serverOverrides: [String: String] {
    get { associationLock.withLock { serverStore } }
    set { associationLock.withLock { serverStore = newValue } }
  }
  nonisolated(unsafe) private static var serverStore: [String: String] = [:]

  /// The user's per-file pick, then their extension table, then known file names, then the
  /// extension, then (no extension) a `#!` shebang. A file matching nothing returns `nil` — the
  /// caller (E11 wiring in `ClairAppKit`) must leave `highlights` empty in that case, not error.
  public static func detect(path: String, shebangLine: String? = nil) -> EditorLanguageID? {
    if let picked = overrides[path].flatMap(named) { return picked }
    let name = (path as NSString).lastPathComponent.lowercased()
    let ext = (name as NSString).pathExtension
    if let mapped = associations[ext].flatMap(named) { return mapped }
    if let hit = byName[name] { return hit }
    if name.hasPrefix("dockerfile") || name.hasSuffix(".dockerfile") || name.hasPrefix("containerfile") { return .dockerfile }
    if name.hasPrefix(".env") { return .dotenv }  // .env, .env.local, .env.production
    if name.hasPrefix("requirements"), ext == "txt" { return .requirements }
    if path.hasSuffix("/.git/config") { return .gitconfig }
    if path.hasSuffix("/.ssh/config") { return .sshconfig }
    if let hit = byExtension[ext] { return hit }
    if ext.isEmpty, let shebangLine, shebangLine.hasPrefix("#!") { return shebang(shebangLine) }
    return nil
  }

  /// `#!/usr/bin/env zsh`, `#!/bin/sh`, ...: the interpreter's name decides, most specific first.
  static func shebang(_ line: String) -> EditorLanguageID? {
    let interpreters: [(String, EditorLanguageID)] = [
      ("zsh", .zsh), ("fish", .fish), ("bash", .bash), ("pwsh", .powershell), ("python", .python),
      ("node", .javascript), ("ruby", .ruby), ("perl", .perl), ("Rscript", .r), ("sh", .sh),
    ]
    return interpreters.first { line.contains($0.0) }?.1
  }

  private static let byName: [String: EditorLanguageID] = [
    "makefile": .makefile, "gnumakefile": .makefile, "cmakelists.txt": .cmake, "justfile": .just, ".justfile": .just,
    "go.mod": .gomod, "go.work": .gomod, "go.sum": .gosum, "go.work.sum": .gosum, "nginx.conf": .nginx,
    ".gitignore": .gitignore, ".dockerignore": .gitignore, ".npmignore": .gitignore, ".prettierignore": .gitignore,
    ".eslintignore": .gitignore, ".ignore": .gitignore, ".rgignore": .gitignore, ".gitattributes": .gitattributes,
    ".gitconfig": .gitconfig, ".gitmodules": .gitconfig,
    ".bashrc": .bash, ".bash_profile": .bash, ".bash_aliases": .bash, ".bash_logout": .bash, ".profile": .sh,
    ".envrc": .bash, "pkgbuild": .bash, "apkbuild": .bash,
    ".zshrc": .zsh, ".zshenv": .zsh, ".zprofile": .zsh, ".zlogin": .zsh, ".zlogout": .zsh,
    ".editorconfig": .ini, ".npmrc": .ini, ".pypirc": .ini, ".flake8": .ini, ".pylintrc": .ini, ".coveragerc": .ini,
    "gemfile": .ruby, "rakefile": .ruby, "brewfile": .ruby, "podfile": .ruby, "fastfile": .ruby, "vagrantfile": .ruby,
    "guardfile": .ruby, "pipfile": .toml, "cargo.lock": .toml, "poetry.lock": .toml, "uv.lock": .toml,
    "tsconfig.json": .jsonc, "jsconfig.json": .jsonc, ".eslintrc.json": .jsonc, "devcontainer.json": .jsonc,
    ".babelrc": .json, ".prettierrc": .json, "flake.lock": .json, "composer.lock": .json,
  ]

  private static let byExtension: [String: EditorLanguageID] = {
    let groups: [EditorLanguageID: [String]] = [
      .swift: ["swift"], .go: ["go"], .python: ["py", "pyi", "pyw"], .rust: ["rs"], .java: ["java"],
      // ponytail: `.tsx` is parsed with the plain `typescript` grammar, not the separate `tsx`
      // dialect grammar (JSX inside a `.tsx` file misparses past the JSX boundary). A fuller version
      // vendors `tree-sitter-typescript`'s sibling `tsx/` grammar — see `ClairEditorLanguageTypeScript/VENDOR.md`.
      .typescript: ["ts", "tsx", "mts", "cts"], .javascript: ["js", "jsx", "mjs", "cjs"],
      .json: ["json", "jsonl", "geojson", "webmanifest"], .jsonc: ["jsonc", "code-workspace"], .json5: ["json5"],
      // ponytail: block grammar only, no injected inline grammar — see `ClairEditorLanguageMarkdown/VENDOR.md`.
      .markdown: ["md", "markdown", "mdx"],
      .ruby: ["rb", "rake", "gemspec", "ru", "podspec"], .kotlin: ["kt", "kts"], .scala: ["scala", "sc", "sbt"],
      .php: ["php"], .c: ["c", "h"], .cpp: ["cpp", "cc", "cxx", "c++", "hpp", "hh", "hxx", "h++", "ipp", "inl", "mm"],
      .csharp: ["cs", "csx"], .dart: ["dart"], .lua: ["lua"], .elixir: ["ex", "exs"], .zig: ["zig", "zon"],
      .haskell: ["hs"], .perl: ["pl", "pm"], .r: ["r"], .nix: ["nix"],
      .bash: ["bash"], .zsh: ["zsh", "zsh-theme"], .sh: ["sh", "ksh"], .fish: ["fish"],
      .powershell: ["ps1", "psm1", "psd1"],
      .html: ["html", "htm", "xhtml"], .vue: ["vue"], .svelte: ["svelte"], .css: ["css"],
      .xml: ["xml", "plist", "xsd", "xsl", "xslt", "svg", "csproj", "fsproj", "vbproj", "props", "targets",
             "storyboard", "xib", "resx", "rss", "atom", "xaml", "entitlements", "xcscheme", "xcworkspacedata"],
      .graphql: ["graphql", "gql", "graphqls"], .proto: ["proto"], .sql: ["sql"],
      .terraform: ["tf", "tfvars", "hcl"], .yaml: ["yaml", "yml"], .toml: ["toml"],
      .ini: ["ini", "cfg", "conf", "desktop", "service", "socket", "timer", "editorconfig"],
      .properties: ["properties"], .dotenv: ["env"], .csv: ["csv"], .tsv: ["tsv", "tab"],
      .dockerfile: ["dockerfile", "containerfile"], .makefile: ["mk", "mak", "make"], .cmake: ["cmake"], .just: ["just"],
      .gitignore: ["gitignore"], .gitattributes: ["gitattributes"], .gitconfig: ["gitconfig"], .diff: ["diff", "patch"],
    ]
    return Dictionary(groups.flatMap { id, exts in exts.map { ($0, id) } }, uniquingKeysWith: { a, _ in a })
  }()
}

/// A compiled `Language` + `Query` pair, cached per `EditorLanguageID` for
/// the process lifetime (both are expensive to build and immutable once
/// built, so building them once per language is a straightforward win, not
/// a "cache invalidation" concern — there is nothing to invalidate).
public struct EditorGrammar: Sendable {
  public let language: Language
  public let query: Query?

  private init(language: Language, queryText: String) {
    self.language = language
    self.query = try? Query(language: language, data: Data(queryText.utf8))
  }

  private static let lock = NSLock()
  nonisolated(unsafe) private static var cache: [EditorLanguageID: EditorGrammar] = [:]

  static func cached(for id: EditorLanguageID) -> EditorGrammar {
    lock.lock()
    defer { lock.unlock() }
    if let existing = cache[id] { return existing }
    let built = build(id)
    cache[id] = built
    return built
  }

  private static func build(_ id: EditorLanguageID) -> EditorGrammar {
    switch id {
    case .swift:
      return EditorGrammar(language: Language(tree_sitter_swift()), queryText: HighlightQueries.swift)
    case .go:
      return EditorGrammar(language: Language(tree_sitter_go()), queryText: HighlightQueries.go)
    case .typescript:
      return EditorGrammar(
        language: Language(tree_sitter_typescript()), queryText: HighlightQueries.typescript)
    case .javascript:
      return EditorGrammar(
        language: Language(tree_sitter_javascript()), queryText: HighlightQueries.javascript)
    case .python:
      return EditorGrammar(language: Language(tree_sitter_python()), queryText: HighlightQueries.python)
    case .json, .jsonc:  // tree-sitter-json already parses `//` and `/* */` comments
      return EditorGrammar(
        language: Language(clair_editor_tree_sitter_json()), queryText: HighlightQueries.json)
    case .markdown:
      return EditorGrammar(
        language: Language(tree_sitter_markdown()), queryText: HighlightQueries.markdown)
    case .rust:
      return EditorGrammar(language: Language(tree_sitter_rust()), queryText: HighlightQueries.rust)
    // ponytail: sh and .env reuse bash's grammar; a POSIX-only or dotenv grammar if bash-isms mislead.
    case .bash, .sh, .dotenv:
      return EditorGrammar(language: Language(tree_sitter_bash()), queryText: HighlightQueries.shell)
    case .ruby:
      return EditorGrammar(language: Language(tree_sitter_ruby()), queryText: HighlightQueries.ruby)
    case .java:
      return EditorGrammar(language: Language(tree_sitter_java()), queryText: HighlightQueries.java)
    case .php:
      return EditorGrammar(language: Language(tree_sitter_php()), queryText: HighlightQueries.php)
    case .terraform:
      return EditorGrammar(
        language: Language(tree_sitter_terraform()), queryText: HighlightQueries.terraform)
    case .html:
      return EditorGrammar(language: Language(tree_sitter_html()), queryText: HighlightQueries.html)
    case .yaml:
      return EditorGrammar(language: Language(tree_sitter_yaml()), queryText: HighlightQueries.yaml)
    case .css:
      return EditorGrammar(language: Language(tree_sitter_css()), queryText: HighlightQueries.css)
    case .toml:
      return EditorGrammar(language: Language(tree_sitter_toml()), queryText: HighlightQueries.toml)
    case .c:
      return EditorGrammar(language: Language(tree_sitter_c()), queryText: HighlightQueries.c)
    case .sql:
      return EditorGrammar(language: Language(tree_sitter_sql()), queryText: HighlightQueries.sql)
    // No query: `SyntaxHighlighter.columnSpans` colours these by column.
    case .csv:
      return EditorGrammar(language: Language(tree_sitter_csv()), queryText: "")
    case .tsv:
      return EditorGrammar(language: Language(tree_sitter_tsv()), queryText: "")
    case .cpp:
      return EditorGrammar(language: Language(tree_sitter_cpp()), queryText: HighlightQueries.c + "\n" + HighlightQueries.cpp)
    case .csharp:
      return EditorGrammar(language: Language(tree_sitter_c_sharp()), queryText: HighlightQueries.csharp)
    case .kotlin:
      return EditorGrammar(language: Language(tree_sitter_kotlin()), queryText: HighlightQueries.kotlin)
    case .dart:
      return EditorGrammar(language: Language(tree_sitter_dart()), queryText: HighlightQueries.dart)
    case .lua:
      return EditorGrammar(language: Language(tree_sitter_lua()), queryText: HighlightQueries.lua)
    case .elixir:
      return EditorGrammar(language: Language(tree_sitter_elixir()), queryText: HighlightQueries.elixir)
    case .zig:
      return EditorGrammar(language: Language(tree_sitter_zig()), queryText: HighlightQueries.zig)
    case .haskell:
      return EditorGrammar(language: Language(tree_sitter_haskell()), queryText: HighlightQueries.haskell)
    case .dockerfile:
      return EditorGrammar(language: Language(tree_sitter_dockerfile()), queryText: HighlightQueries.dockerfile)
    case .makefile:
      return EditorGrammar(language: Language(tree_sitter_make()), queryText: HighlightQueries.makefile)
    case .xml:
      return EditorGrammar(language: Language(tree_sitter_xml()), queryText: HighlightQueries.xml)
    case .graphql:
      return EditorGrammar(language: Language(tree_sitter_graphql()), queryText: HighlightQueries.graphql)
    case .proto:
      return EditorGrammar(language: Language(tree_sitter_proto()), queryText: HighlightQueries.proto)
    case .vue:
      return EditorGrammar(language: Language(tree_sitter_vue()), queryText: HighlightQueries.vue)
    case .svelte:
      return EditorGrammar(language: Language(tree_sitter_svelte()), queryText: HighlightQueries.html + "\n" + HighlightQueries.svelte)
    case .scala:
      return EditorGrammar(language: Language(tree_sitter_scala()), queryText: HighlightQueries.scala)
    case .nix:
      return EditorGrammar(language: Language(tree_sitter_nix()), queryText: HighlightQueries.nix)
    case .perl:
      return EditorGrammar(language: Language(tree_sitter_perl()), queryText: HighlightQueries.perl)
    case .r:
      return EditorGrammar(language: Language(tree_sitter_r()), queryText: HighlightQueries.r)
    case .ini:
      return EditorGrammar(language: Language(tree_sitter_ini()), queryText: HighlightQueries.ini)
    case .properties:
      return EditorGrammar(language: Language(tree_sitter_properties()), queryText: HighlightQueries.properties)
    case .gitignore:
      return EditorGrammar(language: Language(tree_sitter_gitignore()), queryText: HighlightQueries.gitignore)
    case .gitattributes:
      return EditorGrammar(language: Language(tree_sitter_gitattributes()), queryText: HighlightQueries.gitattributes)
    case .gitconfig:
      return EditorGrammar(language: Language(tree_sitter_git_config()), queryText: HighlightQueries.gitconfig)
    case .sshconfig:
      return EditorGrammar(language: Language(tree_sitter_ssh_config()), queryText: HighlightQueries.sshconfig)
    case .nginx:
      return EditorGrammar(language: Language(tree_sitter_nginx()), queryText: HighlightQueries.nginx)
    case .json5:
      return EditorGrammar(language: Language(tree_sitter_json5()), queryText: HighlightQueries.json5)
    case .requirements:
      return EditorGrammar(language: Language(tree_sitter_requirements()), queryText: HighlightQueries.requirements)
    case .gomod:
      return EditorGrammar(language: Language(tree_sitter_gomod()), queryText: HighlightQueries.gomod)
    case .gosum:
      return EditorGrammar(language: Language(tree_sitter_gosum()), queryText: HighlightQueries.gosum)
    case .cmake:
      return EditorGrammar(language: Language(tree_sitter_cmake()), queryText: HighlightQueries.cmake)
    case .just:
      return EditorGrammar(language: Language(tree_sitter_just()), queryText: HighlightQueries.just)
    case .diff:
      return EditorGrammar(language: Language(tree_sitter_diff()), queryText: HighlightQueries.diff)
    case .fish:
      return EditorGrammar(language: Language(tree_sitter_fish()), queryText: HighlightQueries.fish)
    case .powershell:
      return EditorGrammar(language: Language(tree_sitter_powershell()), queryText: HighlightQueries.powershell)
    case .zsh:
      return EditorGrammar(language: Language(tree_sitter_zsh()), queryText: HighlightQueries.zsh)
    }
  }
}
