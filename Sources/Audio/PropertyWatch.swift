import CoreAudio
import Foundation

/// Calls back when a property changes, for as long as it is kept.
///
/// A function rather than a block or `AudioHardwareObject.addListener`: Swift wraps those again at each call, so
/// Core Audio never finds the one to remove, and every change of device would leave some behind.
final class PropertyWatch {
  /// Core Audio only keeps its address, which also tells it which listener to remove.
  private final class Listener: Sendable {
    let queue: DispatchQueue
    let onChange: @Sendable () -> Void

    init(queue: DispatchQueue, onChange: @escaping @Sendable () -> Void) {
      self.queue = queue
      self.onChange = onChange
    }
  }

  private static let changed: AudioObjectPropertyListenerProc = { _, _, _, listener in
    if let listener {
      let listener = Unmanaged<Listener>.fromOpaque(listener).takeUnretainedValue()
      listener.queue.async(execute: listener.onChange)
    }
    return noErr
  }

  private let object: AudioObjectID
  private var property: AudioObjectPropertyAddress
  private let listener: Listener

  init(
    _ object: AudioObjectID, _ selector: AudioObjectPropertySelector, queue: DispatchQueue,
    onChange: @escaping @Sendable () -> Void
  ) {
    self.object = object
    property = AudioObjectPropertyAddress(
      mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain)
    listener = Listener(queue: queue, onChange: onChange)
    AudioObjectAddPropertyListener(
      object, &property, Self.changed, Unmanaged.passUnretained(listener).toOpaque())
  }

  deinit {
    AudioObjectRemovePropertyListener(
      object, &property, Self.changed, Unmanaged.passUnretained(listener).toOpaque())
    // A call may be under way on another thread, and still needs the listener.
    listener.queue.asyncAfter(deadline: .now() + 1) { [listener] in _ = listener }
  }
}
