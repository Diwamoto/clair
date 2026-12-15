import XCTest

@testable import ClairWorkspace

final class MateTests: XCTestCase {
  private func card(_ name: String, _ state: TodoBoardCard.State, project: String? = "clair", doneAt: Date? = nil) -> TodoBoardCard {
    TodoBoardCard(todo: ClairTodo(path: "/t/\(name).md", title: name), project: project, pane: nil, state: state, doneAt: doneAt)
  }

  func testNameAndFace() {
    // The canvas's names (gen6 MATE): the Project name's hash into the same list.
    XCTAssertEqual(["clair", "house", "life", "work", "homelab"].map { Mate.name($0) }, ["Sage", "Nova", "Nell", "Otto", "Fig"])
    XCTAssertEqual(Mate.name(nil), "Mate")
    XCTAssertEqual(Mate.name("none"), "Mate")
    // Same FNV-1a as the design system's nameHash (bundle.src.js): "Clair Mate" etc.
    XCTAssertEqual(Mate.hash(""), 2166136261)
    XCTAssertEqual(Mate.hash("a"), 0xe40c292c)
    XCTAssertEqual(Mate.hash("Clair Mate"), 565090343)  // node: nameHash("Clair Mate")
    // The canvas hashes the Project name: clair round-6 faces.
    XCTAssertEqual(Mate.eyeShape("clair"), 2)
    XCTAssertEqual(Mate.eyeShape("house"), 0)
    XCTAssertEqual(Mate.fallbackColor("homelab"), "red")
    XCTAssertEqual(Mate.face(.unreported), .fail)
    XCTAssertEqual(Mate.face(.blocked), .ask)
  }

  func testSections() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let cards = [card("ask", .blocked), card("stop", .unreported), card("run", .running), card("inbox", .idle),
                 card("today", .done, doneAt: now.addingTimeInterval(-60)), card("old", .done, doneAt: now.addingTimeInterval(-3 * 86400))]
    let cal = Calendar(identifier: .gregorian)
    func titles(_ tab: Mate.Tab) -> [[String]] { Mate.sections(tab, cards: cards, now: now, calendar: cal).map { [$0.title] + $0.cards.map(\.todo.title) } }
    XCTAssertEqual(titles(.forYou), [["", "ask", "stop"], ["今日の完了", "today"]])
    XCTAssertEqual(titles(.done), [["", "today"], ["もっと前", "old"], ["進めています", "run"]])
    XCTAssertEqual(titles(.all), [["", "ask", "stop", "run", "inbox", "today", "old"]])
  }

  func testTotalsAndPicks() {
    let t = Mate.totals([card("a", .running), card("b", .running), card("c", .blocked), card("d", .failed, project: "life")])
    XCTAssertEqual(t["clair"]?.working, 2)
    XCTAssertEqual(t["clair"]?.waiting, 1)
    XCTAssertEqual(t["life"]?.waiting, 1)
    XCTAssertEqual(Mate.picks(projects: ["life", "clair", "house"], open: "clair", query: ""), ["clair", "life", "house"])
    XCTAssertEqual(Mate.picks(projects: ["life", "clair", "house"], open: "clair", query: "ho"), ["house"])
    XCTAssertEqual(Mate.picks(projects: ["life", "clair", "house"], open: nil, query: "sag"), ["clair"])  // by the Mate's name too
    XCTAssertEqual(Mate.picks(projects: ["life"], open: "gone", query: ""), ["life"])
  }

  func testFilter() {
    let cards = [card("タブを並べ替え", .done), card("日報", .done, project: "life"), card("タブ列の幅", .running, project: "life")]
    func titles(_ p: String?, _ q: String) -> [String] { Mate.filter(cards, project: p, query: q).map(\.todo.title) }
    XCTAssertEqual(titles("life", ""), ["日報", "タブ列の幅"])
    XCTAssertEqual(titles(nil, "タブ"), ["タブを並べ替え", "タブ列の幅"])
    XCTAssertEqual(titles(nil, "life タブ"), ["タブ列の幅"])  // Project name and title together
    XCTAssertEqual(titles(nil, "sage"), ["タブを並べ替え"])  // the Mate's name: clair's Sage
    XCTAssertEqual(titles("clair", "日報"), [])
  }

  func testVisibleAndKeys() {
    func c(_ name: String, mate: Bool, archived: Bool = false) -> TodoBoardCard {
      var t = ClairTodo(path: "/t/\(name).md", title: name); t.mate = mate; t.archived = archived
      return TodoBoardCard(todo: t, project: "clair", pane: nil, state: .done)
    }
    let cards = [c("todo", mate: false), c("req", mate: true), c("put away", mate: true, archived: true)]
    XCTAssertEqual(Mate.visible(cards, query: "").map(\.todo.title), ["req"])  // a plain TODO is never a Mate's
    XCTAssertEqual(Mate.visible(cards, query: " ").map(\.todo.title), ["req"])
    XCTAssertEqual(Mate.visible(cards, query: "put").map(\.todo.title), ["req", "put away"])  // a search finds archived ones
    // The keys survive a save; a plain TODO's file gets neither.
    var t = ClairTodo(path: "/t/a.md", title: "a"); t.mate = true; t.archived = true
    let text = t.render(onto: "")
    XCTAssertTrue(text.contains("mate: true\narchived: true"))
    let back = ClairTodo.parse(path: t.path, text: text)
    XCTAssertTrue(back.mate && back.archived)
    XCTAssertFalse(ClairTodo(path: "/t/b.md", title: "b").render(onto: "").contains("mate"))
  }

  func testTitle() {
    XCTAssertEqual(Mate.title("直して\n詳しくは…"), "直して")
    XCTAssertEqual(Mate.title(String(repeating: "あ", count: 70)).count, 60)
  }
}
