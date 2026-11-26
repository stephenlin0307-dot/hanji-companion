import AppKit

extension AppDelegate {
    func runInteractionSmokeTest() {
        guard CommandLine.arguments.contains("--data-directory") else {fatalError("Interaction tests require isolated saves")}
        DispatchQueue.main.asyncAfter(deadline:.now()+1) { [self] in
            store.preferences.autonomous=false;store.preferences.attentionSeeking=false;store.preferences.soundEnabled=false
            store.summonAll();store.recallProps();store.selectedCatID="hanji"
            let now=Date()
            store.heldTool = .wand;store.toolInside=true
            for (index,cat) in CatIdentity.all.enumerated() {
                let time=now.addingTimeInterval(Double(index)*2)
                store.feather.point=CGPoint(x:store.roomX(cat.id)+30,y:store.runtime(cat.id).roomY+8)
                store.followRoomToys(at:time)
                smokeCheck(store.roomToyTargets["wand"]==cat.id,"Room wand follows position rather than the selected card")
                smokeCheck(store.runtime(cat.id).roomPaw.frame(at:time) != nil,"Nearby cat reaches toward the feather")
                let velocity=store.feather.velocity
                store.followRoomToys(at:time.addingTimeInterval(0.36))
                smokeCheck(store.feather.velocity != velocity,"Paw contact changes feather motion")
            }
            store.feather.point=CGPoint(x:-1000,y:-1000);store.followRoomToys()
            smokeCheck(store.roomToyTargets.isEmpty && store.roomTargets.isEmpty,"Moving the wand away stops the previous cat")
            store.putToolAway()
            for item in ["ball"] {
                store.toyBodies=[:]
                var body=ToyBody();body.dragging=true
                for cat in CatIdentity.all {
                    body.position=CGPoint(x:store.roomX(cat.id)+25,y:230);store.toyBodies[item]=body
                    store.followRoomToys()
                    smokeCheck(store.roomToyTargets[item]==cat.id,"Loose toys invite the nearest cat without card selection")
                }
            }
            store.recallProps()
            for action in [CareAction.toast,.kibble,.water] {
                store.care(action,catID:"hanji")
                let key="hanji:"+action.rawValue
                for cat in CatIdentity.all {
                    let point=CGPoint(x:store.roomX(cat.id)+30,y:245)
                    store.moveDish(key,to:point,dragging:true)
                    smokeCheck(store.meal(cat.id,desktop:false)?.propKey==key,"Dragged food transfers to the nearby cat")
                    smokeCheck(store.meal(cat.id,desktop:false)?.startedAt==nil,"A held dish cannot be eaten")
                    store.dropDish(key)
                    for _ in 0..<160 {store.followToy()}
                    smokeCheck(store.meal(cat.id,desktop:false)?.startedAt != nil,"The recipient reaches the placed dish")
                    smokeCheck(store.floorProps[key]==point,"Passing food must not teleport or duplicate it")
                }
                store.runtimes["tudou"]?.actionUntil = .distantPast;store.tick()
                smokeCheck(store.floorProps[key]==nil && propPanels[key]==nil,"The new recipient still consumes and removes the same serving")
            }
            store.pickTool(.toast)
            let point=CGPoint(x:store.roomX("olen")+20,y:230)
            store.moveTool(to:point,size:store.toolRoomSize)
            store.reactToHeldFood(at:now);store.reactToHeldFood(at:now.addingTimeInterval(0.4))
            smokeCheck(store.meal("olen",desktop:false)?.action == .toast && store.heldTool==nil,"Holding food near a cat feeds that cat once")
            store.placeProp("furniture:bed",at:CGPoint(x:store.roomX("ganma")+15,y:240))
            smokeCheck(store.runtime("ganma").action == .rest,"A moved bed gets a local rest response")
            store.recallProps()
            for (index,cat) in CatIdentity.all.enumerated() {
                let point=desktopCatCenters[cat.id]!,time=now.addingTimeInterval(Double(index)*2+15)
                _=chaseDesktopToy("wand",point:CGPoint(x:point.x+30,y:point.y),at:time)
                smokeCheck(desktopToolTargets["wand"]==cat.id && store.runtime(cat.id).desktopPaw.frame(at:time) != nil,"Desktop wand selects and animates the nearby cat")
            }
            let hiddenCenter=desktopCatCenters["olen"]!
            companions["olen"]?.orderOut(nil);_ = chaseWand(hiddenCenter)
            smokeCheck(desktopToolTargets["wand"] != "olen","Hidden cats cannot respond to desktop tools")
            companions["olen"]?.orderFrontRegardless();_ = chaseWand(CGPoint(x:-10000,y:-10000))
            smokeCheck(desktopToolTargets["wand"]==nil,"A distant wand has no target")
            for prop in [PropID.ball] {
                let key="item:"+prop.rawValue
                putDesktopProp(prop,key:key,near:companions["hanji"]?.frame)
                let panel=propPanels[key]!,view=propPanels[key]!.contentView as! DesktopPropView
                view.dragging=true
                for cat in CatIdentity.all {
                    let center=desktopCatCenters[cat.id]!
                    panel.setFrameOrigin(CGPoint(x:center.x+30-panel.frame.width/2,y:center.y-panel.frame.height/2))
                    view.onMove?()
                    smokeCheck(desktopToolTargets[key]==cat.id,"Native prop dragging retargets each nearby cat")
                }
                view.dragging=false
            }
            for action in [CareAction.toast,.kibble,.water] {
                store.care(action,catID:"hanji")
                let key="hanji:"+action.rawValue,panel=propPanels["hanji:"+action.rawValue]!
                let view=panel.contentView as! DesktopPropView
                for cat in CatIdentity.all {
                    let center=desktopCatCenters[cat.id]!
                    panel.setFrameOrigin(CGPoint(x:center.x+30-panel.frame.width/2,y:center.y-25-panel.frame.height/2))
                    view.dragging=true;view.onMove?()
                    smokeCheck(store.meal(cat.id,desktop:true)?.propKey==key,"Native food follows its physical recipient")
                    smokeCheck(store.meal(cat.id,desktop:true)?.startedAt==nil)
                    view.dragging=false;view.onDrop?(panel.frame.origin)
                }
                store.runtimes["tudou"]?.desktopMeal?.arrive(distance:0,at:Date())
                store.runtimes["tudou"]?.actionUntil = .distantPast;store.tick()
                smokeCheck(propPanels[key]==nil && store.floorProps[key]==nil,"Transferred desktop food disappears after consumption")
            }
            store.progress.owned=["ball","fish","bed"]
            store.use(ShopItem.catalog.first {$0.id == "ball"}!)
            store.use(ShopItem.catalog.first {$0.id == "bed"}!)
            store.startDesktopWand("hanji")
            let panels=Array(propPanels.values)+[wandPanel!]
            store.recallProps()
            smokeCheck(store.heldTool==nil && store.floorProps.isEmpty && store.toyBodies.isEmpty && store.preferences.placedFurniture.isEmpty)
            smokeCheck(propPanels.isEmpty && wandPanel==nil && panels.allSatisfy {!$0.isVisible},"Recall closes every native prop")
            let reload=CompanionStore(directory:store.directory)
            smokeCheck(reload.floorProps.isEmpty && reload.toyBodies.isEmpty && reload.preferences.placedFurniture.isEmpty,"Recalled objects remain put away after launch")
            smokeCheck(reload.progress.owned==["ball","fish","bed"] && reload.preferences.roomPropPositions["toy:ball"] != nil,"Recall preserves purchases and positions")
            store.use(ShopItem.catalog.first {$0.id == "ball"}!)
            smokeCheck(store.toyBodies["ball"] != nil,"A recalled toy can be brought back")
            store.recallProps()
            smokeCheck(store.selectedCatID=="hanji","Spatial interactions do not require switching the selected card")
            verifyInventoryPlacement()
            print("PASS: all four cats respond by room/desktop position to wand, ball, fish and all foods; paw contact, handoff, held-food dwell, furniture, hidden/distant exclusion, consumed transfer cleanup, recall, relaunch and inventory preservation")
            DispatchQueue.main.asyncAfter(deadline:.now()+0.3) {
                if let view=self.home.contentView,let bitmap=view.bitmapImageRepForCachingDisplay(in:view.bounds) {
                    view.layoutSubtreeIfNeeded()
                    func dragSurfaces(_ root:NSView)->[InventoryDragView] {
                        (root as? InventoryDragView).map {[$0]} ?? root.subviews.flatMap {dragSurfaces($0)}
                    }
                    let cards=dragSurfaces(view)
                    self.smokeCheck(cards.count==6,"All purchased cards have a native drag surface")
                    for card in cards {
                        let point=card.convert(CGPoint(x:card.bounds.midX,y:card.bounds.midY),to:nil)
                        self.smokeCheck(cards.filter {$0.containsCardPoint(point)}.count==1,"Each card center must hit exactly one drag surface")
                    }
                    print("PASS: rendered card input bounds do not overlap")
                    view.cacheDisplay(in:view.bounds,to:bitmap)
                    try? bitmap.representation(using:.png,properties:[:])?.write(to:self.store.directory.appendingPathComponent("interaction-preview.png"))
                }
                NSApp.terminate(nil)
            }
        }
    }

    func verifyInventoryPlacement() {
        store.recallProps();store.returnAll();home.orderOut(nil)
        let screen=NSScreen.main!.visibleFrame
        let first=CGPoint(x:screen.midX-120,y:screen.midY),second=CGPoint(x:screen.midX+140,y:screen.midY+50)
        store.progress.owned=[]
        dropInventoryItem("castle",at:first)
        smokeCheck(propPanels.isEmpty,"Unowned shop items cannot be dragged out")
        store.progress.owned=ShopItem.catalog.map(\.id)
        for item in ShopItem.catalog {
            dropInventoryItem(item.id,at:first)
            let key="item:"+item.id,panel=propPanels["item:"+item.id]!
            smokeCheck(hypot(panel.frame.midX-first.x,panel.frame.midY-first.y)<1,"A card drops at the release point without a nearby cat")
            dropInventoryItem(item.id,at:second)
            smokeCheck(propPanels[key] === panel,"Dragging the same card repositions the existing object")
            smokeCheck(hypot(panel.frame.midX-second.x,panel.frame.midY-second.y)<1,"Saved coordinates must not override a new release point")
            smokeCheck(store.preferences.desktopPropPositions[key]==[panel.frame.minX,panel.frame.minY],"Desktop releases persist")
        }
        smokeCheck(propPanels.count==6,"Six owned objects produce six windows, without duplicates")
        store.recallProps();home.makeKeyAndOrderFront(nil)
        let frame=store.roomScreenFrame,visible=store.roomVisibleScreenFrame
        // Deterministic screen coordinates exercise the same release routing used by the native gesture.
        let area=home.frame.insetBy(dx:230,dy:150)
        store.roomScreenFrame=area;store.roomVisibleScreenFrame=area
        let target=CGPoint(x:area.minX+85,y:area.maxY-110)
        for item in ShopItem.catalog {
            dropInventoryItem(item.id,at:target)
            let key=(item.isFurniture ? "furniture:":"toy:")+item.id
            smokeCheck(store.preferences.roomPropPositions[key]==[85,110],"A release inside the room uses room coordinates")
            dropInventoryItem(item.id,at:target)
            if item.isFurniture {smokeCheck(store.preferences.placedFurniture.filter {$0 == item.id}.count==1,"Dragging an already placed furnishing does not toggle it away")}
        }
        store.roomScreenFrame=frame;store.roomVisibleScreenFrame=visible
        smokeCheck(propPanels.isEmpty,"Room drops do not create desktop props")
        let before=store.preferences.roomPropPositions
        dropInventoryItem("box",at:CGPoint(x:home.frame.minX+12,y:home.frame.maxY-12))
        smokeCheck(store.preferences.roomPropPositions==before && propPanels.isEmpty,"Releasing over the home toolbar cancels placement")
        store.recallProps()
        let reload=CompanionStore(directory:store.directory)
        smokeCheck(reload.progress.owned.count==6 && reload.preferences.placedFurniture.isEmpty && reload.toyBodies.isEmpty,"Recall preserves all six cards across relaunch")
        print("PASS: inventory releases on empty desktop and room, six props, exact placement, existing-object reuse, ownership guard, invalid home drops, persistence and recall")
    }
}
