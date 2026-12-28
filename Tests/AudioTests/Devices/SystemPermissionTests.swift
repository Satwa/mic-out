import AVFoundation
import Core
import Testing

@testable import Audio

struct SystemPermissionTests {
  @Test(arguments: [
    (AVAuthorizationStatus.notDetermined, MicrophoneAccess.notAsked),
    (.authorized, .allowed), (.denied, .refused), (.restricted, .refused),
  ])
  func tellsWhatMacOSDecided(status: AVAuthorizationStatus, access: MicrophoneAccess) {
    #expect(SystemPermission(status: { status }, request: { false }).access == access)
  }

  @Test(arguments: [(true, MicrophoneAccess.allowed), (false, .refused)])
  func tellsWhatTheUserAnswers(answer: Bool, access: MicrophoneAccess) async {
    let permission = SystemPermission(status: { .notDetermined }, request: { answer })
    #expect(await permission.ask() == access)
  }
}
