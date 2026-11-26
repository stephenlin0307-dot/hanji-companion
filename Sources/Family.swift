import Foundation

struct CatIdentity: Identifiable {
    let id: String
    let name: String
    let englishName: String
    let detail: String
    let introduction: String
    static let all: [CatIdentity] = [
        .init(id: "hanji", name: "函吉", englishName:"Hanji", detail: "奶油折耳", introduction: "圓滾滾的溫柔小夥伴"),
        .init(id: "ganma", name: "柑罵", englishName:"Ganma", detail: "深色虎斑", introduction: "忠心又好奇，最愛跟在旁邊"),
        .init(id: "olen", name: "黑輪", englishName:"Olen", detail: "優雅黑貓", introduction: "安靜觀察，把陪伴藏在眼神裡"),
        .init(id: "tudou", name: "土豆", englishName:"Tudou", detail: "橘白大暖貓", introduction: "慢悠悠的，最適合一起窩著")
    ]
    var displayName:String {name+" "+englishName}
    static func named(_ id: String) -> CatIdentity { all.first { $0.id == id } ?? all[0] }
}

struct CatRuntime {
    var action: CareAction?
    var toyID: String?
    var walkingRow: Int?
    var roomWalkingRow: Int?
    var message = "今天也一起待著吧。"
    var bubbleUntil = Date.distantPast
    var actionUntil = Date.distantPast
    var nextDecision = Date().addingTimeInterval(Double.random(in: 12...35))
    var isSeekingAttention = false
    var socialPartner: String?
    var roomOffset: Double = 0
    var roomY: Double = 202
    var roomMeal: MealActivity?
    var desktopMeal: MealActivity?
    var roomShop:ShopActivity?
    var desktopShop:ShopActivity?
    var facingLeft = false
    var roomPaw = PawStrike()
    var desktopPaw = PawStrike()
}

enum DailyLife {
    static func choose(for pet: PetProgress, roll: Int) -> CareAction? {
        if pet.hydration < 57 { return .water }
        if pet.fullness < 57 { return .kibble }
        if pet.energy < 48 { return .rest }
        switch roll % 10 {
        case 0, 1: return .rest
        case 2, 3: return .wand
        case 4: return .water
        case 5: return .kibble
        case 6: return .cuddle
        default: return nil
        }
    }
    static func duration(_ action: CareAction?) -> Double {
        switch action { case .rest: return 50; case .wand: return 16; case .water, .kibble, .toast: return 12; case .cuddle: return 12; case nil: return 6 }
    }
    static func words(_ action: CareAction?, name: String) -> String {
        switch action {
        case .rest: return "\(name)把小爪收好，\n安心打起盹來。"
        case .water: return "\(name)自己去喝水了。\n妳也要照顧自己喔。"
        case .kibble, .toast: return "\(name)慢慢吃著點心，\n一邊偷偷看著妳。"
        case .wand: return "\(name)找到好玩的東西，\n開始忙著追追跑跑。"
        case .cuddle: return "\(name)理了理毛，\n舒服地伸個懶腰。"
        case nil: return "\(name)正在附近巡邏，\n等等就回來陪妳。"
        }
    }
}

func runFamilyTests() {
    var pet = PetProgress()
    pet.hydration = 30
    precondition(DailyLife.choose(for: pet, roll: 8) == .water)
    pet.hydration = 90; pet.fullness = 30
    precondition(DailyLife.choose(for: pet, roll: 8) == .kibble)
    pet.fullness = 90; pet.energy = 30
    precondition(DailyLife.choose(for: pet, roll: 8) == .rest)
    var family = Dictionary(uniqueKeysWithValues: CatIdentity.all.map { ($0.id, PetProgress()) })
    let original = family["olen"]!.fullness
    family["ganma"]!.care(.toast, at: Date())
    precondition(family["olen"]!.fullness == original)
    let restored = try! JSONDecoder().decode([String: PetProgress].self, from: JSONEncoder().encode(family))
    precondition(restored.count == 4 && Set(restored.keys) == Set(CatIdentity.all.map(\.id)))
    print("PASS: four distinct pets, independent care, family persistence, autonomous need priorities")
}
