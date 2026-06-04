//
//  SMJ_Reducer.swift
//  Samurai Mahjong
//
//  Pure reducer: (state, action) -> state. No timers, no RNG (seeds are
//  passed in via actions), no UIKit. This keeps state transitions trivially
//  testable and replayable.
//

import Foundation

enum SMJ_Reducer {

    static func reduce(_ state: SMJ_AppState, _ action: SMJ_Action) -> SMJ_AppState {
        var s = state
        switch action {

        // MARK: Navigation
        case .showHome:
            s.screen = .home
            s.banner = nil
        case .showDojo:
            s.screen = .dojo
        case .showGallery:
            s.screen = .gallery
        case .beginMatchSetup:
            s.screen = .inscriptionSelect
        case .chooseInscription(let ins):
            s.game.inscription = ins
            s.meta.unlockedInscriptions.insert(ins.rawValue)
        case .startGame(let seed):
            s.game = makeFreshGame(seed: seed, inscription: s.game.inscription)
            s.screen = .game

        // MARK: Turn flow
        case .drawTile:
            drawForCurrent(&s)
        case .appendDrawnExtra(let tile):
            // Juzumaru bonus: add a tile to current player's hand as the new drawn tile.
            if var p = playerAt(&s, s.game.turnSeat) {
                p.concealed.append(tile)
                p.concealed.sort(by: sortTiles)
                setPlayer(&s, p)
                s.game.drawnTile = tile
            }
        case .discardTile(let tileID):
            performDiscard(&s, seat: s.game.turnSeat, tileID: tileID)
        case .advanceTurn:
            s.game.turnSeat = (s.game.turnSeat + 1) % 4
            s.game.drawnTile = nil

        // MARK: Calls
        case .offerCalls(let call):
            s.game.pendingCall = call
        case .resolveCall:
            s.game.pendingCall = nil
        case .clearPendingCall:
            s.game.pendingCall = nil
        case .declareRiichi(let tileID):
            applyRiichi(&s, seat: s.game.turnSeat, tileID: tileID)
        case .callChi(let tiles):
            applyChi(&s, tiles: tiles)
        case .callPon:
            applyPon(&s)
        case .callKan(let closed):
            applyKan(&s, closed: closed)
        case .declareTsumo, .declareRon:
            break // scoring handled by coordinator -> finishRound
        case .aiDiscard(let seat, let tileID):
            performDiscard(&s, seat: seat, tileID: tileID)
        case .aiTsumo, .aiRon:
            break

        // MARK: Iai
        case .chargeEnergy:
            s.game.swordEnergy.gain()
        case .useIai(let strike):
            s.game.iaiUsedThisMatch = true
            s.game.swordEnergy.consume()
            if strike == .musou { s.game.musouActiveThisTurn = true }
        case .iaiGaleResolved(let drawn):
            if var p = playerAt(&s, 0) {
                p.concealed.append(contentsOf: drawn)
                p.concealed.sort(by: sortTiles)
                setPlayer(&s, p)
                s.game.drawnTile = drawn.last
            }
        case .iaiFlashResolved(let targetSeat, let removedKindKey):
            if let key = removedKindKey, var p = playerAt(&s, targetSeat) {
                // remove up to 3 tiles of that kind from the AI's concealed hand
                var removed = 0
                p.concealed.removeAll { t in
                    if removed < 3 && t.kindKey == key { removed += 1; return true }
                    return false
                }
                setPlayer(&s, p)
            }

        // MARK: Inscription passive
        case .revealWallPeek(let tile):
            s.game.wallPeekTile = tile
        case .clearWallPeek:
            s.game.wallPeekTile = nil

        // MARK: Round end
        case .finishRound(let text, let winnerSeat, let delta):
            for i in 0..<s.game.players.count where i < delta.count {
                s.game.players[i].score += delta[i]
            }
            s.game.isOver = true
            s.game.resultText = text
            _ = winnerSeat
        case .exhaustiveDraw:
            s.game.isOver = true
            s.game.resultText = "Exhaustive Draw"

        // MARK: Meta
        case .unlockInscription(let ins):
            s.meta.unlockedInscriptions.insert(ins.rawValue)
        case .completeDojo(let id):
            s.meta.dojoCompleted.insert(id)
        case .setMusic(let on):
            s.meta.musicEnabled = on
        case .setSFX(let on):
            s.meta.sfxEnabled = on
        case .setHaptics(let on):
            s.meta.hapticsEnabled = on

        // MARK: Perf (local-only sampling)
        case .recordRenderTime(let ms):
            s.perf.lastFrameRenderMs = ms
            s.perf.sampleCount += 1
        case .recordTextureTime(let ms):
            s.perf.textureBuildMs = ms

        // MARK: UI
        case .showBanner(let b):
            s.banner = b
        case .clearBanner:
            s.banner = nil
        }
        return s
    }

    // MARK: - Game construction

    static func makeFreshGame(seed: UInt64, inscription: SMJ_Inscription?) -> SMJ_GameState {
        var rng = SMJ_SeededRNG(seed: seed)
        var wall = SMJ_TileFactory.buildWall(using: &rng)

        // Dead wall: last 14 tiles.
        let deadWall = Array(wall.suffix(14))
        wall.removeLast(14)

        var g = SMJ_GameState()
        g.deadWall = deadWall
        g.doraIndicators = [deadWall[4]]            // first dora indicator
        g.uraDoraIndicators = [deadWall[9]]
        g.wall = wall
        g.wallIndex = 0
        g.inscription = inscription

        let winds: [SMJ_Honor] = [.east, .south, .west, .north]
        for seat in 0..<4 {
            var p = SMJ_PlayerState(seat: seat, seatWind: winds[seat], isAI: seat != 0)
            for _ in 0..<13 {
                p.concealed.append(g.wall[g.wallIndex]); g.wallIndex += 1
            }
            p.concealed.sort(by: sortTiles)
            g.players.append(p)
        }
        g.turnSeat = 0
        return g
    }

    // MARK: - Helpers

    static func sortTiles(_ a: SMJ_Tile, _ b: SMJ_Tile) -> Bool {
        if a.suit != b.suit { return a.suit.rawValue < b.suit.rawValue }
        if a.rank != b.rank { return a.rank < b.rank }
        return a.id < b.id
    }

    private static func playerAt(_ s: inout SMJ_AppState, _ seat: SMJ_Seat) -> SMJ_PlayerState? {
        s.game.players.first(where: { $0.seat == seat })
    }
    private static func setPlayer(_ s: inout SMJ_AppState, _ p: SMJ_PlayerState) {
        if let idx = s.game.players.firstIndex(where: { $0.seat == p.seat }) {
            s.game.players[idx] = p
        }
    }

    private static func drawForCurrent(_ s: inout SMJ_AppState) {
        guard s.game.wallIndex < s.game.wall.count else {
            s.game.isOver = true
            s.game.resultText = "Exhaustive Draw"
            return
        }
        let tile = s.game.wall[s.game.wallIndex]
        s.game.wallIndex += 1
        if var p = playerAt(&s, s.game.turnSeat) {
            p.concealed.append(tile)
            p.concealed.sort(by: sortTiles)
            setPlayer(&s, p)
        }
        s.game.drawnTile = tile
    }

    private static func performDiscard(_ s: inout SMJ_AppState, seat: SMJ_Seat, tileID: Int) {
        guard var p = playerAt(&s, seat) else { return }
        guard let idx = p.concealed.firstIndex(where: { $0.id == tileID }) else { return }
        let tile = p.concealed.remove(at: idx)
        p.discards.append(tile)
        setPlayer(&s, p)
        s.game.lastDiscard = tile
        s.game.lastDiscardSeat = seat
        s.game.drawnTile = nil
        // Ippatsu window closes when the riichi declarer discards next, or anyone calls.
        if s.game.ippatsuActiveForSeat != nil && s.game.ippatsuActiveForSeat != seat {
            // a later discard by a non-declarer does not itself clear ippatsu; the
            // coordinator clears it after the declarer's next draw. Keep simple here.
        }
        s.game.musouActiveThisTurn = false
    }

    private static func applyRiichi(_ s: inout SMJ_AppState, seat: SMJ_Seat, tileID: Int) {
        guard var p = playerAt(&s, seat) else { return }
        p.isRiichi = true
        p.score -= 1000
        p.riichiTileIndex = p.discards.count   // the discard about to be added
        setPlayer(&s, p)
        s.game.riichiSticks += 1
        s.game.ippatsuActiveForSeat = seat
        performDiscard(&s, seat: seat, tileID: tileID)
    }

    private static func applyChi(_ s: inout SMJ_AppState, tiles: [SMJ_Tile]) {
        guard let called = s.game.lastDiscard, let from = s.game.lastDiscardSeat else { return }
        guard var p = playerAt(&s, 0) else { return }
        // remove the two supporting tiles from hand
        for t in tiles {
            if let idx = p.concealed.firstIndex(where: { $0.id == t.id }) {
                p.concealed.remove(at: idx)
            }
        }
        let meldTiles = (tiles + [called]).sorted(by: sortTiles)
        p.melds.append(SMJ_Meld(kind: .chi, tiles: meldTiles, calledFrom: from))
        setPlayer(&s, p)
        removeLastDiscardFromRiver(&s, seat: from)
        s.game.turnSeat = 0
        s.game.drawnTile = nil
        s.game.ippatsuActiveForSeat = nil
    }

    private static func applyPon(_ s: inout SMJ_AppState) {
        guard let called = s.game.lastDiscard, let from = s.game.lastDiscardSeat else { return }
        guard var p = playerAt(&s, 0) else { return }
        var matches: [SMJ_Tile] = []
        p.concealed.removeAll { t in
            if matches.count < 2 && t.sameKind(as: called) { matches.append(t); return true }
            return false
        }
        guard matches.count == 2 else { setPlayer(&s, p); return }
        let meldTiles = (matches + [called]).sorted(by: sortTiles)
        p.melds.append(SMJ_Meld(kind: .pon, tiles: meldTiles, calledFrom: from))
        setPlayer(&s, p)
        removeLastDiscardFromRiver(&s, seat: from)
        s.game.turnSeat = 0
        s.game.drawnTile = nil
        s.game.ippatsuActiveForSeat = nil
    }

    private static func applyKan(_ s: inout SMJ_AppState, closed: Bool) {
        guard var p = playerAt(&s, 0) else { return }
        if closed {
            // find a kind with 4 in hand
            let countsMap = Dictionary(grouping: p.concealed, by: { $0.kindKey })
            guard let (_, group) = countsMap.first(where: { $0.value.count >= 4 }) else { return }
            let kanTiles = Array(group.prefix(4))
            p.concealed.removeAll { kanTiles.contains($0) }
            p.melds.append(SMJ_Meld(kind: .ankan, tiles: kanTiles, calledFrom: -1))
        } else {
            guard let called = s.game.lastDiscard, let from = s.game.lastDiscardSeat else { return }
            var matches: [SMJ_Tile] = []
            p.concealed.removeAll { t in
                if matches.count < 3 && t.sameKind(as: called) { matches.append(t); return true }
                return false
            }
            guard matches.count == 3 else { setPlayer(&s, p); return }
            p.melds.append(SMJ_Meld(kind: .minkan, tiles: matches + [called], calledFrom: from))
            removeLastDiscardFromRiver(&s, seat: from)
            s.game.turnSeat = 0
        }
        setPlayer(&s, p)
        s.game.kanCount += 1
        // reveal an extra dora indicator from the dead wall
        let idx = 4 + s.game.kanCount
        if idx < s.game.deadWall.count {
            s.game.doraIndicators.append(s.game.deadWall[idx])
            let uraIdx = 9 + s.game.kanCount
            if uraIdx < s.game.deadWall.count {
                s.game.uraDoraIndicators.append(s.game.deadWall[uraIdx])
            }
        }
        s.game.ippatsuActiveForSeat = nil
    }

    private static func removeLastDiscardFromRiver(_ s: inout SMJ_AppState, seat: SMJ_Seat) {
        if let idx = s.game.players.firstIndex(where: { $0.seat == seat }) {
            if !s.game.players[idx].discards.isEmpty {
                s.game.players[idx].discards.removeLast()
            }
        }
    }
}
