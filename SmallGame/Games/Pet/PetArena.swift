import Foundation

/// The temple-square arena: a ladder of opponents, the Nth as strong as the
/// shared difficulty curve says, fought in turns of rock-paper-scissors.
/// A strike beats a special (it interrupts the charge), a guard beats a
/// strike (it blocks and hits back), a special beats a guard (it breaks
/// through). Abilities set the numbers: power the blows, stamina the
/// health, speed who strikes first, wit how hard a special lands.
nonisolated enum PetArena {
    enum Move: String, CaseIterable {
        case strike, block, special
    }

    struct Fighter: Equatable {
        let form: String
        let maxHp: Int
        var hp: Int
        let attack: Int
        let speed: Int
        /// A special's multiplier, 2…3.
        let special: Double
        var charge: Int

        var canSpecial: Bool { charge >= PetArena.chargeCost }
        var moves: [Move] { canSpecial ? Move.allCases : [.strike, .block] }
    }

    struct Hit: Equatable {
        let byPet: Bool
        let damage: Int
        let move: Move
    }

    struct Turn: Equatable {
        let petMove: Move
        let foeMove: Move
        let hits: [Hit]
    }

    static let chargeCost = 2
    static let maxCharge = 3
    static let maxTurns = 30
    /// Multipliers: a guarded strike gets a little through and is hit back;
    /// a strike that interrupts a special lands harder.
    static let guarded = 0.3
    static let counter = 0.6
    static let interrupt = 1.5

    /// Each stage stands this much taller in every ability.
    static func stageBonus(_ stage: PetContent.Stage) -> Int {
        switch stage {
        case .egg, .baby, .child: 0
        case .teen: 6
        case .legend: 14
        }
    }

    static func fighter(_ pet: PetState) -> Fighter {
        let bonus = stageBonus(pet.stage)
        func ability(_ stat: PetContent.Stat) -> Int { pet.stat(stat) + bonus }
        let hp = 30 + 4 * ability(.stamina)
        return Fighter(form: pet.form, maxHp: hp, hp: hp, attack: 6 + ability(.power), speed: ability(.speed),
                       special: 2 + min(1, Double(ability(.wit)) / 30), charge: 0)
    }

    /// The Nth opponent's ability level: nothing for the first dozen, 5.7 by
    /// the 40th (a teen starts at 6 plus what it trained), 44 by the 200th,
    /// 75 from the 400th.
    static func level(_ number: Int) -> Double {
        DifficultyCurve.value(at: number, from: -2, to: 75)
    }

    /// Opponents differ in build — one hits hard, the next is quick — but
    /// every one adds up to its level.
    static func opponent(_ number: Int) -> Fighter {
        var rng = SeededRandom(seed: UInt64(number) &* 0x9E37_79B9 &+ 17)
        let weights = PetContent.Stat.allCases.map { _ in 0.8 + 0.4 * rng.unit() }
        let scale = 4 / weights.reduce(0, +)
        let level = level(number)
        let ability = Dictionary(uniqueKeysWithValues: zip(PetContent.Stat.allCases,
                                                           weights.map { max(0, Int((level * $0 * scale).rounded())) }))
        let hp = 20 + 4 * (ability[.stamina] ?? 0)
        return Fighter(form: PetContent.opponentForm(number), maxHp: hp, hp: hp, attack: 3 + (ability[.power] ?? 0),
                       speed: ability[.speed] ?? 0, special: 2 + min(1, Double(ability[.wit] ?? 0) / 30), charge: 0)
    }

    struct Battle {
        let number: Int
        var pet: Fighter
        var foe: Fighter
        var turn = 0
        /// Set when it's over: true when the pet won.
        var won: Bool?
        private var rng: SeededRandom
        private var lastPetMove: Move?

        init(pet: PetState, number: Int, seed: UInt64) {
            self.number = number
            self.pet = PetArena.fighter(pet)
            self.foe = PetArena.opponent(number)
            rng = SeededRandom(seed: seed)
        }

        /// One turn: both moves at once, then the blows in speed order.
        mutating func play(_ move: Move) -> Turn {
            let petMove = pet.moves.contains(move) ? move : .strike
            let foeMove = chooseFoeMove()
            lastPetMove = petMove
            var hits = PetArena.exchange(pet: pet, petMove: petMove, foe: foe, foeMove: foeMove)
            if petMove == .special { pet.charge -= PetArena.chargeCost }
            if foeMove == .special { foe.charge -= PetArena.chargeCost }
            var landed: [Hit] = []
            for hit in hits where pet.hp > 0 && foe.hp > 0 {
                if hit.byPet { foe.hp = max(0, foe.hp - hit.damage) } else { pet.hp = max(0, pet.hp - hit.damage) }
                landed.append(hit)
            }
            hits = landed
            pet.charge = min(PetArena.maxCharge, pet.charge + 1)
            foe.charge = min(PetArena.maxCharge, foe.charge + 1)
            turn += 1
            if foe.hp == 0 || pet.hp == 0 {
                won = foe.hp == 0
            } else if turn >= PetArena.maxTurns {
                won = Double(pet.hp) / Double(pet.maxHp) > Double(foe.hp) / Double(foe.maxHp)
            }
            return Turn(petMove: petMove, foeMove: foeMove, hits: hits)
        }

        /// Early opponents choose blindly; further up the ladder they more
        /// and more often answer the pet's last move with its counter.
        private mutating func chooseFoeMove() -> Move {
            let reads = 0.6 * DifficultyCurve.progress(level: number)
            if let last = lastPetMove, rng.unit() < reads {
                switch last {
                case .strike: return .block
                case .block: return foe.canSpecial ? .special : .strike
                case .special: return .strike
                }
            }
            if foe.canSpecial, rng.unit() < 0.5 { return .special }
            return rng.unit() < 0.6 ? .strike : .block
        }

        /// A player who taps at random.
        mutating func randomMove() -> Move {
            let moves = pet.moves
            return moves[Int(rng.unit() * Double(moves.count)) % moves.count]
        }
    }

    /// Who hits whom, before health is applied (a knockout stops the rest).
    static func exchange(pet: Fighter, petMove: Move, foe: Fighter, foeMove: Move) -> [Hit] {
        func hit(_ byPet: Bool, _ times: Double, _ move: Move) -> Hit {
            let attacker = byPet ? pet : foe
            return Hit(byPet: byPet, damage: max(1, Int((Double(attacker.attack) * times).rounded())), move: move)
        }
        let petFirst = pet.speed >= foe.speed
        switch (petMove, foeMove) {
        case (.strike, .strike):
            return petFirst ? [hit(true, 1, .strike), hit(false, 1, .strike)]
                            : [hit(false, 1, .strike), hit(true, 1, .strike)]
        case (.special, .special):
            let both = [hit(true, pet.special, .special), hit(false, foe.special, .special)]
            return petFirst ? both : both.reversed()
        case (.strike, .block): return [hit(true, guarded, .strike), hit(false, counter, .block)]
        case (.block, .strike): return [hit(false, guarded, .strike), hit(true, counter, .block)]
        case (.special, .block): return [hit(true, pet.special, .special)]
        case (.block, .special): return [hit(false, foe.special, .special)]
        case (.strike, .special): return [hit(true, interrupt, .strike)]
        case (.special, .strike): return [hit(false, interrupt, .strike)]
        case (.block, .block): return []
        }
    }

    /// A whole bout with the pet's moves picked at random; true when it won.
    static func autoplay(_ pet: PetState, number: Int, seed: UInt64) -> Bool {
        var battle = Battle(pet: pet, number: number, seed: seed)
        while battle.won == nil {
            let move = battle.randomMove()
            _ = battle.play(move)
        }
        return battle.won ?? false
    }
}
