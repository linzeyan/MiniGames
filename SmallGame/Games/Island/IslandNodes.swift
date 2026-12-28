import SpriteKit
import UIKit

/// A player's piece: their character on a disk in their seat color.
final class IslandToken: SKNode {
    let seat: Int
    let figure = SKNode()

    /// A pawn standing up off the board: a seat-colored base disc with an ink
    /// edge, the character's bust on it, a contact shadow under it.
    init(seat: Int, character: IslandContent.Character, radius: CGFloat) {
        self.seat = seat
        super.init()
        let color = IslandStyle.seatColors[seat % IslandStyle.seatColors.count]
        addContactShadow(width: radius * 2.2, below: radius * 0.1, alpha: 0.35)
        addChild(figure)
        let base = SKShapeNode(ellipseOf: CGSize(width: radius * 1.9, height: radius * 0.9))
        base.fillColor = color
        base.strokeColor = Chrome.ink
        base.lineWidth = 2
        figure.addChild(base)
        if let texture = IslandStyle.pieceTexture(character) {
            let bust = SKSpriteNode(texture: texture)
            let aspect = texture.size().width / max(1, texture.size().height)
            bust.size = CGSize(width: radius * 2.2 * aspect, height: radius * 2.2)
            bust.anchorPoint = CGPoint(x: 0.5, y: 0.08)
            bust.position = CGPoint(x: 0, y: -radius * 0.1)
            figure.addChild(bust)
        } else {
            let initial = Chrome.label(String(IslandStyle.name(of: character).prefix(1)),
                                       font: Chrome.numberFont(size: radius * 1.1))
            initial.position = CGPoint(x: 0, y: radius * 0.6)
            figure.addChild(initial)
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// A person's own pawn: a white ring round its base that breathes, so a
    /// player finds theirs among the computers' at a glance.
    func markPerson(radius: CGFloat) {
        let ring = SKShapeNode(ellipseOf: CGSize(width: radius * 2.5, height: radius * 1.25))
        ring.strokeColor = .white
        ring.lineWidth = 2.5
        ring.glowWidth = 1
        ring.zPosition = -1
        addChild(ring)
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let grow = SKAction.group([.scale(to: 1.15, duration: 0.7), .fadeAlpha(to: 0.45, duration: 0.7)])
        grow.timingMode = .easeInEaseOut
        let back = SKAction.group([.scale(to: 1, duration: 0.7), .fadeAlpha(to: 1, duration: 0.7)])
        back.timingMode = .easeInEaseOut
        ring.run(.repeatForever(.sequence([grow, back])))
    }

    /// One hop's landing: a squash and spring back.
    func land() {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        figure.run(.sequence([.scaleX(to: 1.14, y: 0.84, duration: 0.05), .scaleX(to: 0.96, y: 1.06, duration: 0.06),
                              .scale(to: 1, duration: 0.05)]))
    }
}

/// The ring of 28 tiles round the board's middle, drawn in code: names,
/// group strips, prices, owners' tints and flags, upgrade dots, and the
/// players' tokens hopping round it. Tile 0 (Start) is the bottom-right
/// corner; play runs clockwise, left along the bottom.
final class IslandBoard: SKNode {
    typealias Game = IslandRules.Game

    let tileSize: CGFloat
    let tileHeight: CGFloat
    let rect: CGRect
    /// The square inside the ring, for the dice and the standings.
    let middle: CGRect
    private let map: Int
    private var tiles: [SKNode] = []
    private var faces: [Face] = []
    private var tokens: [IslandToken] = []
    private let tokenLayer = SKNode()

    init(origin: CGPoint, tileSize: CGFloat, tileHeight: CGFloat, map: Int) {
        self.tileSize = tileSize
        self.tileHeight = tileHeight
        self.map = map
        rect = CGRect(x: origin.x, y: origin.y, width: tileSize * 8, height: tileHeight * 8)
        middle = rect.insetBy(dx: tileSize, dy: tileHeight)
        super.init()
        let sea = SKShapeNode(rect: middle.insetBy(dx: 2, dy: 2), cornerRadius: 10)
        sea.fillColor = UIColor(white: 1, alpha: 0.5)
        sea.strokeColor = .clear
        addChild(sea)
        tokenLayer.zPosition = 10
        addChild(tokenLayer)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Column and row of a tile, row 0 at the bottom.
    static func cell(of tile: Int) -> (column: Int, row: Int) {
        switch tile {
        case 0...7: (7 - tile, 0)
        case 8...14: (0, tile - 7)
        case 15...21: (tile - 14, 7)
        default: (7, 28 - tile)
        }
    }

    func frame(of tile: Int) -> CGRect {
        let cell = Self.cell(of: tile)
        return CGRect(x: rect.minX + CGFloat(cell.column) * tileSize, y: rect.minY + CGFloat(cell.row) * tileHeight,
                      width: tileSize, height: tileHeight)
    }

    /// Where a token stands on a tile: low, over the price, so the place
    /// name above it stays readable.
    func spot(of tile: Int) -> CGPoint {
        let frame = frame(of: tile)
        return CGPoint(x: frame.midX, y: frame.minY + tileSize * 0.2)
    }

    // MARK: - Tiles

    /// Brings the ring up to the game as it's shown, remaking only the tiles
    /// that look different: most events change one land or none.
    func showTiles(_ game: Game) {
        for tile in 0..<IslandRules.tileCount {
            let face = Face(tile: tile, game: game)
            if tiles.indices.contains(tile) {
                guard faces[tile] != face else { continue }
                tiles[tile].removeFromParent()
                tiles[tile] = makeTile(tile, game: game)
                faces[tile] = face
            } else {
                tiles.append(makeTile(tile, game: game))
                faces.append(face)
            }
            addChild(tiles[tile])
        }
    }

    /// What a tile's drawing depends on.
    private struct Face: Equatable {
        var owner: Int?
        var level: Int?
        var amount: Int?

        init(tile: Int, game: Game) {
            guard case .land(let land) = IslandRules.tiles[tile] else { return }
            owner = game.holdings[land]?.owner
            level = game.holdings[land]?.level
            amount = owner == nil ? game.price(of: land) : game.rent(of: land)
        }
    }

    /// A tile's paper square with the kit's ink edge; lands carry their
    /// group strip on the inner edge, where the eye reads the ring from the
    /// middle, and their place's landmark picture.
    private func makeTile(_ tile: Int, game: Game) -> SKNode {
        let frame = frame(of: tile).insetBy(dx: 1, dy: 1)
        let node = SKNode()
        let base = SKShapeNode(rect: frame, cornerRadius: 6)
        base.fillColor = IslandStyle.paper
        base.strokeColor = Chrome.ink
        base.lineWidth = 1.5
        node.addChild(base)
        switch IslandRules.tiles[tile] {
        case .land(let land): drawLand(land, tile: tile, in: frame, on: node, game: game)
        case .chance: drawCorner("island_chance", key: "island.chance", in: frame, on: node)
        case .start: drawCorner("island_corner_start", key: "island.corner.start", in: frame, on: node)
        case .rest: drawCorner("island_corner_rest", key: "island.corner.rest", in: frame, on: node)
        case .typhoon: drawCorner("island_corner_typhoon", key: "island.corner.typhoon", in: frame, on: node)
        case .rail: drawCorner("island_corner_rail", key: "island.corner.rail", in: frame, on: node)
        }
        return node
    }

    private func drawCorner(_ picture: String, key: String, in frame: CGRect, on node: SKNode) {
        let art = SKSpriteNode(texture: IslandStyle.picture(picture))
        let side = min(frame.width - 4, frame.height - 18)
        art.size = CGSize(width: side, height: side)
        art.position = CGPoint(x: frame.midX, y: frame.maxY - 2 - side / 2)
        node.addChild(art)
        let name = IslandStyle.label(IslandStyle.localized(key), size: 11)
        name.position = CGPoint(x: frame.midX, y: frame.minY + 8)
        IslandStyle.fit(name, width: frame.width - 2)
        node.addChild(name)
    }

    private func drawLand(_ land: Int, tile: Int, in frame: CGRect, on node: SKNode, game: Game) {
        let color = IslandStyle.groupColors[IslandRules.group(of: land)]
        let holding = game.holdings[land]
        let (strip, area) = Self.split(frame, tile: tile)
        if let holding {
            let ring = SKShapeNode(rect: frame.insetBy(dx: 1.5, dy: 1.5), cornerRadius: 5)
            ring.fillColor = IslandStyle.seatColors[holding.owner].withAlphaComponent(0.18)
            ring.strokeColor = IslandStyle.seatColors[holding.owner]
            ring.lineWidth = 3
            node.addChild(ring)
        }
        let bar = SKShapeNode(rect: strip, cornerRadius: 2)
        bar.fillColor = color
        bar.strokeColor = Chrome.ink
        bar.lineWidth = 1
        node.addChild(bar)
        let art = SKSpriteNode(texture: IslandStyle.picture(IslandStyle.landPictureName(land, map: map)))
        let side = min(area.width - 2, area.height - 26)
        art.size = CGSize(width: side, height: side)
        art.position = CGPoint(x: area.midX, y: area.maxY - side / 2)
        node.addChild(art)
        let name = IslandStyle.label(IslandStyle.name(ofLand: land, map: map), size: 11)
        name.position = CGPoint(x: area.midX, y: area.minY + 17)
        IslandStyle.fit(name, width: area.width - 2)
        node.addChild(name)
        let amount = holding == nil ? game.price(of: land) : game.rent(of: land)
        let price = IslandStyle.label(IslandStyle.money(amount), size: 9,
                                      color: holding == nil ? IslandStyle.ink.withAlphaComponent(0.7)
                                          : IslandStyle.seatColors[holding?.owner ?? 0].darkened)
        price.position = CGPoint(x: area.midX, y: area.minY + 6)
        IslandStyle.fit(price, width: area.width - 3)
        node.addChild(price)
        if let holding {
            addHouses(holding.level, on: strip, to: node)
            addFlag(holding.owner, in: area, to: node)
        }
    }

    /// A tile's group strip, on the edge facing the middle, and the room
    /// left for its picture, name and price.
    private static func split(_ frame: CGRect, tile: Int) -> (strip: CGRect, area: CGRect) {
        let band: CGFloat = 6
        let cell = cell(of: tile)
        var area = frame
        let strip: CGRect
        switch (cell.column, cell.row) {
        case (_, 0):
            strip = CGRect(x: frame.minX, y: frame.maxY - band, width: frame.width, height: band)
            area.size.height -= band
        case (_, 7):
            strip = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: band)
            area.origin.y += band
            area.size.height -= band
        case (0, _):
            strip = CGRect(x: frame.maxX - band, y: frame.minY, width: band, height: frame.height)
            area.size.width -= band
        default:
            strip = CGRect(x: frame.minX, y: frame.minY, width: band, height: frame.height)
            area.origin.x += band
            area.size.width -= band
        }
        return (strip, area)
    }

    /// Upgrade level as little houses standing on the strip.
    private func addHouses(_ level: Int, on strip: CGRect, to node: SKNode) {
        let isRow = strip.width > strip.height
        let side: CGFloat = 13
        for index in 0..<level {
            let house = SKSpriteNode(texture: IslandStyle.picture("island_house"),
                                     size: CGSize(width: side, height: side))
            let offset = (CGFloat(index) - CGFloat(level - 1) / 2) * 12
            house.position = isRow ? CGPoint(x: strip.midX + offset, y: strip.midY)
                : CGPoint(x: strip.midX, y: strip.midY + offset)
            house.zPosition = 2
            node.addChild(house)
        }
    }

    /// The owner's pennant in the tile's top corner, edged in ink.
    private func addFlag(_ owner: Int, in area: CGRect, to node: SKNode) {
        let path = CGMutablePath()
        let pole = CGPoint(x: area.minX + 5, y: area.maxY - 2)
        path.move(to: CGPoint(x: pole.x, y: pole.y - 15))
        path.addLine(to: pole)
        path.addLine(to: CGPoint(x: pole.x + 11, y: pole.y - 3.5))
        path.addLine(to: CGPoint(x: pole.x, y: pole.y - 7))
        let flag = SKShapeNode(path: path)
        flag.fillColor = IslandStyle.seatColors[owner]
        flag.strokeColor = Chrome.ink
        flag.lineWidth = 1.5
        flag.lineJoin = .round
        flag.zPosition = 2
        node.addChild(flag)
    }

    // MARK: - Tokens

    func placeTokens(_ game: Game) {
        tokenLayer.removeAllChildren()
        let radius = tileSize * 0.3
        tokens = game.players.indices.map { seat in
            IslandToken(seat: seat, character: game.players[seat].character, radius: radius)
        }
        for token in tokens {
            if game.players[token.seat].isHuman { token.markPerson(radius: radius) }
            tokenLayer.addChild(token)
        }
        arrange(game)
    }

    /// Spreads the tokens sharing a tile so each stays visible; the bankrupt
    /// leave the board.
    func arrange(_ game: Game, animated: Bool = false, duration: TimeInterval = 0.12) {
        var byTile: [Int: [Int]] = [:]
        for seat in game.players.indices where !game.players[seat].isOut {
            byTile[game.players[seat].position, default: []].append(seat)
        }
        for token in tokens {
            token.isHidden = game.players[token.seat].isOut
        }
        for (tile, seats) in byTile {
            let center = spot(of: tile)
            let spread = tileSize * 0.27
            for (index, seat) in seats.enumerated() {
                let offset = Self.offset(index, of: seats.count, spread: spread)
                let target = CGPoint(x: center.x + offset.x, y: center.y + offset.y)
                tokens[seat].zPosition = CGFloat(index)
                if animated {
                    tokens[seat].run(.move(to: target, duration: duration))
                } else {
                    tokens[seat].removeAllActions()
                    tokens[seat].position = target
                }
            }
        }
    }

    private static func offset(_ index: Int, of count: Int, spread: CGFloat) -> CGPoint {
        if count == 1 { return .zero }
        let columns = count <= 4 ? 2 : 3
        let rows = (count + columns - 1) / columns
        let column = index % columns
        let row = index / columns
        let step = columns == 2 ? spread : spread * 0.8
        return CGPoint(x: (CGFloat(column) - CGFloat(columns - 1) / 2) * step,
                       y: (CGFloat(rows - 1) / 2 - CGFloat(row)) * step)
    }

    /// Hops a token tile by tile, `steps` forward (or back), lifting it a
    /// little on each hop.
    func walk(seat: Int, from: Int, steps: Int, hop: TimeInterval) -> SKAction {
        guard tokens.indices.contains(seat), steps != 0 else { return .wait(forDuration: 0) }
        let token = tokens[seat]
        var hops: [SKAction] = []
        let direction = steps > 0 ? 1 : -1
        for step in 1...abs(steps) {
            let tile = ((from + step * direction) % IslandRules.tileCount + IslandRules.tileCount)
                % IslandRules.tileCount
            let move = SKAction.move(to: spot(of: tile), duration: hop)
            move.timingMode = .easeInEaseOut
            let lift = SKAction.sequence([.scale(to: 1.18, duration: hop / 2), .scale(to: 1, duration: hop / 2)])
            hops.append(.sequence([.group([move, lift]), .run { token.land() }]))
        }
        // Run on the token itself; the caller only waits it out.
        let start = SKAction.run {
            token.zPosition = 30
            token.run(.sequence(hops))
        }
        return .sequence([start, .wait(forDuration: hop * Double(abs(steps))), .run { token.zPosition = 0 }])
    }

    /// A token carried straight to `tile` (the rail, a card).
    func slide(seat: Int, to tile: Int, duration: TimeInterval) -> SKAction {
        guard tokens.indices.contains(seat) else { return .wait(forDuration: 0) }
        let token = tokens[seat]
        let move = SKAction.move(to: spot(of: tile), duration: duration)
        move.timingMode = .easeInEaseOut
        let start = SKAction.run {
            token.zPosition = 30
            token.run(move)
        }
        return .sequence([start, .wait(forDuration: duration)])
    }

    func token(_ seat: Int) -> IslandToken? { tokens.indices.contains(seat) ? tokens[seat] : nil }
}
