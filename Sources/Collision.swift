import AppKit

// Collision uses the entire 150-point sprite square, including tails.
// Swept substeps also prevent a fast mouse drag from tunnelling through another cat.
enum CatCollision {
    static let desktopSize: CGFloat = 150
    static let desktopOffset = CGPoint(x: 60, y: 63.5)
    static let roomGap: CGFloat = 115
    static func body(at origin: CGPoint) -> CGRect {
        CGRect(x: origin.x + desktopOffset.x, y: origin.y + desktopOffset.y, width: desktopSize, height: desktopSize)
    }
    static func clear(_ origin: CGPoint, obstacles: [CGRect]) -> Bool {
        let rect = body(at: origin).insetBy(dx: 0.01, dy: 0.01)
        return !obstacles.contains { $0.intersects(rect) }
    }
    static func sweep(from start: CGPoint, to end: CGPoint, obstacles: [CGRect]) -> CGPoint {
        let dx = end.x-start.x, dy = end.y-start.y
        let steps = max(1, Int(ceil(max(abs(dx),abs(dy))/3)))
        var point = start
        for _ in 0..<steps {
            let diagonal = CGPoint(x:point.x+dx/Double(steps),y:point.y+dy/Double(steps))
            if clear(diagonal,obstacles:obstacles) { point=diagonal;continue }
            let horizontal = CGPoint(x:point.x+dx/Double(steps),y:point.y)
            if clear(horizontal,obstacles:obstacles) { point=horizontal }
            let vertical = CGPoint(x:point.x,y:point.y+dy/Double(steps))
            if clear(vertical,obstacles:obstacles) { point=vertical }
        }
        return point
    }
    static func roomStep(current: CGFloat, target: CGFloat, left: CGFloat, right: CGFloat) -> CGFloat {
        let distance=target-current
        let step=max(-1.8,min(1.8,distance*0.07))
        return min(right,max(left,current+step))
    }
}

extension AppDelegate {
    func otherCatBodies(_ id:String) -> [CGRect] {
        companions.filter { $0.key != id && $0.value.isVisible }.map { CatCollision.body(at:$0.value.frame.origin) }
    }
    func safeCatPosition(_ id:String, proposed:CGPoint) -> CGPoint {
        guard let panel=companions[id] else {return proposed}
        return CatCollision.sweep(from:panel.frame.origin,to:proposed,obstacles:otherCatBodies(id))
    }
    func separateVisibleCats() {
        var occupied:[CGRect]=[]
        for id in CatIdentity.all.map(\.id) {
            guard let panel=companions[id],panel.isVisible,let bounds=panel.screen?.visibleFrame else {continue}
            let origin=panel.frame.origin
            if !CatCollision.clear(origin,obstacles:occupied) {
                var found:CGPoint?
                for ring in 1...30 {
                    for step in 0..<32 {
                        let angle=Double(step)*Double.pi/16
                        let candidate=constrained(CGPoint(x:origin.x+cos(angle)*Double(ring)*18,y:origin.y+sin(angle)*Double(ring)*18),panel:panel,bounds:bounds)
                        if CatCollision.clear(candidate,obstacles:occupied) {found=candidate;break}
                    }
                    if found != nil {break}
                }
                if let found {panel.setFrameOrigin(found)}
            }
            occupied.append(CatCollision.body(at:panel.frame.origin))
        }
    }
    func navigationStep(_ id:String, toward target:CGPoint, speed:Double) -> CGPoint {
        guard let panel=companions[id],let bounds=panel.screen?.visibleFrame else {return target}
        let current=panel.frame.origin
        let dx=target.x-current.x,dy=target.y-current.y,distance=hypot(dx,dy)
        if distance<0.4 {return current}
        let step=min(speed/60,distance)
        let angle=atan2(dy,dx)
        let obstacles=otherCatBodies(id)
        // Try a gentle turn before a sharper one; every candidate is swept, never teleported.
        for turn in [0.0,0.4,-0.4,0.8,-0.8,1.2,-1.2,1.57,-1.57] {
            let desired=constrained(CGPoint(x:current.x+cos(angle+turn)*step,y:current.y+sin(angle+turn)*step),panel:panel,bounds:bounds)
            let safe=CatCollision.sweep(from:current,to:desired,obstacles:obstacles)
            if hypot(safe.x-current.x,safe.y-current.y)>step*0.7 {return safe}
        }
        return current
    }
}

func runCollisionTests() {
    let obstacle=CatCollision.body(at:CGPoint(x:300,y:100))
    let fast=CatCollision.sweep(from:CGPoint(x:0,y:100),to:CGPoint(x:700,y:100),obstacles:[obstacle])
    precondition(fast.x <= 150.01 && CatCollision.clear(fast,obstacles:[obstacle]),"Fast drags cannot pass through a cat")
    let slide=CatCollision.sweep(from:CGPoint(x:150,y:100),to:CGPoint(x:180,y:300),obstacles:[obstacle])
    precondition(slide.y > 290 && CatCollision.clear(slide,obstacles:[obstacle]),"Blocked cats slide around instead of overlapping")
    var positions:[CGFloat]=[70,220,370,520]
    for _ in 0..<2000 {
        for i in positions.indices {
            let left=i == 0 ? 57.5:positions[i-1]+CatCollision.roomGap
            let right=i == 3 ? 592.5:positions[i+1]-CatCollision.roomGap
            positions[i]=CatCollision.roomStep(current:positions[i],target:325,left:left,right:right)
        }
        for i in 1..<4 {precondition(positions[i]-positions[i-1]>=CatCollision.roomGap-0.001)}
    }
    print("PASS: swept drag collision, sliding avoidance, crowded four-cat pursuit and social spacing")
}
