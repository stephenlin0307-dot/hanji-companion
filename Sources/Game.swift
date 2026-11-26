import Foundation

enum CareAction: String, CaseIterable, Identifiable {
    case toast, kibble, water, wand, cuddle, rest
    var id: String { rawValue }
    var title: String {
        switch self { case .toast: return "吃吐司"; case .kibble: return "吃飼料"; case .water: return "喝水水"; case .wand: return "逗貓棒"; case .cuddle: return "摸摸牠"; case .rest: return "睡一下" }
    }
    var emoji: String {
        switch self { case .toast: return "🍞"; case .kibble: return "🥣"; case .water: return "💧"; case .wand: return "🪶"; case .cuddle: return "🤍"; case .rest: return "🌙" }
    }
    var words: String {
        switch self {
        case .toast: return "啊嗚，一小口吐司！\n有妳陪著，點心都變好吃了。"
        case .kibble: return "喀滋喀滋……\n吃飽飽，等等再陪妳玩！"
        case .water: return "咕嚕咕嚕。\n妳也要記得喝水喔。"
        case .wand: return "抓到了！再一次！\n今天的狩獵高手就是我。"
        case .cuddle: return "呼嚕呼嚕……\n最喜歡妳的摸摸了。"
        case .rest: return "把小爪收好，瞇一下。\n妳也可以放慢一點點。"
        }
    }
    var spriteRow: Int {
        switch self { case .toast, .kibble, .water: return 8; case .wand: return 4; case .cuddle: return 3; case .rest: return 0 }
    }
}

struct ShopItem: Identifiable {
    let id: String
    let name: String
    let emoji: String
    let price: Int
    let description: String
    let isFurniture: Bool
    static let catalog: [ShopItem] = [
        .init(id: "ball", name: "毛線球", emoji: "🧶", price: 35, description: "伸爪推一推，再追著球跑。", isFurniture: false),
        .init(id: "box", name: "秘密紙箱", emoji: "📦", price: 50, description: "跳進紙箱，探頭看看再躲回去。", isFurniture: true),
        .init(id: "fish", name: "小魚抱枕", emoji: "🐟", price: 65, description: "抱緊小魚，翻過來又滾過去。", isFurniture: false),
        .init(id: "plant", name: "窗邊小盆栽", emoji: "🪴", price: 80, description: "湊近咬咬貓草，看草葉輕輕晃動。", isFurniture: true),
        .init(id: "bed", name: "雲朵小床", emoji: "🛏️", price: 100, description: "跳上軟床，縮成一團休息。", isFurniture: true),
        .init(id: "castle", name: "貓咪跳台", emoji: "🏰", price: 160, description: "跳上高處坐一會兒，再跳回地面。", isFurniture: true)
    ]
}

struct PetProgress: Codable {
    var fullness: Double = 78
    var hydration: Double = 80
    var happiness: Double = 85
    var energy: Double = 90
    var experience = 0
    var coins = 60
    var owned: [String] = []
    var decoration = ""
    var lastUpdated = Date()
    var lastReward = Date.distantPast
    var giftDay = ""
    var interactions = 0
    var level: Int { 1 + experience / 80 }
    var levelProgress: Double { Double(experience % 80) / 80 }
    var bondTitle: String {
        switch level { case 1: return "初見就喜歡"; case 2...3: return "熟悉妳的腳步聲"; case 4...6: return "最黏人的小夥伴"; default: return "彼此的安心小角落" }
    }

    mutating func decay(at now: Date) {
        let hours = min(12, max(0, now.timeIntervalSince(lastUpdated) / 3600))
        fullness = max(25, fullness - hours * 2.0)
        hydration = max(25, hydration - hours * 2.4)
        happiness = max(35, happiness - hours * 1.2)
        energy = min(100, energy + hours * 4)
        lastUpdated = now
    }
    @discardableResult mutating func care(_ action: CareAction, at now: Date) -> Int {
        decay(at: now)
        switch action {
        case .toast: fullness = min(100, fullness + 12); happiness = min(100, happiness + 5)
        case .kibble: fullness = min(100, fullness + 24)
        case .water: hydration = min(100, hydration + 28)
        case .wand: happiness = min(100, happiness + 24); energy = max(25, energy - 6)
        case .cuddle: happiness = min(100, happiness + 12)
        case .rest: energy = min(100, energy + 25)
        }
        interactions += 1
        if now.timeIntervalSince(lastReward) >= 10 {
            coins += 3; experience += 6; lastReward = now
            return 3
        }
        return 0
    }
    mutating func claimGift(on day: String) -> Bool {
        guard giftDay != day else { return false }
        giftDay = day; coins += 20; experience += 10
        return true
    }
    mutating func purchase(_ item: ShopItem) -> Bool {
        guard !owned.contains(item.id), coins >= item.price else { return false }
        coins -= item.price; owned.append(item.id)
        if item.isFurniture { decoration = item.id }
        return true
    }
}

func runGameTests() {
    var pet = PetProgress()
    let now = Date()
    precondition(pet.care(.water, at: now) == 3 && pet.hydration == 100)
    precondition(pet.care(.water, at: now) == 0, "Rapid clicks must not mint repeated rewards")
    precondition(pet.purchase(ShopItem.catalog[0]))
    let balance = pet.coins
    precondition(!pet.purchase(ShopItem.catalog[0]) && pet.coins == balance)
    precondition(!pet.purchase(ShopItem.catalog[5]) && pet.coins == balance)
    precondition(pet.claimGift(on: "2026-11-25"))
    precondition(!pet.claimGift(on: "2026-11-25"))
    pet.decay(at: now.addingTimeInterval(86400 * 100))
    precondition(pet.fullness >= 25 && pet.hydration >= 25 && pet.happiness >= 35)
    let data = try! JSONEncoder().encode(pet)
    let reloaded = try! JSONDecoder().decode(PetProgress.self, from: data)
    precondition(reloaded.coins == pet.coins && reloaded.owned == pet.owned)
    print("PASS: care caps, reward cooldown, purchase ownership, insufficient funds, daily gift, gentle offline decay, save round-trip")
}
