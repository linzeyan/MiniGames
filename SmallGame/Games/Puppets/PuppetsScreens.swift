import SpriteKit

/// Every screen is redrawn whole from the state on each change: there are a
/// few dozen nodes at most, and it keeps what's shown and what's tappable
/// from ever drifting apart.
extension PuppetsScene {
    func render() {
        stage.removeAllChildren()
        targets = []
        // A banner from the battle just won would sit over a sheet's text.
        switch phase {
        case .event, .temple, .shop, .result: effects.childNode(withName: "banner")?.removeFromParent()
        default: break
        }
        switch phase {
        case .plays: drawPlaybill()
        case .heroes: drawHeroes()
        case .cards(let hero): drawCardPick(hero)
        case .map: drawMap()
        case .battle(let battle, let node): drawBattle(battle, node: node)
        case .event(let node): drawEvent(node)
        case .temple(let node, let removing): drawTemple(node, removing: removing)
        case .shop(let node): drawShop(node)
        case .result(let end): drawResult(end)
        }
    }

    var width: CGFloat { size.width }
    var contentWidth: CGFloat { width - 2 * T.margin }

    func target(_ frame: CGRect, _ tap: Tap) {
        targets.append((frame, tap))
    }

    func add(_ node: SKNode, at point: CGPoint? = nil) {
        if let point { node.position = point }
        stage.addChild(node)
    }

    func title(_ text: String, y: CGFloat) {
        let label = PuppetsStyle.label(text, size: 28, color: PuppetsStyle.gold)
        let shadow = PuppetsStyle.label(text, size: 28, color: UIColor(white: 0, alpha: 0.7))
        shadow.position = CGPoint(x: 2, y: -2)
        shadow.zPosition = -1
        label.addChild(shadow)
        add(label, at: CGPoint(x: width / 2, y: y))
    }

    func button(_ text: String, _ rect: CGRect, _ tap: Tap, primary: Bool = true, enabled: Bool = true) {
        add(PuppetsStyle.button(text, in: rect, primary: primary, enabled: enabled))
        if enabled { target(rect.insetBy(dx: -6, dy: -8), tap) }
    }

    /// Blood, silver and fame along the top, clear of the pause button.
    func statusBar(_ run: PuppetsRun, hp: Int? = nil, silver: Int? = nil) {
        let y = top - T.pillHeight - 4
        add(PuppetsStyle.stat("heart.fill", "\(hp ?? run.hp)/\(run.maxHp)", at: CGPoint(x: 14, y: y), width: 96))
        add(PuppetsStyle.stat("circle.hexagongrid.fill", "\(silver ?? run.silver)", at: CGPoint(x: 116, y: y),
                              width: 70))
        add(PuppetsStyle.stat("star.fill", "\(run.fame)", at: CGPoint(x: 192, y: y), width: 62))
    }

    var bottomButtonY: CGFloat { bottom + 14 }

    // MARK: - Playbill

    func drawPlaybill() {
        title(String(localized: "puppets.playbill"), y: top - 34)
        var y = top - 82
        if let run = ongoing {
            let rect = CGRect(x: T.margin, y: y - 64, width: contentWidth, height: 64)
            add(PuppetsStyle.panel(rect, fill: PuppetsStyle.lacquer, edge: PuppetsStyle.gold))
            let heading = PuppetsStyle.label(String(localized: "puppets.continue"), size: 19, color: PuppetsStyle.gold)
            heading.horizontalAlignmentMode = .left
            heading.position = CGPoint(x: rect.minX + 18, y: rect.midY + 11)
            add(heading)
            let detail = PuppetsStyle.label(continueLine(run), size: 13, color: .white)
            detail.horizontalAlignmentMode = .left
            detail.position = CGPoint(x: rect.minX + 18, y: rect.midY - 13)
            PuppetsStyle.fit(detail, width: rect.width - 60)
            add(detail)
            let arrow = PuppetsStyle.symbolSprite("play.fill", size: 20, color: PuppetsStyle.gold)
            add(arrow, at: CGPoint(x: rect.maxX - 26, y: rect.midY))
            target(rect, .continueRun)
            y -= 64 + 16
        }
        let rowHeight: CGFloat = ongoing == nil ? 112 : 98
        for play in PuppetsContent.plays.map(\.id) + [PuppetsContent.endless] {
            let rect = CGRect(x: T.margin, y: y - rowHeight, width: contentWidth, height: rowHeight)
            drawPlayRow(play, in: rect)
            if isOpen(play) { target(rect, .play(play)) }
            y -= rowHeight + 12
        }
        let open = selectedPlay.map(isOpen) ?? false
        let replaces = ongoing != nil && selectedPlay != nil
        if replaces {
            let note = PuppetsStyle.label(String(localized: "puppets.replace_note"), size: 13, color: .white)
            add(note, at: CGPoint(x: width / 2, y: bottomButtonY + 66))
        }
        button(String(localized: replaces ? "puppets.restart_play" : "puppets.start_play"),
               CGRect(x: width / 2 - 100, y: bottomButtonY, width: 200, height: 50), .startPlay, enabled: open)
    }

    func continueLine(_ run: PuppetsRun) -> String {
        let play = run.isEndless ? String(localized: "puppets.round \(run.round)") : PuppetsText.name(run.play)
        return String(localized: "puppets.continue_line \(play) \(run.act + 1) \(run.hp) \(run.maxHp)")
    }

    func drawPlayRow(_ play: String, in rect: CGRect) {
        let open = isOpen(play)
        let panel = PuppetsStyle.panel(rect)
        if selectedPlay == play {
            panel.strokeColor = PuppetsStyle.gold
            panel.lineWidth = 5
        }
        panel.alpha = open ? 1 : 0.6
        add(panel)
        let hero = PuppetsContent.play(play)?.hero
        let picture = PuppetsStyle.picture(hero.map(PuppetsStyle.puppet) ?? "puppets_icon",
                                           fitting: CGSize(width: 76, height: rect.height - 12))
        add(picture, at: CGPoint(x: rect.minX + 46, y: rect.midY))
        let name = PuppetsStyle.label(PuppetsText.name(play), size: 22, color: PuppetsStyle.lacquer)
        name.horizontalAlignmentMode = .left
        name.position = CGPoint(x: rect.minX + 92, y: rect.maxY - 26)
        add(name)
        let blurb = PuppetsStyle.paragraph(PuppetsText.part(play, "blurb"),
                                           width: rect.width - 140, size: 13, color: PuppetsStyle.faded)
        blurb.horizontalAlignmentMode = .left
        blurb.position = CGPoint(x: rect.minX + 92, y: rect.maxY - 44)
        add(blurb)
        let mark: SKNode
        if !open {
            mark = PuppetsStyle.symbolSprite("lock.fill", size: 20, color: PuppetsStyle.faded)
        } else if progress.cleared.contains(play) {
            mark = PuppetsStyle.symbolSprite("checkmark.seal.fill", size: 24, color: PuppetsStyle.jade)
        } else {
            return
        }
        add(mark, at: CGPoint(x: rect.maxX - 24, y: rect.maxY - 24))
    }

    // MARK: - Hero and cards

    func drawHeroes() {
        title(String(localized: "puppets.pick_hero"), y: top - 34)
        var y = top - 82
        for hero in PuppetsContent.heroes {
            let rect = CGRect(x: T.margin, y: y - 120, width: contentWidth, height: 120)
            add(PuppetsStyle.panel(rect))
            add(PuppetsStyle.picture(PuppetsStyle.puppet(hero.id), fitting: CGSize(width: 86, height: 108)),
                at: CGPoint(x: rect.minX + 52, y: rect.midY))
            let name = PuppetsStyle.label(PuppetsText.name(hero.id), size: 22, color: PuppetsStyle.lacquer)
            name.horizontalAlignmentMode = .left
            name.position = CGPoint(x: rect.minX + 104, y: rect.maxY - 28)
            add(name)
            let blurb = PuppetsStyle.paragraph(PuppetsText.part(hero.id, "blurb"),
                                               width: rect.width - 124, size: 13, color: PuppetsStyle.faded)
            blurb.horizontalAlignmentMode = .left
            blurb.position = CGPoint(x: rect.minX + 104, y: rect.maxY - 48)
            add(blurb)
            target(rect, .hero(hero.id))
            y -= 132
        }
        button(String(localized: "puppets.back"), CGRect(x: width / 2 - 80, y: bottomButtonY, width: 160, height: 50),
               .toPlaybill, primary: false)
    }

    func drawCardPick(_ hero: String) {
        title(String(localized: "puppets.pick_cards"), y: top - 34)
        let picked = String(localized: "puppets.picked \(PuppetsText.name(hero)) \(chosenCards.count)")
        let count = PuppetsStyle.label(picked, size: 15, color: .white)
        add(count, at: CGPoint(x: width / 2, y: top - 66))
        let starters = PuppetsContent.hero(hero)?.starters ?? []
        let gap: CGFloat = 10
        let cardWidth = (contentWidth - gap) / 2
        let buttonsTop = bottomButtonY + 50 + 14
        let cardHeight = min(112, (top - 88 - buttonsTop - 3 * gap) / 4)
        for (index, card) in starters.enumerated() {
            let frame = CGRect(x: T.margin + CGFloat(index % 2) * (cardWidth + gap),
                               y: top - 88 - CGFloat(index / 2 + 1) * cardHeight - CGFloat(index / 2) * gap,
                               width: cardWidth, height: cardHeight)
            let node = PuppetsCards.skill(card, size: frame.size, showsText: true)
            node.position = CGPoint(x: frame.midX, y: frame.midY)
            if chosenCards.contains(card) {
                node.strokeColor = PuppetsStyle.gold
                node.lineWidth = 5
                let check = PuppetsStyle.symbolSprite("checkmark.circle.fill", size: 20, color: PuppetsStyle.jade)
                check.position = CGPoint(x: frame.width / 2 - 16, y: frame.height / 2 - 16)
                node.addChild(check)
            }
            if !isUnlocked(card) {
                node.alpha = 0.5
                let lock = PuppetsStyle.symbolSprite("lock.fill", size: 16, color: PuppetsStyle.ink)
                lock.position = CGPoint(x: frame.width / 2 - 16, y: frame.height / 2 - 16)
                node.addChild(lock)
                let note = PuppetsStyle.label(String(localized: "puppets.locked_card"), size: 11,
                                              color: PuppetsStyle.lacquer)
                note.position = CGPoint(x: 0, y: -frame.height / 2 + 12)
                node.addChild(note)
            } else {
                target(frame, .card(card))
            }
            add(node)
        }
        let ready = chosenCards.count == PuppetsRules.Tuning.startingCards
        button(String(localized: "puppets.back"), CGRect(x: T.margin, y: bottomButtonY, width: 130, height: 50),
               .back, primary: false)
        button(String(localized: "puppets.curtain"),
               CGRect(x: width - T.margin - 190, y: bottomButtonY, width: 190, height: 50), .startRun, enabled: ready)
    }
}
