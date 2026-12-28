import SpriteKit

/// The aim guide, the HUD, and which finger walks and which one throws.
extension SnowballScene {
    func updateAimGuide() {
        guard let aimPoint else {
            for dot in aimDots { dot.alpha = 0 }
            return
        }
        let velocity = SnowballRules.playerLaunchVelocity(fromX: player.position.x,
                                                          fromY: player.position.y,
                                                          toX: aimPoint.x, toY: aimPoint.y)
        for (index, dot) in aimDots.enumerated() {
            let t = Double(index + 1) * 0.09
            let point = SnowballRules.position(startX: player.position.x, startY: player.position.y,
                                               vx: velocity.dx, vy: velocity.dy, t: t)
            dot.position = CGPoint(x: point.x, y: point.y)
            dot.alpha = 0.85 - Double(index) * 0.06
        }
    }

    func updateHUD() {
        for (index, icon) in hearts.1.enumerated() {
            icon.texture = Chrome.icon(index < hp ? .heart : .heartEmpty, size: 22)
        }
        levelPlate.text = "\(level)"
        scorePlate.text = "\(defeated)"
        scorePlate.position.x = levelPlate.position.x + levelPlate.size.width + 8
    }

    /// Each finger takes the role of the half it landed on, or the other role
    /// if that one is busy — so a second finger is never dead, and enemies on
    /// the movement side can still be targeted.
    func claim(_ touch: UITouch, at location: CGPoint) {
        let prefersMove = location.x < size.width / 2
        if prefersMove, moveTouch == nil { return beginMove(touch, at: location) }
        if !prefersMove, aimTouch == nil { return beginAim(touch, at: location) }
        if moveTouch == nil {
            beginMove(touch, at: location)
        } else if aimTouch == nil {
            beginAim(touch, at: location)
        }
    }

    func beginMove(_ touch: UITouch, at location: CGPoint) {
        moveTouch = touch
        steering = RelativeSteering(anchorX: location.x,
                                    isDigital: SettingsStore().usesDigitalControl)
        moveDirection = 0
    }

    func beginAim(_ touch: UITouch, at location: CGPoint) {
        aimTouch = touch
        aimPoint = location
    }

    func release(_ touch: UITouch, throwing: Bool) {
        if touch === moveTouch {
            // A finger that never left the dead zone was not walking anywhere,
            // so read it as a one-handed throw: standing still and tapping a
            // target should shoot rather than do nothing.
            let wasTap = steering?.hasSteered == false
            let location = touch.location(in: self)
            moveTouch = nil
            steering = nil
            moveDirection = 0
            if throwing, wasTap { throwBall(at: location) }
        } else if touch === aimTouch {
            if throwing, let aimPoint { throwBall(at: aimPoint) }
            aimTouch = nil
            aimPoint = nil
        }
    }

    func throwBall(at target: CGPoint) {
        guard !gameEnded, lastUpdate - lastThrow > T.throwCooldown else { return }
        lastThrow = lastUpdate
        let velocity = SnowballRules.playerLaunchVelocity(fromX: player.position.x,
                                                          fromY: player.position.y,
                                                          toX: target.x, toY: target.y)
        let distance = hypot(target.x - player.position.x, target.y - player.position.y)
        pose(player, SnowballStyle.playerThrow, back: SnowballStyle.player)
        spawnBall(at: player.position,
                  velocity: CGVector(dx: velocity.dx, dy: velocity.dy),
                  hostile: false,
                  ground: (player.position.y - T.playerSize.height * 0.47, target.y - T.enemySize.height * 0.47),
                  flight: SnowballRules.playerFlightTime(distance: Double(distance)))
        Haptics.impact(.light)
        AudioManager.shared.play("sfx_throw")
    }
}
