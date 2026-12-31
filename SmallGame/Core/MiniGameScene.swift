import SpriteKit

/// Base class for the game scenes.
/// The scene reports game-over upward via `onGameOver`; SwiftUI
/// (`GameHostView`) owns navigation, overlays, and score persistence, so
/// scenes stay focused on gameplay.
class MiniGameScene: SKScene {
    /// Set by GameHostView before the scene is presented.
    var onGameOver: ((_ score: Int) -> Void)?

    /// Set by GameHostView: saves a best without ending the run. The puzzle
    /// has no game over — it reports each cleared level here instead.
    var onRecord: ((_ score: Int) -> Void)?

    /// Set by GameHostView: marks a level cleared and returns the line's log
    /// with it in.
    var onCleared: ((_ level: Int, _ line: LevelLine) -> LevelLog)?

    /// The level on screen, in a game played level by level; nil while there
    /// is none (Pipe Fixer's rush). The pause card then lists the levels.
    var levelPlace: LevelPlace? { nil }

    /// The level to deal after the one just cleared.
    private(set) var upNext = 1

    /// Deals `level` of the line on screen at once, whatever was going on.
    func open(level: Int) {
        // Default: no-op; games with a `levelPlace` override.
    }

    /// Marks the level on screen cleared, sets `upNext` and returns how many
    /// of its line are cleared now.
    @discardableResult
    func markCleared() -> Int {
        guard let place = levelPlace else { return 0 }
        let log = onCleared?(place.level, place.line)
        upNext = log?.current ?? place.level + 1
        return log?.cleared.count ?? place.level
    }

    /// Set by GameHostView: shows a card of text over the scene (Idiom
    /// Cross's dictionary definitions), holding the scene until it's closed.
    var onShowText: ((TextCard) -> Void)?

    /// Freezes gameplay while an overlay (instructions / pause menu) is up.
    /// Unlike SKScene.isPaused this keeps the scene RENDERING — an SKView
    /// paused before its first frame shows nothing but gray.
    var isHeld = false

    /// The game's own secret is on: read where its rule bends.
    var isSecretOn = false

    /// The run had that secret on at some point, so it sets no record.
    var hasBentRules = false

    /// What the run gathered, listed on the over card (Gone Fishing's catch).
    /// GameHostView reads it when the scene reports game over.
    var overTally: [TallyItem] { [] }

    /// One already-localized line under the score on the over card
    /// (Lunchbox Defense's waves held).
    var overNote: String? { nil }

    /// Subclasses reset all gameplay state for a fresh run.
    func restart() {
        // Default: no-op; concrete scenes override.
    }

    /// Top-right corner reserved for GameHostView's pause button.
    ///
    /// SpriteKit cannot swallow the SwiftUI button's touches, so a scene that
    /// acts on every tap (fishing casts a line) steals the near-misses and
    /// the button feels dead. Scenes like that must ignore this corner.
    /// Sized generously to cover the tallest safe-area inset.
    func isUnderPauseButton(_ point: CGPoint) -> Bool {
        point.x > size.width - 88 && point.y > size.height - 124
    }

    /// Adds a painted backdrop behind gameplay, aspect-filling `rect`
    /// (default: the whole scene). Crops through the texture rect instead of
    /// overscaling the node, so a backdrop never bleeds past its rect —
    /// fishing stacks a sky image directly on top of a water image. Returns
    /// the node, for a scene that swaps its backdrop (flood's floors).
    @discardableResult
    func addBackdrop(_ imageName: String, in rect: CGRect? = nil) -> SKSpriteNode {
        let rect = rect ?? CGRect(origin: .zero, size: size)
        let full = SKTexture(imageNamed: imageName)
        let imageAspect = full.size().width / full.size().height
        let rectAspect = rect.width / rect.height
        let crop = imageAspect > rectAspect
            ? CGRect(x: (1 - rectAspect / imageAspect) / 2, y: 0, width: rectAspect / imageAspect, height: 1)
            : CGRect(x: 0, y: (1 - imageAspect / rectAspect) / 2, width: 1, height: imageAspect / rectAspect)
        let node = SKSpriteNode(texture: SKTexture(rect: crop, in: full), size: rect.size)
        node.position = CGPoint(x: rect.midX, y: rect.midY)
        node.zPosition = -10
        addChild(node)
        let whole = CGSize(width: rect.width / crop.width, height: rect.height / crop.height)
        let corner = CGPoint(x: -whole.width / 2, y: -whole.height / 2)
        if let arrows = SecretClue.arrows(on: imageName, in: CGRect(origin: corner, size: whole)) {
            arrows.zPosition = 0.5
            node.addChild(arrows)
        }
        return node
    }
}

/// Where a level game stands.
struct LevelPlace {
    let line: LevelLine
    let level: Int
    /// What the line is called, in a game with several.
    var title: String?
    /// The board has moves that opening another level throws away.
    var losesBoard = false
}

/// What a scene asks GameHostView to show over it: a title, a body that
/// scrolls when long, and a source line under it. Already localized.
struct TallyItem: Equatable {
    let sprite: String
    /// Already localized; read out by VoiceOver.
    let name: String
    let count: Int
}

struct TextCard: Equatable {
    let title: String
    let body: String
    let source: String
}
