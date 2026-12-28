import SpriteKit

/// The paper sheets between battles: an event's choice, the temple, the
/// shop, and the curtain call.
extension PuppetsScene {
    // MARK: - Event, temple, shop, result

    /// A sheet of paper with a title and a body; returns where the body ends.
    @discardableResult
    func sheet(title: String, body: String, top sheetTop: CGFloat, height: CGFloat) -> CGFloat {
        let rect = CGRect(x: T.margin - 4, y: sheetTop - height, width: contentWidth + 8, height: height)
        add(PuppetsStyle.panel(rect))
        let heading = PuppetsStyle.label(title, size: 22, color: PuppetsStyle.lacquer)
        add(heading, at: CGPoint(x: rect.midX, y: rect.maxY - 30))
        let text = PuppetsStyle.paragraph(body, width: rect.width - 40, size: 16)
        text.horizontalAlignmentMode = .center
        add(text, at: CGPoint(x: rect.midX, y: rect.maxY - 56))
        return rect.maxY - 56 - text.frame.height
    }

    /// One answer on the sheet: what it says, then what it does — or, out
    /// of reach, what it would take.
    func choiceRow(_ text: String, detail: String, rect: CGRect, tap: Tap, enabled: Bool) {
        let row = PuppetsStyle.panel(rect, fill: enabled ? PuppetsStyle.lacquer : UIColor(white: 0.35, alpha: 1),
                                     edge: PuppetsStyle.gold, radius: 12)
        add(row)
        let label = PuppetsStyle.label(text, size: 17,
                                       color: enabled ? PuppetsStyle.gold : UIColor(white: 0.85, alpha: 1))
        label.position = CGPoint(x: rect.midX, y: rect.midY + 11)
        PuppetsStyle.fit(label, width: rect.width - 24)
        add(label)
        let note = PuppetsStyle.label(detail, size: 13, color: .white)
        note.position = CGPoint(x: rect.midX, y: rect.midY - 13)
        PuppetsStyle.fit(note, width: rect.width - 24)
        add(note)
        if enabled { target(rect, tap) }
    }

    /// A short text leaves the middle of a sheet bare: the hero stands
    /// there, as if on stage for the scene.
    func standHero(_ hero: String, between upper: CGFloat, and lower: CGFloat) {
        let room = upper - lower
        guard room > 90 else { return }
        let picture = PuppetsStyle.picture(PuppetsStyle.puppet(hero),
                                           fitting: CGSize(width: 160, height: min(180, room - 30)))
        add(picture, at: CGPoint(x: width / 2, y: lower + room / 2))
    }

    func drawEvent(_ node: Int) {
        guard let run = ongoing, let id = run.node(node).event, let event = PuppetsContent.event(id) else { return }
        statusBar(run)
        let end = sheet(title: PuppetsText.part(id, "title"), body: PuppetsText.part(id, "body"),
                        top: top - 60, height: top - 60 - (bottom + 40))
        let rowHeight: CGFloat = 70
        let first = min(end - 30, bottom + 60 + CGFloat(event.options.count) * (rowHeight + 14))
        standHero(run.hero, between: end, and: first - 14)
        for (index, option) in event.options.enumerated() {
            let y = first - CGFloat(index + 1) * (rowHeight + 14)
            let enabled = run.canChoose(option)
            let detail: String
            if enabled {
                detail = PuppetsText.describe(option)
            } else if run.fame < option.fameNeeded {
                detail = String(localized: "puppets.needs_fame \(option.fameNeeded)")
            } else {
                detail = String(localized: "puppets.needs_silver")
            }
            choiceRow(PuppetsText.part(id, index == 0 ? "a" : "b"), detail: detail,
                      rect: CGRect(x: T.margin + 12, y: y, width: contentWidth - 24, height: rowHeight),
                      tap: .option(index), enabled: enabled)
        }
    }

    func drawTemple(_ node: Int, removing: Bool) {
        guard let run = ongoing else { return }
        statusBar(run)
        let height = top - 60 - (bottom + 40)
        if removing {
            let end = sheet(title: String(localized: "puppets.temple.remove_title"),
                            body: String(localized: "puppets.temple.remove_body"), top: top - 60, height: height)
            // Rows close up for a big deck so the last card stays on the sheet.
            let step = min(52, (end - 20 - (bottom + 50)) / CGFloat(max(1, run.deck.count)))
            for (index, card) in run.deck.enumerated() {
                guard let skill = PuppetsContent.skill(card) else { continue }
                let rect = CGRect(x: T.margin + 12, y: end - 20 - CGFloat(index + 1) * step,
                                  width: contentWidth - 24, height: step - 6)
                choiceRow(PuppetsText.name(card), detail: PuppetsText.describe(skill), rect: rect, tap: .remove(index),
                          enabled: true)
            }
            return
        }
        let end = sheet(title: String(localized: "puppets.temple.title"),
                        body: String(localized: "puppets.temple.body"), top: top - 60, height: height)
        choiceRow(String(localized: "puppets.temple.pray"),
                  detail: String(localized: "puppets.stat.hp") + " " + PuppetsText.signed(run.prayerHeal),
                  rect: CGRect(x: T.margin + 12, y: end - 110, width: contentWidth - 24, height: 70), tap: .pray,
                  enabled: true)
        choiceRow(String(localized: "puppets.temple.vow"),
                  detail: run.canRemoveCard ? String(localized: "puppets.temple.vow_detail")
                      : String(localized: "puppets.temple.vow_too_few"),
                  rect: CGRect(x: T.margin + 12, y: end - 194, width: contentWidth - 24, height: 70), tap: .removing,
                  enabled: run.canRemoveCard)
        standShrine(run.hero, between: end - 194 - 10, and: bottom + 50)
    }

    /// The earth god's shrine on the temple sheet, the hero beside it.
    func standShrine(_ hero: String, between upper: CGFloat, and lower: CGFloat) {
        let room = upper - lower
        guard room > 90 else { return }
        let tall = min(220, room - 24)
        let shrine = PuppetsStyle.picture("puppets_shrine", fitting: CGSize(width: tall, height: tall))
        add(shrine, at: CGPoint(x: width / 2 - 40, y: lower + room / 2))
        let puppet = PuppetsStyle.picture(PuppetsStyle.puppet(hero), fitting: CGSize(width: 110, height: tall * 0.7))
        add(puppet, at: CGPoint(x: width / 2 + tall / 2 + 10, y: lower + room / 2 - tall * 0.15))
    }

    func drawShop(_ node: Int) {
        guard let run = ongoing else { return }
        statusBar(run)
        let shop = run.node(node)
        let end = sheet(title: String(localized: "puppets.shop.title"), body: String(localized: "puppets.shop.body"),
                        top: top - 60, height: top - 60 - (bottom + 40))
        var y = end - 24
        for (index, card) in (shop.offers ?? []).enumerated() {
            guard let skill = PuppetsContent.skill(card) else { continue }
            let rect = CGRect(x: T.margin + 12, y: y - 96, width: contentWidth - 24, height: 96)
            let face = PuppetsCards.skill(card, size: CGSize(width: rect.width - 100, height: 90), showsText: true)
            face.position = CGPoint(x: rect.minX + (rect.width - 100) / 2, y: rect.midY)
            add(face)
            button("\(skill.price) " + String(localized: "puppets.taels"),
                   CGRect(x: rect.maxX - 88, y: rect.midY - 22, width: 88, height: 44), .buy(index),
                   enabled: run.silver >= skill.price)
            y -= 104
        }
        let potions = shop.potions ?? 0
        let rect = CGRect(x: T.margin + 12, y: y - 56, width: contentWidth - 24, height: 56)
        let potionText = String(localized: "puppets.shop.potion \(PuppetsRules.Tuning.potionHeal) \(potions)")
        let potion = PuppetsStyle.label(potionText, size: 15)
        potion.horizontalAlignmentMode = .left
        potion.position = CGPoint(x: rect.minX + 4, y: rect.midY)
        PuppetsStyle.fit(potion, width: rect.width - 100)
        add(potion)
        button("\(PuppetsRules.Tuning.potionPrice) " + String(localized: "puppets.taels"),
               CGRect(x: rect.maxX - 88, y: rect.midY - 22, width: 88, height: 44), .potion,
               enabled: potions > 0 && run.canBuyPotion)
        button(String(localized: "puppets.shop.leave"),
               CGRect(x: width / 2 - 90, y: bottom + 56, width: 180, height: 48), .leave)
    }

    func drawResult(_ end: RunEnd) {
        let height: CGFloat = 400
        let body: String
        if end.won {
            body = String(localized: "puppets.result.won \(PuppetsText.name(end.play)) \(end.fame)")
        } else if end.play == PuppetsContent.endless {
            body = String(localized: "puppets.result.endless \(end.round) \(end.fame)")
        } else {
            body = String(localized: "puppets.result.lost \(PuppetsText.name(end.play)) \(end.fame)")
        }
        let heading = end.won ? String(localized: "puppets.result.won_title")
            : String(localized: "puppets.result.lost_title")
        let bottomOfText = sheet(title: heading, body: body, top: size.height / 2 + height / 2, height: height)
        let pose = PuppetsStyle.puppet(end.hero) + (end.won ? "_win" : "_hit")
        add(PuppetsStyle.picture(pose, fitting: CGSize(width: 120, height: 120)),
            at: CGPoint(x: width / 2, y: bottomOfText - 80))
        if let card = end.unlocked {
            let unlocked = String(localized: "puppets.result.unlocked \(PuppetsText.name(card))")
            let note = PuppetsStyle.label(unlocked, size: 15, color: PuppetsStyle.jade)
            PuppetsStyle.fit(note, width: contentWidth - 20)
            add(note, at: CGPoint(x: width / 2, y: bottomOfText - 156))
        }
        button(String(localized: "puppets.to_playbill"),
               CGRect(x: width / 2 - 100, y: size.height / 2 - height / 2 + 20, width: 200, height: 50), .toPlaybill)
    }
}
