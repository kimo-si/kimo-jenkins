import SwiftUI

/// Keep the window anchor and the controls stationary as the list changes.
struct SelectionPanel<Header: View, Content: View, Footer: View>: View {
    var width: CGFloat = 352
    var height: CGFloat = 356
    @ViewBuilder let header: Header
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            Rectangle()
                .fill(KimoColor.line)
                .frame(height: 1)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Rectangle()
                .fill(KimoColor.line)
                .frame(height: 1)
            footer
                .font(.system(size: 12))
                .foregroundStyle(KimoColor.dim)
                .frame(maxWidth: .infinity, minHeight: 38)
                .padding(.horizontal, 14)
        }
        .frame(width: width, height: height)
    }
}
