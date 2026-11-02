import Foundation
import Testing
@testable import SmallGame

/// Puppet Stage's battles: the turn of three, weapons that dull, the
/// turn's one potion, the retreat, and what each kind of move does.
struct PuppetsRulesTests {
    private typealias Rules = PuppetsRules

    private func monster(_ value: Int, _ id: String = "monster.fox") -> FieldCard {
        FieldCard(kind: .monster, id: id, value: value)
    }

    private func weapon(_ value: Int) -> FieldCard {
        FieldCard(kind: .weapon, id: PuppetsContent.weapon(for: value), value: value)
    }

    private func potion(_ value: Int) -> FieldCard {
        FieldCard(kind: .potion, id: PuppetsContent.potion(for: value), value: value)
    }

    private func silver(_ value: Int) -> FieldCard {
        FieldCard(kind: .silver, id: PuppetsContent.silverCoins, value: value)
    }

    private func battle(_ cards: [FieldCard], hp: Int = 20, deck: [String] = []) -> PuppetsBattle {
        PuppetsBattle(cards: cards, hp: hp, maxHp: 20, silver: 0, deck: deck, seed: 1)
    }

    private func index(of card: FieldCard, in battle: PuppetsBattle) throws -> Int {
        try #require(battle.table.firstIndex(of: card))
    }

    // MARK: - Turns

    /// Three of the four are taken; the fourth stays on the table and the
    /// next turn deals around it.
    @Test func turnTakesThreeAndKeepsTheFourth() {
        let cards = [silver(1), silver(2), silver(3), silver(4), silver(5), silver(6), silver(7), silver(8)]
        var fight = battle(cards)
        #expect(fight.table == Array(cards.prefix(4)))
        #expect(fight.remaining == 3)
        fight.take(0)
        fight.take(0)
        #expect(fight.turn == 1)
        fight.take(1)
        #expect(fight.turn == 2)
        #expect(fight.table == [silver(3), silver(5), silver(6), silver(7)])
        #expect(fight.silver == 1 + 2 + 4)
    }

    /// Once the deck runs out the last cards must all be taken, or the
    /// battle could never end.
    @Test func lastTurnTakesEverythingLeft() {
        var fight = battle([silver(1), silver(1), silver(1), silver(1), silver(1)])
        fight.take(0)
        fight.take(0)
        fight.take(0)
        #expect(fight.table.count == 2)
        #expect(fight.remaining == 2)
        fight.take(0)
        fight.take(0)
        #expect(fight.outcome == .won)
    }

    @Test func runningOutOfBloodLoses() {
        var fight = battle([monster(9), monster(9), silver(1), silver(1)], hp: 15)
        fight.take(0)
        #expect(fight.outcome == .ongoing)
        fight.take(0)
        #expect(fight.outcome == .lost)
        #expect(fight.take(0) == nil)
    }

    // MARK: - Monsters and weapons

    @Test func bareHandsTakeTheMonstersFullValue() {
        var fight = battle([monster(6), silver(1), silver(1), silver(1)])
        #expect(fight.take(0) == .fought(damage: 6, withWeapon: false, blocked: 0))
        #expect(fight.hp == 14)
    }

    /// A weapon takes its value off the blow, then only bites monsters
    /// weaker than the last one it felled.
    @Test func weaponsDullWithEveryKill() throws {
        var fight = battle([weapon(5), monster(7), monster(7), silver(1), monster(6), silver(1), silver(1)])
        fight.take(0)
        #expect(fight.take(0) == .fought(damage: 2, withWeapon: true, blocked: 0))
        #expect(fight.fighter.limit == 7)
        // Not weaker than 7: bare hands.
        #expect(fight.take(0) == .fought(damage: 7, withWeapon: false, blocked: 0))
        let six = try index(of: monster(6), in: fight)
        #expect(fight.take(six) == .fought(damage: 1, withWeapon: true, blocked: 0))
        #expect(fight.fighter.limit == 6)
    }

    /// A new weapon replaces the old one and comes in sharp.
    @Test func newWeaponReplacesTheBluntOne() {
        var fight = battle([weapon(3), monster(4), weapon(6), monster(8), silver(1)])
        fight.take(0)
        fight.take(0)
        fight.take(0)
        #expect(fight.fighter.weapon == 6)
        #expect(fight.fighter.limit == nil)
        #expect(fight.take(0) == .fought(damage: 2, withWeapon: true, blocked: 0))
    }

    // MARK: - Potions and silver

    /// Only the turn's first potion heals; the next turn's first heals again.
    @Test func onlyTheFirstPotionOfATurnHeals() {
        var fight = battle([potion(5), potion(5), silver(1), monster(1), potion(4), silver(1), silver(1)], hp: 10)
        #expect(fight.take(0) == .healed(5))
        #expect(fight.take(0) == .healed(0))
        fight.take(0)
        #expect(fight.hp == 15)
        let next = fight.table.firstIndex(of: potion(4)) ?? -1
        #expect(fight.take(next) == .healed(4))
    }

    @Test func potionsStopAtFullBlood() {
        var fight = battle([potion(6), silver(1), silver(1), silver(1)], hp: 18)
        #expect(fight.take(0) == .healed(2))
        #expect(fight.hp == 20)
    }

    @Test func everyPotionLiftsTheOnePotionRule() {
        var fight = battle([potion(3), potion(3), silver(1), silver(1)], hp: 10, deck: ["card.grass_jelly"])
        let played = fight.play(0)
        #expect(played)
        fight.take(0)
        fight.take(0)
        #expect(fight.hp == 10 + 1 + 3 + 3)
    }

    @Test func silverBonusRaisesEverySilverCard() {
        var fight = battle([silver(2), silver(3), monster(1), silver(1)], deck: ["card.rob_rich"])
        fight.play(0)
        fight.take(0)
        fight.take(0)
        #expect(fight.silver == 4 + 5)
    }

    // MARK: - Retreat

    /// A retreat slides the table under the deck; it can't follow another
    /// retreat, even with a spare one, but can after a turn played.
    @Test func retreatCantRunTwoTurnsInARow() {
        let cards = (1...12).map { silver($0) }
        var fight = battle(cards, deck: ["card.climb_tree"])
        fight.play(0)
        #expect(fight.retreatsLeft == 2)
        let retreated = fight.retreat()
        #expect(retreated)
        #expect(fight.table == Array(cards[4..<8]))
        #expect(fight.pile.suffix(4) == Array(cards.prefix(4)))
        #expect(!fight.canRetreat)
        let again = fight.retreat()
        #expect(!again)
        fight.take(0)
        fight.take(0)
        fight.take(0)
        #expect(fight.canRetreat)
        let later = fight.retreat()
        #expect(later)
        #expect(fight.retreatsLeft == 0)
    }

    @Test func retreatOnlyBeforeTakingAnything() {
        var fight = battle((1...12).map { silver($0) })
        fight.take(0)
        #expect(!fight.canRetreat)
    }

    // MARK: - Skills

    @Test func skillsCostInnerStrength() {
        var fight = battle([monster(5), monster(5), monster(5), monster(5), silver(1)],
                           deck: ["card.hot_oil", "card.chain_palm"])
        #expect(fight.qi == 3)
        let played = fight.play(0)
        #expect(played)
        #expect(fight.qi == 1)
        #expect(!fight.canPlay(0))
    }

    @Test func weakenHitsOnlyTheNextMonster() {
        var fight = battle([monster(5), monster(5), silver(1), silver(1), silver(1)], deck: ["card.stove_ash"])
        fight.play(0)
        #expect(fight.take(0) == .fought(damage: 2, withWeapon: false, blocked: 0))
        #expect(fight.take(0) == .fought(damage: 5, withWeapon: false, blocked: 0))
    }

    /// The combo grows with every move already made this turn.
    @Test func comboCountsTheTurnsEarlierMoves() {
        var fight = battle([monster(9), silver(1), silver(1), silver(1), silver(1)],
                           deck: ["card.feint", "card.swallow_dive"])
        let feint = fight.hand.firstIndex(of: "card.feint") ?? 0
        fight.play(feint)
        fight.play(0)
        // Feint 2, then the dive's 2 + 1 for the feint before it.
        #expect(fight.take(0) == .fought(damage: 9 - 2 - 3, withWeapon: false, blocked: 0))
    }

    @Test func skipTakesOneCardFewer() {
        var fight = battle((1...8).map { silver($0) }, deck: ["card.hide_quilt"])
        fight.play(0)
        #expect(fight.remaining == 2)
        fight.take(0)
        fight.take(0)
        #expect(fight.turn == 2)
        #expect(fight.table.count == 4)
    }

    /// Slay fells the weakest monster it can reach, and that counts as one
    /// of the turn's cards.
    @Test func slayFellsTheWeakestMonster() {
        var fight = battle([monster(6), monster(3), monster(8), silver(1), silver(1)], deck: ["card.rope_basket"])
        #expect(fight.slayTarget(4) == 1)
        fight.play(0)
        #expect(fight.table == [monster(6), monster(8), silver(1)])
        #expect(fight.remaining == 2)
        #expect(fight.hp == 20)
    }

    @Test func slayNeedsAWeakEnoughMonster() {
        let fight = battle([monster(6), monster(7), silver(1), silver(1)], deck: ["card.rope_basket"])
        #expect(!fight.canPlay(0))
    }

    @Test func shieldAbsorbsDamage() {
        var fight = battle([monster(3), monster(5), silver(1), silver(1)], deck: ["card.play_dead"])
        fight.play(0)
        #expect(fight.take(0) == .fought(damage: 0, withWeapon: false, blocked: 3))
        #expect(fight.take(0) == .fought(damage: 4, withWeapon: false, blocked: 1))
    }

    @Test func honeAndSharpenNeedAWeapon() {
        var fight = battle([weapon(3), monster(5), monster(5), silver(1), silver(1)], deck: ["card.sword_wind"])
        #expect(!fight.canPlay(0))
        fight.take(0)
        fight.take(0)
        #expect(fight.fighter.limit == 5)
        #expect(fight.canPlay(0))
        fight.play(0)
        #expect(fight.fighter.limit == nil)
        #expect(fight.fighter.weapon == 4)
        #expect(fight.take(0) == .fought(damage: 1, withWeapon: true, blocked: 0))
    }

    /// A move that draws only draws what's left in the draw pile; it never
    /// shuffles itself back in, which would make a free draw loop forever.
    @Test func drawingNeverReshufflesMidTurn() {
        var fight = battle((1...8).map { silver($0) }, deck: ["card.steady_breath"])
        fight.play(0)
        #expect(fight.hand.isEmpty)
        #expect(fight.qi == 4)
        fight.take(0)
        fight.take(0)
        fight.take(0)
        // The turn's own draw does bring it back.
        #expect(fight.hand == ["card.steady_breath"])
    }
}
