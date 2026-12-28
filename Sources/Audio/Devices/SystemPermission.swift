import AVFoundation
import Core

/// What the user answered when macOS asked whether the app may hear.
public struct SystemPermission: MicrophonePermission {
  private let status: @Sendable () -> AVAuthorizationStatus
  private let request: @Sendable () async -> Bool

  public init() {
    self.init(
      status: { AVCaptureDevice.authorizationStatus(for: .audio) },
      request: { await AVCaptureDevice.requestAccess(for: .audio) })
  }

  /// Tests answer in place of the user: the real request opens a dialog.
  init(
    status: @escaping @Sendable () -> AVAuthorizationStatus,
    request: @escaping @Sendable () async -> Bool
  ) {
    (self.status, self.request) = (status, request)
  }

  public var access: MicrophoneAccess {
    switch status() {
    case .notDetermined: .notAsked
    case .authorized: .allowed
    // Restricted means that the Mac's administrator refused for the user.
    case .denied, .restricted: .refused
    @unknown default: .refused
    }
  }

  public func ask() async -> MicrophoneAccess { await request() ? .allowed : .refused }
}
