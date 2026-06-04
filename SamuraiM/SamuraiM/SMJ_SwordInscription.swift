//
//  SMJ_SwordInscription.swift
//  Samurai Mahjong
//
//  The "Sword Inscription" (刀铭) meta-system. At the start of each match the
//  player picks one of three randomly offered inscriptions; each grants a
//  passive effect that nudges the rules in their favour.
//
//  Effects are surfaced through small flags on the game state and consumed by
//  the reducer / rule engine — the inscription file itself stays declarative.
//

import Foundation

enum SMJ_Inscription: Int, Codable, CaseIterable {
    case muramasa   // 村正
    case raikiri    // 雷切
    case juzumaru   // 数珠丸
    case onimaru    // 鬼丸
    case daiten     // 大典太

    /// English display name shown in the UI (game language is English).
    var displayName: String {
        switch self {
        case .muramasa: return "Muramasa"
        case .raikiri:  return "Raikiri"
        case .juzumaru: return "Juzumaru"
        case .onimaru:  return "Onimaru"
        case .daiten:   return "Ōdenta"
        }
    }

    /// Kanji used on the scabbard icon.
    var kanji: String {
        switch self {
        case .muramasa: return "村正"
        case .raikiri:  return "雷切"
        case .juzumaru: return "数珠丸"
        case .onimaru:  return "鬼丸"
        case .daiten:   return "大典太"
        }
    }

    /// One-line passive description (English, shown on hover/tap).
    var passiveDescription: String {
        switch self {
        case .muramasa:
            return "After declaring Riichi, peek at the top tile of the wall."
        case .raikiri:
            return "On a Ron win, collect an extra 10% points from the discarder (rounded up)."
        case .juzumaru:
            return "After drawing while tenpai, 20% chance to draw one extra tile (once per turn)."
        case .onimaru:
            return "After a Kan, that kan's dora counts for +1 han."
        case .daiten:
            return "On a win with at least two triplets, gain +1 han."
        }
    }

    /// Accent colour (hex) used for the inscription's particle glow.
    var accentHex: UInt32 {
        switch self {
        case .muramasa: return 0x8E5BCB   // violet
        case .raikiri:  return 0x3FA7FF   // electric blue
        case .juzumaru: return 0xF0C24B   // gold
        case .onimaru:  return 0xD9534F   // crimson
        case .daiten:   return 0x4FB477   // jade
        }
    }
}

/// Resolves inscription passives at the moments the reducer needs them.
/// Pure helpers — no stored state.
enum SMJ_InscriptionEffects {

    /// Offer three distinct random inscriptions to choose from.
    static func offer<G: RandomNumberGenerator>(using rng: inout G) -> [SMJ_Inscription] {
        var all = SMJ_Inscription.allCases
        all.shuffle(using: &rng)
        return Array(all.prefix(3))
    }

    /// Muramasa: may peek at the wall top after riichi.
    static func allowsWallPeek(_ ins: SMJ_Inscription?) -> Bool {
        ins == .muramasa
    }

    /// Raikiri: extra ron collection multiplier (0 if not applicable).
    static func raikiriBonus(_ ins: SMJ_Inscription?, basePoints: Int) -> Int {
        guard ins == .raikiri else { return 0 }
        return Int(ceil(Double(basePoints) * 0.10))
    }

    /// Juzumaru: probability of a bonus draw when tenpai (0 if N/A).
    static func juzumaruExtraDrawChance(_ ins: SMJ_Inscription?) -> Double {
        ins == .juzumaru ? 0.20 : 0.0
    }

    /// Onimaru: +1 han when a kan is present.
    static func onimaruHanBonus(_ ins: SMJ_Inscription?, hasKan: Bool) -> Int {
        (ins == .onimaru && hasKan) ? 1 : 0
    }

    /// Daiten flag fed to the rule engine's win context.
    static func daitenActive(_ ins: SMJ_Inscription?) -> Bool {
        ins == .daiten
    }
}
