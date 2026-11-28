import SwiftUI

/// Scenic styling is scoped to the departure page; semantic colours retain dark mode.
enum DeparturePalette {
    static let background = Color.dynamic(
        light: UIColor(red: 0.94, green: 0.96, blue: 1, alpha: 1),
        dark: UIColor(red: 0.035, green: 0.055, blue: 0.085, alpha: 1))
}

struct DepartureHeroBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        GeometryReader { geometry in
            Image("DepartureHero").resizable().scaledToFill().offset(y: -12)
                .frame(width: min(geometry.size.width, 520), height: 190, alignment: .bottom).clipped()
                .frame(width: geometry.size.width, alignment: .trailing)
                .overlay(Color.black.opacity(scheme == .dark ? 0.62 : 0))
                .overlay(LinearGradient(colors: [DeparturePalette.background.opacity(0.55), .clear],
                                        startPoint: .leading, endPoint: .trailing))
                .mask(LinearGradient(stops: [.init(color: .white, location: 0),
                                             .init(color: .white, location: 0.62),
                                             .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
                .accessibilityHidden(true)
        }.frame(height: 190).allowsHitTesting(false)
    }
}

extension View {
    func departureSurface(cornerRadius: CGFloat = 22) -> some View {
        self.background(RoundedRectangle(cornerRadius: cornerRadius).fill(AppTheme.card.opacity(0.96)))
            .shadow(color: AppTheme.accent.opacity(0.055), radius: 14, y: 7)
    }
}

struct DepartureActionLabel: View {
    let title: String
    let subtitle: String
    let icon: String
    let primary: Bool
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 23, weight: .semibold))
                .foregroundColor(primary ? .white : AppTheme.accent).frame(width: 28)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.system(size: 16, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
                Text(subtitle).font(.system(size: 10)).lineLimit(1).minimumScaleFactor(0.75)
                    .foregroundColor(primary ? .white.opacity(0.9) : AppTheme.sub)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                .foregroundColor(primary ? .white : AppTheme.sub)
        }.foregroundColor(primary ? .white : AppTheme.text)
            .padding(.horizontal, 14).padding(.vertical, 12).frame(maxWidth: .infinity, minHeight: 66)
            .background(RoundedRectangle(cornerRadius: 20).fill(
                LinearGradient(colors: primary ? [Color(red: 0, green: 0.61, blue: 1), AppTheme.accent] : [AppTheme.card, AppTheme.card.opacity(0.82)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)))
            .shadow(color: AppTheme.accent.opacity(primary ? 0.17 : 0.06), radius: 12, y: 6)
            .contentShape(RoundedRectangle(cornerRadius: 22))
    }
}

struct DepartureCategoryStrip: View {
    let choose: (NearbyCategory) -> Void
    private let primary: [NearbyCategory] = [.fuel, .parking, .food, .toilet, .repair]
    var body: some View {
        HStack(spacing: 0) {
            ForEach(primary) { category in
                Button { hideKeyboard(); choose(category) } label: { item(category.title, icon: category.icon) }
            }
            Menu {
                ForEach(NearbyCategory.allCases) { category in
                    Button { hideKeyboard(); choose(category) } label: { Label(category.title, systemImage: category.icon) }
                }
            } label: { item("更多", icon: "ellipsis") }
        }.buttonStyle(.plain).padding(.horizontal, 7).padding(.vertical, 10).departureSurface(cornerRadius: 20)
    }
    private func item(_ title: String, icon: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 18, weight: .medium)).foregroundColor(AppTheme.accent)
                .frame(width: 31, height: 31).background(Circle().fill(AppTheme.accent.opacity(0.07)))
            Text(title).font(.system(size: 11)).foregroundColor(AppTheme.text).lineLimit(1).minimumScaleFactor(0.75)
        }.frame(maxWidth: .infinity).contentShape(Rectangle())
    }
}

struct DepartureQuickLabel: View {
    let title: String
    let subtitle: String
    let icon: String
    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 22, weight: .medium)).foregroundColor(AppTheme.accent)
                .frame(width: 32, height: 31)
            Text(title).font(.system(size: 14, weight: .semibold)).foregroundColor(AppTheme.text)
            Text(subtitle).font(.system(size: 11)).foregroundColor(AppTheme.sub)
        }.lineLimit(1).minimumScaleFactor(0.75).padding(.horizontal, 8).padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 84).departureSurface(cornerRadius: 18)
    }
}
