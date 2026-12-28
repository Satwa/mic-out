import AVFoundation
import Core
import CoreAudio
import os

/// What a route joins.
struct RouteEnds: Hashable, Sendable {
  let microphone: Microphone.ID
  let output: Output.ID
}

/// A microphone being heard on an output.
protocol RouteLine: AnyObject {
  /// Seconds between the two, as far as the devices say.
  var delay: TimeInterval { get }
  /// Lets the fade out finish, then frees both devices. The controls have to be silenced before. Letting go of the
  /// line closes it too.
  func close()
}

/// This Mac's sound devices, behind a protocol so that tests never touch the real ones.
protocol RouteHardware: Sendable {
  /// Can block, so it's called on `lane`. `onLost` is called there too, when a device is gone or the output changes
  /// its sample rate: the line has to be opened again.
  func open(
    _ ends: RouteEnds, controls: VoiceControls, lane: DispatchQueue,
    onLost: @escaping @Sendable () -> Void
  ) throws -> any RouteLine
}

struct SystemRouteHardware: RouteHardware {
  func open(
    _ ends: RouteEnds, controls: VoiceControls, lane: DispatchQueue,
    onLost: @escaping @Sendable () -> Void
  ) throws -> any RouteLine {
    // Without it macOS gives silence, or asks at a moment the user doesn't expect.
    guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
      throw RouteError.notAllowed
    }
    guard let microphone = try AudioHardwareSystem.shared.device(forUID: ends.microphone) else {
      throw RouteError.noMicrophone
    }
    guard let output = try AudioHardwareSystem.shared.device(forUID: ends.output) else {
      throw RouteError.noOutput
    }
    return try VoiceRoute(
      microphone: microphone, output: output, controls: controls, lane: lane, onLost: onLost)
  }
}

enum RouteError: Error {
  case notAllowed, noMicrophone, noOutput
  /// Silenced before the microphone was even listened to.
  case silenced
}

enum RouteLog {
  static let route = Logger(subsystem: "app.satwa.micout", category: "route")
}
