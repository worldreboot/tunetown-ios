// swift-tools-version: 6.0
//
// SwiftPM manifest used by xtool (https://github.com/xtool-org/xtool) to build
// TuneTown on Linux/WSL. The XcodeGen project (project.yml) remains the source
// of truth for Xcode builds; this file only mirrors it.
//
// Not built here (same as project.yml, plus things SwiftPM on Linux can't do):
// - Native/OpenGLESView.swift and Views/RhythmGameNativeView.swift (excluded in project.yml)
// - The C++/ObjC++ RhythmGameEngine — only referenced by OpenGLESView
// - RhythmShaders.metal — MetalRhythmGameView compiles its embedded fallback
//   shader source at runtime when no default.metallib is bundled
// - Assets.xcassets — xtool copies equivalent loose files (see xtool.yml)
// - Sentry — xtool can't package either of its binary frameworks (it fails to sign
//   the static one and leaves the dynamic one out of the app), so CrashReporting
//   compiles to a no-op here via #if canImport(Sentry)

import PackageDescription

let package = Package(
    name: "TuneTown",
    platforms: [
        .iOS("16.4"),
        .macOS(.v14),
    ],
    products: [
        // xtool: exactly one library product = the app.
        .library(name: "TuneTown", targets: ["TuneTown"]),
    ],
    dependencies: [
        .package(url: "https://github.com/supabase/supabase-swift", from: "2.0.0"),
        .package(url: "https://github.com/superwall/Superwall-iOS", from: "4.5.2"),
        .package(url: "https://github.com/AppsFlyerSDK/AppsFlyerFramework", from: "6.14.0"),
        .package(url: "https://github.com/OneSignal/OneSignal-iOS-SDK", from: "5.0.0"),
    ],
    targets: [
        .target(
            name: "TuneTown",
            dependencies: [
                .product(name: "Supabase", package: "supabase-swift"),
                .product(name: "SuperwallKit", package: "Superwall-iOS"),
                .product(name: "AppsFlyerLib", package: "AppsFlyerFramework"),
                .product(name: "OneSignalFramework", package: "OneSignal-iOS-SDK"),
            ],
            path: "TuneTown",
            exclude: [
                "Info.plist",
                "TuneTown.entitlements",
                "PrivacyInfo.xcprivacy",
                "Assets.xcassets",
                "Fonts",
                "app-icon.png",
                "app-icon-transparent.png",
                "crate-icon.png",
                "currency-icon.png",
                "Resources/CoinShop",
                "Resources/coin-spin.png",
                "Resources/GenreBadges",
                "monument-extended.ttf",
                "Native/OpenGLESView.swift",
                "Native/RhythmGameEngine.cpp",
                "Native/RhythmGameEngine.h",
                "Native/RhythmGameEngineBridge.h",
                "Native/RhythmGameEngineBridge.mm",
                "Native/TuneTown-Bridging-Header.h",
                "Native/RhythmShaders.metal",
                "Native/README.md",
                "Native/INTEGRATION_COMPLETE.md",
                "Query/README.md",
                "Views/RhythmGameNativeView.swift",
                // Browser implementation is retained only as reference QA.
                "Resources/RhythmReference",
                // xtool.yml copies this intact to Bundle.main, matching the
                // Xcode folder reference (native JSON/PNG/WAV assets).
                "Resources/RhythmNative",
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ],
            linkerSettings: [
                // Link SwiftUI explicitly so it is loaded before the
                // `-framework SwiftUICore` that swiftc autolinks. Otherwise
                // ld64.lld binds SwiftUI symbols straight to SwiftUICore
                // (iOS 18+ only) and the app dies at launch on iOS 16/17 with
                // "Library not loaded: .../SwiftUICore.framework/SwiftUICore".
                .linkedFramework("SwiftUI"),
                .linkedFramework("OpenGLES"),
                // "In the Wild" scanning recognises songs with ShazamKit.
                .linkedFramework("ShazamKit"),
                .linkedFramework("CoreMotion"),
            ]
        ),
    ]
)
