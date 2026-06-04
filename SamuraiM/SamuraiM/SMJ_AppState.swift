//
//  SMJ_AppState.swift
//  Samurai Mahjong
//
//  The single source of truth for the whole app, expressed as plain value
//  types. The Redux-like store holds one `SMJ_AppState`; every UI surface is
//  a pure function of it. Nothing here performs side effects.
//

import Foundation

/// Which top-level screen is showing.
enum SMJ_Screen: Equatable {
    case home
    case inscriptionSelect      // pick a sword inscription before a match
    case game
    case dojo
    case gallery                // sword inscription museum
}

/// Whose turn it is. 0 = human player, 1...3 = AI opponents (counter-clockwise).
typealias SMJ_Seat = Int

/// Per-seat playing state.
struct SMJ_PlayerState: Codable, Equatable {
    var seat: SMJ_Seat
    var seatWind: SMJ_Honor
    var concealed: [SMJ_Tile] = []     // hand tiles (sorted for display)
    var melds: [SMJ_Meld] = []         // called sets
    var discards: [SMJ_Tile] = []      // river
    var score: Int = 25000
    var isRiichi: Bool = false
    var riichiTileIndex: Int? = nil    // which discard turned sideways
    var isAI: Bool

    var isMenzen: Bool { melds.allSatisfy { $0.isConcealed } }
}

/// A pending decision the human player can respond to (call / win / pass).
struct SMJ_PendingCall: Equatable {
    enum Option: Equatable {
        case chi([SMJ_Tile])       // the two tiles from hand that complete the run
        case pon
        case kan
        case ron
        case tsumo
        case riichi
        case pass
    }
    var options: [Option]
    var tile: SMJ_Tile?            // the tile being called (nil for self options)
    var sourceSeat: SMJ_Seat?
}

/// Transient banner / overlay messaging.
struct SMJ_Banner: Equatable {
    enum Style: Equatable { case riichi, ippatsu, win, draw, callChi, callPon, callKan, iai, inscription, info }
    var style: Style
    var text: String
    var token: Int                  // bump to force re-trigger of identical banners
}

/// The full game state for one match (hanchan-lite: single East round here).
struct SMJ_GameState: Equatable {
    var players: [SMJ_PlayerState] = []
    var wall: [SMJ_Tile] = []
    var wallIndex: Int = 0             // next live-wall draw position
    var deadWall: [SMJ_Tile] = []      // 14 tiles
    var doraIndicators: [SMJ_Tile] = []
    var uraDoraIndicators: [SMJ_Tile] = []
    var kanCount: Int = 0
    var turnSeat: SMJ_Seat = 0
    var roundWind: SMJ_Honor = .east
    var lastDiscard: SMJ_Tile? = nil
    var lastDiscardSeat: SMJ_Seat? = nil
    var drawnTile: SMJ_Tile? = nil     // the tile the current player just drew (in hand, awaiting discard)
    var ippatsuActiveForSeat: SMJ_Seat? = nil
    var honbaCount: Int = 0
    var riichiSticks: Int = 0

    // Inscription + Iai
    var inscription: SMJ_Inscription? = nil
    var swordEnergy = SMJ_SwordEnergy()
    var iaiUsedThisMatch: Bool = false
    var musouActiveThisTurn: Bool = false
    var wallPeekTile: SMJ_Tile? = nil   // Muramasa peek result

    var pendingCall: SMJ_PendingCall? = nil
    var isOver: Bool = false
    var resultText: String? = nil

    var tilesRemaining: Int { max(0, wall.count - wallIndex) }

    var player: SMJ_PlayerState? { players.first(where: { !$0.isAI }) }
}

/// Persisted-ish meta progress (kept in memory; serialisable for UserDefaults).
struct SMJ_MetaState: Equatable {
    var unlockedInscriptions: Set<Int> = [SMJ_Inscription.muramasa.rawValue]
    var dojoCompleted: Set<Int> = []   // completed dojo challenge ids
    var musicEnabled: Bool = true
    var sfxEnabled: Bool = true
    var hapticsEnabled: Bool = true
}

/// Lightweight perf sampling (spec §6 — non-networked, purely local).
struct SMJ_PerfSample: Equatable {
    var lastFrameRenderMs: Double = 0
    var textureBuildMs: Double = 0
    var sampleCount: Int = 0
}

/// Root application state.
struct SMJ_AppState: Equatable {
    var screen: SMJ_Screen = .home
    var offeredInscriptions: [SMJ_Inscription] = []
    var game = SMJ_GameState()
    var meta = SMJ_MetaState()
    var perf = SMJ_PerfSample()
    var banner: SMJ_Banner? = nil
}
