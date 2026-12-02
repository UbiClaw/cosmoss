import AppKit
import Combine
import Sparkle

@MainActor
public enum UpdatePolicy {
    public static func start(_ updater: SPUUpdater) throws {
        // Older versions could opt in to background downloads.
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: "SUAutomaticallyUpdate") {
            defaults.set(false, forKey: "SUAutomaticallyUpdate")
        }
        updater.automaticallyDownloadsUpdates = false
        updater.updateCheckInterval = 86_400
        try updater.start()
        ProductUpdateStatus.shared.observe(updater)
    }
}

// Sparkle still verifies the signed update, shows the install confirmation and
// performs the install. The settings pane uses its information-only check.
@MainActor
final class ProductUpdateStatus: ObservableObject {
    struct Release {
        let version: String
        let notes: String?
        let url: URL?
    }

    static let shared = ProductUpdateStatus()
    @Published private(set) var release: Release?
    @Published private var inlineCheck = false
    @Published private var sessionActive = false
    @Published private(set) var lastChecked: Date?
    @Published private(set) var hasError = false
    private weak var updater: SPUUpdater?
    private var subscriptions = Set<AnyCancellable>()

    var canCheckInline: Bool { updater != nil }
    var isChecking: Bool { inlineCheck || (sessionActive && release == nil) }
    var needsInitialCheck: Bool { lastChecked == nil && !isChecking }
    var title: String {
        if hasError { return "업데이트를 확인하지 못했어요" }
        return lastChecked == nil ? "새 버전 확인" : "설치 가능한 새 버전이 없어요"
    }
    var symbol: String {
        if hasError { return "exclamationmark.triangle.fill" }
        return lastChecked == nil ? "arrow.down.circle" : "checkmark.circle.fill"
    }

    func observe(_ updater: SPUUpdater) {
        self.updater = updater
        subscriptions.removeAll()
        NotificationCenter.default.publisher(for: .SUUpdaterDidFindValidUpdate, object: updater)
            .sink { [weak self] note in
                guard let item = note.userInfo?[SUUpdaterAppcastItemNotificationKey] as? SUAppcastItem else { return }
                self?.found(item)
            }
            .store(in: &subscriptions)
        NotificationCenter.default.publisher(for: .SUUpdaterDidNotFindUpdate, object: updater)
            .sink { [weak self] _ in
                self?.release = nil
                self?.finish()
            }
            .store(in: &subscriptions)
        updater.publisher(for: \.sessionInProgress, options: [.initial, .new])
            .sink { [weak self] active in
                guard let self else { return }
                self.sessionActive = active
                if !active && self.inlineCheck { self.finish(error: true) }
            }
            .store(in: &subscriptions)
    }

    func check() {
        guard let updater, !updater.sessionInProgress, updater.canCheckForUpdates else { return }
        inlineCheck = true
        hasError = false
        updater.checkForUpdateInformation()
    }

    private func found(_ item: SUAppcastItem) {
        let notes = item.itemDescription.flatMap(Self.notesText)
        let link = [item.releaseNotesURL, item.fullReleaseNotesURL, item.infoURL]
            .compactMap { $0 }.first { $0.scheme?.lowercased() == "https" }
        let version = item.displayVersionString
        release = Release(version: version, notes: notes, url: link)
        finish()
        if notes == nil, let link {
            Task { [weak self] in
                guard let notes = await Self.hostedNotes(link),
                      let self, self.release?.version == version, self.release?.url == link else { return }
                self.release = Release(version: version, notes: notes, url: link)
            }
        }
    }

    private func finish(error: Bool = false) {
        lastChecked = .now
        inlineCheck = false
        hasError = error
    }

    private static func notesText(_ text: String) -> String? {
        let normalized = text
            .replacingOccurrences(of: #"(?i)<\s*(?:br|/p|/li|/h[1-6])\s*/?>"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return normalized.isEmpty ? nil : String(normalized.prefix(1_800))
    }

    private static func hostedNotes(_ url: URL) async -> String? {
        // The developer's release pages are small static documents. External
        // release links remain links in Settings.
        let hosts = ["ubiclaw.pages.dev"]
        guard let host = url.host, hosts.contains(host), url.path.contains("/updates/"),
              url.pathExtension == "html" else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(for: request),
              response.url == url, (response as? HTTPURLResponse)?.statusCode == 200,
              data.count <= 128_000, let html = String(data: data, encoding: .utf8),
              let blocks = try? NSRegularExpression(pattern: #"(?is)<(h[1-6]|p|li|blockquote)\b[^>]*>(.*?)</\1>"#) else { return nil }
        let body = blocks.matches(in: html, range: NSRange(html.startIndex..., in: html))
            .prefix(24)
            .compactMap { Range($0.range(at: 2), in: html).map { String(html[$0]) } }
            .joined(separator: "\n\n")
        return notesText(body)
    }
}
