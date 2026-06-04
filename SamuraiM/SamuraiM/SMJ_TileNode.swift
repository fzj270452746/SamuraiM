//
//  SMJ_TileNode.swift
//  Samurai Mahjong
//
//  A single 3D mahjong tile: a rounded SCNBox with PBR materials. The face
//  uses a procedurally generated ivory texture; the other five sides use a
//  flat ivory edge colour. Includes touch feedback (lift + scale) and a
//  golden discard highlight.
//

import UIKit
import SceneKit

class SMJ_TileNode: SCNNode {

    /// Tile dimensions (metres-ish scene units) — spec §3.1.
    static let tileWidth: CGFloat = 0.045
    static let tileHeight: CGFloat = 0.030
    static let tileLength: CGFloat = 0.060
    static let cornerRadius: CGFloat = 0.004

    private(set) var tile: SMJ_Tile
    private var basePosition: SCNVector3 = SCNVector3Zero
    private var isLifted = false

    init(tile: SMJ_Tile, faceUp: Bool = true) {
        self.tile = tile
        super.init()
        buildGeometry(faceUp: faceUp)
        castsShadow = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - Geometry

    private func buildGeometry(faceUp: Bool) {
        let box = SCNBox(width: SMJ_TileNode.tileWidth,
                         height: SMJ_TileNode.tileHeight,
                         length: SMJ_TileNode.tileLength,
                         chamferRadius: SMJ_TileNode.cornerRadius)

        let edge = edgeMaterial()
        let face = faceMaterial(for: tile)
        let back = backMaterial()

        // SCNBox material order: front(+z) right(+x) back(-z) left(-x) top(+y) bottom(-y)
        // We want the face glyph on the TOP (+y) so tiles lie flat and read from above.
        if faceUp {
            box.materials = [edge, edge, edge, edge, face, back]
        } else {
            box.materials = [edge, edge, edge, edge, back, face]
        }
        geometry = box
    }

    private func edgeMaterial() -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = SMJ_TextureGenerator.edgeColor()
        m.metalness.contents = 0.30
        m.roughness.contents = 0.40
        m.ambientOcclusion.contents = UIColor(white: 0.5, alpha: 1.0)
        return m
    }

    private func faceMaterial(for tile: SMJ_Tile) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = SMJ_TextureGenerator.faceImage(for: tile)
        // Ivory/paper is a dielectric — the old 0.30 metalness made the face
        // dingy and washed the glyph contrast out. Keep it non-metallic.
        m.metalness.contents = 0.0
        m.roughness.contents = 0.5
        // The tiles lie at a steep angle to a top-down camera; without
        // anisotropic filtering the glyph gets blurred by isotropic mipmaps.
        m.diffuse.mipFilter = .linear
        m.diffuse.minificationFilter = .linear
        m.diffuse.magnificationFilter = .linear
        m.diffuse.maxAnisotropy = 16
        m.diffuse.wrapS = .clamp
        m.diffuse.wrapT = .clamp
        return m
    }

    private func backMaterial() -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = SMJ_TextureGenerator.backImage()
        m.metalness.contents = 0.30
        m.roughness.contents = 0.45
        return m
    }

    // MARK: - Interaction

    func rememberBasePosition() { basePosition = position }

    /// Finger-down feedback: scale 1.03 + lift 0.002, with haptic.
    func applyTouchDown(haptics: Bool) {
        guard !isLifted else { return }
        isLifted = true
        if haptics {
            let gen = UIImpactFeedbackGenerator(style: .medium)
            gen.impactOccurred()
        }
        let group = SCNAction.group([
            .scale(to: 1.03, duration: 0.08),
            .moveBy(x: 0, y: 0.002, z: 0, duration: 0.08)
        ])
        runAction(group)
    }

    /// Spring back on release (0.2s).
    func applyTouchUp() {
        guard isLifted else { return }
        isLifted = false
        let back = SCNAction.group([
            .scale(to: 1.0, duration: 0.2),
            .move(to: basePosition, duration: 0.2)
        ])
        back.timingMode = .easeOut
        runAction(back)
    }

    /// Golden glow used when this tile is about to be discarded.
    func applyDiscardHighlight() {
        geometry?.firstMaterial?.emission.contents = UIColor(red: 0.95, green: 0.78, blue: 0.30, alpha: 1)
        let pulse = SCNAction.sequence([
            .customAction(duration: 0.25) { node, t in
                let g = node.geometry
                let v = CGFloat(0.6 * (1 - t/0.25))
                for mat in g?.materials ?? [] { mat.emission.intensity = v }
            }
        ])
        runAction(pulse)
    }

    func clearHighlight() {
        for mat in geometry?.materials ?? [] {
            mat.emission.contents = UIColor.black
            mat.emission.intensity = 0
        }
    }
}
