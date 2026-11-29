import SwiftUI

struct DeviceDashboardHeader: View {
    @ObservedObject var ble = BleLink.shared
    var chooseDevice: () -> Void = {}
    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 5) {
                Text("圆屏").font(.system(size: 28, weight: .bold))
                Text("管理你的圆屏导航设备").font(.system(size: 12)).foregroundColor(AppTheme.sub)
            }
            Spacer()
            Menu {
                Button("连接或更换圆屏", action: chooseDevice)
                if ble.isReady { Button("断开连接") { ble.disconnect() } }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 20, weight: .semibold)).frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 14).fill(AppTheme.card.opacity(0.96)))
            }.accessibilityLabel("圆屏连接选项")
        }.foregroundColor(AppTheme.text).padding(.horizontal, 2)
    }
}

/// Real connection and power readings, paired with a static physical product image.
struct DeviceConnectionCard: View {
    @ObservedObject var ble = BleLink.shared
    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 4) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(ble.screenName.isEmpty ? "MotoNav" : ble.screenName)
                        .font(.system(size: 20, weight: .bold)).lineLimit(2).minimumScaleFactor(0.75)
                    HStack(spacing: 7) {
                        ConnectionStatusMark(color: ble.connectionColor)
                        Text(ble.shortConnectionStatus).font(.system(size: 14, weight: .semibold)).foregroundColor(ble.connectionColor)
                    }
                    HStack(spacing: 7) {
                        Image(systemName: ble.batteryIconName).font(.system(size: 20))
                            .foregroundColor((ble.screenBattery ?? 100) <= 20 ? AppTheme.red : AppTheme.green)
                        Text(ble.batteryStatusText).font(.system(size: 14, weight: .semibold)).monospacedDigit()
                        if ble.screenBattery != nil {
                            Text(ble.screenCharging ? "充电中" : "电量").font(.system(size: 12)).foregroundColor(AppTheme.sub)
                        }
                    }.lineLimit(1).minimumScaleFactor(0.7)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image("DeviceHero").resizable().scaledToFit()
                    .frame(width: geometry.size.width * 0.44, height: 138)
                    .shadow(color: AppTheme.accent.opacity(0.15), radius: 8, x: 0, y: 8)
                    .accessibilityLabel("圆屏导航设备实物示意")
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .medium)).foregroundColor(AppTheme.sub)
            }.padding(.horizontal, 16).frame(height: geometry.size.height)
        }.frame(height: 156).foregroundColor(AppTheme.text)
            .background(alignment: .bottom) {
                DeviceCardWave().fill(AppTheme.accent.opacity(0.075)).frame(height: 36)
                    .overlay(alignment: .bottom) { DeviceCardWave().fill(AppTheme.accent.opacity(0.045)).frame(height: 24).scaleEffect(x: -1, y: 1) }
            }
            .departureSurface(cornerRadius: 20).clipShape(RoundedRectangle(cornerRadius: 20))
            .onAppear { ble.refreshBattery() }
    }
}

private struct DeviceCardWave: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.height * 0.9))
        path.addCurve(to: CGPoint(x: rect.width, y: rect.height * 0.15),
                      control1: CGPoint(x: rect.width * 0.45, y: -rect.height * 0.5),
                      control2: CGPoint(x: rect.width * 0.55, y: rect.height * 0.7))
        path.addLine(to: CGPoint(x: rect.width, y: rect.height))
        path.addLine(to: CGPoint(x: 0, y: rect.height))
        path.closeSubpath()
        return path
    }
}

struct DeviceSettingsRow: View {
    let title: String
    let subtitle: String
    let icon: String
    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: icon).font(.system(size: 20)).foregroundColor(AppTheme.accent).frame(width: 26)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 15, weight: .semibold)).foregroundColor(AppTheme.text)
                Text(subtitle).font(.system(size: 11)).foregroundColor(AppTheme.sub).lineLimit(1).minimumScaleFactor(0.8)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right").font(.system(size: 14, weight: .medium)).foregroundColor(AppTheme.sub)
        }.padding(.horizontal, 16).padding(.vertical, 10).contentShape(Rectangle())
    }
}

struct DeviceSettingsGroup<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) { content }.padding(.vertical, 2).departureSurface(cornerRadius: 21)
    }
}

struct DeviceSettingsDivider: View {
    var body: some View { Divider().overlay(RideDashboardPalette.divider).padding(.horizontal, 16) }
}

struct DeviceScreenPreviewView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image("DeviceHero").resizable().scaledToFit().frame(maxWidth: 360)
                    .shadow(color: .black.opacity(0.15), radius: 14, y: 10)
                Text("圆屏外观示意").font(.system(size: 20, weight: .bold)).foregroundColor(AppTheme.text)
                Text("图中导航内容为示意画面").font(.system(size: 13)).foregroundColor(AppTheme.sub)
            }.padding(24).frame(maxWidth: .infinity)
        }.background(DeparturePalette.background.ignoresSafeArea())
            .navigationTitle("屏幕预览").navigationBarTitleDisplayMode(.inline).navigationBarHidden(false)
            .background(InteractivePopEnabler())
    }
}

struct MiniMapStyleGallery: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selection = Settings.shared.theme
    @Environment(\.sizeCategory) private var textSize

    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: textSize.isAccessibilityCategory ? 1 : 2), spacing: 12) {
                ForEach(Settings.themeOrder, id: \.self) { style in
                    Button {
                        selection = style
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            MiniMapSwatch(style: style)
                                .aspectRatio(1, contentMode: .fit)
                                .overlay(alignment: .topTrailing) {
                                    if style == selection {
                                        Image(systemName: "checkmark.circle.fill").foregroundColor(AppTheme.accent)
                                            .background(Circle().fill(AppTheme.card))
                                    }
                                }
                            Text(Settings.themeName(style)).font(.headline).foregroundColor(AppTheme.text)
                            Text(Settings.themeDesc(style)).font(.caption).foregroundColor(AppTheme.sub)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }.padding(12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .background(RoundedRectangle(cornerRadius: 19).fill(AppTheme.card))
                            .overlay(RoundedRectangle(cornerRadius: 19).stroke(style == selection ? AppTheme.accent : AppTheme.sub.opacity(0.24), lineWidth: style == selection ? 2 : 1))
                    }.buttonStyle(.plain).accessibilityAddTraits(style == selection ? .isSelected : [])
                }
            }.padding(16)
        }.background(DeparturePalette.background.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) {
                Button {
                    if Settings.shared.theme != selection { Settings.shared.theme = selection }
                    dismiss()
                } label: {
                    Text("完成").font(.headline).frame(maxWidth: .infinity, minHeight: 46)
                }.buttonStyle(.borderedProminent).tint(AppTheme.accent).padding(.horizontal, 16).padding(.vertical, 6)
            }
            .navigationTitle("小地图风格").navigationBarTitleDisplayMode(.inline).navigationBarHidden(false)
            .background(InteractivePopEnabler())
    }
}

private struct MiniMapSwatch: View {
    let style: Int
    // One sample junction across the styles makes road and route contrast comparable.
    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / 120, y: size.height / 120)
            let monochrome = style == 5, radar = style == 11
            let colors: (Int, Int, Int, Int, Int)
            switch style {
            case 0: colors = (0xf2f0e9, 0xffffff, 0xb8deeb, 0xb3d59d, 0x367af4)
            case 5: colors = (0x08090a, 0x76797c, 0, 0, 0xffffff)
            case 11: colors = (0x66c645, 0x499e39, 0, 0, 0xffef82)
            case 2: colors = (0x181c63, 0xded7ff, 0x63ba9c, 0x215284, 0xa55dff)
            default: colors = (0xe5dac3, 0x34343e, 0x49bfd3, 0x88b876, 0xf252ba)
            }
            func ink(_ v: Int) -> Color {
                Color(red: Double(v >> 16) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
            }
            func line(_ pts: [CGPoint], _ color: Int, _ width: CGFloat) {
                var path = Path()
                path.addLines(pts)
                ctx.stroke(path, with: .color(ink(color)), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            }
            ctx.fill(Path(CGRect(x: 0, y: 0, width: 120, height: 120)), with: .color(ink(colors.0)))
            if !radar && !monochrome {
                line([CGPoint(x: -8,y: 26), CGPoint(x: 20,y: 54), CGPoint(x: 26,y: 122)], colors.2, 14)
                ctx.fill(Path(roundedRect: CGRect(x: 80, y: 69, width: 40, height: 32), cornerRadius: 5), with: .color(ink(colors.3)))
            }
            for i in stride(from: -20, to: 150, by: radar ? 14 : 29) {
                let a = CGFloat(i)
                line([CGPoint(x: a, y: 0), CGPoint(x: a + (radar ? 0 : 23), y: 120)], colors.1, radar ? 0.5 : 2)
                line([CGPoint(x: 0, y: a + (radar ? 0 : 12)), CGPoint(x: 120, y: a)], colors.1, radar ? 0.5 : 2)
            }
            let path = [CGPoint(x: 55,y: 95), CGPoint(x: 49,y: 61), CGPoint(x: 83,y: 57), CGPoint(x: 80,y: 36)]
            line(path, colors.0, 6)
            line(path, colors.4, 3.6)
            ctx.fill(Path(ellipseIn: CGRect(x: 77, y: 33, width: 6, height: 6)), with: .color(ink(colors.4)))
            var marker = Path()
            marker.addLines([CGPoint(x: 54,y: 83), CGPoint(x: 50,y: 97), CGPoint(x: 56,y: 94), CGPoint(x: 62,y: 95)])
            marker.closeSubpath()
            ctx.fill(marker, with: .color(.white))
            ctx.stroke(marker, with: .color(.black), lineWidth: 1)
        }.clipShape(Circle()).accessibilityHidden(true)
    }
}

// MARK: - BLE TPMS 胎压监测管理与设置页

final class TpmsManager: ObservableObject {
    static let shared = TpmsManager()
    struct Sensor: Identifiable, Equatable {
        var id: String { mac }
        let mac: String
        let bar: Double
        let tempC: Int
        let battery: Int
    }
    private let ud = UserDefaults.standard
    @Published var frontMac: String { didSet { ud.set(frontMac, forKey: "tpms_front_mac") } }
    @Published var rearMac: String { didSet { ud.set(rearMac, forKey: "tpms_rear_mac") } }
    @Published var lowBar: Double { didSet { ud.set(lowBar, forKey: "tpms_low_bar") } }
    @Published var highBar: Double { didSet { ud.set(highBar, forKey: "tpms_high_bar") } }
    @Published var highTempC: Int { didSet { ud.set(highTempC, forKey: "tpms_high_temp") } }
    @Published var usePsi: Bool { didSet { ud.set(usePsi, forKey: "tpms_use_psi") } }
    @Published var voiceAlert: Bool { didSet { ud.set(voiceAlert, forKey: "tpms_voice_alert") } }

    @Published private(set) var frontBar: Double?
    @Published private(set) var frontTemp: Int?
    @Published private(set) var frontBattery: Int?
    @Published private(set) var rearBar: Double?
    @Published private(set) var rearTemp: Int?
    @Published private(set) var rearBattery: Int?
    @Published private(set) var discovered: [Sensor] = []
    @Published var scanning = false
    private var lastFrontAlertAt = Date.distantPast
    private var lastRearAlertAt = Date.distantPast

    private init() {
        frontMac = ud.string(forKey: "tpms_front_mac") ?? ""
        rearMac = ud.string(forKey: "tpms_rear_mac") ?? ""
        let lo = ud.double(forKey: "tpms_low_bar")
        let hi = ud.double(forKey: "tpms_high_bar")
        let resolvedLow = lo >= 0.5 ? lo : 1.80
        lowBar = resolvedLow
        highBar = hi > resolvedLow ? hi : 3.20
        let ht = ud.integer(forKey: "tpms_high_temp")
        highTempC = (ht >= 40 && ht <= 110) ? ht : 65
        usePsi = ud.bool(forKey: "tpms_use_psi")
        voiceAlert = ud.object(forKey: "tpms_voice_alert") == nil ? true : ud.bool(forKey: "tpms_voice_alert")
    }

    var unitLabel: String { usePsi ? "PSI" : "Bar" }

    func formatPressure(_ bar: Double) -> String {
        usePsi ? String(format: "%.0f", bar * 14.50377) : String(format: "%.2f", bar)
    }

    var summaryText: String {
        if let f = frontBar, let r = rearBar {
            return "前 \(formatPressure(f)) / 后 \(formatPressure(r)) \(unitLabel)"
        }
        if !frontMac.isEmpty || !rearMac.isEmpty { return "已绑定，等待胎压广播" }
        return "蓝牙外置胎压帽绑定与预警"
    }

    func isAlert(_ bar: Double?, temp: Int? = nil) -> Bool {
        if let bar = bar, (bar < lowBar || bar > highBar) { return true }
        if let temp = temp, temp >= highTempC { return true }
        return false
    }

    private func maybeSpeakAlert(wheel: String, bar: Double?, temp: Int?, lastAt: inout Date) {
        guard voiceAlert else { return }
        let now = Date()
        guard now.timeIntervalSince(lastAt) >= 90 else { return }
        var reason: String?
        if let bar = bar, bar < lowBar {
            reason = "注意，\(wheel)胎压过低，当前 \(formatPressure(bar)) \(usePsi ? "PSI" : "巴")"
        } else if let bar = bar, bar > highBar {
            reason = "注意，\(wheel)胎压过高，当前 \(formatPressure(bar)) \(usePsi ? "PSI" : "巴")"
        } else if let temp = temp, temp >= highTempC {
            reason = "注意，\(wheel)胎温过高，当前 \(temp) 度"
        }
        if let text = reason {
            lastAt = now
            Speech.shared.speak(text)
        }
    }

    func receiveStatus(_ p: [String]) {
        guard p.count >= 7 else { return }
        let fb = Int(p[1]) ?? -1, ft = Int(p[2]) ?? -99, fbat = Int(p[3]) ?? -1
        let rb = Int(p[4]) ?? -1, rt = Int(p[5]) ?? -99, rbat = Int(p[6]) ?? -1
        frontBar = fb >= 0 ? Double(fb) / 100.0 : nil
        frontTemp = ft > -90 ? ft : nil
        frontBattery = fbat >= 0 ? fbat : nil
        rearBar = rb >= 0 ? Double(rb) / 100.0 : nil
        rearTemp = rt > -90 ? rt : nil
        rearBattery = rbat >= 0 ? rbat : nil
        maybeSpeakAlert(wheel: "前轮", bar: frontBar, temp: frontTemp, lastAt: &lastFrontAlertAt)
        maybeSpeakAlert(wheel: "后轮", bar: rearBar, temp: rearTemp, lastAt: &lastRearAlertAt)
    }

    func receiveDiscovered(_ p: [String]) {
        guard p.count >= 5 else { return }
        let mac = p[1].uppercased()
        let bar = Double(Int(p[2]) ?? 0) / 100.0
        let temp = Int(p[3]) ?? 0
        let bat = Int(p[4]) ?? -1
        let sensor = Sensor(mac: mac, bar: bar, tempC: temp, battery: bat)
        if let idx = discovered.firstIndex(where: { $0.mac == mac }) { discovered[idx] = sensor }
        else { discovered.append(sensor) }
    }

    func bindFront(_ mac: String) {
        frontMac = mac.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        BleLink.shared.sendOnce("#TPMS,F,\(frontMac)")
    }

    func bindRear(_ mac: String) {
        rearMac = mac.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        BleLink.shared.sendOnce("#TPMS,R,\(rearMac)")
    }

    func syncLimits() {
        BleLink.shared.sendOnce("#TPMS,LIM,\(Int((lowBar * 100).rounded())),\(Int((highBar * 100).rounded())),\(highTempC)")
    }

    func syncUnit() {
        BleLink.shared.sendOnce("#TPMS,UNIT,\(usePsi ? 1 : 0)")
    }

    func startScan() {
        discovered = []
        scanning = true
        BleLink.shared.sendOnce("#TPMS,SCAN,1")
        DispatchQueue.main.asyncAfter(deadline: .now() + 10.5) { [weak self] in
            self?.scanning = false
        }
    }

    func simulatePreview() {
        BleLink.shared.sendOnce("#TPMS,SIM,225,28,250,31")
    }

    func clearAll() {
        frontMac = ""; rearMac = ""
        frontBar = nil; frontTemp = nil; frontBattery = nil
        rearBar = nil; rearTemp = nil; rearBattery = nil
        BleLink.shared.sendOnce("#TPMS,CLEAR")
    }

    func pushAll() {
        if !frontMac.isEmpty { BleLink.shared.sendOnce("#TPMS,F,\(frontMac)") }
        if !rearMac.isEmpty { BleLink.shared.sendOnce("#TPMS,R,\(rearMac)") }
        syncLimits()
        syncUnit()
        BleLink.shared.sendOnce("#TPMS?")
    }
}

struct TpmsSettingsView: View {
    @ObservedObject private var tpms = TpmsManager.shared
    @ObservedObject private var ble = BleLink.shared
    @State private var frontInput = TpmsManager.shared.frontMac
    @State private var rearInput = TpmsManager.shared.rearMac

    var body: some View {
        Form {
            Section("实时胎压") {
                HStack(spacing: 12) {
                    wheelCard(title: "前轮", bar: tpms.frontBar, temp: tpms.frontTemp, bat: tpms.frontBattery, alert: tpms.isAlert(tpms.frontBar, temp: tpms.frontTemp))
                    wheelCard(title: "后轮", bar: tpms.rearBar, temp: tpms.rearTemp, bat: tpms.rearBattery, alert: tpms.isAlert(tpms.rearBar, temp: tpms.rearTemp))
                }
                .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
                .listRowBackground(Color.clear)
            }
            Section {
                Button {
                    tpms.startScan()
                } label: {
                    HStack {
                        Label(tpms.scanning ? "圆屏正在被动扫描附近胎压帽…" : "扫描附近蓝牙胎压帽", systemImage: "dot.radiowaves.left.and.right")
                        Spacer()
                        if tpms.scanning { ProgressView() }
                    }
                }.disabled(!ble.isReady || tpms.scanning)
                ForEach(tpms.discovered) { s in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(s.mac).font(.subheadline.monospaced().bold())
                            Spacer()
                            Text("\(tpms.formatPressure(s.bar)) \(tpms.unitLabel) · \(s.tempC)°C").font(.caption).foregroundColor(AppTheme.sub)
                        }
                        HStack(spacing: 10) {
                            Button("设为前轮") { frontInput = s.mac; tpms.bindFront(s.mac) }.buttonStyle(.bordered)
                            Button("设为后轮") { rearInput = s.mac; tpms.bindRear(s.mac) }.buttonStyle(.bordered)
                        }.font(.caption)
                    }.padding(.vertical, 4)
                }
            } header: { Text("发现与绑定") } footer: {
                Text("支持通用 BLE 外置胎压帽（被动监听广播，不占用手机蓝牙连接）。")
            }
            Section("手动绑定 MAC 地址") {
                HStack {
                    TextField("前轮 MAC（如 AA:BB:CC:11:22:33）", text: $frontInput).font(.subheadline.monospaced())
                    Button("保存") { tpms.bindFront(frontInput) }.disabled(!ble.isReady)
                }
                HStack {
                    TextField("后轮 MAC（如 DD:EE:FF:44:55:66）", text: $rearInput).font(.subheadline.monospaced())
                    Button("保存") { tpms.bindRear(rearInput) }.disabled(!ble.isReady)
                }
            }
            Section("报警阈值与单位") {
                Stepper(String(format: "低压预警：%.2f Bar", tpms.lowBar), value: $tpms.lowBar, in: 1.0...2.8, step: 0.05)
                    .onChange(of: tpms.lowBar) { _ in tpms.syncLimits() }
                Stepper(String(format: "高压预警：%.2f Bar", tpms.highBar), value: $tpms.highBar, in: 2.2...4.5, step: 0.05)
                    .onChange(of: tpms.highBar) { _ in tpms.syncLimits() }
                Stepper("高温预警：\(tpms.highTempC)°C", value: $tpms.highTempC, in: 45...95, step: 5)
                    .onChange(of: tpms.highTempC) { _ in tpms.syncLimits() }
                Toggle("显示单位使用 PSI", isOn: $tpms.usePsi)
                    .onChange(of: tpms.usePsi) { _ in tpms.syncUnit() }
                Toggle("头盔蓝牙语音播报异常", isOn: $tpms.voiceAlert)
            }
            Section("调试与重置") {
                Button("发送模拟胎压到圆屏（前 2.25 / 后 2.50）") { tpms.simulatePreview() }.disabled(!ble.isReady)
                Button("清除前后轮绑定", role: .destructive) { frontInput = ""; rearInput = ""; tpms.clearAll() }
            }
        }
        .navigationTitle("胎压监测 (TPMS)")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarHidden(false)
        .background(InteractivePopEnabler())
        .onAppear { if ble.isReady && ble.verified { BleLink.shared.sendOnce("#TPMS?") } }
    }

    private func wheelCard(title: String, bar: Double?, temp: Int?, bat: Int?, alert: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.caption.weight(.semibold)).foregroundColor(AppTheme.sub)
                Spacer()
                if let bat = bat { Text("\(bat)%").font(.caption2).foregroundColor(AppTheme.sub) }
            }
            Text(bar.map { tpms.formatPressure($0) } ?? "--")
                .font(.system(size: 28, weight: .bold, design: .rounded)).monospacedDigit()
                .foregroundColor(alert ? AppTheme.red : AppTheme.text)
            Text(temp.map { "\(tpms.unitLabel) · \($0)°C" } ?? "\(tpms.unitLabel) · 等待数据")
                .font(.caption).foregroundColor(alert ? AppTheme.red : AppTheme.sub)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(AppTheme.card))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(alert ? AppTheme.red : AppTheme.stroke, lineWidth: alert ? 1.5 : 1))
    }
}
