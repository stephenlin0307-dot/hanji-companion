import AppKit
import SwiftUI

struct RoomPointerArea:NSViewRepresentable {
    let onMove:(CGPoint,CGSize)->Void
    let onExit:()->Void
    let onGeometry:(CGRect,CGRect)->Void
    func makeNSView(context:Context)->RoomPointerView {
        let view=RoomPointerView();view.onMove=onMove;view.onExit=onExit;view.onGeometry=onGeometry;return view
    }
    func updateNSView(_ view:RoomPointerView,context:Context) {view.onMove=onMove;view.onExit=onExit;view.onGeometry=onGeometry}
}

final class RoomPointerView:NSView {
    var onMove:((CGPoint,CGSize)->Void)?
    var onExit:(()->Void)?
    var onGeometry:((CGRect,CGRect)->Void)?
    private var tracking:NSTrackingArea?
    private var pointerTimer:Timer?
    private var wasInside=false
    private var previousPoint=CGPoint(x:-1000,y:-1000)
    override init(frame frameRect:NSRect) {
        super.init(frame:frameRect)
        let timer=Timer(timeInterval:1.0/30,repeats:true) { [weak self] timer in
            guard let self else {timer.invalidate();return};self.sampleMouse()
        }
        pointerTimer=timer;RunLoop.main.add(timer,forMode:.common)
    }
    required init?(coder:NSCoder) {fatalError()}
    deinit {pointerTimer?.invalidate()}
    func sampleMouse() {
        guard let window,window.isVisible else {if wasInside {wasInside=false;onExit?()};return}
        onGeometry?(window.convertToScreen(convert(bounds,to:nil)),window.convertToScreen(convert(visibleRect,to:nil)))
        let point=convert(window.convertPoint(fromScreen:NSEvent.mouseLocation),from:nil)
        let inside=bounds.contains(point)
        if inside {
            onMove?(point,bounds.size);previousPoint=point
        } else if wasInside {onExit?()}
        wasInside=inside
    }
    override var isFlipped:Bool {true}
    // Tracking covers the entire scene, including the moving cat images,
    // while clicks and prop dragging continue to the SwiftUI content below.
    override func hitTest(_ point:NSPoint)->NSView? {nil}
    override func viewDidMoveToWindow() {super.viewDidMoveToWindow();window?.acceptsMouseMovedEvents=true;updateTrackingAreas()}
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking {removeTrackingArea(tracking)}
        let area=NSTrackingArea(rect:bounds,options:[.mouseMoved,.mouseEnteredAndExited,.activeAlways,.inVisibleRect,.enabledDuringMouseDrag],owner:self,userInfo:nil)
        addTrackingArea(area);tracking=area
    }
    override func mouseEntered(with event:NSEvent) {mouseMoved(with:event)}
    override func mouseMoved(with event:NSEvent) {onMove?(convert(event.locationInWindow,from:nil),bounds.size)}
    override func mouseExited(with event:NSEvent) {sampleMouse()}
}
