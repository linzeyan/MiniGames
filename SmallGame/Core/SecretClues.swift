import SpriteKit

/// Where a picture hides its game's arrows, in fractions of the whole picture
/// (y from the top), so they stay on the same painted thing whatever the
/// screen crops.
struct SecretClue {
    let secret: Secret
    let at: CGPoint
    let color: UIColor
    /// One arrow's side as a fraction of the picture's height.
    var size: CGFloat = 0.014
    var alpha: CGFloat = 0.5
    /// One under the other instead of side by side.
    var isStacked = false

    init(_ secret: Secret, _ x: CGFloat, _ y: CGFloat, _ color: UIColor, size: CGFloat = 0.014,
         alpha: CGFloat = 0.5, isStacked: Bool = false) {
        self.secret = secret
        at = CGPoint(x: x, y: y)
        self.color = color
        self.size = size
        self.alpha = alpha
        self.isStacked = isStacked
    }

    /// The arrows on `picture` (a backdrop's file, or a thing a scene draws),
    /// placed for the whole of it filling `rect`; nil when it hides none.
    static func arrows(on picture: String, in rect: CGRect) -> SKSpriteNode? {
        guard let clue = all[picture] else { return nil }
        let node = clue.sprite(side: clue.size * rect.height)
        node.position = CGPoint(x: rect.minX + clue.at.x * rect.width, y: rect.maxY - clue.at.y * rect.height)
        return node
    }

    /// How much room the arrows take for arrows `side` across.
    func room(side: CGFloat) -> CGSize {
        let long = side * (CGFloat(Secret.length - 1) * 1.5 + 1.6), short = side * 1.6
        return isStacked ? CGSize(width: short, height: long) : CGSize(width: long, height: short)
    }

    private func sprite(side: CGFloat) -> SKSpriteNode {
        let room = room(side: side)
        var ink = color, strength = alpha
        #if DEBUG
        // Debug/automation hook: `-secret.reveal YES` paints them to be seen in a screenshot.
        if UserDefaults.standard.bool(forKey: "secret.reveal") { (ink, strength) = (.magenta, 1) }
        #endif
        let image = UIGraphicsImageRenderer(size: room).image { context in
            for (index, flick) in secret.flicks.enumerated() {
                let along = (CGFloat(index) - CGFloat(Secret.length - 1) / 2) * side * 1.5
                let wobble = CGFloat((index * 7 + secret.rawValue.count * 3) % 10) / 9
                let across = (wobble - 0.5) * side * 0.24
                let center = isStacked ? CGPoint(x: room.width / 2 + across, y: room.height / 2 + along)
                                       : CGPoint(x: room.width / 2 + along, y: room.height / 2 + across)
                let box = CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
                context.cgContext.addPath(flick.arrow(in: box, wobble: wobble))
            }
            context.cgContext.setStrokeColor(ink.cgColor)
            context.cgContext.setLineWidth(max(1.3, side * 0.14))
            context.cgContext.setLineCap(.round)
            context.cgContext.setLineJoin(.round)
            context.cgContext.strokePath()
        }
        let node = SKSpriteNode(texture: SKTexture(image: image), size: room)
        node.name = "clue." + secret.rawValue
        node.alpha = strength
        return node
    }
}

extension SecretClue {
    private static let chalk = UIColor(white: 1, alpha: 1)
    private static let carved = UIColor(red: 0.24, green: 0.13, blue: 0.08, alpha: 1)
    private static let pencil = UIColor(red: 0.27, green: 0.25, blue: 0.3, alpha: 1)
    private static let gold = UIColor(red: 1, green: 0.82, blue: 0.42, alpha: 1)

    private static let crayon = UIColor(red: 0.86, green: 0.34, blue: 0.3, alpha: 1)

    /// By backdrop file, or by the name a scene gives something it draws itself.
    static let all: [String: SecretClue] = [
        // Each of these games has a secret of its own.
        "bg_tower.jpg": SecretClue(.moonShoes, 0.5, 0.62, chalk, size: 0.016, alpha: 0.34),
        "bg_shaft.jpg": SecretClue(.parasol, 0.115, 0.47, chalk, size: 0.0135, alpha: 0.4),
        "bg_fishing_water.jpg": SecretClue(.giantFish, 0.5, 0.8, carved, size: 0.02, alpha: 0.42),
        "bg_snowball.jpg": SecretClue(.bigSnowballs, 0.5, 0.4, pencil, alpha: 0.4),
        "bg_defense.jpg": SecretClue(.doublePay, 0.5, 0.225, carved, alpha: 0.36),
        "bg_swarm.jpg": SecretClue(.fullBag, 0.5, 0.82, chalk, alpha: 0.42),
        "bg_raid.jpg": SecretClue(.toughPlane, 0.48, 0.23, carved, size: 0.018, alpha: 0.42),
        "bg_train.jpg": SecretClue(.ghostTrain, 0.5, 0.62, carved, size: 0.0125, alpha: 0.4),
        "bg_sweets.jpg": SecretClue(.endlessSweets, 0.5, 0.85, carved, alpha: 0.6),
        "crate": SecretClue(.bouncyFruit, 0.5, 0.055, carved, size: 0.021, alpha: 0.42),
        "bg_dash.jpg": SecretClue(.waitingTruck, 0.48, 0.725, chalk, size: 0.028, alpha: 0.6),
        "bg_rooftop.jpg": SecretClue(.springLegs, 0.5, 0.2, pencil, alpha: 0.34),
        "bg_alley.jpg": SecretClue(.unseenCat, 0.3, 0.885, chalk, size: 0.012),
        "bg_flood_1f.jpg": SecretClue(.pump, 0.5, 0.88, carved, alpha: 0.55),
        "bg_flood_2f.jpg": SecretClue(.pump, 0.5, 0.88, chalk, alpha: 0.36),
        "bg_flood_roof.jpg": SecretClue(.pump, 0.5, 0.88, chalk, alpha: 0.4),

        // The rest hide one that works in every game.
        "bg_boxes.jpg": SecretClue(.handheld, 0.5, 0.775, pencil),
        "bg_lab.jpg": SecretClue(.handheld, 0.5, 0.345, chalk, alpha: 0.6),
        "clearing": SecretClue(.handheld, 0.5, 0.8, carved, size: 0.042, alpha: 0.42),
        "bg_pet.jpg": SecretClue(.handheld, 0.68, 0.42, crayon, alpha: 0.6),
        "bg_paddy_plain.jpg": SecretClue(.handheld, 0.5, 0.31, chalk, alpha: 0.6),
        "bg_paddy_river.jpg": SecretClue(.handheld, 0.84, 0.418, chalk, alpha: 0.7),
        "bg_paddy_terrace.jpg": SecretClue(.handheld, 0.5, 0.715, chalk, alpha: 0.6),
        "bg_marbles.jpg": SecretClue(.handheld, 0.5, 0.575, carved, alpha: 0.6),
        "bg_machine.jpg": SecretClue(.handheld, 0.13, 0.897, carved, size: 0.012),

        "bg_words.jpg": SecretClue(.mirror, 0.7, 0.155, carved),
        "clipboard": SecretClue(.mirror, 0.8, 0.5, carved, size: 0.4),
        "bg_beetles.jpg": SecretClue(.mirror, 0.47, 0.38, carved, size: 0.017, alpha: 0.6),
        "bg_puppets.jpg": SecretClue(.mirror, 0.5, 0.53, gold, size: 0.013, alpha: 0.55),
        "bg_rails.jpg": SecretClue(.mirror, 0.25, 0.622, UIColor(red: 0.62, green: 0.36, blue: 0.36, alpha: 1)),
        "bg_prism.jpg": SecretClue(.mirror, 0.075, 0.83, chalk, size: 0.013, alpha: 0.42, isStacked: true),
        "bg_quest_classroom.jpg": SecretClue(.mirror, 0.66, 0.35, chalk, size: 0.0125, alpha: 0.6),
        "bg_quest_science.jpg": SecretClue(.mirror, 0.5, 0.345, chalk, size: 0.0125, alpha: 0.6),
        "bg_quest_corridor.jpg": SecretClue(.mirror, 0.5, 0.62, carved),
        "bg_quest_library.jpg": SecretClue(.mirror, 0.5, 0.62, carved),
        "bg_quest_music.jpg": SecretClue(.mirror, 0.5, 0.62, carved),
        "bg_quest_playground.jpg": SecretClue(.mirror, 0.5, 0.585, chalk),
        "bg_quest_rooftop.jpg": SecretClue(.mirror, 0.5, 0.62, chalk),
        "bg_quest_stage.jpg": SecretClue(.mirror, 0.5, 0.62, carved),

        "bg_idioms.jpg": SecretClue(.upsideDown, 0.7, 0.155, gold, alpha: 0.45),
        "bg_envelopes.jpg": SecretClue(.upsideDown, 0.5, 0.285, gold, alpha: 0.5),
        "bg_gomoku.jpg": SecretClue(.upsideDown, 0.52, 0.765, pencil),
        "bg_island.jpg": SecretClue(.upsideDown, 0.42, 0.815, carved, alpha: 0.42),
        "bg_gallery.jpg": SecretClue(.upsideDown, 0.5, 0.75, carved, size: 0.013, alpha: 0.6, isStacked: true),
        "bg_magnets.jpg": SecretClue(.upsideDown, 0.6, 0.108, chalk, size: 0.012, alpha: 0.6),
        "bg_pipes.jpg": SecretClue(.upsideDown, 0.5, 0.845, chalk, alpha: 0.6)
    ]
}
