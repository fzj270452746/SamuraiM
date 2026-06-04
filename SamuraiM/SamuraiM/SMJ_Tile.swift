//
//  SMJ_Tile.swift
//  Samurai Mahjong
//
//  Core tile model for Japanese (Riichi) Mahjong — 136 tiles.
//  Pure value types so they fit cleanly into the Redux-like state.
//

import Foundation

/// The four suits of a standard Japanese mahjong set.
enum SMJ_Suit: Int, Codable, CaseIterable {
    case man   // 萬 — characters
    case pin   // 筒 — circles
    case sou   // 索 — bamboo
    case honor // 字牌 — winds + dragons

    var isNumberSuit: Bool { self != .honor }
}

/// Honor tiles. East/South/West/North winds and the three dragons.
enum SMJ_Honor: Int, Codable, CaseIterable {
    case east = 1, south, west, north   // winds 1...4
    case white = 5, green, red          // dragons 5...7 (white/hatsu/chun)

    var isWind: Bool { rawValue <= 4 }
    var isDragon: Bool { rawValue >= 5 }
}

/// A single mahjong tile.
///
/// `suit` + `rank` identify the *kind* of tile; `id` is unique per physical
/// tile so the SceneKit layer can track 136 distinct nodes. `isRedDora`
/// marks the red five (赤ドラ) variants of the number-five tiles.
struct SMJ_Tile: Codable, Equatable, Hashable, Identifiable {
    let id: Int            // 0..<136 unique physical id
    let suit: SMJ_Suit
    let rank: Int          // number suits: 1...9, honors: SMJ_Honor.rawValue
    let isRedDora: Bool

    init(id: Int, suit: SMJ_Suit, rank: Int, isRedDora: Bool = false) {
        self.id = id
        self.suit = suit
        self.rank = rank
        self.isRedDora = isRedDora
    }

    /// Two tiles are the "same kind" when suit+rank match (ignoring id / red flag).
    func sameKind(as other: SMJ_Tile) -> Bool {
        suit == other.suit && rank == other.rank
    }

    /// A stable key for the kind of tile, used in counting maps.
    var kindKey: Int { suit.rawValue * 100 + rank }

    var honor: SMJ_Honor? {
        suit == .honor ? SMJ_Honor(rawValue: rank) : nil
    }

    /// Terminal (1 or 9) or honor — used by yaku such as tanyao / kokushi.
    var isTerminalOrHonor: Bool {
        if suit == .honor { return true }
        return rank == 1 || rank == 9
    }

    var isHonor: Bool { suit == .honor }

    /// Short English label, e.g. "5m", "E", "Wh".
    var shortLabel: String {
        switch suit {
        case .man: return "\(rank)m"
        case .pin: return "\(rank)p"
        case .sou: return "\(rank)s"
        case .honor:
            switch SMJ_Honor(rawValue: rank)! {
            case .east: return "E"
            case .south: return "S"
            case .west: return "W"
            case .north: return "N"
            case .white: return "Wh"
            case .green: return "Gr"
            case .red: return "Rd"
            }
        }
    }

    /// The glyph drawn on the tile face (kanji where natural).
    var faceGlyph: String {
        switch suit {
        case .man: return "\(rank)萬"
        case .pin: return "\(rank)"      // pin draws circles, number shown small
        case .sou: return "\(rank)"      // sou draws bamboo, number shown small
        case .honor:
            switch SMJ_Honor(rawValue: rank)! {
            case .east: return "東"
            case .south: return "南"
            case .west: return "西"
            case .north: return "北"
            case .white: return "白"
            case .green: return "發"
            case .red: return "中"
            }
        }
    }
}

/// Calling type for melds (open / closed sets).
enum SMJ_MeldKind: Int, Codable {
    case chi        // sequence (open)
    case pon        // triplet (open)
    case minkan     // open kan
    case ankan      // closed kan
    case shouminkan // added kan (pon -> kan)
}

/// A revealed/called group of tiles.
struct SMJ_Meld: Codable, Equatable {
    let kind: SMJ_MeldKind
    let tiles: [SMJ_Tile]
    /// Seat (0 player, 1..3 opponents) the called tile came from. -1 for closed.
    let calledFrom: Int

    var isKan: Bool {
        kind == .minkan || kind == .ankan || kind == .shouminkan
    }
    var isConcealed: Bool { kind == .ankan }

    /// The "kind" representative tile (suit/rank) for scoring purposes.
    var representative: SMJ_Tile { tiles[0] }
}

/// Builds and shuffles the 136-tile wall.
enum SMJ_TileFactory {

    /// Returns a fresh, shuffled wall of 136 tiles using the supplied RNG so
    /// the deal is reproducible from a seed (keeps the reducer testable).
    static func buildWall<G: RandomNumberGenerator>(using rng: inout G) -> [SMJ_Tile] {
        var tiles: [SMJ_Tile] = []
        var nextID = 0

        func addNumberSuit(_ suit: SMJ_Suit) {
            for rank in 1...9 {
                for copy in 0..<4 {
                    // One red-five per number suit (copy index 0 of rank 5).
                    let red = (rank == 5 && copy == 0)
                    tiles.append(SMJ_Tile(id: nextID, suit: suit, rank: rank, isRedDora: red))
                    nextID += 1
                }
            }
        }

        addNumberSuit(.man)
        addNumberSuit(.pin)
        addNumberSuit(.sou)

        for honor in SMJ_Honor.allCases {
            for _ in 0..<4 {
                tiles.append(SMJ_Tile(id: nextID, suit: .honor, rank: honor.rawValue))
                nextID += 1
            }
        }

        tiles.shuffle(using: &rng)
        return tiles
    }

    /// Given a dora *indicator*, return the kind that is the actual dora.
    static func doraTile(forIndicator indicator: SMJ_Tile) -> (suit: SMJ_Suit, rank: Int) {
        switch indicator.suit {
        case .man, .pin, .sou:
            let next = indicator.rank == 9 ? 1 : indicator.rank + 1
            return (indicator.suit, next)
        case .honor:
            let h = SMJ_Honor(rawValue: indicator.rank)!
            if h.isWind {
                // E->S->W->N->E
                let next = indicator.rank == 4 ? 1 : indicator.rank + 1
                return (.honor, next)
            } else {
                // White->Green->Red->White  (raw 5,6,7)
                let next = indicator.rank == 7 ? 5 : indicator.rank + 1
                return (.honor, next)
            }
        }
    }
}
