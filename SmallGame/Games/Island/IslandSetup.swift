import SpriteKit
import UIKit

/// The table set up before a game, on one paper sheet: how many people (one
/// or two on this phone) and computers, each person's character, the map.
/// Locked characters and maps show the cycles still to clear. Every
/// target is at least 44 pt.
final class IslandSetupSheet: SKNode {
    enum Action {
        case changed
        case start
    }

    private(set) var setup: IslandSave.Setup
    private let cycle: Int
    /// The room given, sized for two people; the paper fits the people
    /// chosen, centered in it, so one person's sheet has no empty band.
    private let area: CGRect
    private var targets: [(frame: CGRect, apply: () -> Bool)] = []
    private var startFrame = CGRect.null

    private enum T {
        static let pad: CGFloat = 14
        static let gap: CGFloat = 6
        static let row: CGFloat = 50
        static let chip: CGFloat = 66
        static let mapChip: CGFloat = 48
    }

    private var sheet: CGRect {
        let height = Self.height(humans: setup.humans)
        return CGRect(x: area.minX, y: area.midY - height / 2, width: area.width, height: height)
    }

    init(sheet: CGRect, setup: IslandSave.Setup, cycle: Int) {
        area = sheet
        self.cycle = cycle
        self.setup = setup.clamped
        super.init()
        unlockOnly()
        build()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The sheet's height for one or two people, so the scene can center it.
    static func height(humans: Int) -> CGFloat {
        let character = 22 + T.chip + 26
        return 44 + 2 * (T.row + T.gap) + CGFloat(humans) * (character + T.gap) + 24 + T.mapChip + 24 + 52 + 2 * T.pad
    }

    func action(at point: CGPoint) -> Action? {
        if startFrame.insetBy(dx: -6, dy: -6).contains(point) { return .start }
        guard let target = targets.first(where: { $0.frame.contains(point) }) else { return nil }
        guard target.apply() else { return nil }
        unlockOnly()
        build()
        return .changed
    }

    /// A save from a device with more cycles cleared can name something
    /// still locked here; fall back to what's open.
    private func unlockOnly() {
        setup.characters = setup.characters.map { id in
            let character = IslandContent.Character(rawValue: id) ?? .student
            return IslandContent.isUnlocked(character, cycle: cycle) ? id : IslandContent.Character.student.rawValue
        }
        if let map = IslandContent.mapIndex(of: setup.map), IslandContent.isUnlocked(map: map, cycle: cycle) {
            return
        }
        setup.map = IslandContent.maps[0].id
    }

    // MARK: - Layout

    private func build() {
        removeAllChildren()
        targets = []
        let paper = IslandStyle.card(sheet, radius: 22)
        paper.zPosition = 18
        addChild(paper)
        var y = sheet.maxY - T.pad - 16
        addText(String(localized: "island.setup.title"), size: 21, at: CGPoint(x: sheet.midX, y: y))
        y -= 28 + T.row / 2
        addCountRow(String(localized: "island.setup.humans"), value: setup.humans, range: 1...2, y: y) { [weak self] in
            guard let self else { return }
            setup.humans = $0
            setup = setup.clamped
        }
        y -= T.row + T.gap
        addCountRow(String(localized: "island.setup.computers"), value: setup.computers,
                    range: 1...(IslandRules.maxPlayers - setup.humans), y: y) { [weak self] in
            self?.setup.computers = $0
        }
        y -= T.row / 2 + T.gap
        for person in 0..<setup.humans {
            y = addCharacters(for: person, top: y)
        }
        y = addMaps(top: y)
        startFrame = CGRect(x: sheet.midX - 110, y: sheet.minY + T.pad, width: 220, height: 52)
        addChild(IslandStyle.versus.button(String(localized: "common.start"), in: startFrame, isPrimary: true))
    }

    private func addText(_ text: String, size: CGFloat, at point: CGPoint, color: UIColor = IslandStyle.ink,
                         left: Bool = false) {
        let label = IslandStyle.label(text, size: size, color: color)
        label.horizontalAlignmentMode = left ? .left : .center
        label.position = point
        label.zPosition = 21
        addChild(label)
    }

    /// "People  [1] [2]": one chip per choice, the chosen one in the accent.
    private func addCountRow(_ title: String, value: Int, range: ClosedRange<Int>, y: CGFloat,
                             set: @escaping (Int) -> Void) {
        addText(title, size: 17, at: CGPoint(x: sheet.minX + T.pad + 4, y: y), left: true)
        let count = CGFloat(range.count)
        let width: CGFloat = min(44, (sheet.width - 96 - T.pad - (count - 1) * 4) / count)
        var x = sheet.maxX - T.pad - count * width - (count - 1) * 4
        for number in range {
            let frame = CGRect(x: x, y: y - 22, width: width, height: 44)
            let chip = SKShapeNode(rect: frame, cornerRadius: 10)
            let isChosen = number == value
            chip.fillColor = isChosen ? IslandStyle.accent : .white
            chip.strokeColor = IslandStyle.ink.withAlphaComponent(isChosen ? 0 : 0.2)
            chip.zPosition = 20
            addChild(chip)
            addText("\(number)", size: 18, at: CGPoint(x: frame.midX, y: frame.midY),
                    color: isChosen ? .white : IslandStyle.ink)
            targets.append((frame.insetBy(dx: -2, dy: -4), {
                guard number != value else { return false }
                set(number)
                return true
            }))
            x += width + 4
        }
    }

    /// One person's six characters: the painted piece and the name, the
    /// chosen one framed, a locked one dimmed with the cycles it needs; the
    /// chosen one's perk spelled out under the row.
    private func addCharacters(for person: Int, top: CGFloat) -> CGFloat {
        var y = top - 11
        let title = setup.humans == 1 ? String(localized: "island.setup.character")
            : String(localized: "island.setup.character_of \(person + 1)")
        addText(title, size: 15, at: CGPoint(x: sheet.minX + T.pad + 4, y: y), left: true)
        y -= 11 + T.gap
        let cast = IslandContent.Character.allCases
        let width = (sheet.width - 2 * T.pad - CGFloat(cast.count - 1) * T.gap) / CGFloat(cast.count)
        let chosen = IslandContent.Character(rawValue: setup.characters[person]) ?? .student
        for (index, character) in cast.enumerated() {
            let frame = CGRect(x: sheet.minX + T.pad + CGFloat(index) * (width + T.gap), y: y - T.chip,
                               width: width, height: T.chip)
            let isOpen = IslandContent.isUnlocked(character, cycle: cycle)
            addChip(frame, chosen: character == chosen, open: isOpen)
            let piece = IslandToken(seat: person, character: character, radius: 15)
            piece.position = CGPoint(x: frame.midX, y: frame.maxY - 25)
            piece.alpha = isOpen ? 1 : 0.35
            piece.zPosition = 21
            addChild(piece)
            let caption = isOpen ? IslandStyle.name(of: character)
                : String(localized: "island.locked \(character.unlockCycle)")
            let label = IslandStyle.label(caption, size: 11,
                                          color: isOpen ? IslandStyle.ink : IslandStyle.ink.withAlphaComponent(0.5))
            label.position = CGPoint(x: frame.midX, y: frame.minY + 11)
            label.zPosition = 21
            IslandStyle.fit(label, width: frame.width - 4)
            addChild(label)
            if isOpen {
                targets.append((frame, { [weak self] in
                    guard let self, character != chosen else { return false }
                    setup.characters[person] = character.rawValue
                    return true
                }))
            }
        }
        y -= T.chip + 13
        let skill = IslandStyle.label(IslandStyle.name(of: chosen) + "：" + IslandStyle.skill(of: chosen), size: 12,
                                      color: IslandStyle.ink.withAlphaComponent(0.7))
        skill.position = CGPoint(x: sheet.midX, y: y)
        skill.zPosition = 21
        IslandStyle.fit(skill, width: sheet.width - 2 * T.pad)
        addChild(skill)
        return y - 13 - T.gap
    }

    private func addMaps(top: CGFloat) -> CGFloat {
        var y = top - 11
        addText(String(localized: "island.setup.map"), size: 15, at: CGPoint(x: sheet.minX + T.pad + 4, y: y),
                left: true)
        y -= 11 + T.gap
        let count = IslandContent.maps.count
        let width = (sheet.width - 2 * T.pad - CGFloat(count - 1) * T.gap) / CGFloat(count)
        for map in 0..<count {
            let frame = CGRect(x: sheet.minX + T.pad + CGFloat(map) * (width + T.gap), y: y - T.mapChip,
                               width: width, height: T.mapChip)
            let isOpen = IslandContent.isUnlocked(map: map, cycle: cycle)
            let id = IslandContent.maps[map].id
            addChip(frame, chosen: id == setup.map, open: isOpen)
            let name = IslandStyle.label(IslandStyle.name(ofMap: map), size: 14,
                                         color: isOpen ? IslandStyle.ink : IslandStyle.ink.withAlphaComponent(0.4))
            name.position = CGPoint(x: frame.midX, y: frame.midY + (isOpen ? 0 : 7))
            name.zPosition = 21
            IslandStyle.fit(name, width: frame.width - 6)
            addChild(name)
            if isOpen {
                targets.append((frame, { [weak self] in
                    guard let self, id != setup.map else { return false }
                    setup.map = id
                    return true
                }))
            } else {
                let lock = IslandStyle.label(String(localized: "island.locked \(IslandContent.maps[map].unlockCycle)"),
                                             size: 10, color: IslandStyle.ink.withAlphaComponent(0.5))
                lock.position = CGPoint(x: frame.midX, y: frame.midY - 10)
                lock.zPosition = 21
                IslandStyle.fit(lock, width: frame.width - 4)
                addChild(lock)
            }
        }
        return y - T.mapChip - T.gap
    }

    private func addChip(_ frame: CGRect, chosen: Bool, open: Bool) {
        let chip = SKShapeNode(rect: frame, cornerRadius: 12)
        chip.fillColor = open ? .white : UIColor(white: 0.93, alpha: 1)
        chip.strokeColor = chosen ? IslandStyle.accent : IslandStyle.ink.withAlphaComponent(0.18)
        chip.lineWidth = chosen ? 3 : 1
        chip.zPosition = 20
        addChild(chip)
    }
}
