import SwiftUI

struct ProjectEditor: View {
    let store: Workspace
    var existing: Job?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var name = ""
    @State private var link = ""
    @State private var favorite = true
    @State private var error: String?
    @State private var shakeCount: CGFloat = 0
    @FocusState private var fieldFocus: Field?

    private enum Field { case link, name }

    var body: some View {
        FormSheet(title: existing == nil ? "添加项目" : "编辑项目") {
            VStack(alignment: .leading, spacing: 7) {
                Text("Jenkins 项目地址")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(KimoColor.fg)

                if existing == nil {
                    TextField("粘贴当前服务器的项目主页链接", text: $link)
                        .kimoFormInput(focused: fieldFocus == .link)
                        .focused($fieldFocus, equals: .link)
                        .onChange(of: link) { error = nil }
                        .modifier(ShakeEffect(animatableData: shakeCount))

                    if let error {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.circle.fill")
                                .font(.system(size: 12))
                            Text(error)
                                .lineLimit(1)
                                .help(error)
                        }
                        .foregroundStyle(KimoColor.red)
                        .font(.system(size: 12.5))
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    } else if let parsed = try? store.parseProject(link) {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(KimoColor.green)
                                .symbolEffect(.bounce, value: parsed.path)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("已识别项目 · \(parsed.name)")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(KimoColor.fg)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Text(parsed.path)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(KimoColor.sub)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .kimoPanel(cornerRadius: 8, accent: KimoColor.green)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    } else {
                        Text("示例  \(store.server?.address ?? "")/job/demo/")
                            .font(.system(size: 12))
                            .foregroundStyle(KimoColor.dim)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                } else {
                    Text(link)
                        .textSelection(.enabled)
                        .font(.system(size: 12.5, design: .monospaced))
                        .foregroundStyle(KimoColor.sub)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 11)
                        .frame(height: 36)
                        .background(KimoColor.inset, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(KimoColor.line, lineWidth: 1)
                        }
                        .help(link)
                }
            }
            .animation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion), value: error)
            .animation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion), value: (try? store.parseProject(link))?.path)

            VStack(alignment: .leading, spacing: 7) {
                Text("显示名称")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(KimoColor.fg)
                TextField("默认使用 Jenkins 项目名", text: $name)
                    .kimoFormInput(focused: fieldFocus == .name)
                    .focused($fieldFocus, equals: .name)
            }

            HStack {
                Text("加入菜单栏收藏")
                    .font(.system(size: 13.5))
                    .foregroundStyle(KimoColor.fg)
                Spacer()
                Toggle("", isOn: $favorite)
                    .labelsHidden()
                    .toggleStyle(KimoSwitchToggleStyle())
            }

            if existing != nil, let error {
                Text(error)
                    .font(.system(size: 12.5))
                    .foregroundStyle(KimoColor.red)
                    .lineLimit(2)
                    .help(error)
            }
        } actions: {
            Spacer()
            Button("取消") { dismiss() }
                .buttonStyle(KimoSecondaryButtonStyle(height: 33, horizontalPadding: 14))
                .keyboardShortcut(.cancelAction)
            Button(existing == nil ? "添加" : "保存", action: save)
                .buttonStyle(KimoPrimaryButtonStyle(height: 33, horizontalPadding: 16))
                .keyboardShortcut(.defaultAction)
                .disabled(link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .onAppear {
            if let p = existing?.project {
                name = p.name
                favorite = p.favorite
                link = store.server.map { p.address(on: $0) } ?? ""
                fieldFocus = .name
            } else {
                fieldFocus = .link
            }
        }
    }

    private func save() {
        do {
            var p = try store.parseProject(link, name: name)
            p.favorite = favorite
            if let existing {
                existing.project.name = p.name
                existing.project.favorite = p.favorite
                store.save()
            } else {
                try store.add(p)
            }
            KimoHaptics.action()
            dismiss()
        } catch {
            self.error = error.localizedDescription
            KimoHaptics.action()
            if !reduceMotion {
                withAnimation(.easeInOut(duration: 0.36)) {
                    shakeCount += 1
                }
            }
        }
    }
}
