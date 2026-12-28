import SpriteKit

/// The upgrade panel's buttons, and the two cards that hold the fight: the
/// beetle book and the question before emerging.
extension BeetlesScene {
    func perform(_ action: BeetlesPanel.Action) {
        let bought: Bool
        switch action {
        case let .level(line):
            bought = game.levelUp(line)
        case let .evolve(line):
            bought = game.evolve(line)
            if bought { evolved(line) }
        case let .favor(line):
            bought = game.favor(line)
        case .hatch:
            bought = game.upgradeHatch()
        case .emerge:
            bought = game.save.sapOnEmerging > 0
            if bought { askToEmerge() }
        case .dex:
            bought = true
            showDex()
        case .fold:
            bought = true
            panel?.toggle()
            panelResized()
        }
        guard bought else {
            Haptics.notify(.warning)
            return
        }
        switch action {
        case .level, .favor, .hatch: AudioManager.shared.play("sfx_coin", volume: 0.5)
        default: break
        }
        Haptics.impact(.light)
        refresh()
        persist()
    }

    func evolved(_ line: BeetlesRules.Line) {
        AudioManager.shared.play("sfx_evolve")
        Haptics.notify(.success)
        let species = BeetlesRules.species(line, tier: game.save.line(line).tier)
        announce(String(localized: "beetles.evolved \(BeetlesStyle.name(species: species))"), color: BeetlesStyle.gold)
    }

    func emerged() {
        AudioManager.shared.play("sfx_evolve")
        Haptics.notify(.success)
        announce(String(localized: "beetles.emerged \(game.save.sap)"), color: BeetlesStyle.gold)
        handle([], now: 0)
        persist()
    }

    // MARK: - Cards

    private func card(height: CGFloat) -> (layer: SKNode, card: SKShapeNode) {
        let layer = SKNode()
        layer.zPosition = 50
        let dim = SKSpriteNode(color: UIColor(white: 0, alpha: 0.55), size: size)
        dim.position = CGPoint(x: size.width / 2, y: size.height / 2)
        layer.addChild(dim)
        let width = size.width - 32
        let card = SKShapeNode(rect: CGRect(x: -width / 2, y: -height / 2, width: width, height: height),
                               cornerRadius: 20)
        card.fillColor = BeetlesStyle.plate
        card.strokeColor = Chrome.ink
        card.lineWidth = Chrome.outline
        card.position = CGPoint(x: size.width / 2, y: size.height / 2)
        layer.addChild(card)
        return (layer, card)
    }

    /// Every species as a sprite, a black shape until it has hatched once.
    func showDex() {
        let lines = BeetlesRules.Line.allCases
        let cell = (size.width - 56) / CGFloat(BeetlesRules.tiers)
        let (layer, card) = card(height: cell * CGFloat(lines.count) + 96)
        let title = BeetlesStyle.label(20)
        title.text = String(localized: "beetles.dex") + "  \(game.save.dex.count)/\(BeetlesRules.allSpecies.count)"
        title.position = CGPoint(x: 0, y: card.frame.height / 2 - 30)
        card.addChild(title)
        for (row, line) in lines.enumerated() {
            for tier in 1...BeetlesRules.tiers {
                let species = BeetlesRules.species(line, tier: tier)
                let seen = game.save.dex.contains(species)
                let center = CGPoint(x: (CGFloat(tier) - 3) * cell,
                                     y: card.frame.height / 2 - 66 - cell * (CGFloat(row) + 0.5))
                let sprite = SKSpriteNode(texture: BeetlesStyle.texture(species: species),
                                          size: CGSize(width: cell * 0.72, height: cell * 0.72))
                sprite.position = CGPoint(x: center.x, y: center.y + 8)
                sprite.color = .black
                sprite.colorBlendFactor = seen ? 0 : 1
                sprite.alpha = seen ? 1 : 0.45
                card.addChild(sprite)
                let name = BeetlesStyle.label(10)
                name.text = seen ? BeetlesStyle.name(species: species) : "？？？"
                name.position = CGPoint(x: center.x, y: center.y - cell * 0.38)
                card.addChild(name)
            }
        }
        let close = BeetlesStyle.label(13, color: UIColor(white: 1, alpha: 0.7))
        close.text = String(localized: "beetles.tap_close")
        close.position = CGPoint(x: 0, y: -card.frame.height / 2 + 18)
        card.addChild(close)
        layer.name = "dex"
        present(layer)
    }

    private func askToEmerge() {
        let (layer, card) = card(height: 230)
        let title = BeetlesStyle.label(22)
        title.text = String(localized: "beetles.emerge")
        title.position = CGPoint(x: 0, y: 80)
        card.addChild(title)
        let gain = game.save.sapOnEmerging
        let body = BeetlesStyle.label(15)
        body.text = String(localized: "beetles.emerge.body \(gain) \((game.save.sap + gain) * 10)")
        body.numberOfLines = 0
        body.preferredMaxLayoutWidth = size.width - 80
        body.position = CGPoint(x: 0, y: 20)
        card.addChild(body)
        for (index, key) in ["beetles.emerge.yes", "beetles.emerge.no"].enumerated() {
            let button = SKShapeNode(rectOf: CGSize(width: 130, height: 44), cornerRadius: 14)
            button.fillColor = index == 0 ? UIColor(red: 0.42, green: 0.62, blue: 0.24, alpha: 1)
                : UIColor(white: 0, alpha: 0.35)
            button.strokeColor = index == 0 ? BeetlesStyle.gold : UIColor(white: 1, alpha: 0.3)
            button.position = CGPoint(x: index == 0 ? 75 : -75, y: -70)
            button.name = index == 0 ? "yes" : "no"
            let label = BeetlesStyle.label(16)
            label.text = String(localized: String.LocalizationValue(key))
            button.addChild(label)
            card.addChild(button)
        }
        layer.name = "emerge"
        present(layer)
    }

    private func present(_ layer: SKNode) {
        overlay?.removeFromParent()
        layer.alpha = 0
        layer.run(.fadeIn(withDuration: 0.15))
        addChild(layer)
        overlay = layer
    }

    func overlayTapped(at point: CGPoint) {
        guard let overlay else { return }
        if overlay.name == "emerge" {
            let hit = overlay.nodes(at: point).first { $0.name == "yes" || $0.name == "no" }
            guard let hit else { return }
            if hit.name == "yes", game.emerge() {
                emerged()
            }
        }
        overlay.removeFromParent()
        self.overlay = nil
        refresh()
    }
}
