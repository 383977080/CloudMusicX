import SwiftUI

// The actual label is the zoom source in both directions. NavigationLink
// owns the tap and the native zoom owns the interactive back gesture.
struct CardLink<Destination: View, Content: View>: View {
    @Namespace private var space
    @ViewBuilder let destination: () -> Destination
    @ViewBuilder let label: () -> Content

    var body: some View {
        NavigationLink {
            destination().navigationTransition(.zoom(sourceID: "card", in: space))
        } label: {
            label()
                .contentShape(Rectangle())
                .matchedTransitionSource(id: "card", in: space)
        }
    }
}
