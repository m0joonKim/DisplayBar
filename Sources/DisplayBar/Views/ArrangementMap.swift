import DisplayKit
import SwiftUI

/// The displays as they stand beside each other. Drag one to move it, click
/// one to pick its tab.
struct ArrangementMap: View {
    @Environment(DisplayStore.self) private var store
    let selectedID: DisplayItem.ID
    let select: (DisplayItem.ID) -> Void
    @State private var drag: (id: DisplayItem.ID, offset: CGSize)?

    private let area = CGSize(width: 292, height: 120)

    var body: some View {
        let bounds = store.placedItems.map(\.frame).reduce(CGRect.null) { $0.union($1) }
        // Leaves a margin to drag into.
        let scale = min((area.width - 60) / max(bounds.width, 1), (area.height - 28) / max(bounds.height, 1))
        ZStack {
            if let landing = landing(scale: scale) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                    .frame(width: landing.width * scale, height: landing.height * scale)
                    .position(position(of: landing, in: bounds, scale: scale))
            }
            ForEach(store.placedItems) { item in
                let isDragged = drag?.id == item.id
                DisplayTile(item: item, isSelected: item.id == selectedID)
                    .frame(width: max(item.frame.width * scale - 2, 4), height: max(item.frame.height * scale - 2, 4))
                    .opacity(isDragged ? 0.8 : 1)
                    .position(position(of: item.frame, in: bounds, scale: scale))
                    .offset(isDragged ? drag?.offset ?? .zero : .zero)
                    .zIndex(isDragged ? 1 : 0)
                    .onTapGesture { select(item.id) }
                    .gesture(
                        DragGesture(minimumDistance: 3)
                            .onChanged { drag = (item.id, $0.translation) }
                            .onEnded { value in
                                let origin = target(of: item, moved: value.translation, scale: scale)
                                withAnimation(.snappy) {
                                    store.move(item, to: origin)
                                    drag = nil
                                }
                            }
                    )
            }
        }
        .frame(width: area.width, height: area.height)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    private func position(of frame: CGRect, in bounds: CGRect, scale: CGFloat) -> CGPoint {
        CGPoint(x: area.width / 2 + (frame.midX - bounds.midX) * scale,
                y: area.height / 2 + (frame.midY - bounds.midY) * scale)
    }

    private func target(of item: DisplayItem, moved offset: CGSize, scale: CGFloat) -> CGPoint {
        CGPoint(x: item.frame.minX + offset.width / scale, y: item.frame.minY + offset.height / scale)
    }

    /// Where the dragged display would go if let go now.
    private func landing(scale: CGFloat) -> CGRect? {
        guard let drag, let item = store.placedItems.first(where: { $0.id == drag.id }) else { return nil }
        return store.placement(moving: item, to: target(of: item, moved: drag.offset, scale: scale))?[item.id]
    }
}

private struct DisplayTile: View {
    let item: DisplayItem
    let isSelected: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(isSelected ? Color.accentColor : Color(nsColor: .systemGray).opacity(0.55))
            .overlay(alignment: .top) {
                // The menu bar, on the main display.
                if item.isMain { Rectangle().fill(.white.opacity(0.85)).frame(height: 4) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay {
                Text(verbatim: item.display.name)
                    .font(.system(size: 9, weight: .medium))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(.white)
                    .padding(3)
            }
            .contentShape(Rectangle())
            .help(item.display.name)
            .accessibilityLabel(item.display.name)
    }
}
