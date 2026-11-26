import Foundation
import AppKit
import SwiftUI

enum AppLanguage:String,CaseIterable,Identifiable {
    case traditionalChinese="zh-Hant",english="en",japanese="ja",korean="ko"
    var id:String {rawValue}
    var nativeName:String {
        switch self {case .traditionalChinese:return "繁體中文";case .english:return "English";case .japanese:return "日本語";case .korean:return "한국어"}
    }
    var translationIndex:Int? {
        switch self {case .traditionalChinese:return nil;case .english:return 0;case .japanese:return 1;case .korean:return 2}
    }
    static func preferred(from identifiers:[String]=Locale.preferredLanguages)->AppLanguage {
        for identifier in identifiers {
            switch identifier.lowercased().split(whereSeparator:{$0 == "-" || $0 == "_"}).first {
            case "zh":return .traditionalChinese
            case "en":return .english
            case "ja":return .japanese
            case "ko":return .korean
            default:continue
            }
        }
        return .english
    }
}

enum L10n {
    static let placeholder = try! NSRegularExpression(pattern:"\\{([a-z]+)\\}")
    // Chinese source strings are the stable lookup keys; rows contain English, Japanese, Korean.
    static let translations:[String:[String]] = {
        guard let url=Bundle.main.url(forResource:"Localizations",withExtension:"json"),
              let data=try? Data(contentsOf:url),let table=try? JSONDecoder().decode([String:[String]].self,from:data) else {return [:]}
        return table
    }()
    static func text(_ key:String,language:AppLanguage,values:[String:String]=[:])->String {
        let template:String
        if let index=language.translationIndex,let row=translations[key],row.indices.contains(index) {template=row[index]}
        else {template=key}
        // Replace in one pass so a user's name containing braces stays literal.
        var result=template
        for match in placeholder.matches(in:template,range:NSRange(template.startIndex...,in:template)).reversed() {
            guard let tokenRange=Range(match.range(at:1),in:template),let range=Range(match.range,in:result),let value=values[String(template[tokenRange])] else {continue}
            result.replaceSubrange(range,with:value)
        }
        return result
    }
}

struct LanguagePicker:View {
    @ObservedObject var store:CompanionStore
    var body:some View {
        VStack(alignment:.leading,spacing:7) {
            Label(store.t("語言"),systemImage:"globe").font(.system(size:12,weight:.semibold)).foregroundStyle(Palette.green)
            Picker(store.t("語言"),selection:Binding(get:{store.language},set:{store.setLanguage($0)})) {
                ForEach(AppLanguage.allCases) {language in Text(language.nativeName).tag(language)}
            }.labelsHidden().pickerStyle(.menu).frame(maxWidth:.infinity,alignment:.leading)
                .accessibilityIdentifier("language-picker")
        }
    }
}

extension AppDelegate {
    func refreshLanguage() {
        createMenus()
        home?.title=store.t("函吉的小日子")
        for (id,panel) in companions {panel.title=CatIdentity.named(id).displayName(in:store.language)}
        for panel in propPanels.values {panel.contentView?.toolTip=store.t("拖曳擺放，按右鍵收起")}
        wandPanel?.contentView?.toolTip=store.t("拖曳木棒，羽毛會自然擺盪；按右鍵收起。")
    }
}

extension CompanionStore {
    var language:AppLanguage {AppLanguage(rawValue:preferences.languageCode) ?? AppLanguage.preferred()}
    func t(_ key:String,_ values:[String:String]=[:])->String {L10n.text(key,language:language,values:values)}
    func setLanguage(_ value:AppLanguage) {
        guard preferences.languageCode != value.rawValue else {return}
        preferences.languageCode=value.rawValue;save();languageDidChange?()
    }
    var greeting:String {
        let greeting=t(CompanionWords.greeting(hour:Calendar.current.component(.hour,from:Date())))
        let name=preferences.nickname.trimmingCharacters(in:.whitespacesAndNewlines)
        return name.isEmpty || name == "妳" ? greeting:t("{name}，{greeting}",["name":name,"greeting":greeting])
    }
}

extension CatIdentity {
    func displayName(in language:AppLanguage)->String {
        switch language {
        case .traditionalChinese:return displayName
        case .english:return englishName
        case .japanese:return (["hanji":"ハンジ","ganma":"ガンマ","olen":"オーレン","tudou":"トゥドウ"][id] ?? englishName)+" "+englishName
        case .korean:return (["hanji":"한지","ganma":"간마","olen":"올렌","tudou":"투도우"][id] ?? englishName)+" "+englishName
        }
    }
}
