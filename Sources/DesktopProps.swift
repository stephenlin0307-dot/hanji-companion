import AppKit

final class DesktopPropView: NSView {
    let prop: PropID
    var onDrag: (() -> Void)?
    var onMove: (() -> Void)?
    var onDrop: ((NSPoint) -> Void)?
    var onClose: (() -> Void)?
    private var offset = NSPoint.zero
    private var hovered = false
    var dragging=false
    var drinking=false
    var held=false
    var wobble:Double=0
    init(prop: PropID, frame: NSRect) { self.prop=prop;super.init(frame:frame);toolTip="拖曳擺放，按右鍵收起" }
    required init?(coder:NSCoder) { fatalError() }
    override func draw(_ dirtyRect:NSRect) {
        guard !held else {return}
        NSGraphicsContext.saveGraphicsState();defer {NSGraphicsContext.restoreGraphicsState()}
        if wobble != 0 {let transform=NSAffineTransform();transform.translateX(by:bounds.midX,yBy:4);transform.rotate(byDegrees:CGFloat(wobble));transform.translateX(by:-bounds.midX,yBy:-4);transform.concat()}
        guard let image=PropAtlas.shared.image(prop) else {return}
        let available=bounds.insetBy(dx:4,dy:4),scale=min(available.width/image.size.width,available.height/image.size.height)
        let size=NSSize(width:image.size.width*scale,height:image.size.height*scale)
        image.draw(in:NSRect(x:(bounds.width-size.width)/2,y:(bounds.height-size.height)/2,width:size.width,height:size.height))
        if drinking && prop == .water {
            let phase=Date().timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:0.8)/0.8
            NSColor.white.withAlphaComponent(0.32*(1-phase)).setStroke()
            let w=bounds.width*(0.18+phase*0.34),h=bounds.height*(0.07+phase*0.11)
            let ripple=NSBezierPath(ovalIn:NSRect(x:bounds.midX-w/2,y:bounds.midY+bounds.height*0.12-h/2,width:w,height:h));ripple.lineWidth=0.8;ripple.stroke()
        }
    }
    override func mouseDown(with event:NSEvent) {
        dragging=true;onDrag?();let mouse=NSEvent.mouseLocation;offset=NSPoint(x:mouse.x-(window?.frame.minX ?? 0),y:mouse.y-(window?.frame.minY ?? 0))
    }
    override func mouseDragged(with event:NSEvent) {
        let mouse=NSEvent.mouseLocation
        if let window,let screen=NSScreen.screens.first(where:{$0.frame.contains(mouse)}) ?? window.screen {
            let bounds=screen.visibleFrame
            window.setFrameOrigin(NSPoint(x:min(bounds.maxX-window.frame.width,max(bounds.minX,mouse.x-offset.x)),y:min(bounds.maxY-window.frame.height,max(bounds.minY,mouse.y-offset.y))))
            onMove?()
        }
    }
    override func mouseUp(with event:NSEvent) { dragging=false;if let p=window?.frame.origin { onDrop?(p) } }
    override func rightMouseDown(with event:NSEvent) { onClose?() }
}

extension AppDelegate {
    func removeDesktopProp(_ key:String) {
        for cat in CatIdentity.all where store.runtime(cat.id).desktopShop?.key == key {store.clearShop(cat.id)}
        stopDesktopChase(key);desktopToyActiveUntil[key]=nil;desktopFurnitureTargets[key]=nil
        propTimers.removeValue(forKey:key)?.invalidate()
        propPanels.removeValue(forKey:key)?.orderOut(nil)
    }
    func putDesktopFood(_ action:CareAction,catID:String) {
        guard [.toast,.kibble,.water].contains(action),let prop=PropID.care(action),let pet=companions[catID],pet.isVisible else { return }
        let key=catID+":"+action.rawValue
        putDesktopProp(prop,key:key,near:pet.frame)
        advanceDesktopMeals()
    }
    func putDesktopItem(_ itemID:String) {
        guard let prop=PropID(rawValue:itemID),store.progress.owned.contains(itemID) else { return }
        putDesktopProp(prop,key:"item:"+itemID,near:companions[store.selectedCatID]?.frame)
        reactToDesktopProp("item:"+itemID)
    }
    func putDesktopProp(_ prop:PropID,key:String,near pet:NSRect?) {
        if let existing=propPanels[key] { existing.orderFrontRegardless();return }
        let size=max(34,prop.roomSize*1.28)
        let panel=PetPanel(contentRect:NSRect(x:0,y:0,width:size,height:size),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isOpaque=false;panel.backgroundColor = .clear;panel.hasShadow=false;panel.level = .floating;panel.hidesOnDeactivate=false;panel.isReleasedWhenClosed=false
        panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary]
        let view=DesktopPropView(prop:prop,frame:NSRect(x:0,y:0,width:size,height:size))
        view.toolTip=store.t("拖曳擺放，按右鍵收起")
        view.onDrag={ [weak self] in self?.propTimers[key]?.invalidate();self?.propTimers[key]=nil;self?.store.interact() }
        view.onMove={ [weak self] in self?.reactToDesktopProp(key) }
        view.onDrop={ [weak self] point in
            guard let self else { return };self.store.preferences.desktopPropPositions[key]=[point.x,point.y]
            self.reactToDesktopProp(key);self.store.save()
            if prop == .ball { self.animateDesktopToy(key,velocity:CGVector(dx:0,dy:0)) }
        }
        view.onClose={ [weak self] in self?.removeDesktopProp(key) }
        panel.contentView=view
        let fallback=NSScreen.main?.visibleFrame ?? NSRect(x:0,y:0,width:1000,height:700)
        var point=NSPoint(x:(pet?.midX ?? fallback.midX)+45,y:(pet?.minY ?? fallback.minY)+37)
        if [.toast,.kibble,.water].contains(prop),let pet {point=CGPoint(x:pet.minX+CatCollision.desktopOffset.x+MealGeometry.mouthX*150-size/2,y:pet.minY+CatCollision.desktopOffset.y+(1-MealGeometry.mouthY)*150-size*0.62)}
        if let saved=store.preferences.desktopPropPositions[key],saved.count == 2 { point=NSPoint(x:saved[0],y:saved[1]) }
        panel.setFrameOrigin(constrained(point,panel:panel,bounds:pet.flatMap { rect in NSScreen.screens.first{$0.visibleFrame.intersects(rect)}?.visibleFrame } ?? fallback))
        propPanels[key]=panel;panel.orderFrontRegardless()
    }
    func animateDesktopToy(_ key:String,velocity initial:CGVector) {
        guard let panel=propPanels[key],let screen=panel.screen else { return }
        propTimers[key]?.invalidate()
        var velocity=initial
        let recipient=desktopToolTargets[key].flatMap {companions[$0]}
        let ground=max(screen.visibleFrame.minY,recipient.map {$0.frame.minY+CatCollision.desktopOffset.y-panel.frame.height/2} ?? (screen.visibleFrame.minY+35))
        let timer=Timer(timeInterval:1.0/60,repeats:true) { [weak self,weak panel] timer in
            guard let self,let panel,panel.isVisible else {timer.invalidate();return}
            let dt=1.0/60;velocity.dy -= 720*dt
            var p=panel.frame.origin;p.x += velocity.dx*dt;p.y += velocity.dy*dt
            if p.y < ground {p.y=ground;velocity.dy=abs(velocity.dy)<28 ? 0:abs(velocity.dy)*0.55;velocity.dx *= 0.95}
            if p.x < screen.visibleFrame.minX {p.x=screen.visibleFrame.minX;velocity.dx=abs(velocity.dx)*0.65}
            if p.x > screen.visibleFrame.maxX-panel.frame.width {p.x=screen.visibleFrame.maxX-panel.frame.width;velocity.dx = -abs(velocity.dx)*0.65}
            panel.setFrameOrigin(p)
            if abs(velocity.dx)<1 && abs(velocity.dy)<1 && p.y == ground {timer.invalidate();self.propTimers[key]=nil;self.store.preferences.desktopPropPositions[key]=[p.x,p.y];self.store.save()}
        }
        propTimers[key]=timer;RunLoop.main.add(timer,forMode:.common)
    }
    func checkDesktopPaws() {
        advanceDesktopMeals()
        for key in propPanels.keys.sorted() where key.hasSuffix(":ball") {
            guard let toy=propPanels[key],let view=toy.contentView as? DesktopPropView else {continue}
            guard view.dragging || propTimers[key] != nil || (desktopToyActiveUntil[key] ?? .distantPast)>Date() else {stopDesktopChase(key);continue}
            if chaseDesktopToy(key,point:CGPoint(x:toy.frame.midX,y:toy.frame.midY)) && !view.dragging,
               let id=desktopToolTargets[key],let cat=companions[id] {
                lastPropPaw=Date();animateDesktopToy(key,velocity:CGVector(dx:cat.frame.midX<toy.frame.midX ? 230:-230,dy:165))
            }
        }
    }
}
