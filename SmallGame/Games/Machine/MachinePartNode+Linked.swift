import SpriteKit
import UIKit

extension MachinePartNode {
    var partnerOffset: (x: Double, y: Double) {
        guard let partner = piece.partner else { return (0, 0) }
        return (Double(partner.x - piece.cell.x), Double(partner.y - piece.cell.y))
    }

    func drawGate() {
        let flip = piece.pose == 1
        func gx(_ x: Double) -> Double { flip ? 2 - x : x }
        let (ox, oy) = partnerOffset
        let wire = CGMutablePath()
        wire.move(to: pt(ox + 0.5, oy + 0.62))
        wire.addLine(to: pt(gx(1.52), 1.0))
        let dashed = wire.copy(dashingWithPhase: 0, lengths: [5, 5])
        let link = Style.shape(dashed, stroke: Style.color(0xC77C48, alpha: 0.85), width: 2)
        link.zPosition = -1
        addChild(link)
        addChild(MachineArt.bar("machine_girder", from: pt(gx(0.04), 0.44), to: pt(gx(1.96), 0.24),
                                thickness: cell * 0.16, ends: 0.08))
        addChild(MachineArt.bar("machine_girder", from: pt(gx(0.04), 0.44), to: pt(gx(0.04), 0.95),
                                thickness: cell * 0.13, ends: 0.15))
        let gateBar = SKNode()
        gateBar.position = pt(gx(1.52), 0.98)
        gateBar.zPosition = 1
        art("machine_gate", -0.1, -0.72, 0.2, 0.72, on: gateBar)
        addChild(gateBar)
        bar = gateBar
        drawButtonCup(at: (ox, oy))
    }

    private func drawButtonCup(at offset: (x: Double, y: Double)) {
        let (ox, oy) = offset
        for (from, to) in [((0.12, 0.6), (0.12, 0.08)), ((0.12, 0.08), (0.88, 0.08)), ((0.88, 0.08), (0.88, 0.6))] {
            addChild(MachineArt.bar("machine_girder", from: pt(ox + from.0, oy + from.1), to: pt(ox + to.0, oy + to.1),
                                    thickness: cell * 0.12, ends: 0.15))
        }
        let press = SKNode()
        press.position = pt(ox + 0.5, oy + 0.12)
        press.zPosition = 1
        art("machine_button", -0.3, 0, 0.6, 0.3, on: press)
        addChild(press)
        button = press
    }

    func drawTube() {
        let (ox, oy) = partnerOffset
        let hose = CGMutablePath()
        hose.move(to: pt(0.5, 0.12))
        hose.addQuadCurve(to: pt(ox + 0.5, oy + 0.5), control: pt(0.5 + ox * 0.15, min(0.12, oy + 0.5) - 0.8))
        let rim = Style.shape(hose, stroke: Chrome.ink, width: cell * 0.2)
        rim.zPosition = -1
        addChild(rim)
        let glassHose = Style.shape(hose, stroke: Style.color(0xCFEAF2), width: cell * 0.13)
        glassHose.zPosition = -1
        addChild(glassHose)
        art("machine_tube", 0.2, 0.04, 0.6, 0.9)
        let dir = Rules.tubeExit(piece.pose)
        let nozzle = SKNode()
        nozzle.position = pt(ox + 0.5, oy + 0.5)
        nozzle.zRotation = CGFloat(dir.rawValue) * .pi / 2 + .pi
        art("machine_tube", -0.22, -0.12, 0.44, 0.56, on: nozzle)
        let arrow = MachineArt.chevron(width: 0.22 * cell, color: Style.yellow)
        arrow.zRotation = .pi
        arrow.position = CGPoint(x: 0, y: 0.04 * cell)
        arrow.zPosition = 2
        nozzle.addChild(arrow)
        addChild(nozzle)
        bolts([pt(0.22, 0.45), pt(ox + 0.5, oy + 0.85)])
    }

    func drawBeaker() {
        art("machine_beaker", -0.04, 0, 1.08, 0.98)
        let fluid = Style.box(CGRect(x: 0, y: 0, width: 0.74 * cell, height: 0.24 * cell), radius: 3,
                              fill: Style.water.withAlphaComponent(0.85))
        fluid.position = pt(0.13, 0.1)
        fluid.zPosition = 1
        addChild(fluid)
        liquid = fluid
    }
}
