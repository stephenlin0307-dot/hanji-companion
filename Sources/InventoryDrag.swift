import AppKit
import SwiftUI

struct InventoryDragSurface:NSViewRepresentable {
    let prop:PropID
    let onTap:()->Void
    let onBegin:()->Void
    let onDrop:(CGPoint)->Void
    func makeNSView(context:Context)->InventoryDragView {
        let view=InventoryDragView();updateNSView(view,context:context);return view
    }
    func updateNSView(_ view:InventoryDragView,context:Context) {
        view.prop=prop;view.onTap=onTap;view.onBegin=onBegin;view.onDrop=onDrop
    }
}

// A native mouse gesture keeps receiving movement and release outside the home
// window. No desktop-wide drop target, clipboard transfer, or permission is needed.
final class InventoryDragView:NSView {
    var prop:PropID = .ball
    var onTap:(()->Void)?
    var onBegin:(()->Void)?
    var onDrop:((CGPoint)->Void)?
    private var start=CGPoint.zero
    private var dragging=false
    private var cancelled=false
    private var preview:NSPanel?
    private var escapeMonitor:Any?
    private var mouseMonitor:Any?
    private var trackingMouse=false
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    override func mouseDown(with event:NSEvent) {
        cleanUp();start=screenPoint(event);dragging=false;cancelled=false
        escapeMonitor=NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak self] event in
            guard event.keyCode == 53 else {return event}
            self?.cancelled=true;self?.cleanUp();return nil
        }
    }
    override func mouseDragged(with event:NSEvent) {
        guard !cancelled else {return}
        let point=screenPoint(event)
        if !dragging {
            guard hypot(point.x-start.x,point.y-start.y)>=5 else {return}
            dragging=true;onBegin?()
            let size=max(34,prop.roomSize*1.28)
            let panel=NSPanel(contentRect:NSRect(x:0,y:0,width:size,height:size),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
            panel.isOpaque=false;panel.backgroundColor = .clear;panel.hasShadow=false
            panel.ignoresMouseEvents=true;panel.level = .popUpMenu;panel.alphaValue=0.85
            panel.isReleasedWhenClosed=false;panel.hidesOnDeactivate=false
            panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary]
            let image=NSImageView(frame:NSRect(x:0,y:0,width:size,height:size))
            image.image=PropAtlas.shared.image(prop);image.imageScaling = .scaleProportionallyUpOrDown
            panel.contentView=image;preview=panel
        }
        if let preview {
            preview.setFrameOrigin(CGPoint(x:point.x-preview.frame.width/2,y:point.y-preview.frame.height/2))
            preview.orderFrontRegardless()
        }
    }
    override func mouseUp(with event:NSEvent) {
        let point=screenPoint(event),wasDragging=dragging,wasCancelled=cancelled
        cleanUp();dragging=false
        guard !wasCancelled else {return}
        if wasDragging {onDrop?(point)}
        else if bounds.contains(convert(event.locationInWindow,from:nil)) {onTap?()}
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            cancelled=true;trackingMouse=false;cleanUp()
            if let mouseMonitor {NSEvent.removeMonitor(mouseMonitor);self.mouseMonitor=nil}
        } else if mouseMonitor == nil {
            // SwiftUI buttons can otherwise claim the gesture before their native
            // overlay. Intercept only this visible card's own mouse sequence.
            mouseMonitor=NSEvent.addLocalMonitorForEvents(matching:[.leftMouseDown,.leftMouseDragged,.leftMouseUp]) { [weak self] event in
                guard let self else {return event}
                if event.type == .leftMouseDown {
                    guard let window=self.window,event.window === window,
                          self.containsCardPoint(event.locationInWindow) else {return event}
                    self.trackingMouse=true;self.mouseDown(with:event);return nil
                }
                guard self.trackingMouse else {return event}
                if event.type == .leftMouseDragged {self.mouseDragged(with:event)}
                else {self.trackingMouse=false;self.mouseUp(with:event)}
                return nil
            }
        }
    }
    private func cleanUp() {
        preview?.orderOut(nil);preview=nil
        if let escapeMonitor {NSEvent.removeMonitor(escapeMonitor);self.escapeMonitor=nil}
    }
    private func screenPoint(_ event:NSEvent)->CGPoint {
        (event.window ?? window)?.convertPoint(toScreen:event.locationInWindow) ?? NSEvent.mouseLocation
    }
    func containsCardPoint(_ windowPoint:CGPoint)->Bool {
        let local=convert(windowPoint,from:nil)
        // visibleRect may extend beyond bounds when an AppKit ancestor does not clip.
        return bounds.contains(local) && visibleRect.contains(local)
    }
    deinit {cleanUp();if let mouseMonitor {NSEvent.removeMonitor(mouseMonitor)}}
}

extension CompanionStore {
    func placeOwnedItem(_ item:ShopItem,at point:CGPoint) {
        guard progress.owned.contains(item.id) else {return}
        putToolAway();interact()
        let key=(item.isFurniture ? "furniture:":"toy:")+item.id
        for cat in CatIdentity.all where runtime(cat.id).roomShop?.key == key {clearShop(cat.id)}
        if item.isFurniture {
            if !preferences.placedFurniture.contains(item.id) {preferences.placedFurniture.append(item.id)}
            placeProp(key,at:point);dropShopProp(key)
        } else {
            placedToy=item.id
            var body=toyBodies[item.id] ?? ToyBody()
            body.position=clampProp(point);body.velocity = .zero;body.dragging=false
            toyBodies[item.id]=body;roomToyActiveUntil[item.id]=Date().addingTimeInterval(20)
            if item.id == "fish",let id=nearbyRoomCat(body.position,radius:145) {beginShop(key,prop:.fish,catID:id,desktop:false)}
        }
        save()
    }
}

extension AppDelegate {
    func dropInventoryItem(_ itemID:String,at point:CGPoint) {
        guard let item=ShopItem.catalog.first(where:{$0.id == itemID}),store.progress.owned.contains(itemID) else {return}
        let overPet=companions.values.contains {$0.isVisible && CatCollision.body(at:$0.frame.origin).contains(point)}
        if home.isVisible && home.frame.contains(point) && !overPet {
            guard store.roomVisibleScreenFrame.contains(point) else {return}
            store.placeOwnedItem(item,at:CGPoint(x:point.x-store.roomScreenFrame.minX,y:store.roomScreenFrame.maxY-point.y))
            return
        }
        guard let screen=NSScreen.screens.first(where:{$0.visibleFrame.contains(point)}),let prop=PropID(rawValue:itemID) else {return}
        let key="item:"+itemID
        store.putToolAway();store.interact()
        for cat in CatIdentity.all where store.runtime(cat.id).desktopShop?.key == key {store.clearShop(cat.id)}
        propTimers.removeValue(forKey:key)?.invalidate();stopDesktopChase(key)
        putDesktopProp(prop,key:key,near:nil)
        guard let panel=propPanels[key],let view=panel.contentView as? DesktopPropView else {return}
        view.held=false;view.dragging=false
        panel.setFrameOrigin(constrained(CGPoint(x:point.x-panel.frame.width/2,y:point.y-panel.frame.height/2),panel:panel,bounds:screen.visibleFrame))
        view.onDrop?(panel.frame.origin)
    }
}
