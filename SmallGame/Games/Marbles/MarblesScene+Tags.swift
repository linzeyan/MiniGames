import SpriteKit

/// The price tags for the lines, the flat/stacked pair under the triangle
/// one, and switching between lines.
extension MarblesScene {
    static func title(of line: Rules.Line) -> String {
        switch line {
        case .flat: String(localized: "marbles.mode.flat")
        case .pyramid: String(localized: "marbles.mode.pyramid")
        case .triangle: String(localized: "marbles.mode.triangle")
        case .triangleStack: String(localized: "marbles.mode.triangle_stack")
        }
    }

    func drawLineTags() {
        let texts = Rules.Line.tabs.map(Self.title)
        let widths = texts.map { MarblesStyle.textWidth($0, fontSize: T.tagFont) }
        let room = size.width - T.pauseClear - T.tagX - CGFloat(texts.count) * 2 * T.tagPad
            - CGFloat(texts.count - 1) * T.tagGap
        let scale = min(1, room / widths.reduce(0, +))
        var x = T.tagX
        for (index, (tag, shown)) in zip(lineTags, Rules.Line.tabs).enumerated() {
            let width = max(44, widths[index] * scale + 2 * T.tagPad)
            tag.removeAllChildren()
            tag.addChild(MarblesStyle.tag(texts[index], width: width, height: 36, fontSize: T.tagFont * scale,
                                          active: shown == line.tab))
            tag.position = CGPoint(x: x + width / 2, y: size.height - T.hudY)
            x += width + T.tagGap
        }
        drawStackTags(under: lineTags.last?.position.x ?? size.width / 2)
    }

    /// Flat and stacked, under the triangle tag, only on the square grid.
    private func drawStackTags(under middle: CGFloat) {
        let texts = [String(localized: "marbles.mode.flat"), String(localized: "marbles.mode.stack")]
        let fontSize: CGFloat = 14
        let width = max(56, texts.map { MarblesStyle.textWidth($0, fontSize: fontSize) }.max() ?? 0) + 2 * T.tagPad
        let right = size.width - 16
        let left = min(middle - width - T.tagGap / 2, right - 2 * width - T.tagGap)
        for (index, (tag, shown)) in zip(stackTags, stackLines).enumerated() {
            tag.removeAllChildren()
            tag.isHidden = !showsStackTags
            guard showsStackTags else { continue }
            tag.addChild(MarblesStyle.tag(texts[index], width: width, height: T.stackTagHeight, fontSize: fontSize,
                                          active: shown == line))
            tag.position = CGPoint(x: left + width / 2 + CGFloat(index) * (width + T.tagGap),
                                   y: size.height - T.hudY - T.stackTagDrop)
        }
    }

    func switchLine(to next: Rules.Line) {
        guard next != line, !isClearing else { return }
        endDrag()
        line = next
        if next.tab == .triangle { triangleLine = next }
        save.mode = next.rawValue
        SaveStore().save(save, for: .marbles)
        if sessions[next] == nil {
            sessions[next] = Rules.Session(level: Rules.level(LevelStore().log(for: levelLine).current,
                                                              line: next, lattice: lattice))
        }
        AudioManager.shared.play("sfx_marbles_turn")
        layOut()
    }
}
