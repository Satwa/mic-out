import Foundation

/// The devices Mic Out makes to join a microphone and an output. macOS hides them from other apps but not from this
/// one, so their UID has to tell them apart from the user's.
enum PrivateDevice {
  private static let prefix = "app.satwa.micout.route."

  static func newUID() -> String { prefix + UUID().uuidString }
  static func isOurs(uid: String) -> Bool { uid.hasPrefix(prefix) }
}
