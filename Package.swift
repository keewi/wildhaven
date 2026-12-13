// swift-tools-version:5.10
import PackageDescription

// Wildhaven — an original isometric zoo-building game for macOS.
// Each module is owned by one part of the team; see docs/ARCHITECTURE.md.
let package = Package(
    name: "Wildhaven",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Wildhaven", targets: ["Wildhaven"])
    ],
    targets: [
        .target(name: "WildCore"),
        .target(name: "WildArt", dependencies: ["WildCore"]),
        .target(name: "WildSim", dependencies: ["WildCore"]),
        .target(name: "WildAnimals", dependencies: ["WildCore"]),
        .target(name: "WildPeople", dependencies: ["WildCore"]),
        .target(name: "WildRender", dependencies: ["WildCore", "WildArt"]),
        .target(name: "WildUI", dependencies: ["WildCore", "WildArt"]),
        .target(name: "WildAudio", dependencies: ["WildCore"]),
        .executableTarget(
            name: "Wildhaven",
            dependencies: ["WildCore", "WildArt", "WildSim", "WildAnimals", "WildPeople", "WildRender", "WildUI", "WildAudio"]
        ),
        // Renders the app icon from game sprites: swift run IconTool <out-dir>
        .executableTarget(name: "IconTool", dependencies: ["WildCore", "WildArt"]),
        // Exports style references and imports generated art: swift run ArtTool refs|import ...
        .executableTarget(name: "ArtTool", dependencies: ["WildCore", "WildArt"]),
        .testTarget(name: "WildCoreTests", dependencies: ["WildCore"]),
        .testTarget(name: "WildArtTests", dependencies: ["WildCore", "WildArt"]),
        .testTarget(name: "WildSimTests", dependencies: ["WildCore", "WildSim"]),
        .testTarget(name: "WildAnimalsTests", dependencies: ["WildCore", "WildAnimals"]),
        .testTarget(name: "WildPeopleTests", dependencies: ["WildCore", "WildPeople"]),
        .testTarget(name: "WildIntegrationTests",
                    dependencies: ["WildCore", "WildSim", "WildAnimals", "WildPeople"]),
        .testTarget(name: "WildAudioTests", dependencies: ["WildCore", "WildAudio"]),
    ]
)
