import PIFKit
import ScipioKitCore

enum FrameworkLinkerFlags {
    /// - Parameter libraryFileName: Returns the file name of the library if a module is a binary target that wraps
    ///   a library instead of a framework.
    static func groupedByPlatformFilter(
        for dependencies: [ResolvedModule.Dependency],
        libraryFileName: (ResolvedModule) -> String? = { _ in nil }
    ) -> [[PIFKit.Platform]?: [String]] {
        let modulesByPlatform = dependencies.reduce(into: [[PIFKit.Platform]?: [ResolvedModule]]()) { result, dependency in
            guard case .module(let module, let conditions) = dependency else {
                return
            }
            if conditions.isEmpty {
                result[nil, default: []].append(module)
                return
            }
            for condition in conditions {
                let platforms = condition.platformNames.compactMap {
                    PIFKit.Platform(rawValue: $0)
                }
                result[platforms, default: []].append(module)

                if condition.config != nil {
                    // FIXME: Handle config condition
                }

                if condition.traits != nil {
                    // FIXME: Handle trait condition
                }
            }
        }

        return modulesByPlatform.mapValues { modules in
            modules.flatMap { module in
                if let libraryFileName = libraryFileName(module) {
                    // The build system copies the library next to the built frameworks.
                    // `-l` finds only files with the `lib` prefix, so the library is passed by its path.
                    ["$(BUILT_PRODUCTS_DIR)/\(libraryFileName)"]
                } else {
                    ["-framework", module.c99name]
                }
            }
        }
    }
}
