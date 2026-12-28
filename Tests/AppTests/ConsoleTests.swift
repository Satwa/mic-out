import AppKit
import Core
import Fakes
import Observation
import Synchronization
import Testing

@testable import App

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct ConsoleTests {
  private final class FakeLogin: LoginItem {
    private let state = Mutex(false)
    private let isAllowed: Bool
    init(isAllowed: Bool = true) { self.isAllowed = isAllowed }
    var isOn: Bool { state.withLock { $0 } }
    func set(_ isOn: Bool) { if isAllowed { state.withLock { $0 = isOn } } }
  }

  private final class Performed { var actions: [PanelAction] = [] }

  private let devices = FakeDeviceList()
  private let player = FakePlayer()
  private let memory = FakeMemory()
  private let performed = Performed()

  private func console(
    _ permission: FakePermission = FakePermission(), login: FakeLogin = FakeLogin(),
    player: FakePlayer? = nil
  ) async -> Console {
    let console = Console(
      permission: permission, devices: devices, player: player ?? self.player, memory: memory,
      login: login
    ) { [performed] in performed.actions.append($0) }
    await until(console) { !$0.mixer.channels.isEmpty }
    return console
  }

  /// The devices and the player answer in their own time.
  private func until(_ console: Console, _ isTrue: @escaping (PanelState) -> Bool) async {
    for await state in Observations({ console.state }) where isTrue(state) { return }
  }

  private let usb = Playback(
    microphone: Microphone.usb.id, output: Output.macSpeakers.id, gain: 1)

  @Test func opensSilentEvenWithAMicrophoneLeftOn() async {
    memory.save([Channel(.usb, isOn: true)])
    let console = await console()
    #expect(console.state.mixer[Microphone.usb.id]?.isOn == true)
    #expect(player.played.isEmpty)
    console.send(.toggleKillSwitch)
    #expect(player.played == [[usb]])
  }

  @Test func theKillSwitchSilencesAndBringsBackTheSame() async {
    let console = await console()
    console.send(.setOn(Microphone.usb.id, true))
    console.send(.toggleKillSwitch)
    console.send(.toggleKillSwitch)
    console.send(.toggleKillSwitch)
    #expect(player.played == [[usb], [], [usb]])
  }

  @Test func changesAreHeardAndRemembered() async {
    let console = await console()
    console.send(.toggleKillSwitch)
    console.send(.setOn(Microphone.usb.id, true))
    console.send(.setVolume(Microphone.usb.id, 1))
    let airPods = OutputChoice.device(id: Output.airPods.id, name: Output.airPods.name)
    console.send(.setOutput(Microphone.usb.id, airPods))
    #expect(
      player.played.last == [
        Playback(microphone: Microphone.usb.id, output: Output.airPods.id, gain: 4)
      ])
    #expect(memory.saved.first == Channel(.usb, isOn: true, volume: 1, output: airPods))
  }

  @Test func followsTheSystemOutputAndUnplugging() async {
    let console = await console()
    console.send(.toggleKillSwitch)
    console.send(.setOn(Microphone.usb.id, true))
    var changed = Devices.sample
    changed.systemOutput = Output.airPods.id
    devices.change(to: changed)
    await until(console) { $0.mixer.systemOutput == Output.airPods.id }
    #expect(player.played.last?.map(\.output) == [Output.airPods.id])

    changed.microphones.removeAll { $0 == .usb }
    devices.change(to: changed)
    await until(console) { $0.mixer[Microphone.usb.id]?.isConnected == false }
    #expect(player.played.last == [])
  }

  @Test func asksTheSameThingOnlyOnce() async {
    let console = await console()
    console.send(.toggleKillSwitch)
    console.send(.setOn(Microphone.usb.id, true))
    console.send(.setVolume(Microphone.mac.id, 0.1))
    console.refresh()
    #expect(player.played == [[usb]])
  }

  @Test func opensNothingWithoutPermission() async {
    memory.save([Channel(.usb, isOn: true)])
    let console = await console(FakePermission(.notAsked))
    console.send(.toggleKillSwitch)
    #expect(console.state.menuBar != .live)
    console.send(.askForMicrophones)
    await until(console) { $0.access == .allowed }
    #expect(console.state.mixer.isKilled)
    #expect(player.played.isEmpty)
    console.send(.toggleKillSwitch)
    #expect(player.played == [[usb]])
  }

  @Test func staysSilentWhenPermissionComesBack() async {
    let permission = FakePermission()
    let console = await console(permission)
    console.send(.setOn(Microphone.usb.id, true))
    console.send(.toggleKillSwitch)
    permission.change(to: .refused)
    console.refresh()
    #expect(console.state.access == .refused)
    permission.change(to: .allowed)
    console.refresh()
    #expect(console.state.access == .allowed)
    #expect(player.played == [[usb], []])
  }

  @Test func showsWhatThePlayerSays() async {
    let console = await console()
    player.report([Microphone.usb.id: PlaybackState.failed])
    await until(console) { $0.playback == [Microphone.usb.id: .failed] }
    player.report([Microphone.usb.id: Float(0.4)])
    await until(console) { $0.levels == [Microphone.usb.id: 0.4] }
  }

  @Test func tellsWhetherItReallyOpensAtLogin() async {
    let allowed = await console()
    allowed.send(.setOpensAtLogin(true))
    #expect(allowed.state.opensAtLogin)
  }

  @Test func theLoginSwitchStaysOffWhenMacOSRefuses() async {
    let refused = await console(login: FakeLogin(isAllowed: false))
    refused.send(.setOpensAtLogin(true))
    #expect(!refused.state.opensAtLogin)
  }

  @Test func closingSilencesEverything() async {
    let console = await console()
    console.send(.setOn(Microphone.usb.id, true))
    console.send(.toggleKillSwitch)
    await console.close(within: .seconds(30))
    #expect(player.played == [[usb], []])
    #expect(player.settledOn == [[]])
  }

  @Test func aStuckDeviceDoesNotKeepTheAppOpen() async {
    let stuck = FakePlayer(isStuck: true)
    let console = await console(player: stuck)
    await console.close(within: .milliseconds(10))
    #expect(stuck.settledOn == [[]])
  }

  @Test func leavesWindowsAndQuittingToTheApp() async {
    let console = await console()
    for action in [PanelAction.openSettings, .openPrivacySettings, .quit] { console.send(action) }
    #expect(performed.actions == [.openSettings, .openPrivacySettings, .quit])
  }

  @Test(
    arguments: [
      (NSEvent.EventType.leftMouseDown, NSEvent.ModifierFlags.option, true),
      (.rightMouseDown, [.option, .shift], true),
      (.leftMouseDown, [], false),
      (.leftMouseDown, .command, false),
      (.leftMouseUp, .option, false),
    ] as [(NSEvent.EventType, NSEvent.ModifierFlags, Bool)])
  func onlyAnOptionClickIsTheKillSwitch(
    type: NSEvent.EventType, modifiers: NSEvent.ModifierFlags, isKillSwitch: Bool
  ) {
    let event = NSEvent.mouseEvent(
      with: type, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0,
      context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
    #expect(StatusItem.isKillSwitch(event) == isKillSwitch)
  }

  @Test func theMenuIsInFrenchToo() throws {
    let french = try #require(Bundle.module.path(forResource: "fr", ofType: "lproj"))
    let menu = MicOutApp.shortcutsMenu(texts: try #require(Bundle(path: french)))
    #expect(menu.items.first?.submenu?.items.map(\.title) == ["Fermer", "Quitter"])
  }
}
