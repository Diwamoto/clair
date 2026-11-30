@testable import ClairDesignSystem
import XCTest

final class FileIconTests: XCTestCase {
  private func symbol(_ path: String) -> String { FileIcon.forPath(path).symbol }

  func testExtensionsAreCaseInsensitiveAndUseTheLastPathComponent() {
    XCTAssertEqual(symbol("cmd/main.go"), "go")
    XCTAssertEqual(symbol("App/View.SWIFT"), "swift")
    XCTAssertEqual(symbol("src.v2/readme.md"), "markdown")
  }

  func testCompoundExtensionWinsOverItsTail() {
    XCTAssertEqual(FileIcon.forPath("types/index.d.ts"), FileIcon.forPath("x.d.ts"))
    XCTAssertEqual(symbol("a.test.tsx"), "typescript")
    XCTAssertEqual(symbol("index.ts"), "typescript")
  }

  func testKnownFileNames() {
    XCTAssertEqual(symbol("Makefile"), "hammer")
    XCTAssertEqual(symbol("docker/Dockerfile"), "docker")
    XCTAssertEqual(symbol("Dockerfile.dev"), "docker")
    XCTAssertEqual(symbol("go.mod"), "go")
    XCTAssertEqual(symbol("web/package.json"), "npm")
    XCTAssertEqual(symbol(".gitignore"), "git")
  }

  func testUnknownFallsBackToGeneric() {
    XCTAssertEqual(FileIcon.forPath("LICENSE"), .generic)
    XCTAssertEqual(FileIcon.forPath("a.tar.gz"), .generic)
    XCTAssertEqual(FileIcon.forPath(""), .generic)
  }

  func testEveryLogoInTheTableHasAPath() {
    for p in ["a.go", "a.swift", "a.ts", "a.js", "a.py", "a.rs", "a.md", "a.json", "a.yml", "a.toml",
              "a.html", "a.css", "a.sh", "Dockerfile", ".gitignore", "package.json",
              "a.rb", "a.java", "a.php", "a.tf", "a.c", "a.cpp", "a.cs", "a.kt", "a.dart", "a.lua", "a.ex", "a.zig",
              "a.hs", "a.graphql", "a.vue", "a.svelte", "a.scala", "a.nix", "a.pl", "a.r", "a.zsh", "a.fish", "a.xml",
              "a.cmake", ".env", "requirements.txt"] {
      XCTAssertFalse(SimpleIcons.paths[symbol(p)]?.isEmpty ?? true, p)
    }
  }

  func testFolderIcons() {
    XCTAssertEqual(FileIcon.folder(open: true).symbol, "folder")
    XCTAssertEqual(FileIcon.folder(open: false).symbol, "folder.fill")
  }

  /// The status-bar language menu: every `EditorLanguageID` gets a real icon, not the generic page.
  func testEveryEditorLanguageHasAnIcon() {
    for id in ["swift", "go", "typescript", "javascript", "python", "json", "jsonc", "json5", "markdown", "rust", "ruby",
               "java", "kotlin", "scala", "php", "c", "cpp", "csharp", "dart", "lua", "elixir", "zig", "haskell", "perl",
               "r", "nix", "bash", "zsh", "sh", "fish", "powershell", "html", "xml", "vue", "svelte", "css", "graphql",
               "proto", "sql", "terraform", "yaml", "toml", "ini", "properties", "dotenv", "csv", "tsv", "dockerfile",
               "makefile", "cmake", "just", "nginx", "sshconfig", "gitignore", "gitattributes", "gitconfig",
               "requirements", "gomod", "gosum", "diff"] {
      XCTAssertNotEqual(FileIcon.forLanguage(id), .generic, id)
    }
    XCTAssertEqual(FileIcon.forLanguage("csv"), FileIcon.forPath("data.CSV"))
  }
}
