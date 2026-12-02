import SwiftUI

/// Brings the app's shared settings window forward.
public struct ProductSettingsButton: View {
    private let title: String
    private let action: () -> Void

    public init(_ appName: String, title: String? = nil, action: @escaping () -> Void) {
        self.title = title ?? "\(appName) 설정"
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: "gearshape")
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(title)
        .help("\(title) (⌘,)")
    }
}
