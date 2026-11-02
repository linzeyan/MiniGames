import Foundation

/// What everything costs for this save, and buying it. A price of nil means
/// there's nothing left to buy.
nonisolated extension BeetlesSave {
    typealias Line = BeetlesRules.Line

    var hatchCost: Int { BeetlesRules.hatchCost(level: hatchLevel) }

    func levelCost(_ line: Line) -> Double { BeetlesRules.levelCost(self.line(line).level) }

    /// Nil at the last tier.
    func evolveCost(_ line: Line) -> Double? {
        let next = self.line(line).tier + 1
        return next > BeetlesRules.tiers ? nil : BeetlesRules.evolveCost(toTier: next)
    }

    /// The stage this run still has to reach before the line's next tier.
    func evolveLock(_ line: Line) -> Int? {
        let next = self.line(line).tier + 1
        guard next <= BeetlesRules.tiers else { return nil }
        let needed = BeetlesRules.evolveStage(toTier: next)
        return runBest >= needed ? nil : needed
    }

    /// Nil once the line is favored.
    func favorCost(_ line: Line) -> Double? {
        guard self.line(line).weight < BeetlesRules.favoredWeight else { return nil }
        let favored = Line.allCases.filter { self.line($0).weight >= BeetlesRules.favoredWeight }.count
        return BeetlesRules.favorCost(alreadyFavored: favored)
    }

    /// Nil once a beetle takes one tap.
    var hatchUpgradeCost: Double? {
        hatchLevel >= BeetlesRules.maxHatchLevel ? nil : BeetlesRules.hatchUpgradeCost(level: hatchLevel)
    }

    /// Sap this run would emerge with; 0 before stage 40.
    var sapOnEmerging: Int { BeetlesRules.sapGain(runBest: runBest) }

    mutating func levelUp(_ line: Line) -> Bool {
        pay(levelCost(line)) { $0.lines[line.rawValue]?.level += 1 }
    }

    mutating func evolve(_ line: Line) -> Bool {
        guard let cost = evolveCost(line), evolveLock(line) == nil else { return false }
        return pay(cost) { $0.lines[line.rawValue]?.tier += 1 }
    }

    mutating func favor(_ line: Line) -> Bool {
        guard let cost = favorCost(line) else { return false }
        return pay(cost) { $0.lines[line.rawValue]?.weight = BeetlesRules.favoredWeight }
    }

    mutating func upgradeHatch() -> Bool {
        guard let cost = hatchUpgradeCost else { return false }
        return pay(cost) { $0.hatchLevel += 1 }
    }

    private mutating func pay(_ cost: Double, for change: (inout BeetlesSave) -> Void) -> Bool {
        guard honey >= cost else { return false }
        honey -= cost
        change(&self)
        return true
    }
}
