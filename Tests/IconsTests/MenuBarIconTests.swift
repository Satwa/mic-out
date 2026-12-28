import AppKit
import Core
import Testing

@testable import Icons

@MainActor
struct MenuBarIconTests {
  @Test(arguments: MenuBarState.allCases)
  func `is a template of the size of the menu bar`(state: MenuBarState) {
    let image = MenuBarIcon.image(for: state)
    #expect(image.isTemplate)
    #expect(image.size == MenuBarIcon.size)
    #expect(image.size.height <= 18)
  }

  @Test(arguments: MenuBarState.allCases, [1, 2])
  func `leaves a mark without filling its frame`(state: MenuBarState, scale: Int) {
    #expect((0.1...0.6).contains(Drawing(state, scale: scale).coverage))
  }

  @Test(arguments: [1, 2])
  func `states differ by shape`(scale: Int) {
    let states = MenuBarState.allCases.map { Drawing($0, scale: scale) }
    for (index, one) in states.enumerated() {
      for other in states[(index + 1)...] {
        #expect(one.difference(from: other) > 0.04)
      }
    }
  }

  @Test func `the slash of the muted state has a gap around it`() {
    let muted = Drawing(.muted, scale: 2)
    let live = Drawing(.live, scale: 2)
    // The slash crosses the middle of the microphone at 8, where the body is solid without it.
    for beside in [6.3, 9.7] {
      #expect(live.alpha(x: 11, y: beside) > 0.9)
      #expect(muted.alpha(x: 11, y: beside) < 0.1)
    }
    #expect(muted.alpha(x: 11, y: 8) > 0.9)
  }

  @Test(arguments: MenuBarState.allCases)
  func `speaks English and French`(state: MenuBarState) throws {
    let english = try #require(
      MenuBarIcon.image(for: state, languages: ["en"]).accessibilityDescription)
    let french = try #require(
      MenuBarIcon.image(for: state, languages: ["fr-CA", "en"]).accessibilityDescription)
    #expect(english != french)
    #expect(MenuBarIcon.image(for: state, languages: ["de"]).accessibilityDescription == english)
  }

  @Test func `each state is described with its own words`() {
    let words = MenuBarState.allCases.map {
      MenuBarIcon.image(for: $0, languages: ["en"]).accessibilityDescription
    }
    #expect(Set(words).count == words.count)
  }
}
