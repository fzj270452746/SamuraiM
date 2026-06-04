//
//  SMJ_TextureGenerator.swift
//  Samurai Mahjong
//
//  Fully procedural tile-face textures (no external image assets — spec §6).
//  Renders 1024×1024 ivory faces with a subtle paper grain, a dark border
//  with corner cloud-motifs, the tile glyph, suit pips (circles for pin,
//  bamboo for sou), red-dora tinting, and faint wear scratches.
//
//  A tiny per-run jitter shifts glyph position by ±1px so the binary's
//  rendered output differs between launches (anti-4.3 binary fingerprinting).
//

import UIKit
import SceneKit

enum SMJ_TextureGenerator {

    /// Cache so we don't re-render identical faces every frame.
    private static var cache: [String: UIImage] = [:]
    private static let lock = NSLock()

    /// A small launch-time jitter seed (±1px glyph offset).
    private static let jitter: CGFloat = CGFloat(Int.random(in: -1...1))

    // MARK: - Public

    /// Face texture for a tile kind. Cached by suit+rank+red.
    static func faceImage(for tile: SMJ_Tile) -> UIImage {
        let key = "face-\(tile.suit.rawValue)-\(tile.rank)-\(tile.isRedDora ? 1 : 0)"

        lock.lock()
        if let cached = cache[key] { lock.unlock(); return cached }
        lock.unlock()

        // Render OUTSIDE the lock so a background prewarm rendering one face
        // never blocks the main thread asking for another. A rare duplicate
        // render is harmless (rendering is pure); the last writer wins.
        let start = CFAbsoluteTimeGetCurrent()
        let img = renderFace(tile)
        let ms = (CFAbsoluteTimeGetCurrent() - start) * 1000
        // local-only perf sample
        DispatchQueue.main.async { SMJ_Store.shared.dispatch(.recordTextureTime(ms)) }

        lock.lock()
        cache[key] = img
        lock.unlock()
        return img
    }

    /// Pre-render every distinct tile face (and the back) on a background queue
    /// so the first frame of the game board doesn't synchronously generate ~13
    /// 1024×1024 textures on the main thread (the old cause of a long stall when
    /// entering a match). Safe to call repeatedly — cached faces are skipped.
    static func prewarmAll() {
        DispatchQueue.global(qos: .userInitiated).async {
            _ = backImage()
            for suit in [SMJ_Suit.man, .pin, .sou] {
                for rank in 1...9 {
                    _ = faceImage(for: SMJ_Tile(id: -1, suit: suit, rank: rank))
                    if rank == 5 {
                        _ = faceImage(for: SMJ_Tile(id: -1, suit: suit, rank: 5, isRedDora: true))
                    }
                }
            }
            for honor in SMJ_Honor.allCases {
                _ = faceImage(for: SMJ_Tile(id: -1, suit: .honor, rank: honor.rawValue))
            }
        }
    }

    /// The ivory side/edge material colour (shared, cheap).
    static func edgeColor() -> UIColor {
        UIColor(red: 0.93, green: 0.90, blue: 0.82, alpha: 1.0)
    }

    /// Back-of-tile texture (family-crest motif). Cached.
    static func backImage() -> UIImage {
        let key = "back"
        lock.lock()
        if let cached = cache[key] { lock.unlock(); return cached }
        lock.unlock()

        let img = renderBack()

        lock.lock()
        cache[key] = img
        lock.unlock()
        return img
    }

    // MARK: - Rendering

    private static func renderFace(_ tile: SMJ_Tile) -> UIImage {
        let size = CGSize(width: 1024, height: 1024)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(origin: .zero, size: size)

            drawIvoryBackground(cg, rect: rect, redDora: tile.isRedDora)
            drawPaperGrain(cg, rect: rect)
            drawBorder(cg, rect: rect)
            drawCornerClouds(cg, rect: rect)

            switch tile.suit {
            case .man:
                drawManFace(cg, rect: rect, tile: tile)
            case .pin:
                drawPinFace(cg, rect: rect, tile: tile)
            case .sou:
                drawSouFace(cg, rect: rect, tile: tile)
            case .honor:
                drawHonorFace(cg, rect: rect, tile: tile)
            }

            drawWearScratches(cg, rect: rect)
        }
    }

    private static func drawIvoryBackground(_ cg: CGContext, rect: CGRect, redDora: Bool) {
        let colors: [CGColor]
        if redDora {
            colors = [UIColor(red: 1.0, green: 0.93, blue: 0.93, alpha: 1).cgColor,
                      UIColor(red: 0.99, green: 0.86, blue: 0.86, alpha: 1).cgColor]
        } else {
            colors = [UIColor(red: 0.99, green: 0.97, blue: 0.91, alpha: 1).cgColor,
                      UIColor(red: 0.95, green: 0.91, blue: 0.81, alpha: 1).cgColor]
        }
        let space = CGColorSpaceCreateDeviceRGB()
        if let grad = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: [0, 1]) {
            cg.drawLinearGradient(grad, start: CGPoint(x: 0, y: 0),
                                  end: CGPoint(x: rect.width, y: rect.height), options: [])
        }
    }

    private static func drawPaperGrain(_ cg: CGContext, rect: CGRect) {
        cg.saveGState()
        for _ in 0..<2600 {
            let x = CGFloat.random(in: 0..<rect.width)
            let y = CGFloat.random(in: 0..<rect.height)
            let a = CGFloat.random(in: 0.01...0.05)
            let dark = Bool.random()
            cg.setFillColor(UIColor(white: dark ? 0.4 : 1.0, alpha: a).cgColor)
            cg.fillEllipse(in: CGRect(x: x, y: y, width: 2.0, height: 2.0))
        }
        cg.restoreGState()
    }

    private static func drawBorder(_ cg: CGContext, rect: CGRect) {
        let inset: CGFloat = 30
        let border = rect.insetBy(dx: inset, dy: inset)
        let path = UIBezierPath(roundedRect: border, cornerRadius: 36)
        cg.setStrokeColor(UIColor(red: 0.30, green: 0.18, blue: 0.10, alpha: 1).cgColor)
        cg.setLineWidth(8)
        cg.addPath(path.cgPath)
        cg.strokePath()
    }

    private static func drawCornerClouds(_ cg: CGContext, rect: CGRect) {
        let r: CGFloat = 22
        let offsets: [CGPoint] = [
            CGPoint(x: 70, y: 70), CGPoint(x: rect.width - 70, y: 70),
            CGPoint(x: 70, y: rect.height - 70), CGPoint(x: rect.width - 70, y: rect.height - 70)
        ]
        cg.setStrokeColor(UIColor(red: 0.45, green: 0.30, blue: 0.18, alpha: 0.55).cgColor)
        cg.setLineWidth(4)
        for o in offsets {
            // a little three-bump cloud motif
            for i in 0..<3 {
                let cx = o.x + CGFloat(i - 1) * r * 0.9
                cg.addArc(center: CGPoint(x: cx, y: o.y), radius: r * 0.55,
                          startAngle: .pi, endAngle: 0, clockwise: false)
            }
            cg.strokePath()
        }
    }

    private static func glyphPoint(_ rect: CGRect, _ textSize: CGSize) -> CGPoint {
        CGPoint(x: (rect.width - textSize.width) / 2 + jitter,
                y: (rect.height - textSize.height) / 2 + jitter)
    }

    private static func font(_ size: CGFloat) -> UIFont {
        // Try a CJK-capable bold font, fall back to system bold.
        UIFont(name: "HiraginoSans-W6", size: size)
            ?? UIFont(name: "PingFangSC-Semibold", size: size)
            ?? UIFont.systemFont(ofSize: size, weight: .bold)
    }

    private static func drawCenteredGlyph(_ cg: CGContext, rect: CGRect, text: String,
                                          color: UIColor, size: CGFloat) {
        let style = NSMutableParagraphStyle(); style.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font(size), .foregroundColor: color, .paragraphStyle: style
        ]
        let s = NSAttributedString(string: text, attributes: attrs)
        let bounds = s.boundingRect(with: rect.size, options: .usesLineFragmentOrigin, context: nil)
        s.draw(at: glyphPoint(rect, bounds.size))
    }

    private static func drawManFace(_ cg: CGContext, rect: CGRect, tile: SMJ_Tile) {
        let red = UIColor(red: 0.72, green: 0.12, blue: 0.12, alpha: 1)
        // big number on top, 萬 below
        let style = NSMutableParagraphStyle(); style.alignment = .center
        let numAttrs: [NSAttributedString.Key: Any] = [.font: font(360), .foregroundColor: red, .paragraphStyle: style]
        let kanAttrs: [NSAttributedString.Key: Any] = [.font: font(300), .foregroundColor: red, .paragraphStyle: style]
        let num = NSAttributedString(string: "\(tile.rank)", attributes: numAttrs)
        let kan = NSAttributedString(string: "萬", attributes: kanAttrs)
        num.draw(in: CGRect(x: 0, y: 140 + jitter, width: rect.width, height: 420))
        kan.draw(in: CGRect(x: 0, y: 540 + jitter, width: rect.width, height: 380))
    }

    private static func drawPinFace(_ cg: CGContext, rect: CGRect, tile: SMJ_Tile) {
        // draw `rank` circles arranged in a grid; small number top-left
        let circleColor = tile.rank == 5 && tile.isRedDora
            ? UIColor(red: 0.8, green: 0.1, blue: 0.1, alpha: 1)
            : UIColor(red: 0.10, green: 0.30, blue: 0.55, alpha: 1)
        drawPips(cg, rect: rect, count: tile.rank) { center, radius in
            cg.setLineWidth(10)
            cg.setStrokeColor(circleColor.cgColor)
            cg.strokeEllipse(in: CGRect(x: center.x - radius, y: center.y - radius,
                                        width: radius * 2, height: radius * 2))
            cg.setFillColor(circleColor.withAlphaComponent(0.18).cgColor)
            cg.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius,
                                      width: radius * 2, height: radius * 2))
        }
        drawCornerNumber(cg, rect: rect, n: tile.rank, color: circleColor)
    }

    private static func drawSouFace(_ cg: CGContext, rect: CGRect, tile: SMJ_Tile) {
        let color = tile.rank == 5 && tile.isRedDora
            ? UIColor(red: 0.8, green: 0.1, blue: 0.1, alpha: 1)
            : UIColor(red: 0.10, green: 0.42, blue: 0.20, alpha: 1)
        // bamboo sticks: vertical rounded bars with a node line
        drawPips(cg, rect: rect, count: tile.rank) { center, radius in
            let w = radius * 0.7
            let h = radius * 1.9
            let bar = CGRect(x: center.x - w/2, y: center.y - h/2, width: w, height: h)
            let path = UIBezierPath(roundedRect: bar, cornerRadius: w/2)
            cg.setFillColor(color.cgColor)
            cg.addPath(path.cgPath); cg.fillPath()
            // node line
            cg.setStrokeColor(UIColor(white: 1, alpha: 0.5).cgColor)
            cg.setLineWidth(4)
            cg.move(to: CGPoint(x: center.x - w/2, y: center.y))
            cg.addLine(to: CGPoint(x: center.x + w/2, y: center.y))
            cg.strokePath()
        }
        drawCornerNumber(cg, rect: rect, n: tile.rank, color: color)
    }

    private static func drawHonorFace(_ cg: CGContext, rect: CGRect, tile: SMJ_Tile) {
        guard let h = tile.honor else { return }
        let isDragon = h.isDragon
        let color: UIColor
        switch h {
        case .red: color = UIColor(red: 0.75, green: 0.12, blue: 0.12, alpha: 1)
        case .green: color = UIColor(red: 0.12, green: 0.45, blue: 0.22, alpha: 1)
        case .white: color = UIColor(red: 0.20, green: 0.30, blue: 0.45, alpha: 1)
        default: color = UIColor(red: 0.18, green: 0.16, blue: 0.14, alpha: 1) // winds in ink
        }
        if h == .white {
            // White dragon: just a bordered empty frame motif
            let frame = rect.insetBy(dx: 230, dy: 230)
            cg.setStrokeColor(color.cgColor); cg.setLineWidth(16)
            cg.stroke(frame)
        } else {
            drawCenteredGlyph(cg, rect: rect, text: tile.faceGlyph, color: color, size: 520)
        }
        _ = isDragon
    }

    private static func drawCornerNumber(_ cg: CGContext, rect: CGRect, n: Int, color: UIColor) {
        let style = NSMutableParagraphStyle(); style.alignment = .left
        let attrs: [NSAttributedString.Key: Any] = [.font: font(120), .foregroundColor: color, .paragraphStyle: style]
        NSAttributedString(string: "\(n)", attributes: attrs).draw(at: CGPoint(x: 60, y: 50))
    }

    /// Lays out `count` pips in a pleasing grid and invokes `draw` for each.
    private static func drawPips(_ cg: CGContext, rect: CGRect, count: Int,
                                 draw: (CGPoint, CGFloat) -> Void) {
        let radius: CGFloat = count <= 3 ? 120 : (count <= 6 ? 95 : 78)
        let cx = rect.midX, cy = rect.midY
        let positions: [CGPoint]
        let gx: CGFloat = radius * 2.4
        let gy: CGFloat = radius * 2.4
        switch count {
        case 1: positions = [CGPoint(x: cx, y: cy)]
        case 2: positions = [CGPoint(x: cx, y: cy - gy/2), CGPoint(x: cx, y: cy + gy/2)]
        case 3: positions = (0..<3).map { CGPoint(x: cx - gx + CGFloat($0)*gx, y: cy - gx + CGFloat($0)*gx) }
        case 4: positions = [CGPoint(x: cx-gx/2, y: cy-gy/2), CGPoint(x: cx+gx/2, y: cy-gy/2),
                             CGPoint(x: cx-gx/2, y: cy+gy/2), CGPoint(x: cx+gx/2, y: cy+gy/2)]
        case 5: positions = [CGPoint(x: cx-gx/2, y: cy-gy/2), CGPoint(x: cx+gx/2, y: cy-gy/2),
                             CGPoint(x: cx, y: cy),
                             CGPoint(x: cx-gx/2, y: cy+gy/2), CGPoint(x: cx+gx/2, y: cy+gy/2)]
        case 6: positions = (0..<6).map { CGPoint(x: cx + (CGFloat($0%2)-0.5)*gx,
                                                  y: cy + (CGFloat($0/2)-1)*gy) }
        case 7: positions = (0..<6).map { CGPoint(x: cx + (CGFloat($0%2)-0.5)*gx,
                                                  y: cy + (CGFloat($0/2)-1)*gy*0.85 + 80) }
                + [CGPoint(x: cx, y: cy - gy*1.2)]
        case 8: positions = (0..<8).map { CGPoint(x: cx + (CGFloat($0%2)-0.5)*gx,
                                                  y: cy + (CGFloat($0/2)-1.5)*gy) }
        default: positions = (0..<9).map { CGPoint(x: cx + (CGFloat($0%3)-1)*gx,
                                                   y: cy + (CGFloat($0/3)-1)*gy) }
        }
        for p in positions { draw(p, radius) }
    }

    private static func drawWearScratches(_ cg: CGContext, rect: CGRect) {
        cg.saveGState()
        for _ in 0..<18 {
            let x = CGFloat.random(in: 80..<(rect.width-80))
            let y = CGFloat.random(in: 80..<(rect.height-80))
            let len = CGFloat.random(in: 20...90)
            let angle = CGFloat.random(in: 0..<(.pi * 2))
            let white = Bool.random()
            cg.setStrokeColor(UIColor(white: white ? 1 : 0, alpha: 0.10).cgColor)
            cg.setLineWidth(CGFloat.random(in: 0.5...1.8))
            cg.move(to: CGPoint(x: x, y: y))
            cg.addLine(to: CGPoint(x: x + cos(angle)*len, y: y + sin(angle)*len))
            cg.strokePath()
        }
        cg.restoreGState()
    }

    private static func renderBack() -> UIImage {
        let size = CGSize(width: 512, height: 512)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(origin: .zero, size: size)
            // deep indigo back
            cg.setFillColor(UIColor(red: 0.16, green: 0.20, blue: 0.42, alpha: 1).cgColor)
            cg.fill(rect)
            // family crest: a simple stylised mon (circle + cross petals)
            let c = CGPoint(x: rect.midX, y: rect.midY)
            cg.setStrokeColor(UIColor(white: 1, alpha: 0.85).cgColor)
            cg.setLineWidth(10)
            cg.strokeEllipse(in: CGRect(x: c.x-150, y: c.y-150, width: 300, height: 300))
            cg.setFillColor(UIColor(white: 1, alpha: 0.85).cgColor)
            for i in 0..<4 {
                let a = CGFloat(i) * .pi / 2
                let px = c.x + cos(a) * 80
                let py = c.y + sin(a) * 80
                cg.fillEllipse(in: CGRect(x: px-40, y: py-40, width: 80, height: 80))
            }
            cg.fillEllipse(in: CGRect(x: c.x-34, y: c.y-34, width: 68, height: 68))
        }
    }
}
