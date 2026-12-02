import AppKit
import SwiftUI

public enum AppMenuText {
    public static let check = "업데이트 확인…"
    public static let automatic = "새 버전 자동 알림"
    public static let settings = "설정…"
}

public struct UpdateSettingsControls: View {
    @Binding private var automatic: Bool
    private let check: () -> Void
    private let available: Bool

    public init(automatic: Binding<Bool>, available: Bool = true, check: @escaping () -> Void) {
        _automatic = automatic
        self.available = available
        self.check = check
    }

    public var body: some View {
        Toggle(AppMenuText.automatic, isOn: $automatic)
            .accessibilityIdentifier("automatic-update-checks")
            .disabled(!available)
        Button(AppMenuText.check, action: check)
            .disabled(!available)
    }
}

public struct ProductCommands: Commands {
    private let slug: String
    private let check: () -> Void
    private let settings: () -> Void

    public init(slug: String, settings: @escaping () -> Void, check: @escaping () -> Void) {
        self.slug = slug
        self.check = check
        self.settings = settings
    }

    public var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button(AppMenuText.check, action: check)
        }
        CommandGroup(replacing: .appSettings) {
            Button(AppMenuText.settings, action: settings)
                .keyboardShortcut(",", modifiers: .command)
        }
        CommandGroup(after: .help) {
            Button("웹사이트 열기") { ProductSupport.openWebsite(slug) }
            Button("문제 제보…") { ProductSupport.openContact() }
        }
    }
}

@MainActor
public enum ProductSupport {
    public static func openWebsite(_ slug: String) {
        if let url = URL(string: "https://ubiclaw.pages.dev/app/\(slug)/") {
            NSWorkspace.shared.open(url)
        }
    }

    public static func openContact() {
        if let url = URL(string: "mailto:hoonably@unist.ac.kr") {
            NSWorkspace.shared.open(url)
        }
    }
}

public struct SaveFolderControls: View {
    private let path: String
    private let choose: () -> Void
    private let reveal: () -> Void

    public init(path: String, choose: @escaping () -> Void, reveal: @escaping () -> Void) {
        self.path = path
        self.choose = choose
        self.reveal = reveal
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("기본 저장 폴더", systemImage: "folder")
                .font(.callout.weight(.medium))
            Text(path)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(path)
                .accessibilityValue(path)
            HStack {
                Button("변경…", action: choose)
                Button("Finder에서 보기", action: reveal)
            }
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

public struct ProductSetupHeader: View {
    private let title: String
    private let subtitle: String?
    private let symbol: String?
    private let prominent: Bool

    public init(_ title: String, subtitle: String? = nil, symbol: String? = nil, prominent: Bool = false) {
        self.title = title
        self.subtitle = subtitle
        self.symbol = symbol
        self.prominent = prominent
    }

    public var body: some View {
        HStack(alignment: .top, spacing: prominent ? 14 : 8) {
            if prominent, let symbol {
                Image(systemName: symbol)
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .frame(width: 46, height: 46)
                    .background(.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: prominent ? 6 : 8) {
                HStack(spacing: 6) {
                    if !prominent, let symbol {
                        Image(systemName: symbol).accessibilityHidden(true)
                    }
                    Text(title).accessibilityAddTraits(.isHeader)
                }
                .font(prominent ? .title2.weight(.semibold) : .headline)
                if let subtitle {
                    Text(subtitle)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

public struct PermissionGuide<Details: View, Actions: View>: View {
    private let title: String
    private let reason: String
    private let details: Details
    private let actions: Actions

    public init(_ title: String, reason: String, @ViewBuilder details: () -> Details,
                @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.reason = reason
        self.details = details()
        self.actions = actions()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ProductSetupHeader(title, subtitle: reason, symbol: "lock.shield")
            details
            HStack(spacing: 8) { actions }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
