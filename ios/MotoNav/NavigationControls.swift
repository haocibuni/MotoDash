import SwiftUI

extension Notification.Name { static let motonavReturnHome = Notification.Name("MotoNav.returnHome") }

struct ConnectionStatusMark: View {
    let color: Color
    var body: some View {
        ZStack {
            Circle().stroke(color, lineWidth: 1.4).frame(width: 14, height: 14)
            Circle().fill(color).frame(width: 5, height: 5)
        }.frame(width: 16, height: 16).accessibilityHidden(true)
    }
}

extension BleLink {
    var shortConnectionStatus: String {
        if isReady { return verified ? "已连接" : "待配对" }
        if status.contains("失败") || status.contains("不可用") || status.contains("权限") { return "连接异常" }
        if bluetoothAvailable && (status.contains("正在") || status.contains("重连") || status.contains("重试")) { return "连接中" }
        return "未连接"
    }
    var connectionColor: Color {
        if isReady && verified { return AppTheme.green }
        if shortConnectionStatus == "连接异常" { return AppTheme.red }
        return shortConnectionStatus == "连接中" || shortConnectionStatus == "待配对" ? AppTheme.amber : AppTheme.sub
    }
}

struct NavigationHomeButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label("返回主页", systemImage: "chevron.left").font(.subheadline.weight(.semibold))
                .foregroundColor(AppTheme.text).padding(.horizontal, 14).padding(.vertical, 12)
                .background(Capsule().fill(AppTheme.card))
        }.buttonStyle(.plain)
    }
}

struct NavigationMapButton: View {
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    let icon: String
    let title: String
    var selected = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 21, weight: .semibold))
                    .frame(width: verticalSizeClass == .compact ? 40 : 48, height: verticalSizeClass == .compact ? 40 : 48)
                    .background(Circle().fill(selected ? AppTheme.accentSoft : AppTheme.card))
                Text(title).font(.system(size: 11, weight: .medium))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Capsule().fill(AppTheme.card))
            }.foregroundColor(selected ? AppTheme.accent : AppTheme.text)
        }.buttonStyle(.plain).accessibilityLabel(title)
    }
}

struct NavigationTripFooter: View {
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var compact: Bool { verticalSizeClass == .compact }
    let speed: Int
    let meters: Int
    let seconds: Int
    var simulation = false
    var paused = false
    var onPause: () -> Void = {}
    var onSpeed: () -> Void = {}
    @State private var pressingEnd = false
    let onEnd: () -> Void
    var body: some View {
        VStack(spacing: compact ? 8 : 14) {
            HStack(alignment: .top, spacing: 12) {
                metric("\(max(0, speed))", label: "km/h")
                metric(NaviBridge.distText(max(0, meters)), label: "剩余里程")
                metric(seconds > 0 ? ContentView.etaText(seconds) : "—", label: "预计到达")
            }
            if simulation {
                HStack {
                    Button(action: onPause) { Label(paused ? "继续模拟" : "暂停模拟", systemImage: paused ? "play.fill" : "pause.fill") }
                    Spacer()
                    Button("\(speed) km/h", action: onSpeed)
                }.font(.caption.weight(.medium)).foregroundColor(AppTheme.accent)
            }
            Label("长按结束导航", systemImage: "stop.circle")
                .font(.subheadline.weight(.semibold)).foregroundColor(AppTheme.red)
                .frame(maxWidth: .infinity, minHeight: compact ? 36 : 44)
                .background(RoundedRectangle(cornerRadius: 13).stroke(AppTheme.red.opacity(0.5), lineWidth: 1))
                .background(GeometryReader { geometry in
                    Rectangle().fill(AppTheme.red.opacity(0.26))
                        .frame(width: pressingEnd ? geometry.size.width : 0)
                }.clipShape(RoundedRectangle(cornerRadius: 13)))
                .contentShape(Rectangle())
                .onLongPressGesture(minimumDuration: 0.6, maximumDistance: 20, pressing: { down in
                    withAnimation(down ? .linear(duration: 0.6) : nil) { pressingEnd = down }
                }, perform: onEnd)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { onEnd() }
        }.padding(compact ? 12 : 16).background(RoundedRectangle(cornerRadius: 22).fill(AppTheme.card))
    }
    private func metric(_ value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(value).font(.system(size: compact ? 18 : 22, weight: .bold, design: .rounded))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.65).foregroundColor(AppTheme.text)
            Text(label).font(.caption2).foregroundColor(AppTheme.sub)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
