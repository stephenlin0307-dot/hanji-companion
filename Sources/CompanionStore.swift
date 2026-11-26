import AppKit
import SwiftUI

final class CompanionStore: ObservableObject {
    @Published var preferences = CompanionPreferences()
    @Published var progress = PetProgress()
    @Published var catNeeds: [String: PetProgress] = [:]
    @Published var runtimes: [String: CatRuntime] = [:]
    @Published var selectedCatID = "hanji"
    @Published var focus = FocusClock()
    @Published var selectedPage = 0
    @Published var saveError: String?
    @Published var rewardText = ""
    @Published var hoveredPets: Set<String> = []
    var draggedCats=Set<String>()
    @Published var lastHumanInteraction = Date()
    @Published var heldTool: CareAction?
    @Published var toolPoint = CGPoint(x: 220, y: 160)
    @Published var toolInside = false
    var toolRoomSize = CGSize(width: 690, height: 290)
    var roomTargets: [String: CGFloat] = [:]
    var roomToyTargets: [String:String] = [:]
    var roomToyActiveUntil: [String:Date] = [:]
    var roomFurnitureTargets: [String:String] = [:]
    var draggingDishes=Set<String>()
    var draggingShopProps=Set<String>()
    var heldFoodCandidate:String?
    var heldFoodSince=Date.distantPast
    var showDesktopToy: (() -> Void)?
    private var playTimer: Timer?
    let meowPlayer = MeowPlayer()
    @Published var toyBodies: [String: ToyBody] = [:]
    var toyBody: ToyBody {
        get { toyBodies[placedToy ?? "ball"] ?? ToyBody() }
        set { toyBodies[placedToy ?? "ball"] = newValue }
    }
    var hideDesktopProps: (() -> Void)?
    var showDesktopItem: ((String) -> Void)?
    var dropShopItem: ((String,CGPoint) -> Void)?
    var roomScreenFrame=CGRect.zero
    var roomVisibleScreenFrame=CGRect.zero
    var showDesktopFood: ((CareAction, String) -> Void)?
    var removeDesktopFood: ((String) -> Void)?
    var returnDesktopShop: ((String,CGPoint)->Void)?
    @Published var feather = FeatherPhysics()
    @Published var placedToy: String?
    @Published var floorProps: [String: CGPoint] = [:]
    private var dragPrevious = CGPoint.zero
    private var dragTime = Date()
    private var throwVelocity = CGVector.zero
    var showHome: (() -> Void)?
    var updatePanel: (() -> Void)?
    var languageDidChange: (() -> Void)?
    var movePet: ((String, String?) -> Void)?
    var seekAttention: ((String) -> Void)?
    private var timer: Timer?
    private var nextReminder = Date.distantFuture
    private var nextSocial = Date().addingTimeInterval(45)
    private var lastProgressSave = Date()
    private var lastAttention = Date()
    private var lastMessageIndex = -1
    let directory: URL
    var message: String { runtime(selectedCatID).message }
    var activity: CareAction? { runtime(selectedCatID).action }
    var activeToy: ShopItem? { ShopItem.catalog.first { $0.id == runtime(selectedCatID).toyID } }
    var selectedNeeds: PetProgress { catNeeds[selectedCatID] ?? PetProgress() }
    var selectedName: String { CatIdentity.named(selectedCatID).name }
    func runtime(_ id: String) -> CatRuntime { runtimes[id] ?? CatRuntime() }
    func bubbleVisible(_ id: String) -> Bool { runtime(id).bubbleUntil > Date() }
    func spriteRow(_ id: String, desktop: Bool = false) -> Int {
        let state = runtime(id)
        if let walking = (desktop ? state.walkingRow : state.roomWalkingRow) { return walking }
        if let action = state.action { return action.spriteRow }
        return focus.phase == .running && id == selectedCatID ? 7 : 0
    }
    init(directory: URL? = nil) {
        self.directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("HanjiCompanion", isDirectory: true)
        if let p: CompanionPreferences = read("preferences.json") { preferences = p }
        if let p: PetProgress = read("progress.json") { progress = p }
        let saved: [String: PetProgress] = read("cats.json") ?? [:]
        for cat in CatIdentity.all {
            var p = saved[cat.id] ?? PetProgress(); p.decay(at: Date()); catNeeds[cat.id] = p
            var r = CatRuntime(); r.message = "我是\(cat.name)。\n今天也一起過個小日子吧。"
            r.bubbleUntil = Date().addingTimeInterval(cat.id == "hanji" ? 10 : 0); runtimes[cat.id] = r
        }
        preferences.summonedCats = preferences.summonedCats.filter { id in CatIdentity.all.contains { $0.id == id } }
        for (key,coordinates) in preferences.roomPropPositions where coordinates.count == 2 {
            let point = CGPoint(x:coordinates[0],y:coordinates[1])
            if key.hasPrefix("toy:") {
                let id=String(key.dropFirst(4))
                if preferences.visibleRoomToys?.contains(id) ?? true {var body=ToyBody();body.position=point;toyBodies[id]=body}
            }
            else if !key.hasPrefix("furniture:") && (!MealKind.isFoodKey(key) || preferences.visibleMealProps.contains(key)) { floorProps[key]=point }
        }
        refreshDay(); scheduleReminder()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        if let timer { RunLoop.main.add(timer, forMode: .common) }
        playTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.followToy() }
        if let playTimer { RunLoop.main.add(playTimer, forMode: .common) }
    }
    func read<T: Decodable>(_ name: String) -> T? {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent(name)) else { return nil }
        if T.self == CompanionPreferences.self,
           let defaults = try? JSONEncoder().encode(CompanionPreferences()),
           var merged = try? JSONSerialization.jsonObject(with:defaults) as? [String:Any],
           let saved = try? JSONSerialization.jsonObject(with:data) as? [String:Any] {
            merged.merge(saved) { _,new in new }
            if let migrated = try? JSONSerialization.data(withJSONObject:merged) {return try? JSONDecoder().decode(T.self,from:migrated)}
        }
        return try? JSONDecoder().decode(T.self, from: data)
    }
    func save() {
        preferences.visibleRoomToys=toyBodies.keys.sorted()
        for (id,body) in toyBodies { preferences.roomPropPositions["toy:"+id]=[body.position.x,body.position.y] }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let files = [("preferences.json", try JSONEncoder().encode(preferences)), ("progress.json", try JSONEncoder().encode(progress)), ("cats.json", try JSONEncoder().encode(catNeeds))]
            for (name, data) in files { try data.write(to: directory.appendingPathComponent(name), options: .atomic) }; saveError = nil
        } catch { saveError = error.localizedDescription }
    }
    func changed(reminder: Bool = false) {
        preferences.nickname = String(preferences.nickname.prefix(20)); preferences.personalMessage = String(preferences.personalMessage.prefix(500))
        save(); if reminder { scheduleReminder() }; updatePanel?()
    }
    func summon(_ id: String) {
        if preferences.summonedCats.contains(id) { preferences.summonedCats.removeAll { $0 == id } }
        else { preferences.summonedCats.append(id); preferences.showCompanion = true }; changed()
    }
    func returnAll() { preferences.summonedCats = []; changed(); hideDesktopProps?() }
    func summonAll() { preferences.summonedCats = CatIdentity.all.map(\.id); preferences.showCompanion = true; changed() }
    func interact() { lastHumanInteraction = Date() }
    func pickTool(_ action: CareAction) {
        interact()
        if action == .cuddle || action == .rest { care(action); return }
        heldTool = heldTool == action ? nil : action
        if heldTool != nil {
            runtimes[selectedCatID]?.toyID = nil
            speak(action == .wand ? "移動逗貓棒，我來追！\n看看能不能抓到小羽毛。" : "把\(action.emoji)拖到想照顧的貓身上，\n或拿著它點一下牠。")
        }
    }
    func putToolAway() {
        heldTool = nil; toolInside = false
        heldFoodCandidate=nil;stopRoomToyChase()
    }
    func moveTool(to point: CGPoint, size: CGSize) {
        guard heldTool != nil else { return }
        let moved=hypot(toolPoint.x-point.x,toolPoint.y-point.y)>0.25
        if moved {toolPoint=point;interact()}
        if toolRoomSize != size {toolRoomSize=size}
        if !toolInside {toolInside=true;interact()}
    }
    func applyHeldTool(to id: String) {
        selectedCatID = id
        if let tool = heldTool { care(tool, catID: id) }
        else { care(.cuddle, catID: id) }
    }
    func startDesktopWand(_ id: String) {
        selectedCatID = id; interact(); putToolAway()
        if !preferences.summonedCats.contains(id) { preferences.summonedCats.append(id) }
        preferences.showCompanion = true; changed(); showDesktopToy?()
    }
    func resizeRoom(_ size: CGSize) {
        guard abs(toolRoomSize.width-size.width)>1 else {return}
        toolRoomSize=size;roomTargets=[:]
        for id in CatIdentity.all.map(\.id) {runtimes[id]?.roomOffset=0;runtimes[id]?.roomWalkingRow=nil}
        for key in floorProps.keys {floorProps[key]=clampProp(floorProps[key]!)}
    }
    func roomX(_ id: String) -> CGFloat {
        let index = CatIdentity.all.firstIndex { $0.id == id } ?? 0
        return toolRoomSize.width * (0.15 + Double(index) * 0.235) + runtime(id).roomOffset
    }
    func advanceRoomCats() {
        guard !preferences.reducedMotion else { return }
        let ids=CatIdentity.all.map(\.id)
        for (index,id) in ids.enumerated() {
            guard let target=roomTargets[id] else {continue}
            if runtime(id).roomShop?.beganAt != nil {runtimes[id]?.roomWalkingRow=nil;continue}
            if runtime(id).roomMeal?.startedAt != nil && MealKind(runtime(id).action) != nil {runtimes[id]?.roomWalkingRow=nil;continue}
            if runtime(id).roomPaw.frame(at:Date()) != nil {runtimes[id]?.roomWalkingRow=nil;continue}
            let current=roomX(id)
            let left=index == 0 ? 57.5:roomX(ids[index-1])+CatCollision.roomGap
            let right=index == ids.count-1 ? toolRoomSize.width-57.5:roomX(ids[index+1])-CatCollision.roomGap
            let next=CatCollision.roomStep(current:current,target:target,left:left,right:right)
            runtimes[id]?.roomOffset += next-current
            if abs(next-current)>0.05 {runtimes[id]?.roomWalkingRow=next>current ? 1:2;runtimes[id]?.facingLeft=next<current}
            else {runtimes[id]?.roomWalkingRow=nil}
            if abs(target-next)<1 {roomTargets[id]=nil;runtimes[id]?.roomWalkingRow=nil}
        }
    }
    func followToy() {
        guard selectedPage == 0 else { return }
        reactToHeldFood()
        updateRoomMeals()
        let dt = 1.0 / 60
        for id in toyBodies.keys.sorted() where !isHugged("toy:"+id) { toyBodies[id]?.step(dt:dt,width:toolRoomSize.width,floor:258) }
        if heldTool == .wand && toolInside {feather.anchor = toolPoint;feather.step(dt:dt)}
        followRoomToys()
        advanceRoomShop()
        advanceRoomCats()
        updateRoomMeals()
    }
    func dragLooseToy(to point: CGPoint) {
        interact(); toyBody.dragging = true
        if let placedToy {roomToyActiveUntil[placedToy]=Date().addingTimeInterval(12)}
        let now = Date(), dt = max(0.016, now.timeIntervalSince(dragTime))
        throwVelocity = CGVector(dx: min(500,max(-500,(point.x-dragPrevious.x)/dt)),dy:min(350,max(-350,(point.y-dragPrevious.y)/dt)))
        toyBody.position = CGPoint(x: min(toolRoomSize.width-20,max(20,point.x)),y:min(238,max(90,point.y)))
        toyBody.velocity = .zero; dragPrevious = point; dragTime = now
        if placedToy == "fish",let id=nearbyRoomCat(toyBody.position,radius:145) {beginShop("toy:fish",prop:.fish,catID:id,desktop:false)}
    }
    func releaseLooseToy() { toyBody.dragging = false; toyBody.velocity = placedToy == "fish" ? .zero:throwVelocity }
    func setFloorProp(_ action: CareAction, for id: String) {
        guard let index = CatIdentity.all.firstIndex(where: { $0.id == id }) else { return }
        let x = toolRoomSize.width * (0.15 + Double(index) * 0.235) + runtime(id).roomOffset
        let key=id+":"+action.rawValue
        if MealKind(action) != nil {
            if floorProps[key] == nil {
                floorProps[key]=propPosition(key,default:CGPoint(x:min(toolRoomSize.width-35,max(35,x+39)),y:251))
            }
            preferences.roomPropPositions[key]=[floorProps[key]!.x,floorProps[key]!.y]
            if !preferences.visibleMealProps.contains(key) {preferences.visibleMealProps.append(key)}
        }
    }
    func clampProp(_ point: CGPoint) -> CGPoint { CGPoint(x:min(toolRoomSize.width-25,max(25,point.x)),y:min(265,max(65,point.y))) }
    func propPosition(_ key: String, default fallback: CGPoint) -> CGPoint {
        if let p=preferences.roomPropPositions[key],p.count == 2 { return clampProp(CGPoint(x:p[0],y:p[1])) }; return fallback
    }
    func placeProp(_ key: String,at point: CGPoint,dragging:Bool=false) {
        interact();let p=clampProp(point);preferences.roomPropPositions[key]=[p.x,p.y]
        if dragging {draggingShopProps.insert(key)}
        if key.hasPrefix("furniture:") {reactToRoomFurniture(key,at:p)}
    }
    func dropShopProp(_ key:String) {draggingShopProps.remove(key);save()}
    func speak(_ ignoredWords: String, catID: String? = nil, seconds: TimeInterval = 10) {
        meowPlayer.meow(catID: catID ?? selectedCatID, enabled: preferences.soundEnabled, volume: preferences.soundVolume)
    }
    func cuddle() { care(.cuddle) }
    func care(_ action: CareAction, catID: String? = nil) {
        let id = catID ?? selectedCatID; interact()
        clearShop(id)
        endMeal(for:id)
        runtimes[id]?.roomMeal=nil;runtimes[id]?.desktopMeal=nil;roomTargets[id]=nil;runtimes[id]?.roomWalkingRow=nil
        let earned = progress.care(action, at: Date()); catNeeds[id]?.care(action, at: Date())
        runtimes[id]?.action = action; runtimes[id]?.walkingRow = nil; runtimes[id]?.toyID = nil; runtimes[id]?.isSeekingAttention = false
        runtimes[id]?.actionUntil = Date().addingTimeInterval(action == .rest ? 30 : 6)
        runtimes[id]?.nextDecision = Date().addingTimeInterval(action == .rest ? 40 : 22)
        if MealKind(action) != nil {beginMeal(action,for:id)}
        rewardText = earned > 0 ? "+\(earned) 葉子幣 · +6 親密度" : ""
        speak(action.words, catID: id); save()
    }
    func use(_ item: ShopItem) {
        guard progress.owned.contains(item.id) else { return }; interact()
        if item.isFurniture {
            if preferences.placedFurniture.contains(item.id) { preferences.placedFurniture.removeAll{$0 == item.id};roomFurnitureTargets["furniture:"+item.id]=nil }
            else {
                preferences.placedFurniture.append(item.id)
                let key="furniture:"+item.id
                reactToRoomFurniture(key,at:propPosition(key,default:CGPoint(x:toolRoomSize.width*0.86,y:221)))
            }
            progress.decoration = item.id
            speak(progress.decoration.isEmpty ? "先把它收好，\n想用時再拿出來。" : "我們的小家更舒服了。\n謝謝妳挑的\(item.name)！")
        } else { putToolAway(); placedToy = item.id; if toyBodies[item.id] == nil { var body=ToyBody();body.position=propPosition("toy:"+item.id,default:CGPoint(x:toolRoomSize.width*0.65,y:238));toyBodies[item.id]=body };roomToyActiveUntil[item.id]=Date().addingTimeInterval(20);selectedPage=0
            if item.id == "fish",let point=toyBodies[item.id]?.position,let id=nearbyRoomCat(point,radius:145) {beginShop("toy:fish",prop:.fish,catID:id,desktop:false)}
        }; save()
    }
    func buy(_ item: ShopItem) {
        interact(); if progress.purchase(item) { speak("收到\(item.name)了！\n謝謝妳，我好喜歡 ♡"); rewardText = "\(item.name)已加入我們的小家"; save() }
    }
    func claimGift() {
        interact(); if progress.claimGift(on: CompanionWords.dayKey()) { rewardText = "+20 葉子幣 · 今天的小禮物"; speak("今天也見到妳，真好。\n送妳 20 枚葉子幣！"); save() }
    }
    func nextWords() {
        interact(); var index = Int.random(in: 0..<CompanionWords.everyday.count)
        if index == lastMessageIndex { index = (index + 1) % CompanionWords.everyday.count }; lastMessageIndex = index; speak(CompanionWords.everyday[index])
    }
    func toggleFocus() {
        interact(); if focus.phase == .running { focus.pause(at: Date()); speak("停一下也沒關係，\n準備好了，我們再繼續。") }
        else { focus.start(at: Date()); speak("我會安靜陪著妳。\n一件一件，慢慢完成。") }
    }
    func refreshDay() {
        let day = CompanionWords.dayKey()
        if preferences.todayKey != day { preferences.todayKey = day; preferences.todayMood = "" }
        if preferences.completedDay != day { preferences.completedDay = day; preferences.focusSessions = 0 }
    }
    func scheduleReminder() { nextReminder = preferences.remindersEnabled ? Date().addingTimeInterval(Double(preferences.reminderMinutes * 60)) : .distantFuture }
    func tick() {
        let now = Date(); refreshDay()
        for cat in CatIdentity.all {
            let meals=[runtime(cat.id).roomMeal,runtime(cat.id).desktopMeal].compactMap {$0}
            if meals.contains(where:{$0.action != runtime(cat.id).action}) {endMeal(for:cat.id)}
            if runtime(cat.id).actionUntil < now && runtime(cat.id).action != nil {
                clearShop(cat.id)
                endMeal(for:cat.id)
                runtimes[cat.id]?.action = nil; runtimes[cat.id]?.toyID = nil; runtimes[cat.id]?.isSeekingAttention = false; runtimes[cat.id]?.socialPartner = nil;runtimes[cat.id]?.roomMeal=nil;runtimes[cat.id]?.desktopMeal=nil
            }
            if preferences.autonomous && runtime(cat.id).nextDecision < now && !hoveredPets.contains(cat.id) { liveDay(cat.id, at: now) }
        }
        if now.timeIntervalSince(lastHumanInteraction) > 8 && !rewardText.isEmpty { rewardText = "" }
        if now.timeIntervalSince(lastProgressSave) > 60 { for cat in CatIdentity.all { catNeeds[cat.id]?.decay(at: now) }; save(); lastProgressSave = now }
        if focus.tick(at: now) { preferences.focusSessions += 1; progress.coins += 15; progress.experience += 20; save(); speak("這段專心時間完成了！\n喝口水，讓眼睛休息一下吧 ♡", seconds: 25) }
        if preferences.remindersEnabled && now >= nextReminder {
            if focus.phase != .running { speak("陪我休息一下好嗎？\n喝口水、看看遠方，伸個懶腰。", seconds: 20) }; scheduleReminder()
        }
        if preferences.autonomous && now >= nextSocial && focus.phase != .running { socialize(at: now); nextSocial = now.addingTimeInterval(Double.random(in: 60...100)) }
        let threshold = Double(preferences.attentionMinutes * 60)
        if preferences.attentionSeeking && preferences.showCompanion && focus.phase != .running && now.timeIntervalSince(lastHumanInteraction) > threshold && now.timeIntervalSince(lastAttention) > threshold {
            if let id = preferences.summonedCats.randomElement() { lastAttention = now; requestAttention(id, at: now) }
        }; objectWillChange.send()
    }
    func liveDay(_ id: String, at now: Date) {
        if roomToyTargets.values.contains(id) || heldFoodCandidate == id { runtimes[id]?.nextDecision = now.addingTimeInterval(5); return }
        if focus.phase == .running { runtimes[id]?.nextDecision = now.addingTimeInterval(30); return }
        clearShop(id)
        endMeal(for:id)
        runtimes[id]?.roomMeal=nil;runtimes[id]?.desktopMeal=nil;roomTargets[id]=nil;runtimes[id]?.roomWalkingRow=nil
        let action = DailyLife.choose(for: catNeeds[id] ?? PetProgress(), roll: Int.random(in: 0..<10))
        runtimes[id]?.action = action; runtimes[id]?.actionUntil = now.addingTimeInterval(DailyLife.duration(action))
        runtimes[id]?.nextDecision = now.addingTimeInterval(DailyLife.duration(action) + Double.random(in: 7...20))
        runtimes[id]?.message = DailyLife.words(action, name: CatIdentity.named(id).name); runtimes[id]?.socialPartner = nil; runtimes[id]?.isSeekingAttention = false
        if let action {
            catNeeds[id]?.care(action, at: now)
            if MealKind(action) != nil {beginMeal(action,for:id)}
            if action == .wand && placedToy == nil {
                placedToy = progress.owned.filter { owned in ShopItem.catalog.contains { $0.id == owned && !$0.isFurniture } }.randomElement()
                if let placedToy, toyBodies[placedToy] == nil { var body=ToyBody();body.position=CGPoint(x:toolRoomSize.width*0.6,y:238);toyBodies[placedToy]=body }
            }
            if action == .wand,let placedToy {roomToyActiveUntil[placedToy]=now.addingTimeInterval(20)}
        }
        if (action == nil || action == .wand) && preferences.roaming && !preferences.reducedMotion { roomTargets[id] = roomX(id)+Double.random(in:-50...50); movePet?(id,nil) }
    }
    func socialize(at now: Date) {
        let available = CatIdentity.all.map(\.id).filter { runtime($0).action != .rest && MealKind(runtime($0).action) == nil }; guard available.count >= 2 else { return }
        let neighbors = zip(CatIdentity.all.dropLast(),CatIdentity.all.dropFirst()).map { [$0.id,$1.id] }.filter { available.contains($0[0]) && available.contains($0[1]) }
        guard let pair=neighbors.randomElement() else {return}
        let midpoint=(roomX(pair[0])+roomX(pair[1]))/2
        roomTargets[pair[0]]=midpoint-CatCollision.roomGap/2
        roomTargets[pair[1]]=midpoint+CatCollision.roomGap/2
        runtimes[pair[0]]?.facingLeft=false;runtimes[pair[1]]?.facingLeft=true
        for (id, partner) in [(pair[0], pair[1]), (pair[1], pair[0])] {
            runtimes[id]?.action = .cuddle; runtimes[id]?.socialPartner = partner
            runtimes[id]?.message = "\(CatIdentity.named(id).name)和\(CatIdentity.named(partner).name)\n正靠在一起，互相蹭蹭。"
            runtimes[id]?.actionUntil = now.addingTimeInterval(16); runtimes[id]?.nextDecision = now.addingTimeInterval(24)
            let joy = catNeeds[id]?.happiness ?? 80; catNeeds[id]?.happiness = min(100, joy + 5)
        }
        if preferences.roaming && !preferences.reducedMotion { movePet?(pair[0], pair[1]) }
    }
    func requestAttention(_ id: String, at now: Date) {
        runtimes[id]?.action = .cuddle; runtimes[id]?.isSeekingAttention = true
        runtimes[id]?.actionUntil = now.addingTimeInterval(22); runtimes[id]?.nextDecision = now.addingTimeInterval(30)
        speak("\(CatIdentity.named(id).name)來蹭蹭。\n可以摸我一下嗎？ ♡", catID: id, seconds: 20); seekAttention?(id)
    }
}
