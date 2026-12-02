import AppKit
#if canImport(AppUpdates)
import AppUpdates
#endif
import Darwin
import SwiftUI

/// Check before creating the WebView or backend: either can touch Downloads.
@MainActor
final class FullDiskAccessGate: ObservableObject {
    @Published private(set) var isReady = false
    @Published private(set) var isChecking = false
    @Published private(set) var hasChecked = false
    @Published private(set) var isRestarting = false
    @Published private(set) var message: String?
    private var pending: Task<Bool, Never>?
    private let probe: @Sendable () -> Bool

    init(probe: @escaping @Sendable () -> Bool = { FullDiskAccessGate.probeAuthorization() }) {
        self.probe = probe
    }

    /// A readable Downloads/Voice Memos directory alone does not prove FDA.
    /// Open an FDA-protected sentinel, then close it without reading its bytes.
    /// Never inspect or change privacy database contents, or use private TCC APIs.
    nonisolated static func probeAuthorization() -> Bool {
        let candidates = [URL(fileURLWithPath: "/Library/Application Support/com.apple.TCC/TCC.db"),
                          FileManager.default.homeDirectoryForCurrentUser
                            .appendingPathComponent("Library/Application Support/com.apple.TCC/TCC.db")]
        return candidates.contains { canReadRegularFile($0) }
    }

    nonisolated static func canReadRegularFile(_ file: URL) -> Bool {
        let descriptor = Darwin.open(file.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW)
        guard descriptor >= 0 else { return false }
        defer { Darwin.close(descriptor) }
        var info = stat()
        return fstat(descriptor, &info) == 0 && (info.st_mode & S_IFMT) == S_IFREG
    }

    @discardableResult
    func check() async -> Bool {
        // Startup permission is checked each process launch. Do not interrupt
        // active transcription if a user changes Settings while a job runs.
        guard !isRestarting else { return false }
        if isReady { return true }
        if let pending { return await pending.value }
        isChecking = true
        let probe = self.probe
        let task = Task.detached(priority: .userInitiated) { probe() }
        pending = task
        let ready = await task.value
        isReady = ready
        hasChecked = true
        isChecking = false
        pending = nil
        return ready
    }

    func restart() {
        guard !isReady, !isChecking, !isRestarting else { return }
        isRestarting = true
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { [weak self] application, error in
            Task { @MainActor in
                guard error == nil, let application,
                      application.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
                    self?.isRestarting = false
                    self?.message = "앱을 종료한 뒤 다시 실행해 주세요."
                    return
                }
                // This screen precedes backend startup, so no app job is lost.
                NSApp.terminate(nil)
            }
        }
    }
}

struct StartupAccessView: View {
    @ObservedObject var access: FullDiskAccessGate
    let recheck: () -> Void
    var appURL = Bundle.main.bundleURL
    @Environment(\.colorScheme) private var scheme
    private var ink: Color { scheme == .dark ? .primary : Color(red: 0.15, green: 0.24, blue: 0.19) }

    var body: some View {
        VStack(spacing: 22) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: appURL.path))
                .resizable().frame(width: 72, height: 72)
            Text("cosMOSS").font(.system(size: 30, weight: .bold)).foregroundColor(ink)
            PermissionGuide("전체 디스크 접근 권한이 필요해요",
                            reason: "음성 메모를 불러오고 기본 저장 폴더의 파일을 읽고 쓰는 데 사용해요.") {
                Text(access.isChecking ? "현재 상태 · 확인 중…" : "현재 상태 · 허용 필요")
                    .font(.caption).foregroundStyle(.secondary)
            } actions: {
                Button("시스템 설정 열기") {
                    _ = FullDiskAccessAssistant.shared.present(relativeTo: NSApp.keyWindow, onComplete: recheck)
                }.buttonStyle(GuideButtonStyle(prominent: true)).disabled(access.isRestarting)
                Button("다시 확인", action: recheck)
                    .buttonStyle(GuideButtonStyle(prominent: false)).disabled(access.isChecking || access.isRestarting)
            }
            .frame(maxWidth: 420)
            VStack(spacing: 8) {
                Text(access.message ?? "설정 후에도 이 화면이 보이면 앱을 다시 시작하세요.")
                    .font(.system(size: 11)).foregroundColor(.secondary)
                Button("앱 다시 시작") { access.restart() }
                    .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundColor(ink)
                    .disabled(access.isChecking || access.isRestarting)
            }
        }
        .padding(36).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(scheme == .dark ? Color(nsColor: .windowBackgroundColor) : Color(red: 0.95, green: 0.97, blue: 0.94))
    }
}
