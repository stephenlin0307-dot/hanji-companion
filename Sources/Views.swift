import SwiftUI
import AppKit
import ImageIO
import UniformTypeIdentifiers

enum Palette {
    static let ink = Color(red: 0.23, green: 0.28, blue: 0.23)
    static let muted = Color(red: 0.49, green: 0.50, blue: 0.44)
    static let green = Color(red: 0.36, green: 0.45, blue: 0.34)
    static let cream = Color(red: 0.98, green: 0.97, blue: 0.94)
    static let line = Color(red: 0.88, green: 0.87, blue: 0.82)
    static let peach = Color(red: 0.91, green: 0.68, blue: 0.49)
}

final class SpriteAtlas {
    static let shared = SpriteAtlas()
    var sheets: [String: [[NSImage]]] = [:]
    init() {
        for catID in CatIdentity.all.map(\.id) {
            guard let url = Bundle.main.url(forResource: catID + "-smooth", withExtension: "png"),
                  let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let atlas = CGImageSourceCreateImageAtIndex(source, 0, nil) else { continue }
            let width = Double(atlas.width) / 8, height = Double(atlas.height) / 6
            sheets[catID] = (0..<6).map { row in
                (0..<8).compactMap { col in
                    let rect = CGRect(x: floor(Double(col)*width), y: floor(Double(row)*height), width: floor(Double(col+1)*width)-floor(Double(col)*width), height: floor(Double(row+1)*height)-floor(Double(row)*height))
                    guard let crop = atlas.cropping(to: rect) else { return nil }
                    return SpriteFrame.prepared(crop,grounded:true)
                }
            }
        }
    }
    func frame(catID: String, row: Int, time: Double, still: Bool, asleep: Bool, rubbing: Bool) -> NSImage? {
        guard let frames = sheets[catID], frames.count == 6 else { return nil }
        let walking = row == 1 || row == 2
        let sequence: [NSImage]
        let rate: Double
        if walking { sequence = frames[1] + frames[2]; rate = 16 }
        else if asleep { sequence = frames[4]; rate = 4 }
        else if rubbing { sequence = frames[5]; rate = 8 }
        else if row == 8 { sequence = frames[0]; rate = 6 }
        else { sequence = frames[0]; rate = 6 }
        return sequence[still ? 0 : Int(time * rate) % sequence.count]
    }
}

struct HanjiSprite: View {
    @ObservedObject var store: CompanionStore
    var size: CGFloat = 230
    var catID: String? = nil
    var desktop = false
    var body: some View {
        let id = catID ?? store.selectedCatID
        let state = store.runtime(id)
        let row = store.spriteRow(id,desktop:desktop)
        let rubbing = state.isSeekingAttention || state.socialPartner != nil || state.action == .cuddle
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: store.preferences.reducedMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            let strike = desktop ? state.desktopPaw:state.roomPaw
            let pawIndex = strike.frame(at:context.date)
            let meal=store.meal(id,desktop:desktop)
            let mealIndex=meal?.frame(at:context.date,still:store.preferences.reducedMotion)
            let mealImage=mealIndex.flatMap { index in meal.flatMap {MealAtlas.shared.image(id,kind:$0.kind,index:index)} }
            let pawImage=pawIndex.flatMap {strike.low ? ShopAtlas.shared.image(id,pose:"push",index:$0):PawAtlas.shared.image(id,index:$0)}
            let image = mealImage ?? pawImage ?? SpriteAtlas.shared.frame(catID:id,row:row,time:time,still:store.preferences.reducedMotion,asleep:state.action == .rest,rubbing:rubbing)
            if let activity=store.shop(id,desktop:desktop),activity.beganAt != nil {
                ShopCatSprite(id:id,activity:activity,size:size,now:context.date,desktop:desktop)
            } else if let frame=image {
                Image(nsImage:frame).resizable().interpolation(.high).scaledToFit()
                    .scaleEffect(x: mealIndex != nil ? (meal?.facingLeft == true ? -1:1) : pawIndex != nil ? (strike.facingLeft ? -1:1) : (row == 2 || (rubbing && row != 1 && state.facingLeft) ? -1:1),y:1)
                    .frame(width:size,height:size,alignment:.bottom)
            }
        }.accessibilityLabel(CatIdentity.named(id).displayName(in:store.language))
    }
}

struct SoftButtonStyle: ButtonStyle {
    var primary = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 18).padding(.vertical, 12)
            .foregroundStyle(primary ? Color.white : Palette.ink)
            .background(primary ? Palette.green : Color.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).stroke(primary ? Color.clear : Palette.line, lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

struct HomeView: View {
    @ObservedObject var store: CompanionStore
    let pages = [("house", "我們的小家"), ("bag", "小小道具店"), ("timer", "陪妳專心"), ("slider.horizontal.3", "貼心設定")]
    var body: some View {
        HStack(spacing: 0) {
            sidebar
            VStack(alignment: .leading, spacing: 22) {
                header
                Group {
                    switch store.selectedPage {
                    case 1: ShopView(store: store)
                    case 2: FocusView(store: store)
                    case 3: SettingsView(store: store)
                    default: TogetherView(store: store)
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                HStack {
                    Circle().fill(Palette.green).frame(width: 5, height: 5)
                    Text(store.t("離線也在一起")).font(.system(size: 11))
                    Spacer()
                    Text(store.saveError.map {store.t("尚未儲存：{error}",["error":$0])} ?? store.t("每個小日子，都值得被陪伴。")).font(.system(size: 11))
                        .foregroundStyle(store.saveError == nil ? Palette.muted : .red)
                }.foregroundStyle(Palette.muted)
            }.padding(30)
        }
        .background(Palette.cream)
        .foregroundStyle(Palette.ink)
        .frame(minWidth: 940, minHeight: 710)
        .environment(\.locale,Locale(identifier:store.language.rawValue))
        .preferredColorScheme(.light)
    }

    var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "pawprint.fill").font(.system(size: 24)).foregroundStyle(Palette.green)
                Text("Hanji").font(.system(size: 27, weight: .semibold, design: .serif))
            }.padding(.bottom, 5)
            Text(store.t("函吉的陪伴日常")).font(.system(size: 11)).foregroundStyle(Palette.muted)
            LanguagePicker(store:store).padding(.top,22)
            VStack(spacing: 9) {
                ForEach(Array(pages.enumerated()), id: \.offset) { index, page in
                    Button { store.selectedPage = index } label: {
                        HStack(spacing: 10) {
                            Image(systemName: page.0).frame(width: 18)
                            Text(store.t(page.1)).font(.system(size: 13, weight: store.selectedPage == index ? .semibold : .regular))
                            Spacer(minLength: 0)
                        }.padding(.horizontal, 13).padding(.vertical, 13)
                            .foregroundStyle(store.selectedPage == index ? Palette.green : Palette.muted)
                            .background(store.selectedPage == index ? Color.white.opacity(0.9) : .clear, in: RoundedRectangle(cornerRadius: 12))
                    }.buttonStyle(.plain)
                }
            }.padding(.top, 24)
            Spacer()
            VStack(alignment: .leading, spacing: 12) {
                Text(store.t("我們的默契")).font(.system(size: 11)).foregroundStyle(Palette.muted)
                Text("Lv. \(store.progress.level)").font(.system(size: 26, weight: .medium, design: .rounded))
                ProgressView(value: store.progress.levelProgress).tint(Palette.green)
                Text(store.t(store.progress.bondTitle)).font(.system(size: 11)).foregroundStyle(Palette.muted)
            }.padding(15).background(Palette.cream.opacity(0.8), in: RoundedRectangle(cornerRadius: 16))
            Text(store.t("四隻貓，一個安心的小角落。")).font(.system(size: 10)).foregroundStyle(Palette.muted).padding(.top, 20)
        }.padding(.horizontal, 20).padding(.top, 43).padding(.bottom, 26)
            .frame(width: 190).background(Color(red: 0.92, green: 0.93, blue: 0.88))
    }

    var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 7) {
                Text(store.t(["有函吉在，就是好日子。", "把小小的快樂，帶回家。", "妳專心，我陪妳。", "讓陪伴，剛剛好。"][store.selectedPage]))
                    .font(.system(size: 23, weight: .semibold, design: .rounded))
                Text(store.selectedPage == 0 ? store.greeting : store.t(["", "用日常陪伴得到的葉子幣，替函吉添點新玩意。", "留一小段時間，做眼前最想完成的事。", "屬於這個使用者帳號的小習慣。"][store.selectedPage]))
                    .font(.system(size: 12)).foregroundStyle(Palette.muted)
            }
            Spacer()
            Button { store.summonAll() } label: { Label(store.t("全部到桌面"),systemImage:"desktopcomputer") }.buttonStyle(SoftButtonStyle(primary:true))
            Button { store.returnAll() } label: { Label(store.t("全部回小家"),systemImage:"house.fill") }.buttonStyle(SoftButtonStyle())
            Label("\(store.progress.coins)", systemImage: "leaf.fill")
                .font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(Palette.green)
                .padding(.horizontal, 15).padding(.vertical, 10).background(.white, in: Capsule())
                .help(store.t("葉子幣是遊戲點數，不需要真實付款"))
        }
    }
}

struct TogetherView: View {
    @ObservedObject var store: CompanionStore
    private var ownedItems: [ShopItem] {
        ShopItem.catalog.filter { store.progress.owned.contains($0.id) }
    }
    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(spacing: 12) {
                    FamilyPicker(store: store)
                    RoomView(store: store).frame(height: 290)
                    HStack {
                        VStack(alignment:.leading,spacing:4) {
                            Text(store.t("我們的道具")).font(.system(size:15,weight:.semibold))
                            Text(store.t("道具移到誰身邊，就和誰互動。"))
                                .font(.system(size:12)).foregroundStyle(Palette.muted)
                        }
                        Spacer()
                        if store.heldTool == .wand { Button(store.t("到桌面玩")) { store.startDesktopWand(store.selectedCatID) }.buttonStyle(SoftButtonStyle()) }
                        Button { store.recallProps() } label: { Label(store.t("收回道具"),systemImage:"tray.and.arrow.down.fill") }
                            .buttonStyle(SoftButtonStyle(primary:true))
                            .help(store.t("收起小家與桌面的道具，保留收藏與擺放位置"))
                    }
                    LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:10),count:6),spacing:10) {
                        ForEach(CareAction.allCases) { action in
                            InventoryCard(title:store.t(action.title),prop:PropID.care(action),symbol:action == .rest ? "moon":"hand.draw",active:store.heldTool == action,onTap:{store.pickTool(action)})
                                .onDrag { NSItemProvider(object:("hanji-care:"+action.rawValue) as NSString) }
                        }
                        ForEach(ownedItems) { item in
                            HomeShopItem(store:store,item:item)
                        }
                    }.id("home-tools")
                    HStack(spacing:10) {
                        Text(store.t(ownedItems.isEmpty ? "商店買到的新道具，也會放在這裡。" : "買好的道具可直接拖到桌面或小家場景，收回後仍可取用。"))
                            .font(.system(size:11)).foregroundStyle(Palette.muted)
                        Spacer(minLength:2)
                        if store.heldTool != nil { Button(store.t("放下道具")) { store.putToolAway() }.buttonStyle(SoftButtonStyle()) }
                        else { Button { store.claimGift() } label: { Label(store.t("每日小禮物"),systemImage:"gift") }.buttonStyle(SoftButtonStyle()).disabled(store.progress.giftDay == CompanionWords.dayKey()) }
                    }
                }.padding(.bottom,5)
            }
            .onAppear {
                // Bring purchased tools into view even in a shorter window.
                if !ownedItems.isEmpty { DispatchQueue.main.async { scroll.scrollTo("home-tools",anchor:.bottom) } }
            }
            .onChange(of:store.progress.owned) { _ in scroll.scrollTo("home-tools",anchor:.bottom) }
        }
    }
}

struct InventoryCard: View {
    let title:String
    let prop:PropID?
    var symbol="pawprint"
    var active=false
    let onTap:()->Void
    var body:some View {
        Button(action:onTap) {
            VStack(spacing:4) {
                if let prop {PropView(id:prop,size:43)}
                else {Image(systemName:symbol).font(.system(size:24)).frame(height:43).foregroundStyle(Palette.green)}
                Text(title).font(.system(size:13,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.85)
            }.frame(maxWidth:.infinity).frame(height:78).contentShape(Rectangle())
                .background(active ? Palette.green.opacity(0.15):.white,in:RoundedRectangle(cornerRadius:15))
                .overlay(RoundedRectangle(cornerRadius:15).stroke(active ? Palette.green.opacity(0.5):Palette.line))
        }.buttonStyle(.plain)
    }
}

struct HomeShopItem: View {
    @ObservedObject var store:CompanionStore
    let item:ShopItem
    private var inRoom:Bool {
        item.isFurniture ? store.preferences.placedFurniture.contains(item.id):store.toyBodies[item.id] != nil
    }
    var body:some View {
        InventoryCard(title:store.t(item.name),prop:PropID(rawValue:item.id),active:inRoom,onTap:{store.use(item)})
            .overlay(InventoryDragSurface(prop:PropID(rawValue:item.id) ?? .ball,
                onTap:{store.use(item)},onBegin:{store.interact();store.putToolAway()},
                onDrop:{point in store.dropShopItem?(item.id,point)}).accessibilityHidden(true))
            .accessibilityLabel(store.t(item.name))
            .accessibilityIdentifier("home-item-"+item.id)
            .help(store.t("拖到桌面或小家場景擺放；點一下在小家取用。")+store.t(item.description))
    }
}

struct FamilyPicker: View {
    @ObservedObject var store: CompanionStore
    var body: some View {
        HStack(spacing:12) {
            ForEach(CatIdentity.all) { cat in
                VStack(spacing:8) {
                    Button { store.selectedCatID=cat.id; store.interact() } label: {
                        HStack(spacing:8) {
                            HanjiSprite(store:store,size:42,catID:cat.id)
                            VStack(alignment:.leading,spacing:4) {
                                Text(cat.displayName(in:store.language)).font(.system(size:14,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.85)
                                Text(store.t(cat.detail)).font(.system(size:10)).foregroundStyle(Palette.muted)
                            }
                            Spacer(minLength:0)
                        }
                    }.buttonStyle(.plain)
                    Button { store.summon(cat.id) } label: {
                        Label(store.t(store.preferences.summonedCats.contains(cat.id) ? "回小家" : "到桌面陪伴"), systemImage:store.preferences.summonedCats.contains(cat.id) ? "house.fill" : "desktopcomputer")
                            .font(.system(size:13,weight:.semibold)).frame(maxWidth:.infinity).frame(height:34)
                            .foregroundStyle(store.preferences.summonedCats.contains(cat.id) ? Palette.green : .white)
                            .background(store.preferences.summonedCats.contains(cat.id) ? Palette.green.opacity(0.12) : Palette.green,in:RoundedRectangle(cornerRadius:9))
                    }.buttonStyle(.plain)
                }.padding(10).frame(maxWidth:.infinity)
                    .background(.white,in:RoundedRectangle(cornerRadius:16))
                    .overlay(RoundedRectangle(cornerRadius:16).stroke(store.selectedCatID == cat.id ? Palette.green : Palette.line,lineWidth:store.selectedCatID == cat.id ? 1.5 : 1))
            }
        }
    }
}

struct StatBar: View {
    let label: String
    let icon: String
    let value: Double
    let color: Color
    var body: some View {
        VStack(spacing: 7) {
            HStack { Label(label, systemImage: icon); Spacer(); Text("\(Int(value.rounded()))").monospacedDigit() }
                .font(.system(size: 11)).foregroundStyle(Palette.muted)
            GeometryReader { proxy in
                Capsule().fill(color.opacity(0.13)).overlay(alignment: .leading) {
                    Capsule().fill(color).frame(width: max(0, proxy.size.width * min(100, max(0, value)) / 100))
                }
            }.frame(height: 6)
        }
    }
}

struct RoomView: View {
    @ObservedObject var store: CompanionStore
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                RoundedRectangle(cornerRadius:24).fill(Color(red:0.96,green:0.93,blue:0.87))
                VStack { Spacer(); Color(red:0.88,green:0.82,blue:0.72).frame(height:75) }.clipShape(RoundedRectangle(cornerRadius:24))
                RoundedRectangle(cornerRadius:45).fill(Color(red:0.84,green:0.89,blue:0.85)).frame(width:120,height:155)
                    .overlay { ZStack { Circle().fill(Color(red:1,green:0.95,blue:0.76)).frame(width:43).offset(x:20,y:-32); Rectangle().fill(.white.opacity(0.7)).frame(width:5); Rectangle().fill(.white.opacity(0.7)).frame(height:5) }.frame(width:108,height:145).clipShape(RoundedRectangle(cornerRadius:40)) }
                    .overlay(RoundedRectangle(cornerRadius:45).stroke(.white.opacity(0.85),lineWidth:7)).position(x:geometry.size.width*0.75,y:110)
                PropView(id:.rug,size:180).position(x:geometry.size.width*0.5,y:235).allowsHitTesting(false)
                ForEach(store.preferences.placedFurniture,id:\.self) { item in
                    if let prop=PropID(rawValue:item) {
                        let point=store.propPosition("furniture:"+item,default:CGPoint(x:geometry.size.width*0.86,y:221))
                        PropView(id:prop,size:prop.roomSize).rotationEffect(.degrees(store.shopWiggle("furniture:"+item)),anchor:.bottom).position(point)
                            .gesture(DragGesture(minimumDistance:2,coordinateSpace:.named("room")).onChanged { value in store.placeProp("furniture:"+item,at:value.location,dragging:true) }.onEnded { _ in store.dropShopProp("furniture:"+item) })
                    }
                }
                ForEach(store.floorProps.keys.sorted(),id:\.self) { key in
                    if let action=CareAction(rawValue:String(key.split(separator:":").last ?? "")),let prop=PropID.care(action),let point=store.floorProps[key] {
                        MealDishView(prop:prop,size:prop.roomSize,drinking:store.dishIsDrinking(key)).position(point).allowsHitTesting(false)
                    }
                }
                ForEach(Array(CatIdentity.all.enumerated()),id:\.element.id) { index,cat in
                    let x=store.roomX(cat.id)
                    HanjiSprite(store:store,size:115,catID:cat.id)
                        .position(x:x,y:store.runtime(cat.id).roomY)
                        .onTapGesture { store.applyHeldTool(to:cat.id) }
                        .onDrop(of:[UTType.plainText],isTargeted:nil) { acceptCareDrop($0,store:store,catID:cat.id) }
                }
                ForEach(store.floorProps.keys.sorted(),id:\.self) { key in
                    if let action=CareAction(rawValue:String(key.split(separator:":").last ?? "")),let prop=PropID.care(action),let point=store.floorProps[key] {
                        MealDishView(prop:prop,size:prop.roomSize,frontOnly:true).contentShape(Rectangle()).position(point)
                            .gesture(DragGesture(minimumDistance:2,coordinateSpace:.named("room")).onChanged { value in store.moveDish(key,to:value.location,dragging:true) }.onEnded { _ in store.dropDish(key) })
                    }
                }
                ForEach(store.toyBodies.keys.sorted(),id:\.self) { id in
                    if let prop=PropID(rawValue:id),let body=store.toyBodies[id] {
                        PropView(id:prop,size:prop.roomSize).rotationEffect(.degrees(body.angle)).position(body.position)
                            .opacity(store.isHugged("toy:"+id) ? 0:1)
                            .gesture(DragGesture(minimumDistance:1,coordinateSpace:.named("room")).onChanged { value in store.placedToy=id; store.dragLooseToy(to:value.location) }.onEnded { _ in store.releaseLooseToy(); store.save() })
                    }
                }
                if store.heldTool == .wand && store.toolInside { RoomWand(store:store) }
                else if let action=store.heldTool,let prop=PropID.care(action),store.toolInside { PropView(id:prop,size:prop.roomSize).position(store.toolPoint).allowsHitTesting(false) }
            }.coordinateSpace(name:"room")
                .onAppear { store.resizeRoom(geometry.size) }
                .onChange(of:geometry.size) { store.resizeRoom($0) }
                .overlay(RoomPointerArea(onMove:{point,size in store.moveTool(to:point,size:size)},onExit:{store.toolInside=false;store.heldFoodCandidate=nil;store.stopRoomToyChase()},onGeometry:{frame,visible in store.roomScreenFrame=frame;store.roomVisibleScreenFrame=visible}).frame(width:geometry.size.width,height:geometry.size.height))
        }
    }
}

struct ShopView: View {
    @ObservedObject var store: CompanionStore
    var body: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Label(store.t("葉子幣只在遊戲中使用"), systemImage: "leaf").font(.system(size: 12)).foregroundStyle(Palette.green)
                Spacer()
                Text(store.t("已收藏 {owned} / {total}",["owned":String(store.progress.owned.count),"total":String(ShopItem.catalog.count)])).font(.system(size: 12)).foregroundStyle(Palette.muted)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3), spacing: 15) {
                ForEach(ShopItem.catalog) { item in
                    let owned = store.progress.owned.contains(item.id)
                    VStack(alignment: .leading, spacing: 11) {
                        ZStack(alignment: .topTrailing) {
                            RoundedRectangle(cornerRadius: 15).fill(Palette.cream).frame(height: 88)
                            PropView(id:PropID(rawValue:item.id) ?? .ball,size:90).frame(maxWidth:.infinity,maxHeight:.infinity)
                            if owned { Image(systemName: "checkmark.seal.fill").foregroundStyle(Palette.green).padding(8) }
                        }.frame(height: 88)
                        Text(store.t(item.name)).font(.system(size: 14, weight: .semibold))
                        Text(store.t(item.description)).font(.system(size: 10)).foregroundStyle(Palette.muted).lineLimit(2).frame(height: 28, alignment: .top)
                        Button {
                            if owned { store.selectedPage=0 } else { store.buy(item) }
                        } label: {
                            HStack {
                                if !owned { Image(systemName: "leaf.fill") }
                                Text(owned ? store.t("回小家使用") : store.t("{price} · 帶回家",["price":String(item.price)]))
                            }.frame(maxWidth: .infinity)
                        }.buttonStyle(SoftButtonStyle(primary: owned)).disabled(!owned && store.progress.coins < item.price)
                        if owned { Text(store.t("已放入下方道具列")).font(.system(size:11)).foregroundStyle(Palette.muted).frame(maxWidth:.infinity) }
                    }.padding(15).background(.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 20))
                }
            }
            Text(store.t("摸摸、照顧函吉、領取每日禮物，或完成一段專心時間，就能累積葉子幣。"))
                .font(.system(size: 11)).foregroundStyle(Palette.muted)
        }.padding(.bottom,5)
        }
    }
}

struct FocusView: View {
    @ObservedObject var store: CompanionStore
    var body: some View {
        VStack(spacing: 21) {
            HStack(spacing: 8) {
                ForEach([15, 25, 45], id: \.self) { minutes in
                    Button(store.t("{minutes} 分鐘",["minutes":String(minutes)])) { store.focus.select(minutes: minutes) }
                        .buttonStyle(SoftButtonStyle(primary: Int(store.focus.duration) == minutes * 60))
                        .disabled(store.focus.phase != .idle)
                }
            }
            ZStack {
                Circle().stroke(Palette.line, lineWidth: 8)
                Circle().trim(from: 0, to: store.focus.progress).stroke(Palette.green, style: StrokeStyle(lineWidth: 8, lineCap: .round)).rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    HanjiSprite(store: store, size: 126)
                    Text(store.focus.display).font(.system(size: 47, weight: .light, design: .rounded)).monospacedDigit()
                    Text(store.t(store.focus.phase == .running ? "不用急，一點一點來。" : "準備好了，就一起開始。")).font(.system(size: 11)).foregroundStyle(Palette.muted).padding(.top, 8)
                }
            }.frame(width: 300, height: 300)
            HStack(spacing: 12) {
                Button(store.t(store.focus.phase == .running ? "休息一下" : (store.focus.phase == .paused ? "繼續專心" : "一起開始"))) { store.toggleFocus() }.buttonStyle(SoftButtonStyle(primary: true))
                Button(store.t("重新計時")) { store.focus.reset() }.buttonStyle(SoftButtonStyle())
            }
            Text(store.t("今天完成 {count} 段專心時間 · 每次完成 +15 葉子幣",["count":String(store.preferences.focusSessions)]))
                .font(.system(size: 12)).foregroundStyle(Palette.muted)
            Text(store.t("計時時請讓 App 保持開啟，關閉主視窗仍會繼續。")).font(.system(size: 10)).foregroundStyle(Palette.muted)
        }.frame(maxWidth: .infinity).padding(.top, 6)
    }
}

struct SettingsView: View {
    @ObservedObject var store: CompanionStore
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment:.leading,spacing:10) {
                    LanguagePicker(store:store)
                    Text(store.t("切換後立即套用，並記住這個帳號的選擇。")).font(.system(size:11)).foregroundStyle(Palette.muted)
                }.padding(21).frame(maxWidth:.infinity,alignment:.leading).background(.white,in:RoundedRectangle(cornerRadius:18))
                VStack(alignment: .leading, spacing: 17) {
                    Text(store.t("桌面上的函吉")).font(.system(size: 15, weight: .semibold))
                    Toggle(store.t("顯示桌面小夥伴"), isOn: $store.preferences.showCompanion).onChange(of: store.preferences.showCompanion) { _ in store.changed() }
                    Toggle(store.t("陪在其他視窗上方"), isOn: $store.preferences.alwaysOnTop).onChange(of: store.preferences.alwaysOnTop) { _ in store.changed() }
                    Toggle(store.t("偶爾在桌面散散步"), isOn: $store.preferences.roaming).onChange(of: store.preferences.roaming) { _ in store.changed() }
                    Toggle(store.t("讓牠們自己吃飯、睡覺和找同伴"), isOn: $store.preferences.autonomous).onChange(of: store.preferences.autonomous) { _ in store.changed() }
                    Toggle(store.t("久沒互動，就來使用中的視窗邊蹭蹭"), isOn: $store.preferences.attentionSeeking).onChange(of: store.preferences.attentionSeeking) { _ in store.changed() }
                    HStack {
                        Text(store.t("多久沒互動時來找妳"))
                        Spacer()
                        Picker(store.t("撒嬌間隔"), selection: $store.preferences.attentionMinutes) {
                            ForEach([3, 8, 15, 30], id: \.self) { Text(store.t("{minutes} 分鐘",["minutes":String($0)])).tag($0) }
                        }.labelsHidden().frame(width: 120).onChange(of: store.preferences.attentionMinutes) { _ in store.changed() }
                    }
                    Button(store.t("現在叫牠來蹭蹭")) { store.requestAttention(store.selectedCatID, at: Date()) }.buttonStyle(SoftButtonStyle())
                    Toggle(store.t("輕柔的喵叫聲"),isOn:$store.preferences.soundEnabled).onChange(of:store.preferences.soundEnabled) { _ in store.changed() }
                    HStack { Text(store.t("喵聲音量")); Slider(value:$store.preferences.soundVolume,in:0...0.8).frame(width:180).onChange(of:store.preferences.soundVolume) { _ in store.changed() } }
                    Toggle(store.t("減少動畫"), isOn: $store.preferences.reducedMotion).onChange(of: store.preferences.reducedMotion) { _ in store.changed() }
                    Text(store.t("拖曳函吉可以換位置；點一下摸摸牠，按右鍵可以餵食、喝水和回到小家。"))
                        .font(.system(size: 11)).foregroundStyle(Palette.muted)
                    Text(store.t("撒嬌以蹭頭和身體動作呈現，不顯示文字或狀態圖示。專心計時時暫停打擾。"))
                        .font(.system(size: 11)).foregroundStyle(Palette.muted)
                }.font(.system(size: 12)).toggleStyle(.switch).padding(21).background(.white, in: RoundedRectangle(cornerRadius: 18))
                VStack(alignment: .leading, spacing: 14) {
                    Toggle(store.t("輕輕提醒妳喝水、伸展"), isOn: $store.preferences.remindersEnabled)
                        .onChange(of: store.preferences.remindersEnabled) { _ in store.changed(reminder: true) }.toggleStyle(.switch)
                    HStack {
                        Text(store.t("提醒間隔"))
                        Spacer()
                        Picker(store.t("提醒間隔"), selection: $store.preferences.reminderMinutes) {
                            ForEach([30, 45, 60, 90], id: \.self) { Text(store.t("{minutes} 分鐘",["minutes":String($0)])).tag($0) }
                        }.labelsHidden().frame(width: 120).onChange(of: store.preferences.reminderMinutes) { _ in store.changed(reminder: true) }
                    }
                    Text(store.t("提醒時只會輕輕喵一聲。專心計時時暫緩；可以隨時關閉。"))
                        .font(.system(size: 11)).foregroundStyle(Palette.muted)
                }.font(.system(size: 12)).padding(21).background(.white, in: RoundedRectangle(cornerRadius: 18))
                VStack(alignment: .leading, spacing: 8) {
                    Text(store.t("安心離線使用")).font(.system(size: 13, weight: .semibold))
                    Text(store.t("不需帳號、不連接 ChatGPT、不傳送資料。函吉的狀態與收藏只會留在目前的 macOS 使用者帳號。換到另一個帳號，就有自己的小日子。"))
                        .font(.system(size: 11)).foregroundStyle(Palette.muted).lineSpacing(5)
                    Text(store.t("{app} {version} · 專為家裡的小日常製作",["app":store.t("函吉的小日子"),"version":Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? ""]))
                        .font(.system(size: 10)).foregroundStyle(Palette.muted).padding(.top, 5)
                }.padding(.horizontal, 4)
            }.padding(.bottom, 5)
        }
    }
}

struct FloatingView: View {
    @ObservedObject var store: CompanionStore
    let catID:String
    var body: some View {
        VStack(spacing:6) {
            HanjiSprite(store:store,size:150,catID:catID,desktop:true)
                .overlay(DragSurface(onTap:{store.care(.cuddle,catID:catID)},onMove:{origin in store.interact();store.preferences.catPositions[catID]=[origin.x,origin.y];store.save()},onCare:{action in if action == .wand {store.startDesktopWand(catID)} else {store.care(action,catID:catID)}},onHome:{store.selectedCatID=catID;store.showHome?()},onHide:{store.summon(catID)}))
            HStack(spacing:9) {
                Button { store.selectedCatID=catID;store.showHome?() } label:{Label(store.t("開啟小家"),systemImage:"house")}
                Button { store.summon(catID) } label:{Label(store.t("回家"),systemImage:"arrow.uturn.backward")}
            }.font(.system(size:12,weight:.semibold)).buttonStyle(.plain).foregroundStyle(Palette.green)
                .padding(.horizontal,15).frame(height:36).background(Palette.cream,in:Capsule())
                .opacity(store.hoveredPets.contains(catID) ? 1:0)
        }.frame(width:270,height:235)
            .onHover { entered in if entered {store.hoveredPets.insert(catID);store.interact()} else {store.hoveredPets.remove(catID)} }
            .environment(\.locale,Locale(identifier:store.language.rawValue))
        .preferredColorScheme(.light)
    }
}

struct DragSurface: NSViewRepresentable {
    var onTap: () -> Void
    var onMove: (NSPoint) -> Void
    var onCare: (CareAction) -> Void
    var onHome: () -> Void
    var onHide: () -> Void
    func makeNSView(context: Context) -> DragView { let view = DragView(); view.registerForDraggedTypes([.string]); view.onTap = onTap; view.onMove = onMove; view.onCare = onCare; view.onHome = onHome; view.onHide = onHide; return view }
    func updateNSView(_ nsView: DragView, context: Context) { nsView.onTap = onTap; nsView.onMove = onMove; nsView.onCare = onCare; nsView.onHome = onHome; nsView.onHide = onHide }
}

final class DragView: NSView {
    var onTap: (() -> Void)?
    var onMove: ((NSPoint) -> Void)?
    var onCare: ((CareAction) -> Void)?
    var onHome: (() -> Void)?
    var onHide: (() -> Void)?
    private var start = NSPoint.zero
    private var origin = NSPoint.zero
    private var moved = false
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let raw = sender.draggingPasteboard.string(forType: .string), raw.hasPrefix("hanji-care:") else { return [] }; return .copy
    }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let raw = sender.draggingPasteboard.string(forType: .string), raw.hasPrefix("hanji-care:"), let action = CareAction(rawValue: String(raw.dropFirst(11))) else { return false }
        onCare?(action); return true
    }
    override func rightMouseDown(with event: NSEvent) {
        let store=(NSApp.delegate as? AppDelegate)?.store
        func t(_ key:String)->String {store?.t(key) ?? L10n.text(key,language:.preferred())}
        let menu = NSMenu()
        if let title=window?.title,!title.isEmpty {menu.addItem(withTitle:title,action:nil,keyEquivalent:"");menu.addItem(.separator())}
        let home = menu.addItem(withTitle: t("回到小家"), action: #selector(homeAction), keyEquivalent: ""); home.target = self
        menu.addItem(.separator())
        for action in CareAction.allCases {
            let item = menu.addItem(withTitle: t(action.title), action: #selector(careAction(_:)), keyEquivalent: "")
            item.representedObject = action.rawValue; item.target = self
        }
        menu.addItem(.separator())
        let hide = menu.addItem(withTitle: t("讓這隻貓回家"), action: #selector(hideAction), keyEquivalent: ""); hide.target = self
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }
    @objc func homeAction() { onHome?() }
    @objc func hideAction() { onHide?() }
    @objc func careAction(_ sender: NSMenuItem) { if let raw = sender.representedObject as? String, let action = CareAction(rawValue: raw) { onCare?(action) } }
    override func mouseDown(with event: NSEvent) {
        start = NSEvent.mouseLocation; origin = window?.frame.origin ?? .zero; moved = false
        if let app=NSApp.delegate as? AppDelegate,let id=app.companions.first(where:{$0.value === window})?.key {app.store.draggedCats.insert(id);app.store.clearShop(id)}
    }
    override func mouseDragged(with event: NSEvent) {
        let mouse = NSEvent.mouseLocation
        let delta = NSPoint(x: mouse.x - start.x, y: mouse.y - start.y)
        if abs(delta.x) + abs(delta.y) > 4 { moved = true }
        guard moved, let window else { return }
        let proposed = NSPoint(x: origin.x + delta.x, y: origin.y + delta.y)
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? window.screen ?? NSScreen.main
        if let bounds = screen?.visibleFrame {
            let bounded = NSPoint(x: min(max(proposed.x, bounds.minX), bounds.maxX - window.frame.width), y: min(max(proposed.y, bounds.minY), bounds.maxY - window.frame.height))
            if let app = NSApp.delegate as? AppDelegate, let id = app.companions.first(where: { $0.value === window })?.key {
                window.setFrameOrigin(app.safeCatPosition(id, proposed: bounded))
            }
        }
    }
    override func mouseUp(with event: NSEvent) {
        if let app=NSApp.delegate as? AppDelegate,let id=app.companions.first(where:{$0.value === window})?.key {app.store.draggedCats.remove(id)}
        if moved { if let origin = window?.frame.origin { onMove?(origin) } } else { onTap?() }
    }
}
