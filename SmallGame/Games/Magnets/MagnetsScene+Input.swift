import SpriteKit

/// Touch: hold on the paper to grow a magnet, drag one to move it, tap one
/// to take it back up; the three buttons under the desk.
extension MagnetsScene {
    private func hits(_ button: SKNode, _ point: CGPoint) -> Bool {
        if button === launchButton {
            return abs(point.x - button.position.x) <= T.launchSize.width / 2 + 6
                && abs(point.y - button.position.y) <= T.launchSize.height / 2 + 8
        }
        return hypot(point.x - button.position.x, point.y - button.position.y) < T.buttonReach
    }

    private func press(_ button: SKNode, down: Bool) {
        button.removeAction(forKey: "press")
        let scale = SKAction.scale(to: down ? 0.96 : 1, duration: down ? 0.08 : 0.12)
        scale.timingMode = .easeOut
        button.run(scale, withKey: "press")
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, phase != .clearing, grab == nil, let table, let point = touches.first?.location(in: self),
              !isUnderPauseButton(point) else { return }
        if let button = [launchButton, clearButton, hintButton].first(where: { hits($0, point) }) {
            grab = .button(button)
            press(button, down: true)
            Haptics.impact(.light)
            return
        }
        guard phase == .placing else { return }
        let world = table.world(convert(point, to: table))
        guard table.contains(world: world) else { return }
        if let index = session.magnet(at: world, reach: Double(T.magnetReach / table.scale)) {
            grab = .magnet(index, from: point)
            return
        }
        if let refusal = session.refusal(at: world) {
            refuse(refusal, at: world)
            return
        }
        grab = .hold(world)
        holdPower = MagnetsRules.minPower
        table.showHold(at: world, power: holdPower)
        AudioManager.shared.play("sfx_magnets_grow", volume: 0.7)
        Haptics.impact(.light)
        drawBar()
    }

    private func refuse(_ refusal: MagnetsRules.Session.Refusal, at world: MagnetsRules.Vec) {
        let key: String.LocalizationValue = switch refusal {
        case .limit: "magnets.refuse.limit"
        case .power: "magnets.refuse.power"
        case .book: "magnets.refuse.book"
        case .room: "magnets.refuse.room"
        }
        table?.showHold(at: world, power: 0, refused: true)
        run(.sequence([.wait(forDuration: 0.35), .run { [weak self] in
            guard let self, grab == nil else { return }
            table?.showHold(at: nil, power: 0)
        }]))
        note(String(localized: key), duration: 1.4)
        Haptics.notify(.warning)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard case .magnet(let index, let start) = grab, let table,
              let point = touches.first?.location(in: self) else { return }
        if !dragging {
            guard hypot(point.x - start.x, point.y - start.y) > T.dragStart else { return }
            dragging = true
            if table.magnetNodes.indices.contains(index) { table.magnetNodes[index].alpha = 0.3 }
            Haptics.impact(.light)
        }
        let target = dragTarget(point)
        table.showHold(at: target, power: session.magnets[index].power,
                       refused: !session.canMove(index, to: target))
    }

    /// A dragged magnet rides above the fingertip, where it can be seen.
    private func dragTarget(_ point: CGPoint) -> MagnetsRules.Vec {
        guard let table else { return .zero }
        return table.world(convert(CGPoint(x: point.x, y: point.y + T.lift), to: table))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        defer {
            grab = nil
            dragging = false
        }
        guard let grab, let table else { return }
        let point = touches.first?.location(in: self) ?? .zero
        switch grab {
        case .button(let button):
            press(button, down: false)
            guard hits(button, point) else { return }
            if button === launchButton {
                if phase == .rolling { stopRoll() } else { launch() }
            } else if button === clearButton {
                clearMagnets()
            } else {
                showHint()
            }
        case .hold(let world):
            table.showHold(at: nil, power: 0)
            self.grab = nil
            place(at: world, power: holdPower)
        case .magnet(let index, _):
            table.showHold(at: nil, power: 0)
            if !dragging {
                remove(index)
            } else if session.move(index, to: dragTarget(point)) {
                AudioManager.shared.play("sfx_magnets_place", volume: 0.6)
                Haptics.impact(.light)
                refresh()
            } else {
                Haptics.notify(.warning)
                refresh()
            }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if case .button(let button) = grab { press(button, down: false) }
        grab = nil
        dragging = false
        table?.showHold(at: nil, power: 0)
        refresh()
    }
}

/// The demo: a bare launch first (to leave a trail), the hint, then each
/// answer magnet held down until it's grown, then the real launch.
extension MagnetsScene {
    enum DemoStep {
        case launch
        case hint
        case place(Int)
    }

    func demoPlan() -> [DemoStep] {
        [.launch, .hint] + session.level.answer.indices.map { DemoStep.place($0) } + [.launch]
    }

    func demoUpdate(_ now: TimeInterval) {
        guard phase == .placing else {
            nextDemo = now + 1.6
            return
        }
        if case .hold(let world) = grab {
            guard let target = demoTarget, holdPower >= target - 1e-9 || session.capacity(at: world) <= holdPower
            else { return }
            table?.showHold(at: nil, power: 0)
            grab = nil
            place(at: world, power: min(holdPower, target))
            demoTarget = nil
            nextDemo = now + 0.6
            return
        }
        guard grab == nil, now >= nextDemo else { return }
        if demo.isEmpty {
            session.clear()
            refresh()
            demo = Array(demoPlan().dropFirst(2))
        }
        let step = demo.removeFirst()
        switch step {
        case .launch:
            launch()
        case .hint:
            showHint()
            nextDemo = now + 1.2
        case .place(let index):
            let magnet = session.level.answer[index]
            grab = .hold(magnet.position)
            holdPower = MagnetsRules.minPower
            demoTarget = magnet.power
            table?.showHold(at: magnet.position, power: holdPower)
        }
    }
}
