import AppKit
import SwiftUI

public struct ProductSettingsPane: Identifiable {
    public let id: String
    let title: String
    let symbol: String
    let summary: String
    let keywords: String
    let restore: (() -> Void)?
    let content: AnyView

    public init<Content: View>(_ id: String, _ title: String, symbol: String,
                               summary: String = "", keywords: String = "", restore: (() -> Void)? = nil,
                               @ViewBuilder content: () -> Content) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.summary = summary
        self.keywords = keywords
        self.restore = restore
        self.content = AnyView(content())
    }
}

public struct ProductSettingsGroup<Content: View>: View {
    private let title: String?
    private let content: Content

    public init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    public var body: some View {
        Section {
            content
        } header: {
            if let title { Text(title) }
        }
    }
}

public struct ProductSettingsSwitch: View {
    private let title: String
    @Binding private var isOn: Bool

    public init(_ title: String, isOn: Binding<Bool>) {
        self.title = title
        self._isOn = isOn
    }

    public var body: some View {
        Toggle(title, isOn: $isOn)
    }
}

public struct ProductUpdateFallback {
    let checking: Bool
    let status: String
    let latestVersion: String?
    let releaseURL: URL?
    let lastChecked: Date?
    let check: () -> Void

    public init(checking: Bool, status: String, latestVersion: String?, releaseURL: URL?,
                lastChecked: Date?, check: @escaping () -> Void) {
        self.checking = checking
        self.status = status
        self.latestVersion = latestVersion
        self.releaseURL = releaseURL
        self.lastChecked = lastChecked
        self.check = check
    }
}

public struct ProductSettings<General: View, Permissions: View>: View {
    private static var updatesID: String { "updates" }
    private static var developerID: String { "developer" }
    private let name: String
    private let slug: String
    private let automatic: Binding<Bool>
    private let available: Bool
    private let install: () -> Void
    private let fallback: ProductUpdateFallback?
    private let general: General
    private let permissions: Permissions
    private let generalKeywords: String
    private let permissionKeywords: String
    private let restoreGeneral: (() -> Void)?
    private let extra: [ProductSettingsPane]

    @ObservedObject private var updates = ProductUpdateStatus.shared
    @Environment(\.colorScheme) private var scheme
    @State private var selection = "general"
    @State private var back: [String] = []
    @State private var forward: [String] = []
    @State private var query = ""

    public init(_ name: String, slug: String, automatic: Binding<Bool>, available: Bool = true,
                check: @escaping () -> Void, fallback: ProductUpdateFallback? = nil, generalKeywords: String = "화면 모드 시스템 라이트 다크 appearance theme",
                permissionKeywords: String = "보안 시스템 설정 privacy access",
                restoreGeneral: (() -> Void)? = nil, panes: [ProductSettingsPane] = [],
                @ViewBuilder general: () -> General, @ViewBuilder permissions: () -> Permissions) {
        self.name = name
        self.slug = slug
        self.automatic = automatic
        self.available = available
        self.install = check
        self.fallback = fallback
        self.generalKeywords = generalKeywords
        self.permissionKeywords = permissionKeywords
        self.restoreGeneral = restoreGeneral
        self.extra = panes
        self.general = general()
        self.permissions = permissions()
    }

    private var version: String? { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String }
    private var releaseHistory: URL {
        URL(string: "https://github.com/UbiClaw/\(slug)/releases")!
    }
    private var groups: [[ProductSettingsPane]] {
        [
            [
                ProductSettingsPane("general", "일반", symbol: "gearshape.fill",
                                    summary: "앱의 화면 모드와 기본 동작을 설정합니다.",
                                    keywords: generalKeywords + " 글자 글꼴 크기 화면 확대 축소 text font size zoom",
                                    restore: restoreGeneral) {
                    general
                    ProductSettingsGroup("글자 크기") { ProductInterfaceSizeControl() }
                },
                ProductSettingsPane(Self.updatesID, "업데이트", symbol: "arrow.down.circle.fill",
                                    summary: "\(name)의 새 버전을 확인합니다. 설치는 사용자가 선택할 때 진행됩니다.",
                                    keywords: "새 버전 소프트웨어 설치 릴리스 자동 확인 update release version") { updatePane },
            ],
            [ProductSettingsPane("permissions", "권한", symbol: "lock.shield.fill",
                                 summary: "앱에 필요한 macOS 접근 권한을 확인합니다.",
                                 keywords: permissionKeywords) { permissions }] + extra,
            [ProductSettingsPane(Self.developerID, "개발자 정보", symbol: "person.crop.circle.fill",
                                 keywords: "Jeonghoon Park 다른 앱 소스 코드 저장소 커피 GitHub about developer repository coffee") {
                ProductDeveloperSettings(slug: slug)
            }],
        ]
    }

    private var active: ProductSettingsPane {
        let panes = groups
        return panes.joined().first { $0.id == selection } ?? panes[0][0]
    }

    private var localFeed: ProductUpdateFallback? { updates.canCheckInline ? nil : fallback }
    private var release: ProductUpdateStatus.Release? {
        if let localFeed {
            return localFeed.latestVersion.map { .init(version: $0, notes: nil, url: localFeed.releaseURL) }
        }
        return updates.release
    }
    private var hasUpdate: Bool { release != nil && available }
    private var lastChecked: Date? { localFeed?.lastChecked ?? updates.lastChecked }

    public var body: some View {
        NavigationSplitView {
            sidebar
                .frame(width: 220)
                .navigationSplitViewColumnWidth(220)
                .modifier(HideSettingsSidebarToggle())
        } detail: {
            let pane = active
            Form {
                ProductSettingsPaneHeader(pane: pane, icon: paneIcon(pane, size: 52))
                pane.content
                if let restore = pane.restore {
                    Section {
                        HStack {
                            Spacer()
                            Button("기본값으로 복원", action: restore)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .id(pane.id)
            .toolbar {
                ToolbarItem(placement: .navigation) { historyButtons }
            }
            .modifier(ProductSettingsScrollEdgeToolbar(title: pane.title))
        }
        .searchable(text: $query, placement: .sidebar, prompt: "검색")
        .frame(minWidth: ProductSettingsWindow.minimumSize.width,
               minHeight: ProductSettingsWindow.minimumSize.height)
    }

    private var sidebar: some View {
        let searching = !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let visibleGroups = groups.map { $0.filter(matches) }
        let current = Binding<String?>(
            get: { selection },
            set: { if let next = $0 { open(next) } }
        )
        return List(selection: current) {
            if !searching {
                Section {
                    appRow
                    if hasUpdate {
                        Button { open(Self.updatesID) } label: {
                            HStack {
                                Text("새 업데이트 있음")
                                Spacer(minLength: 4)
                                updateBadge
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            sidebarSection(visibleGroups[0])
            sidebarSection(visibleGroups[1])
            sidebarSection(visibleGroups[2])
            if searching && visibleGroups.allSatisfy(\.isEmpty) {
                Text("검색 결과 없음")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
            }
        }
    }

    @ViewBuilder
    private func sidebarSection(_ panes: [ProductSettingsPane]) -> some View {
        if !panes.isEmpty {
            Section {
                ForEach(panes) { pane in
                    HStack {
                        Label { Text(pane.title) } icon: { paneIcon(pane, size: 20) }
                        if pane.id == Self.updatesID && hasUpdate {
                            Spacer(minLength: 4)
                            updateBadge.accessibilityLabel("새 업데이트 있음")
                        }
                    }
                    .tag(pane.id)
                }
            }
        }
    }

    private var appRow: some View {
        Button { open(Self.updatesID) } label: {
            HStack(spacing: 10) {
                appIcon(size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.headline)
                    Text(version.map { "버전 \($0)" } ?? "개발 빌드")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("업데이트 설정 열기")
    }

    private var updateBadge: some View {
        Text("1")
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .frame(minWidth: 18, minHeight: 18)
            .background(.red, in: Circle())
    }

    private var historyButtons: some View {
        ControlGroup {
            Button("뒤로", systemImage: "chevron.left", action: goBack)
                .keyboardShortcut("[", modifiers: .command)
                .help("뒤로")
                .disabled(back.isEmpty)
            Button("앞으로", systemImage: "chevron.right", action: goForward)
                .keyboardShortcut("]", modifiers: .command)
                .help("앞으로")
                .disabled(forward.isEmpty)
        }
        .controlGroupStyle(.navigation)
    }

    private var updatePane: some View {
        Group {
            Section { updateStatus }

            if let release, available, release.notes != nil || release.url != nil {
                Section("\(release.version)의 변경 사항") {
                    if let notes = release.notes {
                        ProductSettingsReleaseNotes(markdown: notes)
                    }
                    if let url = release.url {
                        Link("GitHub에서 보기", destination: url)
                    }
                }
            }

            Section {
                LabeledContent("설치된 버전", value: version.map { "\(name) \($0)" } ?? "개발 빌드")
                VStack(alignment: .leading, spacing: 4) {
                    Toggle(AppMenuText.automatic, isOn: automatic)
                        .accessibilityIdentifier("automatic-update-checks").disabled(!available)
                    if available {
                        Text("하루에 한 번 새 버전을 확인합니다.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } footer: {
                Link("모든 릴리스 보기", destination: releaseHistory)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
            }
        }
        .onAppear {
            if available, automatic.wrappedValue, updates.needsInitialCheck {
                if let localFeed {
                    if localFeed.lastChecked == nil && !localFeed.checking { localFeed.check() }
                } else {
                    updates.check()
                }
            }
        }
    }

    @ViewBuilder private var updateStatus: some View {
        if !available {
            statusRow("이 빌드에서 업데이트를 설치할 수 없어요", icon: "info.circle.fill", tint: .secondary) {
                Link("릴리스 보기", destination: releaseHistory)
            }
        } else if (localFeed?.checking ?? updates.isChecking) {
            HStack {
                Text("업데이트 확인 중…")
                Spacer()
                ProgressView().controlSize(.small)
            }
        } else if let release = release {
            HStack(spacing: 12) {
                appIcon(size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(name) \(release.version)").font(.headline)
                    Text(version.map { "새 버전이 있습니다. 현재 버전은 \($0)입니다." } ?? "새 버전이 있습니다.")
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                Button(localFeed == nil ? "지금 업데이트" : "릴리스 열기", action: install).buttonStyle(.borderedProminent)
            }
        } else {
            statusRow(localFeed?.status ?? updates.title,
                      icon: localFeed == nil && !updates.needsInitialCheck ? updates.symbol : nil,
                      tint: updates.hasError ? .orange : .green,
                      detail: lastChecked.map { "마지막 확인 \($0.formatted(.dateTime.weekday(.abbreviated).hour().minute()))" }
                          ?? (automatic.wrappedValue ? nil : "자동 확인이 꺼져 있습니다.")) {
                Button(updates.hasError ? "다시 확인" : "지금 확인") {
                    if let localFeed { localFeed.check() }
                    else if updates.canCheckInline { updates.check() }
                    else { install() }
                }
            }
        }
    }

    private func statusRow<Accessory: View>(_ title: String, icon: String?, tint: Color, detail: String? = nil,
                                           @ViewBuilder accessory: () -> Accessory) -> some View {
        HStack(spacing: 10) {
            if let icon {
                Image(systemName: icon).font(.title2).foregroundStyle(tint).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail {
                    Text(detail)
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 12)
            accessory()
        }
    }

    private func matches(_ pane: ProductSettingsPane) -> Bool {
        let words = (pane.title + " " + pane.keywords).split { $0.isWhitespace || $0 == "-" }
        return query.split { $0.isWhitespace || $0 == "-" }.allSatisfy { term in
            words.contains { $0.range(of: term, options: [.caseInsensitive, .diacriticInsensitive, .anchored]) != nil }
        }
    }

    private func open(_ id: String) {
        guard id != selection else { return }
        back.append(selection)
        forward.removeAll()
        selection = id
    }

    private func goBack() {
        guard let previous = back.popLast() else { return }
        forward.append(selection)
        selection = previous
    }

    private func goForward() {
        guard let next = forward.popLast() else { return }
        back.append(selection)
        selection = next
    }

    private func appIcon(size: CGFloat) -> some View {
        Image(nsImage: NSApplication.shared.applicationIconImage)
            .resizable().interpolation(.high).frame(width: size, height: size).accessibilityHidden(true)
    }

    private func paneIcon(_ pane: ProductSettingsPane, size: CGFloat) -> some View {
        let tile = RoundedRectangle(cornerRadius: size * 0.235, style: .continuous)
        let dark = scheme == .dark
        let colors: [UInt32]
        switch pane.id {
        case "general":
            colors = [0xAFB5C0, 0x626876]
        case Self.updatesID:
            colors = [0x74EBB8, 0x12B091]
        case "permissions":
            colors = [0xFFD84D, 0xFF8A3D]
        case Self.developerID:
            colors = [0xAFB5C0, 0x626876]
        default:
            switch extra.firstIndex(where: { $0.id == pane.id }) {
            case 0: colors = [0x7CC8FF, 0x3A82F2]
            case 1: colors = [0xBBAFFF, 0x7462EC]
            default: colors = [0xFFC94A, 0xFF6F8E, 0x8D6FF2]
            }
        }
        return tile
            .fill(.linearGradient(colors: dark ? [Color(white: 0.31), Color(white: 0.23)]
                                              : [.white, Color(settingsHex: 0xF0F1F6)],
                                  startPoint: .top, endPoint: .bottom))
            .overlay(tile.strokeBorder(.primary.opacity(dark ? 0.14 : 0.09), lineWidth: max(0.5, size / 60)))
            .overlay {
                Image(systemName: pane.symbol)
                    .font(.system(size: size * 0.48, weight: .bold))
                    .foregroundStyle(.linearGradient(colors: colors.map(Color.init(settingsHex:)), startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(dark ? 0.35 : 0.10), radius: size * 0.06, y: size * 0.03)
            .accessibilityHidden(true)
    }
}

private struct ProductDeveloperSettings: View {
    let slug: String
    @State private var showsCoffeeReply = false

    private var repository: URL {
        URL(string: "https://github.com/UbiClaw/\(slug)")!
    }

    var body: some View {
        ProductSettingsGroup {
            Text("Jeonghoon Park").font(.headline)
            Link(destination: URL(string: "https://ubiclaw.pages.dev/app/")!) {
                HStack {
                    Label("이 개발자의 다른 앱", systemImage: "square.grid.2x2")
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
        }
        ProductSettingsGroup {
            LabeledContent("소스 코드") {
                Link(destination: repository) {
                    HStack(spacing: 5) {
                        Text("GitHub")
                        Image(systemName: "arrow.up.right").font(.caption).accessibilityHidden(true)
                    }
                }
            }
            Button {
                showsCoffeeReply.toggle()
            } label: {
                HStack {
                    Label("개발자에게 커피 사주기", systemImage: "cup.and.saucer")
                    Spacer()
                    Image(systemName: showsCoffeeReply ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(showsCoffeeReply ? "펼쳐짐" : "접힘")
            if showsCoffeeReply {
                VStack(alignment: .leading, spacing: 5) {
                    Text("마음만 받겠습니다").font(.headline)
                    Text("지갑 지키세요.").foregroundStyle(.secondary)
                    Link("Pull request는 환영입니다.", destination: repository.appendingPathComponent("pulls"))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

private extension Color {
    init(settingsHex hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

private struct ProductSettingsReleaseNotes: View {
    let markdown: String

    var body: some View {
        let lines = markdown.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("# ") }
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                if line.hasPrefix("#") {
                    Text(inline(line.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)))
                        .font(.headline)
                        .padding(.top, 4)
                } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("•")
                        Text(inline(String(line.dropFirst(2))))
                    }
                } else {
                    Text(inline(line))
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .textSelection(.enabled)
        .environment(\.openURL, OpenURLAction { url in
            ["https", "http"].contains(url.scheme?.lowercased() ?? "") ? .systemAction : .discarded
        })
    }

    private func inline(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }
}

private struct ProductSettingsPaneHeader<Icon: View>: View {
    let pane: ProductSettingsPane
    let icon: Icon
    @Environment(\.productSettingsReportTitleTop) private var reportTitleTop

    var body: some View {
        Section {
            VStack(spacing: 6) {
                icon.padding(.bottom, 4)
                Text(pane.title)
                    .font(.title.bold())
                    .accessibilityAddTraits(.isHeader)
                    .onGeometryChange(for: CGFloat.self) { geometry in
                        if #available(macOS 26, *) { geometry.frame(in: .scrollView).minY } else { .infinity }
                    } action: { reportTitleTop($0) }
                if !pane.summary.isEmpty {
                    Text(pane.summary)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
        }
    }
}

private struct ProductSettingsTitleTopKey: EnvironmentKey {
    static let defaultValue: (CGFloat) -> Void = { _ in }
}

private extension EnvironmentValues {
    var productSettingsReportTitleTop: (CGFloat) -> Void {
        get { self[ProductSettingsTitleTopKey.self] }
        set { self[ProductSettingsTitleTopKey.self] = newValue }
    }
}

private struct ProductSettingsScrollEdgeToolbar: ViewModifier {
    let title: String
    @State private var scrolled = false
    @State private var titleTop = CGFloat.infinity

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            content
                .scrollEdgeEffectStyle(scrolled ? .hard : nil, for: .top)
                .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 0.5 } action: { _, now in
                    scrolled = now
                }
                .environment(\.productSettingsReportTitleTop) { titleTop = $0 }
                .navigationTitle(title)
                .toolbar(removing: titleTop <= 4 ? nil : .title)
                .onChange(of: title) { _, _ in
                    scrolled = false
                    titleTop = .infinity
                }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

private struct HideSettingsSidebarToggle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 14.0, *) {
            content.toolbar(removing: .sidebarToggle)
        } else {
            content
        }
    }
}
