//
//  SMJ_IaiStrike.swift
//  Samurai Mahjong
//
//  The "Iai Strike" (居合斩) active-skill system. The player charges "sword
//  energy" (剑气) by performing aggressive plays, and once full may unleash
//  one of three one-shot strikes per match.
//

import Foundation
import CoreGraphics

/// The three Iai strikes the player can unleash (choose at activation time).
enum SMJ_IaiStrike: Int, Codable, CaseIterable {
    case gale     // 疾风斩 — draw 2, then discard 1
    case flash    // 一闪   — destroy one opponent meld-in-hand
    case musou    // 无双   — this turn, all win han ×2

    var displayName: String {
        switch self {
        case .gale:  return "Gale Cut"
        case .flash: return "Flash"
        case .musou: return "Peerless"
        }
    }

    var kanji: String {
        switch self {
        case .gale:  return "疾風斬"
        case .flash: return "一閃"
        case .musou: return "無双"
        }
    }

    var detail: String {
        switch self {
        case .gale:  return "Draw 2 tiles, then discard 1."
        case .flash: return "Shatter a random set in a chosen rival's hand."
        case .musou: return "Double the han of any win you make this turn."
        }
    }
}

/// Tracks the player's sword-energy gauge.
struct SMJ_SwordEnergy: Codable, Equatable {
    var current: Int = 0
    static let max: Int = 100
    static let gainPerAction: Int = 20

    var isReady: Bool { current >= SMJ_SwordEnergy.max }
    var ratio: CGFloat { CGFloat(min(current, SMJ_SwordEnergy.max)) / CGFloat(SMJ_SwordEnergy.max) }

    mutating func gain() {
        current = min(current + SMJ_SwordEnergy.gainPerAction, SMJ_SwordEnergy.max)
    }
    mutating func consume() { current = 0 }
}

/// The kinds of actions that charge the gauge.
enum SMJ_EnergyAction {
    case riichi
    case ippatsu
    case kan
    case tsumo

    var amount: Int { SMJ_SwordEnergy.gainPerAction }
}
