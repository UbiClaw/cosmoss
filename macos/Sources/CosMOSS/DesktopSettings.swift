import AppKit
import AppUpdates
import SwiftUI

@MainActor
enum TextSaveFolder {
    static let preferenceKey = "cosmoss.defaultTextSaveDirectory"

    static func url(for path: String?) -> URL {
        if let path, !path.isEmpty { return URL(fileURLWithPath: path, isDirectory: true) }
        return FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads", isDirectory: true)
    }

    static var current: URL { url(for: UserDefaults.standard.string(forKey: preferenceKey)) }

    static func choose(completion: @escaping (URL?, String?) -> Void) {
        let panel = NSOpenPanel()
        panel.title = "기본 저장 폴더 선택"
        panel.prompt = "이 폴더 사용"
        panel.directoryURL = current
        panel.canCreateDirectories = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.begin { result in
            guard result == .OK, let selected = panel.url else { completion(nil, nil); return }
            guard FileManager.default.isWritableFile(atPath: selected.path) else {
                completion(nil, "선택한 폴더에 저장할 권한이 없습니다. 다른 폴더를 선택해 주세요.")
                return
            }
            UserDefaults.standard.set(selected.path, forKey: preferenceKey)
            completion(selected, nil)
        }
    }
}

enum DesktopAppearance {
    static let darkKey = "cosmoss.appearance.dark"

    // These swatches reflect the device column and review panel in styles.css.
    static let lightPreview = AppearancePreviewColors(
        sidebar: Color(red: 241/255, green: 245/255, blue: 238/255), canvas: .white,
        ink: Color(red: 25/255, green: 35/255, blue: 28/255),
        rule: Color(red: 220/255, green: 229/255, blue: 216/255),
        accent: Color(red: 31/255, green: 194/255, blue: 123/255))
    static let darkAccent = Color(red: 101/255, green: 218/255, blue: 160/255)
    static let darkPreview = AppearancePreviewColors(
        sidebar: Color(red: 27/255, green: 27/255, blue: 29/255),
        canvas: Color(red: 34/255, green: 34/255, blue: 36/255),
        ink: Color(red: 241/255, green: 241/255, blue: 243/255),
        rule: Color(red: 69/255, green: 69/255, blue: 73/255),
        accent: darkAccent)

    @MainActor static func apply(_ dark: Bool?) {
        NSApp.appearance = ProductAppearance(dark: dark).appKitAppearance
    }
}

struct DesktopSettings: View {
    @AppStorage(DesktopAppearance.darkKey) private var dark: Bool?
    @ObservedObject var updates: UpdateController
    @ObservedObject var access: FullDiskAccessGate
    let recheck: () async -> Void
    @AppStorage(TextSaveFolder.preferenceKey) private var path = ""
    @State private var permission: Bool?
    @State private var folderError: String?
    @State private var format = "txt"
    @State private var provider = "codex"
    @State private var workflowReady = false

    var body: some View {
        ProductSettings("cosMOSS", slug: "cosmoss",
                        automatic: Binding(get: { updates.automaticallyChecksForUpdates }, set: updates.setAutomaticChecks),
                        available: !updates.isDevelopmentBuild, check: updates.checkForUpdates,
                        permissionKeywords: "전체 디스크 접근 음성 메모 다운로드",
                        restoreGeneral: { dark = nil }, panes: [
            ProductSettingsPane("files", "전사 및 저장", symbol: "folder.fill",
                                summary: "기본 저장 폴더와 전사 파일 형식을 선택합니다.",
                                keywords: "폴더 위치 전사 파일 형식 TXT SRT VTT 자막") { fileSettings },
            ProductSettingsPane("ai", "AI 요약", symbol: "sparkles",
                                summary: "전사문을 요약할 AI 제공자를 선택합니다.",
                                keywords: "AI Claude Codex 제공자 모델 추론 프롬프트 CLI") { summarySettings },
        ]) {
            ProductSettingsGroup {
                ProductAppearancePicker(dark: $dark, lightPreview: DesktopAppearance.lightPreview, darkPreview: DesktopAppearance.darkPreview)
            }
        } permissions: {
            PermissionGuide("전체 디스크 접근 권한",
                            reason: "음성 메모를 불러오고 기본 저장 폴더의 파일을 읽고 쓰는 데 사용해요.") {
                if let permission {
                    ProductSettingsStatus(permission ? "허용됨" : "허용 필요", state: permission ? .ready : .needsAttention)
                } else {
                    ProductSettingsStatus("확인 중…", state: .checking)
                }
            } actions: {
                Button("시스템 설정 열기") {
                    _ = FullDiskAccessAssistant.shared.present(relativeTo: NSApp.keyWindow) {
                        Task { await refreshPermission() }
                    }
                }
                Button("다시 확인") { Task { await refreshPermission() } }
            }
            .task { await refreshPermission() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                Task { await refreshPermission() }
            }
        }
        .onChange(of: dark) { DesktopAppearance.apply($0) }
        .alert("설정", isPresented: Binding(get: { folderError != nil }, set: { if !$0 { folderError = nil } })) {
            Button("확인") { folderError = nil }
        } message: { Text(folderError ?? "") }
    }

    private var fileSettings: some View {
        Group {
            ProductSettingsGroup {
                SaveFolderControls(path: TextSaveFolder.url(for: path).path, choose: chooseFolder) {
                    if !NSWorkspace.shared.open(TextSaveFolder.url(for: path)) { folderError = "저장 폴더를 열 수 없습니다." }
                }
            }
            ProductSettingsGroup("전사 파일") {
                Picker("기본 형식", selection: Binding(get: { format }, set: { applyWorkflowSetting("output-format", $0) })) {
                    Text("텍스트 (.txt)").tag("txt")
                    Text("자막 (.srt)").tag("srt")
                    Text("웹 자막 (.vtt)").tag("vtt")
                }
                .disabled(!workflowReady)
            }
        }
        .task { readWorkflowSettings() }
    }

    private var summarySettings: some View {
        ProductSettingsGroup {
            Picker("AI 제공자", selection: Binding(get: { provider }, set: { applyWorkflowSetting("summary-provider", $0) })) {
                Text("Codex").tag("codex")
                Text("Claude").tag("claude")
            }
            .disabled(!workflowReady)
            Button("작업 화면에서 모델 및 프롬프트 설정") {
                guard let webView = BackendController.shared.webView else { return }
                webView.window?.makeKeyAndOrderFront(nil)
                webView.evaluateJavaScript("document.getElementById('summary-provider')?.focus()")
            }
            .disabled(!workflowReady)
        }
        .task { readWorkflowSettings() }
    }

    private func readWorkflowSettings() {
        guard let webView = BackendController.shared.webView else { workflowReady = false; return }
        webView.callAsyncJavaScript("return ['output-format', 'summary-provider'].map(id => document.getElementById(id)?.value);",
                                    arguments: [:], in: nil, in: .page) { result in
            guard case .success(let values as [String]) = result, values.count == 2 else { return }
            format = values[0]; provider = values[1]; workflowReady = true
        }
    }

    private func applyWorkflowSetting(_ control: String, _ value: String) {
        guard let webView = BackendController.shared.webView else { return }
        webView.callAsyncJavaScript("""
            const setting = document.getElementById(control);
            if (!setting || setting.disabled || !Array.from(setting.options).some(option => option.value === value)) return false;
            setting.value = value;
            setting.dispatchEvent(new Event('change', { bubbles: true }));
            return true;
            """, arguments: ["control": control, "value": value], in: nil, in: .page) { result in
            if case .success(let applied as Bool) = result, applied {
                if control == "output-format" { format = value } else { provider = value }
            } else {
                folderError = "작업 화면이 준비된 뒤 다시 시도해 주세요."
            }
        }
    }

    @MainActor
    private func refreshPermission() async {
        // The startup gate stays open during ongoing jobs. Report current authorization
        // independently so a settings refresh cannot interrupt recording or transcription.
        let allowed = await Task.detached { FullDiskAccessGate.probeAuthorization() }.value
        permission = allowed
        if allowed && !access.isReady { await recheck() }
    }

    private func chooseFolder() {
        if let webView = BackendController.shared.webView {
            // Use the workspace's normal change path to flush edits before switching libraries.
            webView.callAsyncJavaScript("await window.changeSaveLocation(); return true;",
                                        arguments: [:], in: nil, in: .page) { result in
                if case .failure = result { folderError = "작업 화면이 준비된 뒤 다시 시도해 주세요." }
            }
        } else {
            TextSaveFolder.choose { _, error in folderError = error }
        }
    }
}
