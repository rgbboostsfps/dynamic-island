import SwiftUI

/// An alert that has the island to itself.
struct AlertView: View {
    let model: IslandModel
    let alert: IslandAlert
    let layout: IslandLayout

    private var centerX: CGFloat { model.metrics.centerX }
    private var half: CGFloat { model.metrics.notch.width / 2 }

    var body: some View {
        ZStack {
            if alert.slot == .timerFinished {
                HStack(spacing: 12) {
                    Image(systemName: "timer").font(.system(size: 30, weight: .semibold)).foregroundStyle(.orange)
                    Text("Timer Done").font(.system(size: 20, weight: .semibold))
                    Spacer()
                    CircleButton(symbol: "xmark", label: "Dismiss", tint: .orange) {
                        model.update { $0.dismiss(.timerFinished) }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, model.metrics.notch.height + 6)
                .modifier(DetailPlacement(model: model, outline: layout.outline))
            } else {
                let side = layout.outline.trailing - half
                AlertIcon(alert: alert)
                    .font(.system(size: 16, weight: .semibold))
                    .position(x: centerX - half - 26, y: layout.stripMiddle)
                AlertValue(alert: alert)
                    .frame(width: side - 18)
                    .position(x: centerX + half + (side - 4) / 2, y: layout.stripMiddle)
            }
        }
        .foregroundStyle(.white)
    }
}

/// One line at the bottom of a larger layout, for an alert that must not close it.
struct AccessoryRow: View {
    let model: IslandModel
    let alert: IslandAlert
    let layout: IslandLayout

    var body: some View {
        HStack(spacing: 10) {
            AlertIcon(alert: alert).font(.system(size: 13, weight: .semibold)).frame(width: 24)
            if alert.slot == .timerFinished {
                Text("Timer Done").font(.system(size: 13, weight: .semibold))
                Spacer()
                Button("Dismiss") { model.update { $0.dismiss(.timerFinished) } }
                    .buttonStyle(.plain)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.orange)
            } else {
                if case .headphones(let name, _) = alert {
                    Text(name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                }
                if alert.slot != .level { Spacer() }
                AlertValue(alert: alert)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 30)
        .frame(width: layout.outline.width, height: IslandMetrics.accessoryHeight)
        .position(x: model.metrics.centerX, y: layout.outline.height - IslandMetrics.accessoryHeight / 2 - 8)
    }
}

private struct AlertIcon: View {
    let alert: IslandAlert

    var body: some View {
        switch alert {
        case .timerFinished: Image(systemName: "timer").foregroundStyle(.orange)
        case .lowBattery: Image(systemName: "battery.25percent").foregroundStyle(.red)
        case .volume(let level, let isMuted):
            Image(systemName: isMuted || level == 0 ? "speaker.slash.fill" : "speaker.wave.3.fill",
                  variableValue: level)
        case .brightness: Image(systemName: "sun.max.fill")
        case .headphones: Image(systemName: "airpods.pro")
        case .charging: Image(systemName: "battery.100percent.bolt").foregroundStyle(.green)
        case .unplugged(let percent): Image(systemName: batterySymbol(percent))
        }
    }
}

nonisolated func batterySymbol(_ percent: Int) -> String {
    switch percent {
    case ..<13: "battery.0percent"
    case ..<38: "battery.25percent"
    case ..<63: "battery.50percent"
    case ..<88: "battery.75percent"
    default: "battery.100percent"
    }
}

private struct AlertValue: View {
    let alert: IslandAlert

    var body: some View {
        Group {
            switch alert {
            case .timerFinished: EmptyView()
            case .volume(let level, let isMuted): LevelBar(level: isMuted ? 0 : level)
            case .brightness(let level): LevelBar(level: level)
            case .lowBattery(let percent): Text("\(percent)%").foregroundStyle(.red)
            case .charging(let percent): Text("\(percent)%").foregroundStyle(.green)
            case .unplugged(let percent): Text("\(percent)%")
            case .headphones(_, let battery?): Text("\(battery)%").foregroundStyle(.green)
            case .headphones(_, nil): Text("Connected").font(.system(size: 11, weight: .semibold))
            }
        }
        .font(.system(size: 13, weight: .semibold))
        .monospacedDigit()
        .lineLimit(1)
        .fixedSize(horizontal: alert.slot != .level, vertical: false)
    }
}

private struct LevelBar: View {
    let level: Double

    var body: some View {
        GeometryReader { proxy in
            Capsule().fill(.white.opacity(0.25))
                .overlay(alignment: .leading) {
                    Capsule().fill(.white).frame(width: proxy.size.width * min(max(level, 0), 1))
                }
                .clipShape(Capsule())
        }
        .frame(height: 6)
    }
}
