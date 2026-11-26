import AppKit
import SwiftUI

final class PetPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    private weak var draggedProp:DesktopPropView?
    override func sendEvent(_ event:NSEvent) {
        if event.type == .leftMouseDown,let app=NSApp.delegate as? AppDelegate,
           app.companions.values.contains(where:{$0 === self}) {
            let point=NSEvent.mouseLocation
            if let prop=app.propPanels.values.filter({$0.isVisible && $0.frame.contains(point)}).min(by:{$0.frame.width<$1.frame.width}),let view=prop.contentView as? DesktopPropView {
                draggedProp=view;view.mouseDown(with:event);return
            }
        }
        if let view=draggedProp {
            if event.type == .leftMouseDragged {view.mouseDragged(with:event);return}
            if event.type == .leftMouseUp {draggedProp=nil;view.mouseUp(with:event);return}
        }
        super.sendEvent(event)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var store: CompanionStore!
    var home: NSWindow!
    var companions: [String: PetPanel] = [:]
    var movementTimers: [String: Timer] = [:]
    var directions: [String: CGFloat] = [:]
    var statusItem: NSStatusItem!
    var wandPanel: PetPanel?
    var propPanels: [String: PetPanel] = [:]
    var desktopMealTargets: [String: CGPoint] = [:]
    var desktopToolTargets: [String:String] = [:]
    var desktopToyActiveUntil: [String:Date] = [:]
    var desktopFurnitureTargets: [String:String] = [:]
    var propTimers: [String: Timer] = [:]
    var pawTimer: Timer?
    var shopTimer:Timer?
    var lastPropPaw = Date.distantPast
    var direction: CGFloat = -1
    var moving = false
    var lastActivity = Date()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = CommandLine.arguments
        let dataDirectory: URL? = {
            if let index = args.firstIndex(of: "--data-directory"), args.count > index + 1 { return URL(fileURLWithPath: args[index + 1], isDirectory: true) }
            return nil
        }()
        store = CompanionStore(directory: dataDirectory)
        store.languageDidChange = { [weak self] in self?.refreshLanguage() }
        store.showHome = { [weak self] in self?.showHome() }
        store.updatePanel = { [weak self] in self?.refreshPanel() }
        store.movePet = { [weak self] id, target in self?.roam(id, toward: target) }
        store.seekAttention = { [weak self] id in self?.approachWindow(id) }
        store.showDesktopToy = { [weak self] in self?.showWand() }
        store.hideDesktopProps = { [weak self] in self?.hideProps() }
        store.showDesktopItem = { [weak self] id in self?.putDesktopItem(id) }
        store.dropShopItem = { [weak self] id,point in self?.dropInventoryItem(id,at:point) }
        store.showDesktopFood = { [weak self] action,id in self?.putDesktopFood(action,catID:id) }
        store.removeDesktopFood = { [weak self] key in
            self?.removeDesktopProp(key)
            self?.desktopMealTargets=[:]
        }
        store.returnDesktopShop = { [weak self] id,point in self?.move(id,to:point,duration:0.8,allowHover:true) }
        shopTimer=Timer.scheduledTimer(withTimeInterval:1.0/60,repeats:true) { [weak self] _ in self?.advanceDesktopShop() }
        pawTimer = Timer.scheduledTimer(withTimeInterval:0.15,repeats:true) { [weak self] _ in self?.checkDesktopPaws() }
        createMenus()
        home = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1030, height: 750), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        home.title = store.t("函吉的小日子")
        home.titlebarAppearsTransparent = true
        home.titleVisibility = .hidden
        home.isReleasedWhenClosed = false
        home.backgroundColor = NSColor(Palette.cream)
        home.minSize = NSSize(width: 940, height: 730)
        home.contentView = NSHostingView(rootView: HomeView(store: store))
        home.center()
        home.delegate = self
        for cat in CatIdentity.all {
            let panel = PetPanel(contentRect: NSRect(x: 0, y: 0, width: 270, height: 235), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
            panel.title=cat.displayName(in:store.language)
            panel.hidesOnDeactivate = false; panel.isReleasedWhenClosed = false
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            panel.contentView = NSHostingView(rootView: FloatingView(store: store, catID: cat.id))
            companions[cat.id] = panel; directions[cat.id] = -1
        }
        restoreCompanionPosition()
        refreshPanel()
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        showHome()
        if args.contains("--smoke-test") { runSmokeTest() }
        if args.contains("--meal-test") { runMealSmokeTest() }
        if args.contains("--interaction-test") {runInteractionSmokeTest()}
        if args.contains("--shop-test") {runShopSmokeTest()}
        if args.contains("--language-test") {runLanguageSmokeTest()}
    }

    func createMenus() {
        let mainMenu = NSMenu()
        let root = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: store.t("關於函吉的小日子"), action: #selector(openHome), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: store.t("結束函吉的小日子"), action: #selector(quitApp), keyEquivalent: "q")
        root.submenu = appMenu
        mainMenu.addItem(root)
        let editItem = NSMenuItem(title: store.t("編輯"), action: nil, keyEquivalent: "")
        let edit = NSMenu(title: store.t("編輯"))
        edit.addItem(withTitle: store.t("復原"), action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: store.t("剪下"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: store.t("拷貝"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: store.t("貼上"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: store.t("全選"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        mainMenu.addItem(editItem)
        NSApp.mainMenu = mainMenu
        if statusItem == nil {statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)}
        statusItem.button?.image = NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: store.t("函吉的小日子"))
        let menu = NSMenu()
        menu.addItem(withTitle: store.t("回到函吉的小家"), action: #selector(openHome), keyEquivalent: "")
        menu.addItem(withTitle: store.t("顯示／隱藏桌面函吉"), action: #selector(toggleCompanion), keyEquivalent: "")
        menu.addItem(withTitle: store.t("把函吉帶回畫面內"), action: #selector(resetPosition), keyEquivalent: "")
        menu.addItem(withTitle: store.t("收回所有道具"), action: #selector(recallProps), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: store.t("結束函吉的小日子"), action: #selector(quitApp), keyEquivalent: "q")
        menu.items.forEach { $0.target = self }
        statusItem.menu = menu
        appMenu.items.forEach { $0.target = self }
    }

    func showHome() {
        NSApp.activate(ignoringOtherApps: true)
        home.makeKeyAndOrderFront(nil)
    }
    @objc func openHome() { showHome() }
    @objc func toggleCompanion() { store.preferences.showCompanion.toggle(); store.changed() }
    @objc func quitApp() { store.save(); NSApp.terminate(nil) }
    @objc func hideProps() {
        for key in Array(desktopToolTargets.keys) {stopDesktopChase(key)}
        desktopToyActiveUntil=[:];desktopFurnitureTargets=[:];desktopMealTargets=[:]
        for timer in propTimers.values {timer.invalidate()};propTimers=[:]
        for panel in propPanels.values {panel.orderOut(nil)};propPanels=[:]
        wandPanel?.orderOut(nil);wandPanel=nil
    }
    @objc func recallProps() {store.recallProps()}
    @objc func resetPosition() {
        store.preferences.catPositions = [:]; store.preferences.showCompanion = true
        restoreCompanionPosition(); store.changed()
    }
    @objc func screensChanged() { restoreCompanionPosition() }
    func refreshPanel() {
        for (id, panel) in companions {
            panel.level = store.preferences.alwaysOnTop ? .floating : .normal
            if store.preferences.showCompanion && store.preferences.summonedCats.contains(id) { panel.orderFrontRegardless() }
            else { panel.orderOut(nil); movementTimers[id]?.invalidate(); movementTimers[id] = nil; store.runtimes[id]?.walkingRow = nil }
        }
        separateVisibleCats()
    }
    func restoreCompanionPosition() {
        guard let fallback = NSScreen.main?.visibleFrame else { return }
        for (index, cat) in CatIdentity.all.enumerated() {
            guard let panel = companions[cat.id] else { continue }
            movementTimers[cat.id]?.invalidate(); movementTimers[cat.id] = nil
            let step = min(215, max(130, (fallback.width - 290) / 4))
            var point = NSPoint(x: fallback.maxX - 280 - CGFloat(index) * step, y: fallback.minY + 12)
            if let saved = store.preferences.catPositions[cat.id], saved.count == 2 {
                let rect = NSRect(x: saved[0], y: saved[1], width: 270, height: 235)
                if let screen = NSScreen.screens.first(where: { $0.visibleFrame.intersects(rect.insetBy(dx: 70, dy: 50)) }) {
                    point = constrained(rect.origin, panel: panel, bounds: screen.visibleFrame)
                }
            }
            panel.setFrameOrigin(point)
        }
    }
    func constrained(_ point: NSPoint, panel: NSWindow, bounds: NSRect) -> NSPoint {
        if companions.values.contains(where:{$0 === panel}) {
            // Transparent margins around a pet must not block its mouth at screen edges.
            let offset=CatCollision.desktopOffset,size=CatCollision.desktopSize
            return NSPoint(x:min(max(point.x,bounds.minX-offset.x),bounds.maxX-offset.x-size),y:min(max(point.y,bounds.minY-offset.y),bounds.maxY-offset.y-size))
        }
        return NSPoint(x: min(max(point.x, bounds.minX), bounds.maxX - panel.frame.width), y: min(max(point.y, bounds.minY), bounds.maxY - panel.frame.height))
    }
    func roam(_ id: String, toward target: String?) {
        guard let panel = companions[id], panel.isVisible, movementTimers[id] == nil, !store.hoveredPets.contains(id), let screen = panel.screen else { return }
        var direction = directions[id] ?? -1
        let bounds = screen.visibleFrame
        if panel.frame.minX + direction * 100 < bounds.minX || panel.frame.maxX + direction * 100 > bounds.maxX { direction *= -1 }
        directions[id] = direction
        var point = NSPoint(x: panel.frame.minX + direction * 85, y: panel.frame.minY)
        if let target, let other = companions[target], other.isVisible {
            point = NSPoint(x: other.frame.minX + (panel.frame.minX < other.frame.minX ? -150 : 150), y: other.frame.minY)
        }
        move(id, to: constrained(point, panel: panel, bounds: bounds), duration: 3.5)
    }
    func move(_ id: String, to end: NSPoint, duration: Double,allowHover:Bool=false) {
        guard let panel = companions[id], panel.isVisible else { return }
        movementTimers[id]?.invalidate()
        guard !store.preferences.reducedMotion else {return}
        let start=panel.frame.origin, began=Date()
        let feedingKey=store.meal(id,desktop:true)?.propKey
        let speed=min(150,max(28,hypot(end.x-start.x,end.y-start.y)/max(0.2,duration)))
        let timer=Timer(timeInterval:1.0/60,repeats:true) { [weak self,weak panel] timer in
            guard let self,let panel else {timer.invalidate();return}
            let usingProp=allowHover || feedingKey != nil || self.store.runtime(id).desktopShop != nil || self.desktopToolTargets.values.contains(id)
            if self.store.draggedCats.contains(id) || (self.store.hoveredPets.contains(id) && !usingProp) || !panel.isVisible {timer.invalidate();self.movementTimers[id]=nil;self.store.runtimes[id]?.walkingRow=nil;return}
            if self.store.runtime(id).desktopPaw.frame(at:Date()) != nil {self.store.runtimes[id]?.walkingRow=nil;return}
            if let feedingKey,self.store.meal(id,desktop:true)?.propKey != feedingKey {timer.invalidate();self.movementTimers[id]=nil;self.store.runtimes[id]?.walkingRow=nil;return}
            let previous=panel.frame.origin
            let next=self.navigationStep(id,toward:end,speed:speed)
            panel.setFrameOrigin(next)
            let moved=hypot(next.x-previous.x,next.y-previous.y)>0.1
            self.store.runtimes[id]?.walkingRow=moved ? (next.x>=previous.x ? 1:2):nil
            if moved {self.store.runtimes[id]?.facingLeft=next.x<previous.x}
            if hypot(next.x-end.x,next.y-end.y)<2 || Date().timeIntervalSince(began)>max(5,duration*3) {
                timer.invalidate();self.movementTimers[id]=nil;self.store.runtimes[id]?.walkingRow=nil
                self.store.preferences.catPositions[id]=[next.x,next.y];self.store.save()
            }
        }
        movementTimers[id]=timer;RunLoop.main.add(timer,forMode:.common)
    }
    func activeWindowBounds() -> NSRect? {
        guard let front = NSWorkspace.shared.frontmostApplication,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]],
              let main = NSScreen.screens.first else { return nil }
        for window in windows {
            guard let pid = window[kCGWindowOwnerPID as String] as? Int, pid == Int(front.processIdentifier),
                  let layer = window[kCGWindowLayer as String] as? Int, layer == 0,
                  let dictionary = window[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: dictionary as CFDictionary), rect.width > 180, rect.height > 150 else { continue }
            return NSRect(x: rect.minX, y: main.frame.maxY - rect.maxY, width: rect.width, height: rect.height)
        }
        return nil
    }
    func approachWindow(_ id: String) {
        guard let panel = companions[id], panel.isVisible, let rect = activeWindowBounds() else { return }
        let screen = NSScreen.screens.first { $0.visibleFrame.intersects(rect) } ?? panel.screen
        guard let bounds = screen?.visibleFrame else { return }
        let left = panel.frame.midX < rect.midX
        // Place the cat's body beside an edge; no screenshot, title or content is read.
        let point = NSPoint(x: left ? rect.minX - 190 : rect.maxX - 80, y: rect.minY + min(80, rect.height * 0.16))
        store.runtimes[id]?.facingLeft = !left
        let homePosition = panel.frame.origin
        let requestedAt = Date()
        move(id, to: constrained(point, panel: panel, bounds: bounds), duration: 4)
        DispatchQueue.main.asyncAfter(deadline: .now() + 24) { [weak self] in
            guard let self, self.store.lastHumanInteraction <= requestedAt else { return }
            if !self.store.hoveredPets.contains(id) { self.move(id, to: self.constrained(homePosition, panel: panel, bounds: bounds), duration: 4) }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { showHome(); return true }
    func applicationWillTerminate(_ notification: Notification) { store.save() }

    func smokeCheck(_ condition: @autoclosure () -> Bool, _ message: String = "", line: Int = #line) {
        if !condition() { fputs("FAIL smoke line \(line): \(message)\n", stderr); exit(2) }
    }
    func runSmokeTest() {
        // This mode is only used by build verification with an isolated data directory.
        guard CommandLine.arguments.contains("--data-directory") else { fatalError("Smoke tests require isolated storage") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [self] in
            smokeCheck(SpriteAtlas.shared.sheets.count == 4)
            smokeCheck(SpriteAtlas.shared.sheets.values.allSatisfy { $0.count == 6 && $0.allSatisfy { $0.count == 8 } }, "All cats need 48 animation frames")
            smokeCheck(PawAtlas.shared.frames.count == 4 && PawAtlas.shared.frames.values.allSatisfy{$0.count == 8},"Each cat must have 8 distinct reaching-paw frames")
            smokeCheck(PropAtlas.shared.images.count == 12,"All textured props must load")
            smokeCheck(Bundle.main.url(forResource:"meow-soft",withExtension:"wav",subdirectory:"Sounds") != nil)
            store.care(.kibble)
            store.care(.water)
            store.claimGift()
            let item = ShopItem.catalog[0]
            store.buy(item)
            store.use(item)
            store.save()
            let reloaded = CompanionStore(directory: store.directory)
            smokeCheck(reloaded.progress.owned.contains("ball"))
            smokeCheck(reloaded.progress.coins == store.progress.coins)
            store.summonAll()
            smokeCheck(home.isVisible && companions.values.allSatisfy { $0.isVisible })
            smokeCheck(SpriteAtlas.shared.sheets.count >= 4)
            smokeCheck(activeWindowBounds() != nil, "Active window geometry must be available")
            let fresh = CompanionStore(directory: store.directory.appendingPathComponent("second-user-test"))
            smokeCheck(fresh.progress.coins == 60 && fresh.progress.owned.isEmpty, "Separate accounts must not share saves")
            store.preferences.autonomous = true
            store.catNeeds["olen"]?.hydration = 20
            store.liveDay("olen", at: Date())
            smokeCheck(store.runtime("olen").action == .water)
            // Socializing requires an available neighboring pair, not cats still feeding.
            store.care(.cuddle,catID:"hanji");store.care(.cuddle,catID:"ganma")
            store.socialize(at: Date())
            smokeCheck(store.runtimes.values.contains { $0.socialPartner != nil })
            store.requestAttention("hanji", at: Date())
            smokeCheck(store.runtime("hanji").isSeekingAttention)
            store.recallProps();store.resizeRoom(CGSize(width:500,height:290))
            store.selectedCatID = "ganma"
            store.putToolAway()
            store.pickTool(.wand)
            store.feather.point=CGPoint(x:495,y:195);store.feather.velocity = .zero
            store.moveTool(to: CGPoint(x:495,y:141), size: CGSize(width: 500, height: 290))
            let offset = store.runtime("tudou").roomOffset
            for _ in 0..<12 { store.followToy() }
            smokeCheck(store.runtime("tudou").roomOffset != offset && store.roomToyTargets["wand"] == "tudou", "Wand movement must move the nearby cat even when another card is selected")
            store.startDesktopWand("ganma")
            smokeCheck(wandPanel?.isVisible == true, "Desktop wand must appear")
            chaseWand(NSPoint(x: 600, y: 250))
            smokeCheck(reloaded.catNeeds.count == 4)
            let ids=CatIdentity.all.map(\.id)
            let sameOrigin=companions["hanji"]!.frame.origin
            for panel in companions.values {panel.setFrameOrigin(sameOrigin)}
            separateVisibleCats()
            for a in 0..<ids.count { for b in (a+1)..<ids.count {
                smokeCheck(!CatCollision.body(at:companions[ids[a]]!.frame.origin).insetBy(dx:0.1,dy:0.1).intersects(CatCollision.body(at:companions[ids[b]]!.frame.origin)),"Live desktop cats must be separated")
            }}
            let blocked=companions["olen"]!.frame.origin
            for _ in 0..<600 {
                for id in ["hanji","ganma","tudou"] {
                    let next=navigationStep(id,toward:blocked,speed:130)
                    smokeCheck(CatCollision.clear(next,obstacles:otherCatBodies(id)),"Moving cats cannot overlap even when chasing one target")
                    companions[id]?.setFrameOrigin(next)
                }
            }
            store.placeProp("furniture:box",at:CGPoint(x:250,y:225));store.save()
            let propReload=CompanionStore(directory:store.directory)
            smokeCheck(propReload.preferences.roomPropPositions["furniture:box"] == [250,225],"Furniture drag position must persist")
            let pawTime=Date()
            for cat in CatIdentity.all {
                store.runtimes[cat.id]?.roomPaw=PawStrike();store.runtimes[cat.id]?.desktopPaw=PawStrike()
                smokeCheck(!store.tryPaw(cat.id,desktop:false,delta:CGPoint(x:40,y:0),at:pawTime))
                smokeCheck(store.tryPaw(cat.id,desktop:false,delta:CGPoint(x:40,y:0),at:pawTime.addingTimeInterval(0.35)),"Room feather contact must match the paw animation")
                smokeCheck(!store.tryPaw(cat.id,desktop:true,delta:CGPoint(x:-50,y:0),at:pawTime))
                smokeCheck(store.tryPaw(cat.id,desktop:true,delta:CGPoint(x:-50,y:0),at:pawTime.addingTimeInterval(0.35)),"Desktop feather contact must match the paw animation")
            }
            print("PASS: core animation atlases, 12 textured props, meow audio, four live companion windows, care, gift, purchase, use, isolated disk persistence, separate user storage, autonomous drinking, social behavior, active-window approach, pointer chasing, desktop wand")
            NSApp.terminate(nil)
        }
    }
}

@main
struct HanjiApplication {
    static func main() {
        if CommandLine.arguments.contains("--self-test") { runCoreTests(); runGameTests(); runFamilyTests(); runPhysicsTests(); runCollisionTests(); runPawTests(); runMealTests(); runLocalizationTests(); return }
        if CommandLine.arguments.contains("--quit-running-instances") {
            let running=NSRunningApplication.runningApplications(withBundleIdentifier:"family.hanji.companion").filter {$0.processIdentifier != ProcessInfo.processInfo.processIdentifier}
            for app in running {_=app.terminate()}
            let deadline=Date().addingTimeInterval(5)
            while Date()<deadline && running.contains(where:{!$0.isTerminated}) {RunLoop.current.run(until:Date().addingTimeInterval(0.1))}
            if running.contains(where:{!$0.isTerminated}) {fputs("Existing instance did not quit.\n",stderr);exit(2)}
            print("Closed existing instances after normal save.");return
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
