import Core
import Observation

/// Whether macOS opens the app when the user logs in.
protocol LoginItem: Sendable {
  var isOn: Bool { get }
  func set(_ isOn: Bool)
}

/// Holds what the app knows, and turns what the user asks for into what is heard.
@MainActor @Observable
final class Console {
  private(set) var state: PanelState

  @ObservationIgnored private let permission: any MicrophonePermission
  @ObservationIgnored private let player: any MicrophonePlayer
  @ObservationIgnored private let memory: any ChannelMemory
  @ObservationIgnored private let login: any LoginItem
  /// Windows and quitting, which need the real app.
  @ObservationIgnored private let perform: (PanelAction) -> Void
  @ObservationIgnored private var wanted: [Playback] = []
  @ObservationIgnored private var following: [Task<Void, Never>] = []

  init(
    permission: any MicrophonePermission, devices: any DeviceList, player: any MicrophonePlayer,
    memory: any ChannelMemory, login: any LoginItem, perform: @escaping (PanelAction) -> Void
  ) {
    self.permission = permission
    self.player = player
    self.memory = memory
    self.login = login
    self.perform = perform
    state = PanelState(access: permission.access, opensAtLogin: login.isOn)
    follow(devices.changes) { $0.connect($1) }
    follow(player.states) { $0.state.playback = $1 }
    follow(player.levels) { $0.state.levels = $1 }
  }

  isolated deinit {
    for task in following { task.cancel() }
  }

  func send(_ action: PanelAction) {
    switch action {
    case .askForMicrophones:
      Task {
        let access = await permission.ask()
        allow(access)
      }
    case .toggleKillSwitch:
      // Nothing could be heard, and the sound would start by itself once macOS allows it.
      guard state.access == .allowed else { return }
      state.mixer.isKilled.toggle()
      play()
    case .setOn(let id, let isOn): change(id) { $0.isOn = isOn }
    case .setVolume(let id, let volume): change(id) { $0.volume = volume }
    case .setOutput(let id, let output): change(id) { $0.output = output }
    case .setOpensAtLogin(let isOn):
      login.set(isOn)
      // Read again, because macOS can refuse.
      state.opensAtLogin = login.isOn
    case .openPrivacySettings, .openSettings, .quit: perform(action)
    }
  }

  /// Both can change in System Settings, and nothing tells the app.
  func refresh() {
    allow(permission.access)
    state.opensAtLogin = login.isOn
  }

  /// Returns once every microphone is silent and closed, or after `limit`: a device can be stuck, and macOS must still
  /// be able to log out.
  func close(within limit: Duration) async {
    state.mixer.isKilled = true
    play()
    let (closed, report) = AsyncStream<Void>.makeStream()
    // Not a group: it would wait for the stuck device as well.
    Task { [player] in
      await player.settle()
      report.finish()
    }
    Task {
      try? await Task.sleep(for: limit)
      report.finish()
    }
    for await _ in closed {}
  }

  private func allow(_ access: MicrophoneAccess) {
    state.access = access
    if access != .allowed { state.mixer.isKilled = true }
    play()
  }

  private func connect(_ devices: Devices) {
    state.mixer.channels = memory.channels(for: devices, current: state.mixer.channels)
    state.mixer.outputs = devices.outputs
    state.mixer.systemOutput = devices.systemOutput
    play()
  }

  private func change(_ id: Microphone.ID, _ body: (inout Channel) -> Void) {
    guard var channel = state.mixer[id] else { return }
    body(&channel)
    state.mixer[id] = channel
    memory.save(state.mixer.channels)
    play()
  }

  private func play() {
    let wanted = state.access == .allowed ? state.mixer.playing : []
    guard wanted != self.wanted else { return }
    self.wanted = wanted
    player.play(wanted)
  }

  private func follow<Value: Sendable>(
    _ values: AsyncStream<Value>, _ body: @escaping (Console, Value) -> Void
  ) {
    following.append(
      Task { [weak self] in
        for await value in values {
          guard let self else { return }
          body(self, value)
        }
      })
  }
}
