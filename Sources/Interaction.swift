import AppKit

enum NearbyCat {
    static func choose(at point:CGPoint,centers:[String:CGPoint],radius:CGFloat,previous:String?=nil)->String? {
        var distances:[(String,CGFloat)]=[]
        for (id,center) in centers {
            let distance:CGFloat=hypot(center.x-point.x,center.y-point.y)
            if distance<=radius {distances.append((id,distance))}
        }
        distances.sort {lhs,rhs in lhs.1 == rhs.1 ? lhs.0<rhs.0:lhs.1<rhs.1}
        guard let nearest=distances.first else {return nil}
        // A small margin keeps the target steady between two neighboring cats.
        if let previous,let old=distances.first(where:{$0.0 == previous}),old.1<=nearest.1+12 {return previous}
        return nearest.0
    }
}

extension CompanionStore {
    var roomCatCenters:[String:CGPoint] {
        Dictionary(uniqueKeysWithValues:CatIdentity.all.map {($0.id,CGPoint(x:roomX($0.id),y:runtime($0.id).roomY+8))})
    }
    func nearbyRoomCat(_ point:CGPoint,radius:CGFloat=125,previous:String?=nil)->String? {
        NearbyCat.choose(at:point,centers:roomCatCenters,radius:radius,previous:previous)
    }
    func prepareToPlay(_ id:String,at now:Date=Date()) {
        clearShop(id)
        if runtime(id).action != .wand {endMeal(for:id)}
        runtimes[id]?.action = .wand;runtimes[id]?.socialPartner=nil
        runtimes[id]?.actionUntil=now.addingTimeInterval(3);runtimes[id]?.nextDecision=now.addingTimeInterval(20)
    }
    func stopRoomToyChase() {
        for id in Set(roomToyTargets.values) {
            roomTargets[id]=nil;runtimes[id]?.roomWalkingRow=nil;runtimes[id]?.roomPaw=PawStrike()
        }
        roomToyTargets=[:]
    }
    func followRoomToys(at now:Date=Date()) {
        var tools:[(String,CGPoint,Bool)]=[]
        if heldTool == .wand && toolInside {tools.append(("wand",feather.point,false))}
        for key in toyBodies.keys.sorted() {
            if key == "fish" {continue}
            guard let body=toyBodies[key] else {continue}
            if body.dragging || hypot(body.velocity.dx,body.velocity.dy)>8 || (roomToyActiveUntil[key] ?? .distantPast)>now {
                tools.append((key,body.position,body.dragging))
            }
        }
        var targets:[String:String]=[:],used=Set<String>()
        for (key,point,dragging) in tools {
            guard let id=nearbyRoomCat(point,radius:145,previous:roomToyTargets[key]),!used.contains(id) else {continue}
            targets[key]=id;used.insert(id);prepareToPlay(id,at:now)
            let desired=point.x-(point.x>=roomX(id) ? 36:-36)
            roomTargets[id]=min(toolRoomSize.width-57.5,max(57.5,desired))
            let delta=CGPoint(x:point.x-roomX(id),y:point.y-(runtime(id).roomY+8))
            if tryPaw(id,desktop:false,delta:delta,at:now,low:key != "wand") && !dragging {
                if key == "wand" {feather.nudge(delta.x>=0 ? 170:-170)}
                else {toyBodies[key]?.tap(direction:delta.x>=0 ? 1:-1)}
                let earned=progress.care(.wand,at:now);catNeeds[id]?.care(.wand,at:now)
                rewardText=earned>0 ? "+\(earned) 葉子幣":"";save()
            }
        }
        for id in Set(roomToyTargets.values).subtracting(used) {
            roomTargets[id]=nil;runtimes[id]?.roomWalkingRow=nil;runtimes[id]?.roomPaw=PawStrike()
        }
        roomToyTargets=targets
    }
    func reactToHeldFood(at now:Date=Date()) {
        guard let action=heldTool,MealKind(action) != nil,toolInside,
              let id=nearbyRoomCat(toolPoint,radius:65) else {heldFoodCandidate=nil;return}
        guard heldFoodCandidate == id else {heldFoodCandidate=id;heldFoodSince=now;return}
        guard now.timeIntervalSince(heldFoodSince)>=0.35 else {return}
        let point=toolPoint
        care(action,catID:id);moveDish(id+":"+action.rawValue,to:point)
        putToolAway();save()
    }
    func assignDish(_ key:String,to recipient:String?,desktop:Bool) {
        guard let action=CareAction(rawValue:String(key.split(separator:":").last ?? "")),MealKind(action) != nil else {return}
        if let recipient,meal(recipient,desktop:desktop)?.propKey == key {return}
        for cat in CatIdentity.all where [runtime(cat.id).roomMeal?.propKey,runtime(cat.id).desktopMeal?.propKey].contains(key) {
            let oldAction=runtime(cat.id).action
            endMeal(for:cat.id,preserving:key)
            if oldAction == action {runtimes[cat.id]?.action=nil;runtimes[cat.id]?.walkingRow=nil}
        }
        guard let id=recipient else {return}
        clearShop(id)
        endMeal(for:id,preserving:key)
        runtimes[id]?.action=action;runtimes[id]?.socialPartner=nil
        runtimes[id]?.roomPaw=PawStrike();runtimes[id]?.desktopPaw=PawStrike()
        runtimes[id]?.actionUntil=Date().addingTimeInterval(35);runtimes[id]?.nextDecision=Date().addingTimeInterval(45)
        let activity=MealActivity(action:action,propKey:key,facingLeft:false)
        if desktop {runtimes[id]?.desktopMeal=activity}
        else {runtimes[id]?.roomMeal=activity}
        catNeeds[id]?.care(action,at:Date())
    }
    func reactToRoomFurniture(_ key:String,at point:CGPoint) {
        guard let prop=PropID(rawValue:String(key.split(separator:":").last ?? "")) else {return}
        let id=nearbyRoomCat(point,radius:prop.roomSize/2+60,previous:roomFurnitureTargets[key])
        guard roomFurnitureTargets[key] != id || id.map({shop($0,desktop:false)?.key != key}) == true else {return}
        if let old=roomFurnitureTargets[key],old != id {clearShop(old)}
        roomFurnitureTargets[key]=id
        if let id {beginShop(key,prop:prop,catID:id,desktop:false)}
    }
    func reactToFurniture(_ prop:PropID,catID id:String,towardLeft:Bool) {
        endMeal(for:id)
        runtimes[id]?.action = (prop == .bed || prop == .box) ? .rest:.cuddle
        runtimes[id]?.facingLeft=towardLeft;runtimes[id]?.socialPartner=nil
        runtimes[id]?.actionUntil=Date().addingTimeInterval(12);runtimes[id]?.nextDecision=Date().addingTimeInterval(22)
    }
    func recallProps() {
        putToolAway()
        for (id,body) in toyBodies {preferences.roomPropPositions["toy:"+id]=[body.position.x,body.position.y]}
        for cat in CatIdentity.all {
            let r=runtime(cat.id)
            clearShop(cat.id)
            runtimes[cat.id]?.nextDecision=Date().addingTimeInterval(30)
            if r.roomMeal != nil || r.desktopMeal != nil || r.action == .wand {
                endMeal(for:cat.id);runtimes[cat.id]?.action=nil
                runtimes[cat.id]?.roomPaw=PawStrike();runtimes[cat.id]?.desktopPaw=PawStrike()
                runtimes[cat.id]?.nextDecision=Date().addingTimeInterval(30)
            }
        }
        floorProps=[:];toyBodies=[:];placedToy=nil;roomToyActiveUntil=[:];roomFurnitureTargets=[:];draggingDishes=[];draggingShopProps=[]
        preferences.visibleMealProps=[];preferences.visibleRoomToys=[];preferences.placedFurniture=[]
        hideDesktopProps?();interact();save()
    }
}

extension AppDelegate {
    var desktopCatCenters:[String:CGPoint] {
        Dictionary(uniqueKeysWithValues:companions.filter {$0.value.isVisible}.map {($0.key,CGPoint(x:$0.value.frame.midX,y:$0.value.frame.minY+115))})
    }
    func nearbyDesktopCat(_ point:CGPoint,radius:CGFloat=180,previous:String?=nil)->String? {
        NearbyCat.choose(at:point,centers:desktopCatCenters,radius:radius,previous:previous)
    }
    func stopDesktopChase(_ key:String) {
        guard let old=desktopToolTargets.removeValue(forKey:key),!desktopToolTargets.values.contains(old) else {return}
        movementTimers.removeValue(forKey:old)?.invalidate()
        store.runtimes[old]?.walkingRow=nil;store.runtimes[old]?.desktopPaw=PawStrike()
    }
    @discardableResult func chaseDesktopToy(_ key:String,point:CGPoint,at now:Date=Date())->Bool {
        let target=nearbyDesktopCat(point,previous:desktopToolTargets[key])
        if desktopToolTargets[key] != target {stopDesktopChase(key)}
        guard let id=target,let panel=companions[id],let bounds=panel.screen?.visibleFrame else {return false}
        desktopToolTargets[key]=id;store.prepareToPlay(id,at:now)
        let dx=point.x-panel.frame.midX,dy=point.y-(panel.frame.minY+115)
        if abs(dx)>52 {
            let target=NSPoint(x:point.x-panel.frame.width/2-(dx>=0 ? 46:-46),y:panel.frame.minY)
            move(id,to:constrained(target,panel:panel,bounds:bounds),duration:max(0.5,abs(dx)/130))
        }
        return store.tryPaw(id,desktop:true,delta:CGPoint(x:dx,y:dy),at:now,low:key != "wand")
    }
    func reactToDesktopProp(_ key:String) {
        guard let panel=propPanels[key],let view=panel.contentView as? DesktopPropView else {return}
        let point=CGPoint(x:panel.frame.midX,y:panel.frame.midY)
        if MealKind.isFoodKey(key) {
            let previous=CatIdentity.all.first {store.meal($0.id,desktop:true)?.propKey == key}?.id
            store.assignDish(key,to:nearbyDesktopCat(point,radius:145,previous:previous),desktop:true)
            advanceDesktopMeals()
        } else if view.prop == .ball {
            desktopToyActiveUntil[key]=Date().addingTimeInterval(12)
            _=chaseDesktopToy(key,point:point)
        } else {
            let id=nearbyDesktopCat(point,radius:panel.frame.width/2+80,previous:desktopFurnitureTargets[key])
            if id != desktopFurnitureTargets[key] || id.map({store.shop($0,desktop:true)?.key != key}) == true {
                if let old=desktopFurnitureTargets[key],old != id {store.clearShop(old)}
                desktopFurnitureTargets[key]=id
                if let id {stopDesktopChase(key);propTimers.removeValue(forKey:key)?.invalidate();store.beginShop(key,prop:view.prop,catID:id,desktop:true)}
            }
        }
    }
}
