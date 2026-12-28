import SpriteKit

extension SwarmScene {
    private enum Candy {
        static let pull: CGFloat = 420
        static let cap = 120
    }

    func dropCandy(from bug: SwarmBugNode) {
        let merged = candies.count >= Candy.cap ? candies.removeFirst() : nil
        merged?.removeFromParent()
        let candy = SwarmStyle.makeCandy(xp: bug.kind.xp + (merged?.xp ?? 0), at: bug.position)
        addChild(candy)
        candies.append(candy)
    }

    func collectCandy(dt: TimeInterval) {
        for candy in candies {
            let away = hypot(player.position.x - candy.position.x, player.position.y - candy.position.y)
            if away < field.candyPickUp {
                candy.removeFromParent()
                gainXP(candy.xp)
            } else if away < field.candyMagnet {
                let step = min(away, Candy.pull * dt)
                candy.position.x += (player.position.x - candy.position.x) / away * step
                candy.position.y += (player.position.y - candy.position.y) / away * step
            }
        }
        candies.removeAll { $0.parent == nil }
    }
}
