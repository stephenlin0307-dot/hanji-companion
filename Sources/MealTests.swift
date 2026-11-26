import AppKit
import SwiftUI

extension AppDelegate {
    func runMealSmokeTest() {
        guard CommandLine.arguments.contains("--data-directory") else {fatalError("Meal tests require isolated saves")}
        DispatchQueue.main.asyncAfter(deadline:.now()+1) { [self] in
            store.preferences.autonomous=false;store.preferences.attentionSeeking=false;store.preferences.soundEnabled=false
            store.summonAll();store.putToolAway()
            smokeCheck(MealAtlas.shared.sheets.count==2)
            for kind in [MealKind.eating,.drinking] {
                smokeCheck(MealAtlas.shared.sheets[kind]?.count==4)
                smokeCheck(MealAtlas.shared.sheets[kind]!.values.allSatisfy{$0.count==8})
            }
            for action in [CareAction.toast,.kibble,.water] {
                for (index,cat) in CatIdentity.all.enumerated() {
                    store.runtimes[cat.id]?.roomOffset=0;store.runtimes[cat.id]?.roomY=202
                    let x=store.toolRoomSize.width*(0.15+Double(index)*0.235)
                    store.floorProps[cat.id+":"+action.rawValue]=CGPoint(x:x+(index==3 ? -39:39),y:251)
                    store.care(action,catID:cat.id)
                }
                let dishes=store.floorProps
                for _ in 0..<240 {store.followToy()}
                for cat in CatIdentity.all {
                    smokeCheck(store.meal(cat.id,desktop:false)?.startedAt != nil,"A cat reaches its dish before feeding")
                    smokeCheck(store.meal(cat.id,desktop:false)?.kind==MealKind(action))
                }
                smokeCheck(store.floorProps==dishes,"Feeding cannot move the user's dishes")
                smokeCheck(store.meal("tudou",desktop:false)?.facingLeft==true,"Left-facing feeding must use the same real animation")
            }
            let key="hanji:water"
            let old=store.floorProps[key]!
            store.moveDish(key,to:CGPoint(x:old.x+35,y:old.y-20))
            store.updateRoomMeals()
            smokeCheck(store.meal("hanji",desktop:false)?.startedAt==nil,"Stop lapping when a bowl is dragged away")
            for _ in 0..<240 {store.followToy()}
            smokeCheck(store.meal("hanji",desktop:false)?.startedAt != nil,"Resume at the newly placed bowl")
            smokeCheck(store.floorProps[key]==CGPoint(x:old.x+35,y:old.y-20))
            for cat in CatIdentity.all {
                movementTimers[cat.id]?.invalidate();movementTimers[cat.id]=nil
                guard let meal=store.meal(cat.id,desktop:true),let dish=propPanels[meal.propKey],let panel=companions[cat.id] else {smokeCheck(false,"Desktop meal setup");return}
                let desired=MealGeometry.desktopOrigin(dishFrame:dish.frame,facingLeft:meal.facingLeft)
                smokeCheck(CatCollision.clear(desired,obstacles:otherCatBodies(cat.id)),"Meal pose keeps cats separate")
                panel.setFrameOrigin(desired)
            }
            advanceDesktopMeals()
            for cat in CatIdentity.all {smokeCheck(store.meal(cat.id,desktop:true)?.startedAt != nil,"Desktop water starts only after mouth alignment")}
            if let dish=propPanels[key],let view=dish.contentView as? DesktopPropView {
                view.dragging=true;advanceDesktopMeals()
                smokeCheck(store.meal("hanji",desktop:true)?.startedAt==nil,"Dragging a native bowl interrupts drinking")
                view.dragging=false;advanceDesktopMeals()
                smokeCheck(store.meal("hanji",desktop:true)?.startedAt != nil)
            }
            writeMealPreview(to:store.directory.appendingPathComponent("meal-preview.png"))
            store.save()
            let reload=CompanionStore(directory:store.directory)
            smokeCheck(reload.floorProps[key]==store.floorProps[key],"Dragged dish placement persists")
            store.care(.cuddle,catID:"hanji")
            smokeCheck(store.meal("hanji",desktop:false)==nil && store.meal("hanji",desktop:true)==nil,"Another action cancels feeding")
            smokeCheck(store.floorProps[key]==nil && propPanels[key]==nil,"A used dish is removed when feeding ends early")
            runMealCleanupChecks()
            print("PASS: 64 dedicated bite/lap frames, four cats, toast/kibble/water, both facing directions, dish arrival, moved/dragged bowl interruption, fixed props, desktop mouth alignment, cancellation and save persistence")
            DispatchQueue.main.asyncAfter(deadline:.now()+0.25) {
                if let view=self.home.contentView,let bitmap=view.bitmapImageRepForCachingDisplay(in:view.bounds) {
                    view.layoutSubtreeIfNeeded();view.cacheDisplay(in:view.bounds,to:bitmap)
                    if let png=bitmap.representation(using:.png,properties:[:]) {try? png.write(to:self.store.directory.appendingPathComponent("home-meal-preview.png"))}
                }
                NSApp.terminate(nil)
            }
        }
    }
    func runMealCleanupChecks() {
        store.preferences.placedFurniture=["box"]
        store.placeProp("furniture:box",at:CGPoint(x:270,y:225))
        putDesktopProp(.ball,key:"item:ball",near:companions["hanji"]?.frame)
        let ball=propPanels["item:ball"]!
        var consumed=Set<String>()
        for action in [CareAction.toast,.kibble,.water] {
            for cat in CatIdentity.all {
                store.care(action,catID:cat.id)
                let key=cat.id+":"+action.rawValue
                let position=store.floorProps[key]!
                let dish=propPanels[key]!
                store.preferences.desktopPropPositions[key]=[dish.frame.minX,dish.frame.minY]
                let desktopPosition=store.preferences.desktopPropPositions[key]
                store.runtimes[cat.id]?.roomMeal?.arrive(distance:0,at:Date())
                store.runtimes[cat.id]?.desktopMeal?.arrive(distance:0,at:Date())
                let otherDishes=store.floorProps.filter {$0.key != key}
                store.runtimes[cat.id]?.actionUntil = .distantPast
                store.tick()
                smokeCheck(store.floorProps[key]==nil && propPanels[key]==nil && !dish.isVisible,"Finished servings must disappear from both surfaces")
                smokeCheck(store.floorProps==otherDishes,"Finishing one cat's serving cannot clear other dishes")
                smokeCheck(!store.preferences.visibleMealProps.contains(key))
                smokeCheck(store.preferences.roomPropPositions[key]==[position.x,position.y] && store.preferences.desktopPropPositions[key]==desktopPosition,"Cleanup keeps user placements for the next serving")
                consumed.insert(key)
            }
        }
        let reload=CompanionStore(directory:store.directory)
        smokeCheck(consumed.allSatisfy {reload.floorProps[$0]==nil},"Consumed food must stay gone after relaunch")
        smokeCheck(ball.isVisible && propPanels["item:ball"] === ball && reload.preferences.placedFurniture==["box"],"Food cleanup leaves toys and furniture in place")
        let key="hanji:water",remembered=store.preferences.roomPropPositions[key]!
        let rememberedDesktop=store.preferences.desktopPropPositions[key]!
        store.care(.water,catID:"hanji")
        smokeCheck(store.floorProps[key]==CGPoint(x:remembered[0],y:remembered[1]) && propPanels[key]?.frame.origin==CGPoint(x:rememberedDesktop[0],y:rememberedDesktop[1]),"A new serving reuses both saved placements")
        store.runtimes["hanji"]?.roomMeal?.arrive(distance:0,at:Date())
        store.runtimes["hanji"]?.roomMeal?.arrive(distance:100,at:Date())
        store.runtimes["hanji"]?.desktopMeal=nil
        store.runtimes["hanji"]?.actionUntil = .distantPast
        store.tick()
        smokeCheck(store.floorProps[key]==nil && propPanels[key]==nil,"Moving a used bowl does not prevent cleanup when feeding ends")
        store.care(.water,catID:"hanji")
        store.runtimes["hanji"]?.desktopMeal?.arrive(distance:0,at:Date())
        store.runtimes["hanji"]?.roomMeal=nil
        store.runtimes["hanji"]?.action = .wand
        store.tick()
        smokeCheck(store.floorProps[key]==nil && propPanels[key]==nil,"Switching to play cleans up desktop-only drinking")
        store.care(.water,catID:"hanji")
        store.runtimes["hanji"]?.roomMeal=MealActivity(action:.water,propKey:key,facingLeft:false)
        store.runtimes["hanji"]?.desktopMeal=MealActivity(action:.water,propKey:key,facingLeft:false)
        store.runtimes["hanji"]?.actionUntil = .distantPast
        store.tick()
        smokeCheck(store.floorProps[key] != nil && propPanels[key] != nil,"Food never reached must not be treated as eaten")
        let legacyDirectory=store.directory.appendingPathComponent("legacy-preferences")
        try! FileManager.default.createDirectory(at:legacyDirectory,withIntermediateDirectories:true)
        var legacy=try! JSONSerialization.jsonObject(with:JSONEncoder().encode(store.preferences)) as! [String:Any]
        legacy.removeValue(forKey:"visibleMealProps")
        try! JSONSerialization.data(withJSONObject:legacy).write(to:legacyDirectory.appendingPathComponent("preferences.json"))
        let migrated=CompanionStore(directory:legacyDirectory)
        smokeCheck(migrated.floorProps.isEmpty && migrated.preferences.roomPropPositions[key]==remembered,"Old versions' leftover food is cleared while placements are migrated")
        print("PASS: all 12 servings disappear on completion, native windows close, relaunch stays clean, independent cats/toys/furniture, remembered placements, interrupted/desktop-only consumption, unreached food and legacy migration")
    }
    func writeMealPreview(to url:URL) {
        let size=NSSize(width:1200,height:720),image=NSImage(size:NSSize(width:1200,height:720))
        image.lockFocus();NSColor(calibratedRed:0.96,green:0.93,blue:0.87,alpha:1).setFill();NSRect(origin:.zero,size:size).fill()
        for (row,kind) in [MealKind.eating,.drinking].enumerated() {
            let action:CareAction=kind == .eating ? .kibble:.water,prop:PropID=kind == .eating ? .kibble:.water
            for (col,cat) in CatIdentity.all.enumerated() {
                let title=cat.name+" · "+(kind == .eating ? "咬食／咀嚼":"低頭舔水")
                (title as NSString).draw(at:CGPoint(x:Double(col)*300+28,y:Double(1-row)*360+310),withAttributes:[.font:NSFont.systemFont(ofSize:18,weight:.semibold),.foregroundColor:NSColor.darkGray])
                let catSize:CGFloat=200,propSize=prop.roomSize*catSize/115
                let dish=CGPoint(x:Double(col)*300+220,y:Double(row)*360+265)
                let center=MealGeometry.roomCenter(dish:dish,action:action,facingLeft:false,size:catSize)
                // Match the scaled prop's lip offset used by the real room.
                let adjustedY=center.y-(propSize-prop.roomSize)*0.12
                if let bowl=PropAtlas.shared.image(prop) {
                    let scale=propSize/max(bowl.size.width,bowl.size.height),w=bowl.size.width*scale,h=bowl.size.height*scale
                    let dishRect=NSRect(x:dish.x-w/2,y:size.height-dish.y-h/2,width:w,height:h)
                    bowl.draw(in:dishRect)
                    MealAtlas.shared.image(cat.id,kind:kind,index:kind == .eating ? 2:3)?.draw(in:NSRect(x:center.x-catSize/2,y:size.height-adjustedY-catSize/2,width:catSize,height:catSize))
                    NSGraphicsContext.saveGraphicsState()
                    NSBezierPath(rect:NSRect(x:dish.x-propSize/2,y:size.height-dish.y-propSize/2,width:propSize,height:propSize*0.36)).addClip()
                    bowl.draw(in:dishRect)
                    NSGraphicsContext.restoreGraphicsState()
                }
            }
        }
        image.unlockFocus()
        if let data=image.tiffRepresentation,let png=NSBitmapImageRep(data:data)?.representation(using:.png,properties:[:]) {try? png.write(to:url)}
    }
}
