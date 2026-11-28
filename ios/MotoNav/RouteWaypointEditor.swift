import SwiftUI

struct RoutePointPicker: View {
    let title: String
    let near: MotorPoint?
    let choose: (MotorPoint)->Void
    @StateObject private var search=SearchService()
    @ObservedObject private var favorites=Favorites.shared
    @State private var query=""
    @State private var searchState = DestinationSearchState()
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    PlaceSearchBar(query: $query, action: runSearch)
                    DestinationCategoryGrid { category in
                        searchState.submit(category.title); query = category.title
                        search.searchNearby(category, near: near.map { ($0.lat, $0.lng) })
                    }
                    if !search.status.isEmpty { Text(ContentView.userMessage(search.status)).font(.caption).foregroundColor(AppTheme.sub) }
                    if !search.results.isEmpty { placesSection("搜索结果", search.results) }
                    else if query.isEmpty {
                        let shortcuts = Favorites.Shortcut.allCases.compactMap { favorites.shortcut($0)?.searchPlace }
                        if !shortcuts.isEmpty { placesSection("家与公司", shortcuts) }
                        if !favorites.places.isEmpty { placesSection("收藏地点", favorites.places.map(\.searchPlace)) }
                        if !History.shared.places.isEmpty { placesSection("最近目的地", History.shared.places) }
                    }
                }.padding(16)
            }.background(AppTheme.bg.ignoresSafeArea()).navigationTitle(title).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { PlacePickerCancelButton { dismiss() } } }
        }.onChange(of: query) { value in if searchState.queryChanged(value) { search.clear() } }
    }
    private func runSearch() {
        guard searchState.submit(query) else { search.clear(); return }
        search.search(query, near: near.map { ($0.lat, $0.lng) })
    }
    private func placesSection(_ title: String, _ places: [SearchService.Place]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundColor(AppTheme.sub)
            LazyVStack(spacing: 2) { ForEach(places) { place in pointRow(place) } }
        }
    }
    private func pointRow(_ p: SearchService.Place) -> some View {
        DestinationPlaceRow(place: p) { place in
            choose(MotorPoint(lat: place.lat, lng: place.lng, name: place.name, address: place.address)); dismiss()
        }
    }

}

struct RouteWaypointEditor: View {
    private struct Pick: Identifiable {let id=UUID();let index:Int}
    let near: MotorPoint?
    let apply: ([MotorPoint])->Void
    @State private var draft: [MotorPoint]
    @State private var pick: Pick?
    @Environment(\.dismiss) private var dismiss
    init(points:[MotorPoint],near:MotorPoint?,apply:@escaping([MotorPoint])->Void){
        self.near=near;self.apply=apply;_draft=State(initialValue:points)
    }
    var body:some View {
        NavigationView {
            List {
                Section("按顺序经过，最多三个") {
                    ForEach(Array(draft.enumerated()),id:\.offset){i,point in
                        VStack(alignment:.leading,spacing:10){
                            Button("途经 \(i+1)：\(point.name.isEmpty ? "已选地点":point.name)"){pick=Pick(index:i)}
                            HStack {
                                Button("上移"){move(i,-1)}.disabled(i==0)
                                Button("下移"){move(i,1)}.disabled(i==draft.count-1)
                                Spacer()
                                Button("删除",role:.destructive){if draft.indices.contains(i){draft.remove(at:i)}}
                            }.buttonStyle(.borderless).font(.caption)
                        }.padding(.vertical,5)
                    }
                    if draft.count<3{Button("＋ 添加途经点"){pick=Pick(index:draft.count)}}
                }
                Text("点击地点可替换；只有点“应用”才会改变路线，取消保留原设置。").font(.caption).foregroundColor(.secondary)
            }.navigationTitle("编辑途经点").toolbar {
                ToolbarItem(placement:.cancellationAction){Button("取消"){dismiss()}}
                ToolbarItem(placement:.confirmationAction){Button("应用"){apply(draft);dismiss()}}
            }
        }.sheet(item:$pick){target in
            RoutePointPicker(title:"选择途经点",near:near){point in
                if target.index<draft.count{draft[target.index]=point}else if draft.count<3{draft.append(point)}
                pick=nil
            }
        }
    }
    private func move(_ i:Int,_ delta:Int){let j=i+delta;if draft.indices.contains(i) && draft.indices.contains(j){draft.swapAt(i,j)}}
}

struct MotorHistoryView:View {
    let bicycle:Bool
    let choose:(SavedMotorPlan)->Void
    @ObservedObject private var history=MotorPlanHistory.shared
    @State private var confirmClear=false
    @Environment(\.dismiss) private var dismiss
    private var plans:[SavedMotorPlan]{history.plans.filter{$0.request.bicycle==bicycle}}
    var body:some View {
        NavigationView {
            List {
                if plans.isEmpty{Text("成功规划后会保存起点、终点和途经点")}
                ForEach(plans){entry in
                    Button{choose(entry);dismiss()}label:{
                        VStack(alignment:.leading,spacing:5){
                            Text("\(entry.request.start.name.isEmpty ? "起点":entry.request.start.name) → \(entry.request.end.name.isEmpty ? "目的地":entry.request.end.name)")
                            if !entry.request.vias.isEmpty{Text("途经："+entry.request.vias.map{$0.name}.joined(separator:" → ")).font(.caption)}
                            Text("\(NaviBridge.distText(entry.distance)) · \(NaviBridge.durText(entry.seconds))").font(.caption).foregroundColor(.secondary)
                        }
                    }.swipeActions{Button("删除",role:.destructive){history.remove(entry.id)}}
                }
            }.navigationTitle(bicycle ? "自行车路线历史":"摩托车路线历史").toolbar {
                ToolbarItem(placement:.cancellationAction){Button("关闭"){dismiss()}}
                ToolbarItem(placement:.confirmationAction){Button("清空"){confirmClear=true}.disabled(plans.isEmpty)}
            }
        }.confirmationDialog("清空当前类型的路线历史？",isPresented:$confirmClear,titleVisibility:.visible){
            Button("清空路线历史",role:.destructive){history.clear(bicycle:bicycle)}
            Button("取消",role:.cancel){}
        }
    }
}


/// Shared by the departure page and context-specific start/via/shortcut pickers.
struct PlaceSearchBar: View {
    @Binding var query: String
    var scenic = false
    let action: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundColor(AppTheme.sub)
                TextField(scenic ? "输入地点、地址或关键词" : "输入地点名称", text: $query).textFieldStyle(.plain)
                    .submitLabel(.search).onSubmit { hideKeyboard(); action() }
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(AppTheme.sub) }
                        .buttonStyle(.plain).accessibilityLabel("清空搜索")
                }
            }.padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: scenic ? 44 : 48)
                .background(RoundedRectangle(cornerRadius: scenic ? 26 : 13).fill(scenic ? Color.clear : AppTheme.card))
            Button { hideKeyboard(); action() } label: {
                Text("搜索").font(.subheadline.weight(.semibold)).foregroundColor(.white)
                    .frame(width: 64, height: scenic ? 44 : 48)
                    .background(RoundedRectangle(cornerRadius: scenic ? 24 : 13).fill(AppTheme.accent))
            }.buttonStyle(.plain)
        }.padding(scenic ? 4 : 0)
            .background(RoundedRectangle(cornerRadius: 30).fill(scenic ? AppTheme.card : Color.clear))
            .shadow(color: AppTheme.accent.opacity(scenic ? 0.08 : 0), radius: 12, y: 5)
    }
}
struct PlacePickerCancelButton: View {
    var title = "取消"
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 16, weight: .semibold)).foregroundColor(AppTheme.text)
                .frame(minWidth: 72, minHeight: 44)
                .background(Capsule().fill(AppTheme.secondaryFill))
        }.buttonStyle(.plain)
    }
}
struct DestinationCategoryGrid: View {
    let choose: (NearbyCategory) -> Void
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(NearbyCategory.allCases) { category in
                Button { hideKeyboard(); choose(category) } label: {
                    VStack(spacing: 7) {
                        Image(systemName: category.icon).font(.title3)
                        Text(category.title).font(.caption)
                    }.frame(maxWidth: .infinity, minHeight: 60)
                        .foregroundColor(AppTheme.accent)
                        .background(RoundedRectangle(cornerRadius: 13).fill(AppTheme.accentSoft))
                }.buttonStyle(.plain)
            }
        }
    }
}
struct DestinationPlaceRow: View {
    let place: SearchService.Place
    let choose: (SearchService.Place) -> Void
    var body: some View {
        HStack(spacing: 8) {
            Button { hideKeyboard(); choose(place) } label: {
                HStack(spacing: 10) {
                    Image(systemName: "mappin.and.ellipse").foregroundColor(AppTheme.sub)
                    Text(place.name).foregroundColor(AppTheme.text).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }.frame(maxWidth: .infinity, minHeight: 48)
            }.buttonStyle(.plain)
            Button { Favorites.shared.add(place) } label: { Image(systemName: "star").frame(width: 44, height: 44) }
                .buttonStyle(.plain).foregroundColor(AppTheme.accent).accessibilityLabel("收藏\(place.name)")
        }.padding(.horizontal, 12).background(RoundedRectangle(cornerRadius: 13).fill(AppTheme.card))
    }
}
