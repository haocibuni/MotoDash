import SwiftUI
import CoreLocation

final class Favorites: ObservableObject {
    static let shared = Favorites()
    struct Place: Codable, Identifiable {
        var id = UUID(); var name: String; var address: String; var lat: Double; var lng: Double
        var searchPlace: SearchService.Place { .init(name: name, address: address, lat: lat, lng: lng) }
    }
    @Published private(set) var places: [Place] = []
    enum Shortcut: String, CaseIterable, Identifiable {
        case home, company
        var id: String { rawValue }
        var title: String { self == .home ? "家" : "公司" }
        var icon: String { self == .home ? "house.fill" : "briefcase.fill" }
    }
    @Published private(set) var home: Place?
    @Published private(set) var company: Place?
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: "favorite_places") { places = (try? JSONDecoder().decode([Place].self, from: data)) ?? [] }
        home = Self.loadShortcut(.home, defaults: defaults) ?? (defaults.bool(forKey: "favorite_shortcut_home_configured") ? nil : places.first { $0.name == "家" })
        company = Self.loadShortcut(.company, defaults: defaults) ?? (defaults.bool(forKey: "favorite_shortcut_company_configured") ? nil : places.first { $0.name == "公司" })
    }
    private static func loadShortcut(_ shortcut: Shortcut, defaults: UserDefaults) -> Place? {
        guard let data = defaults.data(forKey: "favorite_shortcut_" + shortcut.rawValue) else { return nil }
        return try? JSONDecoder().decode(Place.self, from: data)
    }
    func shortcut(_ kind: Shortcut) -> Place? { kind == .home ? home : company }
    func setShortcut(_ kind: Shortcut, place: SearchService.Place?) {
        if let place = place {
            guard place.lat.isFinite, place.lng.isFinite, abs(place.lat) <= 90, abs(place.lng) <= 180 else { return }
        }
        let value = place.map { Place(name: $0.name, address: $0.address, lat: $0.lat, lng: $0.lng) }
        if kind == .home { home = value } else { company = value }
        let key = "favorite_shortcut_" + kind.rawValue
        defaults.set(true, forKey: key + "_configured")
        if let value = value, let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
        else { defaults.removeObject(forKey: key) }
    }
    func add(_ p: SearchService.Place) {
        guard !places.contains(where: { NaviBridge.distM($0.lat, $0.lng, p.lat, p.lng) < 50 }) else { return }
        places.insert(Place(name: p.name, address: p.address, lat: p.lat, lng: p.lng), at: 0); save()
    }
    func remove(_ p: Place) { places.removeAll { $0.id == p.id }; save() }
    private func save() { if let data = try? JSONEncoder().encode(places) { defaults.set(data, forKey: "favorite_places") } }
}

/// WGS84 fixes only. Simulation is excluded; each accepted fix is atomically checkpointed.
final class RideRecorder: ObservableObject {
    static let shared = RideRecorder()
    struct Fix: Codable {
        let lat: Double; let lng: Double; let time: Date; let speed: Double
        var leanDeg: Double? = nil
        var forwardG: Double? = nil
        var peakG: Double? = nil
    }
    struct Ride: Codable, Identifiable {
        var id = UUID(); let started: Date; var ended: Date?; var mode: String; var fixes: [Fix] = []; var meters = 0.0
        var startName: String?
        var endName: String?
        var startAddress: String?
        var endAddress: String?
        func endpointText(start: Bool) -> String {
            let address = start ? startAddress : endAddress
            if let address = address, !address.isEmpty { return address }
            return fixes.isEmpty ? "暂无定位数据" : "位置待补全"
        }
        var hasTelemetry: Bool { fixes.contains { $0.leanDeg != nil || $0.forwardG != nil || $0.peakG != nil } }
        var maxLeftLean: Double { abs(fixes.compactMap(\.leanDeg).filter { $0 < 0 }.min() ?? 0) }
        var maxRightLean: Double { fixes.compactMap(\.leanDeg).filter { $0 > 0 }.max() ?? 0 }
        var maxBrakeG: Double { abs(fixes.compactMap(\.forwardG).filter { $0 < 0 }.min() ?? 0) }
        var maxPeakG: Double { fixes.compactMap(\.peakG).max() ?? 0 }
        var maxLeanFix: Fix? {
            fixes.filter { abs($0.leanDeg ?? 0) >= 8 }.max { abs($0.leanDeg ?? 0) < abs($1.leanDeg ?? 0) }
        }
        var maxBrakeFix: Fix? {
            fixes.filter { ($0.forwardG ?? 0) <= -0.15 }.min { ($0.forwardG ?? 0) < ($1.forwardG ?? 0) }
        }
    }
    @Published private(set) var rides: [Ride] = []
    @Published private(set) var active: Ride?
    @Published var error = ""
    @Published private(set) var addressErrors: [UUID: String] = [:]
    private var resolvingEndpoints: Set<String> = []
    private var pendingLeanDeg: Double?
    private var pendingForwardG: Double?
    private var pendingPeakG: Double?
    private var pendingTelemetryAt = Date.distantPast
    private let root: URL
    private var activeJournalHandle: FileHandle?
    private var activeJournalURL: URL?

    convenience private init() {
        let defaultRoot = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Rides", isDirectory: true)
        self.init(root: defaultRoot)
    }

    init(root: URL) {
        self.root = root
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let files = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            for file in files where file.pathExtension == "json" {
                if var ride = try? JSONDecoder().decode(Ride.self, from: Data(contentsOf: file)) {
                    let journal = journalURL(for: ride.id)
                    let recoveredFromJournal = mergeJournalIfPresent(into: &ride, at: journal)
                    if ride.ended == nil || recoveredFromJournal {
                        ride.ended = ride.fixes.last?.time ?? ride.started
                        try write(ride)
                        try? FileManager.default.removeItem(at: journal)
                    }
                    rides.append(ride)
                }
            }
            rides.sort { $0.started > $1.started }
        } catch { self.error = "骑行记录读取失败：\(error.localizedDescription)" }
    }

    private func rideURL(for id: UUID) -> URL {
        root.appendingPathComponent(id.uuidString + ".json")
    }

    private func journalURL(for id: UUID) -> URL {
        root.appendingPathComponent(id.uuidString + ".fixes.jsonl")
    }

    private func write(_ ride: Ride) throws {
        try JSONEncoder().encode(ride).write(to: rideURL(for: ride.id), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private func closeActiveJournal() {
        if let handle = activeJournalHandle {
            try? handle.close()
            activeJournalHandle = nil
        }
        activeJournalURL = nil
    }

    private func openActiveJournal(for id: UUID) {
        closeActiveJournal()
        let url = journalURL(for: id)
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(
                atPath: url.path,
                contents: nil,
                attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
            )
        }
        do {
            let handle = try FileHandle(forWritingTo: url)
            try handle.seekToEnd()
            activeJournalHandle = handle
            activeJournalURL = url
        } catch {
            self.error = "轨迹日志打开失败：\(error.localizedDescription)"
        }
    }

    private func appendFixToJournal(_ fix: Fix, rideID: UUID) {
        if activeJournalHandle == nil || activeJournalURL != journalURL(for: rideID) {
            openActiveJournal(for: rideID)
        }
        guard let handle = activeJournalHandle else { return }
        do {
            var line = try JSONEncoder().encode(fix)
            line.append(0x0A) // '\n'
            try handle.write(contentsOf: line)
        } catch {
            self.error = "轨迹点追加失败：\(error.localizedDescription)"
        }
    }

    private func mergeJournalIfPresent(into ride: inout Ride, at url: URL) -> Bool {
        guard FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url), !data.isEmpty else { return false }
        let decoder = JSONDecoder()
        var mergedAny = false
        for rawLine in data.split(separator: 0x0A, omittingEmptySubsequences: true) {
            // Silently ignore a truncated trailing line if the app crashed mid-write.
            guard let fix = try? decoder.decode(Fix.self, from: Data(rawLine)) else { continue }
            if let last = ride.fixes.last {
                guard fix.time > last.time else { continue }
                let distance = CLLocation(latitude: last.lat, longitude: last.lng)
                    .distance(from: CLLocation(latitude: fix.lat, longitude: fix.lng))
                ride.meters += max(0, distance)
            }
            ride.fixes.append(fix)
            mergedAny = true
        }
        return mergedAny
    }

    func start(_ mode: String, startName: String? = nil, endName: String? = nil) {
        finish()
        pendingLeanDeg = nil; pendingForwardG = nil; pendingPeakG = nil; pendingTelemetryAt = .distantPast
        let ride = Ride(started: Date(), mode: mode, startName: startName, endName: endName)
        active = ride
        checkpointMetadata()
        openActiveJournal(for: ride.id)
    }
    func recordTelemetry(leanDeg: Double, forwardG: Double, peakG: Double) {
        guard leanDeg.isFinite, forwardG.isFinite, peakG.isFinite else { return }
        if Date().timeIntervalSince(pendingTelemetryAt) > 4.0 {
            pendingLeanDeg = nil; pendingForwardG = nil; pendingPeakG = nil
        }
        if abs(leanDeg) >= abs(pendingLeanDeg ?? 0) { pendingLeanDeg = leanDeg }
        if abs(forwardG) >= abs(pendingForwardG ?? 0) { pendingForwardG = forwardG }
        if peakG >= (pendingPeakG ?? 0) { pendingPeakG = peakG }
        pendingTelemetryAt = Date()
    }
    func fix(_ l: CLLocation) {
        guard var ride = active, l.horizontalAccuracy >= 0, l.horizontalAccuracy <= 60,
              abs(l.timestamp.timeIntervalSinceNow) < 15 else { return }
        if let last = ride.fixes.last {
            guard l.timestamp > last.time else { return }
            let distance = CLLocation(latitude: last.lat, longitude: last.lng).distance(from: l)
            guard distance / l.timestamp.timeIntervalSince(last.time) < 90 else { return }
            guard distance >= 3 || l.timestamp.timeIntervalSince(last.time) >= 10 else { return }
            ride.meters += distance
        }
        let freshTelem = Date().timeIntervalSince(pendingTelemetryAt) <= 4.0
        let lean = freshTelem ? pendingLeanDeg : nil
        let fwd = freshTelem ? pendingForwardG : nil
        let pk = freshTelem ? pendingPeakG : nil
        pendingLeanDeg = nil; pendingForwardG = nil; pendingPeakG = nil
        let newFix = Fix(lat: l.coordinate.latitude, lng: l.coordinate.longitude, time: l.timestamp,
                         speed: max(0, l.speed), leanDeg: lean, forwardG: fwd, peakG: pk)
        ride.fixes.append(newFix)
        active = ride
        appendFixToJournal(newFix, rideID: ride.id)
    }
    private func checkpointMetadata() {
        guard let ride = active else { return }
        do { try write(ride) } catch { self.error = "轨迹保存失败：\(error.localizedDescription)" }
    }
    func finish() {
        guard var ride = active else { return }
        ride.ended = ride.fixes.last?.time ?? Date()
        active = nil
        closeActiveJournal()
        do {
            try write(ride)
            try? FileManager.default.removeItem(at: journalURL(for: ride.id))
            rides.insert(ride, at: 0)
        } catch { self.error = "轨迹保存失败：\(error.localizedDescription)" }
    }
    func remove(_ ride: Ride) {
        do {
            try FileManager.default.removeItem(at: rideURL(for: ride.id))
            try? FileManager.default.removeItem(at: journalURL(for: ride.id))
            rides.removeAll { $0.id == ride.id }
        }
        catch { self.error = error.localizedDescription }
    }
    func resolveAddresses(for id: UUID, force: Bool = false) {
        guard let ride = rides.first(where: { $0.id == id }), let first = ride.fixes.first, let last = ride.fixes.last else { return }
        guard !Settings.shared.amapKeyInUse.isEmpty else { addressErrors[id] = "请先在设置中配置高德服务，再补全地点"; return }
        for (start, fix) in [(true, first), (false, last)] {
            let address = start ? ride.startAddress : ride.endAddress
            guard address?.isEmpty != false else { continue }
            let key = id.uuidString + (start ? ":start" : ":end")
            guard resolvingEndpoints.insert(key).inserted else { continue }
            RideAddressResolver.shared.resolve(lat: fix.lat, lng: fix.lng, force: force) { [weak self] address in
                guard let self = self else { return }
                self.resolvingEndpoints.remove(key)
                guard let index = self.rides.firstIndex(where: { $0.id == id }) else { return }
                guard let address = address else { self.addressErrors[id] = "暂未获取地点，请检查网络后重试"; return }
                var updated = self.rides[index]
                let endpoint = start ? updated.fixes.first : updated.fixes.last
                guard endpoint?.time == fix.time, endpoint?.lat == fix.lat, endpoint?.lng == fix.lng else { return }
                if start { updated.startAddress = address } else { updated.endAddress = address }
                do {
                    try self.write(updated); self.rides[index] = updated
                    if updated.startAddress != nil && updated.endAddress != nil { self.addressErrors.removeValue(forKey: id) }
                }
                catch { self.error = "地点保存失败：\(error.localizedDescription)" }
            }
        }
    }
    func export(_ ride: Ride) throws -> URL {
        let formatter = ISO8601DateFormatter()
        let points = ride.fixes.map { f -> String in
            var ext = ""
            if f.leanDeg != nil || f.forwardG != nil || f.peakG != nil {
                ext = "<extensions>"
                if let l = f.leanDeg { ext += String(format: "<lean>%.1f</lean>", l) }
                if let fg = f.forwardG { ext += String(format: "<fwd_g>%.2f</fwd_g>", fg) }
                if let pg = f.peakG { ext += String(format: "<peak_g>%.2f</peak_g>", pg) }
                ext += "</extensions>"
            }
            return "<trkpt lat=\"\(f.lat)\" lon=\"\(f.lng)\"><time>\(formatter.string(from: f.time))</time>\(ext)</trkpt>"
        }.joined()
        let xml = "<?xml version=\"1.0\" encoding=\"UTF-8\"?><gpx version=\"1.1\" creator=\"MotoNav\" xmlns=\"http://www.topografix.com/GPX/1/1\"><trk><name>MotoNav</name><trkseg>\(points)</trkseg></trk></gpx>"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("MotoNav-\(ride.id).gpx")
        try Data(xml.utf8).write(to: url, options: .atomic); return url
    }
}

/// Statistics follow the saved real GPS tracks; simulated sessions never enter this store.
struct RideSummary {
    let meters: Double
    let navigationCount: Int
    let ridingCount: Int
    let seconds: TimeInterval
    var averageKmh: Double { seconds > 0 ? meters / 1000 / (seconds / 3600) : 0 }
    static func hoursText(_ seconds: TimeInterval) -> String { String(format: "%.1f", max(0, seconds) / 3600) }
    init(rides: [RideRecorder.Ride], active: RideRecorder.Ride? = nil) {
        let completed = rides.filter { $0.fixes.count >= 2 }
        let current = active.flatMap { $0.fixes.count >= 2 ? $0 : nil }
        meters = completed.reduce(0) { $0 + max(0, $1.meters) } + max(0, current?.meters ?? 0)
        navigationCount = completed.filter { $0.mode != "巡航" }.count
        ridingCount = completed.count
        let all = completed + (current.map { [$0] } ?? [])
        seconds = all.reduce(0) { sum, ride in
            sum + max(0, (ride.ended ?? ride.fixes.last?.time ?? ride.started).timeIntervalSince(ride.started))
        }
    }
}

struct RideHistoryView: View {
    @ObservedObject var recorder = RideRecorder.shared
    var filter = RideFilter()
    @State private var selectedMonth: Date?
    @Environment(\.dismiss) private var dismiss
    private var matchingRides: [RideRecorder.Ride] { recorder.rides.filter { filter.includes(mode: $0.mode, started: $0.started) } }
    private var months: [Date] { RideCalendar.months(in: matchingRides.map(\.started)) }
    private var month: Date {
        if let selectedMonth = selectedMonth, months.contains(selectedMonth) { return selectedMonth }
        return months.first ?? RideCalendar.month(of: Date())
    }
    private var filtered: [RideRecorder.Ride] { matchingRides.filter { RideCalendar.month(of: $0.started) == month } }
    private var days: [Date] { Array(Set(filtered.map { Calendar.current.startOfDay(for: $0.started) })).sorted(by: >) }
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                if !months.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(months, id: \.self) { value in
                                Button { selectedMonth = value } label: {
                                    Text(monthLabel(value)).font(.subheadline.weight(.semibold))
                                        .foregroundColor(value == month ? AppTheme.accent : AppTheme.sub)
                                        .padding(.horizontal, 15).padding(.vertical, 12)
                                        .background(Capsule().fill(value == month ? AppTheme.accentSoft : AppTheme.card))
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }
                monthlySummary
                if filtered.isEmpty { Text("还没有历史轨迹").foregroundColor(AppTheme.sub).padding(.vertical, 30) }
                ForEach(days, id: \.self) { day in
                    Text(day, format: .dateTime.month().day()).font(.title3.weight(.bold)).foregroundColor(AppTheme.text)
                    ForEach(filtered.filter { Calendar.current.isDate($0.started, inSameDayAs: day) }) { ride in
                        NavigationLink(destination: RideDetailView(ride: ride)) { RideHistoryCard(ride: ride) }
                            .buttonStyle(.plain).onAppear { recorder.resolveAddresses(for: ride.id) }
                    }
                }
                if !recorder.error.isEmpty { Text(ContentView.userMessage(recorder.error)).font(.caption).foregroundColor(AppTheme.red) }
            }.padding(16)
        }.background(RideDashboardPalette.background.ignoresSafeArea()).navigationTitle("历史轨迹")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
    }
    private var monthlySummary: some View {
        let summary = RideSummary(rides: filtered)
        return HStack(alignment: .top, spacing: 10) {
            metric(String(format: "%.1f", summary.meters / 1000), unit: "km", title: "月骑行里程")
            metric(RideSummary.hoursText(summary.seconds), unit: "h", title: "骑行时长")
            metric(String(format: "%.1f", summary.averageKmh), unit: "km/h", title: "平均速度")
        }.padding(20).background(RoundedRectangle(cornerRadius: 22).fill(AppTheme.card))
    }
    private func metric(_ value: String, unit: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.caption).foregroundColor(AppTheme.sub)
            (Text(value).font(.system(size: 24, weight: .bold, design: .rounded)) + Text(" " + unit).font(.caption2))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.65).foregroundColor(AppTheme.text)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func monthLabel(_ value: Date) -> String {
        let formatter = DateFormatter(); formatter.dateFormat = "yyyy年M月"
        return formatter.string(from: value)
    }
}
struct ExportSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct FavoritePlacesView: View {
    @ObservedObject private var favorites = Favorites.shared
    @State private var removing: Favorites.Place?
    @Environment(\.dismiss) private var dismiss
    let choose: (Favorites.Place) -> Void
    private var places: [Favorites.Place] {
        favorites.places.filter {
            $0.id != favorites.home?.id && $0.id != favorites.company?.id && $0.name != "家" && $0.name != "公司"
        }
    }
    var body: some View {
        List {
            if places.isEmpty { Text("还没有收藏地点").foregroundColor(AppTheme.sub) }
            ForEach(places) { place in
                Button {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { choose(place) }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "star").foregroundColor(AppTheme.accent)
                        Text(place.name).foregroundColor(AppTheme.text)
                        Spacer(minLength: 6)
                        Image(systemName: "chevron.right").font(.caption).foregroundColor(AppTheme.sub)
                    }.padding(.vertical, 8)
                }.buttonStyle(.plain)
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) { removing = place } label: { Label("删除", systemImage: "trash") }
                }
            }
        }.listStyle(.insetGrouped).navigationTitle("收藏地点").navigationBarTitleDisplayMode(.inline)
            .navigationBarHidden(false).background(InteractivePopEnabler())
            .alert("删除这个收藏地点？", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
                Button("删除", role: .destructive) { if let place = removing { favorites.remove(place) }; removing = nil }
                Button("取消", role: .cancel) { removing = nil }
            }
    }
}
