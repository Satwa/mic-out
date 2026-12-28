import CoreAudio
import Testing

@testable import Audio

struct VoiceRouteTests {
  private func devices(_ description: [String: Any]) throws -> [[String: Any]] {
    try #require(description[kAudioAggregateDeviceSubDeviceListKey] as? [[String: Any]])
  }

  /// macOS doesn't complain about a value of another type: it just leaves the clocks apart.
  @Test func theClockOfTheMicrophoneFollowsTheOutput() throws {
    let description = VoiceRoute.description(microphone: "mic", output: "speakers")
    #expect(description[kAudioAggregateDeviceMainSubDeviceKey] as? String == "speakers")
    let devices = try devices(description)
    #expect(devices.map { $0[kAudioSubDeviceUIDKey] as? String } == ["speakers", "mic"])
    let correction = try #require(devices[1][kAudioSubDeviceDriftCompensationKey]) as CFTypeRef
    #expect(CFGetTypeID(correction) == CFNumberGetTypeID())
    #expect(correction as? Int == 1)
  }

  @Test func aMicrophoneOfTheOutputIsNotJoinedTwice() throws {
    let description = VoiceRoute.description(microphone: nil, output: "headset")
    #expect(try devices(description).count == 1)
  }

  /// The list of devices leaves ours out by their UID.
  @Test func theDeviceIsPrivateAndKnownAsOurs() throws {
    let description = VoiceRoute.description(microphone: "mic", output: "speakers")
    #expect(description[kAudioAggregateDeviceIsPrivateKey] as? Bool == true)
    let uid = try #require(description[kAudioAggregateDeviceUIDKey] as? String)
    #expect(PrivateDevice.isOurs(uid: uid))
  }

  @Test func theMicrophoneComesAfterThoseOfTheOutput() {
    #expect(VoiceRoute.stream(isOneDevice: false, ofOutput: 0) == 0)
    #expect(VoiceRoute.stream(isOneDevice: false, ofOutput: 2) == 2)
    #expect(VoiceRoute.stream(isOneDevice: true, ofOutput: 1) == 0)
  }

  @Test func aRouteIsLostWithADeviceOrWhenTheRateChanges() {
    #expect(!VoiceRoute.isLost(isAlive: true, rate: 48000, openedAt: 48000))
    #expect(VoiceRoute.isLost(isAlive: true, rate: 24000, openedAt: 48000))
    #expect(VoiceRoute.isLost(isAlive: true, rate: nil, openedAt: 48000))
    #expect(VoiceRoute.isLost(isAlive: false, rate: 48000, openedAt: 48000))
  }
}
