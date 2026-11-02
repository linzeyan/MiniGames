import SpriteKit

/// `-pet.demo YES`: the balance tests' good owner (PetBot) playing on
/// screen — it turns the capsule, does the chores, plays the two little
/// games and fights, looking in again every two hours of game time.
extension PetScene {
    /// The demo trains a different ability for each pet it raises, so a run
    /// of demos fills the book.
    private var demoPlan: PetBot.Plan {
        PetBot.Plan(trainings: 2, fights: 2,
                    favorite: PetContent.Stat.allCases[save.raised % PetContent.Stat.allCases.count])
    }

    /// One move of the bot; returns how long to wait before the next.
    func demoStep(now: TimeInterval) -> TimeInterval {
        switch screen {
        case .room:
            return demoInRoom()
        case .feed:
            handle(.meal)
        case .trainPick:
            handle(.stat(demoPlan.favorite))
        case .training:
            // Stops somewhere along the swing, like a player would.
            if now - needleStart > 0.6 + rng.unit() * 1.4 { handle(.stopNeedle) }
            return 0.1
        case .playing:
            handle(.guess(left: rng.unit() < 0.5))
        case .arena:
            guard let battle else {
                handle(.leaveArena)
                return T.demoStep
            }
            if !boutStarted {
                handle(.startBout)
            } else if battle.won == nil {
                let moves = battle.pet.moves
                handle(.move(moves[Int(rng.unit() * Double(moves.count)) % moves.count]))
            } else {
                handle(.leaveArena)
                return 1.2
            }
        case .release:
            handle(.confirmRelease)
        case .dex:
            handle(.close)
        }
        return T.demoStep
    }

    private func demoInRoom() -> TimeInterval {
        let now = clock()
        guard let step = PetBot.next(save.pet, daytime: daytime, visit: demoVisit, plan: demoPlan) else {
            if now.timeIntervalSince(demoVisitStart) > T.demoVisit {
                demoVisit = PetBot.Visit()
                demoVisitStart = now
            }
            // A night of a sleeping pet in the dark is nothing to watch: the
            // demo skips to the morning.
            if daytime.isAsleep, save.pet.lightsOff {
                skipped += PetRules.nextFlip(after: now, calendar: calendar).timeIntervalSince(now)
                return 1
            }
            // A legend that has done its rounds goes home to the mountains,
            // so the demo goes on to the next capsule.
            if save.pet.stage == .legend, save.pet.stageAge > PetTuning.teenDays {
                handle(.release)
                return 1.5
            }
            return 0.5
        }
        demoVisit.count(step)
        switch step {
        case .spin:
            handle(.spin)
            demoVisitStart = now
            return 2
        case .train:
            handle(.care(.train))
        case .care(let action):
            handle(.care(action))
        }
        return T.demoStep
    }
}
