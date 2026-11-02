import Testing
@testable import SmallGame

struct IdleNumberTests {
    /// Below 1000 the player sees the exact count, no suffix.
    @Test func smallNumbersAreWhole() {
        #expect(IdleNumber.format(0) == "0")
        #expect(IdleNumber.format(7) == "7")
        #expect(IdleNumber.format(999) == "999")
        #expect(IdleNumber.format(999.4) == "999")
    }

    /// Three significant digits, whatever the tier.
    @Test func threeSignificantDigits() {
        #expect(IdleNumber.format(1000) == "1.00K")
        #expect(IdleNumber.format(1234) == "1.23K")
        #expect(IdleNumber.format(12_345) == "12.3K")
        #expect(IdleNumber.format(123_456) == "123K")
        #expect(IdleNumber.format(45.6e6) == "45.6M")
        #expect(IdleNumber.format(1e9) == "1.00B")
        #expect(IdleNumber.format(2.5e12) == "2.50T")
    }

    /// Rounding up never shows four digits: it moves to the next suffix.
    @Test func roundingCarriesIntoTheNextTier() {
        #expect(IdleNumber.format(999.5) == "1.00K")
        #expect(IdleNumber.format(999_499) == "999K")
        #expect(IdleNumber.format(999_500) == "1.00M")
        #expect(IdleNumber.format(999.96e12) == "1.00aa")
    }

    /// After T the suffixes run aa … az, ba …, so later always reads bigger.
    @Test func letterSuffixesFollowT() {
        #expect(IdleNumber.format(1e15) == "1.00aa")
        #expect(IdleNumber.format(789e15) == "789aa")
        #expect(IdleNumber.format(1e18) == "1.00ab")
        #expect(IdleNumber.format(1e90) == "1.00az")
        #expect(IdleNumber.format(1e93) == "1.00ba")
        #expect(IdleNumber.format(1e300) == "1.00dr")
    }

    @Test func negativesKeepTheirSign() {
        #expect(IdleNumber.format(-5) == "-5")
        #expect(IdleNumber.format(-1234) == "-1.23K")
        #expect(IdleNumber.format(-0.2) == "0")
    }
}
