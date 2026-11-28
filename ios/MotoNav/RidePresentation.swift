import Foundation

struct RideFilter {
    enum Period: String, CaseIterable, Identifiable {
        case all = "全部", week = "本周", month = "本月", year = "今年"
        var id: String { rawValue }
    }
    enum Mode: String, CaseIterable, Identifiable {
        case all = "全部骑行", navigation = "导航", cruise = "巡航"
        var id: String { rawValue }
    }
    var mode: Mode = .all
    var month: Date?
    var period: Period = .all
    var isActive: Bool { mode != .all || month != nil || period != .all }
    func includes(mode rideMode: String, started: Date, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        let matchesMode = mode == .all || (mode == .cruise ? rideMode == "巡航" : rideMode != "巡航")
        let component: Calendar.Component? = period == .week ? .weekOfYear : period == .month ? .month : period == .year ? .year : nil
        let interval = component.flatMap { calendar.dateInterval(of: $0, for: now) }
        let matchesPeriod = interval.map { started >= $0.start && started < $0.end } ?? true
        return matchesMode && matchesPeriod && (month == nil || RideCalendar.month(of: started, calendar: calendar) == month)
    }
    var label: String {
        [period == .all ? nil : period.rawValue, mode == .all ? nil : mode.rawValue, month.map { RideCardText.month($0) }].compactMap { $0 }.joined(separator: " · ")
    }
}

enum RideCardText {
    private static func formatted(_ date: Date, _ format: String) -> String {
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "zh_CN"); formatter.dateFormat = format
        return formatter.string(from: date)
    }
    static func date(_ value: Date) -> String {
        formatted(value, Calendar.current.component(.year, from: value) == Calendar.current.component(.year, from: Date()) ? "M月dd日" : "yyyy年M月dd日")
    }
    static func weekday(_ value: Date) -> String { formatted(value, "EEE") }
    static func fullDate(_ value: Date) -> String { formatted(value, "yyyy年M月d日（EEE）") }
    static func month(_ value: Date) -> String { formatted(value, "yyyy年M月") }
    static func end(_ ride: RideRecorder.Ride) -> Date { ride.ended ?? ride.fixes.last?.time ?? ride.started }
    static func timeRange(_ ride: RideRecorder.Ride) -> String {
        let last = end(ride)
        return formatted(ride.started, "HH:mm") + " - " + formatted(last, Calendar.current.isDate(ride.started, inSameDayAs: last) ? "HH:mm" : "M月d日 HH:mm")
    }
    static func title(_ ride: RideRecorder.Ride) -> String {
        let start = ride.startAddress?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let end = ride.endAddress?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if start.isEmpty && end.isEmpty { return (ride.mode == "巡航" ? "自由骑行" : "导航骑行") + " · 地点待补全" }
        if start == end { return shortAddress(start) + (ride.mode == "巡航" ? " · 自由骑行" : " · 往返骑行") }
        return (start.isEmpty ? "起点待补全" : shortAddress(start)) + " → " + (end.isEmpty ? "终点待补全" : shortAddress(end))
    }
    static func endpoints(_ ride: RideRecorder.Ride) -> (start: String, end: String)? {
        let start = ride.startAddress?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let end = ride.endAddress?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard start != end else { return nil }
        return (start.isEmpty ? "起点待补全" : shortAddress(start), end.isEmpty ? "终点待补全" : shortAddress(end))
    }
    /// Display only: persisted full addresses remain available in ride details.
    static func shortAddress(_ address: String, limit: Int = 12) -> String {
        var text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixes = ["^中国(?=(?:.{2,8}?省|(?:内蒙古|广西壮族|西藏|宁夏回族|新疆维吾尔)自治区|.{2,8}?市))", "^(?:.{2,8}?省|(?:内蒙古|广西壮族|西藏|宁夏回族|新疆维吾尔)自治区)",
                        "^.{2,8}?市", "^.{1,8}?(?:自治县|市辖区|新区|区|县|旗)", "^.{1,10}?(?:街道|镇|乡)"]
        // Strip administrative levels only when a useful local address remains.
        var removedAdministrativeLevel = false
        for (index, pattern) in prefixes.enumerated() {
            if index >= 3 && !removedAdministrativeLevel { continue }
            if let range = text.range(of: pattern, options: .regularExpression), range.upperBound < text.endIndex {
                text.removeSubrange(range)
                if index == 1 || index == 2 { removedAdministrativeLevel = true }
            }
        }
        let budget = max(5, limit)
        guard text.count > budget else { return text }
        let head = (budget - 1) / 2
        return String(text.prefix(head)) + "…" + String(text.suffix(budget - head - 1))
    }
    static func maximum(_ ride: RideRecorder.Ride) -> String {
        guard let speed = ride.fixes.map(\.speed).filter({ $0.isFinite && $0 >= 0 }).max() else { return "—" }
        return String(format: "%.0f", speed * 3.6)
    }
    static func duration(_ ride: RideRecorder.Ride) -> String {
        let seconds = max(0, Int(end(ride).timeIntervalSince(ride.started)))
        if seconds < 60 { return "\(seconds) 秒" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes) 分钟" }
        return "\(minutes / 60)小时" + (minutes % 60 == 0 ? "" : "\(minutes % 60)分")
    }
    static func elapsed(_ ride: RideRecorder.Ride) -> String {
        let seconds = max(0, Int(end(ride).timeIntervalSince(ride.started)))
        if seconds >= 3600 { return String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60) }
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
    static func average(_ ride: RideRecorder.Ride) -> String {
        let seconds = max(0, end(ride).timeIntervalSince(ride.started))
        return String(format: "%.0f", seconds > 0 ? max(0, ride.meters) / seconds * 3.6 : 0)
    }
}

enum RideAddressKey {
    static func make(lat: Double, lng: Double) -> String? {
        guard lat.isFinite, lng.isFinite, abs(lat) <= 90, abs(lng) <= 180 else { return nil }
        return String(format: "%.5f,%.5f", locale: Locale(identifier: "en_US_POSIX"), lat, lng)
    }
}

enum RideCalendar {
    static func month(of date: Date, calendar: Calendar = .current) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
    }
    static func months(in dates: [Date], calendar: Calendar = .current) -> [Date] {
        Array(Set(dates.map { month(of: $0, calendar: calendar) })).sorted(by: >)
    }
}

/// A route must remain current until the results panel finishes dismissing.
struct RoutePresentationState {
    struct Start: Equatable { let routeID: UUID; let simulation: Bool }
    var isPresented = false
    private(set) var pendingStart: Start?
    mutating func routesChanged(_ routeIDs: [UUID]) {
        pendingStart = nil
        isPresented = !routeIDs.isEmpty
    }
    mutating func requestStart(routeID: UUID, simulation: Bool, available: [UUID]) {
        guard available.contains(routeID) else { return }
        pendingStart = Start(routeID: routeID, simulation: simulation)
        isPresented = false
    }
    mutating func consumeStart(available: [UUID]) -> Start? {
        defer { pendingStart = nil }
        guard let request = pendingStart, available.contains(request.routeID) else { return nil }
        return request
    }
}

/// Typing does not request POIs; editing an already submitted query drops its old results.
struct DestinationSearchState {
    private(set) var submittedQuery: String?
    var isShowingResults: Bool { submittedQuery != nil }
    @discardableResult mutating func submit(_ query: String) -> Bool {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { reset(); return false }
        submittedQuery = query
        return true
    }
    mutating func queryChanged(_ query: String) -> Bool {
        guard let submittedQuery = submittedQuery, submittedQuery != query else { return false }
        reset(); return true
    }
    mutating func reset() { submittedQuery = nil }
}
