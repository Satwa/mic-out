// swift-tools-version: 6.2
import PackageDescription

// They all depend on Core and never on each other, so that agents can work side by side. App wires them together.
let package = Package(
  name: "MicOut",
  defaultLocalization: "en",
  platforms: [.macOS(.v26)],
  products: [.executable(name: "MicOut", targets: ["Launcher"])],
  dependencies: [
    .package(url: "https://github.com/sindresorhus/KeyboardShortcuts", exact: "3.1.0")
  ],
  targets: [
    .target(name: "Core"),
    .target(name: "Fakes", dependencies: ["Core"]),
    .target(name: "Audio", dependencies: ["Core"]),
    .target(
      name: "Screens", dependencies: ["Core", "Fakes", "KeyboardShortcuts"],
      resources: [.process("Localizable.xcstrings")]),
    .target(name: "Icons", dependencies: ["Core"]),
    .target(name: "Memory", dependencies: ["Core"]),
    .target(
      name: "App",
      dependencies: ["Core", "Audio", "Screens", "Icons", "Memory", "KeyboardShortcuts"],
      exclude: ["Launcher"], resources: [.process("Localizable.xcstrings")]),
    .executableTarget(name: "Launcher", dependencies: ["App"], path: "Sources/App/Launcher"),
    .testTarget(name: "CoreTests", dependencies: ["Core", "Fakes"]),
    .testTarget(name: "AudioTests", dependencies: ["Audio", "Fakes"]),
    .testTarget(name: "ScreensTests", dependencies: ["Screens", "Fakes"]),
    .testTarget(name: "IconsTests", dependencies: ["Icons"]),
    .testTarget(name: "MemoryTests", dependencies: ["Memory", "Fakes"]),
    .testTarget(name: "AppTests", dependencies: ["App", "Fakes"]),
  ]
)
