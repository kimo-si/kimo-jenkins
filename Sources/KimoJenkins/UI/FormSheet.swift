import SwiftUI

struct FormSheet<Content: View, Actions: View>: View {
    let title: String
    var symbol: String = ""
    @ViewBuilder let content: Content
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 21, weight: .semibold))
                .tracking(-0.4)
                .foregroundStyle(KimoColor.fg)
                .padding(.horizontal, 25)
                .padding(.top, 22)
                .padding(.bottom, 16)

            VStack(alignment: .leading, spacing: 16) {
                content
            }
            .padding(.horizontal, 25)
            .padding(.bottom, 22)

            Rectangle()
                .fill(KimoColor.line)
                .frame(height: 1)
                .padding(.horizontal, 25)

            HStack(spacing: 10) {
                actions
            }
            .padding(.horizontal, 25)
            .padding(.vertical, 17)
        }
        .frame(width: 486)
        .background(KimoColor.sheetGradient)
    }
}

struct KimoFormInputStyle: ViewModifier {
    var focused: Bool

    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(.system(size: 13.5))
            .foregroundStyle(KimoColor.fg)
            .padding(.horizontal, 11)
            .frame(height: 36)
            .background(KimoColor.inset, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(focused ? KimoColor.blue : KimoColor.stroke, lineWidth: focused ? 1.5 : 1)
            }
    }
}

extension View {
    func kimoFormInput(focused: Bool) -> some View {
        modifier(KimoFormInputStyle(focused: focused))
    }
}
