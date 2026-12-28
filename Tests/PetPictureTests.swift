import Testing
import UIKit
@testable import SmallGame

struct PetPictureTests {
    /// At night the room swaps every hatched pet for its `_sleep` drawing; a
    /// form without one would show SpriteKit's red-cross placeholder all night.
    @Test(arguments: PetContent.forms.filter { $0.stage != .egg }.map(\.id))
    func everyHatchedFormHasASleepingPicture(form: String) {
        #expect(UIImage(named: PetContent.picture(form) + "_sleep") != nil)
    }

    /// A sick pet wears its `_sick` drawing and a cheer its `_happy` one,
    /// both edits of the form's own stand; a missing one shows a red cross.
    @Test(arguments: PetContent.forms.filter { $0.stage != .egg }.map(\.id))
    func everyHatchedFormHasSickAndHappyPictures(form: String) {
        #expect(UIImage(named: PetContent.picture(form) + "_sick") != nil)
        #expect(UIImage(named: PetContent.picture(form) + "_happy") != nil)
    }
}
