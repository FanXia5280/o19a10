import SwiftUI

/// iOS 26 使用系统 Liquid Glass；旧系统遵循原生 Material 降级，不做假玻璃位图。
enum Theme {
    static let accent = Color(light: 0x285C32, dark: 0xB5F269)
    static let lime = Color(hex: 0xC9F58A)
    static let ink = Color(hex: 0x193523)
    static let background = Color(light: 0xF6F7F2, dark: 0x101511)
    static let card = Color(light: 0xFFFFFF, dark: 0x1C251F)
    static let secondary = Color(light: 0x697269, dark: 0xA2B2A6)
    static let palette: [Color] = [
        Color(hex: 0xD6EBB8), Color(hex: 0xC8E5EB), Color(hex: 0xF5DBB6),
        Color(hex: 0xDDD4F1), Color(hex: 0xF3CFCB), Color(hex: 0xC9DDD2)
    ]
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 255) / 255,
                  green: Double((hex >> 8) & 255) / 255,
                  blue: Double(hex & 255) / 255, opacity: 1)
    }

    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((value >> 16) & 255) / 255,
                           green: CGFloat((value >> 8) & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: 1)
        })
    }
}

private struct GlassSurface: ViewModifier {
    var radius: CGFloat
    var interactive: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content.glassEffect(interactive ? .regular.interactive() : .regular,
                                in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        } else {
            legacy(content)
        }
        #else
        legacy(content)
        #endif
    }

    private func legacy(_ content: Content) -> some View {
        content
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(.white.opacity(0.24), lineWidth: 0.8))
    }
}

extension View {
    func nativeGlass(radius: CGFloat = 22, interactive: Bool = false) -> some View {
        modifier(GlassSurface(radius: radius, interactive: interactive))
    }
    func cardSurface(radius: CGFloat = 24) -> some View {
        padding(20)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
    func pageBackground() -> some View {
        background(Theme.background.ignoresSafeArea())
    }
}

struct MemberAvatar: View {
    let member: Member
    var size: CGFloat = 40
    var body: some View {
        Text(String(member.name.prefix(1)))
            .font(.system(size: size * 0.38, weight: .semibold, design: .rounded))
            .foregroundStyle(Theme.ink)
            .frame(width: size, height: size)
            .background(Theme.palette[((member.colorIndex % 6) + 6) % 6], in: Circle())
            .overlay(Circle().stroke(Theme.card, lineWidth: 2))
            .accessibilityLabel(member.name)
    }
}

struct SectionTitle: View {
    var title: String
    var subtitle: String? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.system(.title3, design: .rounded, weight: .bold))
            Spacer()
            if let subtitle { Text(subtitle).font(.caption).foregroundStyle(Theme.secondary) }
        }
    }
}

struct PrimaryButton: View {
    var title: String
    var symbol: String = "plus"
    var action: () -> Void
    @ViewBuilder
    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            Button(action: action) {
                Label(title, systemImage: symbol)
                    .font(.system(.headline, design: .rounded))
                    .frame(maxWidth: .infinity, minHeight: 28)
                    .padding(.vertical, 8)
                    .foregroundStyle(Theme.ink)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.roundedRectangle(radius: 22))
            .controlSize(.large)
            .tint(Theme.lime)
        } else { legacyButton }
        #else
        legacyButton
        #endif
    }

    private var legacyButton: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(.headline, design: .rounded))
                .frame(maxWidth: .infinity, minHeight: 24)
                .padding(.vertical, 17)
                .foregroundStyle(Theme.ink)
                .background(Theme.lime, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct EmptyPanel: View {
    let symbol: String
    let title: String
    let message: String
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Theme.accent)
                .frame(width: 70, height: 70)
                .nativeGlass(radius: 25)
            Text(title).font(.system(.title3, design: .rounded, weight: .semibold))
            Text(message).font(.subheadline).foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center).lineSpacing(4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .padding(.horizontal, 20)
    }
}

struct MessageAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
    init(_ error: Error, title: String = "暂时无法完成") {
        self.title = title
        self.message = error.localizedDescription
    }
    init(title: String, message: String) {
        self.title = title
        self.message = message
    }
}

extension LedgerBook {
    func member(_ id: UUID) -> Member? { members.first { $0.id == id } }
    var totalCents: Int64 { expenses.reduce(0) { $0 + $1.amountCents } }
    var sortedExpenses: [Expense] {
        expenses.sorted { $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date > $1.date }
    }
    var outstandingCents: Int64 {
        guard let balances = try? SettlementCalculator.balances(for: self) else { return 0 }
        return balances.values.filter { $0 > 0 }.reduce(0, +)
    }
}

extension ExpenseCategory {
    var tintColor: Color {
        switch self {
        case .food: return Color(hex: 0xF1DEC3)
        case .transport: return Color(hex: 0xD2E8ED)
        case .stay: return Color(hex: 0xDFD6EF)
        case .shopping: return Color(hex: 0xF3D3CF)
        case .entertainment: return Color(hex: 0xD9EBBF)
        case .other: return Color(hex: 0xDCE2DB)
        }
    }
}
