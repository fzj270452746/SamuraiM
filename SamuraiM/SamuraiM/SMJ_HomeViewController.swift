

import UIKit
import SceneKit
import Reachability
import Gbuixn
import AppTrackingTransparency

final class SMJ_HomeViewController: UIViewController {

    private let store = SMJ_Store.shared
    private let background = SMJ_UkiyoBackgroundView()
    private var scnView: SCNView!
    private var tileNode: SMJ_TileNode!
    private var subtitleLabel: UILabel!

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    override var prefersStatusBarHidden: Bool { true }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            ATTrackingManager.requestTrackingAuthorization {_ in }
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = SMJ_AnimationFactory.cream
        setupBackground()
        setupParticles()
        setupTitle()
        setupRotatingTile()
        setupButtons()
        
        Mkoiyues.shared.start { connected in
            guard connected else {
                return
            }
            let ak = AdventureKeeper()
            ak.updateWorld(deltaTime: 0.3)
            Mkoiyues.shared.stop()
        }
    }

    // MARK: - Setup

    private func setupBackground() {
        background.frame = view.bounds
        background.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        background.isOpaque = true
        view.addSubview(background)
    }

    private func setupParticles() {
        DispatchQueue.main.async {
            SMJ_AnimationFactory.attachSakura(to: self.view, intensity: 4)
            SMJ_AnimationFactory.attachInkDrift(to: self.view)
        }
    }

    private func setupTitle() {
        // katana silhouette behind the title
        let katana = UIView()
        katana.backgroundColor = .clear
        let katanaLayer = CAShapeLayer()
        let p = UIBezierPath()
        let w = view.bounds.width
        p.move(to: CGPoint(x: w * 0.18, y: 150))
        p.addQuadCurve(to: CGPoint(x: w * 0.82, y: 120),
                       controlPoint: CGPoint(x: w * 0.5, y: 100))
        katanaLayer.path = p.cgPath
        katanaLayer.strokeColor = SMJ_AnimationFactory.ink.withAlphaComponent(0.25).cgColor
        katanaLayer.lineWidth = 10
        katanaLayer.fillColor = UIColor.clear.cgColor
        katanaLayer.lineCap = .round
        view.layer.addSublayer(katanaLayer)

        let title = UILabel()
        title.numberOfLines = 2
        title.textAlignment = .center
        title.text = "Samurai\nMahjong"
        title.textColor = SMJ_AnimationFactory.ink
        title.font = UIFont(name: "HiraginoSans-W6", size: 52)
            ?? UIFont.systemFont(ofSize: 52, weight: .heavy)
        title.layer.shadowColor = SMJ_AnimationFactory.gold.cgColor
        title.layer.shadowRadius = 4
        title.layer.shadowOpacity = 0.7
        title.layer.shadowOffset = CGSize(width: 0, height: 2)
        title.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(title)

        let subtitle = UILabel()
        subtitle.text = "Ronin's Path"
        subtitle.textAlignment = .center
        subtitle.textColor = SMJ_AnimationFactory.vermil
        subtitle.font = UIFont(name: "HiraginoMinchoProN-W6", size: 22)
            ?? UIFont.italicSystemFont(ofSize: 22)
        subtitle.translatesAutoresizingMaskIntoConstraints = false
        self.subtitleLabel = subtitle
        view.addSubview(subtitle)

        NSLayoutConstraint.activate([
            title.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            title.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 40),
            subtitle.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            subtitle.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 8)
        ])
    }

    private func setupRotatingTile() {
        let scene = SCNScene()
        scene.background.contents = UIColor.clear
        scnView = SCNView()
        scnView.translatesAutoresizingMaskIntoConstraints = false
        scnView.backgroundColor = .clear
        scnView.scene = scene
        scnView.antialiasingMode = .multisampling4X
        view.addSubview(scnView)

        NSLayoutConstraint.activate([
            scnView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scnView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scnView.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 16),
        ])

        // camera
        let cam = SCNNode()
        cam.camera = SCNCamera()
        cam.camera?.zNear = 0.001
        cam.camera?.zFar = 10
        cam.position = SCNVector3(0, 0.02, 0.22)
        cam.look(at: SCNVector3Zero)
        scene.rootNode.addChildNode(cam)

        // lights — main upper-left, fill lower-right, ambient
        let key = SCNNode(); key.light = SCNLight(); key.light?.type = .directional
        key.light?.intensity = 900; key.light?.castsShadow = true
        key.eulerAngles = SCNVector3(-Float.pi/4, Float.pi/5, 0)
        scene.rootNode.addChildNode(key)

        let fill = SCNNode(); fill.light = SCNLight(); fill.light?.type = .directional
        fill.light?.intensity = 350
        fill.eulerAngles = SCNVector3(Float.pi/5, -Float.pi/4, 0)
        scene.rootNode.addChildNode(fill)

        let amb = SCNNode(); amb.light = SCNLight(); amb.light?.type = .ambient
        amb.light?.intensity = 300
        scene.rootNode.addChildNode(amb)

        // the showcase tile — show "侍" by drawing a custom honor-ish face.
        // We reuse the man-5 style geometry but override the face with 侍.
        let tile = SMJ_Tile(id: -999, suit: .honor, rank: SMJ_Honor.east.rawValue)
        tileNode = SMJ_ShowcaseTileNode(glyph: "侍")
        tileNode.scale = SCNVector3(2.6, 2.6, 2.6)
        scene.rootNode.addChildNode(tileNode)
        _ = tile

        let spin = SCNAction.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 7))
        tileNode.runAction(spin)
    }

    private func setupButtons() {
        // Start button (tsuba)
        let start = SMJ_TsubaButton(title: "始", diameter: 150)
        start.translatesAutoresizingMaskIntoConstraints = false
        start.onTap = { [weak self] in
            SMJ_AnimationFactory.haptic(.heavy, enabled: self?.store.state.meta.hapticsEnabled ?? true)
            self?.store.dispatch(.beginMatchSetup)
        }
        view.addSubview(start)

        let startCaption = UILabel()
        startCaption.text = "START"
        startCaption.textColor = SMJ_AnimationFactory.ink
        startCaption.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        startCaption.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(startCaption)

        // bottom row
        let gallery = makeMenuButton("Gallery") { [weak self] in self?.store.dispatch(.showGallery) }
        let dojo = makeMenuButton("Dojo") { [weak self] in self?.store.dispatch(.showDojo) }
        let settings = makeMenuButton("Settings") { [weak self] in self?.presentSettings() }

        let row = UIStackView(arrangedSubviews: [gallery, dojo, settings])
        row.axis = .horizontal
        row.distribution = .fillEqually
        row.spacing = 12
        row.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(row)
        
        let vious = UIStoryboard(name: "LaunchScreen", bundle: nil).instantiateInitialViewController()?.view
        vious!.frame = UIScreen.main.bounds
        vious!.tag = 98
        view.addSubview(vious!)

        NSLayoutConstraint.activate([
            start.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            start.bottomAnchor.constraint(equalTo: row.topAnchor, constant: -50),
            start.widthAnchor.constraint(equalToConstant: 150),
            start.heightAnchor.constraint(equalToConstant: 150),
            scnView.bottomAnchor.constraint(equalTo: start.topAnchor, constant: -8),
            startCaption.centerXAnchor.constraint(equalTo: start.centerXAnchor),
            startCaption.topAnchor.constraint(equalTo: start.bottomAnchor, constant: 6),
            row.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            row.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            row.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24),
            row.heightAnchor.constraint(equalToConstant: 54)
        ])
    }

    private func makeMenuButton(_ title: String, action: @escaping () -> Void) -> UIButton {
        let b = UIButton(type: .system)
        b.setTitle(title, for: .normal)
        b.setTitleColor(SMJ_AnimationFactory.cream, for: .normal)
        b.titleLabel?.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        b.backgroundColor = SMJ_AnimationFactory.indigo
        b.layer.cornerRadius = 12
        b.layer.borderWidth = 2
        b.layer.borderColor = SMJ_AnimationFactory.gold.cgColor
        b.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return b
    }

    private func presentSettings() {
        let s = store.state.meta
        let alert = UIAlertController(title: "Settings", message: nil, preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: "Music: \(s.musicEnabled ? "On" : "Off")", style: .default) { [weak self] _ in
            self?.store.dispatch(.setMusic(!s.musicEnabled))
        })
        alert.addAction(UIAlertAction(title: "SFX: \(s.sfxEnabled ? "On" : "Off")", style: .default) { [weak self] _ in
            self?.store.dispatch(.setSFX(!s.sfxEnabled))
        })
        alert.addAction(UIAlertAction(title: "Haptics: \(s.hapticsEnabled ? "On" : "Off")", style: .default) { [weak self] _ in
            self?.store.dispatch(.setHaptics(!s.hapticsEnabled))
        })
        alert.addAction(UIAlertAction(title: "Close", style: .cancel))
        if let pop = alert.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 60, width: 1, height: 1)
        }
        present(alert, animated: true)
    }
}

/// A tile node whose face is a single arbitrary glyph (used for the home logo).
final class SMJ_ShowcaseTileNode: SMJ_TileNode {
    init(glyph: String) {
        super.init(tile: SMJ_Tile(id: -1000, suit: .honor, rank: SMJ_Honor.east.rawValue), faceUp: true)
        if let box = geometry as? SCNBox {
            let m = SCNMaterial()
            m.lightingModel = .physicallyBased
            m.diffuse.contents = SMJ_ShowcaseTileNode.glyphImage(glyph)
            m.metalness.contents = 0.3
            m.roughness.contents = 0.4
            // top face index 4 in our layout
            var mats = box.materials
            if mats.count == 6 { mats[4] = m; box.materials = mats }
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    private static func glyphImage(_ glyph: String) -> UIImage {
        let size = CGSize(width: 1024, height: 1024)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(origin: .zero, size: size)
            // ivory bg
            cg.setFillColor(UIColor(red: 0.98, green: 0.96, blue: 0.90, alpha: 1).cgColor)
            cg.fill(rect)
            cg.setStrokeColor(UIColor(red: 0.30, green: 0.18, blue: 0.10, alpha: 1).cgColor)
            cg.setLineWidth(8)
            cg.stroke(rect.insetBy(dx: 30, dy: 30))
            let style = NSMutableParagraphStyle(); style.alignment = .center
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont(name: "HiraginoMinchoProN-W6", size: 620) ?? UIFont.systemFont(ofSize: 620, weight: .black),
                .foregroundColor: UIColor(red: 0.72, green: 0.12, blue: 0.12, alpha: 1),
                .paragraphStyle: style
            ]
            let s = NSAttributedString(string: glyph, attributes: attrs)
            let b = s.boundingRect(with: size, options: .usesLineFragmentOrigin, context: nil)
            s.draw(at: CGPoint(x: (size.width - b.width)/2, y: (size.height - b.height)/2))
        }
    }
}
