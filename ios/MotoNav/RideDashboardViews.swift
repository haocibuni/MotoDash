import SwiftUI
import UIKit

enum RideDashboardPalette {
    static let background = DeparturePalette.background
    static let divider = AppTheme.stroke.opacity(0.35)
}

struct RideDashboardHeader: View {
    @Binding var filter: RideFilter
    let dates: [Date]
    let showStatistics: () -> Void
    var body: some View {
        HStack {
            Text("轨迹").font(.system(size: 28, weight: .bold))
            Spacer()
            Menu {
                Picker("骑行类型", selection: $filter.mode) {
                    ForEach(RideFilter.Mode.allCases) { mode in Text(mode.rawValue).tag(mode) }
                }
                Menu("月份") {
                    Button { filter.month = nil } label: { Label("全部月份", systemImage: filter.month == nil ? "checkmark" : "calendar") }
                    ForEach(RideCalendar.months(in: dates), id: \.self) { month in
                        Button { filter.month = month; filter.period = .all } label: {
                            Label(RideCardText.month(month), systemImage: filter.month == month ? "checkmark" : "calendar")
                        }
                    }
                }
                if filter.isActive { Button("重置筛选") { filter = RideFilter() } }
            } label: { toolbarIcon("line.3.horizontal.decrease", selected: filter.mode != .all || filter.month != nil) }
                .accessibilityLabel("筛选轨迹")
            Button(action: showStatistics) { toolbarIcon("chart.bar.xaxis", selected: true) }
                .accessibilityLabel("骑行统计")
        }.foregroundColor(AppTheme.text).buttonStyle(.plain).padding(.horizontal, 2).frame(minHeight: 44)
    }
    private func toolbarIcon(_ symbol: String, selected: Bool = false) -> some View {
        Image(systemName: symbol).font(.system(size: 20, weight: .medium))
            .foregroundColor(selected ? AppTheme.accent : AppTheme.text)
            .frame(width: 40, height: 40).background(RoundedRectangle(cornerRadius: 14).fill(AppTheme.card.opacity(0.96)))
    }
}

struct RidePeriodSelector: View {
    @Binding var filter: RideFilter
    var body: some View {
        HStack(spacing: 4) {
            ForEach(RideFilter.Period.allCases) { period in
                Button { filter.period = period; filter.month = nil } label: {
                    Text(period.rawValue).font(.system(size: 13, weight: filter.period == period ? .semibold : .medium))
                        .foregroundColor(filter.period == period ? .white : AppTheme.sub)
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .background(Capsule().fill(filter.period == period ? AppTheme.accent : .clear))
                }.buttonStyle(.plain).accessibilityAddTraits(filter.period == period ? .isSelected : [])
            }
        }.padding(5).background(Capsule().fill(AppTheme.card.opacity(0.9)))
    }
}

struct RideDashboardSummary: View {
    let summary: RideSummary
    var body: some View {
        HStack(spacing: 0) {
            metric(String(format: "%.1f", summary.meters / 1000), unit: "km", label: "累计里程")
            Divider().frame(height: 26).overlay(RideDashboardPalette.divider)
            metric(RideSummary.hoursText(summary.seconds), unit: "h", label: "骑行时长")
            Divider().frame(height: 26).overlay(RideDashboardPalette.divider)
            metric("\(summary.ridingCount)", unit: "次", label: "骑行次数")
        }.padding(.horizontal, 10).padding(.vertical, 15).departureSurface(cornerRadius: 20)
    }
    private func metric(_ value: String, unit: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            (Text(value).font(.system(size: 25, weight: .bold)) + Text(" " + unit).font(.system(size: 11, weight: .medium)))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
            Text(label).font(.system(size: 11)).foregroundColor(AppTheme.sub).lineLimit(1)
        }.foregroundColor(AppTheme.text).frame(maxWidth: .infinity, alignment: .center)
    }
}

/// Dashboard and full history share the same concise address and real GPS map card.
struct RideHistoryCard: View {
    let ride: RideRecorder.Ride
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(RideCardText.fullDate(ride.started)).font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 0)
            }.padding(.horizontal, 14).padding(.vertical, 9)
                .background(AppTheme.accent.opacity(0.065))
            VStack(spacing: 12) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top, spacing: 7) {
                            Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                                .font(.system(size: 16, weight: .medium)).foregroundColor(AppTheme.accent).frame(width: 17)
                            Text(RideCardText.title(ride)).font(.system(size: 14, weight: .semibold))
                                .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                                .accessibilityLabel(ride.endpointText(start: true) + "，到，" + ride.endpointText(start: false))
                        }
                        HStack(spacing: 5) {
                            Image(systemName: "clock").font(.system(size: 11))
                            Text(RideCardText.timeRange(ride)).font(.system(size: 11)).monospacedDigit().lineLimit(2)
                        }.foregroundColor(AppTheme.sub)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    VStack(spacing: 6) {
                        Text(ride.mode == "巡航" ? "巡航" : "导航").font(.system(size: 10, weight: .medium))
                            .foregroundColor(AppTheme.sub).padding(.horizontal, 9).padding(.vertical, 3)
                            .background(Capsule().fill(AppTheme.sunken))
                        RideRouteMiniature(fixes: ride.fixes)
                            .frame(width: 62, height: 54).clipShape(RoundedRectangle(cornerRadius: 12))
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                HStack(spacing: 6) {
                    metric(String(format: "%.1f", max(0, ride.meters) / 1000), unit: "km", label: "里程")
                    metric(RideCardText.elapsed(ride), unit: "", label: "时长")
                    metric(RideCardText.average(ride), unit: "km/h", label: "平均速度")
                    metric(RideCardText.maximum(ride), unit: "km/h", label: "最高速度")
                }
            }.padding(14)
        }.foregroundColor(AppTheme.text).background(AppTheme.card.opacity(0.96))
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .shadow(color: AppTheme.accent.opacity(0.045), radius: 10, y: 4)
            .contentShape(RoundedRectangle(cornerRadius: 20))
    }
    private func metric(_ value: String, unit: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            (Text(value).font(.system(size: 15, weight: .bold)) + Text(unit.isEmpty ? "" : " " + unit).font(.system(size: 10, weight: .medium)))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
            Text(label).font(.system(size: 10)).foregroundColor(AppTheme.sub).lineLimit(1)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A basemap-free GPS trace stays legible at card size; details retain the full map.
private struct RideRouteMiniature: View {
    let fixes: [RideRecorder.Fix]
    var body: some View {
        GeometryReader { geometry in
            let points = projected(in: geometry.size)
            ZStack {
                AppTheme.accent.opacity(0.055)
                Canvas { context, size in
                    var grid = Path()
                    for fraction in [0.25, 0.5, 0.75] {
                        grid.move(to: CGPoint(x: size.width * fraction, y: 0))
                        grid.addLine(to: CGPoint(x: size.width * fraction, y: size.height))
                        grid.move(to: CGPoint(x: 0, y: size.height * fraction))
                        grid.addLine(to: CGPoint(x: size.width, y: size.height * fraction))
                    }
                    context.stroke(grid, with: .color(AppTheme.accent.opacity(0.06)), lineWidth: 0.7)
                    guard points.count > 1 else { return }
                    var route = Path(); route.addLines(points)
                    context.stroke(route, with: .color(.white.opacity(0.9)), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                    context.stroke(route, with: .color(AppTheme.accent), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    for (point, color) in [(points[0], AppTheme.green), (points[points.count - 1], AppTheme.red)] {
                        let circle = Path(ellipseIn: CGRect(x: point.x - 3, y: point.y - 3, width: 6, height: 6))
                        context.fill(circle, with: .color(color))
                        context.stroke(circle, with: .color(.white), lineWidth: 1.2)
                    }
                }
                if points.count < 2 { Image(systemName: "map").font(.system(size: 20)).foregroundColor(AppTheme.sub) }
            }
        }
    }
    private func projected(in size: CGSize) -> [CGPoint] {
        let valid = fixes.filter { $0.lat.isFinite && $0.lng.isFinite && abs($0.lat) <= 90 && abs($0.lng) <= 180 }
        guard let first = valid.first, valid.count > 1 else { return [] }
        let longitudeScale = max(0.01, cos(first.lat * .pi / 180))
        let points = valid.map { fix -> CGPoint in
            let longitude = (fix.lng - first.lng + 540).truncatingRemainder(dividingBy: 360) - 180
            return CGPoint(x: longitude * longitudeScale, y: first.lat - fix.lat)
        }
        let xs = points.map(\.x), ys = points.map(\.y)
        let minX = xs.min()!, maxX = xs.max()!, minY = ys.min()!, maxY = ys.max()!
        let span = max(maxX - minX, maxY - minY, 0.00001)
        let scale = max(0, min(size.width, size.height) - 16) / span
        return points.map { CGPoint(x: size.width / 2 + ($0.x - (minX + maxX) / 2) * scale,
                                    y: size.height / 2 + ($0.y - (minY + maxY) / 2) * scale) }
    }
}

struct RideStatisticsView: View {
    @ObservedObject private var recorder = RideRecorder.shared
    @Environment(\.dismiss) private var dismiss
    private var months: [Date] { RideCalendar.months(in: recorder.rides.map(\.started)) }
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("全部骑行").font(.headline)
                    RideDashboardSummary(summary: RideSummary(rides: recorder.rides, active: recorder.active))
                    Text("每月统计").font(.headline)
                    if months.isEmpty { Text("完成骑行后，这里会显示每月统计").font(.subheadline).foregroundColor(AppTheme.sub) }
                    ForEach(months, id: \.self) { month in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(RideCardText.month(month)).font(.subheadline.weight(.semibold))
                            RideDashboardSummary(summary: RideSummary(rides: recorder.rides.filter { RideCalendar.month(of: $0.started) == month }))
                        }
                    }
                }.padding(16).foregroundColor(AppTheme.text)
            }.background(RideDashboardPalette.background.ignoresSafeArea())
                .navigationTitle("骑行统计").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }.navigationViewStyle(.stack)
    }
}
