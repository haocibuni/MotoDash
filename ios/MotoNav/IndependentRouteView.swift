import SwiftUI
import CoreLocation

enum IndependentMode:String,CaseIterable,Identifiable {
    case motorcycle="摩托车",bicycle="自行车"
    var id:String{rawValue}
}

final class IndependentPlanner:ObservableObject {
    @Published var start:MotorPoint?
    @Published var end:MotorPoint?
    @Published var vias:[MotorPoint]=[]
    @Published var routes:[MotorRoute]=[]
    @Published var selected=0
    @Published var busy=false
    @Published var message=""
    private var generation=UUID()
    private var task:Task<Void,Never>?
    func invalidate(){generation=UUID();task?.cancel();task=nil;routes=[];selected=0;busy=false}
    func load(_ entry:SavedMotorPlan){
        guard entry.valid else{return}
        invalidate();start=entry.request.start;end=entry.request.end;vias=entry.request.vias
        message="已恢复起终点和途经点，点击规划获取最新路线"
    }
    func plan(_ mode:IndependentMode){
        guard !WebMotorSession.shared.running,!NaviBridge.shared.navigating,!NaviBridge.shared.cruising else{message="请先结束当前导航或巡航";return}
        guard !Settings.shared.keysMissing else{message="请先填写自己的高德 iOS Key";return}
        let origin:MotorPoint
        if let start=start{origin=start}else{
            guard let fix=LocationService.shared.location,fix.horizontalAccuracy>=0,fix.horizontalAccuracy<=100,abs(fix.timestamp.timeIntervalSinceNow)<15 else{
                message="当前位置尚未就绪，请等待定位或手动选择起点";LocationService.shared.start();return
            }
            let g=MapGeo.wgsToGcj(fix.coordinate.latitude,fix.coordinate.longitude)
            origin=MotorPoint(lat:g.lat,lng:g.lng,name:"我的位置")
        }
        guard let end=end else{message="请选择目的地";return}
        invalidate();let token=generation
        let request=MotorRequest(start:origin,end:end,vias:mode == .bicycle ? []:vias,bicycle:mode == .bicycle)
        busy=true;message="正在规划\(mode.rawValue)路线…"
        task=Task { @MainActor [weak self] in
            do{
                let result=try await MotorRoutes.load(request)
                guard let self=self,self.generation==token,!Task.isCancelled else{return}
                self.routes=result;self.selected=0;self.busy=false
                self.message="已找到 \(result.count) 条路线，请选择方案"
                if let first=result.first{MotorPlanHistory.shared.save(first)}
            }catch{
                guard let self=self,self.generation==token,!Task.isCancelled else{return}
                self.busy=false;self.message=error.localizedDescription
            }
        }
    }
}

struct MotorLoginView:View {
    @StateObject private var browser=MotorBrowser()
    let page:URL?
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        NavigationView{
            VStack{
                Text("仅在登录或验证时打开网页。登录保存在本机，正常规划可直接在 App 完成。").font(.caption).padding()
                MotorBrowserView(browser:browser)
                Text(ContentView.userMessage(browser.status)).font(.caption)
            }.navigationTitle("高德登录／验证").toolbar{ToolbarItem(placement:.confirmationAction){Button("完成"){dismiss()}}}
        }.onAppear{if let page=page{browser.web.load(URLRequest(url:page))}}
    }
}

struct IndependentPlannerView:View {
    @StateObject private var model=IndependentPlanner()
    @ObservedObject var guide=WebMotorSession.shared
    @ObservedObject var navi=NaviBridge.shared
    @ObservedObject var settings=Settings.shared
    @State private var mode:IndependentMode
    @State private var pick:Int?
    @State private var login=false
    @State private var loaded=false
    @State private var waypoints=false
    @State private var showHistory=false
    @State private var simulationSpeed=60
    @State private var routePresentation = RoutePresentationState()
    @State private var showNativePanel = false
    @State private var pendingNativeStart: Bool? = nil
    @State private var showNativeNavi = false
    private let initialDestination: MotorPoint?
    @Environment(\.dismiss) private var dismiss
    init(mode:IndependentMode, destination:MotorPoint? = nil){_mode=State(initialValue:mode);initialDestination=destination}
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("出行方式", selection: $mode) {
                        ForEach(IndependentMode.allCases) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented).onChange(of: mode) { _ in model.invalidate(); model.message = ""; navi.clearPlan() }
                    inputCard
                    HStack {
                        GlassChip(title: "路线历史", icon: "clock", compact: true) { showHistory = true }
                        Spacer()
                        if mode == .motorcycle { GlassChip(title: "高德登录／验证", compact: true) { login = true } }
                    }
                    if mode == .motorcycle {
                        if navi.calculating || (navi.routeOptions.isEmpty && !navi.info.isEmpty && navi.info != "（还没开始导航）") {
                            Text(navi.calculating ? "正在规划摩托车路线…" : ContentView.userMessage(navi.info))
                                .font(.footnote).foregroundColor(ContentView.sub)
                        }
                        if !navi.routeOptions.isEmpty {
                            GlassButton(title: "查看路线方案", icon: "map", style: .tinted) { showNativePanel = true }
                        }
                    } else {
                        if model.routes.isEmpty && !model.message.isEmpty {
                            Text(ContentView.userMessage(model.message)).font(.footnote).foregroundColor(ContentView.sub)
                        }
                        if !model.routes.isEmpty {
                            GlassButton(title: "查看路线方案", icon: "map", style: .tinted) { routePresentation.isPresented = true }
                        }
                    }
                }.padding(16)
            }.background(ContentView.bg.ignoresSafeArea()).navigationTitle("\(mode.rawValue)路线")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { NavigationHomeButton(action: returnHome) } }
        }.foregroundColor(AppTheme.text).tint(ContentView.pink)
        .sheet(isPresented: Binding(get: { pick != nil }, set: { if !$0 { pick = nil } })) {
            RoutePointPicker(title: pick == 0 ? "选择起点" : "选择目的地", near: model.start) { point in
                if pick == 0 { model.start = point } else { model.end = point }
                model.invalidate(); navi.clearPlan(); pick = nil
            }
        }
        .sheet(isPresented: $waypoints) { RouteWaypointEditor(points: model.vias, near: model.start) { points in model.vias = points; model.invalidate(); navi.clearPlan() } }
        .sheet(isPresented: $showHistory) { MotorHistoryView(bicycle: mode == .bicycle) { entry in model.load(entry); navi.clearPlan() } }
        .sheet(isPresented: $login) { MotorLoginView(page: nil) }
        .sheet(isPresented: $routePresentation.isPresented, onDismiss: startAfterPanelDismisses) { routeResultsPanel }
        .sheet(isPresented: $showNativePanel, onDismiss: startNativeAfterPanelDismisses) { nativeRouteResultsPanel }
        .fullScreenCover(isPresented: $showNativeNavi) { NaviScreen() }
        .onChange(of: model.routes.map(\.id)) { ids in routePresentation.routesChanged(ids) }
        .onChange(of: navi.routeOptions.map(\.id)) { ids in
            if mode == .motorcycle && !ids.isEmpty && !navi.navigating { showNativePanel = true }
        }
        .onAppear {
            guard !loaded else { return }; loaded = true
            LocationService.shared.start()
            if let destination = initialDestination { model.end = destination }
            else if let route = guide.route, route.request.bicycle == (mode == .bicycle), !guide.running {
                model.start = route.request.start; model.end = route.request.end; model.vias = route.request.vias; model.routes = [route]
            }
        }
    }
    private func returnHome() {
        NotificationCenter.default.post(name: .motonavReturnHome, object: nil)
        dismiss()
    }
    private var selectedRoute: MotorRoute? { model.routes.indices.contains(model.selected) ? model.routes[model.selected] : nil }
    private var inputCard: some View {
        CardView {
            Button { pick = 0 } label: { Label(model.start?.name.isEmpty == false ? model.start!.name : "我的位置（点此更改起点）", systemImage: "location") }
            if model.start != nil { Button("使用当前位置") { model.start = nil; model.invalidate(); navi.clearPlan() }.font(.caption) }
            Divider()
            Button { pick = 1 } label: { Label(model.end?.name.isEmpty == false ? model.end!.name : "输入目的地", systemImage: "mappin.and.ellipse") }
            if mode == .motorcycle {
                Button { waypoints = true } label: { Label(model.vias.isEmpty ? "添加途经点（最多三个）" : "途经：" + model.vias.map { $0.name }.joined(separator: " → "), systemImage: "point.topleft.down.curvedto.point.bottomright.up") }
            }
            let planningBusy = mode == .motorcycle ? navi.calculating : model.busy
            GlassButton(title: planningBusy ? "正在规划…" : "规划路线", style: .prominent, enabled: !planningBusy && model.end != nil) {
                if mode == .motorcycle, let end = model.end {
                    guard !Settings.shared.keysMissing else { model.message = "请先填写自己的高德 iOS Key"; return }
                    navi.planMotor(start: model.start, end: end, vias: model.vias)
                } else {
                    model.plan(mode)
                }
            }
        }
    }
    private var nativeRouteResultsPanel: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if navi.usingMotorFallback {
                        Text("已自动切换为不走高速路线（含多车道、红绿灯与路口放大图）")
                            .font(.caption).foregroundColor(AppTheme.sub)
                    }
                    if !navi.routeOptions.isEmpty {
                        RouteMapView(routes: navi.routeOptions, selected: navi.selectedRouteID,
                                     ghost: [], dest: navi.destCoord,
                                     vias: navi.vias.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lng) },
                                     night: settings.paletteNight)
                            .frame(height: 240)
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                    }
                    ForEach(navi.routeOptions) { option in
                        Button { navi.select(routeID: option.id) } label: {
                            HStack(spacing: 12) {
                                Image(systemName: navi.selectedRouteID == option.id ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(navi.selectedRouteID == option.id ? AppTheme.accent : AppTheme.sub)
                                VStack(alignment: .leading, spacing: 5) {
                                    Text("\(option.label) · \(NaviBridge.durText(option.timeS))").font(.headline)
                                    Text("\(NaviBridge.distText(option.length))\(option.lights > 0 ? " · \(option.lights) 个红绿灯" : "")")
                                        .font(.subheadline).foregroundColor(AppTheme.sub)
                                }
                                Spacer()
                            }.padding(16).foregroundColor(AppTheme.text)
                                .background(RoundedRectangle(cornerRadius: 16).fill(navi.selectedRouteID == option.id ? AppTheme.accentSoft : AppTheme.card))
                        }.buttonStyle(.plain)
                    }
                    Toggle("不走高速", isOn: $settings.avoidHighway)
                        .foregroundColor(AppTheme.text).tint(AppTheme.accent)
                        .onChange(of: settings.avoidHighway) { _ in navi.replan() }
                    Picker("模拟速度", selection: $simulationSpeed) {
                        ForEach(NavigationSpeed.values, id: \.self) { Text("\($0) km/h").tag($0) }
                    }.pickerStyle(.segmented)
                }.padding(16)
            }.background(AppTheme.bg.ignoresSafeArea()).navigationTitle("选择摩托车路线").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { GlassChip(title: "返回规划", icon: "chevron.left", compact: true) { showNativePanel = false } } }
                .safeAreaInset(edge: .bottom) {
                    HStack(spacing: 12) {
                        GlassButton(title: "开始导航", icon: "location.north.fill", style: .prominent, enabled: navi.routeReady && !navi.calculating) {
                            pendingNativeStart = false; showNativePanel = false
                        }
                        GlassButton(title: "模拟导航", icon: "play.fill", style: .tinted, enabled: navi.routeReady && !navi.calculating) {
                            pendingNativeStart = true; showNativePanel = false
                        }
                    }.padding(16).background(AppTheme.card)
                }
        }.tint(AppTheme.accent)
    }
    private func startNativeAfterPanelDismisses() {
        guard let simulate = pendingNativeStart else { return }
        pendingNativeStart = nil
        guard navi.routeReady, !navi.navigating, !navi.cruising, !guide.running else { return }
        if let end = model.end {
            History.shared.add(SearchService.Place(name: end.name, address: end.address ?? "", lat: end.lat, lng: end.lng))
        }
        navi.preferredSimulationSpeed = simulationSpeed
        navi.start(emulate: simulate)
        showNativeNavi = true
    }
    private var routeResultsPanel: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let route = selectedRoute {
                        MotorMap(route: route, position: nil, overview: true).frame(height: 240).clipShape(RoundedRectangle(cornerRadius: 18))
                        if !route.detailedGuidance {
                            Text("这条路线暂无分段转向指引，请按地图轨迹行进。")
                                .font(.footnote).foregroundColor(AppTheme.amber)
                        }
                    }
                    ForEach(Array(model.routes.enumerated()), id: \.offset) { index, route in
                        Button { model.selected = index } label: {
                            HStack(spacing: 12) {
                                Image(systemName: model.selected == index ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(model.selected == index ? AppTheme.accent : AppTheme.sub)
                                VStack(alignment: .leading, spacing: 5) {
                                    Text("方案 \(index + 1) · \(NaviBridge.durText(route.seconds))").font(.headline)
                                    Text(NaviBridge.distText(route.totalMeters)).font(.subheadline).foregroundColor(AppTheme.sub)
                                }
                                Spacer()
                            }.padding(16).foregroundColor(AppTheme.text)
                                .background(RoundedRectangle(cornerRadius: 16).fill(model.selected == index ? AppTheme.accentSoft : AppTheme.card))
                        }.buttonStyle(.plain)
                    }
                    Picker("模拟速度", selection: $simulationSpeed) {
                        ForEach(NavigationSpeed.values, id: \.self) { Text("\($0) km/h").tag($0) }
                    }.pickerStyle(.segmented)
                }.padding(16)
            }.background(AppTheme.bg.ignoresSafeArea()).navigationTitle("选择路线").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { GlassChip(title: "返回规划", icon: "chevron.left", compact: true) { routePresentation.isPresented = false } } }
                .safeAreaInset(edge: .bottom) {
                    HStack(spacing: 12) {
                        GlassButton(title: "开始导航", icon: "location.north.fill", style: .prominent, enabled: selectedRoute != nil && !model.busy) { requestStart(simulation: false) }
                        GlassButton(title: "模拟导航", icon: "play.fill", style: .tinted, enabled: selectedRoute != nil && !model.busy) { requestStart(simulation: true) }
                    }.padding(16).background(AppTheme.card)
                }
        }.tint(AppTheme.accent)
    }
    private func requestStart(simulation: Bool) {
        guard let route = selectedRoute else { return }
        routePresentation.requestStart(routeID: route.id, simulation: simulation, available: model.routes.map(\.id))
    }
    private func startAfterPanelDismisses() {
        guard let request = routePresentation.consumeStart(available: model.routes.map(\.id)),
              let route = model.routes.first(where: { $0.id == request.routeID }) else { return }
        begin(route, request.simulation)
    }
    private func begin(_ route:MotorRoute,_ simulate:Bool){
        guard !NaviBridge.shared.navigating,!NaviBridge.shared.cruising,!guide.running else{model.message="请先结束当前导航或巡航";return}
        History.shared.add(SearchService.Place(name:route.request.end.name,address:route.request.end.address ?? "",lat:route.request.end.lat,lng:route.request.end.lng))
        MotorPlanHistory.shared.save(route)
        guide.start(route,simulate:simulate,simulationSpeed:simulationSpeed)
    }
}

struct IndependentNavigationView: View {
    @ObservedObject var guide=WebMotorSession.shared
    @ObservedObject var settings=Settings.shared
    @ObservedObject var metadata=WebRouteMetadata.shared
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.height < 500
            ZStack {
                if let route = guide.route { MotorMap(route: route, position: guide.position, overview: guide.overview).ignoresSafeArea() }
                VStack(spacing: 12) {
                    HStack(alignment: .top) {
                        NavigationHomeButton(action: returnHome)
                        Spacer()
                        if compact { mapControls(horizontal: true) }
                    }
                    turnInstruction(compact: compact)
                    Spacer(minLength: 0)
                    if !compact {
                        HStack { Spacer(); mapControls(horizontal: false) }
                        Spacer(minLength: 0)
                    }
                    NavigationTripFooter(speed: guide.speed, meters: guide.remaining, seconds: guide.remainingSeconds,
                                         simulation: guide.simulation, paused: guide.paused,
                                         onPause: { guide.paused.toggle() }, onSpeed: { guide.speed = NavigationSpeed.next(guide.speed) },
                                         onEnd: { guide.stop(); guide.arrived = false; returnHome() })
                }.padding(14)
                if guide.arrived {
                    VStack(spacing: 18) {
                        Image(systemName: "flag.checkered").font(.largeTitle).foregroundColor(AppTheme.accent)
                        Text("已到达目的地").font(.title2.bold())
                        Button("返回主页") { guide.arrived = false; returnHome() }
                    }.padding(30).background(RoundedRectangle(cornerRadius: 22).fill(AppTheme.card))
                }
            }
        }.foregroundColor(AppTheme.text).tint(AppTheme.accent)
    }
    private func returnHome() {
        NotificationCenter.default.post(name: .motonavReturnHome, object: nil)
        dismiss()
    }
    private func turnInstruction(compact: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: arrow).font(.system(size: 25, weight: .bold)).foregroundColor(.white)
                .frame(width: 48, height: 48).background(RoundedRectangle(cornerRadius: 14).fill(AppTheme.accent))
            VStack(alignment: .leading, spacing: 5) {
                Text(NaviBridge.distText(guide.turnMetres)).font(.system(size: compact ? 22 : 28, weight: .bold, design: .rounded))
                Text(guide.instruction).font(.headline).lineLimit(2)
                if !compact && !navigationNotice.isEmpty { Text(navigationNotice).font(.caption).foregroundColor(AppTheme.sub) }
            }
            Spacer(minLength: 0)
        }.padding(compact ? 12 : 16).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 22).fill(AppTheme.card))
    }
    @ViewBuilder private func mapControls(horizontal: Bool) -> some View {
        if horizontal { HStack(spacing: 10) { overviewButton; muteButton } }
        else { VStack(spacing: 16) { overviewButton; muteButton } }
    }
    private var overviewButton: some View {
        NavigationMapButton(icon: guide.overview ? "location.north.fill" : "viewfinder", title: guide.overview ? "跟随" : "全览", selected: guide.overview) { guide.overview.toggle() }
    }
    private var muteButton: some View {
        NavigationMapButton(icon: settings.voiceMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", title: settings.voiceMuted ? "播报" : "静音", selected: settings.voiceMuted) {
            settings.voiceMuted.toggle(); if settings.voiceMuted { Speech.shared.stopNow() }
        }.accessibilityValue(settings.voiceMuted ? "已静音" : "播报已开启")
    }
    private var navigationNotice:String {
        if guide.status.contains("重算失败") {return "重新规划暂未完成，将保留当前路线"}
        if guide.status.contains("正在重新规划") {return "偏离路线，正在重新规划…"}
        if guide.status.contains("已偏离路线") {return "已偏离路线"}
        if guide.status.contains("GPS") {return "定位信号较弱"}
        if guide.route?.detailedGuidance == false {return "按路线行进 · 暂无分段转向指引"}
        return guide.simulation ? "模拟导航":""
    }
    private var arrow:String {
        if guide.route?.detailedGuidance == false {return "point.topleft.down.curvedto.point.bottomright.up"}
        switch guide.turnDirection {case "L":return "arrow.turn.up.left";case "R":return "arrow.turn.up.right";case "SL":return "arrow.up.left";case "SR":return "arrow.up.right";case "U":return "arrow.uturn.down";default:return "arrow.up"}
    }
}
