import AppKit
import SwiftUI

func acceptCareDrop(_ providers: [NSItemProvider], store: CompanionStore, catID: String) -> Bool {
    guard let provider = providers.first, provider.canLoadObject(ofClass: NSString.self) else { return false }
    _ = provider.loadObject(ofClass: NSString.self) { value, _ in
        guard let raw = value as? String, raw.hasPrefix("hanji-care:"), let action = CareAction(rawValue: String(raw.dropFirst(11))) else { return }
        DispatchQueue.main.async { store.selectedCatID = catID; store.care(action, catID: catID) }
    }
    return true
}

final class DesktopWandView: NSView {
    var onMove: ((NSPoint) -> Bool)?
    var onClose: (() -> Void)?
    private var dragOffset = NSPoint.zero
    private var physics = FeatherPhysics()
    private var timer: Timer?
    private var frameNumber = 0
    override var isFlipped: Bool { true }
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        physics.anchor=CGPoint(x:65,y:92);physics.point=CGPoint(x:65,y:146)
        toolTip="拖曳木棒，羽毛會自然擺盪；按右鍵收起。"
        let timer=Timer(timeInterval:1.0/60,repeats:true) { [weak self] timer in
            guard let self else {timer.invalidate();return}
            guard self.window?.isVisible == true else {return}
            self.physics.step(dt:1.0/60);self.needsDisplay=true;self.frameNumber += 1
            if self.frameNumber % 8 == 0,let frame=self.window?.frame {
                let world=CGPoint(x:frame.minX+self.physics.point.x,y:frame.maxY-self.physics.point.y)
                if self.onMove?(world) == true {
                    self.physics.nudge(Double.random(in:-180...180))
                }
            }
        }
        self.timer=timer;RunLoop.main.add(timer,forMode:.common)
    }
    required init?(coder:NSCoder) {fatalError()}
    deinit {timer?.invalidate()}
    override func draw(_ dirtyRect:NSRect) {
        NSColor(calibratedWhite:0.3,alpha:0.65).setStroke()
        let cord=NSBezierPath();cord.move(to:physics.anchor)
        cord.curve(to:physics.point,controlPoint1:CGPoint(x:physics.anchor.x,y:physics.anchor.y+22),controlPoint2:CGPoint(x:physics.point.x,y:physics.point.y-15));cord.lineWidth=1.2;cord.stroke()
        PropAtlas.shared.image(.rod)?.draw(in:NSRect(x:58,y:11,width:90,height:90),from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
        PropAtlas.shared.image(.feather)?.draw(in:NSRect(x:physics.point.x-22,y:physics.point.y-7,width:44,height:44),from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
    }
    override func mouseDown(with event:NSEvent) {
        let mouse=NSEvent.mouseLocation
        dragOffset=NSPoint(x:mouse.x-(window?.frame.minX ?? 0),y:mouse.y-(window?.frame.minY ?? 0))
    }
    override func mouseDragged(with event:NSEvent) {
        guard let window else {return}
        let mouse=NSEvent.mouseLocation,old=window.frame.origin
        let proposed=NSPoint(x:mouse.x-dragOffset.x,y:mouse.y-dragOffset.y)
        physics.point.x -= proposed.x-old.x;physics.point.y += proposed.y-old.y
        window.setFrameOrigin(proposed)
        if let app=NSApp.delegate as? AppDelegate {app.store.interact()}
    }
    override func rightMouseDown(with event:NSEvent) {onClose?()}
}

extension AppDelegate {
    func showWand() {
        if let wandPanel {wandPanel.orderFrontRegardless();return}
        let panel=PetPanel(contentRect:NSRect(x:0,y:0,width:180,height:220),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isOpaque=false;panel.backgroundColor = .clear;panel.hasShadow=false;panel.level = .floating
        panel.hidesOnDeactivate=false;panel.isReleasedWhenClosed=false;panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary]
        let view=DesktopWandView(frame:NSRect(x:0,y:0,width:180,height:220))
        view.toolTip=store.t("拖曳木棒，羽毛會自然擺盪；按右鍵收起。")
        view.onMove={ [weak self] point in self?.chaseWand(point) ?? false }
        view.onClose={ [weak self] in self?.stopDesktopChase("wand");self?.wandPanel?.orderOut(nil);self?.wandPanel=nil }
        panel.contentView=view
        let pet=companions[store.selectedCatID]?.frame ?? NSScreen.main!.visibleFrame
        panel.setFrameOrigin(NSPoint(x:pet.midX+50,y:pet.minY+65))
        wandPanel=panel;panel.orderFrontRegardless()
    }
    @discardableResult func chaseWand(_ point:NSPoint) -> Bool {
        chaseDesktopToy("wand",point:point)
    }
}
