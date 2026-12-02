import AppKit

@MainActor
final class BackendController {
    static let shared = BackendController()
    func prepareForUpdate() async -> Bool { true }
}

@main
struct UpdatePreferencesChecks {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let mode = CommandLine.arguments[1]
        let relaunch = CommandLine.arguments.contains("--relaunch")
        let startupAlert = ["startup-alert", "startup-downloads", "startup-inactive"].contains(mode)
        let manual = ["latest", "available", "error"].contains(mode)
        app.setActivationPolicy(startupAlert || manual ? .regular : .prohibited)
        Task { @MainActor in
            let defaults = UserDefaults.standard
            if mode == "legacy-on" || (startupAlert && !relaunch) {
                defaults.set(true, forKey: "SUEnableAutomaticChecks")
                defaults.set(mode == "legacy-on" || mode == "startup-downloads", forKey: "SUAutomaticallyUpdate")
                defaults.set(Date(), forKey: "SULastCheckTime")
            } else if mode == "startup-off" {
                defaults.set(false, forKey: "SUEnableAutomaticChecks")
            }
            if startupAlert && mode != "startup-inactive" {
                app.activate(ignoringOtherApps: true)
            }
            let updates = UpdateController.shared
            updates.start()

            if startupAlert {
                precondition(updates.automaticallyChecksForUpdates)
                // A scheduled alert may wait for application focus. Check the
                // immediate feed request in the HTTP harness independently.
                try? await Task.sleep(for: .seconds(1))
            } else if manual {
                precondition(!updates.automaticallyChecksForUpdates)
                app.activate(ignoringOtherApps: true)
                observeSparkleWindow(mode, relaunch: relaunch)
                updates.checkForUpdates()
                return
            } else if mode == "development" {
                precondition(updates.isDevelopmentBuild && !updates.canCheckForUpdates)
                updates.checkForUpdates()
                try? await Task.sleep(for: .milliseconds(200))
                precondition(!app.windows.contains(where: \.isVisible))
            } else if mode == "startup-off" {
                try? await Task.sleep(for: .milliseconds(300))
                precondition(!updates.automaticallyChecksForUpdates)
                precondition(!app.windows.contains(where: \.isVisible))
            } else {
                precondition(updates.automaticallyChecksForUpdates)
                if mode == "default" || mode == "legacy-on-restored" {
                    updates.setAutomaticChecks(false)
                    precondition(!updates.automaticallyChecksForUpdates)
                }
            }

            precondition(!defaults.bool(forKey: "SUAutomaticallyUpdate"))
            defaults.synchronize()
            print("PASS \(mode) \(relaunch ? "relaunch" : "")")
            app.terminate(nil)
        }
        app.run()
    }

    @MainActor
    private static func observeSparkleWindow(_ mode: String, relaunch: Bool) {
        let start = Date()
        let timer = Timer(timeInterval: 0.1, repeats: true) { _ in
            MainActor.assumeIsolated {
                // Sparkle may run a modal alert. A timer in modalPanel mode
                // can observe it even when the ordinary run loop is paused.
                if Date().timeIntervalSince(start) >= 0.8,
                   NSApp.modalWindow != nil || NSApp.windows.contains(where: \.isVisible) {
                    precondition(!UserDefaults.standard.bool(forKey: "SUAutomaticallyUpdate"))
                    print("PASS \(mode) \(relaunch ? "relaunch" : "")")
                    exit(0)
                }
                if Date().timeIntervalSince(start) >= 12 {
                    fatalError("Sparkle did not show its update window")
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        RunLoop.main.add(timer, forMode: .modalPanel)
    }
}
