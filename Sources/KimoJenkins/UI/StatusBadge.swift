import SwiftUI

struct StatusBadge: View {
    var job: Job? = nil
    var build: Build?
    var compact = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var statusKey: String {
        build?.status ?? (job?.busy == true ? "RUNNING" : job?.current?.status) ?? ""
    }

    private var value: (symbol: String, label: String, color: Color, isRunning: Bool) {
        switch statusKey {
        case "SUCCESS": return ("checkmark.circle", "构建成功", KimoColor.green, false)
        case "FAILURE": return ("xmark.circle", "构建失败", KimoColor.red, false)
        case "RUNNING":
            let queued = build == nil && job?.number == nil
            return (queued ? "clock" : "circle.fill", queued ? "排队中" : "构建中", KimoColor.blue, !queued)
        case "UNSTABLE": return ("exclamationmark.triangle", "不稳定", KimoColor.amber, false)
        case "ABORTED": return ("stop.circle", "已停止", KimoColor.dim, false)
        default: return ("shippingbox", statusKey.isEmpty ? "暂无构建" : statusKey, KimoColor.dim, false)
        }
    }

    var body: some View {
        let info = value
        if compact {
            Group {
                if info.isRunning {
                    PulseDot(color: info.color, size: 6.5)
                        .frame(width: 15, height: 15)
                } else {
                    Image(systemName: info.symbol)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(info.color)
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .help(info.label)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(info.label)
        } else {
            HStack(spacing: 6) {
                if info.isRunning {
                    PulseDot(color: info.color, size: 6.5)
                        .frame(width: 14, height: 14)
                } else {
                    Image(systemName: info.symbol)
                        .font(.system(size: 13, weight: .medium))
                        .symbolEffect(.bounce, value: statusKey)
                        .contentTransition(.symbolEffect(.replace))
                }
                Text(info.label)
                    .font(.system(size: 12.5, weight: .semibold))
                    .contentTransition(.opacity)
            }
            .foregroundStyle(info.color)
            .padding(.horizontal, 9.5)
            .frame(height: 25)
            .background(info.color.opacity(0.115), in: .capsule)
            .animation(KimoMotion.resolve(KimoMotion.snappy, reduceMotion: reduceMotion), value: statusKey)
            .help(info.label)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(info.label)
        }
    }
}
