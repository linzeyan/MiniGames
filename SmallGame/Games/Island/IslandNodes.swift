import SpriteKit
import UIKit

/// A player's piece: their character on a disk in their seat color.
final class IslandToken: SKNode {
    let seat: Int
    private let disk: SKShapeNode

    init(seat: Int, character: IslandContent.Character, radius: CGFloat) {
        self.seat = seat
        disk = SKShapeNode(circleOfRadius: radius)
        super.init()
        let color = IslandStyle.seatColors[seat % IslandStyle.seatColors.count]
        disk.fillColor = color
        disk.strokeColor = .white
        disk.lineWidth = 2
        addChild(disk)
        if let texture = IslandStyle.pieceTexture(character) {
            let figure = SKSpriteNode(texture: texture)
            let aspect = texture.size().width / max(1, texture.size().height)
            figure.size = CGSize(width: radius * 2.1 * aspect, height: radius * 2.1)
            figure.position = CGPoint(x: 0, y: radius * 0.25)
            addChild(figure)
        } else {
            let initial = IslandStyle.label(String(IslandStyle.name(of: character).prefix(1)), size: radius * 1.1,
                                            color: .white)
            addChild(initial)
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// The ring of 28 tiles round the board's middle, drawn in code: names,
/// group strips, prices, owners' tints and flags, upgrade dots, and the
/// players' tokens hopping round it. Tile 0 (Start) is the bottom-right
/// corner; play runs clockwise, left along the bottom.
final class IslandBoard: SKNode {
    typealias Game = IslandRules.Game

    let tileSize: CGFloat
    let rect: CGRect
    /// The square inside the ring, for the dice and the standings.
    let middle: CGRect
    private let map: Int
    private var tiles: [SKNode] = []
    private var faces: [Face] = []
    private var tokens: [IslandToken] = []
    private let tokenLayer = SKNode()

    init(origin: CGPoint, tileSize: CGFloat, map: Int) {
        self.tileSize = tileSize
        self.map = map
        rect = CGRect(x: origin.x, y: origin.y, width: tileSize * 8, height: tileSize * 8)
        middle = rect.insetBy(dx: tileSize, dy: tileSize)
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
        return CGRect(x: rect.minX + CGFloat(cell.column) * tileSize, y: rect.minY + CGFloat(cell.row) * tileSize,
                      width: tileSize, height: tileSize)
    }

    /// Where a token stands on a tile: low, over the price, so the place
    /// name above it stays readable.
    func spot(of tile: Int) -> CGPoint {
        let frame = frame(of: tile)
        return CGPoint(x: frame.midX, y: frame.midY - tileSize * 0.24)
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

    /// A tile's paper square; lands carry their group strip on the inner
    /// edge, where the eye reads the ring from the middle.
    private func makeTile(_ tile: Int, game: Game) -> SKNode {
        let frame = frame(of: tile).insetBy(dx: 1, dy: 1)
        let node = SKNode()
        let base = SKShapeNode(rect: frame, cornerRadius: 5)
        base.fillColor = IslandStyle.paper
        base.strokeColor = IslandStyle.ink.withAlphaComponent(0.25)
        base.lineWidth = 1
        node.addChild(base)
        switch IslandRules.tiles[tile] {
        case .land(let land): drawLand(land, tile: tile, in: frame, on: node, game: game)
        case .chance: drawCorner(symbol: "questionmark.circle.fill", key: "island.chance", color: IslandStyle.accent,
                                 in: frame, on: node, small: true)
        case .start: drawCorner(symbol: "flag.checkered", key: "island.corner.start",
                                color: UIColor(red: 0.2, green: 0.55, blue: 0.3, alpha: 1), in: frame, on: node)
        case .rest: drawCorner(symbol: "cup.and.saucer.fill", key: "island.corner.rest",
                               color: UIColor(red: 0.5, green: 0.36, blue: 0.22, alpha: 1), in: frame, on: node)
        case .typhoon: drawCorner(symbol: "hurricane", key: "island.corner.typhoon",
                                  color: UIColor(red: 0.3, green: 0.42, blue: 0.62, alpha: 1), in: frame, on: node)
        case .rail: drawCorner(symbol: "tram.fill", key: "island.corner.rail",
                               color: UIColor(red: 0.85, green: 0.45, blue: 0.15, alpha: 1), in: frame, on: node)
        }
        return node
    }

    private func drawCorner(symbol: String, key: String, color: UIColor, in frame: CGRect, on node: SKNode,
                            small: Bool = false) {
        if let texture = IslandStyle.symbol(symbol, size: small ? 15 : 18, color: color) {
            let icon = SKSpriteNode(texture: texture)
            let scale = (small ? 18 : 22) / max(texture.size().width, texture.size().height)
            icon.size = CGSize(width: texture.size().width * scale, height: texture.size().height * scale)
            icon.position = CGPoint(x: frame.midX, y: frame.midY + frame.height * 0.14)
            node.addChild(icon)
        }
        let name = IslandStyle.label(IslandStyle.localized(key), size: small ? 10 : 11, color: color)
        name.position = CGPoint(x: frame.midX, y: frame.minY + frame.height * 0.24)
        IslandStyle.fit(name, width: frame.width - 4)
        node.addChild(name)
    }

    private func drawLand(_ land: Int, tile: Int, in frame: CGRect, on node: SKNode, game: Game) {
        let color = IslandStyle.groupColors[IslandRules.group(of: land)]
        let holding = game.holdings[land]
        if let holding {
            let tint = SKShapeNode(rect: frame, cornerRadius: 5)
            tint.fillColor = IslandStyle.seatColors[holding.owner].withAlphaComponent(0.22)
            tint.strokeColor = .clear
            node.addChild(tint)
        }
        let (strip, area) = Self.split(frame, tile: tile)
        let bar = SKShapeNode(rect: strip, cornerRadius: 2)
        bar.fillColor = color
        bar.strokeColor = .clear
        node.addChild(bar)
        if let holding {
            addLevelDots(holding.level, on: strip, to: node)
            addFlag(holding.owner, in: area, to: node)
        }
        let name = IslandStyle.label(IslandStyle.name(ofLand: land, map: map), size: 11)
        name.numberOfLines = 2
        name.preferredMaxLayoutWidth = area.width - 3
        name.lineBreakMode = .byWordWrapping
        name.position = CGPoint(x: area.midX, y: area.midY + area.height * 0.12)
        IslandStyle.fit(name, width: area.width - 3)
        if name.frame.height > area.height * 0.62 {
            name.setScale(name.xScale * area.height * 0.62 / name.frame.height)
        }
        node.addChild(name)
        let amount = holding == nil ? game.price(of: land) : game.rent(of: land)
        let price = IslandStyle.label(IslandStyle.money(amount), size: 9,
                                      color: holding == nil ? IslandStyle.ink.withAlphaComponent(0.6)
                                          : IslandStyle.seatColors[holding?.owner ?? 0].darkened)
        price.position = CGPoint(x: area.midX, y: area.minY + 7)
        IslandStyle.fit(price, width: area.width - 3)
        node.addChild(price)
    }

    /// A land tile's group strip, on the edge facing the middle, and the
    /// room left for its name and price.
    private static func split(_ frame: CGRect, tile: Int) -> (strip: CGRect, area: CGRect) {
        let band: CGFloat = 8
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

    /// Upgrade level as white dots along the strip.
    private func addLevelDots(_ level: Int, on strip: CGRect, to node: SKNode) {
        let isRow = strip.width > strip.height
        for index in 0..<level {
            let dot = SKShapeNode(circleOfRadius: 2.2)
            dot.fillColor = .white
            dot.strokeColor = .clear
            let offset = (CGFloat(index) - CGFloat(level - 1) / 2) * 7
            dot.position = isRow ? CGPoint(x: strip.midX + offset, y: strip.midY)
                : CGPoint(x: strip.midX, y: strip.midY + offset)
            node.addChild(dot)
        }
    }

    /// The owner's small pennant in the tile's top corner.
    private func addFlag(_ owner: Int, in area: CGRect, to node: SKNode) {
        let path = CGMutablePath()
        let pole = CGPoint(x: area.minX + 4, y: area.maxY - 3)
        path.move(to: CGPoint(x: pole.x, y: pole.y - 11))
        path.addLine(to: pole)
        path.addLine(to: CGPoint(x: pole.x + 8, y: pole.y - 2.5))
        path.addLine(to: CGPoint(x: pole.x, y: pole.y - 5))
        let flag = SKShapeNode(path: path)
        flag.fillColor = IslandStyle.seatColors[owner]
        flag.strokeColor = IslandStyle.seatColors[owner].darkened
        flag.lineWidth = 1
        node.addChild(flag)
    }

    // MARK: - Tokens

    func placeTokens(_ game: Game) {
        tokenLayer.removeAllChildren()
        let radius = min(11, tileSize * 0.22)
        tokens = game.players.indices.map { seat in
            IslandToken(seat: seat, character: game.players[seat].character, radius: radius)
        }
        for token in tokens {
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
            hops.append(.group([move, lift]))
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
