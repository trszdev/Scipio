import Foundation
import ScipioKitCore

/// Finds the library file of binary targets whose XCFramework wraps a library (`.a` or `.dylib`) instead of a framework.
struct BinaryLibraryLocator {
    private struct XCFrameworkInfo: Decodable {
        struct Library: Decodable {
            var libraryPath: String
            var platform: String
            var variant: String?

            enum CodingKeys: String, CodingKey {
                case libraryPath = "LibraryPath"
                case platform = "SupportedPlatform"
                case variant = "SupportedPlatformVariant"
            }
        }

        var libraries: [Library]

        enum CodingKeys: String, CodingKey {
            case libraries = "AvailableLibraries"
        }
    }

    let packageLocator: any PackageLocator
    let fileSystem: any FileSystem

    /// Returns the file name of the library for the SDK, or `nil` if the module is not binary or wraps a framework.
    func libraryFileName(of module: ResolvedModule, sdk: SDK) -> String? {
        guard case .binary(let location) = module.resolvedModuleType else { return nil }

        let infoPlistPath = location.artifactURL(rootPackageDirectory: packageLocator.packageDirectory)
            .appending(component: "Info.plist")
        guard let data = try? fileSystem.readFileContents(infoPlistPath),
              let info = try? PropertyListDecoder().decode(XCFrameworkInfo.self, from: data) else {
            return nil
        }

        let (platform, variant) = sdk.xcFrameworkPlatform
        guard let library = info.libraries.first(where: { $0.platform == platform && $0.variant == variant }) else {
            return nil
        }
        let fileName = URL(filePath: library.libraryPath).lastPathComponent
        return ["a", "dylib"].contains(URL(filePath: fileName).pathExtension) ? fileName : nil
    }
}

extension SDK {
    /// The values of `SupportedPlatform` and `SupportedPlatformVariant` in Info.plist of an XCFramework.
    fileprivate var xcFrameworkPlatform: (platform: String, variant: String?) {
        switch self {
        case .macOS: ("macos", nil)
        case .macCatalyst: ("ios", "maccatalyst")
        case .iOS: ("ios", nil)
        case .iOSSimulator: ("ios", "simulator")
        case .tvOS: ("tvos", nil)
        case .tvOSSimulator: ("tvos", "simulator")
        case .watchOS: ("watchos", nil)
        case .watchOSSimulator: ("watchos", "simulator")
        case .visionOS: ("xros", nil)
        case .visionOSSimulator: ("xros", "simulator")
        }
    }
}
