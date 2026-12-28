import SpriteKit

/// Placing defenders and what each one does on its turn.
extension DefenseScene {
    func place(_ kind: DefenseRules.Defender, at cell: DefenseRules.Cell) {
        let defender = DefenseStyle.makeDefender(kind, cell: cellSize)
        defender.cell = cell
        defender.position = center(of: cell)
        defender.nextAction = switch kind {
        case .piggyBank: elapsed + DefenseRules.piggyInterval / 2
        case .slingshot: elapsed
        case .schoolbag: .infinity
        case .firecracker: elapsed + DefenseRules.firecrackerFuse
        }
        addChild(defender)
        defenders[cell] = defender
        Haptics.impact(.medium)
        AudioManager.shared.play("sfx_land")
    }

    func remove(_ defender: DefenderNode) {
        board.clear(defender.cell)
        defenders[defender.cell] = nil
        defender.run(.sequence([.fadeOut(withDuration: 0.15), .removeFromParent()]))
    }

    func runDefenders() {
        for defender in defenders.values where elapsed >= defender.nextAction {
            switch defender.kind {
            case .piggyBank:
                defender.nextAction = elapsed + DefenseRules.piggyInterval
                earn(DefenseRules.piggyIncome, at: defender.position)
            case .slingshot:
                // Hold fire until a bug is on screen in the lane ahead.
                guard bugs.contains(where: { $0.hp > 0 && $0.lane == defender.cell.lane
                                        && $0.position.y > defender.position.y && $0.position.y < size.height })
                else { continue }
                defender.nextAction = elapsed + DefenseRules.slingshotInterval
                shoot(from: defender)
            case .firecracker:
                explode(defender)
            case .schoolbag:
                break
            }
        }
    }

    private func shoot(from slingshot: DefenderNode) {
        let marble = DefenseStyle.makeMarble(lane: slingshot.cell.lane)
        marble.position = CGPoint(x: slingshot.position.x, y: slingshot.position.y + cellSize * 0.3)
        addChild(marble)
        marbles.append(marble)
        slingshot.run(.sequence([.scaleY(to: 0.85, duration: 0.06), .scaleY(to: 1, duration: 0.1)]))
    }

    func moveMarbles(dt: TimeInterval) {
        for marble in marbles {
            marble.position.y += T.marbleSpeed * cellSize * dt
            if let bug = bugs.first(where: { $0.hp > 0 && $0.lane == marble.lane
                                        && abs($0.position.y - marble.position.y) < cellSize * T.hitReach }) {
                marble.removeFromParent()
                hurt(bug, by: 1)
            } else if marble.position.y > size.height {
                marble.removeFromParent()
            }
        }
        marbles.removeAll { $0.parent == nil }
    }

    private func explode(_ firecracker: DefenderNode) {
        remove(firecracker)
        addChild(DefenseStyle.blast(at: firecracker.position, radius: cellSize * 1.5))
        Haptics.impact(.heavy)
        AudioManager.shared.play("sfx_hurt")
        for bug in bugs where bug.hp > 0 {
            let rows = Double((bug.position.y - firecracker.position.y) / cellSize)
            if DefenseRules.isInBlast(laneOffset: bug.lane - firecracker.cell.lane, rowOffset: rows) {
                hurt(bug, by: DefenseRules.firecrackerDamage)
            }
        }
    }
}
