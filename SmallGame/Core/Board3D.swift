import SceneKit
import SpriteKit
import UIKit

/// A small 3D board inside a SpriteKit scene: cells at positions the game
/// chooses, one finger orbits the view, two fingers zoom, a tap names the
/// front-most cell under the finger. The game puts a node in any cell,
/// shows a see-through preview of a move, and handles taps itself.
///
/// The SceneKit scene renders through an `SK3DNode`, so `GameHostView` and
/// the overlays stay as they are. Cell picking projects each cell with the
/// same camera math the renderer uses, instead of SceneKit hit tests, so
/// empty cells (nothing drawn there) can be tapped too.
final class Board3D: SKNode {
    /// Where the camera sits on its orbit around the board's middle.
    struct View: Equatable {
        /// Radians around the vertical axis.
        var yaw: Float
        /// Radians above the horizon.
        var pitch: Float
        var distance: Float
    }

    private enum T {
        static let fieldOfView: Float = 38
        static let pitchRange: ClosedRange<Float> = -0.35...1.45
        static let orbitPerPoint: Float = 0.011
        static let tapSlop: CGFloat = 10
        static let friction: Float = 4.5
        static let dropHeight: Float = 0.9
        static let supersample: CGFloat = 2
    }

    let size: CGSize
    let cells: [SIMD3<Float>]
    let cellRadius: Float
    private(set) var center: SIMD3<Float>
    let zoomRange: ClosedRange<Float>
    private(set) var view: View
    /// Off under Reduce Motion: no orbit coasting after a swipe, no drop or pulse.
    var isCalm = UIAccessibility.isReduceMotionEnabled

    /// Static scenery (a base, a floor) goes here, in board coordinates.
    let world = SCNNode()
    private let renderer: SK3DNode
    private let camera = SCNNode()
    private var contents: [Int: SCNNode] = [:]
    private let preview = SCNNode()

    private var touches: [UITouch: CGPoint] = [:]
    private var tapStart: CGPoint?
    private var pinchStart: (distance: CGFloat, zoom: Float)?
    private var spin = SIMD2<Float>(0, 0)
    private var lastMove: TimeInterval = 0

    /// `size` is the viewport in points; the board sits centered on this node.
    init(size: CGSize, cells: [SIMD3<Float>], cellRadius: Float = 0.5, view: View? = nil) {
        self.size = size
        self.cells = cells
        self.cellRadius = cellRadius
        let middle = cells.reduce(SIMD3<Float>(), +) / Float(max(cells.count, 1))
        center = middle
        let reach = cells.map { simd_length($0 - middle) }.max() ?? 1
        let fit = (reach + cellRadius) / tan(T.fieldOfView * .pi / 360) / Float(min(1, size.width / size.height))
        zoomRange = (fit * 0.55)...(fit * 1.6)
        self.view = view ?? View(yaw: 0.5, pitch: 0.55, distance: fit * 1.02)
        renderer = SK3DNode(viewportSize: CGSize(width: size.width * T.supersample,
                                                 height: size.height * T.supersample))
        super.init()
        renderer.setScale(1 / T.supersample)
        let scene = SCNScene()
        scene.rootNode.addChildNode(world)
        scene.rootNode.addChildNode(preview)
        let lens = SCNCamera()
        lens.fieldOfView = CGFloat(T.fieldOfView)
        lens.projectionDirection = .vertical
        lens.zNear = 0.1
        lens.zFar = 200
        camera.camera = lens
        scene.rootNode.addChildNode(camera)
        Self.light(scene.rootNode)
        renderer.scnScene = scene
        renderer.pointOfView = camera
        addChild(renderer)
        aim()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private static func light(_ root: SCNNode) {
        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.intensity = 380
        ambient.color = UIColor(red: 1, green: 0.95, blue: 0.88, alpha: 1)
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        root.addChildNode(ambientNode)
        for (intensity, angles) in [(900, SIMD3<Float>(-0.9, 0.6, 0)), (320, SIMD3<Float>(-0.3, -2.4, 0))] {
            let light = SCNLight()
            light.type = .directional
            light.intensity = CGFloat(intensity)
            if intensity > 500 {
                light.castsShadow = true
                light.shadowMode = .forward
                light.automaticallyAdjustsShadowProjection = true
                light.shadowMapSize = CGSize(width: 2048, height: 2048)
                light.shadowSampleCount = 8
                light.shadowRadius = 3
                light.shadowColor = Chrome.ink.withAlphaComponent(0.35)
            }
            let node = SCNNode()
            node.light = light
            node.simdEulerAngles = angles
            root.addChildNode(node)
        }
    }

    // MARK: - Camera

    func setView(_ view: View) {
        self.view = view
        clampView()
        aim()
    }

    private func clampView() {
        view.pitch = min(max(view.pitch, T.pitchRange.lowerBound), T.pitchRange.upperBound)
        view.distance = min(max(view.distance, zoomRange.lowerBound), zoomRange.upperBound)
        view.yaw = view.yaw.truncatingRemainder(dividingBy: 2 * .pi)
    }

    /// The camera's position and its right, up and forward directions.
    struct Eye {
        let position: SIMD3<Float>
        let right: SIMD3<Float>
        let up: SIMD3<Float>
        let forward: SIMD3<Float>
    }

    var eye: Eye {
        let offset = SIMD3<Float>(cos(view.pitch) * sin(view.yaw), sin(view.pitch), cos(view.pitch) * cos(view.yaw))
        let position = center + offset * view.distance
        let forward = -offset
        let right = simd_normalize(simd_cross(forward, SIMD3<Float>(0, 1, 0)))
        return Eye(position: position, right: right, up: simd_cross(right, forward), forward: forward)
    }

    private func aim() {
        let eye = eye
        camera.simdTransform = simd_float4x4(SIMD4<Float>(eye.right, 0), SIMD4<Float>(eye.up, 0),
                                             SIMD4<Float>(-eye.forward, 0), SIMD4<Float>(eye.position, 1))
    }

    /// Where `point` lands on screen relative to this node, how far away it
    /// is, and how many points one unit spans there.
    func project(_ point: SIMD3<Float>) -> (point: CGPoint, depth: Float, scale: CGFloat) {
        let eye = eye
        let offset = point - eye.position
        let depth = simd_dot(offset, eye.forward)
        let scale = Float(size.height) / 2 / (max(depth, 0.01) * tan(T.fieldOfView * .pi / 360))
        return (CGPoint(x: CGFloat(simd_dot(offset, eye.right) * scale), y: CGFloat(simd_dot(offset, eye.up) * scale)),
                depth, CGFloat(scale))
    }

    /// The nearest cell whose ball, seen from the camera, covers `point`
    /// (in this node's coordinates), out of `candidates` when given.
    func cell(at point: CGPoint, among candidates: Set<Int>? = nil) -> Int? {
        var best: (cell: Int, depth: Float)?
        for (index, position) in cells.enumerated() where candidates?.contains(index) ?? true {
            let seen = project(position)
            let reach = seen.scale * CGFloat(cellRadius)
            guard hypot(seen.point.x - point.x, seen.point.y - point.y) <= reach else { continue }
            if best.map({ seen.depth < $0.depth }) ?? true { best = (index, seen.depth) }
        }
        return best?.cell
    }

    /// Turns the camera onto the middle of `points` as they look from the
    /// current view, so a lopsided board sits centered on screen.
    func center(on points: [SIMD3<Float>]) {
        guard !points.isEmpty else { return }
        for _ in 0..<4 {
            let seen = points.map { project($0).point }
            let middle = CGPoint(x: ((seen.map(\.x).min() ?? 0) + (seen.map(\.x).max() ?? 0)) / 2,
                                 y: ((seen.map(\.y).min() ?? 0) + (seen.map(\.y).max() ?? 0)) / 2)
            let eye = eye, scale = Float(project(center).scale)
            center += (eye.right * Float(middle.x) + eye.up * Float(middle.y)) / scale
            aim()
        }
    }

    /// The camera distance, at the current yaw and pitch, that keeps every
    /// one of `points` inside the viewport with `margin` points to spare.
    func distance(fitting points: [SIMD3<Float>], margin: CGFloat) -> Float {
        let half = SIMD2<Float>(Float(size.width / 2 - margin), Float(size.height / 2 - margin))
        let original = view
        defer { view = original }
        func fits(_ distance: Float) -> Bool {
            view.distance = distance
            return points.allSatisfy { point in
                let seen = project(point)
                return seen.depth > 0.1 && abs(Float(seen.point.x)) <= half.x && abs(Float(seen.point.y)) <= half.y
            }
        }
        var low: Float = 0.5, high = max(view.distance, 1)
        for _ in 0..<40 where !fits(high) { high *= 1.5 }
        for _ in 0..<24 {
            let middle = (low + high) / 2
            if fits(middle) { high = middle } else { low = middle }
        }
        return high
    }

    // MARK: - Contents

    /// Puts `node` in `cell` (nil empties it). Animated, it drops in from above.
    func set(_ node: SCNNode?, at cell: Int, animated: Bool = false) {
        contents[cell]?.removeFromParentNode()
        contents[cell] = node
        guard let node else { return }
        node.simdPosition = cells[cell]
        world.addChildNode(node)
        guard animated, !isCalm else { return }
        node.simdPosition.y += T.dropHeight
        node.opacity = 0
        let fall = SCNAction.group([.move(to: SCNVector3(cells[cell]), duration: 0.22), .fadeIn(duration: 0.12)])
        fall.timingMode = .easeIn
        node.runAction(fall)
    }

    func content(at cell: Int) -> SCNNode? { contents[cell] }

    /// See-through stand-ins for a move: cell → node. Empty clears it.
    func showPreview(_ nodes: [Int: SCNNode]) {
        preview.childNodes.forEach { $0.removeFromParentNode() }
        preview.removeAllActions()
        preview.opacity = 0.6
        for (cell, node) in nodes {
            node.simdPosition = cells[cell]
            preview.addChildNode(node)
        }
        guard !nodes.isEmpty, !isCalm else { return }
        let pulse = SCNAction.sequence([.fadeOpacity(to: 0.35, duration: 0.5), .fadeOpacity(to: 0.7, duration: 0.5)])
        pulse.timingMode = .easeInEaseOut
        preview.runAction(.repeatForever(pulse))
    }

    // MARK: - Touch

    /// Starts tracking fingers; `location` maps a touch into this node.
    func touchesBegan(_ touches: Set<UITouch>, location: (UITouch) -> CGPoint) {
        for touch in touches { self.touches[touch] = location(touch) }
        spin = .zero
        if self.touches.count == 1 {
            tapStart = self.touches.values.first
        } else {
            tapStart = nil
            startPinch()
        }
    }

    func touchesMoved(_ touches: Set<UITouch>, location: (UITouch) -> CGPoint) {
        guard !touches.isEmpty else { return }
        if self.touches.count >= 2 {
            for touch in touches where self.touches[touch] != nil { self.touches[touch] = location(touch) }
            pinch()
            return
        }
        guard let touch = touches.first, let last = self.touches[touch] else { return }
        let now = location(touch)
        self.touches[touch] = now
        if let start = tapStart, hypot(now.x - start.x, now.y - start.y) < T.tapSlop { return }
        tapStart = nil
        let step = SIMD2<Float>(Float(now.x - last.x), Float(now.y - last.y)) * T.orbitPerPoint
        view.yaw -= step.x
        view.pitch -= step.y
        clampView()
        aim()
        let elapsed = Float(max(touch.timestamp - lastMove, 1.0 / 120))
        spin = lastMove > 0 && elapsed < 0.1 ? step / elapsed : .zero
        lastMove = touch.timestamp
    }

    /// Ends tracking; returns where a tap landed, when the gesture was one.
    func touchesEnded(_ touches: Set<UITouch>) -> CGPoint? {
        defer {
            for touch in touches { self.touches[touch] = nil }
            if self.touches.count < 2 { pinchStart = nil }
            if self.touches.isEmpty {
                tapStart = nil
                lastMove = 0
            }
        }
        if isCalm || touches.contains(where: { $0.timestamp - lastMove > 0.08 }) { spin = .zero }
        guard self.touches.count == 1, let tap = tapStart else { return nil }
        spin = .zero
        return tap
    }

    func touchesCancelled(_ touches: Set<UITouch>) {
        _ = touchesEnded(touches)
        spin = .zero
    }

    private func startPinch() {
        let points = Array(touches.values.prefix(2))
        guard points.count == 2 else { return }
        pinchStart = (hypot(points[0].x - points[1].x, points[0].y - points[1].y), view.distance)
    }

    private func pinch() {
        let points = Array(touches.values.prefix(2))
        guard points.count == 2, let start = pinchStart, start.distance > 1 else { return }
        let now = hypot(points[0].x - points[1].x, points[0].y - points[1].y)
        view.distance = start.zoom * Float(start.distance / max(now, 1))
        clampView()
        aim()
    }

    /// Lets a swipe coast to a stop.
    func update(elapsed: TimeInterval) {
        guard touches.isEmpty, simd_length(spin) > 0.01 else { return }
        let step = spin * Float(elapsed)
        view.yaw -= step.x
        view.pitch -= step.y
        clampView()
        aim()
        spin *= exp(-T.friction * Float(elapsed))
    }
}
