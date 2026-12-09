import SpriteKit

extension PaddyScene {
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, let point = touches.first?.location(in: self), !isUnderPauseButton(point) else { return }
        if let picker {
            if let card = picker.card(at: point) {
                if card.open { start(map: card.map) } else { Haptics.notify(.warning) }
            }
            return
        }
        guard let game, !game.isOver, !ringTapped(at: point) else { return }
        if let action = controls?.action(at: point) {
            controls?.press(action)
            switch action {
            case .callWave: callWave()
            case .toggleSpeed:
                controls?.setFast(!(controls?.isFast ?? false))
                Haptics.impact(.light)
            }
            return
        }
        if let slot = field?.slot(at: point) {
            openRing(on: slot)
        }
    }

    /// A tap while the ring is up: a token acts; anywhere else closes the
    /// ring, and a tap on its own plot does nothing more. True when used up.
    private func ringTapped(at point: CGPoint) -> Bool {
        guard let ring else { return false }
        if let token = ring.token(at: point) {
            if token.enabled { perform(token.action, on: ring.slot) } else { Haptics.notify(.warning) }
            return true
        }
        closeRing()
        return field?.slot(at: point) == ring.slot
    }

    func openRing(on slot: Int?) {
        guard let slot, let game, let field else { return }
        closeRing()
        let plot = field.plotCenter(slot)
        let floor = controls?.top ?? 0
        let ceiling = size.height - max(insets.top, 12) - PaddyHUD.height
        let bounds = CGRect(x: 0, y: floor, width: size.width, height: ceiling - floor)
        let ring = if let tower = game.towers[slot] {
            PaddyRingNode(slot: slot, at: plot, tower: tower, upgradeCost: game.upgradeCost(at: slot),
                          coins: game.coins, cell: field.cell, bounds: bounds)
        } else {
            PaddyRingNode(slot: slot, at: plot, coins: game.coins, bounds: bounds)
        }
        ring.zPosition = 50
        addChild(ring)
        self.ring = ring
        Haptics.impact(.light)
    }

    func closeRing() {
        guard let ring else { return }
        self.ring = nil
        ring.run(.sequence([.fadeOut(withDuration: 0.1), .removeFromParent()]))
    }

    private func perform(_ action: PaddyRingNode.Action, on slot: Int) {
        guard var game else { return }
        switch action {
        case let .build(kind):
            guard game.build(kind, at: slot) else { return Haptics.notify(.warning) }
            AudioManager.shared.play("sfx_build")
            Haptics.impact(.medium)
        case .upgrade:
            guard game.upgrade(at: slot) else { return Haptics.notify(.warning) }
            AudioManager.shared.play("sfx_evolve", volume: 0.6)
            Haptics.impact(.medium)
        case .sell:
            guard let refund = game.sell(at: slot) else { return }
            AudioManager.shared.play("sfx_cash")
            Haptics.impact(.light)
            if let field {
                addChild(PaddyStyle.floating("+\(refund)", at: field.plotCenter(slot)))
            }
        }
        self.game = game
        field?.sync(game)
        closeRing()
        refresh()
    }

    private func callWave() {
        guard var game, game.countdown != nil else { return Haptics.notify(.warning) }
        let bonus = game.callWave()
        self.game = game
        Haptics.impact(.medium)
        if bonus > 0, let controls {
            addChild(PaddyStyle.floating("+\(bonus)", at: CGPoint(x: size.width / 2 - 40, y: controls.top + 8)))
        }
        handle(game.events, now: 0)
        refresh()
    }

    private func start(map id: String) {
        guard let map = PaddyRules.map(id: id) else { return }
        picker?.removeFromParent()
        picker = nil
        game = PaddyRules.Game(map: map)
        Haptics.impact(.medium)
        persist()
        layOut()
    }

    func showPicker() {
        closeRing()
        picker?.removeFromParent()
        let picker = PaddyMapPicker(size: size, save: save)
        addChild(picker)
        self.picker = picker
    }
}
