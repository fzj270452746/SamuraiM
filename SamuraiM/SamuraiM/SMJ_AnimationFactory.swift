//
//  SMJ_AnimationFactory.swift
//  Samurai Mahjong
//
//  Reusable UIKit / CAEmitter animations: sword-slash flashes, sakura petals,
//  drifting ink particles, and haptics. The palette is deliberately warm and
//  woodblock-inspired (ink, indigo, gold, sakura pink) — no blood/gore, to
//  keep the app comfortably within App Store content guidelines.
//

import UIKit

enum SMJ_AnimationFactory {

    // MARK: - Palette

    static let ink     = UIColor(red: 0.16, green: 0.14, blue: 0.13, alpha: 1)
    static let indigo  = UIColor(red: 0.18, green: 0.22, blue: 0.42, alpha: 1)
    static let gold    = UIColor(red: 0.86, green: 0.70, blue: 0.32, alpha: 1)
    static let sakura  = UIColor(red: 0.97, green: 0.78, blue: 0.84, alpha: 1)
    static let vermil  = UIColor(red: 0.78, green: 0.27, blue: 0.20, alpha: 1)
    static let cream   = UIColor(red: 0.96, green: 0.93, blue: 0.85, alpha: 1)

    // MARK: - Sword slash (full-screen horizontal flash)

    /// A bright diagonal slash sweeps across `view`, then fades. Used for Iai
    /// strikes and the "Ippatsu" flash. No blood — a clean light streak.
    static func playSwordSlash(in view: UIView, completion: (() -> Void)? = nil) {
        let overlay = UIView(frame: view.bounds)
        overlay.backgroundColor = UIColor.black.withAlphaComponent(0.0)
        overlay.isUserInteractionEnabled = false
        view.addSubview(overlay)

        // dim
        UIView.animate(withDuration: 0.12) {
            overlay.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        }

        // slash line
        let slash = CAGradientLayerSlash(bounds: view.bounds)
        overlay.layer.addSublayer(slash)

        let reveal = CABasicAnimation(keyPath: "strokeEnd")
        reveal.fromValue = 0; reveal.toValue = 1
        reveal.duration = 0.22
        reveal.timingFunction = CAMediaTimingFunction(name: .easeOut)
        slash.shapeLayer.add(reveal, forKey: "slash")
        slash.shapeLayer.strokeEnd = 1

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) {
            UIView.animate(withDuration: 0.35, animations: {
                overlay.alpha = 0
            }, completion: { _ in
                overlay.removeFromSuperview()
                completion?()
            })
        }
    }

    /// Builds a stroked diagonal slash path inside a container layer.
    private final class CAGradientLayerSlash: CALayer {
        let shapeLayer = CAShapeLayer()
        init(bounds: CGRect) {
            super.init()
            self.frame = bounds
            let path = UIBezierPath()
            path.move(to: CGPoint(x: -40, y: bounds.height * 0.72))
            path.addLine(to: CGPoint(x: bounds.width + 40, y: bounds.height * 0.28))
            shapeLayer.path = path.cgPath
            shapeLayer.strokeColor = UIColor.white.cgColor
            shapeLayer.lineWidth = 7
            shapeLayer.fillColor = UIColor.clear.cgColor
            shapeLayer.shadowColor = SMJ_AnimationFactory.gold.cgColor
            shapeLayer.shadowRadius = 18
            shapeLayer.shadowOpacity = 0.9
            shapeLayer.shadowOffset = .zero
            shapeLayer.lineCap = .round
            addSublayer(shapeLayer)
        }
        required init?(coder: NSCoder) { fatalError() }
        override init(layer: Any) { super.init(layer: layer) }
    }

    // MARK: - Sakura petals

    /// Continuous drifting sakura petals, attached to `view`. Returns the
    /// emitter so the caller can remove it. Gentle, ambient — for menus/win.
    @discardableResult
    static func attachSakura(to view: UIView, intensity: Float = 6) -> CAEmitterLayer {
        let emitter = CAEmitterLayer()
        emitter.frame = view.bounds
        emitter.emitterPosition = CGPoint(x: view.bounds.midX, y: -20)
        emitter.emitterSize = CGSize(width: view.bounds.width, height: 1)
        emitter.emitterShape = .line
        emitter.renderMode = .additive

        let cell = CAEmitterCell()
        cell.contents = petalImage().cgImage
        cell.birthRate = intensity
        cell.lifetime = 12
        cell.velocity = 45
        cell.velocityRange = 25
        cell.emissionLongitude = .pi
        cell.emissionRange = .pi / 6
        cell.spin = 1.2
        cell.spinRange = 2.0
        cell.scale = 0.5
        cell.scaleRange = 0.3
        cell.alphaSpeed = -0.08
        cell.yAcceleration = 12
        cell.xAcceleration = 6

        emitter.emitterCells = [cell]
        view.layer.insertSublayer(emitter, at: 0)
        return emitter
    }

    /// One-shot sakura "burst" used on a win — petals explode outward.
    static func playSakuraBurst(in view: UIView) {
        let emitter = CAEmitterLayer()
        emitter.frame = view.bounds
        emitter.emitterPosition = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        emitter.emitterSize = CGSize(width: 10, height: 10)
        emitter.emitterShape = .point
        emitter.renderMode = .additive

        let cell = CAEmitterCell()
        cell.contents = petalImage().cgImage
        cell.birthRate = 600
        cell.lifetime = 2.4
        cell.velocity = 320
        cell.velocityRange = 140
        cell.emissionRange = .pi * 2
        cell.spin = 3
        cell.spinRange = 5
        cell.scale = 0.6
        cell.scaleRange = 0.4
        cell.alphaSpeed = -0.5
        cell.yAcceleration = 120

        emitter.emitterCells = [cell]
        view.layer.addSublayer(emitter)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { emitter.birthRate = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { emitter.removeFromSuperlayer() }
    }

    // MARK: - Ink particles (ambient)

    /// Soft drifting ink motes for the home background.
    @discardableResult
    static func attachInkDrift(to view: UIView) -> CAEmitterLayer {
        let emitter = CAEmitterLayer()
        emitter.frame = view.bounds
        emitter.emitterPosition = CGPoint(x: view.bounds.midX, y: view.bounds.maxY + 10)
        emitter.emitterSize = CGSize(width: view.bounds.width, height: 1)
        emitter.emitterShape = .line

        let cell = CAEmitterCell()
        cell.contents = inkMoteImage().cgImage
        cell.birthRate = 3
        cell.lifetime = 16
        cell.velocity = -28
        cell.velocityRange = 14
        cell.emissionLongitude = -.pi / 2
        cell.emissionRange = .pi / 8
        cell.scale = 0.4
        cell.scaleRange = 0.3
        cell.alphaSpeed = -0.05
        cell.xAcceleration = 4

        emitter.emitterCells = [cell]
        view.layer.insertSublayer(emitter, at: 0)
        return emitter
    }

    // MARK: - Banner pop

    /// Pops a calligraphy-style banner label (riichi / pon / win) and removes it.
    static func popBanner(_ text: String, color: UIColor, in view: UIView, big: Bool = false) {
        let label = UILabel()
        label.text = text
        label.textColor = color
        label.font = UIFont(name: "HiraginoSans-W6", size: big ? 72 : 44)
            ?? UIFont.systemFont(ofSize: big ? 72 : 44, weight: .heavy)
        label.textAlignment = .center
        label.layer.shadowColor = UIColor.black.cgColor
        label.layer.shadowRadius = 6
        label.layer.shadowOpacity = 0.6
        label.layer.shadowOffset = CGSize(width: 0, height: 2)
        label.sizeToFit()
        label.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY * 0.7)
        label.transform = CGAffineTransform(scaleX: 0.2, y: 0.2)
        label.alpha = 0
        view.addSubview(label)

        UIView.animate(withDuration: 0.28, delay: 0, usingSpringWithDamping: 0.55,
                       initialSpringVelocity: 0.8, options: [], animations: {
            label.transform = .identity
            label.alpha = 1
        }, completion: { _ in
            UIView.animate(withDuration: 0.4, delay: 0.7, options: [], animations: {
                label.alpha = 0
                label.transform = CGAffineTransform(translationX: 0, y: -30)
            }, completion: { _ in label.removeFromSuperview() })
        })
    }

    // MARK: - Haptics

    static func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle, enabled: Bool) {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }

    static func notify(_ type: UINotificationFeedbackGenerator.FeedbackType, enabled: Bool) {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(type)
    }

    // MARK: - Particle sprites (procedural)

    private static func petalImage() -> UIImage {
        let size = CGSize(width: 28, height: 28)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            let path = UIBezierPath()
            // simple 5-notch petal
            path.move(to: CGPoint(x: 14, y: 2))
            path.addCurve(to: CGPoint(x: 26, y: 14),
                          controlPoint1: CGPoint(x: 22, y: 2), controlPoint2: CGPoint(x: 26, y: 8))
            path.addCurve(to: CGPoint(x: 14, y: 26),
                          controlPoint1: CGPoint(x: 26, y: 20), controlPoint2: CGPoint(x: 20, y: 26))
            path.addCurve(to: CGPoint(x: 2, y: 14),
                          controlPoint1: CGPoint(x: 8, y: 26), controlPoint2: CGPoint(x: 2, y: 20))
            path.addCurve(to: CGPoint(x: 14, y: 2),
                          controlPoint1: CGPoint(x: 2, y: 8), controlPoint2: CGPoint(x: 6, y: 2))
            sakura.setFill()
            path.fill()
        }
    }

    private static func inkMoteImage() -> UIImage {
        let size = CGSize(width: 16, height: 16)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(ink.withAlphaComponent(0.5).cgColor)
            cg.fillEllipse(in: CGRect(x: 3, y: 3, width: 10, height: 10))
        }
    }
}
