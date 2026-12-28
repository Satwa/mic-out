import AppKit
import Core
import Fakes
import Testing

@testable import Screens

/// Uses the panel and the settings as VoiceOver does.
@MainActor
@Suite(.serialized)
struct PanelViewTests {
  private final class Sent { var actions: [PanelAction] = [] }

  private let sent = Sent()

  private func panel(_ name: String, language: String = "en") throws -> Offscreen {
    let scene = try #require(PanelScene.all.first { $0.name == name })
    return Offscreen(
      PanelView(state: scene.state) { [sent] in sent.actions.append($0) }, language: language)
  }

  @Test(arguments: [
    ("live", "Mute all, ⌃⌥⌘M", PanelAction.toggleKillSwitch),
    ("all-muted", "All muted. Bring them back", .toggleKillSwitch),
    ("not-asked", "Continue", .askForMicrophones),
    ("refused", "Open System Settings", .openPrivacySettings),
    ("live", "Settings…", .openSettings),
    ("live", "Quit", .quit),
  ])
  func buttons(scene: String, label: String, action: PanelAction) throws {
    try #require(panel(scene).element(.button, label)).press()
    #expect(sent.actions == [action])
  }

  @Test(arguments: ["live", "all-muted"])
  func switchesWorkEvenMuted(scene: String) throws {
    let panel = try panel(scene)
    try #require(panel.element(.checkBox, "USB handheld")).press()
    try #require(panel.element(.checkBox, "iPhone")).press()
    #expect(
      sent.actions == [.setOn(Microphone.usb.id, false), .setOn(Microphone.iPhone.id, true)])
  }

  @Test(arguments: ["live", "all-muted"])
  func volumesWorkEvenMuted(scene: String) throws {
    let slider = try #require(panel(scene).element(.slider, "Volume of USB handheld"))
    #expect(slider.spokenValue == "100%")
    slider.increment()
    guard case .setVolume(Microphone.usb.id, let volume) = sent.actions.first else {
      Issue.record("no volume sent: \(sent.actions)")
      return
    }
    #expect(volume > 0.5)
  }

  @Test func onlyMicrophonesThatAreOnShowTheirSettings() throws {
    let elements = try panel("live").elements
    let labels = elements.compactMap(\.label)
    #expect(labels.contains("Output of USB handheld"))
    #expect(!labels.contains("Volume of iPhone"))
    #expect(!labels.contains("Output of iPhone"))
  }

  @Test func theMeterIsEmptyWhenMuted() throws {
    let live = try panel("live").elements.first { $0.label == "Level" }
    let muted = try panel("all-muted").elements.first { $0.label == "Level" }
    #expect(live?.spokenValue == "72%")
    #expect(muted?.spokenValue == "0%")
  }

  @Test(arguments: PanelScene.all, ["en", "fr"])
  func everyControlHasAName(_ scene: PanelScene, in language: String) throws {
    let controls: [NSAccessibility.Role] = [
      .button, .checkBox, .slider, .popUpButton, .levelIndicator,
    ]
    for element in try panel(scene.name, language: language).elements
    where controls.map(\.rawValue).contains(element.role) {
      #expect(element.label?.isEmpty == false, "\(element.role ?? "")")
    }
  }

  @Test(arguments: [
    ("live", "System output: MacBook Pro Speakers"),
    ("no-microphone", "No microphone"),
    ("may-howl", "May howl: it hears the speakers"),
    ("may-howl", "May howl: it can carry this Mac’s own sound"),
    ("late", "About 166 ms late on AirPods Pro"),
    ("bluetooth-quality", "Lowers Bluetooth sound quality, music included"),
    ("cannot-open", "Can’t open it. Try switching it off and on"),
    ("unplugged", "Unplugged. Comes back on when you plug it in"),
    ("unplugged", "Unplugged"),
    ("output-unplugged", "Silent until Studio Monitors is back"),
    ("output-unplugged", "Studio Monitors (unplugged)"),
    ("no-output", "Silent: this Mac has no sound output"),
    ("all-muted", "Muted"),
  ])
  func says(scene: String, text: String) throws {
    #expect(try panel(scene).elements.contains { $0.spokenValue == text })
  }

  @Test func opensAtLoginFromTheSettings() throws {
    let settings = Offscreen(
      SettingsView(state: PanelState(), version: "1.2.3") { [sent] in sent.actions.append($0) })
    let elements = settings.elements
    #expect(elements.contains { $0.spokenValue == "1.2.3" })
    #expect(elements.contains { $0.role == "AXTextField" && $0.label == "Kill switch" })
    try #require(elements.first { $0.role == "AXCheckBox" }).press()
    #expect(sent.actions == [.setOpensAtLogin(true)])
  }
}
