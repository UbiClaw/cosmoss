import AppKit
import SwiftUI

public enum ProductInterfaceSize: Int, CaseIterable {
    case smallest = 80
    case small = 90
    case standard = 100
    case large = 110
    case larger = 120
    case largest = 130

    public static let preferenceKey = "productInterfaceSizePercent"
    public var factor: CGFloat { CGFloat(rawValue) / 100 }

    public static var current: Self {
        Self(rawValue: UserDefaults.standard.integer(forKey: preferenceKey)) ?? .standard
    }
}

public extension View {
    /// Scale the controls and give the content the matching logical space to lay itself out.
    func productInterfaceScale() -> some View {
        modifier(ProductInterfaceScaleModifier())
    }

    func productMinimumWindowSize(width: CGFloat, height: CGFloat) -> some View {
        frame(minWidth: width, minHeight: height)
            .background {
                ProductWindowMinimumSize(size: CGSize(width: width, height: height))
                    .frame(width: 0, height: 0)
                    .accessibilityHidden(true)
            }
    }
}

private struct ProductWindowMinimumSize: NSViewRepresentable {
    let size: CGSize

    func makeNSView(context: Context) -> Marker { Marker() }

    func updateNSView(_ marker: Marker, context: Context) {
        marker.minimum = size
        marker.applyMinimum()
    }

    final class Marker: NSView {
        var minimum: CGSize = .zero

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            applyMinimum()
        }

        func applyMinimum() {
            // SwiftUI registers its window constraints during layout. Apply the
            // scaled content minimum once that layout pass has finished.
            DispatchQueue.main.async { [weak self] in
                guard let self, let window, minimum.width > 0 else { return }
                window.contentMinSize = minimum
                let content = window.contentRect(forFrameRect: window.frame).size
                let fitted = CGSize(width: max(content.width, minimum.width), height: max(content.height, minimum.height))
                if fitted != content { window.setContentSize(fitted) }
            }
        }
    }
}

private struct ProductInterfaceScaleModifier: ViewModifier {
    @AppStorage(ProductInterfaceSize.preferenceKey) private var size = ProductInterfaceSize.standard

    func body(content: Content) -> some View {
        InterfaceScaleLayout(factor: size.factor) {
            content.scaleEffect(size.factor, anchor: .topLeading)
        }
    }
}

private struct InterfaceScaleLayout: Layout {
    let factor: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let size = content.sizeThatFits(unscaled(proposal))
        return CGSize(width: size.width * factor, height: size.height * factor)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: unscaled(.init(bounds.size)))
    }

    private func unscaled(_ proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: proposal.width.map { $0 / factor }, height: proposal.height.map { $0 / factor })
    }
}

struct ProductInterfaceSizeControl: View {
    @AppStorage(ProductInterfaceSize.preferenceKey) private var selection = ProductInterfaceSize.standard

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("글자와 버튼이 함께 바뀝니다.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 8)
                Button("기본 크기로 되돌리기") { selection = .standard }
                    .font(.callout)
                    .disabled(selection == .standard)
                    .accessibilityIdentifier("reset-interface-size")
            }

            InterfaceScaleLayout(factor: selection.factor) {
                HStack(spacing: 10) {
                    Image(systemName: "textformat.size")
                        .font(.title3.weight(.medium))
                        .foregroundStyle(.tint)
                    Text("글자 크기 미리보기")
                        .font(.headline)
                    Spacer(minLength: 8)
                    Label("열기", systemImage: "arrow.up.right")
                        .font(.callout.weight(.medium))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                }
                .scaleEffect(selection.factor, anchor: .topLeading)
            }
            .padding(.horizontal, 12)
            .frame(height: 58)
            .background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10))
            .accessibilityHidden(true)

            Picker("글자 크기", selection: $selection) {
                ForEach(ProductInterfaceSize.allCases, id: \.self) { size in
                    Text("\(size.rawValue)%").tag(size)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityIdentifier("interface-size")
        }
    }
}
