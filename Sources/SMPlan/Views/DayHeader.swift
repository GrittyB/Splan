// DayHeader.swift — 顶部日期/时间/导航栏（SPEC §7.1 + day-range 编辑）
import SwiftUI
import AppKit

/// 顶部标题栏：SM Plan logo · 日期标签(今/昨/明) · 时间范围 · 当前时钟 · 导航。
struct DayHeader: View {
    @Environment(AppState.self) private var appState

    /// 是否展示 day-range 编辑气泡。
    @State private var showRangeEditor = false

    var body: some View {
        HStack(spacing: 10) {
            // Logo
            Image(systemName: "calendar.badge.clock")
                .font(.title3)
                .foregroundStyle(Color.accentColor)
            Text("SM Plan")
                .font(.headline)

            Divider().frame(height: 18).padding(.horizontal, 2)

            // 日期 + 相对标签
            HStack(spacing: 6) {
                Text(formattedDate())
                    .monospacedDigit()
                if let relativeTag {
                    Text(relativeTag)
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(
                            RoundedRectangle(cornerRadius: 4)
                                .fill(relativeTagTint.opacity(0.2))
                        )
                        .foregroundStyle(relativeTagTint)
                }
            }

            // 时间范围按钮
            Button(action: { showRangeEditor.toggle() }) {
                HStack(spacing: 4) {
                    Image(systemName: "clock")
                    Text(formattedRange())
                        .monospacedDigit()
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
            }
            .buttonStyle(.bordered)
            .help("点击修改今日起止时间")
            .popover(isPresented: $showRangeEditor) {
                DayRangeEditor(
                    initialStart: appState.viewModel.plan.dayStart,
                    initialEnd: appState.viewModel.plan.dayEnd,
                    onCommit: { start, end in
                        appState.viewModel.setDayRange(start: start, end: end)
                        showRangeEditor = false
                    },
                    onCancel: { showRangeEditor = false }
                )
            }

            Spacer()

            // 实时时钟
            HStack(spacing: 4) {
                Image(systemName: "timer")
                    .font(.caption)
                Text(currentClockText())
                    .monospacedDigit()
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.secondary.opacity(0.08))
            )

            // 日期导航
            HStack(spacing: 2) {
                Button(action: onPreviousDay) {
                    Image(systemName: "chevron.left")
                }
                .buttonStyle(.borderless)
                .help("前一天 [ [ ]")

                Button("Today") {
                    appState.viewModel.jumpToToday()
                }
                .buttonStyle(.bordered)
                .disabled(appState.viewModel.plan.date == TimeUtils.todayString())
                .help("回到今天 [0]")

                Button(action: onNextDay) {
                    Image(systemName: "chevron.right")
                }
                .buttonStyle(.borderless)
                .help("后一天 [ ] ]")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.secondary.opacity(0.04))
    }

    /// 格式化日期为 "2026-04-16 (Thu)"。
    private func formattedDate() -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.locale = .current
        formatter.dateFormat = "yyyy-MM-dd (EEE)"

        if let date = TimeUtils.date(onDay: appState.viewModel.plan.date, minutes: 0) {
            return formatter.string(from: date)
        }
        return appState.viewModel.plan.date
    }

    /// 相对日期标签："今天" / "昨天" / "明天" / nil。
    private var relativeTag: String? {
        let today = TimeUtils.todayString()
        guard let todayDate = dateOnly(from: today),
              let planDate = dateOnly(from: appState.viewModel.plan.date) else {
            return nil
        }

        let components = Calendar(identifier: .gregorian).dateComponents([.day], from: todayDate, to: planDate)
        switch components.day {
        case 0: return "今天"
        case 1: return "明天"
        case -1: return "昨天"
        default: return nil
        }
    }

    /// 相对标签用色：今天=accent，明天=blue，昨天=gray。
    private var relativeTagTint: Color {
        switch relativeTag {
        case "今天": return .accentColor
        case "明天": return .blue
        case "昨天": return .gray
        default: return .secondary
        }
    }

    private func dateOnly(from string: String) -> Date? {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: string)
    }

    /// 格式化起止范围为 "10:30→24:00"。
    private func formattedRange() -> String {
        "\(TimeUtils.formatTime(appState.viewModel.plan.dayStart))→\(TimeUtils.formatTime(appState.viewModel.plan.dayEnd))"
    }

    /// 显示当前本地时钟的 HH:mm:ss。
    private func currentClockText() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        return formatter.string(from: appState.clock)
    }

    private func onPreviousDay() { appState.viewModel.previousDay() }
    private func onNextDay() { appState.viewModel.nextDay() }
}

/// 弹出式编辑器：两个 HH:MM 输入框 + 保存/取消。
struct DayRangeEditor: View {
    let initialStart: Int
    let initialEnd: Int
    var onCommit: (Int, Int) -> Void
    var onCancel: () -> Void

    @State private var startText: String = ""
    @State private var endText: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Edit Day Range")
                .font(.headline)

            HStack {
                Text("Start")
                    .frame(width: 50, alignment: .trailing)
                    .foregroundStyle(.secondary)
                TextField("HH:MM", text: $startText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 90)
                    .monospacedDigit()
            }

            HStack {
                Text("End")
                    .frame(width: 50, alignment: .trailing)
                    .foregroundStyle(.secondary)
                TextField("HH:MM", text: $endText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 90)
                    .monospacedDigit()
                Text("可 > 24:00")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    guard let start = TimeUtils.parseHHMM(startText),
                          let end = TimeUtils.parseHHMM(endText),
                          end > start else {
                        return
                    }
                    onCommit(start, end)
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(16)
        .frame(width: 280)
        .onAppear {
            startText = TimeUtils.formatTime(initialStart)
            endText = TimeUtils.formatTime(initialEnd)
        }
    }
}
