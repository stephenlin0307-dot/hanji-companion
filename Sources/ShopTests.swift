import AppKit
import SwiftUI

extension AppDelegate {
    func runShopSmokeTest() {
        guard CommandLine.arguments.contains("--data-directory") else {fatalError("Shop tests require isolated saves")}
        DispatchQueue.main.asyncAfter(deadline:.now()+1) { [self] in
            store.preferences.autonomous=false;store.preferences.attentionSeeking=false;store.preferences.soundEnabled=false;store.preferences.roaming=false
            store.recallProps()
            smokeCheck(CatIdentity.all.map(\.displayName)==["函吉 Hanji","柑罵 Ganma","黑輪 Olen","土豆 Tudou"])
            smokeCheck(ShopAtlas.shared.frames.count==4 && ShopAtlas.shared.frames.values.allSatisfy {$0.count==4 && $0.values.allSatisfy {$0.count==8}},"All cats have jump, hug-roll, standing nibble and low pushing frames")
            for cat in CatIdentity.all {
                store.preferences.summonedCats=[cat.id];store.preferences.showCompanion=true;refreshPanel()
                let panel=companions[cat.id]!,bounds=panel.screen!.visibleFrame
                for action in [CareAction.toast,.kibble,.water] {
                    panel.setFrameOrigin(CGPoint(x:bounds.maxX-210,y:bounds.minY-43.5))
                    store.hoveredPets.insert(cat.id)
                    store.care(action,catID:cat.id)
                    let key=cat.id+":"+action.rawValue,dish=propPanels[cat.id+":"+action.rawValue]!
                    let point=CGPoint(x:panel.frame.midX-10,y:panel.frame.minY+90)
                    dish.setFrameOrigin(CGPoint(x:point.x-dish.frame.width/2,y:point.y-dish.frame.height/2))
                    let view=dish.contentView as! DesktopPropView
                    view.onDrop?(dish.frame.origin)
                    let deadline=Date().addingTimeInterval(4)
                    while store.meal(cat.id,desktop:true)?.startedAt == nil && Date()<deadline {
                        RunLoop.current.run(until:Date().addingTimeInterval(0.02))
                    }
                    smokeCheck(store.meal(cat.id,desktop:true)?.startedAt != nil,"Real movement must reach \(action.rawValue) at the bottom/right screen edge while \(cat.id) is hovered")
                    let meal=store.meal(cat.id,desktop:true)!,ideal=MealGeometry.desktopOrigin(dishFrame:dish.frame,facingLeft:meal.facingLeft)
                    smokeCheck(hypot(panel.frame.minX-ideal.x,panel.frame.minY-ideal.y)<=5,"Eating begins with actual mouth contact, not a forced test pose")
                    store.runtimes[cat.id]?.actionUntil = .distantPast;store.tick()
                    smokeCheck(propPanels[key]==nil && store.floorProps[key]==nil)
                    store.hoveredPets.remove(cat.id)
                }
                print("PASS: \(cat.displayName) reaches toast, kibble and water at screen edges with the cursor over the cat")
            }
            store.summonAll();restoreCompanionPosition();store.recallProps()
            let props:[PropID]=[.castle,.plant,.box,.fish,.bed]
            for prop in props {
                for cat in CatIdentity.all {
                    store.recallProps()
                    for identity in CatIdentity.all {store.runtimes[identity.id]?.roomOffset=0;store.runtimes[identity.id]?.roomY=202}
                    let key=(prop == .fish ? "toy:":"furniture:")+prop.rawValue
                    let point=CGPoint(x:store.roomX(cat.id)+(prop == .plant ? 50:prop == .fish ? 18:0),y:235)
                    if prop == .fish {var body=ToyBody();body.position=point;store.toyBodies["fish"]=body;store.beginShop(key,prop:prop,catID:cat.id,desktop:false)}
                    else {store.preferences.placedFurniture=[prop.rawValue];store.placeProp(key,at:point)}
                    for _ in 0..<250 {store.advanceRoomShop();store.advanceRoomCats()}
                    guard let activity=store.runtime(cat.id).roomShop,let started=activity.beganAt else {smokeCheck(false,"Room \(prop.rawValue) must be reached by \(cat.id)");return}
                    if activity.hops {
                        store.advanceRoomShop(at:started.addingTimeInterval(0.4))
                        smokeCheck(abs(store.runtime(cat.id).roomY-activity.origin.y)>5,"Cats really leave the ground when entering a bed, box or platform")
                    }
                    store.advanceRoomShop(at:started.addingTimeInterval(2))
                    smokeCheck(abs(store.roomX(cat.id)-activity.landing.x)<5,"Prop use stays anchored to the object's position")
                    store.advanceRoomShop(at:started.addingTimeInterval(activity.duration+0.01))
                    smokeCheck(store.runtime(cat.id).roomShop==nil,"Prop use finishes cleanly")
                }
            }
            store.recallProps()
            for prop in props {
                for cat in CatIdentity.all {
                    store.preferences.summonedCats=[cat.id];refreshPanel()
                    let catPanel=companions[cat.id]!,bounds=catPanel.screen!.visibleFrame
                    catPanel.setFrameOrigin(CGPoint(x:bounds.midX-135,y:bounds.minY+40))
                    let key="item:"+prop.rawValue
                    putDesktopProp(prop,key:key,near:catPanel.frame)
                    let panel=propPanels[key]!,view=panel.contentView as! DesktopPropView
                    panel.setFrameOrigin(CGPoint(x:catPanel.frame.midX-panel.frame.width/2+(prop == .plant ? 50:0),y:bounds.minY+85))
                    view.onMove?();view.onDrop?(panel.frame.origin)
                    for _ in 0..<250 {advanceDesktopShop()}
                    guard let a=store.runtime(cat.id).desktopShop,let started=a.beganAt else {smokeCheck(false,"Native \(prop.rawValue) must activate for \(cat.id)");return}
                    for frame in 0...60 {advanceDesktopShop(at:started.addingTimeInterval(Double(frame)/60))}
                    smokeCheck(hypot(catPanel.frame.minX-a.landing.x,catPanel.frame.minY-a.landing.y)<6,"Desktop cat reaches the actual prop surface")
                    advanceDesktopShop(at:started.addingTimeInterval(a.duration+0.01))
                    smokeCheck(store.runtime(cat.id).desktopShop==nil)
                    removeDesktopProp(key)
                }
            }
            store.recallProps();store.preferences.catPositions=[:];store.summonAll();restoreCompanionPosition();separateVisibleCats()
            for prop in props {
                let key="item:"+prop.rawValue
                putDesktopProp(prop,key:key,near:companions["hanji"]?.frame)
                let object=propPanels[key]!,view=propPanels[key]!.contentView as! DesktopPropView
                for cat in CatIdentity.all {
                    let center=desktopCatCenters[cat.id]!
                    object.setFrameOrigin(CGPoint(x:center.x-object.frame.width/2,y:center.y-object.frame.height/2))
                    view.dragging=true;view.onMove?()
                    smokeCheck(store.runtime(cat.id).desktopShop?.key==key,"An already placed shop item can be handed to any visible cat")
                    smokeCheck(CatIdentity.all.filter {store.runtime($0.id).desktopShop?.key==key}.count==1 && propPanels[key] === object,"Handoff retains one object and one recipient")
                    view.dragging=false;view.onDrop?(object.frame.origin)
                }
                removeDesktopProp(key)
            }
            writeShopPreview()
            print("PASS: all four cats use beds, boxes, platforms, cat grass and fish pillows in both scenes; hop trajectories, landing, duration and distinct 128 new poses")
            NSApp.terminate(nil)
        }
    }
    func writeShopPreview() {
        let props:[PropID]=[.castle,.ball,.plant,.box,.fish,.bed]
        let names=["跳上貓跳台","推球追球","咬咬貓草","紙箱探頭","抱枕翻滾","上床休息"]
        let canvas=NSImage(size:NSSize(width:1560,height:1280))
        canvas.lockFocus();NSColor(calibratedRed:0.96,green:0.94,blue:0.89,alpha:1).setFill();NSRect(x:0,y:0,width:1560,height:1280).fill()
        for (row,cat) in CatIdentity.all.enumerated() {
            for (col,prop) in props.enumerated() {
                let point=CGPoint(x:153,y:228),now=Date()
                var a=ShopActivity(key:"preview",prop:prop)
                a.beganAt=now.addingTimeInterval(prop == .box ? -1.3:prop == .fish ? -0.55:-2.4)
                a.propCenter=point;a.propSize=prop.roomSize
                a.center=ShopGeometry.center(prop:prop,at:point,size:prop.roomSize,catSize:115,facingLeft:false)
                a.landing=a.center;a.origin=CGPoint(x:a.center.x,y:202)
                let view=NSHostingView(rootView:ShopPreviewTile(cat:cat,activity:a,title:names[col],now:now))
                view.frame=NSRect(x:0,y:0,width:260,height:320);view.layoutSubtreeIfNeeded()
                if let bitmap=view.bitmapImageRepForCachingDisplay(in:view.bounds) {
                    view.cacheDisplay(in:view.bounds,to:bitmap)
                    NSImage(cgImage:bitmap.cgImage!,size:CGSize(width:260,height:320)).draw(in:NSRect(x:col*260,y:(3-row)*320,width:260,height:320))
                }
            }
        }
        canvas.unlockFocus()
        if let data=canvas.tiffRepresentation,let png=NSBitmapImageRep(data:data)?.representation(using:.png,properties:[:]) {try? png.write(to:store.directory.appendingPathComponent("shop-preview.png"))}
    }
}

struct ShopPreviewTile:View {
    let cat:CatIdentity
    let activity:ShopActivity
    let title:String
    let now:Date
    var body:some View {
        ZStack(alignment:.topLeading) {
            Color(red:0.96,green:0.94,blue:0.89)
            Text(cat.displayName+" · "+title).font(.system(size:13,weight:.semibold)).foregroundStyle(.black.opacity(0.7)).padding(12)
            if activity.prop != .fish {PropView(id:activity.prop,size:activity.propSize).position(activity.propCenter)}
            if activity.prop == .ball,let image=ShopAtlas.shared.image(cat.id,pose:"push",index:3) {
                Image(nsImage:image).resizable().scaledToFit().frame(width:115,height:115).position(x:activity.propCenter.x-38,y:activity.propCenter.y-28)
            } else {ShopCatSprite(id:cat.id,activity:activity,size:115,now:now,desktop:false).position(activity.center)}
        }.frame(width:260,height:320)
    }
}
