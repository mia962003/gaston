import SwiftUI

/// "Nickel." Groups come in one after the other: Gaston and his bubble, the streak, the answers, the button.
struct EndOfReviewView: View {
    struct Summary: Equatable {
        var counts: [Rating: Int]
        var finishedDay: Bool
        var practice: Bool
    }

    let summary: Summary
    let days: [DayLog]
    let onDone: () -> Void
    @State private var step = 0
    @State private var askReminder = false

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            CircleIconButton(icon: "icon-x", iconSize: 30, label: "Close", action: onDone)
            VStack(spacing: 40) {
                VStack(spacing: 40) {
                    VStack(spacing: 26) {
                        bubble
                        Mascot(name: "mascot-end", width: 134, height: 123)
                    }
                    .opacity(step >= 1 ? 1 : 0)
                    .offset(y: step >= 1 ? 0 : -30)
                    VStack(spacing: 12) {
                        if !summary.practice || summary.finishedDay {
                            streak
                                .opacity(step >= 2 ? 1 : 0)
                                .offset(y: step >= 2 ? 0 : 16)
                        }
                        answers
                            .opacity(step >= 3 ? 1 : 0)
                            .offset(y: step >= 3 ? 0 : 16)
                    }
                }
                PillButton(title: "Done", action: onDone)
                    .opacity(step >= 4 ? 1 : 0)
                    .offset(y: step >= 4 ? 0 : 16)
            }
            .padding(.top, 24)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        .padding(.top, Layout.pageTop)
        .background(alignment: .topLeading) { confetti.opacity(step >= 1 ? 1 : 0) }
        .task {
            if ScreenshotMode.isActive { step = 4 } else {
                for s in 1...4 {
                    withAnimation(.spring(duration: 0.7, bounce: 0.3)) { step = s }
                    try? await Task.sleep(for: .milliseconds(650))
                }
            }
            if !summary.practice && !Reminders.isOn && !Reminders.prompted || ScreenshotMode.screen == "review-reminder" {
                try? await Task.sleep(for: .milliseconds(ScreenshotMode.isActive ? 0 : 900))
                askReminder = true
            }
        }
        .sheet(isPresented: $askReminder) { ReminderPromptSheet() }
    }

    private var bubble: some View {
        Text("Nickel.").font(.onest(.semibold, 20)).foregroundStyle(Palette.textPrimary)
            .padding(16)
            .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.lg))
            .overlay(alignment: .bottomTrailing) {
                Triangle().fill(Palette.surfaceDefault).frame(width: 22, height: 14).rotationEffect(.degrees(180))
                    .offset(x: -14, y: 12)
            }
    }

    private var streak: some View {
        let n = Review.streak(days)
        let done = Set(days.filter(\.done).map(\.date))
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let weekday = (cal.component(.weekday, from: today) + 5) % 7 // Monday = 0
        let monday = cal.date(byAdding: .day, value: -weekday, to: today)!
        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "flame.fill").font(.system(size: 18)).foregroundStyle(Palette.statusWarning).frame(width: 36, height: 21)
                Text(n == 1 ? "1 day streak" : "\(n) day streak").font(.onest(.semibold, 16)).foregroundStyle(Palette.textPrimary)
            }
            HStack(spacing: 4) {
                ForEach(0..<7, id: \.self) { i in
                    let day = cal.date(byAdding: .day, value: i, to: monday)!
                    let isToday = i == weekday
                    let isDone = done.contains(DayLog.key(day))
                    VStack(spacing: 6) {
                        ZStack {
                            Circle().fill(isDone ? (isToday ? Palette.accentDefault : Palette.surfaceSelected) : Palette.surfaceSubtle)
                            if isDone { Icon(name: "icon-check", size: 16).foregroundStyle(isToday ? Palette.textOnCta : Palette.textLink) }
                        }
                        .frame(width: 34, height: 34)
                        Text(day.formatted(.dateTime.weekday(.abbreviated)))
                            .font(.onest(isToday ? .semibold : .medium, 14))
                            .foregroundStyle(isToday ? Palette.textPrimary : Palette.textTertiary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(20)
        .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.xl))
        .overlay(RoundedRectangle(cornerRadius: Radius.xl).strokeBorder(Palette.borderDefault, lineWidth: 1))
    }

    private var answers: some View {
        HStack(spacing: 0) {
            ForEach(Rating.allCases) { r in
                if r != .again { Rectangle().fill(Palette.borderDefault).frame(width: 1.5, height: 42) }
                VStack(spacing: 0) {
                    Text("\(summary.counts[r] ?? 0)").font(.onest(.bold, 20)).foregroundStyle(color(r))
                    Text(r.label).font(.onest(.semibold, 14)).foregroundStyle(Palette.textSecondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(16)
        .background(Palette.surfaceDefault, in: RoundedRectangle(cornerRadius: Radius.xl))
    }

    private func color(_ r: Rating) -> Color {
        switch r {
        case .again: Palette.statusError
        case .hard: Palette.statusWarning
        case .good: Palette.statusSuccess
        case .easy: Palette.accentDefault
        }
    }

    private var confetti: some View {
        ZStack(alignment: .topLeading) {
            ForEach([(302.0, 170.0, 19.0, -67.0), (98.0, 214.0, 15.0, -142.0), (318.0, 328.0, 15.0, -106.0)], id: \.0) { x, y, w, a in
                RoundedRectangle(cornerRadius: 2).fill(Palette.ctaPrimaryBg).frame(width: w, height: 6)
                    .rotationEffect(.degrees(a)).offset(x: x, y: y)
            }
        }
        .allowsHitTesting(false)
    }
}

struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.midX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.closeSubpath()
        }
    }
}

/// "Same time tomorrow?" after the first finished review.
struct ReminderPromptSheet: View {
    @State private var time = Calendar.current.date(bySettingHour: Reminders.time / 60, minute: Reminders.time % 60, second: 0, of: .now) ?? .now
    @State private var picking = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        FittedSheet {
            VStack(spacing: 32) {
                VStack(spacing: 24) {
                    VStack(alignment: .leading, spacing: 16) {
                        SheetTopBar { close() }
                        SheetHeading(title: "Same time tomorrow?",
                                     subtitle: "Set reminders to stay on track. You can turn them off or change the time anytime in Profile.")
                    }
                    if picking {
                        DatePicker("", selection: $time, displayedComponents: .hourAndMinute)
                            .datePickerStyle(.wheel).labelsHidden().frame(height: 150)
                    } else {
                        Button { picking = true } label: {
                            Text(time.formatted(date: .omitted, time: .shortened)).font(.onest(.semibold, 20)).foregroundStyle(Palette.textLink)
                                .padding(16)
                                .background(Palette.surfaceSubtle, in: RoundedRectangle(cornerRadius: Radius.lg))
                                .overlay(RoundedRectangle(cornerRadius: Radius.lg).strokeBorder(Palette.borderGrabber, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                    }
                }
                VStack(spacing: 16) {
                    PillButton(title: "Turn on reminders") {
                        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
                        Reminders.time = (c.hour ?? 20) * 60 + (c.minute ?? 0)
                        Task {
                            _ = await Reminders.turnOn()
                            Reminders.doneToday()
                            close()
                        }
                    }
                    PillButton(title: "Not now", style: .outline) { close() }
                }
            }
        }
    }

    private func close() {
        Reminders.prompted = true
        dismiss()
    }
}
