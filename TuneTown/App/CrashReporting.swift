import Foundation
import Sentry

/// Sentry crash reporting for Debug, development-installed and TestFlight builds.
/// The DSN comes from the SENTRY_DSN build setting (set by Codemagic) via Info.plist.
/// App Store builds don't start Sentry, so the App Privacy answers don't change.
enum CrashReporting {
    static func start() {
        guard AppDiagnostics.isEnabled else { return }
        guard let dsn = Bundle.main.object(forInfoDictionaryKey: "SentryDSN") as? String,
              dsn.hasPrefix("https://") else {
            print("ℹ️ [CrashReporting] SentryDSN not set, crash reporting disabled")
            return
        }

        SentrySDK.start { options in
            options.dsn = dsn
            options.environment = AppDiagnostics.environmentName
            options.attachScreenshot = true
            options.attachViewHierarchy = true
            options.tracesSampleRate = 0
        }
        print("✅ [CrashReporting] Sentry started (\(AppDiagnostics.environmentName))")
    }

    /// Keeps recent log lines as breadcrumbs so a crash report shows what led up to it.
    static func addLogBreadcrumb(_ message: String) {
        guard AppDiagnostics.isEnabled, SentrySDK.isEnabled else { return }
        let crumb = Breadcrumb(level: .info, category: "log")
        crumb.message = message
        SentrySDK.addBreadcrumb(crumb)
    }
}
