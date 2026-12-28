import AppKit

/// A control as VoiceOver finds it. SwiftUI's own don't adopt `NSAccessibilityProtocol`, they only answer to its
/// messages.
@MainActor
struct Element {
  let object: NSObject

  var role: String? { value("accessibilityRole") }
  var label: String? { value("accessibilityLabel") }
  /// What is read, such as "100%" for a slider or the words of a text.
  var spokenValue: String? {
    value("accessibilityValueDescription") ?? value("accessibilityValue")
  }
  var children: [Element] {
    (value("accessibilityChildren") as [NSObject]? ?? []).map(Element.init)
  }
  /// Itself and all it contains, but for scroll bars: they are the system's.
  var all: [Element] {
    role == NSAccessibility.Role.scrollBar.rawValue ? [] : [self] + children.flatMap(\.all)
  }

  func press() { perform("accessibilityPerformPress") }
  func increment() { perform("accessibilityPerformIncrement") }

  private func perform(_ action: String) { object.perform(NSSelectorFromString(action)) }

  private func value<Value>(_ key: String) -> Value? {
    object.responds(to: NSSelectorFromString(key)) ? object.value(forKey: key) as? Value : nil
  }
}

extension Offscreen {
  var elements: [Element] {
    // SwiftUI only describes its views once something like VoiceOver has asked.
    NSApplication.shared.perform(
      NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: true,
      with: "AXEnhancedUserInterface")
    settle()
    return Element(object: host).all
  }

  func element(_ role: NSAccessibility.Role, _ label: String) -> Element? {
    elements.first { $0.role == role.rawValue && $0.label == label }
  }
}
