import AppKit
import SwiftUI
import ImageIO

struct ShopActivity {
    let key:String
    let prop:PropID
    var beganAt:Date?
    var origin=CGPoint.zero
    var landing=CGPoint.zero
    var center=CGPoint.zero
    var propCenter=CGPoint.zero
    var propSize:CGFloat=100
    var facingLeft=false
    var reducedMotion=false
    var duration:Double {prop == .bed ? 14:prop == .castle ? 10:9}
    var hops:Bool {!reducedMotion && [.castle,.bed,.box].contains(prop)}
    func elapsed(_ now:Date)->Double {max(0,now.timeIntervalSince(beganAt ?? now))}
    func peek(_ now:Date)->Double {
        let cycle=elapsed(now).truncatingRemainder(dividingBy:3.6)
        if cycle<0.7 || cycle>2.9 {return 0}
        if cycle<1.2 {return (cycle-0.7)/0.5}
        if cycle>2.4 {return (2.9-cycle)/0.5}
        return 1
    }
    func jumping(_ now:Date)->Bool {beganAt != nil && hops && (elapsed(now)<0.9 || elapsed(now)>duration-0.9)}
    func destination(at now:Date,desktop:Bool)->CGPoint {
        let time=elapsed(now),returning=time>duration-0.9
        guard hops else {return landing}
        let t=min(1,max(0,returning ? (time-duration+0.9)/0.9:time/0.9))
        let from=returning ? landing:origin,to=returning ? origin:landing
        let lift=sin(t * .pi)*(prop == .castle ? 45.0:25.0)*(desktop ? 1:-1)
        return CGPoint(x:from.x+(to.x-from.x)*t,y:from.y+(to.y-from.y)*t+lift)
    }
}

final class ShopAtlas {
    static let shared=ShopAtlas()
    var frames:[String:[String:[NSImage]]]=[:]
    init() {
        for name in ["jump","hug","nibble","push"] {
            guard let url=Bundle.main.url(forResource:"shop-"+name,withExtension:"png"),let source=CGImageSourceCreateWithURL(url as CFURL,nil),let atlas=CGImageSourceCreateImageAtIndex(source,0,nil) else {continue}
            let w=Double(atlas.width)/8,h=Double(atlas.height)/4
            var cats:[String:[NSImage]]=[:]
            for (row,cat) in CatIdentity.all.enumerated() {
                cats[cat.id]=(0..<8).compactMap {col in
                    let x=floor(Double(col)*w),y=floor(Double(row)*h)
                    guard let cell=atlas.cropping(to:CGRect(x:x,y:y,width:floor(Double(col+1)*w)-x,height:floor(Double(row+1)*h)-y)) else {return nil}
                    return SpriteFrame.prepared(cell,grounded:true)
                }
            }
            frames[name]=cats
        }
    }
    func image(_ cat:String,pose:String,index:Int)->NSImage? {frames[pose]?[cat]?[min(7,max(0,index))]}
}

enum ShopGeometry {
    // Coordinates here use a top-left origin; desktop callers convert to bottom-left.
    static func center(prop:PropID,at point:CGPoint,size:CGFloat,catSize:CGFloat,facingLeft:Bool)->CGPoint {
        switch prop {
        case .castle:return CGPoint(x:point.x+size*0.08,y:point.y-size*0.36-catSize*0.5)
        case .bed:return CGPoint(x:point.x,y:point.y+size*0.18-catSize*0.5)
        case .box:return CGPoint(x:point.x,y:point.y-12)
        case .plant:return CGPoint(x:point.x+(facingLeft ? 1:-1)*(size*0.18+catSize*0.30),y:point.y-size*0.30+catSize*0.13)
        case .fish:return CGPoint(x:point.x-catSize*0.06,y:point.y-catSize*0.12)
        default:return point
        }
    }
}

extension CompanionStore {
    func shop(_ id:String,desktop:Bool)->ShopActivity? {desktop ? runtime(id).desktopShop:runtime(id).roomShop}
    func clearShop(_ id:String) {
        let active=runtime(id).roomShop != nil || runtime(id).desktopShop != nil
        if let activity=runtime(id).desktopShop,activity.beganAt != nil,activity.hops {returnDesktopShop?(id,activity.origin)}
        runtimes[id]?.roomShop=nil;runtimes[id]?.desktopShop=nil
        if active {runtimes[id]?.action=nil;roomTargets[id]=nil;runtimes[id]?.roomWalkingRow=nil}
    }
    func beginShop(_ key:String,prop:PropID,catID id:String,desktop:Bool) {
        guard [.castle,.bed,.box,.plant,.fish].contains(prop) else {return}
        if shop(id,desktop:desktop)?.key == key {return}
        for cat in CatIdentity.all where [runtime(cat.id).roomShop?.key,runtime(cat.id).desktopShop?.key].contains(key) {clearShop(cat.id)}
        clearShop(id);endMeal(for:id)
        var activity=ShopActivity(key:key,prop:prop);activity.reducedMotion=preferences.reducedMotion
        if desktop {runtimes[id]?.desktopShop=activity} else {runtimes[id]?.roomShop=activity}
        runtimes[id]?.action = prop == .bed ? .rest:.wand
        runtimes[id]?.roomPaw=PawStrike();runtimes[id]?.desktopPaw=PawStrike()
        runtimes[id]?.socialPartner=nil;runtimes[id]?.actionUntil=Date().addingTimeInterval(40)
        runtimes[id]?.nextDecision=Date().addingTimeInterval(50)
    }
    func roomItemPoint(_ key:String)->CGPoint? {
        if key.hasPrefix("toy:") {return toyBodies[String(key.dropFirst(4))]?.position}
        guard preferences.placedFurniture.contains(String(key.dropFirst(10))) else {return nil}
        return propPosition(key,default:CGPoint(x:toolRoomSize.width*0.86,y:221))
    }
    func advanceRoomShop(at now:Date=Date()) {
        for cat in CatIdentity.all {
            let id=cat.id
            guard var activity=runtime(id).roomShop else {continue}
            guard let point=roomItemPoint(activity.key) else {clearShop(id);continue}
            let dragging=draggingShopProps.contains(activity.key) || (activity.prop == .fish && toyBodies["fish"]?.dragging == true)
            if dragging {runtimes[id]?.actionUntil=now.addingTimeInterval(40)}
            if hypot(point.x-activity.propCenter.x,point.y-activity.propCenter.y)>3 || dragging {activity.beganAt=nil}
            activity.propCenter=point;activity.propSize=activity.prop.roomSize
            if activity.beganAt == nil {
                activity.facingLeft=point.x<roomX(id)
                activity.landing=ShopGeometry.center(prop:activity.prop,at:point,size:activity.propSize,catSize:115,facingLeft:activity.facingLeft)
                let target=activity.hops ? CGPoint(x:activity.landing.x,y:202):activity.landing
                roomTargets[id]=target.x
                runtimes[id]?.roomY += max(-2,min(2,target.y-runtime(id).roomY))
                if !dragging && hypot(roomX(id)-target.x,runtime(id).roomY-target.y)<5 {
                    activity.origin=CGPoint(x:roomX(id),y:runtime(id).roomY);activity.beganAt=now
                    runtimes[id]?.actionUntil=now.addingTimeInterval(activity.duration+1)
                }
            }
            if activity.beganAt != nil {
                roomTargets[id]=nil;runtimes[id]?.roomWalkingRow=nil
                let target=activity.destination(at:now,desktop:false)
                let index=CatIdentity.all.firstIndex(where:{$0.id==id})!
                let left=index==0 ? 57.5:roomX(CatIdentity.all[index-1].id)+115
                let right=index==3 ? toolRoomSize.width-57.5:roomX(CatIdentity.all[index+1].id)-115
                let x=min(right,max(left,target.x))
                runtimes[id]?.roomOffset += x-roomX(id);runtimes[id]?.roomY=max(57.5,target.y)
                if activity.elapsed(now)>=activity.duration {runtimes[id]?.roomShop=nil;runtimes[id]?.action=nil;continue}
            }
            activity.center=CGPoint(x:roomX(id),y:runtime(id).roomY);runtimes[id]?.roomShop=activity
        }
    }
    func isHugged(_ key:String,desktop:Bool=false)->Bool {
        CatIdentity.all.contains {if let a=shop($0.id,desktop:desktop) {return a.key==key && a.prop == .fish && a.beganAt != nil};return false}
    }
    func shopWiggle(_ key:String,desktop:Bool=false)->Double {
        guard let a=CatIdentity.all.compactMap({shop($0.id,desktop:desktop)}).first(where:{$0.key==key && $0.prop == .plant && $0.beganAt != nil}) else {return 0}
        return sin(a.elapsed(Date())*16)*1.3
    }
}

extension AppDelegate {
    func advanceDesktopShop(at now:Date=Date()) {
        for (key,panel) in propPanels {
            if let view=panel.contentView as? DesktopPropView {view.held=store.isHugged(key,desktop:true);view.wobble=store.shopWiggle(key,desktop:true);view.needsDisplay=true}
        }
        for cat in CatIdentity.all {
            let id=cat.id
            guard var a=store.runtime(id).desktopShop,let panel=companions[id],panel.isVisible else {continue}
            if store.draggedCats.contains(id) {continue}
            guard let prop=propPanels[a.key],let view=prop.contentView as? DesktopPropView,let screen=panel.screen else {store.clearShop(id);continue}
            let point=CGPoint(x:prop.frame.midX,y:prop.frame.midY)
            if view.dragging || hypot(point.x-a.propCenter.x,point.y-a.propCenter.y)>3 {a.beganAt=nil}
            if view.dragging {store.runtimes[id]?.actionUntil=now.addingTimeInterval(40)}
            a.propCenter=point;a.propSize=prop.frame.width
            if a.beganAt == nil {
                a.facingLeft=point.x<panel.frame.midX
                let center=ShopGeometry.center(prop:a.prop,at:CGPoint(x:point.x,y:-point.y),size:a.propSize,catSize:150,facingLeft:a.facingLeft)
                a.landing=constrained(CGPoint(x:center.x-135,y:-center.y-138.5),panel:panel,bounds:screen.visibleFrame)
                let target=a.hops ? CGPoint(x:a.landing.x,y:panel.frame.minY):a.landing
                if !view.dragging {
                    panel.setFrameOrigin(navigationStep(id,toward:target,speed:100))
                    store.runtimes[id]?.walkingRow=target.x<panel.frame.minX ? 2:1
                    if hypot(panel.frame.minX-target.x,panel.frame.minY-target.y)<5 {
                        a.origin=panel.frame.origin;a.beganAt=now
                        store.runtimes[id]?.actionUntil=now.addingTimeInterval(a.duration+1)
                    }
                }
            }
            if a.beganAt != nil {
                movementTimers[id]?.invalidate();movementTimers[id]=nil;store.runtimes[id]?.walkingRow=nil
                let target=constrained(a.destination(at:now,desktop:true),panel:panel,bounds:screen.visibleFrame)
                panel.setFrameOrigin(safeCatPosition(id,proposed:target))
                prop.level=panel.level;prop.order(.below,relativeTo:panel.windowNumber)
                if a.elapsed(now)>=a.duration {store.runtimes[id]?.desktopShop=nil;store.runtimes[id]?.action=nil;continue}
            }
            a.center=CGPoint(x:panel.frame.midX,y:panel.frame.minY+138.5);store.runtimes[id]?.desktopShop=a
        }
    }
}

struct ShopCatSprite:View {
    let id:String
    let activity:ShopActivity
    let size:CGFloat
    let now:Date
    let desktop:Bool
    var body:some View {
        let ratio=size/(desktop ? 150:115)
        let elapsed=activity.elapsed(now)
        let jumping=activity.jumping(now)
        let frame=activity.reducedMotion ? 0:jumping ? min(7,Int((elapsed>activity.duration-0.9 ? elapsed-activity.duration+0.9:elapsed)/0.9*8)):Int(elapsed*8)%8
        let pose=jumping ? "jump":activity.prop == .fish ? "hug":activity.prop == .plant ? "nibble":""
        let asleep=activity.prop == .bed && !jumping
        let image=ShopAtlas.shared.image(id,pose:pose,index:frame) ?? SpriteAtlas.shared.frame(catID:id,row:0,time:now.timeIntervalSinceReferenceDate,still:false,asleep:asleep,rubbing:false)
        let box=activity.prop == .box && !jumping
        let peek=activity.reducedMotion ? 1:activity.peek(now)
        ZStack {
            if let image {
                Image(nsImage:image).resizable().interpolation(.high).scaledToFit()
                    .scaleEffect(x:activity.facingLeft && activity.prop != .fish ? -1:1,y:1)
                    .frame(width:size,height:size)
                    .mask(alignment:.top) {Rectangle().frame(width:box ? size*0.67:size,height:box ? size*0.53:size)}
                    .offset(y:box ? (1-peek)*size*0.30:0).opacity(box ? min(1,peek*2):1)
            }
            if activity.prop == .fish && !jumping {
                PropView(id:.fish,size:activity.propSize*ratio).rotationEffect(.degrees(activity.reducedMotion ? 0:sin(elapsed*Double.pi*2)*28))
                    .offset(x:size*0.06,y:size*0.12+(activity.reducedMotion ? 0:sin(elapsed*Double.pi*2)*size*0.04))
            }
            if [.box,.bed].contains(activity.prop) {
                PropView(id:activity.prop,size:activity.propSize*ratio)
                    .mask(alignment:.bottom) {Rectangle().frame(height:activity.propSize*ratio*(activity.prop == .box ? 0.52:0.30))}
                    .offset(x:(activity.propCenter.x-activity.center.x)*ratio,y:(activity.propCenter.y-activity.center.y)*(desktop ? -1:1)*ratio)
            }
        }.frame(width:size,height:size)
    }
}
