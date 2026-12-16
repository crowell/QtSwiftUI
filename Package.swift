// swift-tools-version: 6.2
import PackageDescription
import CompilerPluginSupport

#if os(Windows)
// The Qt MSVC kit ships import libraries and no pkg-config metadata.
let qtDependencies: [Target.Dependency] = []
let qtLinker: [LinkerSetting] = [.linkedLibrary("Qt6Widgets"), .linkedLibrary("Qt6Gui"), .linkedLibrary("Qt6Core")]
#else
let qtDependencies: [Target.Dependency] = ["CQtWidgets"]
let qtLinker: [LinkerSetting] = [.linkedLibrary("X11", .when(platforms: [.linux]))]
#endif

let package = Package(
    name: "QtSwiftUI",
    products: [
        .library(name: "SwiftUI", targets: ["SwiftUI"]),
        .library(name: "Combine", targets: ["Combine"]),
        .executable(name: "Conversation", targets: ["Conversation"]),
        .executable(name: "Controls", targets: ["Controls"])
    ],
    dependencies: [
        .package(url: "https://github.com/OpenCombine/OpenCombine.git", from: "0.14.0"),
        .package(url: "https://github.com/swiftlang/swift-syntax.git", from: "602.0.0")
    ],
    targets: [
        .macro(name: "QtSwiftUIMacros", dependencies: [
            .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            .product(name: "SwiftSyntaxMacros", package: "swift-syntax")
        ]),
        .systemLibrary(name: "CQtWidgets", pkgConfig: "Qt6Widgets", providers: [.apt(["qt6-base-dev"])]),
        .target(name: "QtBridge", dependencies: qtDependencies, linkerSettings: qtLinker),
        .target(name: "CoreGraphics", dependencies: ["QtBridge"]),
        .target(name: "UniformTypeIdentifiers"),
        .target(name: "CoreTransferable", dependencies: ["UniformTypeIdentifiers"]),
        .target(name: "Combine", dependencies: [
            .product(name: "OpenCombine", package: "OpenCombine"),
            .product(name: "OpenCombineFoundation", package: "OpenCombine"),
            .product(name: "OpenCombineDispatch", package: "OpenCombine")
        ]),
        .target(name: "SwiftUI", dependencies: ["Combine", "QtBridge", "CoreGraphics", "UniformTypeIdentifiers", "CoreTransferable", "QtSwiftUIMacros"]),
        .executableTarget(name: "Conversation", dependencies: ["SwiftUI"], path: "Examples/Conversation"),
        .executableTarget(name: "Controls", dependencies: ["SwiftUI"], path: "Examples/Controls"),
        .testTarget(name: "SwiftUITests", dependencies: ["SwiftUI", "Combine", "QtBridge", "Controls", "Conversation"],
                    // The 600-level environment test exceeds the Windows default stack.
                    linkerSettings: [.unsafeFlags(["-Xlinker", "/STACK:67108864"], .when(platforms: [.windows]))])
    ],
    cxxLanguageStandard: .cxx17
)
