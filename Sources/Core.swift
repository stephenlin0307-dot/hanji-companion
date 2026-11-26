import Foundation

struct CompanionPreferences: Codable {
    var languageCode = AppLanguage.preferred().rawValue
    var nickname = "妳"
    var personalMessage = "無論今天過得怎麼樣，回到這裡，就有人陪妳。"
    var remindersEnabled = false
    var reminderMinutes = 45
    var alwaysOnTop = true
    var showCompanion = true
    var roaming = true
    var reducedMotion = false
    var soundEnabled = true
    var soundVolume: Double = 0.30
    var autonomous = true
    var attentionSeeking = true
    var attentionMinutes = 8
    var summonedCats = ["hanji", "ganma", "olen", "tudou"]
    var catPositions: [String: [Double]] = [:]
    var roomPropPositions: [String: [Double]] = [:]
    // Food visibility is separate from the remembered placement of the next serving.
    var visibleMealProps: [String] = []
    var visibleRoomToys: [String]?
    var placedFurniture: [String] = []
    var desktopPropPositions: [String: [Double]] = [:]
    var petX: Double?
    var petY: Double?
    var todayKey = ""
    var todayMood = ""
    var focusSessions = 0
    var completedDay = ""
}

enum Feeling: String, CaseIterable, Identifiable {
    case sunny = "開心", cloudy = "平平的", tired = "有點累", rainy = "低落"
    var id: String { rawValue }
    var symbol: String {
        switch self { case .sunny: return "sun.max.fill"; case .cloudy: return "cloud.fill"; case .tired: return "moon.zzz.fill"; case .rainy: return "cloud.rain.fill" }
    }
    var response: String {
        switch self {
        case .sunny: return "妳開心，我也跟著開心！\n今天的小確幸，分我一點點 ♡"
        case .cloudy: return "平平淡淡的一天也很好。\n我們就這樣，慢慢一起過。"
        case .tired: return "辛苦了，先把肩膀放鬆。\n休息一下也沒關係，我陪妳。"
        case .rainy: return "不用急著變開心。\n今天的妳，也值得一個抱抱。"
        }
    }
}

struct FocusClock {
    enum Phase: Equatable { case idle, running, paused }
    var phase: Phase = .idle
    var duration: TimeInterval = 25 * 60
    var remaining: TimeInterval = 25 * 60
    var deadline: Date?

    mutating func select(minutes: Int) {
        duration = Double(minutes * 60)
        reset()
    }
    mutating func start(at now: Date) {
        guard phase != .running else { return }
        if remaining <= 0 { remaining = duration }
        deadline = now.addingTimeInterval(remaining)
        phase = .running
    }
    mutating func pause(at now: Date) {
        guard phase == .running else { return }
        remaining = max(0, deadline?.timeIntervalSince(now) ?? remaining)
        deadline = nil
        phase = .paused
    }
    mutating func reset() {
        remaining = duration
        deadline = nil
        phase = .idle
    }
    mutating func tick(at now: Date) -> Bool {
        guard phase == .running, let deadline else { return false }
        remaining = max(0, deadline.timeIntervalSince(now))
        if remaining <= 0 {
            self.deadline = nil
            phase = .idle
            return true
        }
        return false
    }
    var display: String {
        let seconds = Int(ceil(max(0, remaining)))
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
    var progress: Double { min(1, max(0, 1 - remaining / duration)) }
}

enum CompanionWords {
    static let everyday = [
        "不用每一天都很厲害。\n今天有好好照顧自己，就很棒了。",
        "我把今天的好運氣，\n偷偷放在妳的口袋裡了。",
        "事情一件一件來，\n我會在旁邊陪妳。",
        "伸個懶腰吧。\n妳已經努力好一陣子了。",
        "就算什麼都不說，\n一起待著也很好。",
        "今天也要記得，\n把一點溫柔留給自己。"
    ]
    static let cuddles = ["收到摸摸！\n再靠近妳一點點 ♡", "把軟軟的抱抱送給妳。\n今天也很喜歡妳！", "嘿嘿，我在這裡。\n一直都在這個小角落。"]
    static func greeting(hour: Int) -> String {
        switch hour {
        case 5..<11: return "早安，今天也一起慢慢來。"
        case 11..<17: return "午安，留一點時間給自己。"
        case 17..<23: return "晚安，辛苦了一整天。"
        default: return "夜深了，我陪妳慢慢休息。"
        }
    }
    static func dayKey(_ date: Date = Date()) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
    }
}

func runCoreTests() {
    var clock = FocusClock()
    let start = Date(timeIntervalSince1970: 1000)
    clock.select(minutes: 1)
    precondition(clock.display == "01:00")
    clock.start(at: start)
    precondition(!clock.tick(at: start.addingTimeInterval(15)))
    precondition(clock.display == "00:45")
    clock.pause(at: start.addingTimeInterval(20))
    precondition(clock.remaining == 40)
    precondition(!clock.tick(at: start.addingTimeInterval(500)))
    clock.start(at: start.addingTimeInterval(500))
    precondition(clock.tick(at: start.addingTimeInterval(541)))
    precondition(!clock.tick(at: start.addingTimeInterval(542)), "Completion must fire only once")
    precondition(clock.display == "00:00")
    clock.reset()
    precondition(clock.display == "01:00")
    let encoded = try! JSONEncoder().encode(CompanionPreferences())
    let decoded = try! JSONDecoder().decode(CompanionPreferences.self, from: encoded)
    precondition(decoded.nickname == "妳" && !decoded.remindersEnabled)
    precondition(Feeling.allCases.allSatisfy { !$0.response.isEmpty })
    print("PASS: focus pause/resume, deadline after sleep, single completion, reset, preference round-trip, mood responses")
}
