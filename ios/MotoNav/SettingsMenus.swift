import SwiftUI

/// 「我的」顶层分组：通用 / 导航语音 / 关于（圆屏与 TPMS 已迁到圆屏 Tab）。
enum SettingsHubItem: String, Identifiable, CaseIterable {
    case voice, services, general, storage, about
    var id: String { rawValue }
    var title: String {
        switch self {
        case .general: return "高级设置"
        case .services: return "地图与天气服务"
        case .voice: return "导航语音"
        case .storage: return "签名与缓存"
        case .about: return "关于"
        }
    }
    var subtitle: String {
        switch self {
        case .general: return "外观、导航栏与布局"
        case .services: return "高德 Key 与和风天气"
        case .voice: return "语音与播报"
        case .storage: return "签名有效期、手机与圆屏地图缓存"
        case .about: return "版本与使用说明"
        }
    }
    var icon: String {
        switch self {
        case .general: return "gearshape"
        case .services: return "key"
        case .voice: return "speaker.wave.2"
        case .storage: return "externaldrive"
        case .about: return "info.circle"
        }
    }
}

struct SettingsHubList<Destination: View>: View {
    @ViewBuilder var destination: (SettingsHubItem) -> Destination
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(SettingsHubItem.allCases.enumerated()), id: \.element.id) { idx, item in
                NavigationLink(destination: destination(item)) {
                    HStack(spacing: 12) {
                        Image(systemName: item.icon)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(AppTheme.accent)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                                .font(.body.weight(.semibold))
                                .foregroundColor(AppTheme.text)
                            Text(item.subtitle)
                                .font(.caption)
                                .foregroundColor(AppTheme.sub)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(AppTheme.sub.opacity(0.7))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if idx < SettingsHubItem.allCases.count - 1 {
                    Divider().padding(.leading, 56).opacity(0.35)
                }
            }
        }
        .background(RoundedRectangle(cornerRadius: 18).fill(AppTheme.card))
    }
}

private enum ProvisioningDate {
    static func expiration(in container: Data) -> Date? {
        // The CMS container embeds the provisioning information as an XML property list.
        guard let start = container.range(of: Data("<?xml".utf8)),
              let end = container.range(of: Data("</plist>".utf8), in: start.lowerBound..<container.endIndex),
              let value = try? PropertyListSerialization.propertyList(from: container[start.lowerBound..<end.upperBound], format: nil),
              let profile = value as? [String: Any] else { return nil }
        return profile["ExpirationDate"] as? Date
    }

    static let installed: Date? = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let bytes = try? Data(contentsOf: url) else { return nil }
        return expiration(in: bytes)
    }()
}

struct SigningAndStorageView: View {
    @ObservedObject private var ble = BleLink.shared
    @Environment(\.scenePhase) private var scene
    @State private var phoneBytes: Int64?
    @State private var busy = false
    @State private var confirmClear = false
    @State private var error = ""
    @State private var now = Date()

    var body: some View {
        CardView {
            Label("签名有效期", systemImage: "signature").font(.headline)
            if let expiration = ProvisioningDate.installed {
                let days = Int(ceil(expiration.timeIntervalSince(now) / 86400))
                Text(days > 0 ? "剩余约 \(days) 天" : "已到期").font(.title3.bold())
                Text("描述文件到期于 \(expiration.formatted(date: .numeric, time: .shortened))")
                    .font(.caption).foregroundColor(AppTheme.sub)
            } else {
                Text("未读到签名到期时间").font(.subheadline)
                Text("使用含描述文件的签名方式安装后，可在这里查看有效期。")
                    .font(.caption).foregroundColor(AppTheme.sub)
            }
        }
        CardView {
            Label("地图缓存", systemImage: "externaldrive").font(.headline)
            row("手机离线地图", phoneBytes.map(formatBytes) ?? "读取中")
            Divider()
            row("圆屏底图缓冲", screenValue)
            Text("圆屏显示前后两块底图缓冲区占用的内存，需配套固件 local.12。")
                .font(.caption).foregroundColor(AppTheme.sub)
            HStack {
                Button("刷新") { refresh() }
                Spacer()
                Button("清除手机离线地图") { confirmClear = true }
                    .disabled(busy || (phoneBytes ?? 0) == 0)
            }.font(.subheadline)
            if !error.isEmpty { Text(error).font(.caption).foregroundColor(AppTheme.red) }
        }.confirmationDialog("清除已下载的离线地图？", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("清除离线地图", role: .destructive) { updatePhone(clear: true) }
            Button("取消", role: .cancel) {}
        } message: { Text("后续导航会按需重新下载。骑行轨迹和收藏会保留。") }
        .onAppear { refresh() }
        .onChange(of: ble.verified) { if $0 { ble.sendOnce("#CACHE?") } }
        .onChange(of: scene) { if $0 == .active { refresh() } }
    }
    private var screenValue: String {
        guard ble.isReady, ble.verified else { return "待连接" }
        return ble.screenMapCacheBytes.map { formatBytes(Int64($0)) } ?? "尚无设备读数"
    }
    private func formatBytes(_ bytes: Int64) -> String {
        bytes == 0 ? "0 B" : ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
    private func row(_ title: String, _ value: String) -> some View {
        HStack { Text(title); Spacer(); Text(value).foregroundColor(AppTheme.sub).monospacedDigit() }
            .font(.subheadline)
    }
    private func refresh() {
        now = Date()
        if ble.isReady && ble.verified { ble.sendOnce("#CACHE?") }
        updatePhone(clear: false)
    }
    private func updatePhone(clear: Bool) {
        guard !busy else { return }
        busy = true
        Task {
            do {
                let count = try await Task.detached(priority: .utility) {
                    if clear { try RouteMapCache.shared.removeOfflineMaps() }
                    return RouteMapCache.shared.allocatedMapBytes()
                }.value
                phoneBytes = count
                error = ""
            } catch { self.error = "无法清除缓存：\(error.localizedDescription)" }
            busy = false
        }
    }
}
