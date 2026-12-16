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
        addChild(Style.line(pt(gx(0.04), 0.44), pt(gx(1.96), 0.24), color: Style.iron, width: cell * 0.11))
        addChild(Style.line(pt(gx(0.04), 0.44), pt(gx(0.04), 0.95), color: Style.iron, width: cell * 0.09))
        let gateBar = SKNode()
        gateBar.position = pt(gx(1.52), 0.98)
        gateBar.addChild(Style.box(CGRect(x: -0.06 * cell, y: -0.7 * cell, width: 0.12 * cell, height: 0.7 * cell),
                                   radius: 2, fill: Style.red, stroke: Style.color(0x7A2522), width: 1))
        for y in [-0.22, -0.46] {
            gateBar.addChild(Style.line(CGPoint(x: -0.05 * cell, y: y * cell), CGPoint(x: 0.05 * cell, y: y * cell),
                                        color: Style.chalk, width: 2))
        }
        addChild(gateBar)
        bar = gateBar
        addChild(Style.box(CGRect(x: (gx(1.52) - 0.12) * cell, y: 0.92 * cell, width: 0.24 * cell,
                                  height: 0.08 * cell), radius: 2, fill: Style.iron))
        bolts([pt(gx(0.04), 0.9), pt(gx(1.9), 0.25)])
        drawButtonCup(at: (ox, oy))
    }

    private func drawButtonCup(at offset: (x: Double, y: Double)) {
        let (ox, oy) = offset
        let cup = CGMutablePath()
        cup.addLines(between: [pt(ox + 0.12, oy + 0.6), pt(ox + 0.12, oy + 0.1), pt(ox + 0.88, oy + 0.1),
                               pt(ox + 0.88, oy + 0.6)])
        addChild(Style.shape(cup, stroke: Style.iron, width: cell * 0.09))
        let press = SKNode()
        press.position = pt(ox + 0.5, oy + 0.14)
        press.addChild(Style.box(CGRect(x: -0.28 * cell, y: 0, width: 0.56 * cell, height: 0.16 * cell),
                                 radius: cell * 0.06, fill: Style.red, stroke: Style.color(0x7A2522), width: 1))
        addChild(press)
        button = press
        bolts([pt(ox + 0.12, oy + 0.55), pt(ox + 0.88, oy + 0.55)])
    }

    func drawTube() {
        let (ox, oy) = partnerOffset
        let hose = CGMutablePath()
        hose.move(to: pt(0.5, 0.12))
        hose.addQuadCurve(to: pt(ox + 0.5, oy + 0.5), control: pt(0.5 + ox * 0.15, min(0.12, oy + 0.5) - 0.8))
        let glassHose = Style.shape(hose, stroke: Style.glass.withAlphaComponent(0.3), width: cell * 0.12)
        glassHose.zPosition = -1
        addChild(glassHose)
        let edgeColor = Style.color(0x8FBFCB)
        let body = CGRect(origin: pt(0.22, 0.08), size: CGSize(width: 0.56 * cell, height: 0.74 * cell))
        addChild(Style.box(body, radius: 0.28 * cell, fill: Style.glass.withAlphaComponent(0.35), stroke: edgeColor,
                           width: 2))
        addChild(Style.line(pt(0.14, 0.82), pt(0.86, 0.82), color: edgeColor, width: 3))
        let dir = Rules.tubeExit(piece.pose)
        let nozzle = SKNode()
        nozzle.position = pt(ox + 0.5, oy + 0.5)
        nozzle.zRotation = CGFloat(dir.rawValue) * .pi / 2 + .pi
        nozzle.addChild(Style.box(CGRect(x: -0.22 * cell, y: -0.1 * cell, width: 0.44 * cell, height: 0.5 * cell),
                                  radius: 0.12 * cell, fill: Style.glass.withAlphaComponent(0.45), stroke: edgeColor,
                                  width: 2))
        let arrow = CGMutablePath()
        arrow.addLines(between: [CGPoint(x: -0.1 * cell, y: 0.1 * cell), CGPoint(x: 0, y: -0.04 * cell),
                                 CGPoint(x: 0.1 * cell, y: 0.1 * cell)])
        nozzle.addChild(Style.shape(arrow, stroke: Style.desk, width: 2))
        addChild(nozzle)
        bolts([pt(0.22, 0.45), pt(ox + 0.5, oy + 0.85)])
    }

    func drawBeaker() {
        let body = CGRect(origin: pt(0.05, 0.04), size: CGSize(width: 0.9 * cell, height: 0.81 * cell))
        addChild(Style.box(body, radius: 4, fill: Style.glass.withAlphaComponent(0.25)))
        let fluid = Style.box(CGRect(x: 0, y: 0, width: 0.8 * cell, height: 0.24 * cell), radius: 3,
                              fill: Style.water.withAlphaComponent(0.8))
        fluid.position = pt(0.1, 0.07)
        addChild(fluid)
        liquid = fluid
        let walls = CGMutablePath()
        walls.addLines(between: [pt(-0.02, 0.9), pt(0.05, 0.85), pt(0.05, 0.04), pt(0.95, 0.04), pt(0.95, 0.85),
                                 pt(1.02, 0.9)])
        addChild(Style.shape(walls, stroke: Style.color(0x8FBFCB), width: max(2, cell * 0.07)))
        addChild(Style.shape(walls, stroke: UIColor(white: 1, alpha: 0.7), width: 1))
        for y in [0.3, 0.45, 0.6] {
            addChild(Style.line(pt(0.72, y), pt(0.88, y), color: Style.color(0x5E8C97), width: 1.5))
        }
    }
}
