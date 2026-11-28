import SwiftUI
import MapKit
import CoreLocation

/// 轨迹缩略 / 详情：用已有 Ride.fixes 画 MapKit 折线（无需高德 Key）。
/// `compactMarkers`：列表缩略用小圆点，避免 MKMarker 图钉占满 64pt 缩略图。
/// Keep the system map attribution visible in thumbnails and detail views.
struct RideTrackMapView: UIViewRepresentable {
    let fixes: [RideRecorder.Fix]
    var interactive = false
    var lineWidth: CGFloat = 4
    /// 列表缩略：小圆点；详情可略大。
    var compactMarkers = false

    func makeCoordinator() -> Coord { Coord(compactMarkers: compactMarkers) }

    func makeUIView(context: Context) -> MKMapView {
        let m = MKMapView(frame: .zero)
        m.isZoomEnabled = interactive
        m.isScrollEnabled = interactive
        m.isRotateEnabled = false
        m.isPitchEnabled = false
        m.showsCompass = false
        m.showsScale = false
        m.showsTraffic = false
        m.showsBuildings = false
        m.showsUserLocation = false
        m.pointOfInterestFilter = .excludingAll
        m.delegate = context.coordinator
        context.coordinator.lineWidth = lineWidth
        context.coordinator.compactMarkers = compactMarkers
        return m
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        context.coordinator.lineWidth = lineWidth
        context.coordinator.compactMarkers = compactMarkers
        let stamp="\(fixes.count)|\(fixes.first?.time.timeIntervalSince1970 ?? 0)|\(fixes.last?.time.timeIntervalSince1970 ?? 0)"
        guard context.coordinator.stamp != stamp else{return}
        context.coordinator.stamp=stamp
        map.removeOverlays(map.overlays)
        map.removeAnnotations(map.annotations)
        guard fixes.count >= 2 else {
            if let first = fixes.first {
                map.setRegion(MKCoordinateRegion(
                    center: CLLocationCoordinate2D(latitude: first.lat, longitude: first.lng),
                    span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)), animated: false)
            }
            return
        }
        var coords = fixes.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lng) }
        let poly = MKPolyline(coordinates: &coords, count: coords.count)
        map.addOverlay(poly)
        if let s = coords.first {
            let a = MKPointAnnotation(); a.coordinate = s; a.title = "起"; map.addAnnotation(a)
        }
        if let e = coords.last {
            let a = MKPointAnnotation(); a.coordinate = e; a.title = "终"; map.addAnnotation(a)
        }
        let pad: CGFloat = compactMarkers ? 6 : 24
        map.setVisibleMapRect(poly.boundingMapRect, edgePadding: UIEdgeInsets(top: pad, left: pad, bottom: pad + (compactMarkers ? 18 : 8), right: pad), animated: false)
    }

    final class Coord: NSObject, MKMapViewDelegate {
        var stamp=""
        var lineWidth: CGFloat = 4
        var compactMarkers = false
        init(compactMarkers: Bool) { self.compactMarkers = compactMarkers }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let p = overlay as? MKPolyline {
                let r = MKPolylineRenderer(polyline: p)
                r.strokeColor = UIColor(red: 0, green: 0.478, blue: 1, alpha: 1)
                r.lineWidth = lineWidth
                r.lineCap = .round
                r.lineJoin = .round
                return r
            }
            return MKOverlayRenderer(overlay: overlay)
        }
        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if annotation is MKUserLocation { return nil }
            let start = annotation.title == "起"
            let fill = start ? UIColor.systemGreen : UIColor.systemRed
            // 自定义小圆点：缩略约 7pt，详情约 11pt（远小于默认 MKMarker 图钉）
            let id = compactMarkers ? "ride-pt-compact" : "ride-pt-detail"
            let v = mapView.dequeueReusableAnnotationView(withIdentifier: id)
                ?? MKAnnotationView(annotation: annotation, reuseIdentifier: id)
            v.annotation = annotation
            let d: CGFloat = compactMarkers ? 7 : 11
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: d + 2, height: d + 2))
            v.image = renderer.image { ctx in
                let c = ctx.cgContext
                c.setFillColor(fill.cgColor)
                c.fillEllipse(in: CGRect(x: 1, y: 1, width: d, height: d))
                c.setStrokeColor(UIColor.white.withAlphaComponent(0.92).cgColor)
                c.setLineWidth(compactMarkers ? 1 : 1.5)
                c.strokeEllipse(in: CGRect(x: 1, y: 1, width: d, height: d))
            }
            v.centerOffset = .zero
            v.canShowCallout = false
            v.displayPriority = .required
            return v
        }
    }
}

struct RideListRow: View {
    let ride: RideRecorder.Ride
    var body: some View {
        HStack(spacing: 12) {
            RideTrackMapView(fixes: ride.fixes, interactive: false, lineWidth: 2.5, compactMarkers: true)
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(rideTitle(ride))
                    .font(.body.weight(.semibold))
                    .foregroundColor(AppTheme.text)
                    .lineLimit(1)
                Text(ride.started, style: .date)
                    .font(.caption)
                    .foregroundColor(AppTheme.sub)
                Text("\(NaviBridge.distText(Int(ride.meters))) · \(durationText(ride))")
                    .font(.caption)
                    .foregroundColor(AppTheme.sub)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundColor(AppTheme.sub.opacity(0.7))
        }
        .padding(.vertical, 4)
    }
}

struct RideFeatureCard: View {
    let ride: RideRecorder.Ride
    var showDate = true
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showDate { HStack {
                Text(ride.started, style: .date).font(.subheadline.weight(.semibold))
                Spacer()
                Text(ride.mode).font(.caption).foregroundColor(AppTheme.sub)
            }.padding(.horizontal, 16).padding(.vertical, 12).background(AppTheme.accentSoft) }
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 12) {
                        endpoint(ride.started, name: ride.endpointText(start: true), fallback: "位置待补全", color: AppTheme.accent)
                        endpoint(ride.ended ?? ride.fixes.last?.time ?? ride.started, name: ride.endpointText(start: false), fallback: "位置待补全", color: AppTheme.text)
                    }
                    Spacer(minLength: 0)
                    RideTrackMapView(fixes: ride.fixes, interactive: false, lineWidth: 3, compactMarkers: true)
                        .frame(width: 72, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                HStack(alignment: .top, spacing: 6) {
                    metric(NaviBridge.distText(Int(ride.meters)), label: "骑行里程")
                    metric(durationText(ride), label: "骑行时长")
                    metric(avgSpeedText(ride), label: "平均速度")
                    metric(maxSpeedText(ride), label: "最高速度")
                }
            }.padding(16)
        }.foregroundColor(AppTheme.text)
            .background(RoundedRectangle(cornerRadius: 20).fill(AppTheme.card))
            .clipShape(RoundedRectangle(cornerRadius: 20))
    }
    private func endpoint(_ date: Date, name: String?, fallback: String, color: Color) -> some View {
        HStack(spacing: 8) {
            Text(date, style: .time).font(.caption2).monospacedDigit().foregroundColor(AppTheme.sub)
            Circle().fill(color).frame(width: 6, height: 6)
            Text(name.flatMap { $0.isEmpty ? nil : $0 } ?? fallback)
                .font(.subheadline).lineLimit(2).foregroundColor(AppTheme.text)
        }
    }
    private func metric(_ value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(value).font(.subheadline.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.caption2).foregroundColor(AppTheme.sub)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Ride fixes and GPX are WGS84. Project only the overlay drawn on the AMap base.
private struct AMapRideDetail: UIViewRepresentable {
    let ride: RideRecorder.Ride
    func makeCoordinator() -> RouteMapDelegate { RouteMapDelegate() }

    func makeUIView(context: Context) -> RoutePreviewMap {
        let map = RoutePreviewMap(frame: .zero)
        map.delegate = context.coordinator.asDelegate
        return map
    }

    func updateUIView(_ map: RoutePreviewMap, context: Context) {
        let key = "\(ride.id)|\(ride.fixes.count)|\(ride.fixes.last?.time.timeIntervalSince1970 ?? 0)"
        guard key != context.coordinator.key else { return }
        context.coordinator.key = key
        if let overlays = map.overlays { map.removeOverlays(overlays) }
        if let pins = map.annotations { map.removeAnnotations(pins) }
        var points = ride.fixes.map { fix in
            let gps = CLLocationCoordinate2D(latitude: fix.lat, longitude: fix.lng)
            return AMapDataAvailableForCoordinate(gps) ? AMapCoordinateConvert(gps, .GPS) : gps
        }
        guard let first = points.first, let last = points.last else { return }
        for (name, point) in [("起点", first), ("终点", last)] {
            let pin = MAPointAnnotation()
            pin.title = name
            pin.coordinate = point
            map.addAnnotation(pin)
        }
        if let leanFix = ride.maxLeanFix, let deg = leanFix.leanDeg {
            let gps = CLLocationCoordinate2D(latitude: leanFix.lat, longitude: leanFix.lng)
            let pin = MAPointAnnotation()
            pin.title = String(format: "最大压弯 %@%.0f°", deg < 0 ? "左" : "右", abs(deg))
            pin.coordinate = AMapDataAvailableForCoordinate(gps) ? AMapCoordinateConvert(gps, .GPS) : gps
            map.addAnnotation(pin)
        }
        if let brakeFix = ride.maxBrakeFix, let g = brakeFix.forwardG {
            let gps = CLLocationCoordinate2D(latitude: brakeFix.lat, longitude: brakeFix.lng)
            let pin = MAPointAnnotation()
            pin.title = String(format: "最大重刹 %.2fG", g)
            pin.coordinate = AMapDataAvailableForCoordinate(gps) ? AMapCoordinateConvert(gps, .GPS) : gps
            map.addAnnotation(pin)
        }
        guard points.count > 1, let line = MAPolyline(coordinates: &points, count: UInt(points.count)) else {
            map.setCenter(first, animated: false)
            map.setZoomLevel(16, animated: false)
            return
        }
        line.title = "ride"
        map.addOverlays([line])
        map.fit([line], padding: UIEdgeInsets(top: 48, left: 26, bottom: 32, right: 26))
    }
}

struct RideDetailView: View {
    let ride: RideRecorder.Ride
    @ObservedObject var recorder = RideRecorder.shared
    @State private var exportURL: URL?
    @State private var confirmDelete=false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let ride = recorder.rides.first(where: { $0.id == self.ride.id }) ?? self.ride
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Group {
                    if !Settings.shared.keysMissing, let first = ride.fixes.first,
                       AMapDataAvailableForCoordinate(CLLocationCoordinate2D(latitude: first.lat, longitude: first.lng)) {
                        AMapRideDetail(ride: ride)
                    } else {
                        RideTrackMapView(fixes: ride.fixes, interactive: true, lineWidth: 5, compactMarkers: false)
                    }
                }
                    .frame(height: 280)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                CardView {
                    Text(ride.endpointText(start: true)).font(.subheadline).foregroundColor(AppTheme.text)
                    Label(ride.endpointText(start: false), systemImage: "flag.checkered").font(.subheadline).foregroundColor(AppTheme.text)
                    if ride.startAddress == nil || ride.endAddress == nil {
                        Button("补全地点") { recorder.resolveAddresses(for: ride.id, force: true) }
                            .font(.caption).disabled(ride.fixes.isEmpty)
                        if let message = recorder.addressErrors[ride.id] { Text(message).font(.caption).foregroundColor(AppTheme.sub) }
                    }
                    HStack {
                        metric("距离", NaviBridge.distText(Int(ride.meters)))
                        metric("耗时", durationText(ride))
                        metric("平均", avgSpeedText(ride))
                        metric("最高", maxSpeedText(ride))
                    }
                    Divider().opacity(0.35)
                    row("出发", timeLabel(ride.started))
                    row("模式", ride.mode)
                    row("轨迹点", "\(ride.fixes.count)")
                }

                if ride.hasTelemetry {
                    CardView {
                        Label("压弯与重刹战报", systemImage: "flame.fill")
                            .font(.subheadline.weight(.bold)).foregroundColor(AppTheme.accent)
                        HStack {
                            metric("最大左倾", String(format: "%.0f°", ride.maxLeftLean))
                            metric("最大右倾", String(format: "%.0f°", ride.maxRightLean))
                            metric("最大重刹", String(format: "%.2fG", ride.maxBrakeG))
                            metric("峰值合G", String(format: "%.2fG", ride.maxPeakG))
                        }
                        if ride.maxLeanFix != nil || ride.maxBrakeFix != nil {
                            Text("已在上方轨迹地图标注最大压弯点与最大重刹点。")
                                .font(.caption).foregroundColor(AppTheme.sub)
                        }
                    }
                }

                HStack(spacing: 12) {
                    Button {
                        do { exportURL = try recorder.export(ride) }
                        catch { recorder.error = error.localizedDescription }
                    } label: {
                        Label("导出 GPX", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    Divider().frame(height: 22)
                    Button { confirmDelete = true } label: {
                        Label("删除", systemImage: "trash")
                            .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }.font(.subheadline.weight(.medium)).foregroundColor(AppTheme.text)
                    .background(RoundedRectangle(cornerRadius: 15).fill(AppTheme.card))
                if !recorder.error.isEmpty {
                    Text(recorder.error).font(.caption).foregroundColor(AppTheme.red)
                }
            }
            .padding(16)
        }
        .background(AppTheme.bg.ignoresSafeArea())
        .navigationBarHidden(false)
        .navigationTitle("导航详情")
        .navigationBarTitleDisplayMode(.inline)
        .background(InteractivePopEnabler())
        .onAppear { recorder.resolveAddresses(for: ride.id) }
        .alert("删除这条导航记录？",isPresented:$confirmDelete){Button("删除",role:.destructive){recorder.remove(ride);dismiss()};Button("取消",role:.cancel){}}
        .sheet(isPresented: Binding(get: { exportURL != nil }, set: { if !$0 { exportURL = nil } })) {
            if let url = exportURL { ExportSheet(url: url) }
        }
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Text(title).font(.caption2).foregroundColor(AppTheme.sub)
            Text(value).font(.subheadline.weight(.bold).monospacedDigit()).foregroundColor(AppTheme.text)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).foregroundColor(AppTheme.sub)
            Spacer()
            Text(v).foregroundColor(AppTheme.text)
        }
        .font(.subheadline)
    }
}

// MARK: - Ride formatting helpers

func rideTitle(_ ride: RideRecorder.Ride) -> String {
    ride.mode.isEmpty ? "导航记录" : ride.mode
}

func durationText(_ ride: RideRecorder.Ride) -> String {
    let end = ride.ended ?? ride.fixes.last?.time ?? ride.started
    let s = max(0, Int(end.timeIntervalSince(ride.started)))
    let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
    if h > 0 { return String(format: "%d:%02d:%02d", h, m, sec) }
    return String(format: "%02d:%02d", m, sec)
}

func timeLabel(_ date: Date) -> String {
    let cal = Calendar.current
    let f = DateFormatter()
    if cal.isDateInToday(date) {
        f.dateFormat = "今天 HH:mm"
    } else if cal.isDateInYesterday(date) {
        f.dateFormat = "昨天 HH:mm"
    } else {
        f.dateFormat = "M月d日 HH:mm"
    }
    return f.string(from: date)
}

func avgSpeedText(_ ride: RideRecorder.Ride) -> String {
    let end = ride.ended ?? ride.fixes.last?.time ?? ride.started
    let hours = max(end.timeIntervalSince(ride.started) / 3600.0, 1.0 / 3600.0)
    let kmh = (ride.meters / 1000.0) / hours
    return String(format: "%.0f km/h", kmh)
}

func maxSpeedText(_ ride: RideRecorder.Ride) -> String {
    let maxMps = ride.fixes.map(\.speed).max() ?? 0
    return String(format: "%.0f km/h", max(0, maxMps) * 3.6)
}

/// 确保系统侧滑返回手势可用（自定义根导航栏隐藏时偶发被关掉）。
struct InteractivePopEnabler: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController {
        let c = Controller()
        return c
    }
    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        (uiViewController as? Controller)?.enable()
    }
    final class Controller: UIViewController {
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            enable()
        }
        func enable() {
            guard let nav = navigationController else { return }
            nav.interactivePopGestureRecognizer?.isEnabled = true
            nav.interactivePopGestureRecognizer?.delegate = nil
        }
    }
}
