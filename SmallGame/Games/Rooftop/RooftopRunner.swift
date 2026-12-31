import Foundation

extension RooftopRules {
    enum Event: Equatable {
        case jumped
        case kicked
        case bounced
        case landed
        case slid
        case stumbled(Int)
        case bumped
        case clung
        case fell
    }

    struct Runner: Equatable {
        var x: Double
        var y: Double
        var vx: Double
        var vy = 0.0
        var isGrounded = true
        var airTime = 0.0
        var jumped = false
        var holding = false
        var holdLeft = 0.0
        var slideLeft = 0.0
        var clingLeft = 0.0
        var clungWall: Double?
        var stumbleLeft = 0.0
        var pressAge: Double?
        var pressReleased = false
        var bufferLeft = 0.0
        var slideOnLanding = false
        var againstWall = false
        var isFallen = false
        /// Spring Legs: one more jump in mid-air before the next landing.
        var hasSpringLegs = false
        var jumpedInAir = false

        init(x: Double, y: Double, speed: Double) {
            self.x = x
            self.y = y
            vx = speed
        }

        var isSliding: Bool { slideLeft > 0 }
        var isClinging: Bool { clingLeft > 0 }
        var isStumbling: Bool { stumbleLeft > 0 }
        var height: Double { isSliding ? slideHeight : standHeight }
        var front: Double { x + width / 2 }
    }
}

extension RooftopRules.Runner {
    typealias Rules = RooftopRules

    mutating func press(_ events: inout [Rules.Event]) {
        guard !isFallen else { return }
        holding = true
        if isClinging {
            kick(&events)
            return
        }
        pressAge = 0
        pressReleased = false
    }

    mutating func release() {
        holding = false
        if pressAge != nil {
            pressReleased = true
        }
    }

    mutating func swipeDown(_ events: inout [Rules.Event]) {
        guard !isFallen else { return }
        pressAge = nil
        holding = false
        bufferLeft = 0
        if isClinging {
            clingLeft = 0
        } else if isGrounded {
            if !isSliding { events.append(.slid) }
            slideLeft = Rules.slideTime
        } else {
            vy = min(vy, -Rules.fastFallSpeed)
            holdLeft = 0
            slideOnLanding = true
        }
    }

    mutating func tickTimers(_ events: inout [Rules.Event]) {
        let dt = Rules.step
        stumbleLeft = max(0, stumbleLeft - dt)
        bufferLeft = max(0, bufferLeft - dt)
        if isSliding { slideLeft = max(0, slideLeft - dt) }
        if isClinging {
            clingLeft = max(0, clingLeft - dt)
        } else if !isGrounded {
            airTime += dt
        }
        guard let age = pressAge else { return }
        if age + dt >= Rules.tapDelay || pressReleased {
            pressAge = nil
            jumpOrBuffer(&events)
        } else {
            pressAge = age + dt
        }
    }

    private mutating func jumpOrBuffer(_ events: inout [Rules.Event]) {
        if isClinging {
            kick(&events)
        } else if isGrounded || (!jumped && airTime <= Rules.coyoteTime + Rules.tapDelay) {
            jump(&events)
        } else if hasSpringLegs, !jumpedInAir {
            jumpedInAir = true
            jump(&events)
        } else {
            bufferLeft = Rules.bufferTime - Rules.tapDelay
        }
    }

    mutating func jump(_ events: inout [Rules.Event]) {
        vy = Rules.jumpSpeed
        takeOff()
        events.append(.jumped)
    }

    private mutating func kick(_ events: inout [Rules.Event]) {
        vy = Rules.kickSpeed
        vx = Rules.kickForward
        clingLeft = 0
        takeOff()
        events.append(.kicked)
    }

    private mutating func takeOff() {
        isGrounded = false
        jumped = true
        airTime = 0
        holdLeft = holding ? Rules.holdTime : 0
        slideLeft = 0
        bufferLeft = 0
        againstWall = false
    }

    mutating func run(toward target: Double, onSlope: Bool) {
        let dt = Rules.step
        guard isGrounded else { return }
        if onSlope {
            vx = min(Rules.speedCap, vx + Rules.slopeAcceleration * dt)
        } else if vx < target {
            vx = min(target, vx + Rules.acceleration * dt)
        } else {
            vx = max(target, vx - Rules.slowDown * dt)
        }
    }

    mutating func fall() {
        guard !isGrounded, !isClinging else { return }
        if holding, holdLeft > 0, vy > 0 {
            holdLeft = max(0, holdLeft - Rules.step)
        } else {
            holdLeft = holding ? holdLeft : 0
            vy -= Rules.gravity * Rules.step
        }
    }

    mutating func land(on height: Double, bouncy: Bool, _ events: inout [Rules.Event]) {
        y = height
        vy = 0
        isGrounded = true
        airTime = 0
        jumped = false
        jumpedInAir = false
        clungWall = nil
        holdLeft = 0
        events.append(.landed)
        if bouncy {
            vy = Rules.bounceSpeed
            takeOff()
            slideOnLanding = false
            events.append(.bounced)
            return
        }
        if slideOnLanding {
            slideOnLanding = false
            slideLeft = Rules.slideTime
            events.append(.slid)
        }
        if bufferLeft > 0 {
            jump(&events)
        }
    }

    mutating func meetWall(at wall: Double, top: Double, _ events: inout [Rules.Event]) -> Bool {
        let climb = top - y
        if isGrounded, climb <= Rules.stepUp {
            y = top
            return false
        }
        if !isGrounded, !isClinging, climb <= Rules.mantle {
            land(on: top, bouncy: false, &events)
            return false
        }
        x = wall - Rules.width / 2
        if isGrounded {
            vx = 0
            if !againstWall {
                againstWall = true
                stumbleLeft = Rules.stumbleTime
                events.append(.bumped)
            }
        } else if clungWall != wall, !isClinging {
            clungWall = wall
            clingLeft = Rules.clingTime
            vx = 0
            vy = 0
            holdLeft = 0
            events.append(.clung)
        }
        return true
    }

    mutating func stumble(_ id: Int, _ events: inout [Rules.Event]) {
        vx = max(min(vx, Rules.stumbleFloor), vx * Rules.stumbleFactor)
        stumbleLeft = Rules.stumbleTime
        events.append(.stumbled(id))
    }
}
