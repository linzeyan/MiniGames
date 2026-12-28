import SpriteKit

/// The route map: each act's layers from the bottom up to its boss, the
/// paths between them, and the stops the hero can walk to next.
extension PuppetsScene {
    // MARK: - Map

    func nodePoint(_ layer: Int, _ index: Int, count: Int, low: CGFloat, high: CGFloat) -> CGPoint {
        let layers = CGFloat(PuppetsRules.Tuning.layers - 1)
        let spacing = min(118, contentWidth / CGFloat(max(1, count)))
        return CGPoint(x: width / 2 + (CGFloat(index) - CGFloat(count - 1) / 2) * spacing,
                       y: low + (high - low) * CGFloat(layer) / layers)
    }

    func drawMap() {
        guard let run = ongoing else { return }
        statusBar(run)
        let actLine = String(localized: "puppets.act_line \(PuppetsText.name(run.acts[run.act].play)) \(run.act + 1)")
        let act = PuppetsStyle.label(actLine, size: 17, color: PuppetsStyle.gold)
        add(act, at: CGPoint(x: width / 2, y: top - 66))
        if run.isEndless {
            let round = PuppetsStyle.label(String(localized: "puppets.round \(run.round)"), size: 13, color: .white)
            add(round, at: CGPoint(x: width / 2, y: top - 88))
        }
        let low = bottomButtonY + 50 + 44
        let high = top - 130
        let layers = run.layers
        drawPaths(run, low: low, high: high)
        let choices = run.choices
        for (layer, row) in layers.enumerated() {
            for (index, node) in row.enumerated() {
                let point = nodePoint(layer, index, count: row.count, low: low, high: high)
                let isChoice = layer == run.layer + 1 && choices.contains(index)
                let isHere = layer == run.layer && index == run.node
                drawStop(node, at: point, choice: isChoice, here: isHere, passed: layer <= run.layer && !isHere)
                if isChoice {
                    target(CGRect(x: point.x - 34, y: point.y - 34, width: 68, height: 68), .node(index))
                }
            }
        }
        let heroPoint = run.layer < 0 ? CGPoint(x: width / 2, y: low - 44)
            : nodePoint(run.layer, run.node, count: layers[run.layer].count, low: low, high: high)
        let hero = PuppetsStyle.picture(PuppetsStyle.puppet(run.hero), fitting: CGSize(width: 44, height: 52))
        hero.position = CGPoint(x: heroPoint.x + (run.layer < 0 ? 0 : 30), y: heroPoint.y + (run.layer < 0 ? 0 : 10))
        hero.zPosition = 5
        hero.addContactShadow(width: 34, below: hero.size.height / 2 - 2, alpha: 0.4)
        add(hero)
        button(String(localized: "puppets.deck \(run.deck.count)"),
               CGRect(x: width / 2 - 80, y: bottomButtonY, width: 160, height: 46), .deck, primary: false)
    }

    /// Every path faint, the ones leading on from where the hero stands lit.
    func drawPaths(_ run: PuppetsRun, low: CGFloat, high: CGFloat) {
        let layers = run.layers
        let lines = SKShapeNode()
        let path = CGMutablePath()
        let lit = CGMutablePath()
        for (layer, row) in layers.enumerated() where layer + 1 < layers.count {
            for (index, node) in row.enumerated() {
                let from = nodePoint(layer, index, count: row.count, low: low, high: high)
                for link in node.links {
                    let to = nodePoint(layer + 1, link, count: layers[layer + 1].count, low: low, high: high)
                    let isNext = layer == run.layer && index == run.node
                    (isNext ? lit : path).move(to: from)
                    (isNext ? lit : path).addLine(to: to)
                }
            }
        }
        if run.layer < 0 {
            for index in layers[0].indices {
                lit.move(to: CGPoint(x: width / 2, y: low - 44))
                lit.addLine(to: nodePoint(0, index, count: layers[0].count, low: low, high: high))
            }
        }
        lines.path = path.copy(dashingWithPhase: 0, lengths: [2, 9])
        lines.strokeColor = PuppetsStyle.paper.withAlphaComponent(0.55)
        lines.lineWidth = 4
        lines.lineCap = .round
        add(lines)
        let litLines = SKShapeNode(path: lit.copy(dashingWithPhase: 0, lengths: [2, 10]))
        litLines.strokeColor = PuppetsStyle.gold
        litLines.lineWidth = 6
        litLines.lineCap = .round
        add(litLines)
    }

    func drawStop(_ node: PuppetsNode, at point: CGPoint, choice: Bool, here: Bool, passed: Bool) {
        let isBoss = node.kind == .boss
        let radius = isBoss ? T.bossRadius : T.nodeRadius
        let stop = SKNode()
        stop.position = point
        if choice || here {
            let ring = SKShapeNode(circleOfRadius: radius + 5)
            ring.fillColor = PuppetsStyle.gold.withAlphaComponent(0.25)
            ring.strokeColor = PuppetsStyle.gold
            ring.lineWidth = 3
            stop.addChild(ring)
        }
        let token = switch node.kind {
        case .battle, .boss: "puppets_node_fight"
        case .event: "puppets_node_event"
        case .temple: "puppets_node_temple"
        case .shop: "puppets_node_shop"
        }
        stop.addChild(PuppetsStyle.picture(token, fitting: CGSize(width: radius * 2 + 6, height: radius * 2 + 6)))
        if isBoss, let boss = node.cards?.first(where: \.isBoss) {
            let picture = PuppetsStyle.picture(PuppetsStyle.puppet(boss.id), fitting: CGSize(width: 64, height: 72))
            picture.position = CGPoint(x: 0, y: 10)
            stop.addChild(picture)
        }
        stop.alpha = passed ? 0.45 : (choice || here || isBoss ? 1 : 0.85)
        if choice, !calm {
            stop.run(.repeatForever(.sequence([.scale(to: 1.1, duration: 0.5), .scale(to: 1, duration: 0.5)])))
        }
        add(stop)
    }
}
