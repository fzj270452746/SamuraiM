//
//  SMJ_UIKit.swift
//  Samurai Mahjong
//
//  Small shared UIKit building blocks rendered procedurally: an ukiyo-e
//  wave/Fuji gradient background view, a sword-guard (tsuba) styled button,
//  and a scroll-styled panel. Keeping these here avoids repeating Core
//  Graphics code across the view controllers.
//

import UIKit

// MARK: - Ukiyo-e background (waves + Mt. Fuji + sky)

final class SMJ_UkiyoBackgroundView: UIView {

    var portrait: Bool = true

    override func draw(_ rect: CGRect) {
        guard let cg = UIGraphicsGetCurrentContext() else { return }

        // Sky gradient (warm dawn — calm, not eerie)
        let sky = [UIColor(red: 0.96, green: 0.91, blue: 0.80, alpha: 1).cgColor,
                   UIColor(red: 0.93, green: 0.80, blue: 0.66, alpha: 1).cgColor]
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: sky as CFArray, locations: [0, 1]) {
            cg.drawLinearGradient(grad, start: .zero,
                                  end: CGPoint(x: 0, y: rect.height * 0.6), options: [])
        }

        // Sun disc
        let sunR = rect.width * 0.16
        cg.setFillColor(UIColor(red: 0.86, green: 0.42, blue: 0.34, alpha: 0.85).cgColor)
        cg.fillEllipse(in: CGRect(x: rect.width * 0.62, y: rect.height * 0.12,
                                  width: sunR * 2, height: sunR * 2))

        // Mt. Fuji
        let baseY = rect.height * 0.58
        let peakX = rect.width * 0.38
        let peakY = rect.height * 0.30
        let fuji = UIBezierPath()
        fuji.move(to: CGPoint(x: peakX - rect.width * 0.34, y: baseY))
        fuji.addLine(to: CGPoint(x: peakX, y: peakY))
        fuji.addLine(to: CGPoint(x: peakX + rect.width * 0.34, y: baseY))
        fuji.close()
        UIColor(red: 0.34, green: 0.40, blue: 0.55, alpha: 1).setFill()
        fuji.fill()
        // snow cap
        let cap = UIBezierPath()
        cap.move(to: CGPoint(x: peakX - rect.width * 0.08, y: peakY + rect.height * 0.05))
        cap.addLine(to: CGPoint(x: peakX, y: peakY))
        cap.addLine(to: CGPoint(x: peakX + rect.width * 0.08, y: peakY + rect.height * 0.05))
        cap.addQuadCurve(to: CGPoint(x: peakX - rect.width * 0.08, y: peakY + rect.height * 0.05),
                         controlPoint: CGPoint(x: peakX, y: peakY + rect.height * 0.09))
        cap.close()
        SMJ_AnimationFactory.cream.setFill()
        cap.fill()

        // Stylised waves (Hokusai-ish stacked arcs)
        drawWaves(cg, rect: rect, startY: baseY)
    }

    private func drawWaves(_ cg: CGContext, rect: CGRect, startY: CGFloat) {
        let waveColors = [UIColor(red: 0.16, green: 0.30, blue: 0.46, alpha: 1),
                          UIColor(red: 0.22, green: 0.40, blue: 0.58, alpha: 1)]
        var y = startY
        var i = 0
        while y < rect.height {
            let color = waveColors[i % 2]
            color.setFill()
            let path = UIBezierPath()
            path.move(to: CGPoint(x: 0, y: y))
            let segW = rect.width / 5
            var x: CGFloat = 0
            while x < rect.width {
                path.addQuadCurve(to: CGPoint(x: x + segW, y: y),
                                  controlPoint: CGPoint(x: x + segW/2, y: y - 26))
                x += segW
            }
            path.addLine(to: CGPoint(x: rect.width, y: rect.height))
            path.addLine(to: CGPoint(x: 0, y: rect.height))
            path.close()
            path.fill()
            // foam dots
            SMJ_AnimationFactory.cream.withAlphaComponent(0.5).setFill()
            var fx: CGFloat = segW/2
            while fx < rect.width {
                cg.fillEllipse(in: CGRect(x: fx-3, y: y-3, width: 6, height: 6))
                fx += segW
            }
            y += 42
            i += 1
        }
    }
}

// MARK: - Tsuba (sword-guard) button

/// A round, sword-guard-styled button. `kanji` shows a centred glyph; a gold
/// rim and ink fill give it a forged look. A quick gleam plays on tap.
final class SMJ_TsubaButton: UIControl {

    private let titleLabel = UILabel()
    var onTap: (() -> Void)?

    init(title: String, diameter: CGFloat = 150) {
        super.init(frame: CGRect(x: 0, y: 0, width: diameter, height: diameter))
        titleLabel.text = title
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 2
        titleLabel.textColor = SMJ_AnimationFactory.cream
        titleLabel.font = UIFont(name: "HiraginoSans-W6", size: diameter * 0.18)
            ?? UIFont.systemFont(ofSize: diameter * 0.18, weight: .bold)
        titleLabel.frame = bounds.insetBy(dx: diameter * 0.18, dy: diameter * 0.18)
        addSubview(titleLabel)
        addTarget(self, action: #selector(handleTap), for: .touchUpInside)
        addTarget(self, action: #selector(down), for: .touchDown)
        addTarget(self, action: #selector(up), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        isUserInteractionEnabled = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        titleLabel.frame = bounds.insetBy(dx: bounds.width * 0.18, dy: bounds.height * 0.18)
    }

    override func draw(_ rect: CGRect) {
        guard let cg = UIGraphicsGetCurrentContext() else { return }
        let inset: CGFloat = 6
        let circle = rect.insetBy(dx: inset, dy: inset)
        // ink fill
        cg.setFillColor(SMJ_AnimationFactory.ink.cgColor)
        cg.fillEllipse(in: circle)
        // gold rim
        cg.setStrokeColor(SMJ_AnimationFactory.gold.cgColor)
        cg.setLineWidth(5)
        cg.strokeEllipse(in: circle)
        // inner thin rim
        cg.setStrokeColor(SMJ_AnimationFactory.gold.withAlphaComponent(0.5).cgColor)
        cg.setLineWidth(2)
        cg.strokeEllipse(in: circle.insetBy(dx: 12, dy: 12))
        // four spokes (tsuba openwork)
        cg.setStrokeColor(SMJ_AnimationFactory.gold.withAlphaComponent(0.7).cgColor)
        cg.setLineWidth(3)
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = circle.width / 2
        for i in 0..<4 {
            let a = CGFloat(i) * .pi / 2 + .pi / 4
            cg.move(to: CGPoint(x: c.x + cos(a) * (r * 0.5), y: c.y + sin(a) * (r * 0.5)))
            cg.addLine(to: CGPoint(x: c.x + cos(a) * (r * 0.92), y: c.y + sin(a) * (r * 0.92)))
        }
        cg.strokePath()
    }

    @objc private func handleTap() {
        // gleam sweep
        let gleam = CALayer()
        gleam.frame = bounds
        gleam.backgroundColor = UIColor.white.withAlphaComponent(0.0).cgColor
        layer.addSublayer(gleam)
        UIView.animate(withDuration: 0.18, animations: {
            gleam.backgroundColor = UIColor.white.withAlphaComponent(0.35).cgColor
        }, completion: { _ in
            UIView.animate(withDuration: 0.2, animations: {
                gleam.backgroundColor = UIColor.white.withAlphaComponent(0.0).cgColor
            }, completion: { _ in gleam.removeFromSuperlayer() })
        })
        onTap?()
    }
    @objc private func down() {
        UIView.animate(withDuration: 0.08) { self.transform = CGAffineTransform(scaleX: 0.94, y: 0.94) }
    }
    @objc private func up() {
        UIView.animate(withDuration: 0.16) { self.transform = .identity }
    }
}

// MARK: - Scroll panel

/// A parchment-coloured rounded panel with an ink border — the "scroll" look.
final class SMJ_ScrollPanel: UIView {
    override func draw(_ rect: CGRect) {
        guard let cg = UIGraphicsGetCurrentContext() else { return }
        let r = rect.insetBy(dx: 4, dy: 4)
        let path = UIBezierPath(roundedRect: r, cornerRadius: 14)
        SMJ_AnimationFactory.cream.setFill()
        path.fill()
        cg.setStrokeColor(SMJ_AnimationFactory.ink.withAlphaComponent(0.8).cgColor)
        cg.setLineWidth(3)
        cg.addPath(path.cgPath)
        cg.strokePath()
        // rolled ends
        SMJ_AnimationFactory.vermil.setFill()
        cg.fill(CGRect(x: r.minX, y: r.minY, width: r.width, height: 8))
        cg.fill(CGRect(x: r.minX, y: r.maxY - 8, width: r.width, height: 8))
    }
}

// MARK: - Hex colour helper

extension UIColor {
    convenience init(smjHex hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                  green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                  blue: CGFloat(hex & 0xFF) / 255.0, alpha: alpha)
    }
}
