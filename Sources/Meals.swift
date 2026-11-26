import AppKit
import SwiftUI
import ImageIO

enum MealKind:String {
    case eating,drinking
    init?(_ action:CareAction?) {
        switch action {case .toast,.kibble:self = .eating;case .water:self = .drinking;default:return nil}
    }
    var rate:Double {self == .drinking ? 10:6}
    func frame(elapsed:Double,still:Bool=false)->Int {still ? 0:max(0,Int(elapsed*rate))%8}
    func touching(frame:Int)->Bool {self == .drinking ? [2,3,6].contains(frame):[1,2,7].contains(frame)}
    static func isFoodKey(_ key:String)->Bool {
        CatIdentity.all.contains { cat in
            [CareAction.toast,.kibble,.water].contains {key == cat.id+":"+$0.rawValue}
        }
    }
}

struct MealActivity {
    let action:CareAction
    let propKey:String
    var facingLeft:Bool
    var startedAt:Date?
    private(set) var hasStarted=false
    var kind:MealKind {MealKind(action)!}
    // Moving a dish interrupts the mouth cycle immediately. Start again only on arrival.
    @discardableResult mutating func arrive(distance:CGFloat,at now:Date)->Bool {
        if distance>6 {startedAt=nil;return false}
        if distance<=5 && startedAt == nil {startedAt=now;hasStarted=true;return true}
        return false
    }
    func frame(at now:Date,still:Bool=false)->Int? {
        guard let startedAt else {return nil};return kind.frame(elapsed:now.timeIntervalSince(startedAt),still:still)
    }
}

enum MealGeometry {
    static let mouthX:CGFloat=0.84
    static let mouthY:CGFloat=0.91 // Top-origin sprite coordinates, at the low bite/lap.
    static func roomCenter(dish:CGPoint,action:CareAction,facingLeft:Bool,size:CGFloat=115)->CGPoint {
        let propSize=PropID.care(action)?.roomSize ?? 55
        let mouthOffset=(mouthX-0.5)*size*(facingLeft ? -1:1)
        return CGPoint(x:dish.x-mouthOffset,y:dish.y-propSize*0.12-(mouthY-0.5)*size)
    }
    static func desktopOrigin(dishFrame:CGRect,facingLeft:Bool)->CGPoint {
        let muzzle=CGPoint(x:CatCollision.desktopOffset.x+(facingLeft ? 1-mouthX:mouthX)*150,y:CatCollision.desktopOffset.y+(1-mouthY)*150)
        return CGPoint(x:dishFrame.midX-muzzle.x,y:dishFrame.midY+dishFrame.width*0.12-muzzle.y)
    }
}

final class MealAtlas {
    static let shared=MealAtlas()
    var sheets:[MealKind:[String:[NSImage]]]=[:]
    init() {
        for kind in [MealKind.eating,.drinking] {
            guard let url=Bundle.main.url(forResource:"meal-"+kind.rawValue,withExtension:"png"),let source=CGImageSourceCreateWithURL(url as CFURL,nil),let atlas=CGImageSourceCreateImageAtIndex(source,0,nil) else {continue}
            let w=Double(atlas.width)/8,h=Double(atlas.height)/4
            var rows:[String:[NSImage]]=[:]
            for (row,cat) in CatIdentity.all.enumerated() {
                rows[cat.id]=(0..<8).compactMap { col in
                    let x=floor(Double(col)*w),y=floor(Double(row)*h)
                    guard let cell=atlas.cropping(to:CGRect(x:x,y:y,width:floor(Double(col+1)*w)-x,height:floor(Double(row+1)*h)-y)) else {return nil}
                    let bounds=SpriteFrame.mainBounds(cell)
                    guard let crop=cell.cropping(to:bounds) else {return nil}
                    // Keep original registration so a dipping tongue doesn't lift the cat's feet.
                    let size=NSSize(width:cell.width,height:cell.height),image=NSImage(size:NSSize(width:w,height:h))
                    image.lockFocus()
                    NSImage(cgImage:crop,size:bounds.size).draw(in:NSRect(x:bounds.minX,y:size.height-bounds.maxY,width:bounds.width,height:bounds.height))
                    image.unlockFocus();return image
                }
            }
            sheets[kind]=rows
        }
    }
    func image(_ cat:String,kind:MealKind,index:Int)->NSImage? {
        guard let images=sheets[kind]?[cat],images.indices.contains(index) else {return nil};return images[index]
    }
}

extension CompanionStore {
    func endMeal(for id:String,preserving keyToKeep:String?=nil) {
        let meals=[runtime(id).roomMeal,runtime(id).desktopMeal].compactMap {$0}
        guard !meals.isEmpty else {return}
        runtimes[id]?.roomMeal=nil;runtimes[id]?.desktopMeal=nil
        roomTargets[id]=nil;runtimes[id]?.roomWalkingRow=nil
        let usedKeys=Set(meals.filter(\.hasStarted).map(\.propKey)).filter {$0 != keyToKeep}
        for key in usedKeys {
            floorProps[key]=nil
            preferences.visibleMealProps.removeAll {$0 == key}
            removeDesktopFood?(key)
        }
        // Keep placement coordinates, but never restore a consumed serving on relaunch.
        if !usedKeys.isEmpty {save()}
    }
    func moveDish(_ key:String,to point:CGPoint,dragging:Bool=false) {
        let p=clampProp(point);floorProps[key]=p;preferences.roomPropPositions[key]=[p.x,p.y]
        if dragging {draggingDishes.insert(key)}
        let previous=CatIdentity.all.first {meal($0.id,desktop:false)?.propKey == key}?.id
        assignDish(key,to:nearbyRoomCat(p,radius:125,previous:previous),desktop:false)
        interact();updateRoomMeals()
    }
    func dropDish(_ key:String) {draggingDishes.remove(key);updateRoomMeals();save()}
    func beginMeal(_ action:CareAction,for id:String) {
        guard MealKind(action) != nil else {return}
        setFloorProp(action,for:id)
        let key=id+":"+action.rawValue
        for cat in CatIdentity.all where cat.id != id && [runtime(cat.id).roomMeal?.propKey,runtime(cat.id).desktopMeal?.propKey].contains(key) {
            endMeal(for:cat.id,preserving:key);runtimes[cat.id]?.action=nil
        }
        let facingLeft=(floorProps[key]?.x ?? roomX(id))<roomX(id)
        runtimes[id]?.roomMeal=MealActivity(action:action,propKey:key,facingLeft:facingLeft)
        runtimes[id]?.desktopMeal=MealActivity(action:action,propKey:key,facingLeft:false)
        runtimes[id]?.roomPaw=PawStrike();runtimes[id]?.desktopPaw=PawStrike()
        runtimes[id]?.socialPartner=nil
        runtimes[id]?.actionUntil=Date().addingTimeInterval(35)
        runtimes[id]?.nextDecision=Date().addingTimeInterval(45)
        showDesktopFood?(action,id)
        updateRoomMeals()
    }
    func updateRoomMeals(at now:Date=Date()) {
        for id in CatIdentity.all.map(\.id) {
            guard var meal=runtime(id).roomMeal,meal.action == runtime(id).action,let dish=floorProps[meal.propKey] else {
                if runtime(id).roomShop != nil {continue}
                let y=runtime(id).roomY
                if abs(y-202)>0.1 {runtimes[id]?.roomY += max(-1.5,min(1.5,202-y))}
                continue
            }
            if meal.startedAt == nil {meal.facingLeft=dish.x<roomX(id)}
            let desired=MealGeometry.roomCenter(dish:dish,action:meal.action,facingLeft:meal.facingLeft)
            let x=min(toolRoomSize.width-57.5,max(57.5,desired.x))
            roomTargets[id]=x
            let y=min(toolRoomSize.height-57.5,max(57.5,desired.y)),currentY=runtime(id).roomY
            runtimes[id]?.roomY += max(-1.5,min(1.5,y-currentY))
            let distance=hypot(roomX(id)-desired.x,runtime(id).roomY-desired.y)
            let began=meal.arrive(distance:draggingDishes.contains(meal.propKey) ? 1000:distance,at:now)
            if draggingDishes.contains(meal.propKey) {runtimes[id]?.actionUntil=now.addingTimeInterval(35)}
            if began {runtimes[id]?.actionUntil=now.addingTimeInterval(12);runtimes[id]?.nextDecision=now.addingTimeInterval(22)}
            runtimes[id]?.roomMeal=meal
        }
    }
    func meal(_ id:String,desktop:Bool)->MealActivity? {
        let meal=desktop ? runtime(id).desktopMeal:runtime(id).roomMeal
        return meal?.action == runtime(id).action ? meal:nil
    }
    func dishIsDrinking(_ key:String,desktop:Bool=false)->Bool {
        CatIdentity.all.contains { cat in
            guard let meal=meal(cat.id,desktop:desktop) else {return false}
            return meal.propKey == key && meal.kind == .drinking && meal.startedAt != nil
        }
    }
}

extension AppDelegate {
    func advanceDesktopMeals(at now:Date=Date()) {
        for panel in propPanels.values {if let view=panel.contentView as? DesktopPropView {view.drinking=false;view.needsDisplay=true}}
        for id in CatIdentity.all.map(\.id) {
            guard var meal=store.meal(id,desktop:true),let cat=companions[id],cat.isVisible,
                  let dish=propPanels[meal.propKey],dish.isVisible,let view=dish.contentView as? DesktopPropView else {continue}
            if view.dragging {meal.startedAt=nil;store.runtimes[id]?.desktopMeal=meal;store.runtimes[id]?.actionUntil=now.addingTimeInterval(35);continue}
            guard let screen=cat.screen else {continue}
            if meal.startedAt == nil {
                let options=[false,true].map { left -> (Bool,CGFloat) in
                    let ideal=MealGeometry.desktopOrigin(dishFrame:dish.frame,facingLeft:left)
                    let bounded=constrained(ideal,panel:cat,bounds:screen.visibleFrame)
                    let blocked=CatCollision.clear(bounded,obstacles:otherCatBodies(id)) ? CGFloat(0):100000
                    return (left,blocked+hypot(ideal.x-bounded.x,ideal.y-bounded.y)*1000+hypot(cat.frame.minX-bounded.x,cat.frame.minY-bounded.y))
                }
                meal.facingLeft=options.min(by:{$0.1<$1.1})!.0
            }
            let ideal=MealGeometry.desktopOrigin(dishFrame:dish.frame,facingLeft:meal.facingLeft)
            let desired=constrained(ideal,panel:cat,bounds:screen.visibleFrame)
            let distance=hypot(cat.frame.minX-ideal.x,cat.frame.minY-ideal.y)
            let began=meal.arrive(distance:distance,at:now)
            if began {
                store.runtimes[id]?.actionUntil=now.addingTimeInterval(12);store.runtimes[id]?.nextDecision=now.addingTimeInterval(22)
                movementTimers[id]?.invalidate();movementTimers[id]=nil;store.runtimes[id]?.walkingRow=nil
            }
            store.runtimes[id]?.desktopMeal=meal
            view.drinking=meal.kind == .drinking && meal.startedAt != nil;view.needsDisplay=true
            if meal.startedAt != nil {
                dish.level=cat.level
                dish.order(.below,relativeTo:cat.windowNumber)
            }
            if distance>5 && !store.draggedCats.contains(id) {
                let bounded=desired
                let previous=desktopMealTargets[id]
                if movementTimers[id] == nil || previous == nil || hypot(previous!.x-bounded.x,previous!.y-bounded.y)>4 {
                    desktopMealTargets[id]=bounded;move(id,to:bounded,duration:max(0.5,distance/90))
                }
            }
        }
    }
}

struct MealDishView:View {
    let prop:PropID
    let size:CGFloat
    var drinking=false
    var frontOnly=false
    var body:some View {
        PropView(id:prop,size:size).mask {
            if frontOnly {Rectangle().frame(height:size*0.36).frame(maxHeight:.infinity,alignment:.bottom)}
            else {Rectangle()}
        }.overlay {
            if drinking && !frontOnly && prop == .water {
                TimelineView(.animation(minimumInterval:1.0/15)) { context in
                    let phase=context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:0.8)/0.8
                    Ellipse().stroke(.white.opacity(0.32*(1-phase)),lineWidth:0.8)
                        .frame(width:size*(0.18+phase*0.34),height:size*(0.07+phase*0.11)).offset(y:-size*0.12)
                }.allowsHitTesting(false)
            }
        }
    }
}

func runMealTests() {
    let now=Date(timeIntervalSince1970:20000)
    var meal=MealActivity(action:.water,propKey:"hanji:water",facingLeft:false)
    precondition(!meal.arrive(distance:40,at:now) && meal.frame(at:now)==nil,"No licking before reaching water")
    precondition(meal.arrive(distance:2,at:now) && meal.frame(at:now.addingTimeInterval(0.25))==2)
    precondition(!meal.arrive(distance:25,at:now.addingTimeInterval(1)) && meal.startedAt==nil,"Moving a bowl interrupts drinking")
    precondition(meal.arrive(distance:1,at:now.addingTimeInterval(2)))
    precondition(MealKind(.toast) == .eating && MealKind(.kibble) == .eating && MealKind(.water) == .drinking && MealKind(.wand)==nil)
    precondition(MealKind.drinking.touching(frame:3) && !MealKind.eating.touching(frame:3))
    let dish=CGPoint(x:200,y:251)
    let right=MealGeometry.roomCenter(dish:dish,action:.water,facingLeft:false)
    let left=MealGeometry.roomCenter(dish:dish,action:.water,facingLeft:true)
    precondition(abs(right.x+0.34*115-dish.x)<0.01 && abs(left.x-0.34*115-dish.x)<0.01)
    print("PASS: distinct bite/lap sequences, approach before feeding, moved-bowl interruption, restart and mirrored muzzle alignment")
}
