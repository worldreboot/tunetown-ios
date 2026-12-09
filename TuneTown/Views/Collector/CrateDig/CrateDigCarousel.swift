import SwiftUI

/// Flipping through a crate: the sleeves stand in a row, the one at the front faces you (with a
/// slight tilt) and the others lean away on either side. Drag to flip; it settles on the nearest
/// sleeve. Built on a drag gesture rather than iOS 17's scroll snapping so it runs on iOS 16.
struct CrateDigCarousel<Item: View>: View {
    let count: Int
    @Binding var index: Int
    var itemSize: CGFloat = 220
    @ViewBuilder let item: (_ index: Int, _ isCentred: Bool) -> Item

    /// How far a drag must go to move one sleeve.
    private let stepWidth: CGFloat = 80
    @State private var dragOffset: CGFloat = 0

    var body: some View {
        // Where the crate is between sleeves while dragging (index 3.4 = a bit past sleeve 3).
        let position = CGFloat(index) - dragOffset / stepWidth
        ZStack {
            ForEach(visibleIndices(around: position), id: \.self) { i in
                let distance = CGFloat(i) - position
                item(i, i == index)
                    .frame(width: itemSize, height: itemSize)
                    .rotation3DEffect(.degrees(angle(for: distance)), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
                    .scaleEffect(scale(for: distance))
                    .offset(x: xOffset(for: distance))
                    .brightness(-min(abs(Double(distance)), 3) * 0.08)
                    .zIndex(-Double(abs(distance)))
                    .onTapGesture { settle(on: i) }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: itemSize + 40)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 8)
                .onChanged { value in dragOffset = value.translation.width }
                .onEnded { value in
                    let steps = Int((-value.predictedEndTranslation.width / stepWidth).rounded())
                    settle(on: index + steps)
                }
        )
        .accessibilityElement(children: .contain)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: settle(on: index + 1)
            case .decrement: settle(on: index - 1)
            @unknown default: break
            }
        }
    }

    private func settle(on target: Int) {
        let clamped = min(max(target, 0), max(count - 1, 0))
        // Moving the index and clearing the drag in one animation keeps the crate from jumping.
        withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
            index = clamped
            dragOffset = 0
        }
    }

    private func visibleIndices(around position: CGFloat) -> [Int] {
        guard count > 0 else { return [] }
        let low = max(Int(position.rounded(.down)) - 5, 0)
        let high = min(Int(position.rounded(.up)) + 5, count - 1)
        return low <= high ? Array(low...high) : []
    }

    /// The front sleeve keeps a slight tilt; the rest lean away from the middle.
    private func angle(for distance: CGFloat) -> Double {
        let lean = Double(max(min(distance, 1), -1)) * -58
        let tilt = (1 - min(Double(abs(distance)), 1)) * -9
        return lean + tilt
    }

    private func scale(for distance: CGFloat) -> CGFloat {
        1 - min(abs(distance), 3) * 0.07
    }

    /// The front sleeve gets room; the leaning ones bunch up behind it like records in a crate.
    private func xOffset(for distance: CGFloat) -> CGFloat {
        let near = itemSize * 0.62
        let far = itemSize * 0.13
        let magnitude = abs(distance)
        let offset = magnitude <= 1 ? magnitude * near : near + (magnitude - 1) * far
        return distance < 0 ? -offset : offset
    }
}
