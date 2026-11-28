import SwiftUI
import CoreLocation
import AVFoundation
import UIKit

/// 版本：跟随 App 版本（见 Config.swift）
///
/// 主界面：圆屏连接状态、搜索目的地 / 导入高德分享路线、选路线、开始导航、巡航、圆屏设置、Key 设置
/// 0.16.0 UI alignment: four tabs, semantic colours, device card and grouped settings.
struct ContentView: View {
    @ObservedObject var ble = BleLink.shared
    @ObservedObject var navi = NaviBridge.shared
    @ObservedObject var independent = WebMotorSession.shared
    @ObservedObject var search = SearchService.shared
    @ObservedObject var settings = Settings.shared
    @ObservedObject var weather = Weather.shared
    @ObservedObject var map = MapFeeder.shared
    @ObservedObject var history = History.shared
    @ObservedObject var favorites = Favorites.shared
    @ObservedObject private var rides=RideRecorder.shared
    @ObservedObject private var connectAnim=ConnectAnimationCoordinator.shared
    @AppStorage("ui_appearance") private var appearance=0
    @AppStorage("ui_tab_placement") private var tabPlacement=0
    @Environment(\.horizontalSizeClass) private var hSizeClass
    @State private var uiStarted=false
    @AppStorage("ui_selected_tab") private var page = 0
    @State private var showWebMotor = false
    @State private var independentMode: IndependentMode = .motorcycle
    @State private var showRides = false
    @State private var showRideStatistics = false
    @State private var rideFilter = RideFilter()
    @State private var showScreens=false
    @State private var confirmForgetPhones=false
    @State private var clockRequested=false
    @State private var showMapReport=false
    @AppStorage("voice_rate") private var voiceRate = Double(AVSpeechUtteranceDefaultSpeechRate)
    @AppStorage("voice_pitch") private var voicePitch = 1.0
    @AppStorage("voice_id") private var voiceID = ""

    @State private var query = ""
    @State private var dest: SearchService.Place?
    @State private var showNavi = false
    @State private var showKeys = false                 // iOS v0.7 填写地图 Key 页面
    private static var keyPrompted = false              // 这次打开 App 已经提醒过填 key 了
    @State private var shareBusy = false
    @State private var shareStatus = ""
    @State private var pendingShare=""
    @State private var shareImportID=UUID()
    @State private var showShareVerification=false
    @State private var showWaypointEditor=false
    @State private var cruiseNote = ""
    @State private var addingVia = false               // 正在搜途经点
    @State private var homePicker: HomePlaceRequest?
    @State private var plannerDestination: MotorPoint?
    @State private var showImport = false
    @State private var recentExpanded = false
    @State private var showQuickPlaceEditor = false
    @State private var quickPlaceDestination: MotorPoint?
    @State private var homeQuery = ""
    @State private var destinationSearch = DestinationSearchState()

    static let bg=AppTheme.bg,card=AppTheme.card,stroke=AppTheme.stroke
    static let pink=AppTheme.accent,cyan=AppTheme.accent,sub=AppTheme.sub

    var body:some View {
        GeometryReader { geo in
            let wide=TabLayout.isWide(size:geo.size,hSizeClass:hSizeClass)
            let rail=TabLayout.useSideRail(size:geo.size,hSizeClass:hSizeClass,placement:tabPlacement)
            NavigationView {
                ZStack(alignment:.bottom) {
                    if rail {
                        HStack(spacing:0) {
                            VStack(spacing:0){activeNavigationBanner;pages(wide:wide)}
                            rightRail(systemEdge:0)
                        }
                    } else {
                        VStack(spacing:0){activeNavigationBanner;pages(wide:wide)}
                        bottomBar
                    }
                }.background((page <= 2 ? DeparturePalette.background : Self.bg).ignoresSafeArea()).navigationBarHidden(true)
            }.navigationViewStyle(.stack).id(page)
        }
        .fullScreenCover(isPresented: $showWebMotor) { WebMotorView(mode:independentMode, destination:plannerDestination) }
        .sheet(item: $homePicker) { request in
            RoutePointPicker(title: request.title, near: nil) { point in
                if let shortcut = request.shortcut {
                    favorites.setShortcut(shortcut, place: .init(name: point.name, address: point.address ?? "", lat: point.lat, lng: point.lng))
                } else {
                    homePicker = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { openPlanner(destination: point) }
                }
            }
        }
        .sheet(isPresented: $showImport) {
            NavigationView {
                secondaryPage(title: "导入高德路线") { shareImportCard }
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("完成") { showImport = false } } }
            }
        }
        .sheet(isPresented: $showQuickPlaceEditor, onDismiss: {
            if let point = quickPlaceDestination {
                quickPlaceDestination = nil
                openPlanner(destination: point)
            }
        }) { quickPlaceEditor }
        .sheet(isPresented: $showRides) { NavigationView { RideHistoryView(filter: rideFilter) } }
        .sheet(isPresented: $showRideStatistics) { RideStatisticsView() }
        .sheet(isPresented:$showScreens) { screenPicker }
        .sheet(isPresented:$showMapReport){MapSampleReportView()}
        .confirmationDialog("让圆屏忘掉其他手机？",isPresented:$confirmForgetPhones,titleVisibility:.visible) {
            Button("忘掉其他手机",role:.destructive){ble.forgetOtherPhones()}
            Button("取消",role:.cancel){}
        } message: {Text("当前手机保留配对，其他手机以后需要重新配对。")}
        .fullScreenCover(isPresented: $showNavi) { NaviScreen() }
        .sheet(isPresented: $showKeys) { KeySetupView() }
        .sheet(isPresented:$showShareVerification){
            ShareVerificationView(page:AmapShare.findUrl(pendingShare).flatMap{URL(string:$0)}){
                let text=pendingShare
                DispatchQueue.main.asyncAfter(deadline:.now()+0.35){showImport=true;importShare(text)}
            }
        }
        .sheet(isPresented:$showWaypointEditor){
            RouteWaypointEditor(points:navi.vias.map{MotorPoint(lat:$0.lat,lng:$0.lng,name:$0.name)},near:nil){navi.replaceVias($0)}
        }
        .overlay { if connectAnim.isPresented {ConnectSheetView().transition(.opacity).zIndex(50)} }
        .animation(.easeOut(duration:0.35),value:connectAnim.isPresented)
        .onAppear {
            softenSegmentedChrome()
            if !uiStarted {
                uiStarted=true
                if !settings.keysMissing && !ble.isReady && ble.bluetoothAvailable {connectAnim.connectAutomatically()}
            }                                    // iOS v0.7 打开 App 时，高德或高德 key 没填就提醒一次
            if !ContentView.keyPrompted && settings.keysMissing {
                ContentView.keyPrompted = true
                showKeys = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .motonavReturnHome)) { _ in page = 0 }
        .onOpenURL { url in                            // iOS v0.4 高德里“分享到 MotoNav”：motonav://share?t=分享的文字
            guard url.scheme == "motonav",
                  let t = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "t" })?.value
            else { return }
            showImport = true
            importShare(t)
        }
    }

    private var activeNavigationBanner: some View {
        Group {
            if navi.navigating || independent.running {
                Button {
                    if independent.running { showWebMotor = true } else { showNavi = true }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "location.north.fill")
                            .foregroundColor(AppTheme.accent).font(.title3)
                            .frame(width: 38, height: 38).background(Circle().fill(AppTheme.card))
                        VStack(alignment:.leading,spacing:3) {
                            Text("正在前往 · \(activeDestination)").font(.subheadline.weight(.semibold)).lineLimit(1)
                            Text(activeNavigationSummary).font(.caption).foregroundColor(AppTheme.sub).lineLimit(1)
                        }
                        Spacer(minLength: 2)
                        Image(systemName: "chevron.right").foregroundColor(AppTheme.sub)
                    }.padding(12).background(RoundedRectangle(cornerRadius: 18).fill(AppTheme.accentSoft))
                        .foregroundColor(AppTheme.text).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityHint("打开正在进行的导航")
                    .padding(.horizontal, 16).padding(.top, 8)
            }
        }
    }
    private var activeDestination: String {
        let name = independent.running ? independent.route?.request.end.name : dest?.name
        return name.flatMap { $0.isEmpty ? nil : $0 } ?? "目的地"
    }
    private var activeNavigationSummary: String {
        let meters = independent.running ? independent.remaining : navi.uiRemainM
        let seconds = independent.running ? independent.remainingSeconds : navi.uiRemainS
        guard meters > 0 || seconds > 0 else { return "正在更新导航信息" }
        return "剩余 \(NaviBridge.distText(meters))" + (seconds > 0 ? " · 预计 \(Self.etaText(seconds)) 到达" : "")
    }

    private var screenPicker:some View {
        NavigationView {
            List {
                Section {
                    Text("选择圆屏，编号可在圆屏首页查看。").font(.subheadline).foregroundColor(Self.sub)
                    if ble.availableScreens.isEmpty {Text("正在搜索附近圆屏…")}
                    ForEach(ble.availableScreens){screen in
                        Button(screen.name){ble.selectScreen(screen.id);showScreens=false;connectAnim.connectAutomatically()}
                    }
                }
            }.navigationTitle("选择圆屏").toolbar {
                ToolbarItem(placement:.cancellationAction){Button("取消"){showScreens=false}}
                ToolbarItem(placement:.confirmationAction){Button("重新搜索"){ble.beginScreenSelection()}}
            }
        }.onAppear{ble.beginScreenSelection()}.onDisappear{ble.endScreenSelection()}
    }

    private var statusCard: some View {
        CardView {
            HStack {
                Circle().fill(ble.isReady ? Color.green : Color.orange).frame(width: 10, height: 10)
                Text("圆屏").foregroundColor(AppTheme.text).bold()
                Spacer()
                Button(ble.isReady ? "断开" : "连接") { if ble.isReady {ble.disconnect()}else{connectAnim.connectManually()} }
                    .foregroundColor(ContentView.cyan)
            }
            Text(ble.connectionSummary).font(.footnote).foregroundColor(ContentView.sub)
            Button("换一块圆屏"){showScreens=true}.foregroundColor(Self.cyan)
            Button("忘掉其他手机",role:.destructive){confirmForgetPhones=true}.disabled(!ble.isReady || !ble.verified)
            if navi.navigating {
                Text("导航中：\(navi.uiDir) \(navi.uiDist) 米 · \(navi.uiSpeed) km/h").font(.footnote).foregroundColor(ContentView.cyan)
                if navi.uiRemainM > 0 {
                    Text("剩余 \(NaviBridge.distText(navi.uiRemainM)) · 约 \(NaviBridge.durText(navi.uiRemainS)) · \(ContentView.etaText(navi.uiRemainS)) 到达")
                        .font(.footnote).foregroundColor(AppTheme.text)
                }
                Button("回到导航画面") { showNavi = true }.foregroundColor(ContentView.pink)
            }
        }
    }

    private func pages(wide: Bool) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if page == 0 { homeTabContent(wide: wide) }
                else if page == 1 { ridesTabContent }
                else if page == 2 { deviceTabContent }
                else { settingsTabContent }
            }.padding(.horizontal, 16).padding(.top, page == 0 ? 6 : 16).padding(.bottom, 110)
        }.background(page <= 2 ? DeparturePalette.background : AppTheme.bg)
            .frame(maxWidth: wide ? 1080 : .infinity).frame(maxWidth: .infinity)
    }
    private func homeTabContent(wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 12) {
                homeHeader
                homeSearch
            }.background(alignment: .top) {
                DepartureHeroBackdrop().padding(.horizontal, -16).padding(.top, -24)
            }
            if destinationSearch.isShowingResults {
                DepartureCategoryStrip(choose: searchNearbyFromHome)
                homeSearchResults
            } else {
                departureActions
                DepartureCategoryStrip(choose: searchNearbyFromHome)
                if wide {
                    HStack(alignment: .top, spacing: 20) {
                        favoritesCard
                        recentPlacesCard
                    }
                } else {
                    favoritesCard
                    recentPlacesCard
                }
            }
        }
    }

    private var filteredRides: [RideRecorder.Ride] {
        rides.rides.filter { rideFilter.includes(mode: $0.mode, started: $0.started) }
    }

    private var ridesTabContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            RideDashboardHeader(filter: $rideFilter, dates: rides.rides.map(\.started)) { showRideStatistics = true }
            RidePeriodSelector(filter: $rideFilter)
            RideDashboardSummary(summary: RideSummary(rides: filteredRides, active: rides.active.flatMap { rideFilter.includes(mode: $0.mode, started: $0.started) ? $0 : nil }))
            HStack {
                Text("历史轨迹").font(.system(size: 18, weight: .bold)).foregroundColor(AppTheme.text)
                Spacer()
                Button { showRides = true } label: {
                    HStack(spacing: 5) {
                        Text("查看全部").font(.system(size: 15))
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
                    }.foregroundColor(AppTheme.accent)
                }.buttonStyle(.plain)
            }.padding(.top, 1)
            if rideFilter.mode != .all || rideFilter.month != nil {
                HStack {
                    Text(rideFilter.label).font(.caption).foregroundColor(AppTheme.accent)
                    Spacer()
                    Button("清除筛选") { rideFilter = RideFilter() }.font(.caption)
                }
            }
            if let active = rides.active {
                CardView {
                    Label("记录中 · \(active.mode) · \(Int(active.meters)) 米", systemImage: "record.circle")
                        .font(.headline).foregroundColor(AppTheme.accent)
                    Text("结束后会保存为一条轨迹").font(.caption).foregroundColor(AppTheme.sub)
                }
            }
            if !rides.error.isEmpty { Text(Self.userMessage(rides.error)).font(.caption).foregroundColor(AppTheme.red) }
            if filteredRides.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "point.topleft.down.to.point.bottomright.curvepath").font(.system(size: 32)).foregroundColor(AppTheme.accent)
                    Text(rideFilter.isActive ? "没有符合筛选条件的轨迹" : "还没有骑行轨迹").font(.headline).foregroundColor(AppTheme.text)
                    Text(rideFilter.isActive ? "试试其他月份，或清除筛选查看全部骑行。" : "开始导航或自由骑行，记录你的下一段旅程。")
                        .font(.subheadline).foregroundColor(AppTheme.sub).multilineTextAlignment(.center)
                }.frame(maxWidth: .infinity).padding(.vertical, 30).padding(.horizontal, 16).departureSurface()
            }
            LazyVStack(spacing: 12) {
                ForEach(filteredRides.prefix(4)) { ride in
                    NavigationLink(destination: RideDetailView(ride: ride)) { RideHistoryCard(ride: ride) }
                        .buttonStyle(.plain).onAppear { rides.resolveAddresses(for: ride.id) }
                }
            }
        }
    }

    private var deviceTabContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            DeviceDashboardHeader { showScreens = true }
            NavigationLink(destination: deviceForm(title: "连接管理") { connectionManagementCard }) {
                DeviceConnectionCard()
            }.buttonStyle(.plain)
            Text("设备设置").font(.system(size: 18, weight: .bold)).foregroundColor(AppTheme.text)
            DeviceSettingsGroup {
                NavigationLink(destination: MiniMapStyleGallery()) {
                    DeviceSettingsRow(title: "小地图风格", subtitle: Settings.themeName(settings.theme), icon: "paintpalette")
                }
                DeviceSettingsDivider()
                NavigationLink(destination: deviceForm(title: "地图与导航显示") { displayCard }) {
                    DeviceSettingsRow(title: "地图与导航显示", subtitle: "导航信息、路线与昼夜配色", icon: "map")
                }
                DeviceSettingsDivider()
                NavigationLink(destination: deviceForm(title: "屏幕方向") { rotationCard }) {
                    DeviceSettingsRow(title: "屏幕方向", subtitle: "\(settings.rotationDeg)°", icon: "rotate.right")
                }
                DeviceSettingsDivider()
                NavigationLink(destination: deviceForm(title: "亮度") { brightnessCard }) {
                    DeviceSettingsRow(title: "亮度", subtitle: settings.brightAuto ? "按昼夜自动调节" : "手动调节", icon: "sun.max")
                }
                DeviceSettingsDivider()
                NavigationLink(destination: deviceForm(title: "开机画面") { bootCard }) {
                    DeviceSettingsRow(title: "开机画面", subtitle: "品牌与动画", icon: "photo")
                }
                DeviceSettingsDivider()
                NavigationLink(destination: TpmsSettingsView()) {
                    DeviceSettingsRow(title: "胎压监测 (TPMS)", subtitle: TpmsManager.shared.summaryText, icon: "gauge.with.dots.needle.33percent")
                }
            }.buttonStyle(.plain)
            Text("媒体与连接").font(.system(size: 18, weight: .bold)).foregroundColor(AppTheme.text)
            DeviceSettingsGroup {
                NavigationLink(destination: deviceForm(title: "音乐与歌词") { musicCard }) {
                    DeviceSettingsRow(title: "音乐与歌词", subtitle: settings.musicHID ? (settings.musicLyrics ? "音乐控制与歌词已开启" : "音乐控制已开启") : "音乐控制已关闭", icon: "music.note")
                }
                DeviceSettingsDivider()
                NavigationLink(destination: deviceForm(title: "连接管理") { connectionManagementCard }) {
                    DeviceSettingsRow(title: "连接管理", subtitle: "蓝牙、同步与设备信息", icon: "antenna.radiowaves.left.and.right")
                }
            }.buttonStyle(.plain)
        }
    }

    private var settingsTabContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionTitle("设置", subtitle: "")
            SettingsHubList { item in
                secondaryPage(title: item.title) {
                    switch item {
                    case .general:
                        appearanceCard
                        layoutCard
                    case .services:
                        keyCard
                    case .voice:
                        voiceCard

                    case .storage:
                        SigningAndStorageView()
                    case .about:
                        CardView {
                            Text("关于").foregroundColor(AppTheme.text).bold()
                            Text("\(APP_VERSION) · Build \(Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "2")").font(.footnote).foregroundColor(AppTheme.sub)
                            Text("AI 辅助开发 · 仅供非商业使用")
                                .font(.caption).foregroundColor(AppTheme.sub)
                        }
                        Link("项目与使用说明",destination:URL(string:"https://github.com/zyn950929/MotoNav")!).font(.subheadline)
                    }
                }
            }
        }
    }

    private func deviceForm<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        Form { content() }
            .environment(\.defaultMinListRowHeight, 48)
            .tint(AppTheme.accent)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarHidden(false)
            .background(InteractivePopEnabler())
    }

    private func secondaryPage<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                content()
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 110)
        }
        .background(AppTheme.bg.ignoresSafeArea())
        .navigationBarHidden(false)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .background(InteractivePopEnabler())
    }

    private func softenSegmentedChrome() {
        let app = UISegmentedControl.appearance()
        app.selectedSegmentTintColor = UIColor { t in
            t.userInterfaceStyle == .dark
                ? UIColor(red: 0.039, green: 0.518, blue: 1.000, alpha: 0.28)
                : UIColor(red: 0.000, green: 0.478, blue: 1.000, alpha: 0.16)
        }
        app.backgroundColor = UIColor { t in
            t.userInterfaceStyle == .dark
                ? UIColor(red: 0.173, green: 0.173, blue: 0.180, alpha: 1)
                : UIColor(red: 0.949, green: 0.949, blue: 0.969, alpha: 1)
        }
        app.setDividerImage(UIImage(), forLeftSegmentState: .normal, rightSegmentState: .normal, barMetrics: .default)
        app.setTitleTextAttributes([.foregroundColor: UIColor.label], for: .normal)
        app.setTitleTextAttributes([.foregroundColor: UIColor.label], for: .selected)
    }

    private func sectionTitle(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundColor(AppTheme.text)
            if !subtitle.isEmpty { Text(subtitle).font(.caption).foregroundColor(ContentView.sub) }
        }
        .padding(.top, 8)
    }

    private var routeButtons: some View {
        Picker("出行方式", selection: $independentMode) {
            ForEach(IndependentMode.allCases) { mode in Text(mode.rawValue).tag(mode) }
        }.pickerStyle(.segmented)
    }

    private var homeHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "mountain.2.fill").foregroundColor(AppTheme.accent)
                    Text("MotoNav").font(.system(size: 14, weight: .semibold))
                }
                Spacer()
                Button { page = 2 } label: {
                    HStack(spacing: 7) {
                        ConnectionStatusMark(color: ble.connectionColor)
                        Text(ble.shortConnectionStatus).font(.system(size: 11, weight: .semibold))
                        if ble.isReady && ble.verified, let percentage = ble.screenBattery {
                            Text("· \(percentage)%").font(.system(size: 11, weight: .medium)).monospacedDigit()
                        }
                    }.padding(.horizontal, 13).frame(minHeight: 30)
                        .background(Capsule().fill(AppTheme.card.opacity(0.94)))
                }.buttonStyle(.plain).accessibilityLabel("圆屏\(ble.shortConnectionStatus)")
            }
            VStack(alignment: .leading, spacing: 5) {
                Text("准备出发").font(.system(size: 28, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
                Text("规划路线 · 开始骑行 · 记录旅程").font(.system(size: 12)).lineLimit(1).minimumScaleFactor(0.8)
            }
        }.foregroundColor(AppTheme.text).padding(.horizontal, 4)
    }

    private var homeSearch: some View {
        PlaceSearchBar(query: $homeQuery, scenic: true, action: searchFromHome)
            .onChange(of: homeQuery) { value in
                if destinationSearch.queryChanged(value) { search.clear() }
            }
    }
    private func searchFromHome() {
        guard !needAmapKey() else { return }
        guard destinationSearch.submit(homeQuery) else { search.clear(); return }
        search.search(homeQuery)
    }
    private func searchNearbyFromHome(_ category: NearbyCategory) {
        guard !needAmapKey() else { return }
        destinationSearch.submit(category.title)
        homeQuery = category.title
        search.searchNearby(category)
    }
    private func closeHomeSearch() {
        destinationSearch.reset(); homeQuery = ""; search.clear(); hideKeyboard()
    }
    private var homeSearchResults: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("搜索结果").font(.headline).foregroundColor(AppTheme.text)
                Spacer()
                PlacePickerCancelButton(title: "收起", action: closeHomeSearch)
            }
            if !search.status.isEmpty { Text(Self.userMessage(search.status)).font(.caption).foregroundColor(AppTheme.sub) }
            LazyVStack(spacing: 3) {
                ForEach(search.results) { place in
                    DestinationPlaceRow(place: place) { value in
                        openPlanner(destination: MotorPoint(lat: value.lat, lng: value.lng, name: value.name, address: value.address))
                    }
                }
            }
        }
    }

    private var departureActions: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Button { toggleCruise() } label: {
                    DepartureActionLabel(title: navi.cruising ? "结束骑行" : "自由骑行",
                                         subtitle: navi.cruising ? "正在记录本次旅程" : "不设目的地，随心出发",
                                         icon: "location.north.fill", primary: true)
                }.buttonStyle(.plain).disabled(navi.navigating || independent.running)
                Button { showImport = true } label: {
                    DepartureActionLabel(title: "导入路线", subtitle: "高德分享路线", icon: "point.topleft.down.curvedto.point.bottomright.up", primary: false)
                }.buttonStyle(.plain)
            }
            if !cruiseNote.isEmpty { Text(cruiseNote).font(.caption).foregroundColor(AppTheme.amber) }
        }
    }

    private func toggleCruise() {
        cruiseNote = ""
        if navi.cruising { navi.stopCruise(); return }
        guard !navi.navigating, !independent.running else { return }
        guard !needAmapKey() else { return }
        if let error = navi.startCruise() { cruiseNote = Self.userMessage(error) }
    }

    private var shareImportCard: some View {
        CardView {
            Text("导入高德路线").font(.headline).foregroundColor(AppTheme.text)
            Text("在高德规划摩托车或自行车路线后，复制分享链接，再点下方按钮。")
                .font(.subheadline).foregroundColor(AppTheme.sub)
            GlassButton(title: shareBusy ? "正在读取…" : "粘贴高德分享路线", icon: "doc.on.clipboard", style: .prominent, enabled: !shareBusy) { pasteShare() }
            if !shareStatus.isEmpty { Text(Self.userMessage(shareStatus)).font(.caption).foregroundColor(AppTheme.sub) }
            if !pendingShare.isEmpty && !shareBusy {
                Button("网页验证后重试") {
                    showImport = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showShareVerification = true }
                }
            }
        }
    }

    private func openPlanner(destination: MotorPoint? = nil) {
        if navi.navigating { showNavi = true; return }
        if independent.running { showWebMotor = true; return }
        guard !navi.cruising else { cruiseNote = "请先结束巡航，再规划路线"; return }
        guard !needAmapKey() else { return }
        closeHomeSearch()
        independent.arrived = false
        independentMode = .motorcycle
        plannerDestination = destination
        page = 0
        showWebMotor = true
    }

    private func chooseShortcut(_ shortcut: Favorites.Shortcut) {
        if let place = favorites.shortcut(shortcut) {
            openPlanner(destination: MotorPoint(lat: place.lat, lng: place.lng, name: place.name))
        } else if !needAmapKey() {
            homePicker = shortcut == .home ? .home : .company
        }
    }

    private var recentPlacesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("最近目的地").font(.system(size: 18, weight: .bold))
                Spacer()
                if history.places.count > 3 {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { recentExpanded.toggle() }
                    } label: {
                        HStack(spacing: 4) {
                            Text(recentExpanded ? "收起" : "查看全部")
                            Image(systemName: recentExpanded ? "chevron.up" : "chevron.right")
                        }.font(.subheadline.weight(.medium)).foregroundColor(AppTheme.accent)
                            .frame(minHeight: 44)
                    }.buttonStyle(.plain)
                }
            }
            VStack(spacing: 0) {
                if history.places.isEmpty {
                    Text("还没有路线记录").font(.subheadline).foregroundColor(AppTheme.sub)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(20)
                }
                ForEach(Array((recentExpanded ? history.places : Array(history.places.prefix(3))).enumerated()), id: \.element.id) { index, place in
                    if index > 0 { Divider().padding(.leading, 48).padding(.trailing, 16).opacity(0.45) }
                    Button { openPlanner(destination: MotorPoint(lat: place.lat, lng: place.lng, name: place.name, address: place.address)) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "clock").font(.system(size: 18)).foregroundColor(AppTheme.sub)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(place.name).font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(AppTheme.text).lineLimit(1)
                                Text(distanceTo(place).map { "直线 " + $0 } ?? (place.address.isEmpty ? "点击规划路线" : RideCardText.shortAddress(place.address, limit: 18)))
                                    .font(.system(size: 11)).foregroundColor(AppTheme.sub).lineLimit(1)
                            }
                            Spacer(minLength: 6)
                            Image(systemName: "location.north.fill").font(.system(size: 19)).foregroundColor(AppTheme.accent)
                        }.padding(.horizontal, 16).padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 56)
                    }.buttonStyle(.plain)
                }
            }.departureSurface(cornerRadius: 24)
        }.foregroundColor(AppTheme.text)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("MotoNav")
                .font(.system(size: 34, weight: .heavy, design: .default))
                .foregroundColor(AppTheme.text)
            Text("圆屏导航 · \(APP_VERSION)").font(.caption).foregroundColor(ContentView.sub)
        }
        .padding(.top, 8)
    }

    private var historyCard: some View {
        CardView {
            Text("最近去过").foregroundColor(AppTheme.text).bold()
            if history.places.isEmpty {
                Text("搜索并选择目的地后会出现在这里").foregroundColor(Self.sub)
            } else {
                ForEach(history.places.prefix(12)) { p in
                    Button {
                        page = 0
                        choose(p)
                    } label: {
                        HStack(alignment: .center, spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name).foregroundColor(AppTheme.text)
                                if !p.address.isEmpty { Text(p.address).font(.caption).foregroundColor(ContentView.sub).lineLimit(1) }
                            }
                            Spacer(minLength: 4)
                            if let d = distanceTo(p) { Text(d).font(.caption).foregroundColor(ContentView.cyan) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 4)
                    }
                    Divider().background(ContentView.stroke)
                }
                GlassChip(title: "清除记录", foreground: ContentView.sub, compact: true) { history.clear() }
            }
        }
    }

    private var appearanceCard: some View {
        CardView {
            Text("外观").foregroundColor(AppTheme.text).bold()
            Picker("外观", selection: $appearance) {
                Text("跟随系统").tag(0); Text("浅色").tag(1); Text("深色").tag(2)
            }
            .pickerStyle(.segmented)
            Text("跟随系统时，界面随手机的深色模式自动切换浅色 / 深色；也可以一直用浅色或深色。圆屏小地图的昼夜由「圆屏 → 夜间配色」控制。")
                .font(.caption2).foregroundColor(AppTheme.sub)
        }
    }

    @ViewBuilder private var connectionManagementCard: some View {
        Section("蓝牙设备") {
            Text(ble.connectionSummary)
            Button(ble.isReady ? "更换圆屏" : "选择并连接圆屏") { showScreens = true }
        }
        Section("设备操作") {
            Button("校准圆屏时间") {
                ble.syncPhoneClock(force: true)
                clockRequested = true
            }
            if clockRequested { Text("已发送手机时间").font(.footnote).foregroundColor(Self.sub) }
            Button("忘掉其他手机", role: .destructive) { confirmForgetPhones = true }
        }
        .disabled(!ble.isReady || !ble.verified)
        .onDisappear { clockRequested = false }
    }
    private var layoutCard:some View {
        CardView {
            Text("导航栏").font(.headline).foregroundColor(AppTheme.text)
            Picker("导航栏位置",selection:$tabPlacement) {
                Text("自动").tag(0);Text("底部").tag(1);Text("右侧").tag(2)
            }.pickerStyle(.segmented)
            Text("自动模式在宽屏横向布局中使用侧栏。").font(.caption).foregroundColor(Self.sub)
        }
    }

    // MARK: 去哪儿
    private var destCard: some View {
        CardView {
            Text("去哪儿").foregroundColor(AppTheme.text).bold()
            HStack(spacing: 10) {
                // 只在按键盘上的“搜索”或右边按钮时才查高德（边打字边查太费额度）
                TextField(addingVia ? "搜索途经点（比如加油站）" : "搜索地点、地址", text: $query)
                    .textFieldStyle(.plain)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(ContentView.bg))
                    .foregroundColor(AppTheme.text)
                    .submitLabel(.search)
                    .onSubmit { if !needAmapKey() { search.search(query) } }
                    .onChange(of: query) { if $0.isEmpty { search.clear() } }
                Button("搜索") { hideKeyboard(); if !needAmapKey() { search.search(query) } }
                    .font(.headline)
                    .foregroundColor(.white)
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(ContentView.pink))
            }
            // iOS v0.3 导入高德 App 分享的路线（比如高德里规划好的摩托车路线）
            if !addingVia {
            Button { pasteShare() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "doc.on.clipboard")
                    Text(shareBusy ? "正在读取分享的路线…" : "粘贴高德分享的路线")
                }
                .font(.subheadline).foregroundColor(Color.orange)
            }
            .disabled(shareBusy)
            Text("在高德里规划好路线 → 分享 → 选 MotoNav；或者复制链接后点上面这行").font(.caption2).foregroundColor(ContentView.sub)
            }
            if !shareStatus.isEmpty { Text(Self.userMessage(shareStatus)).font(.footnote).foregroundColor(ContentView.sub) }
            if !pendingShare.isEmpty && !shareBusy {
                Button("网页验证后重试"){showShareVerification=true}.foregroundColor(Self.cyan)
            }
            if addingVia{Button("搜索附近加油站"){query="加油站";search.searchFuel()}.foregroundColor(Self.cyan)}
            if !search.status.isEmpty { Text(Self.userMessage(search.status)).font(.footnote).foregroundColor(ContentView.sub) }
            ForEach(search.results.prefix(8)) { p in
                Button { choose(p) } label: {
                    HStack(alignment: .center, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.name).foregroundColor(AppTheme.text)
                            Text(p.address).font(.caption).foregroundColor(ContentView.sub).lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        if let d = distanceTo(p) { Text(d).font(.caption).foregroundColor(ContentView.cyan) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
                }
                Divider().background(ContentView.stroke)
            }
            // iOS v0.4 最近去过（还没选目的地、或者正在选途经点时显示）
            if search.results.isEmpty && (dest == nil || addingVia) && !history.places.isEmpty {
                Text(addingVia ? "从最近去过里选途经点" : "最近去过").font(.caption).foregroundColor(ContentView.sub).padding(.top, 4)
                ForEach(history.places.prefix(8)) { p in
                    Button { choose(p) } label: {
                        HStack(alignment: .center, spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name).foregroundColor(AppTheme.text)
                                if !p.address.isEmpty { Text(p.address).font(.caption).foregroundColor(ContentView.sub).lineLimit(1) }
                            }
                            Spacer(minLength: 4)
                            if let d = distanceTo(p) { Text(d).font(.caption).foregroundColor(ContentView.cyan) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 4)
                    }
                    Divider().background(ContentView.stroke)
                }
                Button("清除记录") { history.clear() }.font(.caption).foregroundColor(ContentView.sub)
            }
            if let d = dest {
                HStack {
                    Text("目的地：\(d.name)").font(.footnote).foregroundColor(AppTheme.text)
                    Button("收藏") { favorites.add(d) }.foregroundColor(Self.cyan)
                    Spacer()
                    if !navi.navigating {
                        Button("换目的地") {
                            dest = nil; query = ""; addingVia = false; shareStatus = ""
                            search.clear()
                            navi.clearPlan()
                        }
                        .font(.caption).foregroundColor(ContentView.cyan)
                    }
                }
                if let sr = navi.shareRoute {
                    Text("按高德分享的\(sr.kind)路线走（原路线 \(NaviBridge.distText(Int(sr.total)))）").font(.caption).foregroundColor(Color.orange)
                    if !navi.shareMatch.isEmpty { Text(navi.shareMatch).font(.caption).foregroundColor(ContentView.sub) }
                }
                if navi.shareRoute == nil {                 // 途经点（分享的路线自带途经点）
                    HStack(spacing: 12) {
                        Text(navi.vias.isEmpty ? "途经：无" : "途经：" + navi.vias.map { $0.name }.joined(separator: " → "))
                            .font(.caption).foregroundColor(ContentView.sub).lineLimit(2)
                        Spacer()
                        if addingVia {
                            Button("取消") { addingVia = false; query = d.name; search.clear() }
                                .font(.caption).foregroundColor(ContentView.sub)
                        } else {
                            Button(navi.vias.isEmpty ? "+ 途经点":"编辑途经点") { showWaypointEditor=true }
                                .font(.caption).foregroundColor(navi.vias.count >= 3 ? ContentView.sub : ContentView.cyan)
                                .disabled(navi.navigating)
                            if !navi.vias.isEmpty {
                                Button("清除") { navi.clearVias() }.font(.caption).foregroundColor(ContentView.sub)
                            }
                        }
                    }
                    if addingVia {
                        Text("在上面搜索途经点（比如加油站），或者从最近去过里选；最多 3 个，按顺序经过")
                            .font(.caption2).foregroundColor(Color.orange)
                    }
                }
                Picker("模拟速度",selection:$navi.preferredSimulationSpeed){ForEach(NavigationSpeed.values,id:\.self){Text("\($0) km/h").tag($0)}}.pickerStyle(.segmented)
                Toggle("不走高速", isOn: $settings.avoidHighway)
                    .foregroundColor(AppTheme.text).tint(ContentView.pink)
                    .onChange(of: settings.avoidHighway) { _ in navi.replan() }
                if navi.calculating || navi.routeOptions.isEmpty {
                    Text(navi.calculating ? "正在规划路线…" : Self.userMessage(navi.info)).font(.footnote).foregroundColor(ContentView.sub)
                }
                if navi.planFailed && !navi.calculating {   // iOS v0.6 规划失败 / 超时
                    Button { navi.replan() } label: {
                        Label("重新规划", systemImage: "arrow.clockwise").font(.subheadline.bold()).foregroundColor(ContentView.cyan)
                    }
                }
                if !navi.routeOptions.isEmpty {
                    RouteMapView(routes: navi.routeOptions, selected: navi.selectedRouteID,
                                 ghost: navi.shareRoute?.pts.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lng) } ?? [],
                                 dest: navi.destCoord,
                                 vias: navi.vias.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lng) },
                                 night: settings.paletteNight)
                        .frame(height: 230)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    HStack(spacing: 8) {
                        ForEach(navi.routeOptions) { o in
                            RouteCard(option: o, selected: o.id == navi.selectedRouteID)
                                .onTapGesture { navi.select(routeID: o.id) }
                        }
                    }
                }
                HStack(spacing: 12) {
                    PillButton(title: "开始导航", color: ContentView.pink, enabled: navi.routeReady) {
                        navi.start(emulate: false); showNavi = true
                    }
                    PillButton(title: "模拟导航", color: AppTheme.accent, enabled: navi.routeReady) {
                        navi.start(emulate: true); showNavi = true
                    }
                }
            }
        }
    }

    /// 离现在位置的直线距离（搜索结果、最近去过右边显示）
    private func distanceTo(_ p: SearchService.Place) -> String? {
        guard let me = navi.myPosition() else { return nil }
        let d = Int(NaviBridge.distM(me.lat, me.lng, p.lat, p.lng))
        return d >= 1000 ? String(format: "%.1f 公里", Double(d) / 1000) : "\(d) 米"
    }

    /// 剩余秒数 → 到达时间“18:52”
    static func etaText(_ remainS: Int) -> String {
        let f = DateFormatter(); f.dateFormat = "HH:mm"
        return f.string(from: Date().addingTimeInterval(TimeInterval(remainS)))
    }

    /// 点了搜索结果或最近去过：选目的地，或者（正在选途经点时）加一个途经点
    private func choose(_ p: SearchService.Place) {
        guard !navi.navigating else {shareStatus="导航仍在运行；如需更换目的地，请先结束导航";return}
        guard !WebMotorSession.shared.running else { shareStatus = "请先结束网页导航"; return }
        search.clear()
        hideKeyboard()
        if addingVia {
            addingVia = false
            query = dest?.name ?? ""
            navi.addVia(name: p.name, lat: p.lat, lng: p.lng)
            return
        }
        dest = p
        query = p.name                                  // 只改文字，不会再触发搜索
        shareStatus = ""
        History.shared.add(p)
        if needAmapKey() { return }
        navi.plan(toLat: p.lat, lng: p.lng)
    }

    /// 读剪贴板里的高德分享链接，还原路线后按它规划
    private func pasteShare() {
        guard let t = UIPasteboard.general.string, AmapShare.findUrl(t) != nil else {
            shareStatus = "剪贴板里没有高德的分享链接：先在高德里打开路线 → 分享 → 复制链接"
            return
        }
        importShare(t)
    }

    /// 导入高德分享的路线（剪贴板粘贴，或者从高德“分享到 MotoNav”过来）
    private func importShare(_ t: String) {
        guard AmapShare.findUrl(t) != nil else { shareStatus = "分享的内容里没有高德链接"; return }
        if navi.navigating || navi.cruising || WebMotorSession.shared.running { shareStatus = "请先结束当前导航或巡航，再导入分享的路线"; return }
        addingVia = false
        hideKeyboard()
        shareBusy = true
        shareStatus = "正在读取高德分享的路线…"
        pendingShare=t
        let sequence=UUID();shareImportID=sequence
        Task { @MainActor in
            defer{if shareImportID==sequence{shareBusy=false}}
            do{
                let r=try await AmapWebSession.loadShare(t)
                guard shareImportID==sequence,!navi.navigating,!WebMotorSession.shared.running else{shareStatus="导航状态已改变，请结束后重新导入";return}
                guard r.kind == "自行车" || r.kind == "摩托车" else {
                    shareStatus = "此版本仅支持摩托车和自行车路线，请重新分享对应路线"
                    pendingShare = ""
                    return
                }
                shareStatus="已读取：\(r.kind)路线 \(NaviBridge.distText(r.distance>0 ? r.distance:Int(r.total)))" +
                    (r.restored ? "":"（高德未确认原样还原，请核对地图）")
                pendingShare=""
                let name=r.endName.isEmpty ? "分享的目的地":r.endName
                dest=SearchService.Place(name:name,address:"高德分享的\(r.kind)路线",lat:r.endLat,lng:r.endLng)
                History.shared.add(SearchService.Place(name:name,address:"",lat:r.endLat,lng:r.endLng))
                query=name;search.clear()
                if r.kind=="自行车" || r.kind=="摩托车"{
                    navi.clearPlan();WebMotorSession.shared.route=MotorRoutes.fromShare(r)
                    independentMode=r.kind=="自行车" ? .bicycle:.motorcycle
                    plannerDestination = nil
                    showImport = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showWebMotor = true }
                }
            }catch{
                guard shareImportID==sequence else{return}
                shareStatus="读取失败：\(error.localizedDescription)；可完成网页验证后重试"
            }
        }
    }

    // MARK: 巡航
    private var cruiseCard: some View {
        CardView {
            HStack {
                Text("巡航模式").foregroundColor(AppTheme.text).bold()
                Spacer()
                if navi.cruising { Text("进行中 · \(navi.uiSpeed) km/h").font(.caption).foregroundColor(ContentView.cyan) }
            }
            Text("不设目的地，也能查看地图和道路提醒")
                .font(.caption).foregroundColor(ContentView.sub)
            PillButton(title: navi.cruising ? "结束巡航" : "开始巡航", color: navi.cruising ? Color.gray : ContentView.cyan.opacity(0.8),
                       enabled: !navi.navigating && !WebMotorSession.shared.running) {
                cruiseNote = ""
                if navi.cruising { navi.stopCruise() }
                else if !needAmapKey(), let err = navi.startCruise() { cruiseNote = err }
            }
            if !cruiseNote.isEmpty { Text(cruiseNote).font(.caption).foregroundColor(Color.orange) }
        }
    }

    // MARK: 圆屏设置
    private var bootCard: some View {
        Section {
            ForEach(Settings.bootBrands.indices, id: \.self) { index in
                Button {
                    if settings.bootBrand != index { settings.bootBrand = index }
                } label: {
                    HStack {
                        Text(Settings.bootBrands[index]).foregroundColor(AppTheme.text)
                        Spacer()
                        if settings.bootBrand == index { Image(systemName: "checkmark") }
                    }.contentShape(Rectangle())
                }.accessibilityAddTraits(settings.bootBrand == index ? .isSelected : [])
            }
        } header: { Text(settings.bootStatus) }
    }

    @ViewBuilder private var musicCard: some View {
        Section("播放控制") {
            Toggle("音乐控制", isOn: $settings.musicHID)
            if !settings.musicHID {
                Button("授权 Apple Music 圆屏控制") { MusicBridge.shared.authorize() }
            } else {
                Text(ble.mediaHIDSupported
                     ? (ble.mediaHIDReady && ble.mediaHIDMode ? "媒体按键已就绪" : ble.mediaAMSControls > 0 && ble.mediaHIDMode ? "音乐控制已就绪" : "请在 iPhone 设置 → 蓝牙中配对 MotoNav，并确认圆屏配对码。")
                     : "请连接支持音乐控制的圆屏").font(.footnote).foregroundColor(Self.sub)
                if !ble.mediaSongInfo.isEmpty { Text(ble.mediaSongInfo) }
            }
        }
        if settings.musicHID {
            Section {
                Toggle("显示逐句歌词", isOn: $settings.musicLyrics)
            } footer: {
                if settings.musicLyrics {
                    Text(ble.mediaLyricsSupported ? "播放音乐后自动匹配歌词，未匹配到时显示歌名和歌手。" : "请更新圆屏固件以显示歌词")
                } else if ble.mediaLyricsActive { Text("正在关闭圆屏歌词…") }
            }
        }
    }

    @ViewBuilder private var rotationCard: some View {
        Section("常用方向") {
            HStack(spacing: 4) {
                ForEach([0, 90, 180, 270], id: \.self) { angle in
                    Button {
                        if settings.rotationDeg != angle { settings.rotationDeg = angle }
                    } label: {
                        Text("\(angle)°").frame(maxWidth: .infinity, minHeight: 44)
                            .background(RoundedRectangle(cornerRadius: 8).fill(settings.rotationDeg == angle ? AppTheme.accentSoft : Color.clear))
                    }.buttonStyle(.borderless).accessibilityAddTraits(settings.rotationDeg == angle ? .isSelected : [])
                }
            }
        }
        Section {
            RotationDial(degrees: $settings.rotationDeg).padding(.vertical, 8)
        } header: { Text("精细调整") } footer: { Text("拖动圆盘调整方向，指针指向画面上方。") }
    }

    private func brightnessSlider(_ title: String, value: Binding<Double>) -> some View {
        VStack(spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int((value.wrappedValue / 255 * 100).rounded()))%")
                    .monospacedDigit().foregroundColor(Self.sub)
            }
            Slider(value: value, in: 5...255, step: 5).accessibilityLabel(title)
                .accessibilityValue("\(Int((value.wrappedValue / 255 * 100).rounded()))%")
        }.padding(.vertical, 6)
    }

    @ViewBuilder private var brightnessCard: some View {
        Section { Toggle("按昼夜自动调节", isOn: $settings.brightAuto) }
        Section {
            if settings.brightAuto {
                brightnessSlider("白天", value: $settings.brightDay)
                brightnessSlider("夜间", value: $settings.brightNight)
            } else {
                brightnessSlider("屏幕亮度", value: $settings.brightness)
            }
        } footer: {
            if settings.brightAuto && !settings.brightDesc.isEmpty { Text(settings.brightDesc) }
        }
    }

    @ViewBuilder private var displayCard: some View {
        Section("导航提示") {
            Toggle(isOn: $settings.beelineMode) {
                VStack(alignment: .leading) {
                    Text("极简罗盘模式（Beeline 风格）")
                    Text("关闭底图传输，纯黑高对比度指针，省电抗晒").font(.caption).foregroundColor(Self.sub)
                }
            }
            Toggle("路程进度环", isOn: $settings.progressRing)
            Picker("位置预判", selection: $settings.leadMs) {
                Text("关闭").tag(0); Text("0.3 秒").tag(300); Text("0.6 秒").tag(600)
            }
            Toggle("弯道急缓上色", isOn: $settings.curve)
        }
        Section("小地图") {
            Toggle("显示小地图", isOn: $settings.mapOn)
            if settings.mapOn {
                if settings.mapSource == MapFeeder.SRC_AMAP && settings.theme == 1 {
                    Toggle("俯视建筑轮廓", isOn: $settings.buildings)
                    if ble.isReady && !ble.buildingsSupported {
                        Text("当前圆屏暂不支持建筑轮廓，将显示普通地图。").font(.footnote).foregroundColor(Self.sub)
                    }
                }
                Picker("走过的路线", selection: $settings.trail) {
                    Text("变灰").tag(1); Text("擦除").tag(2)
                }
                Toggle(isOn: $settings.clean) {
                    VStack(alignment: .leading) {
                        Text("清爽模式")
                        Text("仅保留地图和路线").font(.caption).foregroundColor(Self.sub)
                    }
                }
            }
        }
        Section {
            Picker("夜间配色", selection: $settings.nightMode) {
                Text("自动（日出日落）").tag(0); Text("白天").tag(1); Text("夜间").tag(2)
            }
        } footer: { if !settings.nightDesc.isEmpty { Text(settings.nightDesc) } }
        if settings.mapOn {
            Section {
                if !map.offlineStatus.isEmpty { Text(Self.userMessage(map.offlineStatus)) }
                Button("地图显示问题") { showMapReport = true }
            } header: { Text("底图与诊断") } footer: {
                Text("前台会先准备路线底图。道路全部就绪后可锁屏，未缓存区域需回到前台补充。")
            }
        }
    }
    private var favoritesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("快捷地点").font(.system(size: 18, weight: .bold)).foregroundColor(AppTheme.text)
                Spacer()
                Button("编辑") { showQuickPlaceEditor = true }
                    .font(.system(size: 12, weight: .semibold)).foregroundColor(AppTheme.accent).frame(minHeight: 32)
            }
            HStack(spacing: 8) {
                ForEach(Favorites.Shortcut.allCases) { shortcut in
                    Button { chooseShortcut(shortcut) } label: {
                        DepartureQuickLabel(title: shortcut.title,
                            subtitle: favorites.shortcut(shortcut).map { RideCardText.shortAddress(($0.name == "家" || $0.name == "公司") && !$0.address.isEmpty ? $0.address : $0.name, limit: 9) } ?? "设置位置",
                            icon: shortcut == .home ? "house" : "briefcase.fill")
                    }.buttonStyle(.plain).contextMenu { shortcutMenu(shortcut) }
                }
                NavigationLink(destination: favoritePlacesPage) {
                    DepartureQuickLabel(title: "收藏", subtitle: "\(favorites.places.filter { $0.id != favorites.home?.id && $0.id != favorites.company?.id && $0.name != "家" && $0.name != "公司" }.count) 个地点", icon: "star")
                }.buttonStyle(.plain)
            }
        }
    }

    private var quickPlaceEditor: some View {
        NavigationView {
            List {
                Section(header: Text("设置位置")) {
                    ForEach(Favorites.Shortcut.allCases) { shortcut in
                        Button {
                            showQuickPlaceEditor = false
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                if !needAmapKey() { homePicker = shortcut == .home ? .home : .company }
                            }
                        } label: {
                            Label("设置\(shortcut.title)的位置", systemImage: shortcut.icon)
                        }
                    }
                }
                Section {
                    NavigationLink(destination: favoritePlacesPage) { Label("管理收藏地点", systemImage: "star") }
                }
            }.navigationTitle("编辑快捷地点").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { showQuickPlaceEditor = false } } }
        }.navigationViewStyle(.stack)
    }

    private var favoritePlacesPage: some View {
        FavoritePlacesView { place in
            let point = MotorPoint(lat: place.lat, lng: place.lng, name: place.name, address: place.address)
            if showQuickPlaceEditor {
                quickPlaceDestination = point
                showQuickPlaceEditor = false
            } else { openPlanner(destination: point) }
        }
    }
    @ViewBuilder private func shortcutMenu(_ shortcut: Favorites.Shortcut) -> some View {
        Button("修改\(shortcut.title)的位置") {
            if !needAmapKey() { homePicker = shortcut == .home ? .home : .company }
        }
        if favorites.shortcut(shortcut) != nil {
            Button("清除\(shortcut.title)的位置", role: .destructive) { favorites.setShortcut(shortcut, place: nil) }
        }
    }

    private func settingsRowLabel(_ title: String, subtitle: String, icon: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundColor(AppTheme.accent).frame(width: 24)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).foregroundColor(AppTheme.text)
                if !subtitle.isEmpty { Text(subtitle).font(.caption).foregroundColor(AppTheme.sub).lineLimit(1) }
            }
            Spacer(minLength: 6)
            Image(systemName: "chevron.right").font(.caption).foregroundColor(AppTheme.sub)
        }
        .padding(.vertical, 10).padding(.horizontal, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(AppTheme.card))
    }
    private var voiceCard: some View {
        CardView {
            Text("导航语音").foregroundColor(AppTheme.text).bold()
            Toggle("导航静音", isOn: $settings.voiceMuted)
            Toggle("播报时压低音乐", isOn: $settings.duck)
            Picker("系统音色", selection: $voiceID) {
                Text("自动优选中文").tag("")
                ForEach(Self.zhSpeechVoices, id: \.identifier) { voice in
                    Text(voice.name).tag(voice.identifier)
                }
            }
            Text("语速"); Slider(value: $voiceRate, in: 0.3...0.6)
            Text("音调"); Slider(value: $voicePitch, in: 0.7...1.4)
            Button("试听播报") { Speech.shared.test() }
        }.foregroundColor(AppTheme.text).tint(Self.pink)
    }

    private static let zhSpeechVoices=AVSpeechSynthesisVoice.speechVoices().filter{$0.language.hasPrefix("zh")}

    // MARK: Key 设置
    private var keyCard: some View {
        CardView {
            Text("Key 设置").foregroundColor(AppTheme.text).bold()
            Text("高德 Key：\(Settings.mask(settings.amapKeyInUse))（搜索、导航、巡航用）")
                .font(.footnote).foregroundColor(settings.amapKeyInUse.isEmpty ? Color.orange : ContentView.sub)
            Text("和风天气：\(weather.host.isEmpty || weather.key.isEmpty ? "未配置（可选）" : "已配置")")
                .font(.footnote).foregroundColor(ContentView.sub)
            Button(settings.keysMissing ? "去填写" : "修改") { showKeys = true }
                .foregroundColor(ContentView.cyan)
        }
    }

    /// 没填高德 key：弹出填写页，返回 true（调用的地方就不往下做了）
    private func needAmapKey() -> Bool {
        if settings.amapKeyInUse.isEmpty { hideKeyboard(); showKeys = true; return true }
        return false
    }

    /// Product-facing recovery hints; raw SDK, URL and transport details stay out of the interface.
    static func userMessage(_ raw:String)->String {
        let value=raw.trimmingCharacters(in:.whitespacesAndNewlines)
        if value.range(of:#"https?://|NSURLError|Error Domain=|AMapError|HTTP|\bSDK\b|\bGCJ|\bWGS|数据包|毫秒|字节|0x[0-9a-fA-F]+"#,options:.regularExpression) != nil {
            if value.contains("登录") || value.contains("验证") { return "请完成高德登录或验证后重试" }
            if value.contains("地图") { return "地图暂未准备完成，请保持 App 在前台后重试" }
            return "暂时未能完成，请检查网络和服务配置后重试"
        }
        return value.replacingOccurrences(of:#"（-?\d+）"#,with:"",options:.regularExpression)
    }

    // MARK: 底部导航条（对齐 Apple Music：悬浮液态玻璃胶囊，内容从后方穿过时实时透色）
    private var bottomBar: some View {
        HStack(spacing: 0) {
            ForEach(0..<TabSpec.count, id: \.self) { i in tabButton(i) }
        }
        .padding(.horizontal, 10)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .tabBarLiquidGlass(Capsule())
        .padding(.horizontal, 18)
        .padding(.bottom, 2)
    }

    private func tabButton(_ i: Int) -> some View {
        let selected = page == i
        let accent = AppTheme.tabAccents[i]
        return Button {
            hideKeyboard()
            page = i
        } label: {
            VStack(spacing: 2) {
                ZStack {
                    // Apple Music：选中态是图标后的软色圆晕，不是整格白胶囊（白胶囊会盖死玻璃折射）
                    if selected {
                        Circle()
                            .fill(accent.opacity(0.18))
                            .frame(width: 44, height: 32)
                    }
                    Image(systemName: selected ? TabSpec.fillIcons[i] : TabSpec.icons[i])
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(selected ? accent : AppTheme.sub.opacity(0.72))
                        .frame(width: 44, height: 28)
                }
                Text(TabSpec.titles[i])
                    .font(.system(size: 10, weight: selected ? .semibold : .medium))
                    .foregroundColor(selected ? accent : AppTheme.sub.opacity(0.72))
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: 右侧竖栏（Duo 外屏：同系液态玻璃竖条）
    private func rightRail(systemEdge: CGFloat) -> some View {
        VStack(spacing: 6) {
            Spacer(minLength: systemEdge > 0 ? 170 : 12)
            ForEach(0..<TabSpec.count, id: \.self) { i in railButton(i) }
            Spacer(minLength: 12)
        }
        .padding(.vertical, 10)
        .frame(width: max(66, systemEdge))
        .tabBarLiquidGlass(Capsule())
        .padding(.vertical, 8).padding(.trailing, 6)
    }

    private func railButton(_ i: Int) -> some View {
        let selected = page == i
        let accent = AppTheme.tabAccents[i]
        return Button {
            hideKeyboard()
            page = i
        } label: {
            VStack(spacing: 2) {
                ZStack {
                    if selected {
                        Circle()
                            .fill(accent.opacity(0.18))
                            .frame(width: 46, height: 34)
                    }
                    Image(systemName: selected ? TabSpec.fillIcons[i] : TabSpec.icons[i])
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(selected ? accent : AppTheme.sub.opacity(0.72))
                        .frame(width: 46, height: 30)
                }
                Text(TabSpec.titles[i])
                    .font(.system(size: 10, weight: selected ? .semibold : .medium))
                    .foregroundColor(selected ? accent : AppTheme.sub.opacity(0.72))
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(width: 58)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 小组件

struct CardView<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18).fill(ContentView.card))

    }
}

/// 一条路线的对比卡片：标签、时间、距离 · 红绿灯 · 收费
struct RouteCard: View {
    let option: NaviBridge.RouteOption
    let selected: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(option.label).font(.caption).foregroundColor(selected ? ContentView.pink : ContentView.sub).lineLimit(1)
            Text(NaviBridge.durText(option.timeS)).font(.headline).foregroundColor(AppTheme.text).lineLimit(1).minimumScaleFactor(0.7)
            Text(NaviBridge.distText(option.length) + (option.lights > 0 ? " · \(option.lights)灯" : "") + (option.toll > 0 ? " · ¥\(option.toll)" : ""))
                .font(.caption2).foregroundColor(ContentView.sub).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(ContentView.bg))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? ContentView.pink : ContentView.stroke, lineWidth: selected ? 2 : 1))
        .contentShape(Rectangle())
    }
}

struct PillButton: View {
    let title: String
    let color: Color
    var enabled = true
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.headline).foregroundColor(.white)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(Capsule().fill(enabled ? color : Color.gray.opacity(0.4)))
        }
        .disabled(!enabled)
    }
}

/// 收起键盘
func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

enum TabSpec {
    static let count=4
    static let titles=["出发","轨迹","圆屏","设置"]
    static let icons=["location.north","map","circle.circle","gearshape"]
    static let fillIcons=["location.north.fill","map.fill","circle.circle.fill","gearshape.fill"]
}
enum HomePlaceRequest: String, Identifiable {
    case destination, home, company
    var id: String { rawValue }
    var shortcut: Favorites.Shortcut? {
        switch self { case .destination: return nil; case .home: return .home; case .company: return .company }
    }
    var title: String { shortcut.map { "设置\($0.title)的位置" } ?? "搜索目的地" }
}
enum TabLayout {
    static func isWide(size:CGSize,hSizeClass:UserInterfaceSizeClass?)->Bool {size.width>=700}
    static func useSideRail(size:CGSize,hSizeClass:UserInterfaceSizeClass?,placement:Int)->Bool {
        if placement==1{return false};if placement==2{return true}
        return size.width>=700 && size.width>size.height
    }
}
