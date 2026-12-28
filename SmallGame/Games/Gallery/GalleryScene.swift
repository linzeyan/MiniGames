import os
import SpriteKit

/// "Masterpiece Jigsaw" — a little museum whose walls fill up one painting
/// at a time. Pick a painting and a piece count, drag the pieces from the
/// tray into the gilt frame, and a finished picture is hung with its lamp lit
/// and a card about it. No timer and no losing; the record is paintings hung,
/// and a picture left half done waits on its easel.
final class GalleryScene: MiniGameScene {
    private enum T {
        static let demoStep: TimeInterval = 0.32
        static let demoFlight: TimeInterval = 0.24
        static let demoRest: TimeInterval = 2.4
        static let cardDelay: TimeInterval = 2.2
        static let wallBeat: TimeInterval = 0.9
    }

    private enum Mode {
        case wall(GalleryWallNode)
        case puzzle(GalleryPuzzleNode)
    }

    private var mode: Mode?
    private var chooser: GalleryChooserNode?
    private var save: GallerySave
    private let saves = SaveStore()
    private var session: GalleryRules.Session?
    private var isFinishing = false
    /// The next easel being cut, off the main thread.
    private var opening: Task<Void, Never>?
    private var wallTouch: (start: CGPoint, last: CGPoint, moved: Bool)?
    private var lastUpdate: TimeInterval = 0
    private var pinchStart: CGFloat = 1
    private lazy var pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
    private static let log = Logger(subsystem: "com.zeyanlin.smallgame", category: "gallery")

    // Debug/automation hooks: `simctl launch ... -gallery.painting night_watch`
    // opens that painting's card, adding `-gallery.pieces 99` goes straight to
    // the easel. `-gallery.demo YES` places the pieces itself, the border
    // first with the filter on; pinned to a painting it stops on the finished
    // picture's card, unpinned it hangs painting after painting at 12 pieces.
    // `-gallery.fps YES` logs the frame rate and node count every 5 s
    // (`log show --predicate 'category == "gallery"'`).
    private let pinnedPainting = UserDefaults.standard.string(forKey: "gallery.painting")
    private let pinnedPieces = UserDefaults.standard.integer(forKey: "gallery.pieces")
    private let isDemo = UserDefaults.standard.bool(forKey: "gallery.demo")
    private var nextDemoStep: TimeInterval = 0
    private let logsFrames = UserDefaults.standard.bool(forKey: "gallery.fps")
    private var frameWindow: (start: TimeInterval, frames: Int) = (0, 0)

    override init(size: CGSize) {
        save = SaveStore().load(GallerySave.self, for: .gallery)
        super.init(size: size)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private var insets: UIEdgeInsets {
        view?.window?.safeAreaInsets
            ?? (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.keyWindow?.safeAreaInsets ?? .zero
    }

    override func didMove(to view: SKView) {
        backgroundColor = GalleryStyle.wall
        addBackdrop("bg_gallery.jpg")
        view.addGestureRecognizer(pinch)
        if let id = pinnedPainting, let painting = GalleryCatalog.painting(id) {
            if GalleryRules.tiers.contains(pinnedPieces) {
                open(painting, tier: pinnedPieces)
            } else {
                showWall()
                choose(painting)
            }
        } else if isDemo, let painting = nextDemoPainting() {
            open(painting, tier: GalleryRules.tiers[0])
        } else {
            showWall()
        }
    }

    override func willMove(from view: SKView) {
        view.removeGestureRecognizer(pinch)
        opening?.cancel()
    }

    // MARK: - Wall

    private func showWall(revealing id: String? = nil) {
        clearMode()
        let wall = GalleryWallNode(size: size, topInset: insets.top, bottomInset: insets.bottom, save: save)
        if let id { wall.reveal(id) }
        addChild(wall)
        mode = .wall(wall)
    }

    private func choose(_ painting: Painting) {
        let chooser = GalleryChooserNode(painting: painting, save: save, sceneSize: size)
        chooser.zPosition = 50
        addChild(chooser)
        self.chooser = chooser
    }

    private func clearMode() {
        opening?.cancel()
        opening = nil
        chooser?.removeFromParent()
        chooser = nil
        switch mode {
        case .wall(let node): node.removeFromParent()
        case .puzzle(let node): node.removeFromParent()
        case nil: break
        }
        mode = nil
        session = nil
        isFinishing = false
    }

    // MARK: - Puzzle

    private func open(_ painting: Painting, tier: Int) {
        let session = save.board(painting: painting.id, tier: tier).flatMap(GalleryRules.Session.init(board:))
            ?? GalleryRules.Session(painting: painting, tier: tier)
        let started = Date()
        let name = painting.imageName, cut = session.cut
        opening?.cancel()
        opening = Task { [weak self] in
            let easel = await Task.detached(priority: .userInitiated) { GalleryCutter.easel(for: name, by: cut) }.value
            guard let self, !Task.isCancelled else { return }
            opening = nil
            guard let easel else {
                showWall()
                return
            }
            let elapsed = Int(Date().timeIntervalSince(started) * 1000)
            Self.log.notice("cut \(painting.id, privacy: .public) into \(cut.count) in \(elapsed) ms")
            show(easel, for: painting, session: session)
        }
    }

    private func show(_ easel: GalleryCutter.Easel, for painting: Painting, session: GalleryRules.Session) {
        let pieces = easel.pieces, textures = easel.textures
        clearMode()
        self.session = session
        let width = GalleryPuzzleNode.boardWidth(aspect: CGFloat(painting.aspect), size: size, insets: insets)
        let board = GalleryBoardNode(pieces: pieces, easel: easel, cut: session.cut, width: width,
                                     placed: session.placed)
        let box = CGSize(width: pieces.cell.width + 2 * pieces.pad, height: pieces.cell.height + 2 * pieces.pad)
        let tray = GalleryTrayNode(width: size.width, textures: textures, pieceBox: box,
                                   brightness: easel.brightness)
        let puzzle = GalleryPuzzleNode(board: board, tray: tray, size: size, insets: insets)
        puzzle.onPlaced = { [weak self] piece in self?.placed(piece) }
        puzzle.onBack = { [weak self] in self?.showWall(revealing: painting.id) }
        puzzle.onFilterChanged = { [weak self] in self?.refreshTray() }
        puzzle.setBordersOnly(isDemo && !session.tray(bordersOnly: true).isEmpty)
        addChild(puzzle)
        mode = .puzzle(puzzle)
        refreshTray()
        nextDemoStep = 0
    }

    private func refreshTray() {
        guard case .puzzle(let puzzle) = mode, let session else { return }
        puzzle.tray.show(session.tray(bordersOnly: puzzle.bordersOnly),
                         note: String(localized: "gallery.borders.done"))
        puzzle.setCount(placed: session.placed.count, of: session.cut.count)
    }

    private func placed(_ piece: Int) {
        guard var session, session.place(piece) else { return }
        self.session = session
        if case .puzzle(let puzzle) = mode {
            puzzle.setCount(placed: session.placed.count, of: session.cut.count)
            if puzzle.bordersOnly, puzzle.tray.order.isEmpty, !session.isComplete {
                puzzle.setBordersOnly(false)
                refreshTray()
            }
        }
        if session.isComplete {
            finish(session)
        } else {
            save.store(session)
            saves.save(save, for: .gallery)
        }
    }

    /// Whole at last: the light sweeps across, the painting goes on the wall
    /// and its card comes up.
    private func finish(_ session: GalleryRules.Session) {
        guard !isFinishing, case .puzzle(let puzzle) = mode,
              let painting = GalleryCatalog.painting(session.painting) else { return }
        isFinishing = true
        save.collect(session)
        saves.save(save, for: .gallery)
        onRecord?(save.record)
        puzzle.board.finish(reduceMotion: UIAccessibility.isReduceMotionEnabled)
        AudioManager.shared.play("sfx_gallery_done")
        Haptics.notify(.success)
        let stopsOnCard = !isDemo || pinnedPainting != nil
        run(.sequence([.wait(forDuration: stopsOnCard ? T.cardDelay : T.demoRest), .run { [weak self] in
            guard let self else { return }
            if stopsOnCard {
                showWall(revealing: painting.id)
                run(.wait(forDuration: T.wallBeat)) { [weak self] in self?.showCard(for: painting) }
            } else if let next = nextDemoPainting() {
                open(next, tier: GalleryRules.tiers[0])
            }
        }]))
    }

    private func showCard(for painting: Painting) {
        let source = [String(localized: "gallery.card.artist \(painting.artist.current) \(painting.year.current)"),
                      painting.museum.current,
                      String(localized: "gallery.card.license \(painting.licenseName)")].joined(separator: "\n")
        onShowText?(TextCard(title: painting.title.current, body: painting.about.current, source: source))
    }

    private func nextDemoPainting() -> Painting? {
        GalleryCatalog.paintings.first { !save.collected.contains($0.id) } ?? GalleryCatalog.paintings.first
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, !isFinishing, opening == nil, let point = touches.first?.location(in: self),
              !isUnderPauseButton(point) else { return }
        if let chooser {
            answer(chooser.answer(at: point), on: chooser)
            return
        }
        switch mode {
        case .wall(let wall):
            wall.stop()
            wallTouch = (point, point, false)
        case .puzzle(let puzzle):
            puzzle.touchBegan(point)
        case nil:
            break
        }
    }

    private func answer(_ answer: GalleryChooserNode.Answer?, on chooser: GalleryChooserNode) {
        switch answer {
        case .tier(let tier):
            open(chooser.painting, tier: tier)
        case .dismiss:
            chooser.removeFromParent()
            self.chooser = nil
        case nil:
            break
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let point = touch.location(in: self)
        switch mode {
        case .wall(let wall):
            guard var wallTouch else { return }
            if !wallTouch.moved, hypot(point.x - wallTouch.start.x, point.y - wallTouch.start.y) < 10 { return }
            wallTouch.moved = true
            wall.drag(by: point.y - wallTouch.last.y, at: touch.timestamp)
            wallTouch.last = point
            self.wallTouch = wallTouch
        case .puzzle(let puzzle):
            puzzle.touchMoved(point, at: touch.timestamp)
        case nil:
            break
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        let time = touches.first?.timestamp ?? 0
        switch mode {
        case .wall(let wall):
            defer { wallTouch = nil }
            guard let wallTouch else { return }
            if wallTouch.moved {
                wall.release(at: time)
            } else if let id = wall.painting(at: wallTouch.start), let painting = GalleryCatalog.painting(id) {
                AudioManager.shared.play("sfx_gallery_pick")
                choose(painting)
            }
        case .puzzle(let puzzle):
            puzzle.touchEnded(at: time)
        case nil:
            break
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        wallTouch = nil
        if case .puzzle(let puzzle) = mode { puzzle.touchCancelled() }
    }

    @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        guard !isHeld, case .puzzle(let puzzle) = mode, let view else { return }
        if gesture.state == .began {
            pinchStart = puzzle.zoom
            puzzle.touchCancelled()
        }
        guard gesture.state == .began || gesture.state == .changed else { return }
        let center = convertPoint(fromView: gesture.location(in: view))
        puzzle.pinch(scale: gesture.scale, from: pinchStart, around: center)
    }

    // MARK: - Frame

    override func update(_ currentTime: TimeInterval) {
        let dt = lastUpdate == 0 ? 0 : min(currentTime - lastUpdate, 0.05)
        lastUpdate = currentTime
        if logsFrames { countFrame(at: currentTime) }
        switch mode {
        case .wall(let wall):
            wall.step(dt)
        case .puzzle(let puzzle):
            puzzle.step(dt)
            playDemo(puzzle, at: currentTime)
        case nil:
            break
        }
    }

    private func countFrame(at time: TimeInterval) {
        if frameWindow.start == 0 { frameWindow.start = time }
        frameWindow.frames += 1
        guard time - frameWindow.start >= 5 else { return }
        let fps = Double(frameWindow.frames) / (time - frameWindow.start)
        let nodes = self["//*"].count
        Self.log.notice("frames \(fps, format: .fixed(precision: 1)) fps, \(nodes) nodes")
        frameWindow = (time, 0)
    }

    /// The demo works like a player: the border first with the filter on,
    /// then the rest in tray order.
    private func playDemo(_ puzzle: GalleryPuzzleNode, at time: TimeInterval) {
        guard isDemo, !isHeld, !isFinishing, !puzzle.isBusy, time >= nextDemoStep,
              let piece = puzzle.tray.order.first else { return }
        nextDemoStep = time + T.demoStep
        puzzle.fly(piece, duration: T.demoFlight)
    }
}
