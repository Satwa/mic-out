import ServiceManagement
import os

struct SystemLoginItem: LoginItem {
  var isOn: Bool { SMAppService.mainApp.status == .enabled }

  func set(_ isOn: Bool) {
    let app = SMAppService.mainApp
    do {
      if isOn { try app.register() } else { try app.unregister() }
    } catch {
      Logger(subsystem: "app.satwa.micout", category: "login")
        .error("Opening at login: \(error, privacy: .public)")
    }
    // The user turned it off in System Settings before, and only they can turn it on again.
    if isOn, app.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
  }
}
