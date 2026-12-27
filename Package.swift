// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "Folio",
  platforms: [.macOS(.v15)],
  products: [
    .executable(name: "Folio", targets: ["FolioApp"]),
    .executable(name: "folio-cli", targets: ["FolioCLI"]),
    .executable(name: "FolioPicker", targets: ["FolioPicker"]),
    .library(name: "FolioCore", targets: ["FolioCore"]),
  ],
  dependencies: [
    .package(url: "https://github.com/swiftlang/swift-markdown.git", exact: "0.9.0"),
    .package(url: "https://github.com/weichsel/ZIPFoundation.git", exact: "0.9.21"),
    .package(url: "https://github.com/sparkle-project/Sparkle.git", exact: "2.11.1"),
  ],
  targets: [
    .target(name: "FolioStrings", resources: [.copy("Languages")]),
    .target(
      name: "FolioCore",
      dependencies: ["FolioStrings", .product(name: "Markdown", package: "swift-markdown")]),
    .target(
      name: "FolioSheets",
      dependencies: ["FolioStrings", .product(name: "ZIPFoundation", package: "ZIPFoundation")]
    ),
    .target(name: "FolioEditor", dependencies: ["FolioCore", "FolioStrings"]),
    .target(name: "FolioAgent", dependencies: ["FolioCore", "FolioSheets"]),
    .executableTarget(name: "FolioCLI", dependencies: ["FolioAgent", "FolioCore"]),
    .target(name: "FolioPanels", dependencies: ["FolioStrings", "FolioCore"]),
    .executableTarget(name: "FolioPicker", dependencies: ["FolioPanels"]),
    .executableTarget(
      name: "FolioApp",
      dependencies: [
        "FolioCore", "FolioEditor", "FolioAgent", "FolioPanels", "FolioSheets", "FolioStrings",
        .product(name: "Sparkle", package: "Sparkle"),
      ],
      resources: [.copy("Mermaid")]),
    .testTarget(name: "FolioStringsTests", dependencies: ["FolioStrings"]),
    .testTarget(name: "FolioCoreTests", dependencies: ["FolioCore"]),
    .testTarget(name: "FolioSheetsTests", dependencies: ["FolioSheets"]),
    .testTarget(name: "FolioEditorTests", dependencies: ["FolioEditor"]),
    .testTarget(name: "FolioAgentTests", dependencies: ["FolioAgent", "FolioSheets"]),
    .testTarget(name: "FolioAppTests", dependencies: ["FolioApp", "FolioPanels"]),
  ]
)
