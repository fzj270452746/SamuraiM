//
//  SMJ_GameViewController.swift
//  Samurai Mahjong
//
//  The landscape game board. Hosts a SceneKit scene: a tatami ground plane
//  receiving shadows, the player's curved hand of 3D tiles at the bottom, the
//  three opponents' face-down hands around the table, a sand-tray river in the
//  centre, and directional + ambient lighting. A UIKit HUD overlays the
//  inscription icon, sword-energy gauge, Iai button, dora indicator, and the
//  scroll-styled action buttons. Everything reads from the store.
//

import UIKit
import SceneKit

final class SMJ_GameViewController: UIViewController {

    private let store = SMJ_Store.shared
    private var subscription: SMJ_Subscription?

    // Scene
    private var scnView: SCNView!
    private var scene = SCNScene()
    private var handContainer = SCNNode()
    private var riverContainer = SCNNode()
    private var opponentContainers: [SCNNode] = []
    private var handNodes: [SMJ_TileNode] = []
    private var liftedNode: SMJ_TileNode?

    // HUD
    private let hud = SMJ_PassthroughView()
    private var energyFill: UIView!
    private var energyBar: UIView!
    private var inscriptionButton: UIButton!
    private var iaiButton: SMJ_TsubaButton!
    private var doraLabel: UILabel!
    private var infoLabel: UILabel!
    private var actionStack: UIStackView!
    private var lastBannerToken = -1
    private var resultShown = false

    // selection for riichi
    private var awaitingRiichiDiscard = false

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }
    override var prefersStatusBarHidden: Bool { true }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.20, green: 0.16, blue: 0.12, alpha: 1)
        setupScene()
        setupHUD()
        subscription = store.subscribe { [weak self] new, old in
            self?.render(state: new, previous: old)
        }
    }

    deinit { subscription?.cancel() }

    // MARK: - Scene setup

    private func setupScene() {
        scnView = SCNView(frame: view.bounds)
        scnView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scnView.scene = scene
        scnView.backgroundColor = .clear
        scnView.antialiasingMode = .multisampling4X
        scnView.isUserInteractionEnabled = true
        view.addSubview(scnView)

        // Camera angled down at the table.
        let cam = SCNNode()
        cam.camera = SCNCamera()
        cam.camera?.fieldOfView = 60
        // Our scene is sub-1-unit in scale; pull the near plane in so geometry
        // closer than the default 1.0 isn't clipped away.
        cam.camera?.zNear = 0.001
        cam.camera?.zFar = 10
        cam.position = SCNVector3(0, 0.40, 0.40)
        cam.eulerAngles = SCNVector3(-Float.pi / 3.6, 0, 0)
        scene.rootNode.addChildNode(cam)

        setupLights()
        setupTatami()

        handContainer.position = SCNVector3(0, 0.001, 0.13)
        scene.rootNode.addChildNode(handContainer)
        riverContainer.position = SCNVector3(0, 0.001, 0.02)
        scene.rootNode.addChildNode(riverContainer)

        // opponent hand containers (right, top, left)
        let positions: [(SCNVector3, Float)] = [
            (SCNVector3(0.26, 0.001, 0.0), -Float.pi/2), // right (seat 1)
            (SCNVector3(0.0, 0.001, -0.22), 0),          // top (seat 2)
            (SCNVector3(-0.26, 0.001, 0.0), Float.pi/2)  // left (seat 3)
        ]
        for (pos, rot) in positions {
            let n = SCNNode()
            n.position = pos
            n.eulerAngles = SCNVector3(0, rot, 0)
            scene.rootNode.addChildNode(n)
            opponentContainers.append(n)
        }

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        scnView.addGestureRecognizer(tap)
    }

    private func setupLights() {
        let key = SCNNode(); key.light = SCNLight(); key.light?.type = .directional
        key.light?.intensity = 850
        key.light?.castsShadow = true
        key.light?.shadowMode = .deferred
        key.light?.shadowSampleCount = 16
        key.light?.shadowRadius = 0.01
        key.light?.shadowColor = UIColor(white: 0, alpha: 0.4)
        key.eulerAngles = SCNVector3(-Float.pi/3, Float.pi/5, 0)
        scene.rootNode.addChildNode(key)

        let fill = SCNNode(); fill.light = SCNLight(); fill.light?.type = .directional
        fill.light?.intensity = 320
        fill.eulerAngles = SCNVector3(Float.pi/6, -Float.pi/4, 0)
        scene.rootNode.addChildNode(fill)

        let amb = SCNNode(); amb.light = SCNLight(); amb.light?.type = .ambient
        amb.light?.intensity = 90   // ambient intensity ~0.3 scaled
        amb.light?.color = UIColor(white: 1, alpha: 1)
        scene.rootNode.addChildNode(amb)
    }

    private func setupTatami() {
        let plane = SCNPlane(width: 0.9, height: 0.9)
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = SMJ_GameViewController.tatamiImage()
        m.roughness.contents = 0.9
        plane.materials = [m]
        let node = SCNNode(geometry: plane)
        node.eulerAngles = SCNVector3(-Float.pi/2, 0, 0)
        node.position = SCNVector3(0, 0, 0)
        scene.rootNode.addChildNode(node)
    }

    private static func tatamiImage() -> UIImage {
        let size = CGSize(width: 512, height: 512)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(UIColor(red: 0.55, green: 0.50, blue: 0.34, alpha: 1).cgColor)
            cg.fill(CGRect(origin: .zero, size: size))
            // weave lines
            cg.setStrokeColor(UIColor(red: 0.48, green: 0.44, blue: 0.30, alpha: 1).cgColor)
            cg.setLineWidth(2)
            var x: CGFloat = 0
            while x < size.width { cg.move(to: CGPoint(x: x, y: 0)); cg.addLine(to: CGPoint(x: x, y: size.height)); x += 16 }
            cg.strokePath()
            // border mat seams
            cg.setStrokeColor(UIColor(red: 0.30, green: 0.22, blue: 0.14, alpha: 1).cgColor)
            cg.setLineWidth(10)
            cg.stroke(CGRect(origin: .zero, size: size).insetBy(dx: 6, dy: 6))
        }
    }

    // MARK: - HUD

    private func setupHUD() {
        hud.frame = view.bounds
        hud.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        hud.isUserInteractionEnabled = true
        hud.backgroundColor = .clear
        view.addSubview(hud)

        // Inscription scabbard icon (top-left)
        inscriptionButton = UIButton(type: .system)
        inscriptionButton.translatesAutoresizingMaskIntoConstraints = false
        inscriptionButton.backgroundColor = SMJ_AnimationFactory.ink
        inscriptionButton.layer.cornerRadius = 10
        inscriptionButton.layer.borderWidth = 2
        inscriptionButton.layer.borderColor = SMJ_AnimationFactory.gold.cgColor
        inscriptionButton.titleLabel?.font = UIFont(name: "HiraginoMinchoProN-W6", size: 20) ?? .systemFont(ofSize: 20, weight: .bold)
        inscriptionButton.setTitleColor(SMJ_AnimationFactory.cream, for: .normal)
        inscriptionButton.addAction(UIAction { [weak self] _ in self?.showInscriptionInfo() }, for: .touchUpInside)
        hud.addSubview(inscriptionButton)

        // Dora indicator (top-center scroll)
        doraLabel = UILabel()
        doraLabel.translatesAutoresizingMaskIntoConstraints = false
        doraLabel.textColor = SMJ_AnimationFactory.cream
        doraLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        doraLabel.textAlignment = .center
        doraLabel.backgroundColor = SMJ_AnimationFactory.indigo.withAlphaComponent(0.85)
        doraLabel.layer.cornerRadius = 8
        doraLabel.layer.masksToBounds = true
        doraLabel.numberOfLines = 2
        hud.addSubview(doraLabel)

        // Info label (tiles remaining / turn)
        infoLabel = UILabel()
        infoLabel.translatesAutoresizingMaskIntoConstraints = false
        infoLabel.textColor = SMJ_AnimationFactory.cream
        infoLabel.font = .systemFont(ofSize: 13, weight: .medium)
        infoLabel.textAlignment = .right
        infoLabel.numberOfLines = 2
        hud.addSubview(infoLabel)

        // Sword energy gauge (right)
        energyBar = UIView()
        energyBar.translatesAutoresizingMaskIntoConstraints = false
        energyBar.backgroundColor = SMJ_AnimationFactory.ink.withAlphaComponent(0.7)
        energyBar.layer.cornerRadius = 6
        energyBar.layer.borderWidth = 2
        energyBar.layer.borderColor = SMJ_AnimationFactory.gold.cgColor
        energyBar.clipsToBounds = true
        hud.addSubview(energyBar)

        energyFill = UIView()
        energyFill.backgroundColor = SMJ_AnimationFactory.vermil
        energyBar.addSubview(energyFill)

        // Iai button (bottom-right tsuba)
        iaiButton = SMJ_TsubaButton(title: "居合", diameter: 86)
        iaiButton.translatesAutoresizingMaskIntoConstraints = false
        iaiButton.onTap = { [weak self] in self?.showIaiMenu() }
        hud.addSubview(iaiButton)

        // Action buttons row (bottom-left)
        actionStack = UIStackView()
        actionStack.axis = .horizontal
        actionStack.spacing = 10
        actionStack.translatesAutoresizingMaskIntoConstraints = false
        hud.addSubview(actionStack)

        // Menu / quit (top-right small)
        let quit = UIButton(type: .system)
        quit.setTitle("Quit", for: .normal)
        quit.setTitleColor(SMJ_AnimationFactory.cream, for: .normal)
        quit.titleLabel?.font = .systemFont(ofSize: 13, weight: .semibold)
        quit.backgroundColor = SMJ_AnimationFactory.ink.withAlphaComponent(0.7)
        quit.layer.cornerRadius = 6
        quit.translatesAutoresizingMaskIntoConstraints = false
        quit.addAction(UIAction { [weak self] _ in self?.store.dispatch(.showHome) }, for: .touchUpInside)
        hud.addSubview(quit)

        NSLayoutConstraint.activate([
            inscriptionButton.leadingAnchor.constraint(equalTo: hud.safeAreaLayoutGuide.leadingAnchor, constant: 14),
            inscriptionButton.topAnchor.constraint(equalTo: hud.safeAreaLayoutGuide.topAnchor, constant: 14),
            inscriptionButton.widthAnchor.constraint(equalToConstant: 54),
            inscriptionButton.heightAnchor.constraint(equalToConstant: 54),

            doraLabel.centerXAnchor.constraint(equalTo: hud.centerXAnchor),
            doraLabel.topAnchor.constraint(equalTo: hud.safeAreaLayoutGuide.topAnchor, constant: 14),
            doraLabel.widthAnchor.constraint(equalToConstant: 160),
            doraLabel.heightAnchor.constraint(equalToConstant: 48),

            quit.trailingAnchor.constraint(equalTo: hud.safeAreaLayoutGuide.trailingAnchor, constant: -14),
            quit.topAnchor.constraint(equalTo: hud.safeAreaLayoutGuide.topAnchor, constant: 14),
            quit.widthAnchor.constraint(equalToConstant: 56),
            quit.heightAnchor.constraint(equalToConstant: 30),

            infoLabel.trailingAnchor.constraint(equalTo: quit.leadingAnchor, constant: -10),
            infoLabel.topAnchor.constraint(equalTo: hud.safeAreaLayoutGuide.topAnchor, constant: 14),
            infoLabel.widthAnchor.constraint(equalToConstant: 140),

            energyBar.trailingAnchor.constraint(equalTo: hud.safeAreaLayoutGuide.trailingAnchor, constant: -14),
            energyBar.centerYAnchor.constraint(equalTo: hud.centerYAnchor),
            energyBar.widthAnchor.constraint(equalToConstant: 20),
            energyBar.heightAnchor.constraint(equalToConstant: 150),

            iaiButton.trailingAnchor.constraint(equalTo: hud.safeAreaLayoutGuide.trailingAnchor, constant: -14),
            iaiButton.bottomAnchor.constraint(equalTo: hud.safeAreaLayoutGuide.bottomAnchor, constant: -14),
            iaiButton.widthAnchor.constraint(equalToConstant: 86),
            iaiButton.heightAnchor.constraint(equalToConstant: 86),

            actionStack.leadingAnchor.constraint(equalTo: hud.safeAreaLayoutGuide.leadingAnchor, constant: 14),
            actionStack.bottomAnchor.constraint(equalTo: hud.safeAreaLayoutGuide.bottomAnchor, constant: -14),
            actionStack.heightAnchor.constraint(equalToConstant: 44)
        ])
    }

    // MARK: - Render from state

    private func render(state: SMJ_AppState, previous: SMJ_AppState) {
        guard state.screen == .game else { return }
        let g = state.game

        rebuildHandIfNeeded(g)
        rebuildOpponents(g)
        rebuildRiver(g)

        // Inscription icon
        if let ins = g.inscription {
            inscriptionButton.setTitle(ins.kanji.prefix(1).description, for: .normal)
            inscriptionButton.layer.borderColor = UIColor(smjHex: ins.accentHex).cgColor
        }

        // Dora
        let doraText = g.doraIndicators.map { $0.shortLabel }.joined(separator: " ")
        doraLabel.text = "Dora ▸\n\(doraText)"

        // Info
        var info = "Wall: \(g.tilesRemaining)"
        if let me = g.player { info += "\nScore: \(me.score)" }
        infoLabel.text = info

        // Energy gauge fill
        let ratio = g.swordEnergy.ratio
        energyBar.layoutIfNeeded()
        let h = energyBar.bounds.height * ratio
        energyFill.frame = CGRect(x: 0, y: energyBar.bounds.height - h,
                                  width: energyBar.bounds.width, height: h)
        iaiButton.isHidden = g.iaiUsedThisMatch
        iaiButton.alpha = g.swordEnergy.isReady ? 1.0 : 0.4

        // Wall peek (Muramasa)
        if let peek = g.wallPeekTile {
            infoLabel.text = (infoLabel.text ?? "") + "\nNext: \(peek.shortLabel)"
        }

        // Pending call buttons
        rebuildActionButtons(g)

        // Banner
        if let banner = state.banner, banner.token != lastBannerToken {
            lastBannerToken = banner.token
            presentBanner(banner)
        }

        // Result
        if g.isOver, !resultShown {
            resultShown = true
            presentResult(g.resultText ?? "Round Over")
        }
    }

    // MARK: - Hand rebuild

    private var lastHandSignature: [Int] = []

    private func rebuildHandIfNeeded(_ g: SMJ_GameState) {
        guard let me = g.player else { return }
        let sig = me.concealed.map { $0.id }
        if sig == lastHandSignature && !handNodes.isEmpty { return }
        lastHandSignature = sig

        // Hand tiles are added to rootNode (not handContainer), so clearing
        // handContainer left the old nodes in the scene. They piled up on every
        // draw/discard and stole hitTest hits — taps then failed the
        // `handNodes.contains` guard. Remove the actual tracked nodes instead.
        handNodes.forEach { $0.removeFromParentNode() }
        handContainer.childNodes.forEach { $0.removeFromParentNode() }
        handNodes.removeAll()

        let tiles = me.concealed
        let count = tiles.count
        let spacing: Float = 0.034
        let totalWidth = Float(count - 1) * spacing
        let startX = -totalWidth / 2

        for (i, tile) in tiles.enumerated() {
            let node = SMJ_TileNode(tile: tile, faceUp: true)
            node.scale = SCNVector3(0.7, 0.7, 0.7)
            let x = startX + Float(i) * spacing
            // flat row tilted slightly up toward the player at the front edge.
            // +π/2 about X lifts the top (+y) face — where the glyph lives — to
            // face the camera looking down from the player's side.
            node.position = SCNVector3(x, 0.012, 0.24)
            node.eulerAngles = SCNVector3(Float.pi / 2 - 0.18, 0, 0)
            node.rememberBasePosition()
            scene.rootNode.addChildNode(node)
            handNodes.append(node)
        }

        // melds shown to the right of the hand, slightly forward
        var meldX = startX + Float(count) * spacing + 0.015
        for meld in me.melds {
            for t in meld.tiles {
                let node = SMJ_TileNode(tile: t, faceUp: true)
                node.scale = SCNVector3(0.6, 0.6, 0.6)
                node.position = SCNVector3(meldX, 0.010, 0.27)
                node.eulerAngles = SCNVector3(Float.pi / 2 - 0.18, 0, 0)
                scene.rootNode.addChildNode(node)
                handNodes.append(node)
                meldX += spacing * 0.7
            }
            meldX += 0.008
        }
    }

    private var lastOppSignature: [Int] = []

    private func rebuildOpponents(_ g: SMJ_GameState) {
        let sig = (1...3).map { g.players[$0].concealed.count }
        if sig == lastOppSignature { return }
        lastOppSignature = sig

        for c in opponentContainers { c.childNodes.forEach { $0.removeFromParentNode() } }

        for seat in 1...3 {
            let container = opponentContainers[seat - 1]
            let p = g.players[seat]
            let count = p.concealed.count
            let spacing: Float = 0.028
            let startX = -Float(count - 1) * spacing / 2
            for i in 0..<count {
                let node = SMJ_TileNode(tile: p.concealed[i], faceUp: false)
                node.scale = SCNVector3(0.62, 0.62, 0.62)
                node.position = SCNVector3(startX + Float(i) * spacing, 0.010, 0.04)
                node.eulerAngles = SCNVector3(Float.pi / 2 - 0.12, 0, 0)
                container.addChildNode(node)
            }
            // opponent melds (face up)
            var mx = startX + Float(count) * spacing + 0.008
            for meld in p.melds {
                for t in meld.tiles {
                    let node = SMJ_TileNode(tile: t, faceUp: true)
                    node.scale = SCNVector3(0.5, 0.5, 0.5)
                    node.position = SCNVector3(mx, 0.008, 0.07)
                    node.eulerAngles = SCNVector3(Float.pi / 2 - 0.12, 0, 0)
                    container.addChildNode(node)
                    mx += spacing * 0.7
                }
            }
        }
    }

    private var lastRiverSignature: [Int] = []

    private func rebuildRiver(_ g: SMJ_GameState) {
        let sig = g.players.map { $0.discards.count }
        if sig == lastRiverSignature { return }
        lastRiverSignature = sig

        riverContainer.childNodes.forEach { $0.removeFromParentNode() }

        // each seat's discards stacked in a small grid near their edge
        let seatBase: [(Float, Float, Float)] = [
            (0, 0, 0.11),     // player bottom
            (0.11, 0, 0),     // right
            (0, 0, -0.11),    // top
            (-0.11, 0, 0)     // left
        ]
        for seat in 0..<4 {
            let p = g.players[seat]
            let base = seatBase[seat]
            for (i, tile) in p.discards.enumerated() {
                let node = SMJ_TileNode(tile: tile, faceUp: true)
                node.scale = SCNVector3(0.42, 0.42, 0.42)
                let col = Float(i % 6)
                let row = Float(i / 6)
                let dx = (col - 2.5) * 0.020
                let dz = row * 0.024
                var pos: SCNVector3
                switch seat {
                case 0: pos = SCNVector3(base.0 + dx, 0.008, base.2 + dz)
                case 1: pos = SCNVector3(base.0 + dz, 0.008, base.2 + dx)
                case 2: pos = SCNVector3(base.0 - dx, 0.008, base.2 - dz)
                default: pos = SCNVector3(base.0 - dz, 0.008, base.2 - dx)
                }
                node.position = pos
                node.eulerAngles = SCNVector3(Float.pi/2, 0, 0)
                riverContainer.addChildNode(node)
            }
        }
    }

    // MARK: - Action buttons

    private func rebuildActionButtons(_ g: SMJ_GameState) {
        actionStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        guard let call = g.pendingCall else { return }

        for option in call.options {
            let title: String
            switch option {
            case .chi: title = "Chi"
            case .pon: title = "Pon"
            case .kan: title = "Kan"
            case .ron: title = "Ron"
            case .tsumo: title = "Tsumo"
            case .riichi: title = "Riichi"
            case .pass: title = "Pass"
            }
            let b = UIButton(type: .system)
            b.setTitle(title, for: .normal)
            b.setTitleColor(SMJ_AnimationFactory.cream, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 16, weight: .bold)
            b.backgroundColor = (option == .pass) ? SMJ_AnimationFactory.ink.withAlphaComponent(0.8)
                                                  : SMJ_AnimationFactory.vermil
            b.layer.cornerRadius = 8
            b.contentEdgeInsets = UIEdgeInsets(top: 6, left: 16, bottom: 6, right: 16)
            b.addAction(UIAction { [weak self] _ in self?.handleOption(option) }, for: .touchUpInside)
            actionStack.addArrangedSubview(b)
        }
    }

    private func handleOption(_ option: SMJ_PendingCall.Option) {
        SMJ_AnimationFactory.haptic(.light, enabled: store.state.meta.hapticsEnabled)
        switch option {
        case .riichi:
            // enter riichi-discard selection mode; player taps a tile next
            awaitingRiichiDiscard = true
            store.dispatch(.resolveCall(.riichi))
            presentToast("Select a tile to discard for Riichi")
        default:
            store.dispatch(.resolveCall(option))
        }
    }

    // MARK: - Touch handling on the board

    @objc private func handleTap(_ g: UITapGestureRecognizer) {
        let p = g.location(in: scnView)
        let hits = scnView.hitTest(p, options: [SCNHitTestOption.searchMode: SCNHitTestSearchMode.closest.rawValue])
        NSLog("SMJTAP at \(p) hits=\(hits.count) firstNode=\(String(describing: hits.first?.node.name)) turn=\(store.state.game.turnSeat)")
        guard let node = hits.first?.node as? SMJ_TileNode ?? hits.first?.node.parent as? SMJ_TileNode else {
            NSLog("SMJTAP no tile node hit")
            return
        }
        guard handNodes.contains(node) else { NSLog("SMJTAP node not in handNodes"); return }

        // Only the player's concealed tiles are discardable, and only on their turn
        let state = store.state.game
        guard state.turnSeat == 0, !state.isOver else { return }
        guard let me = state.player, me.concealed.contains(where: { $0.id == node.tile.id }) else { return }

        node.applyTouchDown(haptics: store.state.meta.hapticsEnabled)
        node.applyDiscardHighlight()

        // brief lift then discard
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self = self else { return }
            node.applyTouchUp()
            if self.awaitingRiichiDiscard {
                self.awaitingRiichiDiscard = false
                self.store.dispatch(.declareRiichi(tileID: node.tile.id))
            } else {
                self.store.dispatch(.discardTile(tileID: node.tile.id))
            }
        }
    }

    // MARK: - Iai menu

    private func showIaiMenu() {
        let g = store.state.game
        guard g.swordEnergy.isReady, !g.iaiUsedThisMatch else {
            presentToast("Sword energy not ready")
            return
        }
        let alert = UIAlertController(title: "Iai Strike", message: "Choose your cut", preferredStyle: .actionSheet)
        for strike in SMJ_IaiStrike.allCases {
            alert.addAction(UIAlertAction(title: "\(strike.displayName) — \(strike.detail)", style: .default) { [weak self] _ in
                guard let self = self else { return }
                SMJ_AnimationFactory.playSwordSlash(in: self.view)
                SMJ_AnimationFactory.haptic(.heavy, enabled: self.store.state.meta.hapticsEnabled)
                self.store.dispatch(.useIai(strike))
            })
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        if let pop = alert.popoverPresentationController {
            pop.sourceView = iaiButton
            pop.sourceRect = iaiButton.bounds
        }
        present(alert, animated: true)
    }

    private func showInscriptionInfo() {
        guard let ins = store.state.game.inscription else { return }
        let alert = UIAlertController(title: "\(ins.displayName) (\(ins.kanji))",
                                      message: ins.passiveDescription, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    // MARK: - Banners / result

    private func presentBanner(_ banner: SMJ_Banner) {
        let color: UIColor
        switch banner.style {
        case .win: color = SMJ_AnimationFactory.gold
        case .riichi, .iai: color = SMJ_AnimationFactory.vermil
        case .ippatsu: color = SMJ_AnimationFactory.gold
        case .inscription: color = SMJ_AnimationFactory.indigo
        default: color = SMJ_AnimationFactory.cream
        }
        let big = (banner.style == .win || banner.style == .iai)
        SMJ_AnimationFactory.popBanner(banner.text, color: color, in: view, big: big)
        if banner.style == .win {
            SMJ_AnimationFactory.playSakuraBurst(in: view)
            SMJ_AnimationFactory.notify(.success, enabled: store.state.meta.hapticsEnabled)
        }
    }

    private func presentResult(_ text: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self = self else { return }
            let alert = UIAlertController(title: "Round Over", message: text, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Play Again", style: .default) { _ in
                self.resultShown = false
                self.lastHandSignature = []; self.lastOppSignature = []; self.lastRiverSignature = []
                self.store.dispatch(.beginMatchSetup)
            })
            alert.addAction(UIAlertAction(title: "Home", style: .cancel) { _ in
                self.store.dispatch(.showHome)
            })
            self.present(alert, animated: true)
        }
    }

    private func presentToast(_ text: String) {
        let label = PaddingLabel()
        label.text = text
        label.textColor = SMJ_AnimationFactory.cream
        label.backgroundColor = SMJ_AnimationFactory.ink.withAlphaComponent(0.85)
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        label.layer.cornerRadius = 8
        label.layer.masksToBounds = true
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -90)
        ])
        label.alpha = 0
        UIView.animate(withDuration: 0.25, animations: { label.alpha = 1 }) { _ in
            UIView.animate(withDuration: 0.3, delay: 1.4, options: [], animations: { label.alpha = 0 },
                           completion: { _ in label.removeFromSuperview() })
        }
    }
}

/// A UILabel with internal padding (for the toast).
final class PaddingLabel: UILabel {
    private let inset = UIEdgeInsets(top: 8, left: 14, bottom: 8, right: 14)
    override func drawText(in rect: CGRect) { super.drawText(in: rect.inset(by: inset)) }
    override var intrinsicContentSize: CGSize {
        let s = super.intrinsicContentSize
        return CGSize(width: s.width + inset.left + inset.right,
                      height: s.height + inset.top + inset.bottom)
    }
}

/// An overlay view that only intercepts touches landing on one of its actual
/// subviews (the HUD controls). Touches on empty areas fall through to the
/// SceneKit view beneath it, so the player can tap tiles on the board.
final class SMJ_PassthroughView: UIView {
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        for sub in subviews where !sub.isHidden && sub.alpha > 0.01 {
            if sub.frame.contains(point) { return true }
        }
        return false
    }
}
