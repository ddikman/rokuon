import DesignSystem
import SwiftUI

/// The card that asks whether Rokuon should open one format's files by default: the offer's question, a line that says
/// it is optional, and the two answers.
///
/// It holds no state, and neither button closes it. The window shows it while the offer is the current one, and an
/// answer takes the offer away there. It appears and goes without an animation.
struct DefaultAppOfferNotice: View {
    let offer: DefaultAppOffer
    let onSwitch: () -> Void
    let onLeave: () -> Void

    var body: some View {
        ChoiceNotice(
            title: offer.title,
            message: "Completely optional: Rokuon works the same either way. macOS may ask you to confirm.",
            primaryTitle: "Switch default",
            secondaryTitle: "Leave as is",
            onPrimary: onSwitch,
            onSecondary: onLeave,
        )
    }
}
