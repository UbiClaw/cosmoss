import AppKit
#if canImport(AppUpdates)
import AppUpdates
#endif
import Combine
import Sparkle

@MainActor
final class UpdateController: NSObject, ObservableObject, SPUUpdaterDelegate {
    static let shared = UpdateController()

    @Published private(set) var canCheckForUpdates = false
    @Published private(set) var automaticallyChecksForUpdates = true
    private var started = false
    private var observers: Set<AnyCancellable> = []
    private var installationTask: Task<Void, Never>?
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil
    )

    var isDevelopmentBuild: Bool { Bundle.main.object(forInfoDictionaryKey: "CosMOSSProjectRoot") != nil }

    func start() {
        guard !started else { return }
        started = true
        let updater = controller.updater
        automaticallyChecksForUpdates = updater.automaticallyChecksForUpdates
        guard !isDevelopmentBuild else { return }
        updater.publisher(for: \.canCheckForUpdates)
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.canCheckForUpdates = $0 }
            .store(in: &observers)
        updater.publisher(for: \.automaticallyChecksForUpdates)
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.automaticallyChecksForUpdates = $0 }
            .store(in: &observers)
        do {
            try UpdatePolicy.start(updater)
        } catch {
            observers.removeAll()
            started = false
        }
    }

    func checkForUpdates() {
        start()
        guard started, !isDevelopmentBuild else { return }
        controller.checkForUpdates(nil)
    }

    func setAutomaticChecks(_ enabled: Bool) {
        controller.updater.automaticallyChecksForUpdates = enabled
        automaticallyChecksForUpdates = controller.updater.automaticallyChecksForUpdates
    }

    func updater(_ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem,
                 untilInvokingBlock installHandler: @escaping () -> Void) -> Bool {
        installationTask?.cancel()
        installationTask = Task {
            while !Task.isCancelled {
                if await BackendController.shared.prepareForUpdate() {
                    installHandler()
                    return
                }
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
        return true
    }
}
