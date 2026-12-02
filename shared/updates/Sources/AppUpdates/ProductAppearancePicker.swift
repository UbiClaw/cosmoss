import SwiftUI

public struct AppearancePreviewColors {
    let sidebar: Color
    let canvas: Color
    let ink: Color
    let rule: Color
    let accent: Color

    public init(sidebar: Color, canvas: Color, ink: Color, rule: Color, accent: Color) {
        self.sidebar = sidebar
        self.canvas = canvas
        self.ink = ink
        self.rule = rule
        self.accent = accent
    }
}

public enum ProductAppearance: String, CaseIterable {
    case system, light, dark

    public init(dark: Bool?) {
        self = dark.map { $0 ? .dark : .light } ?? .system
    }

    private var darkPreference: Bool? {
        self == .system ? nil : self == .dark
    }

    public var colorScheme: ColorScheme? {
        darkPreference.map { $0 ? .dark : .light }
    }

    public var appKitAppearance: NSAppearance? {
        darkPreference.flatMap { NSAppearance(named: $0 ? .darkAqua : .aqua) }
    }

    fileprivate var title: String {
        switch self {
        case .system: return "시스템 설정 따르기"
        case .light: return "라이트 모드"
        case .dark: return "다크 모드"
        }
    }

    fileprivate static func binding(_ dark: Binding<Bool?>) -> Binding<Self> {
        Binding(get: { Self(dark: dark.wrappedValue) },
                set: { dark.wrappedValue = $0.darkPreference })
    }
}

public struct ProductAppearancePicker: View {
    @Binding private var selection: ProductAppearance
    private let lightPreview: AppearancePreviewColors
    private let darkPreview: AppearancePreviewColors

    public init(selection: Binding<ProductAppearance>, lightPreview: AppearancePreviewColors, darkPreview: AppearancePreviewColors) {
        _selection = selection
        self.lightPreview = lightPreview
        self.darkPreview = darkPreview
    }

    public init(dark: Binding<Bool?>, lightPreview: AppearancePreviewColors, darkPreview: AppearancePreviewColors) {
        self.init(selection: ProductAppearance.binding(dark), lightPreview: lightPreview, darkPreview: darkPreview)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("화면 모드").font(.headline).accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) {
                ForEach(ProductAppearance.allCases, id: \.self) { mode in
                    choice(mode)
                }
            }
        }
    }

    private func sample(_ scheme: ColorScheme, _ colors: AppearancePreviewColors) -> some View {
        HStack(spacing: 0) {
            colors.sidebar
                .frame(width: 27)
                .overlay(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 2).fill(colors.accent)
                        .frame(width: 10, height: 10).padding(7)
                }
            VStack(alignment: .leading, spacing: 6) {
                Capsule().fill(colors.ink).frame(maxWidth: 36).frame(height: 4)
                Capsule().fill(colors.rule).frame(height: 3)
                Capsule().fill(colors.rule).frame(maxWidth: 50).frame(height: 3)
            }
            .padding(.horizontal, 9)
        }
        .frame(height: 53)
        .background(colors.canvas)
        .environment(\.colorScheme, scheme)
    }

    private func choice(_ mode: ProductAppearance) -> some View {
        let selected = selection == mode
        let indicator = selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary)
        return Button {
            selection = mode
        } label: {
            VStack(spacing: 0) {
                switch mode {
                case .system:
                    sample(.light, lightPreview)
                        .overlay {
                            sample(.dark, darkPreview)
                                .mask { HStack(spacing: 0) { Color.clear; Color.black } }
                        }
                case .light: sample(.light, lightPreview)
                case .dark: sample(.dark, darkPreview)
                }
                HStack(spacing: 4) {
                    Text(mode.title).font(.callout.weight(.medium)).lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(indicator)
                }
                .padding(.horizontal, 8).frame(height: 31)
                .background(.primary.opacity(0.05))
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(selected ? indicator : AnyShapeStyle(.secondary.opacity(0.35)), lineWidth: selected ? 2 : 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(mode.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
