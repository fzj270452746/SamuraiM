
import UIKit

final class SMJ_AppCoordinator {

    private weak var window: UIWindow?
    private let store = SMJ_Store.shared
    private var current: UIViewController?

    /// Per-match RNG used for AI noise and inscription procs (seeded per game).
    private var rng = SMJ_SeededRNG(seed: 0xA17C0FFEE)
    private var turnToken = 0   // invalidates stale scheduled callbacks

    init(window: UIWindow) {
        self.window = window
    }

    func start() {
        store.middleware = { [weak self] action, state in
            self?.handle(action: action, state: state)
        }
        present(for: store.state.screen, animated: false)
        store.dispatch(.showHome)
    }

    // MARK: - Screen presentation

    private func present(for screen: SMJ_Screen, animated: Bool) {
        let vc: UIViewController
        let mask: UIInterfaceOrientationMask

        switch screen {
        case .home:
            vc = SMJ_HomeViewController()
            mask = .portrait
        case .inscriptionSelect:
            vc = SMJ_InscriptionSelectViewController()
            mask = .portrait
        case .game:
            vc = SMJ_GameViewController()
            mask = .landscape
        case .dojo:
            vc = SMJ_DojoViewController()
            mask = .portrait
        case .gallery:
            vc = SMJ_GalleryViewController()
            mask = .portrait
        }

        guard let window = window else { return }
        if animated, let _ = window.rootViewController {
            UIView.transition(with: window, duration: 0.4,
                              options: .transitionCrossDissolve,
                              animations: { window.rootViewController = vc },
                              completion: { _ in
                                  // Apply orientation AFTER the new VC is root so the
                                  // system queries its supportedInterfaceOrientations.
                                  SMJ_SceneDelegate.applyOrientation(mask, scene: self.window?.windowScene)
                              })
        } else {
            window.rootViewController = vc
            SMJ_SceneDelegate.applyOrientation(mask, scene: window.windowScene)
        }
        current = vc
    }

    // MARK: - Middleware: react to actions

    private func handle(action: SMJ_Action, state: SMJ_AppState) {
        switch action {
        case .showHome, .showDojo, .showGallery, .beginMatchSetup, .startGame:
            // screen may have changed — re-present if needed
            if type(of: current ?? UIViewController()) != viewControllerType(for: state.screen) {
                present(for: state.screen, animated: true)
            } else if case .startGame = action {
                present(for: state.screen, animated: true)
            }
            if case .startGame = action {
                scheduleAfterDeal()
            }

        case .chooseInscription:
            // After choosing, deal a fresh game with a fresh seed.
            let seed = freshSeed()
            store.dispatch(.startGame(seed: seed))

        case .discardTile, .aiDiscard:
            afterDiscard(state: state)

        case .callChi, .callPon:
            // player called; they must now discard. No auto-advance.
            break

        case .callKan(let closed):
            // After kan, the caller draws a replacement tile from the (live) wall.
            afterKanDraw(closed: closed)

        case .declareRiichi:
            afterDiscard(state: state)

        case .resolveCall(let option):
            resolve(option: option, state: state)

        case .useIai(let strike):
            performIai(strike, state: state)

        default:
            break
        }
    }

    private func viewControllerType(for screen: SMJ_Screen) -> UIViewController.Type {
        switch screen {
        case .home: return SMJ_HomeViewController.self
        case .inscriptionSelect: return SMJ_InscriptionSelectViewController.self
        case .game: return SMJ_GameViewController.self
        case .dojo: return SMJ_DojoViewController.self
        case .gallery: return SMJ_GalleryViewController.self
        }
    }

    // MARK: - Turn flow orchestration

    private func scheduleAfterDeal() {
        // Player (seat 0) draws first.
        turnToken += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.beginPlayerTurn()
        }
    }

    private func beginPlayerTurn() {
        guard !store.state.game.isOver else { return }
        // Wall exhausted → ryuukyoku (exhaustive draw), dispatched as a single
        // terminal action so middleware can react (autoplay restart, banners).
        if store.state.game.tilesRemaining == 0 {
            store.dispatch(.exhaustiveDraw)
            return
        }
        store.dispatch(.drawTile)
        // Muramasa: if riichi already declared, allow wall peek.
        let g = store.state.game
        if g.player?.isRiichi == true, SMJ_InscriptionEffects.allowsWallPeek(g.inscription),
           g.wallIndex < g.wall.count {
            store.dispatch(.revealWallPeek(g.wall[g.wallIndex]))
        }
        // Juzumaru bonus draw if tenpai.
        maybeJuzumaru()
        // Offer self-options (tsumo / riichi / kan) to the player.
        offerSelfOptions()
    }

    private func maybeJuzumaru() {
        let g = store.state.game
        guard let p = g.player, !p.isAI else { return }
        let chance = SMJ_InscriptionEffects.juzumaruExtraDrawChance(g.inscription)
        guard chance > 0 else { return }
        let concealedNoDraw = p.concealed.filter { $0.id != g.drawnTile?.id }
        guard SMJ_JapaneseRuleEngine.isTenpai(concealed: concealedNoDraw, melds: p.melds) else { return }
        if Double(rng.next() % 1000) / 1000.0 < chance, g.wallIndex < g.wall.count {
            let bonus = g.wall[g.wallIndex]
            // consume one wall tile
            store.dispatch(.appendDrawnExtra(bonus))
            store.dispatch(.showBanner(.init(style: .inscription, text: "Juzumaru — bonus draw", token: bannerToken())))
        }
    }

    private func offerSelfOptions() {
        let g = store.state.game
        guard let p = g.player else { return }
        var options: [SMJ_PendingCall.Option] = []

        // Tsumo?
        if SMJ_JapaneseRuleEngine.isWinningHand(concealed: p.concealed, melds: p.melds) {
            let ctx = winContext(for: 0, isTsumo: true, winningTile: g.drawnTile ?? p.concealed.last!)
            let result = SMJ_JapaneseRuleEngine.score(concealed: p.concealed, melds: p.melds, context: ctx)
            if result.hasYaku { options.append(.tsumo) }
        }
        // Riichi? (menzen, tenpai, not already riichi, has 1000+)
        if p.isMenzen && !p.isRiichi && p.score >= 1000 {
            // tenpai if discarding some tile leaves tenpai
            if canDeclareRiichi(p) { options.append(.riichi) }
        }
        // Closed kan?
        let kindCounts = Dictionary(grouping: p.concealed, by: { $0.kindKey }).filter { $0.value.count >= 4 }
        if !kindCounts.isEmpty { options.append(.kan) }

        if !options.isEmpty {
            options.append(.pass)
            store.dispatch(.offerCalls(SMJ_PendingCall(options: options, tile: nil, sourceSeat: nil)))
        }
    }

    private func canDeclareRiichi(_ p: SMJ_PlayerState) -> Bool {
        // try removing each distinct tile; tenpai if any resulting 13-hand is tenpai
        let distinct = Dictionary(grouping: p.concealed, by: { $0.id }).compactMap { $0.value.first }
        for t in distinct {
            var hand = p.concealed
            if let idx = hand.firstIndex(where: { $0.id == t.id }) { hand.remove(at: idx) }
            if SMJ_JapaneseRuleEngine.isTenpai(concealed: hand, melds: p.melds) { return true }
        }
        return false
    }

    /// After any discard (player or AI): check other seats for ron/calls, else next seat draws.
    private func afterDiscard(state: SMJ_AppState) {
        guard !store.state.game.isOver else { return }
        let g = store.state.game
        guard let discard = g.lastDiscard, let fromSeat = g.lastDiscardSeat else { return }

        // 1. Can the human player ron / call on this discard? (only if it wasn't their discard)
        if fromSeat != 0 {
            if let call = humanCallOptions(on: discard, from: fromSeat) {
                store.dispatch(.offerCalls(call))
                return  // wait for player's choice
            }
        }

        // 2. Can any AI ron?
        for seat in 1...3 {
            if seat == fromSeat { continue }
            let p = g.players[seat]
            if SMJ_JapaneseRuleEngine.isWinningHand(concealed: p.concealed + [discard], melds: p.melds) {
                let ctx = winContext(for: seat, isTsumo: false, winningTile: discard)
                let result = SMJ_JapaneseRuleEngine.score(concealed: p.concealed + [discard], melds: p.melds, context: ctx)
                if result.hasYaku {
                    finishWithWin(winner: seat, fromSeat: fromSeat, tsumo: false,
                                  concealed: p.concealed + [discard], result: result)
                    return
                }
            }
        }

        // 3. Otherwise advance to next seat and let them draw.
        advanceAndDraw()
    }

    private func advanceAndDraw() {
        store.dispatch(.advanceTurn)
        let seat = store.state.game.turnSeat
        if seat == 0 {
            turnToken += 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.beginPlayerTurn()
            }
        } else {
            scheduleAITurn(seat: seat)
        }
    }

    // MARK: - AI

    private func scheduleAITurn(seat: SMJ_Seat) {
        turnToken += 1
        let token = turnToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
            guard let self = self, token == self.turnToken else { return }
            self.runAITurn(seat: seat)
        }
    }

    private func runAITurn(seat: SMJ_Seat) {
        guard !store.state.game.isOver else { return }
        if store.state.game.tilesRemaining == 0 {
            store.dispatch(.exhaustiveDraw)
            return
        }
        // draw
        store.dispatch(.drawTile)
        let g = store.state.game
        var p = g.players[seat]

        // tsumo?
        if SMJ_JapaneseRuleEngine.isWinningHand(concealed: p.concealed, melds: p.melds) {
            let ctx = winContext(for: seat, isTsumo: true, winningTile: g.drawnTile ?? p.concealed.last!)
            let result = SMJ_JapaneseRuleEngine.score(concealed: p.concealed, melds: p.melds, context: ctx)
            if result.hasYaku {
                finishWithWin(winner: seat, fromSeat: seat, tsumo: true,
                              concealed: p.concealed, result: result)
                return
            }
        }

        // pick a discard (simple heuristic): isolated honors/terminals first, else the drawn tile
        let discardID = chooseAIDiscard(&p)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            guard let self = self, !self.store.state.game.isOver else { return }
            self.store.dispatch(.aiDiscard(seat: seat, tileID: discardID))
        }
    }

    /// Simple, stable AI discard: throw the most isolated / least useful tile
    /// (lone honors first, then lone terminals, then lone simples), with a touch
    /// of randomness so opponents don't all play identically. Intentionally
    /// lightweight — no deep search — so turns resolve instantly and safely.
    private func chooseAIDiscard(_ p: inout SMJ_PlayerState) -> Int {
        let hand = p.concealed
        guard !hand.isEmpty else { return -1 }
        let counts = SMJ_JapaneseRuleEngine.counts(hand)

        func disposability(_ t: SMJ_Tile) -> Int {
            var s = 0
            let copies = counts[SMJ_JapaneseRuleEngine.compactIndex(t)]
            if t.isHonor && copies == 1 { s += 10 }
            else if (t.rank == 1 || t.rank == 9) && copies == 1 { s += 6 }
            else if copies == 1 { s += 2 }
            s += Int(rng.next() % 3)
            return s
        }

        let target = hand.max { disposability($0) < disposability($1) }
        return target?.id ?? hand.last?.id ?? -1
    }

    private func afterKanDraw(closed: Bool) {
        // The kan-caller (always player 0 in this build) draws a replacement.
        guard store.state.game.wallIndex < store.state.game.wall.count else { return }
        store.dispatch(.chargeEnergy(.kan))
        store.dispatch(.drawTile)
        store.dispatch(.showBanner(.init(style: .callKan, text: "Kan!", token: bannerToken())))
        offerSelfOptions()
    }

    // MARK: - Resolving player calls

    private func humanCallOptions(on discard: SMJ_Tile, from seat: SMJ_Seat) -> SMJ_PendingCall? {
        let g = store.state.game
        guard let p = g.player else { return nil }
        var options: [SMJ_PendingCall.Option] = []

        // Ron
        if SMJ_JapaneseRuleEngine.isWinningHand(concealed: p.concealed + [discard], melds: p.melds) {
            let ctx = winContext(for: 0, isTsumo: false, winningTile: discard)
            let result = SMJ_JapaneseRuleEngine.score(concealed: p.concealed + [discard], melds: p.melds, context: ctx)
            if result.hasYaku { options.append(.ron) }
        }
        // Pon (any seat)
        let sameKind = p.concealed.filter { $0.sameKind(as: discard) }
        if sameKind.count >= 2 && !p.isRiichi { options.append(.pon) }
        // Open kan
        if sameKind.count >= 3 && !p.isRiichi { options.append(.kan) }
        // Chi (only from the seat to the left = seat 3 feeding player 0)
        if seat == 3 && discard.suit.isNumberSuit && !p.isRiichi {
            for combo in chiCombos(for: discard, in: p.concealed) {
                options.append(.chi(combo))
            }
        }

        guard !options.isEmpty else { return nil }
        options.append(.pass)
        return SMJ_PendingCall(options: options, tile: discard, sourceSeat: seat)
    }

    private func chiCombos(for tile: SMJ_Tile, in hand: [SMJ_Tile]) -> [[SMJ_Tile]] {
        guard tile.suit.isNumberSuit else { return [] }
        func find(_ rank: Int) -> SMJ_Tile? { hand.first { $0.suit == tile.suit && $0.rank == rank } }
        var combos: [[SMJ_Tile]] = []
        // tile is low: needs +1,+2
        if let a = find(tile.rank + 1), let b = find(tile.rank + 2) { combos.append([a, b]) }
        // tile is middle: needs -1,+1
        if let a = find(tile.rank - 1), let b = find(tile.rank + 1) { combos.append([a, b]) }
        // tile is high: needs -2,-1
        if let a = find(tile.rank - 2), let b = find(tile.rank - 1) { combos.append([a, b]) }
        return combos
    }

    private func resolve(option: SMJ_PendingCall.Option, state: SMJ_AppState) {
        let g = state.game
        switch option {
        case .pass:
            store.dispatch(.clearPendingCall)
            // If we were waiting on someone else's discard, advance normally.
            if let fromSeat = g.lastDiscardSeat, fromSeat != 0 {
                // continue: check AI ron then advance
                continueAfterPlayerPass()
            } else {
                // self-pass after own draw: player must still discard manually
            }
        case .ron:
            store.dispatch(.clearPendingCall)
            guard let discard = g.lastDiscard, let from = g.lastDiscardSeat, let p = g.player else { return }
            let ctx = winContext(for: 0, isTsumo: false, winningTile: discard)
            let result = SMJ_JapaneseRuleEngine.score(concealed: p.concealed + [discard], melds: p.melds, context: ctx)
            finishWithWin(winner: 0, fromSeat: from, tsumo: false, concealed: p.concealed + [discard], result: result)
        case .tsumo:
            store.dispatch(.clearPendingCall)
            guard let p = g.player else { return }
            let ctx = winContext(for: 0, isTsumo: true, winningTile: g.drawnTile ?? p.concealed.last!)
            let result = SMJ_JapaneseRuleEngine.score(concealed: p.concealed, melds: p.melds, context: ctx)
            store.dispatch(.chargeEnergy(.tsumo))
            finishWithWin(winner: 0, fromSeat: 0, tsumo: true, concealed: p.concealed, result: result)
        case .pon:
            store.dispatch(.clearPendingCall)
            store.dispatch(.callPon)
            store.dispatch(.showBanner(.init(style: .callPon, text: "Pon!", token: bannerToken())))
        case .chi(let tiles):
            store.dispatch(.clearPendingCall)
            store.dispatch(.callChi(tiles: tiles))
            store.dispatch(.showBanner(.init(style: .callChi, text: "Chi!", token: bannerToken())))
        case .kan:
            store.dispatch(.clearPendingCall)
            let closed = (g.lastDiscardSeat == nil || g.lastDiscardSeat == 0)
            store.dispatch(.callKan(closed: closed))
        case .riichi:
            // The player still needs to pick the tile to discard; the view layer
            // will route that through declareRiichi. Just clear the offer.
            store.dispatch(.clearPendingCall)
            store.dispatch(.showBanner(.init(style: .riichi, text: "Riichi!", token: bannerToken())))
            store.dispatch(.chargeEnergy(.riichi))
        }
    }

    private func continueAfterPlayerPass() {
        // After player passes on an opponent discard, check AI ron, then advance.
        let g = store.state.game
        guard let discard = g.lastDiscard, let fromSeat = g.lastDiscardSeat else { advanceAndDraw(); return }
        for seat in 1...3 where seat != fromSeat {
            let p = g.players[seat]
            if SMJ_JapaneseRuleEngine.isWinningHand(concealed: p.concealed + [discard], melds: p.melds) {
                let ctx = winContext(for: seat, isTsumo: false, winningTile: discard)
                let result = SMJ_JapaneseRuleEngine.score(concealed: p.concealed + [discard], melds: p.melds, context: ctx)
                if result.hasYaku {
                    finishWithWin(winner: seat, fromSeat: fromSeat, tsumo: false,
                                  concealed: p.concealed + [discard], result: result)
                    return
                }
            }
        }
        advanceAndDraw()
    }

    // MARK: - Iai strikes

    private func performIai(_ strike: SMJ_IaiStrike, state: SMJ_AppState) {
        switch strike {
        case .gale:
            let g = store.state.game
            guard g.wallIndex + 1 < g.wall.count else { return }
            let drawn = [g.wall[g.wallIndex], g.wall[g.wallIndex + 1]]
            store.dispatch(.iaiGaleResolved(drawn: drawn))
        case .flash:
            // target the AI with the most melds; remove one triplet-kind.
            let g = store.state.game
            let target = (1...3).max { g.players[$0].melds.count < g.players[$1].melds.count } ?? 1
            let p = g.players[target]
            let counts = Dictionary(grouping: p.concealed, by: { $0.kindKey })
            let tripleKey = counts.first(where: { $0.value.count >= 3 })?.key
            store.dispatch(.iaiFlashResolved(targetSeat: target, removedKindKey: tripleKey))
        case .musou:
            break // flag already set in reducer
        }
        store.dispatch(.showBanner(.init(style: .iai, text: strike.displayName, token: bannerToken())))
    }

    // MARK: - Win resolution

    private func finishWithWin(winner: SMJ_Seat, fromSeat: SMJ_Seat, tsumo: Bool,
                               concealed: [SMJ_Tile], result: SMJ_ScoreResult) {
        var delta = [0, 0, 0, 0]
        var points = result.points

        // Raikiri inscription bonus (player only, ron only).
        if winner == 0 && !tsumo, store.state.game.inscription == .raikiri {
            points += SMJ_InscriptionEffects.raikiriBonus(.raikiri, basePoints: result.points)
        }

        if tsumo {
            // distribute payment: simplistic equal-ish split already encoded in points
            for seat in 0..<4 where seat != winner {
                let share = points / 3
                delta[seat] -= share
                delta[winner] += share
            }
        } else {
            delta[fromSeat] -= points
            delta[winner] += points
        }
        // riichi sticks to winner
        delta[winner] += store.state.game.riichiSticks * 1000

        let who = winner == 0 ? "You win" : "Opponent \(winner) wins"
        let text = "\(who) — \(result.summary)"
        store.dispatch(.finishRound(resultText: text, winnerSeat: winner, scoreDelta: delta))

        let style: SMJ_Banner.Style = .win
        store.dispatch(.showBanner(.init(style: style, text: text, token: bannerToken())))
    }

    // MARK: - Win context assembly

    private func winContext(for seat: SMJ_Seat, isTsumo: Bool, winningTile: SMJ_Tile) -> SMJ_WinContext {
        let g = store.state.game
        let p = g.players[seat]
        let hasKan = p.melds.contains { $0.isKan }
        var ctx = SMJ_WinContext(
            seatWind: p.seatWind,
            roundWind: g.roundWind,
            isTsumo: isTsumo,
            isRiichi: p.isRiichi,
            isIppatsu: g.ippatsuActiveForSeat == seat,
            isMenzen: p.isMenzen,
            doraIndicators: g.doraIndicators,
            uraDoraIndicators: p.isRiichi ? g.uraDoraIndicators : [],
            winningTile: winningTile
        )
        ctx.doubleHan = (seat == 0 && g.musouActiveThisTurn)
        ctx.inscriptionDaiten = (seat == 0 && SMJ_InscriptionEffects.daitenActive(g.inscription))
        ctx.inscriptionOnimaruBonus = (seat == 0)
            ? SMJ_InscriptionEffects.onimaruHanBonus(g.inscription, hasKan: hasKan) : 0
        return ctx
    }

    // MARK: - Seeds & tokens

    private var seedCounter: UInt64 = 0xC0FFEE
    private func freshSeed() -> UInt64 {
        seedCounter = seedCounter &* 6364136223846793005 &+ 1442695040888963407
        rng = SMJ_SeededRNG(seed: seedCounter)
        return seedCounter
    }

    private var _bannerToken = 0
    private func bannerToken() -> Int { _bannerToken += 1; return _bannerToken }
}
