import Foundation

/// The content tables behind "Island Tycoon": the five maps and their
/// twenty lands, the six characters and the sixteen chance cards. Every
/// entry has a stable string id; saves refer to these ids only, so a land
/// renamed or a card dropped later never breaks a game in progress.
nonisolated enum IslandContent {
    /// A map's lands in ring order, four to a color group; ids are
    /// `land.<map>.<slug>`, names live in Localizable under `island.<id>`.
    struct MapInfo: Equatable {
        let id: String
        /// Cycles cleared before the map can be picked.
        let unlockCycle: Int
        let lands: [String]
    }

    static let maps: [MapInfo] = [
        map("north", unlock: 0, [
            "keelung", "jiufen", "yehliu", "jinshan",
            "daxi", "shimen", "zhongli", "lalashan",
            "neiwan", "beipu", "nanliao", "zhubei",
            "yingge", "sanxia", "bali", "tamsui",
            "beitou", "shilin", "ximending", "xinyi"
        ]),
        map("central", unlock: 1, [
            "nanzhuang", "sanyi", "shengxing", "tongxiao",
            "gukeng", "douliu", "beigang", "xiluo",
            "wanggong", "tianwei", "baguashan", "lukang",
            "zhushan", "jiji", "cingjing", "sunmoonlake",
            "dajia", "gaomei", "tunghai", "fengjia"
        ]),
        map("south", unlock: 2, [
            "budai", "dongshi", "fenqihu", "alishan",
            "jiadong", "sandimen", "wutai", "donggang",
            "yanshui", "qigu", "chihkan", "anping",
            "meinong", "cijin", "lotuspond", "pier2",
            "manzhou", "eluanbi", "hengchun", "kenting"
        ]),
        map("east", unlock: 3, [
            "fuli", "yuli", "guangfu", "ruisui",
            "changbin", "shitiping", "chenggong", "dulan",
            "guanshan", "luye", "chishang", "zhiben",
            "liyulake", "qixingtan", "dongdamen", "taroko",
            "suao", "toucheng", "luodong", "jiaoxi"
        ]),
        map("islands", unlock: 4, [
            "juguang", "dongyin", "beigan", "nangan",
            "lieyu", "jinhu", "jinsha", "jincheng",
            "guishan", "liuqiu", "orchid", "greenisland",
            "huxi", "jibei", "xiyu", "baisha",
            "hujing", "wangan", "qimei", "magong"
        ])
    ]

    private static func map(_ slug: String, unlock: Int, _ lands: [String]) -> MapInfo {
        MapInfo(id: "map.\(slug)", unlockCycle: unlock, lands: lands.map { "land.\(slug).\($0)" })
    }

    static func mapIndex(of id: String) -> Int? {
        maps.firstIndex { $0.id == id }
    }

    static func isUnlocked(map: Int, cycle: Int) -> Bool { cycle >= maps[map].unlockCycle }

    static func isUnlocked(_ character: Character, cycle: Int) -> Bool { cycle >= character.unlockCycle }

    /// Land prices climb along the ring and from group to group, so the
    /// last stretch before Start is the dear part of every map; each map
    /// is 10% dearer than the one before it.
    static func price(land: Int, map: Int) -> Int {
        let base = 100 + 10 * land + 20 * (land / 4)
        let scaled = Double(base) * pow(1.1, Double(map))
        return Int((scaled / 10).rounded()) * 10
    }

    /// One passive perk each. Unlocked one per cycle cleared, in this order.
    enum Character: String, CaseIterable {
        case student = "char.student"
        case grandma = "char.grandma"
        case taxi = "char.taxi"
        case engineer = "char.engineer"
        case sales = "char.sales"
        case keeper = "char.keeper"

        var unlockCycle: Int { Self.allCases.firstIndex(of: self) ?? 0 }
    }

    /// What a chance card does to whoever draws it.
    enum Effect: Equatable {
        case gain(Int)
        case pay(Int)
        case forward(Int)
        case back(Int)
        /// Every player still in sits out their next turn.
        case everyoneWaits
        case wait
        case collectFromEach(Int)
        case payEach(Int)
        /// Per upgrade level on the drawer's lands.
        case perUpgrade(Int)
        case toStart
        case nextCorner
    }

    enum Card: String, CaseIterable {
        case receipt = "card.receipt"
        case towed = "card.towed"
        case hitchhike = "card.hitchhike"
        case typhoonDay = "card.typhoon_day"
        case nightMarket = "card.night_market"
        case speeding = "card.speeding"
        case birthday = "card.birthday"
        case bubbleTea = "card.bubble_tea"
        case houseTax = "card.house_tax"
        case railTicket = "card.rail_ticket"
        case trafficJam = "card.traffic_jam"
        case redEnvelope = "card.red_envelope"
        case wrongBus = "card.wrong_bus"
        case toothache = "card.toothache"
        case raffle = "card.raffle"
        case cycling = "card.cycling"

        var effect: Effect {
            switch self {
            case .receipt: .gain(200)
            case .towed: .pay(100)
            case .hitchhike: .forward(3)
            case .typhoonDay: .everyoneWaits
            case .nightMarket: .gain(150)
            case .speeding: .pay(150)
            case .birthday: .collectFromEach(50)
            case .bubbleTea: .payEach(30)
            case .houseTax: .perUpgrade(40)
            case .railTicket: .toStart
            case .trafficJam: .wait
            case .redEnvelope: .gain(100)
            case .wrongBus: .back(2)
            case .toothache: .pay(80)
            case .raffle: .gain(250)
            case .cycling: .nextCorner
            }
        }

        /// The cards the temple keeper's blessing turns away.
        var isBad: Bool {
            switch effect {
            case .pay, .back, .everyoneWaits, .wait, .payEach, .perUpgrade: true
            case .gain, .forward, .collectFromEach, .toStart, .nextCorner: false
            }
        }
    }
}
