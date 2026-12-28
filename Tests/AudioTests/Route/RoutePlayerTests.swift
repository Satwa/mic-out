import Core
import Foundation
import Synchronization
import Testing

@testable import Audio

@Suite(.timeLimit(.minutes(1))) struct RoutePlayerTests {
  private let hardware = FakeRouteHardware()
  private let clock = RouteTestClock()
  private let player: RoutePlayer

  init() {
    player = RoutePlayer(
      hardware: hardware, clock: clock, retryDelay: .seconds(1), levelInterval: .milliseconds(2))
  }

  private func playback(_ microphone: String, on output: String = "speakers", gain: Float = 1)
    -> Playback
  {
    Playback(microphone: microphone, output: output, gain: gain)
  }

  private func ends(_ microphone: String, _ output: String = "speakers") -> RouteEnds {
    RouteEnds(microphone: microphone, output: output)
  }

  private func wait(until isReached: () -> Bool) async throws {
    while !isReached() { try await Task.sleep(for: .milliseconds(1)) }
  }

  private func wait(for expected: [Microphone.ID: PlaybackState]) async {
    for await states in player.states where states == expected { return }
  }

  private let playing = PlaybackState.playing(delay: 0.02)

  // MARK: What plays

  @Test func playsEachMicrophoneOnItsOwnOutput() async {
    player.play([playback("a"), playback("b", on: "headphones")])
    await wait(for: ["a": playing, "b": playing])
    #expect(hardware.open == [ends("a"), ends("b", "headphones")])
  }

  @Test func theVolumeChangesWithoutOpeningAgain() async {
    player.play([playback("a", gain: 1)])
    await wait(for: ["a": playing])
    let controls = hardware.controls(of: "a")
    player.play([playback("a", gain: 0.25)])
    await player.settle()
    #expect(controls?.gain == 0.25)
    #expect(hardware.tried.count == 1)
  }

  @Test func oneMoreOrOneLessNeverTouchesTheOthers() async {
    player.play([playback("a")])
    await wait(for: ["a": playing])
    player.play([playback("a"), playback("b")])
    await wait(for: ["a": playing, "b": playing])
    player.play([playback("b")])
    await player.settle()
    #expect(hardware.opened == [ends("a"), ends("b")])
    #expect(hardware.open == [ends("b")])
  }

  @Test func anotherOutputOnlyReopensThatOne() async throws {
    player.play([playback("a"), playback("b")])
    await wait(for: ["a": playing, "b": playing])
    player.play([playback("a", on: "headphones", gain: 2), playback("b")])
    try await wait { hardware.open == [ends("a", "headphones"), ends("b")] }
    #expect(hardware.opened.count == 3)
    #expect(hardware.controls(of: "a")?.gain == 2)
    #expect(hardware.closedLoud.isEmpty)
  }

  // MARK: Kill switch

  @Test func theKillSwitchClosesEverythingAtTheSameTime() async {
    let all = ["a", "b", "c", "d"]
    player.play(all.map { playback($0) })
    await wait(for: Dictionary(uniqueKeysWithValues: all.map { ($0, playing) }))
    hardware.expectClosingTogether(4)
    player.play([])
    await player.settle()
    #expect(hardware.closedLoud.isEmpty)
    #expect(hardware.openCount == 0)
  }

  @Test func aStuckOpeningDelaysNeitherTheOthersNorTheirSilence() async throws {
    let gate = hardware.block("stuck")
    player.play([playback("stuck"), playback("a")])
    await wait(for: ["a": playing])
    try await wait { hardware.tried.count == 2 }

    let isSettled = Mutex(false)
    player.play([])
    async let settling: Void = {
      await player.settle()
      isSettled.withLock { $0 = true }
    }()
    try await wait { hardware.openCount == 0 }
    #expect(hardware.controls(of: "stuck")?.isSilenced == true)
    #expect(hardware.closedLoud.isEmpty)
    // Its microphone could still open.
    #expect(isSettled.withLock { !$0 })

    gate.signal()
    await settling
    #expect(hardware.opened.contains(ends("stuck")))
    #expect(hardware.openCount == 0)
    #expect(hardware.closedLoud.isEmpty)
  }

  @Test func settlingDoesNotWaitForWhatIsStillWanted() async throws {
    let gate = hardware.block("stuck")
    player.play([playback("stuck"), playback("a")])
    await wait(for: ["a": playing])
    player.play([playback("stuck")])
    await player.settle()
    #expect(hardware.openCount == 0)
    gate.signal()
    await wait(for: ["stuck": playing])
  }

  @Test func theKillSwitchWorksWhileAStuckOneIsStillClosing() async throws {
    let gate = hardware.block("stuck")
    player.play([playback("stuck"), playback("a")])
    await wait(for: ["a": playing])
    player.play([playback("a")])
    async let settling: Void = player.settle()
    player.play([])
    try await wait { hardware.openCount == 0 }
    gate.signal()
    await settling
    await player.settle()
    #expect(hardware.openCount == 0)
  }

  // MARK: Fast changes

  @Test(arguments: [true, false])
  func theLastOfManyFastCallsWins(isOnAtTheEnd: Bool) async throws {
    for round in 0..<201 {
      let isOn = round.isMultiple(of: 2) == isOnAtTheEnd
      player.play(isOn ? [playback("a", gain: Float(round)), playback("b")] : [])
    }
    await player.settle()
    if isOnAtTheEnd { await wait(for: ["a": playing, "b": playing]) }
    #expect(hardware.open == (isOnAtTheEnd ? [ends("a"), ends("b")] : []))
    #expect(hardware.openCount == (isOnAtTheEnd ? 2 : 0))
    #expect(hardware.controls(of: "a")?.gain ?? 0 == (isOnAtTheEnd ? 200 : 0))
    #expect(hardware.closedLoud.isEmpty)
  }

  @Test func turningAStuckOneOnAndOffOpensItOnlyOnceMore() async throws {
    let gate = hardware.block("a")
    player.play([playback("a")])
    try await wait { hardware.tried.count == 1 }
    for _ in 0..<10 {
      player.play([])
      player.play([playback("a", gain: 2)])
    }
    await player.settle()
    for _ in 0..<2 { gate.signal() }
    await wait(for: ["a": playing])
    #expect(hardware.tried.count == 2)
    #expect(hardware.openCount == 1)
    #expect(hardware.controls(of: "a")?.gain == 2)
    #expect(hardware.closedLoud.isEmpty)
  }

  /// The first one opens at last, once the microphone has been moved elsewhere.
  @Test func newsOfARouteThatWasReplacedIsIgnored() async throws {
    let old = hardware.block("a")
    player.play([playback("a")])
    try await wait { hardware.tried.count == 1 }
    let new = hardware.block("a")
    player.play([playback("a", on: "headphones")])
    try await wait { hardware.tried.count == 2 }
    old.signal()
    // The first waits for the old route to be closed, the second for its news to be read.
    await player.settle()
    await player.settle()
    #expect(hardware.opened == [ends("a")])
    #expect(await player.voices["a"]?.state == nil)
    new.signal()
    await wait(for: ["a": playing])
  }

  // MARK: Failures

  @Test func oneThatFailsIsTriedAgainWhileTheOthersPlay() async throws {
    hardware.fail("broken")
    player.play([playback("broken", gain: 1), playback("a")])
    await wait(for: ["broken": .failed, "a": playing])
    player.play([playback("broken", gain: 2), playback("a")])
    for tries in 1...4 {
      try await wait { clock.waits.first == .seconds(1) }
      #expect(hardware.tried.filter { $0 == ends("broken") }.count == tries)
      if tries == 4 { hardware.fail("broken", false) }
      clock.advance(by: .seconds(1))
      try await wait { hardware.tried.filter { $0 == ends("broken") }.count == tries + 1 }
    }
    await wait(for: ["broken": playing, "a": playing])
    #expect(hardware.controls(of: "broken")?.gain == 2)
    #expect(hardware.opened.filter { $0 == ends("a") }.count == 1)
  }

  @Test func turningOffAlsoStopsTrying() async throws {
    hardware.fail("broken")
    player.play([playback("broken")])
    try await wait { clock.waits == [.seconds(1)] }
    player.play([])
    await player.settle()
    #expect(clock.waits.isEmpty)
    #expect(hardware.tried.count == 1)
  }

  @Test func aLostDeviceOnlyReopensItsOwnRoute() async throws {
    player.play([playback("a", gain: 2), playback("b")])
    await wait(for: ["a": playing, "b": playing])
    hardware.lose("a")
    try await wait { hardware.opened.count == 3 }
    #expect(hardware.opened.last == ends("a"))
    #expect(hardware.controls(of: "a")?.gain == 2)
    #expect(hardware.openCount == 2)
    #expect(hardware.closedLoud.isEmpty)
  }

  @Test func aLostDeviceThatDoesNotComeBackFailsUntilItDoes() async throws {
    player.play([playback("a")])
    await wait(for: ["a": playing])
    hardware.fail("a")
    hardware.lose("a")
    await wait(for: ["a": .failed])
    #expect(hardware.openCount == 0)
    hardware.fail("a", false)
    try await wait { clock.waits == [.seconds(1)] }
    clock.advance(by: .seconds(1))
    await wait(for: ["a": playing])
  }

  /// Otherwise it would be tried again at once, and again.
  @Test func aLossNoticedDuringAFailureChangesNothing() async throws {
    hardware.fail("a")
    player.play([playback("a")])
    try await wait { hardware.tried.count > 0 }
    // Through the lane where it's noticed, the player, then the lane where it would open again.
    await hardware.finishWork(of: "a")
    await player.settle()
    await hardware.finishWork(of: "a")
    #expect(hardware.tried.count == 1)
  }

  /// Loses the route right after it has opened, and waits until the player has reacted.
  private func loseAgain(_ microphone: Microphone.ID, wait delay: Duration) async throws {
    hardware.lose(microphone)
    await wait(for: [microphone: .failed])
    try await wait { clock.waits == [delay] }
    await hardware.finishWork(of: microphone)
  }

  /// Loses the route as often as it can be opened again at once.
  private func loseQuickly(_ microphone: Microphone.ID) async throws {
    for _ in 0..<RoutePlayer.quickReopenings {
      let opened = hardware.opened.count
      hardware.lose(microphone)
      try await wait { hardware.opened.count == opened + 1 }
      await wait(for: [microphone: playing])
    }
  }

  /// Two rounds of on and off, and each of them changes the sample rate of the output.
  @Test func anotherMicrophoneCanBeSwitchedOnAndOffTwice() async throws {
    player.play([playback("a")])
    await wait(for: ["a": playing])
    for changes in 1...4 {
      hardware.lose("a")
      try await wait { hardware.opened.count == changes + 1 }
      await wait(for: ["a": playing])
    }
    #expect(hardware.openCount == 1)
  }

  @Test func oneThatKeepsBeingLostWaitsLongerEachTime() async throws {
    player.play([playback("a", gain: 2)])
    await wait(for: ["a": playing])
    try await loseQuickly("a")
    let steady = hardware.opened.count
    for (index, seconds) in [1, 2, 4, 8, 16, 30, 30].enumerated() {
      try await loseAgain("a", wait: .seconds(seconds))
      clock.advance(by: .seconds(seconds) - .milliseconds(1))
      #expect(clock.waits == [.milliseconds(1)])
      #expect(hardware.opened.count == steady + index)
      #expect(hardware.openCount == 0)
      clock.advance(by: .milliseconds(1))
      await wait(for: ["a": playing])
      #expect(hardware.opened.count == steady + index + 1)
    }
    #expect(hardware.controls(of: "a")?.gain == 2)
    #expect(hardware.closedLoud.isEmpty)
  }

  @Test func oneThatStayedOpenStartsAfresh() async throws {
    player.play([playback("a")])
    await wait(for: ["a": playing])
    try await loseQuickly("a")
    try await loseAgain("a", wait: .seconds(1))
    clock.advance(by: .seconds(1))
    await wait(for: ["a": playing])
    try await wait { clock.waits == [.seconds(10)] }
    clock.advance(by: .seconds(10))
    while await player.voices["a"]?.losses != 0 { try await Task.sleep(for: .milliseconds(1)) }

    // At once again, then with the shortest wait.
    try await loseQuickly("a")
    try await loseAgain("a", wait: .seconds(1))
  }

  @Test func turningOffEndsTheWaitOfALostOne() async throws {
    player.play([playback("a")])
    await wait(for: ["a": playing])
    try await loseQuickly("a")
    try await loseAgain("a", wait: .seconds(1))
    let opened = hardware.opened.count
    player.play([])
    await player.settle()
    #expect(clock.waits.isEmpty)
    #expect(hardware.opened.count == opened)
    #expect(hardware.openCount == 0)
  }

  // MARK: Reports

  @Test func onlyWantedMicrophonesHaveAState() async {
    player.play([playback("a"), playback("b")])
    await wait(for: ["a": playing, "b": playing])
    player.play([playback("b")])
    await wait(for: ["b": playing])
    player.play([])
    await wait(for: [:])
  }

  @Test func reportsTheLevelOfThoseThatPlay() async {
    hardware.fail("broken")
    player.play([playback("a"), playback("b"), playback("broken")])
    await wait(for: ["a": playing, "b": playing, "broken": .failed])
    let controls = hardware.controls(of: "a")
    controls?.record(peak: 0.75)
    for await levels in player.levels {
      #expect(Set(levels.keys).isSubset(of: ["a", "b"]))
      if levels == ["a": 0.75, "b": 0] { break }
      // Only the last report is kept for a late reader, so this one may have missed it.
      controls?.record(peak: 0.75)
    }
    for await levels in player.levels where levels == ["a": 0, "b": 0] { break }
  }

  @Test func theLastLevelsAreEmpty() async throws {
    player.play([playback("a")])
    await wait(for: ["a": playing])
    player.play([])
    let reports = Mutex<[[Microphone.ID: Float]]>([])
    let reader = Task { [player] in
      for await levels in player.levels { reports.withLock { $0.append(levels) } }
    }
    try await wait { reports.withLock { $0.last == [:] } }
    try await Task.sleep(for: .milliseconds(30))
    reader.cancel()
    // One from before the end can still be there for the reader, but none comes after.
    #expect(reports.withLock { $0.drop { !$0.isEmpty } } == [[:]])
  }

  @Test func lettingGoOfThePlayerClosesEverything() async throws {
    var player: RoutePlayer? = RoutePlayer(hardware: hardware)
    player?.play([playback("a"), playback("b")])
    try await wait { hardware.openCount == 2 }
    player = nil
    try await wait { hardware.openCount == 0 }
    #expect(hardware.closedLoud.isEmpty)
  }
}
