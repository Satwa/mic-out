import Core

extension Microphone {
  public static let usb = Microphone(id: "usb-1", name: "USB handheld", kind: .usb)
  public static let mac = Microphone(id: "mac", name: "MacBook Pro Microphone", kind: .builtIn)
  public static let airPods = Microphone(id: "airpods:input", name: "AirPods Pro", kind: .bluetooth)
  public static let iPhone = Microphone(id: "iphone", name: "iPhone", kind: .iPhone)
  public static let loopback = Microphone(id: "loopback", name: "Loopback", kind: .virtual)
}

extension Output {
  public static let macSpeakers = Output(
    id: "mac-speakers", name: "MacBook Pro Speakers", kind: .builtInSpeakers)
  public static let airPods = Output(id: "airpods:output", name: "AirPods Pro", kind: .bluetooth)
  public static let headphones = Output(
    id: "headphones", name: "External Headphones", kind: .headphones)
}

extension Devices {
  public static let sample = Devices(
    microphones: [.usb, .mac, .airPods, .iPhone], outputs: [.macSpeakers, .airPods],
    systemOutput: Output.macSpeakers.id)
}
