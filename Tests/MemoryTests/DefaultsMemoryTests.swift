import Core
import Fakes
import Foundation
import Testing

@testable import Memory

/// Each test has its own settings, deleted afterwards. A new `DefaultsMemory` on them is a new launch.
final class DefaultsMemoryTests {
  /// In a temporary folder, because macOS leaves an empty file in the user's preferences for each suite removed there.
  private let folder = URL.temporaryDirectory.appending(path: "MemoryTests-\(UUID().uuidString)")
  private let defaults: UserDefaults

  init() throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defaults = try #require(UserDefaults(suiteName: folder.appending(path: "settings").path))
  }

  deinit {
    defaults.removePersistentDomain(forName: folder.appending(path: "settings").path)
    try? FileManager.default.removeItem(at: folder)
  }

  private func launch() -> DefaultsMemory { DefaultsMemory(defaults: defaults) }

  /// Another microphone of the same model as `.usb`, or the same one in another port.
  private func usb(_ id: String) -> Microphone {
    Microphone(id: id, name: Microphone.usb.name, kind: .usb)
  }

  private func speaker(_ id: String) -> Output { Output(id: id, name: "Speaker", kind: .usb) }

  private func choice(_ output: Output) -> OutputChoice {
    .device(id: output.id, name: output.name)
  }

  // MARK: Order and choices

  @Test func aNewMicrophoneIsOffAtItsOwnLevelOnTheSystemOutputAndLast() {
    let current = [Channel(.mac, isOn: true, volume: 0.8)]
    let channels = launch().channels(for: Devices(microphones: [.usb, .mac]), current: current)
    #expect(channels == current + [Channel(.usb, isOn: false, volume: 0.5, output: .system)])
  }

  @Test func theFirstLaunchPutsWhatWasPluggedInFirstWhateverTheOrderOfMacOS() {
    let line = Microphone(id: "line", name: "Line In", kind: .other)
    let expected: [Microphone] = [.usb, line, .airPods, .iPhone, .mac, .loopback]
    for microphones in [expected, expected.reversed()] {
      defaults.removeObject(forKey: DefaultsMemory.key)
      let channels = launch().channels(for: Devices(microphones: microphones), current: [])
      #expect(channels.map(\.microphone) == expected)
    }
  }

  @Test func choicesAndOrderComeBackAtTheNextLaunch() {
    let devices = Devices(microphones: [.usb, .mac, .iPhone], outputs: [.airPods])
    let channels = [
      Channel(.mac, isOn: true, volume: 0.2, output: choice(.airPods)), Channel(.iPhone),
      Channel(.usb, volume: 0.9),
    ]
    launch().save(channels)
    #expect(launch().channels(for: devices, current: []) == channels)
  }

  @Test func anUnpluggedMicrophoneKeepsItsPlaceAndComesBack() {
    let memory = launch()
    let current = [Channel(.usb, isOn: true, volume: 0.7), Channel(.mac)]
    let unplugged = memory.channels(for: Devices(microphones: [.mac]), current: current)
    #expect(
      unplugged == [Channel(.usb, isConnected: false, isOn: true, volume: 0.7), Channel(.mac)])
    let back = memory.channels(for: Devices(microphones: [.mac, .usb]), current: unplugged)
    #expect(back == current)
  }

  @Test func aMicrophoneMissingAtLaunchIsHiddenButNotForgotten() {
    launch().save([Channel(.usb, isOn: true, volume: 0.7), Channel(.mac)])
    let memory = launch()
    var channels = memory.channels(for: Devices(microphones: [.mac]), current: [])
    #expect(channels == [Channel(.mac)])
    channels[0].volume = 0.1
    memory.save(channels)
    let both = Devices(microphones: [.usb, .mac])
    let expected = [Channel(.mac, volume: 0.1), Channel(.usb, isOn: true, volume: 0.7)]
    #expect(memory.channels(for: both, current: channels) == expected)
    #expect(launch().channels(for: both, current: []) == expected)
  }

  // MARK: Another port

  @Test func aMicrophoneInAnotherPortTakesItsPlaceBack() {
    let memory = launch()
    let current = [Channel(.usb, isOn: true, volume: 0.7), Channel(.mac)]
    let expected = [Channel(usb("usb-2"), isOn: true, volume: 0.7), Channel(.mac)]
    let devices = Devices(microphones: [.mac, usb("usb-2")])
    #expect(memory.channels(for: devices, current: current) == expected)
    #expect(launch().channels(for: devices, current: []) == expected)
  }

  @Test func aMicrophoneMovedBetweenLaunchesIsRecognisedEachTime() {
    launch().save([Channel(.usb, isOn: true, volume: 0.7)])
    for id in ["usb-2", "usb-3", "usb-1"] {
      let channels = launch().channels(for: Devices(microphones: [usb(id)]), current: [])
      #expect(channels == [Channel(usb(id), isOn: true, volume: 0.7)])
    }
  }

  @Test func aNamesakeOfAnotherKindIsAnotherMicrophone() {
    launch().save([Channel(.usb, isOn: true)])
    let other = Microphone(id: "other", name: Microphone.usb.name, kind: .bluetooth)
    #expect(launch().channels(for: Devices(microphones: [other]), current: []) == [Channel(other)])
  }

  @Test func neverGuessesWhichOfTwoTwinsMoved() {
    let twins = [Channel(usb("a"), isOn: true, volume: 0.1), Channel(usb("b"), volume: 0.9)]
    let devices = Devices(microphones: [usb("c")])
    let open = launch().channels(for: devices, current: twins)
    #expect(open.map(\.id) == ["a", "b", "c"])
    #expect(open.map(\.isConnected) == [false, false, true])
    #expect(open.last?.isOn == false)

    defaults.removeObject(forKey: DefaultsMemory.key)
    launch().save(twins)
    #expect(launch().channels(for: devices, current: []) == [Channel(usb("c"))])
  }

  @Test func neverGuessesBetweenTwoNewTwins() {
    launch().save([Channel(.usb, isOn: true, volume: 0.7)])
    let channels = launch().channels(
      for: Devices(microphones: [usb("b"), usb("a")]), current: [])
    #expect(channels.map(\.id) == ["a", "b"])
    #expect(channels.allSatisfy { !$0.isOn && $0.volume == 0.5 })
  }

  // MARK: Twins

  @Test func twinsKeepTheirOwnChoicesAndNumbers() {
    let devices = Devices(microphones: [usb("a"), usb("b")])
    let memory = launch()
    var channels = memory.channels(for: devices, current: [])
    #expect(channels.map(\.microphone.name) == ["USB handheld 1", "USB handheld 2"])
    channels[1].volume = 0.9
    memory.save(channels)
    #expect(launch().channels(for: devices, current: []) == channels)
    let unplugged = memory.channels(for: Devices(microphones: [usb("b")]), current: channels)
    #expect(unplugged.map(\.microphone.name) == ["USB handheld 1", "USB handheld 2"])
  }

  @Test func aNumberedTwinIsStillRecognisedInAnotherPort() {
    let memory = launch()
    var channels = memory.channels(
      for: Devices(microphones: [usb("a"), usb("b")]), current: [])
    channels[1].volume = 0.9
    memory.save(channels)
    let moved = Devices(microphones: [usb("a"), usb("c")])
    for channels in [
      launch().channels(for: moved, current: []), memory.channels(for: moved, current: channels),
    ] {
      #expect(channels.map(\.id) == ["a", "c"])
      #expect(channels.map(\.volume) == [0.5, 0.9])
      #expect(channels.map(\.microphone.name) == ["USB handheld 1", "USB handheld 2"])
    }
  }

  // MARK: Outputs

  @Test func anUnpluggedOutputStaysChosenAndIsRecognisedInAnotherPort() {
    let memory = launch()
    let current = [Channel(.usb, output: choice(speaker("a"))), Channel(.mac)]
    func devices(_ outputs: Output...) -> Devices {
      Devices(microphones: [.usb, .mac], outputs: [.macSpeakers] + outputs)
    }
    let unplugged = memory.channels(for: devices(), current: current)
    #expect(unplugged == current)
    for id in ["b", "a"] {
      let moved = memory.channels(for: devices(speaker(id)), current: unplugged)
      #expect(moved.map(\.output) == [choice(speaker(id)), .system])
    }
  }

  @Test func anOutputAlsoMovesForTheMicrophonesThatAreNotThere() {
    let onSpeaker = [Channel(.usb, output: choice(speaker("a"))), Channel(.mac)]
    launch().save(onSpeaker)
    _ = launch().channels(
      for: Devices(microphones: [.mac], outputs: [speaker("b")]), current: [])
    let channels = launch().channels(
      for: Devices(microphones: [.usb], outputs: [speaker("b")]), current: [])
    #expect(channels.map(\.output) == [choice(speaker("b"))])
  }

  @Test func theTwinOfAnUnpluggedOutputDoesNotTakeOver() {
    let memory = launch()
    let current = [Channel(.usb, output: choice(speaker("a")))]
    let both = Devices(microphones: [.usb], outputs: [speaker("a"), speaker("b")])
    let one = Devices(microphones: [.usb], outputs: [speaker("b")])
    #expect(memory.channels(for: both, current: current) == current)
    #expect(memory.channels(for: one, current: current) == current)
    #expect(launch().channels(for: one, current: []) == current)
  }

  @Test func neverGuessesBetweenTwoOutputs() {
    let current = [Channel(.usb, output: choice(speaker("a")))]
    let devices = Devices(microphones: [.usb], outputs: [speaker("b"), speaker("c")])
    #expect(launch().channels(for: devices, current: current) == current)
  }

  // MARK: What is saved

  @Test func unreadableDataMeansStartingFresh() {
    for junk: Any in [Data("junk".utf8), Data("{}".utf8), "text"] {
      defaults.set(junk, forKey: DefaultsMemory.key)
      let memory = launch()
      #expect(memory.channels(for: Devices(microphones: [.usb]), current: []) == [Channel(.usb)])
      memory.save([Channel(.usb, volume: 0.7)])
      let channels = launch().channels(for: Devices(microphones: [.usb]), current: [])
      #expect(channels == [Channel(.usb, volume: 0.7)])
    }
  }

  /// Renaming anything in what is saved, or a case of `Microphone.Kind`, would forget everybody's choices.
  @Test func readsWhatTheFirstVersionSaved() {
    let saved = """
      {"microphones": [{"id": "old", "name": "USB handheld", "kind": "usb", "isOn": true, "volume": 0.7,
        "output": {"device": {"id": "airpods:output", "name": "AirPods Pro"}}},
        {"id": "mac", "name": "MacBook Pro Microphone", "kind": "builtIn", "isOn": false, "volume": 0.5,
        "output": {"system": {}}}],
        "outputs": [{"id": "airpods:output", "name": "AirPods Pro"}]}
      """
    defaults.set(Data(saved.utf8), forKey: DefaultsMemory.key)
    let channels = launch().channels(for: Devices(microphones: [.mac, .usb]), current: [])
    #expect(
      channels == [Channel(.usb, isOn: true, volume: 0.7, output: choice(.airPods)), Channel(.mac)])
  }

  @Test func writesNothingWhenNothingChanged() {
    let memory = launch()
    let devices = Devices(microphones: [.usb, .mac], outputs: [.macSpeakers, .airPods])
    var channels = memory.channels(for: devices, current: [])
    memory.save(channels)
    defaults.removeObject(forKey: DefaultsMemory.key)

    memory.save(channels)
    var shuffled = devices
    shuffled.microphones.reverse()
    shuffled.outputs.reverse()
    #expect(memory.channels(for: shuffled, current: channels) == channels)
    #expect(defaults.object(forKey: DefaultsMemory.key) == nil)

    channels[0].volume = 0.6
    memory.save(channels)
    #expect(defaults.object(forKey: DefaultsMemory.key) != nil)
  }

  @Test func forgetsTheOnesUnpluggedForLongest() throws {
    let memory = launch()
    let devices = (0...Remembered.unpluggedLimit + 1).map { index in
      Devices(
        microphones: [Microphone(id: "\(index)", name: "Microphone \(index)", kind: .usb)],
        outputs: [Output(id: "\(index)", name: "Output \(index)", kind: .usb)])
    }
    for devices in devices {
      var channels = memory.channels(for: devices, current: [])
      channels[0].isOn = true
      memory.save(channels)
    }
    #expect(launch().channels(for: devices[1], current: []).map(\.isOn) == [true])
    #expect(launch().channels(for: devices[0], current: []).map(\.isOn) == [false])

    let data = try #require(defaults.data(forKey: DefaultsMemory.key))
    let saved = try JSONDecoder().decode([String: [Entry]].self, from: data)
    #expect(saved["outputs"]?.count == Remembered.unpluggedLimit + 1)
  }

  private struct Entry: Decodable { let id: String }
}
