// swift-tools-version: 6.0
import PackageDescription

// xtool links the library (including UIApplicationMain in NativeApp.m)
// into the application executable. No Swift runtime code or web shell.
let package = Package(
    name: "LabID",
    platforms: [.iOS("16.4")],
    products: [.library(name: "LabID", targets: ["LabID"])],
    targets: [
        .target(
            name: "LabID",
            path: "LabID",
            exclude: ["Info.plist", "PrivacyInfo.xcprivacy"],
            publicHeadersPath: ".",
            cSettings: [.unsafeFlags(["-fobjc-arc", "-fblocks"])],
            linkerSettings: [
                .linkedFramework("UIKit"), .linkedFramework("Foundation"),
                .linkedFramework("WebKit"), .linkedFramework("LocalAuthentication"),
                .linkedFramework("Security"), .linkedFramework("CoreImage"),
                .linkedFramework("QuartzCore"), .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreFoundation")
            ]
        )
    ]
)
