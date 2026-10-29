import Foundation
import os

/// Where the running build came from, used to decide how much diagnostic output to produce.
enum AppDiagnostics {
    /// True for installs from TestFlight (sandbox receipt), false for App Store installs.
    static let isTestFlight: Bool =
        Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"

    /// True for development-signed installs (e.g. scripts/windows/install-build.ps1), which carry
    /// a provisioning profile. App Store and TestFlight installs don't.
    static let isDevelopmentInstall: Bool =
        Bundle.main.path(forResource: "embedded", ofType: "mobileprovision") != nil

    /// True for Debug builds, development installs and TestFlight installs.
    /// App Store users never get extra diagnostics.
    static let isEnabled: Bool = {
        #if DEBUG
        return true
        #else
        return isTestFlight || isDevelopmentInstall
        #endif
    }()

    /// Environment name reported to crash reporting.
    static let environmentName: String = {
        #if DEBUG
        return "debug"
        #else
        if isTestFlight { return "testflight" }
        return isDevelopmentInstall ? "development" : "production"
        #endif
    }()
}

private let appLogger = Logger(subsystem: "com.liglius.tunetown", category: "app")

/// Shadows `Swift.print` for this module so the app's existing `print()` calls go to the
/// unified log instead of stdout, which is discarded outside an Xcode debug session.
/// The output can be streamed from a connected iPhone on Windows with
/// `scripts/windows/device-logs.ps1`. Messages are readable whenever `AppDiagnostics.isEnabled`
/// and redacted (`<private>`) in App Store builds.
func print(_ items: Any..., separator: String = " ", terminator: String = "\n") {
    let message = items.map { String(describing: $0) }.joined(separator: separator)
    if AppDiagnostics.isEnabled {
        appLogger.log("\(message, privacy: .public)")
        CrashReporting.addLogBreadcrumb(message)
    } else {
        appLogger.log("\(message, privacy: .private)")
    }
}
