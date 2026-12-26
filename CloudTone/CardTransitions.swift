import SwiftUI

// A small, non-interactive zoom origin tracks the actual tap without enlarging
// the button's hit region. Keyboard and menu activations use the card center.
private struct CardOrigin<ID: Hashable>: ViewModifier {
    let id: ID
    let namespace: Namespace.ID
    @State private var tap: CGPoint?

    func body(content: Content) -> some View {
        content
            .simultaneousGesture(SpatialTapGesture().onEnded { tap = $0.location })
            .background {
                GeometryReader { proxy in
                    let size = proxy.size
                    let point = tap ?? CGPoint(x: size.width / 2, y: size.height / 2)
                    Color.clear
                        .frame(width: max(1, size.width * 0.52), height: max(1, size.height * 0.52))
                        .matchedTransitionSource(id: id, in: namespace)
                        .position(point)
                }.allowsHitTesting(false)
            }
    }
}

extension View {
    func cardOrigin<ID: Hashable>(_ id: ID, in namespace: Namespace.ID) -> some View {
        modifier(CardOrigin(id: id, namespace: namespace))
    }
}

// Each link gets a namespace so repeated playlists on separate shelves
// return to the same card that opened the detail page.
struct CardLink<Destination: View, Content: View>: View {
    @Namespace private var space
    @ViewBuilder let destination: () -> Destination
    @ViewBuilder let label: () -> Content

    var body: some View {
        NavigationLink {
            destination().navigationTransition(.zoom(sourceID: "card", in: space))
        } label: {
            label().contentShape(Rectangle()).cardOrigin("card", in: space)
        }
    }
}
