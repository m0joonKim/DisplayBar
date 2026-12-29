import SwiftUI

/// A section title, as in Control Center.
struct SectionTitle: View {
    let text: LocalizedStringKey

    init(_ text: LocalizedStringKey) { self.text = text }

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
    }
}

extension AnyTransition {
    /// Reveals a view from its top edge down, fading it in; it doesn't
    /// move, so it never passes over what's above it.
    static var unroll: AnyTransition {
        .modifier(active: Unroll(progress: 0), identity: Unroll(progress: 1))
    }
}

private struct Unroll: ViewModifier {
    let progress: CGFloat

    func body(content: Content) -> some View {
        content
            .mask(alignment: .top) {
                Rectangle().scaleEffect(x: 1, y: progress, anchor: .top)
            }
            .opacity(progress)
    }
}
