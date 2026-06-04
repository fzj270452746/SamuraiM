//
//  SMJ_JapaneseRuleEngine.swift
//  Samurai Mahjong
//
//  Riichi (Japanese competitive) mahjong rule engine.
//  Win detection, yaku recognition (>=12 implemented), fu counting,
//  dora, and final point calculation: fu * 2^(han + 2).
//
//  Kept as a pure, side-effect-free utility so it can be unit-tested and
//  driven from the reducer / coordinator without touching UI state.
//

import Foundation

/// A decomposed winning hand: the pair plus the four sets (melds count too).
struct SMJ_HandDecomposition {
    struct Group {
        enum Kind { case sequence, triplet, pair, kan }
        let kind: Kind
        let tiles: [SMJ_Tile]       // suit/rank meaningful; ids may be synthetic
        let isConcealed: Bool
        let fromMeld: Bool
    }
    var groups: [Group]
    var pair: Group
    var sets: [Group] { groups.filter { $0.kind != .pair } }
}

/// One scored yaku.
struct SMJ_Yaku {
    let name: String
    let han: Int
    let yakuman: Bool
}

/// The full result of scoring a winning hand.
struct SMJ_ScoreResult {
    let yaku: [SMJ_Yaku]
    let fu: Int
    let han: Int
    let doraCount: Int
    let isYakuman: Bool
    let points: Int          // points the winner gains (ron from discarder, or total tsumo)
    var hasYaku: Bool { !yaku.isEmpty || isYakuman }

    /// Compact English summary for the result banner.
    var summary: String {
        if isYakuman {
            return yaku.map { $0.name }.joined(separator: " + ") + "  •  Yakuman  •  \(points) pts"
        }
        let han = self.han + doraCount
        return "\(han) han \(fu) fu  •  \(points) pts"
    }
}

/// Context the scorer needs beyond the tiles themselves.
struct SMJ_WinContext {
    var seatWind: SMJ_Honor          // player's seat wind
    var roundWind: SMJ_Honor         // prevailing wind (East by default)
    var isTsumo: Bool                // self-draw vs ron
    var isRiichi: Bool
    var isIppatsu: Bool
    var isMenzen: Bool               // fully concealed (no open melds)
    var doraIndicators: [SMJ_Tile]
    var uraDoraIndicators: [SMJ_Tile]
    var winningTile: SMJ_Tile
    /// Iai "Musou" effect — doubles total han this turn.
    var doubleHan: Bool = false
    /// Sword inscription "Daiten" — +1 han if hand has >=2 triplets.
    var inscriptionDaiten: Bool = false
    /// Sword inscription "Onimaru" — +1 dora-equivalent han when a kan exists.
    var inscriptionOnimaruBonus: Int = 0
}

enum SMJ_JapaneseRuleEngine {

    // MARK: - Counting helper

    /// Builds a 34-kind count array indexed by a compact id.
    /// 0..8 man1-9, 9..17 pin1-9, 18..26 sou1-9, 27..33 honors(E,S,W,N,Wh,Gr,Rd)
    static func compactIndex(_ tile: SMJ_Tile) -> Int {
        switch tile.suit {
        case .man: return tile.rank - 1
        case .pin: return 9 + tile.rank - 1
        case .sou: return 18 + tile.rank - 1
        case .honor: return 27 + tile.rank - 1
        }
    }

    static func counts(_ tiles: [SMJ_Tile]) -> [Int] {
        var c = Array(repeating: 0, count: 34)
        for t in tiles { c[compactIndex(t)] += 1 }
        return c
    }

    // MARK: - Win detection

    /// Is the set of `concealed` tiles (plus already-called `melds`) a winning hand?
    /// `concealed` should be the full concealed portion *including* the winning tile.
    static func isWinningHand(concealed: [SMJ_Tile], melds: [SMJ_Meld]) -> Bool {
        let needSets = 4 - melds.count
        var c = counts(concealed)
        // Standard hands
        if canFormStandard(&c, setsNeeded: needSets, needPair: true) { return true }
        // Seven pairs (only when fully concealed, no melds)
        if melds.isEmpty && isSevenPairs(concealed) { return true }
        // Thirteen orphans
        if melds.isEmpty && isKokushi(concealed) { return true }
        return false
    }

    static func isSevenPairs(_ tiles: [SMJ_Tile]) -> Bool {
        guard tiles.count == 14 else { return false }
        let c = counts(tiles)
        var pairs = 0
        for n in c {
            if n == 2 { pairs += 1 }
            else if n != 0 { return false }   // seven *distinct* pairs
        }
        return pairs == 7
    }

    static func isKokushi(_ tiles: [SMJ_Tile]) -> Bool {
        guard tiles.count == 14 else { return false }
        let terminalsHonors: [Int] = [0, 8, 9, 17, 18, 26, 27, 28, 29, 30, 31, 32, 33]
        let c = counts(tiles)
        var hasPair = false
        for i in 0..<34 {
            if terminalsHonors.contains(i) {
                if c[i] == 0 { return false }
                if c[i] == 2 { hasPair = true }
                if c[i] > 2 { return false }
            } else if c[i] != 0 {
                return false
            }
        }
        return hasPair
    }

    /// Recursive standard-hand check operating on a mutable count array.
    private static func canFormStandard(_ c: inout [Int], setsNeeded: Int, needPair: Bool) -> Bool {
        if needPair {
            for i in 0..<34 where c[i] >= 2 {
                c[i] -= 2
                if canFormStandard(&c, setsNeeded: setsNeeded, needPair: false) {
                    c[i] += 2
                    return true
                }
                c[i] += 2
            }
            return false
        }
        if setsNeeded == 0 {
            return c.allSatisfy { $0 == 0 }
        }
        // find first non-empty
        guard let i = c.firstIndex(where: { $0 > 0 }) else { return setsNeeded == 0 }

        // triplet
        if c[i] >= 3 {
            c[i] -= 3
            if canFormStandard(&c, setsNeeded: setsNeeded - 1, needPair: false) {
                c[i] += 3
                return true
            }
            c[i] += 3
        }
        // sequence (number suits only, not crossing suit boundary)
        if i < 27 {
            let posInSuit = i % 9
            if posInSuit <= 6 && c[i] > 0 && c[i + 1] > 0 && c[i + 2] > 0 {
                c[i] -= 1; c[i + 1] -= 1; c[i + 2] -= 1
                if canFormStandard(&c, setsNeeded: setsNeeded - 1, needPair: false) {
                    c[i] += 1; c[i + 1] += 1; c[i + 2] += 1
                    return true
                }
                c[i] += 1; c[i + 1] += 1; c[i + 2] += 1
            }
        }
        return false
    }

    // MARK: - Tenpai / waits

    /// Is the 13-tile concealed hand (plus melds) tenpai (one away from a win)?
    static func isTenpai(concealed: [SMJ_Tile], melds: [SMJ_Meld]) -> Bool {
        return !winningTiles(concealed: concealed, melds: melds).isEmpty
    }

    /// Returns the kinds (one representative tile each) that complete the hand.
    static func winningTiles(concealed: [SMJ_Tile], melds: [SMJ_Meld]) -> [SMJ_Tile] {
        var results: [SMJ_Tile] = []
        for i in 0..<34 {
            let probe = tileForCompactIndex(i)
            if isWinningHand(concealed: concealed + [probe], melds: melds) {
                results.append(probe)
            }
        }
        return results
    }

    static func tileForCompactIndex(_ i: Int) -> SMJ_Tile {
        if i < 9 { return SMJ_Tile(id: -1 - i, suit: .man, rank: i + 1) }
        if i < 18 { return SMJ_Tile(id: -1 - i, suit: .pin, rank: i - 9 + 1) }
        if i < 27 { return SMJ_Tile(id: -1 - i, suit: .sou, rank: i - 18 + 1) }
        return SMJ_Tile(id: -1 - i, suit: .honor, rank: i - 27 + 1)
    }

    // MARK: - Decomposition (best for scoring)

    /// Returns one valid standard decomposition (groups + pair) or nil.
    private static func decompose(concealed: [SMJ_Tile], melds: [SMJ_Meld]) -> SMJ_HandDecomposition? {
        var c = counts(concealed)
        var collected: [SMJ_HandDecomposition.Group] = []
        var pair: SMJ_HandDecomposition.Group?

        func tilesFor(_ index: Int, count: Int) -> [SMJ_Tile] {
            Array(repeating: tileForCompactIndex(index), count: count)
        }

        func seqTiles(_ i: Int) -> [SMJ_Tile] {
            [tileForCompactIndex(i), tileForCompactIndex(i + 1), tileForCompactIndex(i + 2)]
        }

        let setsNeeded = 4 - melds.count

        func recurse(setsLeft: Int) -> Bool {
            if setsLeft == 0 {
                return c.allSatisfy { $0 == 0 }
            }
            guard let i = c.firstIndex(where: { $0 > 0 }) else { return false }
            if c[i] >= 3 {
                c[i] -= 3
                collected.append(.init(kind: .triplet, tiles: tilesFor(i, count: 3),
                                       isConcealed: true, fromMeld: false))
                if recurse(setsLeft: setsLeft - 1) { return true }
                collected.removeLast()
                c[i] += 3
            }
            if i < 27 {
                let pos = i % 9
                if pos <= 6 && c[i] > 0 && c[i + 1] > 0 && c[i + 2] > 0 {
                    c[i] -= 1; c[i + 1] -= 1; c[i + 2] -= 1
                    collected.append(.init(kind: .sequence, tiles: seqTiles(i),
                                           isConcealed: true, fromMeld: false))
                    if recurse(setsLeft: setsLeft - 1) { return true }
                    collected.removeLast()
                    c[i] += 1; c[i + 1] += 1; c[i + 2] += 1
                }
            }
            return false
        }

        for p in 0..<34 where c[p] >= 2 {
            c[p] -= 2
            pair = .init(kind: .pair, tiles: tilesFor(p, count: 2), isConcealed: true, fromMeld: false)
            collected.removeAll()
            if recurse(setsLeft: setsNeeded) {
                // append meld groups
                for m in melds {
                    let kind: SMJ_HandDecomposition.Group.Kind =
                        (m.kind == .chi) ? .sequence : (m.isKan ? .kan : .triplet)
                    collected.append(.init(kind: kind, tiles: m.tiles,
                                           isConcealed: m.isConcealed, fromMeld: true))
                }
                var groups = collected
                groups.append(pair!)
                return SMJ_HandDecomposition(groups: groups, pair: pair!)
            }
            c[p] += 2
        }
        return nil
    }

    // MARK: - Scoring entry point

    static func score(concealed: [SMJ_Tile], melds: [SMJ_Meld], context: SMJ_WinContext) -> SMJ_ScoreResult {
        // --- Yakuman checks first ---
        var yakumanList: [SMJ_Yaku] = []
        if context.isMenzen && isKokushi(concealed) {
            yakumanList.append(.init(name: "Thirteen Orphans", han: 13, yakuman: true))
        }
        if let fourConcealed = checkFourConcealedTriplets(concealed: concealed, melds: melds, context: context) {
            yakumanList.append(fourConcealed)
        }
        if checkBigThreeDragons(concealed: concealed, melds: melds) {
            yakumanList.append(.init(name: "Big Three Dragons", han: 13, yakuman: true))
        }

        if !yakumanList.isEmpty {
            let isDealer = context.seatWind == .east
            let basePoints = 8000 // single yakuman base
            let points = isDealer ? basePoints * 6 : basePoints * 4
            return SMJ_ScoreResult(yaku: yakumanList, fu: 0,
                                   han: yakumanList.reduce(0) { $0 + $1.han },
                                   doraCount: 0, isYakuman: true, points: points)
        }

        // --- Seven pairs special path ---
        if context.isMenzen && melds.isEmpty && isSevenPairs(concealed) {
            return scoreSevenPairs(concealed: concealed, context: context)
        }

        // --- Standard decomposition ---
        guard let decomp = decompose(concealed: concealed, melds: melds) else {
            return SMJ_ScoreResult(yaku: [], fu: 0, han: 0, doraCount: 0, isYakuman: false, points: 0)
        }

        var yaku: [SMJ_Yaku] = []

        // Riichi & friends
        if context.isRiichi { yaku.append(.init(name: "Riichi", han: 1, yakuman: false)) }
        if context.isIppatsu { yaku.append(.init(name: "Ippatsu", han: 1, yakuman: false)) }
        if context.isTsumo && context.isMenzen {
            yaku.append(.init(name: "Menzen Tsumo", han: 1, yakuman: false))
        }

        // Tanyao (all simples)
        if allSimples(decomp) { yaku.append(.init(name: "Tanyao", han: 1, yakuman: false)) }

        // Yakuhai (value tiles)
        yaku.append(contentsOf: yakuhai(decomp, context: context))

        // Pinfu
        if context.isMenzen && isPinfu(decomp, context: context) {
            yaku.append(.init(name: "Pinfu", han: 1, yakuman: false))
        }

        // Iipeikou (one set of identical sequences, concealed only)
        if context.isMenzen && iipeikou(decomp) {
            yaku.append(.init(name: "Iipeikou", han: 1, yakuman: false))
        }

        // Sanshoku doujun (three colour straight)
        if let s = sanshokuDoujun(decomp) { yaku.append(s) }

        // Ittsu (pure straight)
        if let s = ittsu(decomp) { yaku.append(s) }

        // Toitoi (all triplets)
        if toitoi(decomp) { yaku.append(.init(name: "Toitoi", han: 2, yakuman: false)) }

        // Sanankou (three concealed triplets)
        if sanankou(decomp, context: context) {
            yaku.append(.init(name: "Three Concealed Triplets", han: 2, yakuman: false))
        }

        // Chanta (terminal/honor in each set)
        if let s = chanta(decomp, context: context) { yaku.append(s) }

        // Honitsu / Chinitsu (half / full flush)
        if let s = flush(decomp, context: context) { yaku.append(s) }

        // Shousangen (little three dragons)
        if shousangen(decomp) {
            yaku.append(.init(name: "Little Three Dragons", han: 2, yakuman: false))
        }

        // Sword inscription Daiten: +1 han with >=2 triplets
        if context.inscriptionDaiten {
            let trips = decomp.sets.filter { $0.kind == .triplet || $0.kind == .kan }.count
            if trips >= 2 { yaku.append(.init(name: "Daiten Engraving", han: 1, yakuman: false)) }
        }

        // --- Dora ---
        var doraCount = countDora(concealed: concealed, melds: melds,
                                  indicators: context.doraIndicators)
        if context.isRiichi {
            doraCount += countDora(concealed: concealed, melds: melds,
                                   indicators: context.uraDoraIndicators)
        }
        doraCount += countRedDora(concealed: concealed, melds: melds)
        doraCount += context.inscriptionOnimaruBonus

        // --- Fu ---
        let fu = computeFu(decomp: decomp, context: context, isPinfu: yaku.contains { $0.name == "Pinfu" })

        var han = yaku.reduce(0) { $0 + $1.han }
        if context.doubleHan { han *= 2 } // Iai Musou (yaku han only; dora added after)

        let totalHan = han + doraCount
        let hasAnyYaku = !yaku.isEmpty
        let points = hasAnyYaku ? computePoints(han: totalHan, fu: fu, isDealer: context.seatWind == .east,
                                                isTsumo: context.isTsumo) : 0

        return SMJ_ScoreResult(yaku: yaku, fu: fu, han: han, doraCount: doraCount,
                               isYakuman: false, points: points)
    }

    // MARK: - Seven pairs scoring

    private static func scoreSevenPairs(concealed: [SMJ_Tile], context: SMJ_WinContext) -> SMJ_ScoreResult {
        var yaku: [SMJ_Yaku] = [.init(name: "Seven Pairs", han: 2, yakuman: false)]
        if context.isRiichi { yaku.append(.init(name: "Riichi", han: 1, yakuman: false)) }
        if context.isIppatsu { yaku.append(.init(name: "Ippatsu", han: 1, yakuman: false)) }
        if context.isTsumo { yaku.append(.init(name: "Menzen Tsumo", han: 1, yakuman: false)) }
        if concealed.allSatisfy({ !$0.isTerminalOrHonor }) {
            yaku.append(.init(name: "Tanyao", han: 1, yakuman: false))
        }
        // chiitoi honitsu/chinitsu
        let suits = Set(concealed.filter { $0.suit != .honor }.map { $0.suit })
        if suits.count == 1 {
            let hasHonor = concealed.contains { $0.suit == .honor }
            yaku.append(.init(name: hasHonor ? "Honitsu" : "Chinitsu",
                              han: hasHonor ? 2 : 5, yakuman: false))
        }

        var doraCount = countDora(concealed: concealed, melds: [], indicators: context.doraIndicators)
        if context.isRiichi {
            doraCount += countDora(concealed: concealed, melds: [], indicators: context.uraDoraIndicators)
        }
        doraCount += countRedDora(concealed: concealed, melds: [])

        var han = yaku.reduce(0) { $0 + $1.han }
        if context.doubleHan { han *= 2 }
        let totalHan = han + doraCount
        let points = computePoints(han: totalHan, fu: 25, isDealer: context.seatWind == .east,
                                   isTsumo: context.isTsumo)
        return SMJ_ScoreResult(yaku: yaku, fu: 25, han: han, doraCount: doraCount,
                               isYakuman: false, points: points)
    }

    // MARK: - Individual yaku helpers

    private static func allSimples(_ d: SMJ_HandDecomposition) -> Bool {
        for g in d.groups {
            for t in g.tiles where t.isTerminalOrHonor { return false }
        }
        return true
    }

    private static func yakuhai(_ d: SMJ_HandDecomposition, context: SMJ_WinContext) -> [SMJ_Yaku] {
        var result: [SMJ_Yaku] = []
        for g in d.sets where g.kind == .triplet || g.kind == .kan {
            guard let t = g.tiles.first, t.suit == .honor, let h = t.honor else { continue }
            if h.isDragon {
                let nm = h == .white ? "White Dragon" : (h == .green ? "Green Dragon" : "Red Dragon")
                result.append(.init(name: nm, han: 1, yakuman: false))
            } else {
                if h == context.seatWind {
                    result.append(.init(name: "Seat Wind", han: 1, yakuman: false))
                }
                if h == context.roundWind {
                    result.append(.init(name: "Round Wind", han: 1, yakuman: false))
                }
            }
        }
        return result
    }

    private static func isPinfu(_ d: SMJ_HandDecomposition, context: SMJ_WinContext) -> Bool {
        // all sequences, pair is not yakuhai, wait must be two-sided (approximated: all sequences + non-value pair)
        guard d.sets.allSatisfy({ $0.kind == .sequence }) else { return false }
        guard let pairTile = d.pair.tiles.first else { return false }
        if pairTile.suit == .honor {
            if let h = pairTile.honor, h.isDragon { return false }
            if let h = pairTile.honor, h == context.seatWind || h == context.roundWind { return false }
        }
        return true
    }

    private static func iipeikou(_ d: SMJ_HandDecomposition) -> Bool {
        let seqs = d.sets.filter { $0.kind == .sequence }
        var seen = Set<Int>()
        for s in seqs {
            guard let f = s.tiles.first else { continue }
            let key = f.suit.rawValue * 100 + f.rank
            if seen.contains(key) { return true }
            seen.insert(key)
        }
        return false
    }

    private static func sanshokuDoujun(_ d: SMJ_HandDecomposition) -> SMJ_Yaku? {
        let seqs = d.sets.filter { $0.kind == .sequence }
        // group by starting rank, need same rank present in all 3 number suits
        var byRank: [Int: Set<SMJ_Suit>] = [:]
        for s in seqs {
            guard let f = s.tiles.first, f.suit.isNumberSuit else { continue }
            byRank[f.rank, default: []].insert(f.suit)
        }
        for (_, suits) in byRank where suits.count == 3 {
            return .init(name: "Three Colour Straight", han: 2, yakuman: false)
        }
        return nil
    }

    private static func ittsu(_ d: SMJ_HandDecomposition) -> SMJ_Yaku? {
        let seqs = d.sets.filter { $0.kind == .sequence }
        for suit in [SMJ_Suit.man, .pin, .sou] {
            let starts = Set(seqs.compactMap { s -> Int? in
                guard let f = s.tiles.first, f.suit == suit else { return nil }
                return f.rank
            })
            if starts.contains(1) && starts.contains(4) && starts.contains(7) {
                return .init(name: "Pure Straight", han: 2, yakuman: false)
            }
        }
        return nil
    }

    private static func toitoi(_ d: SMJ_HandDecomposition) -> Bool {
        d.sets.allSatisfy { $0.kind == .triplet || $0.kind == .kan }
    }

    private static func sanankou(_ d: SMJ_HandDecomposition, context: SMJ_WinContext) -> Bool {
        let concealedTrips = d.sets.filter {
            ($0.kind == .triplet || $0.kind == .kan) && $0.isConcealed && !$0.fromMeld
        }
        return concealedTrips.count >= 3
    }

    private static func chanta(_ d: SMJ_HandDecomposition, context: SMJ_WinContext) -> SMJ_Yaku? {
        // every set and the pair must contain a terminal or honor
        for g in d.groups {
            let touches = g.tiles.contains { $0.isTerminalOrHonor }
            if !touches { return nil }
        }
        let han = context.isMenzen ? 2 : 1
        return .init(name: "Chanta", han: han, yakuman: false)
    }

    private static func flush(_ d: SMJ_HandDecomposition, context: SMJ_WinContext) -> SMJ_Yaku? {
        var numberSuits = Set<SMJ_Suit>()
        var hasHonor = false
        for g in d.groups {
            for t in g.tiles {
                if t.suit == .honor { hasHonor = true }
                else { numberSuits.insert(t.suit) }
            }
        }
        guard numberSuits.count == 1 else { return nil }
        if hasHonor {
            return .init(name: "Honitsu", han: context.isMenzen ? 3 : 2, yakuman: false)
        } else {
            return .init(name: "Chinitsu", han: context.isMenzen ? 6 : 5, yakuman: false)
        }
    }

    private static func shousangen(_ d: SMJ_HandDecomposition) -> Bool {
        var dragonTrips = 0
        var dragonPair = false
        for g in d.sets where g.kind == .triplet || g.kind == .kan {
            if let h = g.tiles.first?.honor, h.isDragon { dragonTrips += 1 }
        }
        if let h = d.pair.tiles.first?.honor, h.isDragon { dragonPair = true }
        return dragonTrips == 2 && dragonPair
    }

    private static func checkBigThreeDragons(concealed: [SMJ_Tile], melds: [SMJ_Meld]) -> Bool {
        let all = concealed + melds.flatMap { $0.tiles }
        let c = counts(all)
        return c[31] >= 3 && c[32] >= 3 && c[33] >= 3   // white/green/red
    }

    private static func checkFourConcealedTriplets(concealed: [SMJ_Tile], melds: [SMJ_Meld],
                                                    context: SMJ_WinContext) -> SMJ_Yaku? {
        guard context.isMenzen, melds.allSatisfy({ $0.isConcealed }) else { return nil }
        guard let d = decompose(concealed: concealed, melds: melds) else { return nil }
        let trips = d.sets.filter { ($0.kind == .triplet || $0.kind == .kan) }
        if trips.count == 4 && trips.allSatisfy({ $0.isConcealed }) {
            return .init(name: "Four Concealed Triplets", han: 13, yakuman: true)
        }
        return nil
    }

    // MARK: - Dora

    private static func countDora(concealed: [SMJ_Tile], melds: [SMJ_Meld],
                                  indicators: [SMJ_Tile]) -> Int {
        let all = concealed + melds.flatMap { $0.tiles }
        var total = 0
        for ind in indicators {
            let dora = SMJ_TileFactory.doraTile(forIndicator: ind)
            total += all.filter { $0.suit == dora.suit && $0.rank == dora.rank }.count
        }
        return total
    }

    private static func countRedDora(concealed: [SMJ_Tile], melds: [SMJ_Meld]) -> Int {
        let all = concealed + melds.flatMap { $0.tiles }
        return all.filter { $0.isRedDora }.count
    }

    // MARK: - Fu

    private static func computeFu(decomp: SMJ_HandDecomposition, context: SMJ_WinContext, isPinfu: Bool) -> Int {
        if isPinfu {
            return context.isTsumo ? 20 : 30
        }
        var fu = 20 // base
        // wait & tsumo
        if context.isTsumo { fu += 2 }
        if context.isMenzen && !context.isTsumo { fu += 10 } // menzen ron
        // sets
        for g in decomp.sets {
            switch g.kind {
            case .sequence:
                break
            case .triplet:
                guard let t = g.tiles.first else { break }
                let terminalHonor = t.isTerminalOrHonor
                if g.isConcealed && !g.fromMeld {
                    fu += terminalHonor ? 8 : 4
                } else {
                    fu += terminalHonor ? 4 : 2
                }
            case .kan:
                guard let t = g.tiles.first else { break }
                let terminalHonor = t.isTerminalOrHonor
                if g.isConcealed {
                    fu += terminalHonor ? 32 : 16
                } else {
                    fu += terminalHonor ? 16 : 8
                }
            case .pair:
                break
            }
        }
        // pair yakuhai
        if let h = decomp.pair.tiles.first?.honor {
            if h.isDragon { fu += 2 }
            if h == context.seatWind { fu += 2 }
            if h == context.roundWind { fu += 2 }
        }
        // round up to nearest 10
        return Int(ceil(Double(fu) / 10.0)) * 10
    }

    // MARK: - Points

    /// Total points the winner gains. fu * 2^(han+2), capped at limit hands.
    static func computePoints(han: Int, fu: Int, isDealer: Bool, isTsumo: Bool) -> Int {
        let base: Int
        if han >= 13 { base = 8000 }            // kazoe yakuman
        else if han >= 11 { base = 6000 }       // sanbaiman
        else if han >= 8 { base = 4000 }        // baiman
        else if han >= 6 { base = 3000 }        // haneman
        else {
            let raw = fu * Int(pow(2.0, Double(han + 2)))
            base = min(raw, 2000)               // mangan cap
        }

        func roundUp100(_ v: Int) -> Int { Int(ceil(Double(v) / 100.0)) * 100 }

        if isTsumo {
            if isDealer {
                // each pays 2*base
                return roundUp100(base * 2) * 3
            } else {
                // dealer pays 2*base, others base
                return roundUp100(base * 2) + roundUp100(base) * 2
            }
        } else {
            // ron
            let mult = isDealer ? 6 : 4
            return roundUp100(base * mult)
        }
    }
}
