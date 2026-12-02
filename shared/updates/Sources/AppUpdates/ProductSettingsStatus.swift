import SwiftUI

/// Displays the status reported by an app, including limited access and pending checks.
public struct ProductSettingsStatus: View {
    public enum State {
        case ready, limited, needsAttention, unavailable, checking

        fileprivate var symbol: String {
            switch self {
            case .ready: "checkmark.circle"
            case .limited: "circle.lefthalf.filled"
            case .needsAttention: "exclamationmark.circle"
            case .unavailable: "minus.circle"
            case .checking: "clock"
            }
        }
    }

    private let text: String
    private let state: State

    public init(_ text: String, state: State) {
        self.text = text
        self.state = state
    }

    public var body: some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: state.symbol).accessibilityHidden(true)
        }
        .labelStyle(.titleAndIcon)
        .font(.callout)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}
