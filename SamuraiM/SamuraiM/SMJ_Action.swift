//
//  SMJ_Action.swift
//  Samurai Mahjong
//
//  Every state transition is described by one of these actions. The reducer
//  is the only place that interprets them. Side-effecting concerns (timers,
//  RNG, AI scheduling) live in the coordinator, which dispatches concrete
//  actions once the non-deterministic part has been resolved.
//

import Foundation

enum SMJ_Action: Equatable {

    // Navigation
    case showHome
    case showDojo
    case showGallery
    case beginMatchSetup                                // roll inscription offers
    case chooseInscription(SMJ_Inscription)             // pick one, then deal
    case startGame(seed: UInt64)                        // build wall & deal

    // Turn flow
    case drawTile                                       // current seat draws from wall
    case appendDrawnExtra(SMJ_Tile)                     // Juzumaru bonus draw injected
    case discardTile(tileID: Int)                       // current seat discards a hand tile
    case advanceTurn

    // Calls (player-initiated against last discard or self)
    case offerCalls(SMJ_PendingCall)
    case resolveCall(SMJ_PendingCall.Option)
    case declareRiichi(tileID: Int)
    case callChi(tiles: [SMJ_Tile])
    case callPon
    case callKan(closed: Bool)
    case declareTsumo
    case declareRon(seat: SMJ_Seat)

    // AI proxy actions (coordinator computes the choice, dispatches the result)
    case aiDiscard(seat: SMJ_Seat, tileID: Int)
    case aiTsumo(seat: SMJ_Seat)
    case aiRon(seat: SMJ_Seat, fromSeat: SMJ_Seat, tile: SMJ_Tile)

    // Iai strike
    case chargeEnergy(SMJ_EnergyActionTag)
    case useIai(SMJ_IaiStrike)
    case iaiGaleResolved(drawn: [SMJ_Tile])
    case iaiFlashResolved(targetSeat: SMJ_Seat, removedKindKey: Int?)

    // Inscription passive
    case revealWallPeek(SMJ_Tile)
    case clearWallPeek

    // Scoring / round end
    case finishRound(resultText: String, winnerSeat: SMJ_Seat?, scoreDelta: [Int])
    case exhaustiveDraw

    // Meta / settings
    case unlockInscription(SMJ_Inscription)
    case completeDojo(Int)
    case setMusic(Bool)
    case setSFX(Bool)
    case setHaptics(Bool)

    // Perf sampling (local only)
    case recordRenderTime(Double)
    case recordTextureTime(Double)

    // UI
    case showBanner(SMJ_Banner)
    case clearBanner
    case clearPendingCall
}

/// Equatable-friendly tag mirroring SMJ_EnergyAction (which isn't Equatable-bound to Action otherwise).
enum SMJ_EnergyActionTag: Equatable {
    case riichi, ippatsu, kan, tsumo
}
