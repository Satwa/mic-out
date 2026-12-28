import Foundation
import Testing

/// Reads the sources, because a text missing from the catalog shows up in English without any error.
struct TextTests {
  private struct Catalog: Decodable {
    struct Entry: Decodable { let localizations: [String: Localization]? }
    struct Localization: Decodable { let stringUnit: Unit }
    struct Unit: Decodable { let state, value: String }
    let strings: [String: Entry]
  }

  private static let folder = URL(filePath: #filePath).deletingLastPathComponent()
    .appending(path: "../../Sources/Screens").standardized

  private let catalog: Catalog
  private let sources: String

  init() throws {
    catalog = try JSONDecoder().decode(
      Catalog.self,
      from: Data(contentsOf: Self.folder.appending(path: "Localizable.xcstrings")))
    sources = try FileManager.default
      .contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil)
      .filter { $0.pathExtension == "swift" }
      .map { try String(contentsOf: $0, encoding: .utf8) }.joined()
  }

  /// "Volume of %@" in the catalog is "Volume of \(name)" in the code.
  private static func shape(_ text: some StringProtocol) -> String {
    String(text)
      .replacing(/%(\d\$)?(@|lld)/, with: "•")
      .replacing(/\\\([^)]*\)/, with: "•")
  }

  @Test func everyTextIsInFrench() {
    for (key, entry) in catalog.strings {
      let french = entry.localizations?["fr"]?.stringUnit
      #expect(french?.state == "translated" && french?.value.isEmpty == false, "\(key)")
    }
  }

  @Test func theCatalogHasTheTextsOfTheCode() {
    let used = sources.matches(of: /ours: "([^"]*)"/).map { Self.shape($0.1) }
    #expect(Set(used) == Set(catalog.strings.keys.map(Self.shape)))
  }

  /// Those would only exist in English.
  @Test func noTextAvoidsTheCatalog() {
    #expect(!sources.contains(/(Text|Button|Toggle|Label|Picker|Slider|Recorder)\("/))
  }

  @Test func frenchTypography() {
    for (key, entry) in catalog.strings {
      let french = entry.localizations?["fr"]?.stringUnit.value ?? ""
      #expect(!french.contains(/'| [:;!?»]|« |[^\s][:;!?]/), "\(key)")
    }
  }
}
