import AppKit

func runLocalizationTests() {
    precondition(AppLanguage.preferred(from:["ja-JP"]) == .japanese)
    precondition(AppLanguage.preferred(from:["ko_KR"]) == .korean)
    precondition(AppLanguage.preferred(from:["zh-TW"]) == .traditionalChinese)
    precondition(AppLanguage.preferred(from:["fr-FR","en-GB"]) == .english)
    precondition(AppLanguage.preferred(from:["de-DE"]) == .english)
    precondition(L10n.translations.count > 100,"The translation resource must be bundled")
    func placeholders(_ text:String)->[String] {
        L10n.placeholder.matches(in:text,range:NSRange(text.startIndex...,in:text)).map {String(text[Range($0.range,in:text)!])}.sorted()
    }
    for (key,row) in L10n.translations {
        precondition(row.count == 3 && row.allSatisfy{!$0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty},"Missing translation: \(key)")
        precondition(row.allSatisfy{placeholders($0) == placeholders(key)},"Placeholder mismatch: \(key)")
    }
    let catalog=CareAction.allCases.map(\.title)+ShopItem.catalog.flatMap{[$0.name,$0.description]}+CatIdentity.all.map(\.detail)+(0..<24).map{CompanionWords.greeting(hour:$0)}
    for key in catalog {precondition(L10n.translations[key] != nil,"Untranslated catalog text: \(key)")}
    precondition(L10n.text("{name}，{greeting}",language:.english,values:["name":"{greeting}","greeting":"Hello"]) == "{greeting}, Hello")
    precondition(L10n.text("{minutes} 分鐘",language:.japanese,values:["minutes":"25"]) == "25分")
    let directory=FileManager.default.temporaryDirectory.appendingPathComponent("hanji-language-"+UUID().uuidString)
    defer {try? FileManager.default.removeItem(at:directory)}
    let store=CompanionStore(directory:directory)
    store.progress.coins=321;store.progress.owned=["box","plant"];store.progress.experience=162
    store.preferences.nickname="Mina";store.preferences.placedFurniture=["box"]
    store.preferences.roomPropPositions["furniture:box"]=[100,200]
    store.catNeeds["hanji"]?.interactions=27
    store.save()
    // Simulate a pre-language save: migration fills the new preference without resetting data.
    let url=directory.appendingPathComponent("preferences.json")
    var old=try! JSONSerialization.jsonObject(with:Data(contentsOf:url)) as! [String:Any]
    old.removeValue(forKey:"languageCode")
    try! JSONSerialization.data(withJSONObject:old).write(to:url)
    let migrated=CompanionStore(directory:directory)
    var notifications=0;migrated.languageDidChange={notifications += 1}
    for language in AppLanguage.allCases {
        migrated.setLanguage(language)
        let restored=CompanionStore(directory:directory)
        precondition(restored.language == language)
        precondition(restored.progress.coins == 321 && restored.progress.owned == ["box","plant"] && restored.progress.experience == 162)
        precondition(restored.preferences.nickname == "Mina" && restored.preferences.placedFurniture == ["box"])
        precondition(restored.preferences.roomPropPositions["furniture:box"] == [100,200])
        precondition(restored.catNeeds["hanji"]?.interactions == 27)
    }
    precondition(notifications >= 3)
    migrated.preferences.languageCode="future-language";migrated.save()
    let future=CompanionStore(directory:directory)
    precondition(future.language == .preferred() && future.progress.coins == 321)
    let separate=CompanionStore(directory:directory.appendingPathComponent("separate-account"))
    precondition(separate.progress.coins == 60 && separate.progress.owned.isEmpty && separate.language == .preferred())
    print("PASS: four-language catalog, placeholders, locale matching, migration, save preservation and independent accounts")
}

extension AppDelegate {
    func runLanguageSmokeTest() {
        guard CommandLine.arguments.contains("--data-directory") else {fatalError("Language tests require isolated saves")}
        store.preferences.autonomous=false;store.preferences.roaming=false;store.preferences.soundEnabled=false
        store.preferences.attentionSeeking=false;store.preferences.reducedMotion=true
        store.returnAll();store.progress.owned=ShopItem.catalog.map(\.id);store.progress.coins=321
        putDesktopProp(.box,key:"item:box",near:nil);showWand()
        let originalStatusItem=statusItem
        let cases=[NSSize(width:1030,height:750),NSSize(width:940,height:730)].flatMap {size in
            AppLanguage.allCases.flatMap {language in (0..<4).map{(size,language,$0)}}
        }
        func next(_ index:Int) {
            guard index < cases.count else {
                self.smokeCheck(self.statusItem === originalStatusItem,"Language changes must reuse the menu-bar item")
                print("PASS: live four-language menus, windows, tooltips and 32 page/size renders")
                NSApp.terminate(nil);return
            }
            let (size,language,page)=cases[index]
            self.home.setContentSize(size);self.store.setLanguage(language);self.store.selectedPage=page
            self.smokeCheck(self.home.title == self.store.t("函吉的小日子"))
            self.smokeCheck(NSApp.mainMenu?.items[1].title == self.store.t("編輯"))
            self.smokeCheck(self.statusItem.menu?.items[0].title == self.store.t("回到函吉的小家"))
            self.smokeCheck(self.wandPanel?.contentView?.toolTip == self.store.t("拖曳木棒，羽毛會自然擺盪；按右鍵收起。"))
            self.smokeCheck(self.propPanels["item:box"]?.contentView?.toolTip == self.store.t("拖曳擺放，按右鍵收起"))
            self.smokeCheck(self.companions["hanji"]?.title == CatIdentity.named("hanji").displayName(in:language))
            DispatchQueue.main.asyncAfter(deadline:.now()+0.5) {
                let view=self.home.contentView!;view.layoutSubtreeIfNeeded()
                let bitmap=view.bitmapImageRepForCachingDisplay(in:view.bounds)!
                view.cacheDisplay(in:view.bounds,to:bitmap)
                try! bitmap.representation(using:.png,properties:[:])!.write(to:self.store.directory.appendingPathComponent("\(language.rawValue)-\(page)-\(Int(size.width)).png"))
                next(index+1)
            }
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+1) {next(0)}
    }
}
