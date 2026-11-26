import AppKit
import ImageIO

struct PawStrike {
    var startedAt=Date.distantPast
    var facingLeft=false
    var didContact=false
    var low=false
    static let duration=0.8
    mutating func begin(at now:Date,facingLeft:Bool,low:Bool=false) {
        guard now.timeIntervalSince(startedAt)>1.25 else {return}
        startedAt=now;self.facingLeft=facingLeft;self.low=low;didContact=false
    }
    func frame(at now:Date) -> Int? {
        let elapsed=now.timeIntervalSince(startedAt)
        guard elapsed>=0 && elapsed<Self.duration else {return nil}
        return min(7,Int(elapsed*10))
    }
    mutating func contact(at now:Date,reachable:Bool) -> Bool {
        let elapsed=now.timeIntervalSince(startedAt)
        guard !didContact,reachable,elapsed>=0.32,elapsed<0.64 else {return false}
        didContact=true;return true
    }
}

final class PawAtlas {
    static let shared=PawAtlas()
    var frames:[String:[NSImage]]=[:]
    init() {
        guard let url=Bundle.main.url(forResource:"paw-play",withExtension:"png"),let source=CGImageSourceCreateWithURL(url as CFURL,nil),let atlas=CGImageSourceCreateImageAtIndex(source,0,nil) else {return}
        let width=Double(atlas.width)/8,height=Double(atlas.height)/4
        for (row,cat) in CatIdentity.all.enumerated() {
            frames[cat.id]=(0..<8).compactMap { column in
                let x=floor(Double(column)*width),y=floor(Double(row)*height)
                let rect=CGRect(x:x,y:y,width:floor(Double(column+1)*width)-x,height:floor(Double(row+1)*height)-y)
                guard let cell=atlas.cropping(to:rect) else {return nil}
                return SpriteFrame.prepared(cell,grounded:true)
            }
        }
    }
    func image(_ id:String,index:Int) -> NSImage? {
        guard let images=frames[id],images.indices.contains(index) else {return nil};return images[index]
    }
}

extension CompanionStore {
    @discardableResult func tryPaw(_ id:String,desktop:Bool,delta:CGPoint,at now:Date=Date(),low:Bool=false) -> Bool {
        let reachX:CGFloat=desktop ? 80:65,reachY:CGFloat=desktop ? 85:75
        let reachable=abs(delta.x)<reachX && abs(delta.y)<reachY
        var strike=desktop ? runtime(id).desktopPaw:runtime(id).roomPaw
        if reachable {strike.begin(at:now,facingLeft:delta.x<0,low:low)}
        let inFront=strike.facingLeft ? delta.x<=10:delta.x>=(-10)
        let contact=strike.contact(at:now,reachable:reachable && inFront)
        if desktop {runtimes[id]?.desktopPaw=strike}
        else {runtimes[id]?.roomPaw=strike}
        return contact
    }
}

func runPawTests() {
    var paw=PawStrike();let start=Date(timeIntervalSince1970:10000)
    paw.begin(at:start,facingLeft:false)
    precondition(paw.frame(at:start)==0)
    precondition(!paw.contact(at:start.addingTimeInterval(0.2),reachable:true),"No impulse before the front paw reaches the feather")
    precondition(paw.frame(at:start.addingTimeInterval(0.35))==3)
    precondition(paw.contact(at:start.addingTimeInterval(0.35),reachable:true),"Contact occurs during the extended-paw frame")
    precondition(!paw.contact(at:start.addingTimeInterval(0.4),reachable:true),"One impulse per paw strike")
    precondition(paw.frame(at:start.addingTimeInterval(0.81))==nil)
    paw.begin(at:start.addingTimeInterval(1.3),facingLeft:true)
    precondition(paw.facingLeft)
    precondition(!paw.contact(at:start.addingTimeInterval(1.7),reachable:false),"Moving the feather away must produce a missed swipe")
    precondition(!paw.contact(at:start.addingTimeInterval(2.1),reachable:true),"A finished swipe cannot hit later")
    print("PASS: eight-frame paw timing, contact-synchronised impulse, one hit per swipe, left/right reach and missed swipes")
}
