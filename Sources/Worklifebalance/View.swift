import SwiftUI

// MARK: - Styling

private struct CircleButtonStyle: ButtonStyle {
    let tint: Color?
    let labelColor: Color?
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(isEnabled ? (labelColor ?? .primary) : Color.secondary.opacity(0.6))
            .circleBackground(tint: isEnabled ? tint : nil)
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

private extension View {
    /// Liquid Glass on macOS 26+, a matching translucent fill before that.
    /// Tinted buttons follow the Clock app: colored label on a soft tinted circle.
    @ViewBuilder
    func circleBackground(tint: Color?) -> some View {
        if #available(macOS 26, *) {
            self.glassEffect(tint.map { .regular.tint($0.opacity(0.3)).interactive() }
                             ?? .regular.interactive(),
                             in: Circle())
        } else {
            self.background(Circle().fill((tint ?? .primary).opacity(tint == nil ? 0.08 : 0.2)))
        }
    }

    @ViewBuilder
    func countdownTransition() -> some View {
        if #available(macOS 14, *) {
            self.contentTransition(.numericText(countsDown: true))
        } else {
            self
        }
    }
}

/// A menu-like row that highlights on hover and press, as in the system's menu bar extras
private struct MenuRow: View {
    let title: String
    var shortcut: String = ""
    let action: () -> Void
    @StateObject private var hover = HoverState()

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                Text(shortcut).foregroundColor(.secondary)
            }
            .font(.system(size: 13))
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity)
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous))
        }
        .buttonStyle(RowButtonStyle(hovered: hover.isHovered))
        .onHover { hover.isHovered = $0 }
    }
}

// MARK: - Settings building blocks

/// A titled, rounded group of rows in the style of System Settings
private struct SettingsSection<Content: View>: View {
    let title: String
    var footer: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.secondary)
                .padding(.leading, 4)
            VStack(spacing: 0) {
                content
            }
            .padding(.horizontal, 10)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .fill(Theme.cardFill)
            )
            if let footer = footer {
                Text(footer)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 4)
            }
        }
    }
}

private struct SettingsRow<Trailing: View>: View {
    let title: String
    var titleColor: Color = .primary
    var divider = true
    @ViewBuilder let trailing: Trailing

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text(title)
                    .foregroundColor(titleColor)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                trailing
            }
            .frame(minHeight: 22)
            .padding(.vertical, 6)
            if divider {
                Divider()
            }
        }
    }
}

private struct VolumeSlider: View {
    @Binding var volume: Double
    let label: String
    let resetHint: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "speaker.fill")
            Slider(value: $volume, in: 0...2)
                .simultaneousGesture(TapGesture(count: 2).onEnded {
                    volume = 1.0
                })
                .help(resetHint)
                .accessibilityLabel(label)
            Image(systemName: "speaker.wave.3.fill")
        }
        .font(.system(size: 11))
        .foregroundColor(.secondary)
    }
}

// MARK: - Settings page

private struct SettingsPage: View {
    @ObservedObject var timer: TBTimer
    @ObservedObject var player: TBPlayer
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var launchAtLogin = LaunchAtLogin.shared

    private let workLengthRange = 1 ... 120

    /// Typed and stepped values go through the timer so a running or paused round stays in sync
    private var workLength: Binding<Int> {
        Binding(
            get: { timer.workIntervalLength },
            set: { newValue in
                let minutes = min(max(newValue, workLengthRange.lowerBound), workLengthRange.upperBound)
                // Committing an unchanged field must not restart a running round
                if minutes != timer.workIntervalLength {
                    timer.setWorkLength(minutes: minutes)
                }
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            timerSection
            alertSection
            shortcutsSection
            generalSection
        }
        .font(.system(size: 13))
        .controlSize(.small)
        .onAppear { player.refreshAlertSound() }
    }

    private var timerSection: some View {
        SettingsSection(title: l10n.t("timer.section")) {
            SettingsRow(title: l10n.t("timer.workLength")) {
                TextField("", value: workLength, format: .number)
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 44)
                    .accessibilityLabel(l10n.t("timer.workLength"))
                Text(l10n.t("timer.minUnit")).foregroundColor(.secondary)
                Stepper("", value: workLength, in: workLengthRange)
                    .labelsHidden()
                    .accessibilityLabel(l10n.t("timer.workLength"))
            }
            SettingsRow(title: l10n.t("timer.autoRestart"), divider: false) {
                Toggle("", isOn: $timer.autoRestart)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .accessibilityLabel(l10n.t("timer.autoRestart"))
            }
        }
    }

    private var alertSection: some View {
        let hasFile = !player.customAlertSoundPath.isEmpty
        let unavailable = player.customAlertSoundUnavailable
        return SettingsSection(title: l10n.t("sounds.alertFile"),
                               footer: unavailable ? l10n.t("sounds.missing") : nil) {
            SettingsRow(title: hasFile
                            ? URL(fileURLWithPath: player.customAlertSoundPath).lastPathComponent
                            : l10n.t("sounds.none"),
                        titleColor: unavailable ? Theme.danger : .primary,
                        divider: hasFile) {
                if hasFile {
                    IconButton(systemName: "play.fill", label: l10n.t("sounds.preview"),
                               size: 24, iconSize: 11) {
                        player.playAlert()
                    }
                    .disabled(unavailable)
                    .opacity(unavailable ? 0.35 : 1)
                    IconButton(systemName: "trash", label: l10n.t("sounds.remove"),
                               size: 24, iconSize: 12) {
                        player.customAlertSoundPath = ""
                    }
                }
                Button(l10n.t("sounds.choose")) {
                    player.chooseCustomAlertSound()
                }
            }
            .help(player.customAlertSoundPath)
            if hasFile {
                SettingsRow(title: l10n.t("sounds.volume"), divider: false) {
                    VolumeSlider(volume: $player.customAlertVolume,
                                 label: l10n.t("sounds.volume"),
                                 resetHint: l10n.t("sounds.volumeReset"))
                        .frame(width: 140)
                }
            }
        }
    }

    private var shortcutsSection: some View {
        SettingsSection(title: l10n.t("tab.shortcuts"), footer: l10n.t("shortcut.hint")) {
            ForEach(HotKeyAction.allCases) { action in
                SettingsRow(title: l10n.t(action.titleKey)) {
                    HotKeyRecorder(action: action)
                }
            }
            HStack {
                Spacer()
                Button(l10n.t("shortcut.restoreDefaults")) {
                    HotKeyCenter.shared.restoreDefaults()
                }
            }
            .padding(.vertical, 6)
        }
    }

    private var generalSection: some View {
        SettingsSection(title: l10n.t("settings.general")) {
            SettingsRow(title: l10n.t("settings.language")) {
                Picker("", selection: $l10n.language) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.nativeName).tag(lang)
                    }
                }
                .labelsHidden()
                .fixedSize()
                .accessibilityLabel(l10n.t("settings.language"))
            }
            SettingsRow(title: l10n.t("settings.showTimer")) {
                Toggle("", isOn: $timer.showTimerInMenuBar)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .accessibilityLabel(l10n.t("settings.showTimer"))
                    .onChange(of: timer.showTimerInMenuBar) { _ in
                        timer.updateTimeLeft()
                    }
            }
            SettingsRow(title: l10n.t("settings.launchAtLogin"), divider: false) {
                Toggle("", isOn: $launchAtLogin.isEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .accessibilityLabel(l10n.t("settings.launchAtLogin"))
            }
        }
    }
}

// MARK: - Timer page

private struct ProgressRing: View {
    let progress: Double
    let active: Bool

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.trackFill, lineWidth: 7)
            // Like the Clock app, the ring empties clockwise from 12 o'clock
            Circle()
                .trim(from: 1 - min(max(progress, 0), 1), to: 1)
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(active ? 1 : 0.4)
        }
        .animation(active ? .linear(duration: 1) : .easeOut(duration: 0.25), value: progress)
        .animation(.easeInOut(duration: 0.3), value: active)
    }
}

private struct CircleButton: View {
    let title: String
    var tint: Color?
    var labelColor: Color?
    var size: CGFloat = 64
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 4)
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(CircleButtonStyle(tint: tint, labelColor: labelColor))
    }
}

/// Number field for the focus length: type digits, ↑/↓ or scroll to adjust, Return to confirm, Esc to cancel
private final class MinutesTextField: NSTextField {
    var onStep: ((Int) -> Void)?
    private var scrollAccumulator: CGFloat = 0

    override func scrollWheel(with event: NSEvent) {
        if event.phase == .ended || event.phase == .cancelled {
            scrollAccumulator = 0
        }
        guard event.momentumPhase == [] else { return }
        var delta = event.scrollingDeltaY
        if event.isDirectionInvertedFromDevice { delta = -delta }
        // Trackpads send many small deltas; mouse wheels send whole lines
        let threshold: CGFloat = event.hasPreciseScrollingDeltas ? 8 : 1
        scrollAccumulator += delta
        while abs(scrollAccumulator) >= threshold {
            onStep?(scrollAccumulator > 0 ? 1 : -1)
            scrollAccumulator -= scrollAccumulator > 0 ? threshold : -threshold
        }
    }
}

private struct MinutesField: NSViewRepresentable {
    @Binding var value: Int
    let onCommit: () -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> MinutesTextField {
        let field = MinutesTextField()
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.alignment = .center
        field.font = .monospacedDigitSystemFont(ofSize: 44, weight: .light)
        field.stringValue = "\(value)"
        field.delegate = context.coordinator
        field.onStep = { context.coordinator.step($0) }
        context.coordinator.field = field
        DispatchQueue.main.async {
            field.window?.makeFirstResponder(field)
            field.currentEditor()?.selectAll(nil)
        }
        return field
    }

    func updateNSView(_ field: MinutesTextField, context: Context) {
        context.coordinator.parent = self
        let text = "\(value)"
        // Keep the field editor in sync when the value changes from the arrow buttons
        if Int(field.stringValue) != value, !(field.stringValue.isEmpty && value == 0) {
            field.stringValue = text
            if let editor = field.currentEditor() {
                editor.string = text
                editor.selectedRange = NSRange(location: 0, length: (text as NSString).length)
            }
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: MinutesField
        weak var field: NSTextField?
        private var finished = false

        init(_ parent: MinutesField) { self.parent = parent }

        func step(_ delta: Int) {
            let next = min(max(parent.value + delta, 1), 120)
            parent.value = next
            field?.stringValue = "\(next)"
            field?.currentEditor()?.selectAll(nil)
        }

        func controlTextDidChange(_ note: Notification) {
            guard let field = field else { return }
            let digits = String(field.stringValue.filter(\.isNumber).prefix(3))
            if digits != field.stringValue { field.stringValue = digits }
            parent.value = Int(digits) ?? 0
        }

        func control(_: NSControl, textView _: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.insertNewline(_:)):
                finish(commit: true)
            case #selector(NSResponder.cancelOperation(_:)):
                finish(commit: false)
            case #selector(NSResponder.moveUp(_:)):
                step(1)
            case #selector(NSResponder.moveDown(_:)):
                step(-1)
            default:
                return false
            }
            return true
        }

        func controlTextDidEndEditing(_: Notification) {
            finish(commit: true)
        }

        private func finish(commit: Bool) {
            guard !finished else { return }
            finished = true
            commit ? parent.onCommit() : parent.onCancel()
        }
    }
}

private class TimeEditState: ObservableObject {
    @Published var editing = false
    @Published var minutes = 25
}

/// Small chevron button used to step the focus length while editing
private struct StepButton: View {
    let symbol: String
    let label: String
    let action: () -> Void
    @StateObject private var hover = HoverState()

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(hover.isHovered ? .primary : .secondary)
                .frame(width: 20, height: 17)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(hover.isHovered ? Theme.hoverFill : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .onHover { hover.isHovered = $0 }
        .animation(.easeOut(duration: Theme.Duration.hover), value: hover.isHovered)
        .help(label)
        .accessibilityLabel(label)
    }
}

private struct TimerPage: View {
    @ObservedObject var timer: TBTimer
    @ObservedObject private var l10n = L10n.shared
    @StateObject private var edit = TimeEditState()

    private var displayTime: String {
        timer.state == .idle
            ? timer.format(seconds: TimeInterval(timer.clampedWorkMinutes * 60))
            : timer.timeLeftString
    }

    var body: some View {
        VStack(spacing: 18) {
            clock
            controls
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: timer.state)
        .onChange(of: timer.state) { _ in
            if edit.editing { cancelEdit() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .tbPopoverDidClose)) { _ in
            if edit.editing { commitEdit() }
        }
    }

    private func beginEdit() {
        edit.minutes = timer.clampedWorkMinutes
        withAnimation(.easeOut(duration: 0.15)) { edit.editing = true }
    }

    private func commitEdit() {
        guard edit.editing else { return }
        let minutes = edit.minutes
        withAnimation(.easeOut(duration: 0.15)) { edit.editing = false }
        if minutes > 0, minutes != timer.workIntervalLength {
            timer.setWorkLength(minutes: minutes)
        }
    }

    private func cancelEdit() {
        withAnimation(.easeOut(duration: 0.15)) { edit.editing = false }
    }

    private var clock: some View {
        ZStack {
            ProgressRing(progress: timer.progress, active: timer.state == .work)
            if edit.editing {
                editor
            } else {
                VStack(spacing: 4) {
                    Text(displayTime)
                        .font(.system(size: 44, weight: .light))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, 14)
                        .countdownTransition()
                        .animation(.spring(response: 0.3, dampingFraction: 0.9), value: displayTime)
                        .opacity(timer.state == .paused ? 0.5 : 1)
                        .animation(.easeInOut(duration: 0.2), value: timer.state)
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2, perform: beginEdit)
                        .help(l10n.t("timer.editHint"))
                    subtitle
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                }
            }
        }
        .frame(width: 196, height: 196)
    }

    private var editor: some View {
        VStack(spacing: 2) {
            HStack(spacing: 4) {
                MinutesField(value: $edit.minutes, onCommit: commitEdit, onCancel: cancelEdit)
                    .frame(width: 92, height: 54)
                VStack(spacing: 2) {
                    stepButton("chevron.up", 1)
                    stepButton("chevron.down", -1)
                }
            }
            .padding(.leading, 22)
            Text(l10n.t("timer.minUnit"))
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.secondary)
            Text(l10n.t("timer.editKeys"))
                .font(.system(size: 10))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .frame(width: 150)
        }
        .transition(.opacity)
    }

    private func stepButton(_ symbol: String, _ delta: Int) -> some View {
        StepButton(symbol: symbol, label: l10n.t(delta > 0 ? "timer.increase" : "timer.decrease")) {
            edit.minutes = min(max(edit.minutes + delta, 1), 120)
        }
    }

    @ViewBuilder
    private var subtitle: some View {
        switch timer.state {
        case .idle:
            Text(l10n.t("status.ready"))
        case .work:
            if let end = timer.endTime {
                Label {
                    Text(end, style: .time)
                } icon: {
                    Image(systemName: "bell.fill")
                }
            }
        case .paused:
            Label {
                Text(l10n.t("paused"))
            } icon: {
                Image(systemName: "pause.fill")
            }
        }
    }

    private var primaryTitle: String {
        switch timer.state {
        case .idle: return l10n.t("start")
        case .work: return l10n.t("pause")
        case .paused: return l10n.t("resume")
        }
    }

    private var controls: some View {
        HStack(spacing: 0) {
            CircleButton(title: l10n.t("stop")) {
                timer.startStop()
            }
            .disabled(timer.state == .idle)
            Spacer()
            if timer.state != .idle {
                Button {
                    timer.reset()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 34, height: 34)
                        .contentShape(Circle())
                }
                .buttonStyle(CircleButtonStyle(tint: nil, labelColor: nil))
                .help(l10n.t("reset"))
                .accessibilityLabel(l10n.t("reset"))
                .transition(.scale.combined(with: .opacity))
                Spacer()
            }
            CircleButton(title: primaryTitle,
                         tint: timer.state == .work ? Theme.pauseTint : Theme.startTint,
                         labelColor: timer.state == .work ? Theme.pauseLabel : Theme.startLabel) {
                if timer.state == .idle {
                    timer.startStop()
                } else {
                    timer.pauseResume()
                }
            }
            // Return belongs to the number field while editing
            .keyboardShortcut(edit.editing ? nil : .defaultAction)
        }
    }
}

// MARK: - Statistics page

private struct LocalizedDateFormatterKey: Hashable {
    let localeId: String
    let template: String
}

private var localizedDateFormatterCache: [LocalizedDateFormatterKey: DateFormatter] = [:]

private struct StatsPage: View {
    @ObservedObject var ui: PopoverUIState
    @ObservedObject private var stats = TBStats.shared
    @ObservedObject private var l10n = L10n.shared

    private var calendar: Calendar { Calendar.current }

    private var isCurrentMonth: Bool {
        calendar.compare(ui.statsMonth, to: Date(), toGranularity: .month) != .orderedAscending
    }

    private func formatted(_ date: Date, _ template: String) -> String {
        let locale = l10n.locale
        let key = LocalizedDateFormatterKey(localeId: locale.identifier, template: template)
        let f: DateFormatter
        if let cached = localizedDateFormatterCache[key] {
            f = cached
        } else {
            let created = DateFormatter()
            created.locale = locale
            created.timeZone = .autoupdatingCurrent
            created.setLocalizedDateFormatFromTemplate(template)
            localizedDateFormatterCache[key] = created
            f = created
        }
        return f.string(from: date)
    }

    private func shiftMonth(_ delta: Int) {
        let base = calendar.dateInterval(of: .month, for: ui.statsMonth)?.start ?? ui.statsMonth
        if let month = calendar.date(byAdding: .month, value: delta, to: base) {
            withAnimation(.easeOut(duration: 0.2)) { ui.statsMonth = month }
        }
    }

    var body: some View {
        let days = Array(stats.days(inMonthOf: ui.statsMonth).reversed())
        let longest = max(days.map { Double(displayedMinutes(for: stats.seconds(on: $0))) }.max() ?? 0, 1)
        let hasRecordedDay = days.contains { displayedMinutes(for: stats.seconds(on: $0)) > 0 }
        VStack(alignment: .leading, spacing: 16) {
            summary
            monthSwitcher
            SettingsSection(title: l10n.t("stats.daily")) {
                if !hasRecordedDay {
                    emptyState
                } else {
                    ForEach(Array(days.enumerated()), id: \.element) { index, day in
                        dayRow(day, longest: longest, divider: index < days.count - 1)
                    }
                }
            }
        }
        .font(.system(size: 13))
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: "chart.bar")
                .font(.system(size: 20, weight: .regular))
                .foregroundColor(.secondary.opacity(0.7))
            Text(l10n.t("stats.none"))
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
    }

    private var summary: some View {
        HStack(spacing: 10) {
            tile(title: l10n.t("stats.today"), value: stats.today)
            tile(title: isCurrentMonth ? l10n.t("stats.monthTotal") : formatted(ui.statsMonth, "yMMMM"),
                 value: stats.total(inMonthOf: ui.statsMonth))
        }
    }

    private func tile(title: String, value: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Text(formatDuration(value))
                .font(.system(size: 18, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .fill(Theme.cardFill)
        )
    }

    private var monthSwitcher: some View {
        HStack {
            IconButton(systemName: "chevron.left", label: l10n.t("stats.previousMonth"),
                       size: 26, iconSize: 11) {
                shiftMonth(-1)
            }
            Spacer()
            Text(formatted(ui.statsMonth, "yMMMM"))
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer()
            IconButton(systemName: "chevron.right", label: l10n.t("stats.nextMonth"),
                       size: 26, iconSize: 11) {
                shiftMonth(1)
            }
            .disabled(isCurrentMonth)
            .opacity(isCurrentMonth ? 0.3 : 1)
        }
    }

    private func dayRow(_ day: Date, longest: Double, divider: Bool) -> some View {
        let seconds = stats.seconds(on: day)
        let minutes = displayedMinutes(for: seconds)
        let isToday = calendar.isDateInToday(day)
        let hasFocus = minutes > 0
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(formatted(day, "MMMdEEE"))
                        .fontWeight(isToday ? .semibold : .regular)
                        .foregroundColor(hasFocus ? .primary : .secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: 4)
                    Text(hasFocus ? formatDuration(seconds, compact: true) : "—")
                        .monospacedDigit()
                        .foregroundColor(hasFocus ? .primary : .secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                if hasFocus {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.trackFill)
                            Capsule()
                                .fill(Theme.accent)
                                .frame(width: max(geo.size.width * Double(minutes) / longest, 6))
                        }
                    }
                    .frame(height: 5)
                    .padding(.bottom, 1)
                }
            }
            .padding(.vertical, 6)
            .accessibilityElement(children: .combine)
            if divider { Divider() }
        }
    }
}

// MARK: - Popover

private enum Page {
    case timer, settings, stats
}

private class PopoverUIState: ObservableObject {
    @Published var page = Page.timer
    @Published var statsMonth = Date()
}

struct TBPopoverView: View {
    @ObservedObject var timer: TBTimer
    @ObservedObject private var l10n = L10n.shared
    @StateObject private var ui = PopoverUIState()
    @ObservedObject private var hotKeys = HotKeyCenter.shared
    @ObservedObject private var stats = TBStats.shared
    @StateObject private var todayHover = HoverState()

    var body: some View {
        ZStack {
            switch ui.page {
            case .timer:
                timerPage
                    .transition(.move(edge: .leading).combined(with: .opacity))
            case .settings:
                subpage(title: l10n.t("tab.settings")) {
                    SettingsPage(timer: timer, player: timer.player)
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
            case .stats:
                subpage(title: l10n.t("stats.title")) {
                    StatsPage(ui: ui)
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .frame(width: 290)
        .clipped()
        .environment(\.locale, l10n.locale)
        .onReceive(NotificationCenter.default.publisher(for: .tbPopoverWillShow)) { _ in
            // Always open on the timer, with this month's figures
            ui.page = .timer
            ui.statsMonth = Date()
        }
    }

    private func go(to page: Page) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.88)) {
            ui.page = page
        }
    }

    private var timerPage: some View {
        VStack(spacing: 10) {
            TimerPage(timer: timer)
                .padding(.top, 18)
                .padding(.horizontal, 14)
            todayCard
                .padding(.horizontal, 14)
                .padding(.top, 4)
            Divider()
                .padding(.horizontal, 14)
            VStack(spacing: 0) {
                MenuRow(title: l10n.t("tab.settings") + "…", shortcut: "⌘,") {
                    go(to: .settings)
                }
                .keyboardShortcut(",")
                MenuRow(title: l10n.t("quit"),
                        shortcut: hotKeys.hotKeys[.quit]?.displayString ?? "") {
                    NSApplication.shared.terminate(nil)
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
        }
    }

    /// Today's focus total; opens the statistics
    private var todayCard: some View {
        Button {
            go(to: .stats)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "chart.bar.fill")
                    .foregroundColor(Theme.accent)
                Text(l10n.t("stats.today"))
                Spacer()
                Text(formatDuration(stats.today))
                    .monospacedDigit()
                    .foregroundColor(.secondary)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)
            }
            .font(.system(size: 13))
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        }
        .buttonStyle(RowButtonStyle(hovered: todayHover.isHovered, radius: Theme.Radius.card,
                                    idleFill: Theme.cardFill, hoverFill: Theme.cardHoverFill))
        .onHover { todayHover.isHovered = $0 }
    }

    private func subpage<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            ZStack {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                HStack {
                    IconButton(systemName: "chevron.left", label: l10n.t("back"),
                               size: 26, iconSize: 13, shortcut: .cancelAction) {
                        go(to: .timer)
                    }
                    Spacer()
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            Divider()
            ScrollView {
                content()
                    .padding(14)
            }
            .frame(height: 440)
        }
    }
}
