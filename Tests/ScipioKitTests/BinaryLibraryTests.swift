import Foundation
import Testing
@testable @_spi(Internals) import ScipioKit
@testable import ScipioKitCore

private let fixturePath = URL(filePath: #filePath).deletingLastPathComponent()
    .appending(components: "Resources", "Fixtures", "PackageWithBinaryLibrary")

private struct PackageLocatorMock: PackageLocator {
    let packageDirectory: URL
}

@Suite(.serialized)
struct BinaryLibraryTests {
    private let fileSystem = LocalFileSystem.default
    private let executor = ProcessExecutor()

    /// `Binary.a` has no `lib` prefix, like `GoogleMaps.a` in GoogleMaps.xcframework.
    @Test(.temporaryDirectory, arguments: ["libBinary.a", "Binary.a"], [FrameworkType.dynamic, .mergeable])
    func linksStaticLibrary(libraryName: String, frameworkType: FrameworkType) async throws {
        // The space checks that the path of the library is passed as a single argument
        let package = TemporaryDirectory.url.appending(component: "Binary Library")
        let output = TemporaryDirectory.url.appending(component: "output")
        try fileSystem.copy(from: fixturePath, to: package)
        try await createXCFramework(libraryName: libraryName, in: package)

        try await FrameworkLinkingTestSupport.buildPackage(
            packageDirectory: package,
            mode: .createPackage,
            options: .init(
                baseBuildOptions: .init(platforms: .specific([.iOS]), frameworkType: frameworkType),
                frameworkCachePolicies: .disabled,
                resolvedPackagesCachePolicies: .disabled
            ),
            outputDirectory: output
        )

        #expect(fileSystem.exists(output.appending(components: "BinaryLibrary.xcframework", "ios-arm64", libraryName)))
        #expect(try await definedSymbols(of: "Wrapper", in: output).contains("_binary_library_value"))
        #expect(try await definedSymbols(of: "Client", in: output).contains("_client_value"))
    }

    @Test(.temporaryDirectory)
    func libraryFileName() throws {
        let artifact = TemporaryDirectory.url.appending(component: "Binary.xcframework")
        let libraries: [[String: String]] = [
            ["SupportedPlatform": "ios", "LibraryPath": "Device.a"],
            ["SupportedPlatform": "ios", "SupportedPlatformVariant": "simulator", "LibraryPath": "Simulator.a"],
            ["SupportedPlatform": "ios", "SupportedPlatformVariant": "maccatalyst", "LibraryPath": "libCatalyst.dylib"],
            ["SupportedPlatform": "xros", "LibraryPath": "Vision.a"],
            ["SupportedPlatform": "macos", "LibraryPath": "Binary.framework"],
        ]
        try fileSystem.writeFileContents(
            artifact.appending(component: "Info.plist"),
            data: PropertyListSerialization.data(fromPropertyList: ["AvailableLibraries": libraries], format: .xml, options: 0)
        )
        let binary = try ResolvedGraphFixtures.resolvedModule(
            name: "Binary", targetType: "binary", resolvedModuleType: .binary(.local(artifact))
        )
        let locator = BinaryLibraryLocator(
            packageLocator: PackageLocatorMock(packageDirectory: TemporaryDirectory.url),
            fileSystem: fileSystem
        )

        #expect(locator.libraryFileName(of: binary, sdk: .iOS) == "Device.a")
        #expect(locator.libraryFileName(of: binary, sdk: .iOSSimulator) == "Simulator.a")
        #expect(locator.libraryFileName(of: binary, sdk: .macCatalyst) == "libCatalyst.dylib")
        #expect(locator.libraryFileName(of: binary, sdk: .visionOS) == "Vision.a")
        #expect(locator.libraryFileName(of: binary, sdk: .macOS) == nil)
        #expect(locator.libraryFileName(of: binary, sdk: .tvOS) == nil)
        #expect(try locator.libraryFileName(of: ResolvedGraphFixtures.resolvedModule(name: "Regular"), sdk: .iOS) == nil)
    }

    private func createXCFramework(libraryName: String, in package: URL) async throws {
        let sources = package.appending(component: "BinaryLibrary")
        let object = sources.appending(component: "binary_library.o")
        let library = sources.appending(component: libraryName)
        let headers = sources.appending(component: "include")
        try await run(
            "/usr/bin/xcrun", "--sdk", "iphoneos", "clang", "-target", "arm64-apple-ios15.0", "-I", headers.path,
            "-c", sources.appending(component: "binary_library.c").path, "-o", object.path
        )
        try await run("/usr/bin/xcrun", "libtool", "-static", "-o", library.path, object.path)
        try await run(
            "/usr/bin/xcodebuild", "-create-xcframework", "-library", library.path, "-headers", headers.path,
            "-output", package.appending(component: "BinaryLibrary.xcframework").path
        )
    }

    private func definedSymbols(of name: String, in output: URL) async throws -> [String] {
        let binary = output.appending(components: "\(name).xcframework", "ios-arm64", "\(name).framework", name)
        return try await run("/usr/bin/xcrun", "nm", "-jU", binary.path).split(separator: "\n").map(String.init)
    }

    @discardableResult
    private func run(_ arguments: String...) async throws -> String {
        try await executor.execute(arguments).unwrapOutput()
    }
}
