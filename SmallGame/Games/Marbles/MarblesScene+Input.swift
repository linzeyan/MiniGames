import SpriteKit

/// Touch: buttons and tags first, then the tray, then the board. The tray
/// slides sideways under a sideways finger. On the flat tray pieces are
/// dragged up, tapped to turn and held to flip; in the pyramid a piece is
/// chosen, then a spot, then one of the ways it fits there.
extension MarblesScene {
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, !isClearing else { return }
        if isOrbiting, let pyramid {
            pyramid.board.touchesBegan(touches) { $0.location(in: pyramid) }
            return
        }
        guard grab == nil, dragging == nil, let touch = touches.first else { return }
        let point = touch.location(in: self)
        guard !isUnderPauseButton(point) else { return }
        grabStart = point
        grabTime = touch.timestamp
        didLongPress = false
        if pressButton(at: point) || pressBar(at: point) { return }
        if pressTag(at: point) { return }
        if let tray, tray.rect.contains(point) {
            tray.stopCoasting()
            lastScroll = (point.x, touch.timestamp)
            scrollSpeed = 0
            if let piece = tray.slot(at: point), session.tray.contains(piece) {
                grab = .tray(piece)
            } else {
                grab = .shelf
            }
            return
        }
        if let flatBoard {
            touchFlat(flatBoard.cell(at: touch.location(in: flatBoard)))
        } else if let pyramid, point.y > trayRect.maxY {
            isOrbiting = true
            pyramid.board.touchesBegan(touches) { $0.location(in: pyramid) }
        }
    }

    private func pressButton(at point: CGPoint) -> Bool {
        let actions: [(SKNode, () -> Void)] = [(undoButton, undo), (hintButton, showHint),
                                               (restartButton, restartLevel)]
        for (button, action) in actions
        where hypot(point.x - button.position.x, point.y - button.position.y) < T.buttonReach {
            press(button)
            action()
            return true
        }
        return false
    }

    /// The line tags, then the flat/stacked pair when it's shown.
    private func pressTag(at point: CGPoint) -> Bool {
        let tags = Array(zip(lineTags, Rules.Line.tabs.map { $0 == .triangle ? triangleLine : $0 }))
            + zip(stackTags, stackLines)
        for (tag, next) in tags
        where !tag.isHidden && tag.calculateAccumulatedFrame().insetBy(dx: -2, dy: -6).contains(point) {
            press(tag)
            switchLine(to: next)
            return true
        }
        return false
    }

    /// Pressed controls dip to 96% and spring back.
    private func press(_ node: SKNode) {
        node.run(.sequence([.scale(to: 0.96, duration: 0.06), .scale(to: 1, duration: 0.1)]))
    }

    private func pressBar(at point: CGPoint) -> Bool {
        let hit = bar.children.first { $0.calculateAccumulatedFrame().insetBy(dx: -4, dy: -6).contains(point) }
        guard let tag = hit else { return false }
        press(tag)
        if tag.name == "turn" || tag.name == "flip" {
            reshapeSelected(with: tag.name == "flip" ? flipped : turned)
            return true
        }
        guard let selected else { return true }
        switch tag.name {
        case "cancel":
            clearPreview()
        case "next":
            guard candidates.count > 1 else { return true }
            choice = (choice + 1) % candidates.count
            AudioManager.shared.play("sfx_marbles_turn")
            showChoice()
        default:
            if candidates.indices.contains(choice) { place(selected, on: candidates[choice]) }
        }
        return true
    }

    /// The bar's turn and flip act on the chosen tray piece.
    private func reshapeSelected(with change: (Rules.Shape) -> Rules.Shape) {
        guard let selected else {
            addChild(MarblesStyle.banner(String(localized: "marbles.pick"), at: CGPoint(x: size.width / 2, y: barY),
                                         duration: 1))
            return
        }
        shapes[selected] = shapes[selected].map(change)
        AudioManager.shared.play("sfx_marbles_turn")
        flatBoard?.showGhost(nil)
        refresh(animated: false)
    }

    /// A placed piece waits to see whether it's dragged, tapped or held; a
    /// fixed one shakes; an empty dimple takes the chosen tray piece.
    private func touchFlat(_ cell: Int?) {
        guard let cell else {
            selected = nil
            refresh(animated: false)
            return
        }
        guard let piece = session.owner[cell] else {
            if let selected { dropSelected(selected, on: cell) }
            return
        }
        if session.isFixed(piece) {
            flatBoard?.node(of: piece)?.run(.sequence([.moveBy(x: -4, y: 0, duration: 0.04),
                                                      .moveBy(x: 8, y: 0, duration: 0.08),
                                                      .moveBy(x: -4, y: 0, duration: 0.04)]))
        } else {
            grab = .board(piece: piece, cell: cell)
        }
    }

    /// The tap-only way to place: the chosen piece, as it lies in the tray,
    /// over the tapped dimple with whichever of its balls makes it fit.
    private func dropSelected(_ piece: Int, on cell: Int) {
        guard let shape = shapes[piece] else { return }
        for held in shape.indices {
            if let cells = Rules.cells(of: shape, holding: held, on: cell, in: session.level.board),
               session.fits(piece, on: cells) {
                place(piece, on: cells)
                return
            }
        }
        tray?.nudge(piece)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if isOrbiting, let pyramid {
            pyramid.board.touchesMoved(touches) { $0.location(in: pyramid) }
            pyramid.follow()
            return
        }
        guard let grab, let touch = touches.first else { return }
        let point = touch.location(in: self)
        if isScrolling || dragging == nil && slides(grab, to: point) {
            scrollTray(to: point, at: touch.timestamp)
            return
        }
        guard isFlat else { return }
        if dragging == nil {
            if case .shelf = grab { return }
            guard !didLongPress, hypot(point.x - grabStart.x, point.y - grabStart.y) > T.dragStart else { return }
            startDrag(grab, at: grabStart)
        }
        guard let dragging, let flatBoard else { return }
        let spots = MarblesLayout.spots(dragging.shape, diameter: flatBoard.diameter, in: lattice)
        let held = CGPoint(x: point.x, y: point.y + T.lift)
        dragging.node.position = CGPoint(x: held.x - spots[dragging.held].x, y: held.y - spots[dragging.held].y)
        let target = landing(at: held)
        flatBoard.showGhost(target == nil ? nil : dragging.piece, cells: target ?? [])
    }

    /// The dimples the dragged piece would fill with its held ball at `point`.
    private func landing(at point: CGPoint) -> [Int]? {
        guard let dragging, let flatBoard, let cell = flatBoard.cell(at: convert(point, to: flatBoard)),
              let cells = Rules.cells(of: dragging.shape, holding: dragging.held, on: cell, in: session.level.board),
              session.fits(dragging.piece, on: cells) else { return nil }
        return cells
    }

    private func startDrag(_ grab: Grab, at point: CGPoint) {
        guard let flatBoard else { return }
        let piece: Int, shape: Rules.Shape, held: Int
        switch grab {
        case .shelf:
            return
        case .tray(let slotPiece):
            guard let trayShape = shapes[slotPiece], let tray else { return }
            let spots = tray.spots(of: slotPiece, shape: trayShape)
            piece = slotPiece
            shape = trayShape
            let reach = spots.map { hypot($0.x - point.x, $0.y - point.y) }
            held = reach.indices.min { reach[$0] < reach[$1] } ?? 0
        case let .board(boardPiece, cell):
            let cells = session.placed[boardPiece] ?? []
            piece = boardPiece
            shape = cells.map { session.level.board.cells[$0] }
            held = cells.firstIndex(of: cell) ?? 0
        }
        let spots = MarblesLayout.spots(shape, diameter: flatBoard.diameter, in: lattice)
        let node = MarblesStyle.piece(piece, spots: spots, diameter: flatBoard.diameter, fixed: false)
        node.zPosition = 40
        node.alpha = 0.95
        addChild(node)
        dragging = Drag(node: node, piece: piece, shape: shape, held: held)
        selected = nil
        refresh(animated: false)
        Haptics.impact(.light)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if isOrbiting, let pyramid {
            let tap = pyramid.board.touchesEnded(touches)
            if event?.allTouches?.allSatisfy({ $0.phase == .ended || $0.phase == .cancelled }) ?? true {
                isOrbiting = false
            }
            if let tap { tapPyramid(pyramid.board.cell(at: tap)) }
            return
        }
        defer { grab = nil }
        guard let grab else { return }
        if isScrolling {
            isScrolling = false
            tray?.coast(from: scrollSpeed)
            return
        }
        if case .shelf = grab { return }
        guard let dragging else {
            if !didLongPress { tap(grab) }
            return
        }
        let point = touches.first?.location(in: self) ?? grabStart
        let target = landing(at: CGPoint(x: point.x, y: point.y + T.lift))
        endDrag()
        if let target {
            place(dragging.piece, on: target)
        } else {
            shapes[dragging.piece] = dragging.shape
            if session.placed[dragging.piece] != nil { takeBack(dragging.piece) } else { refresh(animated: false) }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if isOrbiting, let pyramid {
            pyramid.board.touchesCancelled(touches)
            isOrbiting = false
        }
        isScrolling = false
        grab = nil
        endDrag()
        refresh(animated: false)
    }

    /// A finger on the tray going more sideways than up, past the drag
    /// threshold, slides the row instead of lifting a piece.
    private func slides(_ grab: Grab, to point: CGPoint) -> Bool {
        guard let tray, tray.canScroll, !didLongPress else { return false }
        switch grab {
        case .tray, .shelf: break
        case .board: return false
        }
        let dx = point.x - grabStart.x, dy = point.y - grabStart.y
        guard hypot(dx, dy) > T.dragStart, abs(dx) > abs(dy) else { return false }
        isScrolling = true
        return true
    }

    private func scrollTray(to point: CGPoint, at time: TimeInterval) {
        guard let tray else { return }
        let dx = point.x - lastScroll.x
        tray.scroll(by: dx)
        let elapsed = time - lastScroll.time
        if elapsed > 0 { scrollSpeed = dx / CGFloat(elapsed) }
        lastScroll = (point.x, time)
    }

    func endDrag() {
        dragging?.node.removeFromParent()
        dragging = nil
        flatBoard?.showGhost(nil)
    }

    /// Flat: a tray piece is chosen, then turned by each further tap; a
    /// placed piece turns where it lies. Pyramid: a tray piece is chosen.
    private func tap(_ grab: Grab) {
        switch grab {
        case .shelf:
            return
        case .tray(let piece):
            if isFlat, selected == piece {
                shapes[piece] = shapes[piece].map(turned)
                AudioManager.shared.play("sfx_marbles_turn")
            } else {
                selected = selected == piece && !isFlat ? nil : piece
                clearPreview()
            }
            refresh(animated: false)
        case let .board(piece, cell):
            reshape(piece, around: cell, with: turned)
        }
    }

    /// Turns or flips a placed piece about the touched ball; if it no longer
    /// fits, it goes back to the tray lying the new way.
    private func reshape(_ piece: Int, around cell: Int, with change: (Rules.Shape) -> Rules.Shape) {
        let cells = session.placed[piece] ?? []
        guard let held = cells.firstIndex(of: cell) else { return }
        let shape = change(cells.map { session.level.board.cells[$0] })
        AudioManager.shared.play("sfx_marbles_turn")
        if let moved = Rules.cells(of: shape, holding: held, on: cell, in: session.level.board),
           session.place(piece, on: moved) {
            Haptics.impact(.light)
            refresh(animated: true)
        } else {
            shapes[piece] = shape
            takeBack(piece)
        }
    }

    /// Holding a piece still flips it over.
    func checkLongPress(at time: TimeInterval) {
        guard isFlat, let grab, dragging == nil, !isScrolling, !didLongPress, time - grabTime > T.longPress else {
            return
        }
        if case .shelf = grab { return }
        didLongPress = true
        Haptics.impact(.medium)
        switch grab {
        case .shelf:
            return
        case .tray(let piece):
            shapes[piece] = shapes[piece].map(flipped)
            selected = piece
            AudioManager.shared.play("sfx_marbles_turn")
            refresh(animated: false)
        case let .board(piece, cell):
            reshape(piece, around: cell, with: flipped)
        }
    }

    /// A placed piece goes back to the tray; with a piece chosen, an empty
    /// spot shows the ways it fits there — or, tapped while one is shown,
    /// keeps only the ways that cover that spot too.
    private func tapPyramid(_ cell: Int?) {
        guard let cell else { return clearPreview() }
        if let piece = session.owner[cell] {
            if !session.isFixed(piece) { takeBack(piece) }
            return
        }
        guard let selected else {
            addChild(MarblesStyle.banner(String(localized: "marbles.pick"), at: CGPoint(x: size.width / 2, y: barY),
                                         duration: 1))
            return
        }
        let narrower = candidates.filter { $0.contains(cell) }
        if anchor != nil, cell != anchor, !narrower.isEmpty {
            candidates = narrower
        } else {
            let options = placements(of: selected, covering: cell)
            guard !options.isEmpty else {
                addChild(MarblesStyle.banner(String(localized: "marbles.nofit"),
                                             at: CGPoint(x: size.width / 2, y: barY), duration: 1))
                return clearPreview()
            }
            candidates = options
            anchor = cell
        }
        choice = 0
        AudioManager.shared.play("sfx_marbles_turn")
        showChoice()
    }

    /// Every placement of `piece` over `cell` that the pyramid has room
    /// for, lowest first: the way a hand would set a piece down.
    func placements(of piece: Int, covering cell: Int) -> [[Int]] {
        let owner = session.owner
        let board = session.level.board
        let height = board.cells.map(\.c3)
        return board.placements[piece]
            .filter { $0.contains(cell) && $0.allSatisfy { owner[$0] == nil } }
            .sorted { first, second in
                let low = (first.map { height[$0] }.reduce(0, +), second.map { height[$0] }.reduce(0, +))
                return low.0 != low.1 ? low.0 < low.1 : first.lexicographicallyPrecedes(second)
            }
    }
}
