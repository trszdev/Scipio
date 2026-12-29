// swift-tools-version: 6.0
import PackageDescription

// BinaryLibrary.xcframework is built from the BinaryLibrary directory by BinaryLibraryTests.
let package = Package(
    name: "PackageWithBinaryLibrary",
    platforms: [.iOS(.v15)],
    products: [.library(name: "Client", targets: ["Client"])],
    targets: [
        .target(name: "Client", dependencies: ["Wrapper"]),
        .target(name: "Wrapper", dependencies: ["BinaryLibrary"]),
        .binaryTarget(name: "BinaryLibrary", path: "BinaryLibrary.xcframework"),
    ]
)
