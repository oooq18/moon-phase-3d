import Foundation
import SwiftUI

struct DatesView: View {
    var store: MoonStore
    var wide: Bool

    @Namespace private var modeSelection
    @State private var appeared = false
    @State private var debugDateSheet = false

    private var visibleCount: Int {
        store.mode == .single ? 1 : 2
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .center) {
                modeSwitch
                Spacer(minLength: 0)
            }

            VStack(spacing: 7) {
                ForEach(Array(store.people.prefix(visibleCount))) { person in
                    personRow(person)
                }
            }

            metrics
        }
        .padding(wide ? 20 : 16)
        .frame(width: wide ? 500 : nil)
        .frame(maxWidth: 560, alignment: .leading)
        .moonGlass(in: RoundedRectangle(cornerRadius: 30, style: .continuous), interactive: false)
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 12)
        .onAppear {
            withAnimation(.easeOut(duration: 0.6)) { appeared = true }
            #if DEBUG
            if ProcessInfo.processInfo.environment["MOON_DATE_SHEET"] == "1" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                    debugDateSheet = true
                }
            }
            #endif
        }
        .onDisappear { appeared = false }
        .animation(.easeInOut(duration: 0.3), value: store.mode)
        .sheet(isPresented: $debugDateSheet) {
            MoonDatePickerSheet(store: store, index: store.activeIndex)
                .presentationDetents([.height(420)])
                .presentationDragIndicator(.visible)
                .presentationBackground(.ultraThinMaterial)
        }
    }

    private var modeSwitch: some View {
        HStack(spacing: 2) {
            ForEach(MoonMode.allCases) { mode in
                Button {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                        store.setMode(mode)
                    }
                } label: {
                    Text(mode.title)
                        .font(MoonTheme.sans(12, weight: .regular))
                        .tracking(1.2)
                        .foregroundStyle(store.mode == mode ? MoonTheme.ink : MoonTheme.muted)
                        .frame(width: wide ? 76 : 66, height: 30)
                        .background {
                            if store.mode == mode {
                                Capsule()
                                    .fill(Color.white.opacity(0.14))
                                    .matchedGeometryEffect(id: "mode", in: modeSelection)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(Capsule().fill(Color.white.opacity(0.05)))
    }

    private func personRow(_ person: MoonPerson) -> some View {
        let isActive = store.mode == .dual && store.activeIndex == person.id
        return HStack(spacing: 7) {
            TextField("姓名", text: store.nameBinding(for: person.id))
                .textFieldStyle(.plain)
                .font(MoonTheme.sans(wide ? 14 : 13))
                .tracking(0.4)
                .foregroundStyle(MoonTheme.ink)
                .tint(MoonTheme.ink)
                .submitLabel(.done)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(MoonTheme.hairline)
                        .frame(height: 0.5)
                        .padding(.horizontal, 4)
                }

            PersonDatePill(store: store, index: person.id, wide: wide)

            if store.mode == .dual {
                Circle()
                    .fill(isActive ? MoonTheme.ink.opacity(0.9) : MoonTheme.faint.opacity(0.45))
                    .frame(width: 4, height: 4)
                    .padding(.trailing, 3)
            }
        }
        .padding(.horizontal, 11)
        .frame(height: 46)
        .background {
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .fill(Color.white.opacity(isActive ? 0.10 : 0.045))
        }
        .overlay {
            if isActive {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .stroke(Color.white.opacity(0.16), lineWidth: 0.6)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
    }

    private var metrics: some View {
        let info = store.focusPerson.info
        return HStack(spacing: 0) {
            MetricItem(
                label: "月龄",
                value: info.map { LunarFormat.age($0.ageDays) } ?? "—",
                unit: info == nil ? "" : "天",
                wide: wide
            )
            Spacer(minLength: 8)
            dot
            Spacer(minLength: 8)
            MetricItem(
                label: "亮面",
                value: info.map { LunarFormat.illumination($0.illuminated) } ?? "—",
                unit: info == nil ? "" : "%",
                wide: wide
            )
            Spacer(minLength: 8)
            dot
            Spacer(minLength: 8)
            MetricItem(
                label: "地月距离",
                value: info.map { LunarFormat.distance($0.distanceKm) } ?? "—",
                unit: info == nil ? "" : "km",
                wide: wide
            )
        }
        .padding(.top, 3)
    }

    private var dot: some View {
        Circle()
            .fill(MoonTheme.faint.opacity(0.6))
            .frame(width: 2, height: 2)
    }
}

struct MetricItem: View {
    let label: String
    let value: String
    let unit: String
    var wide = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(label)
                .font(MoonTheme.mono(wide ? 11 : 9.5))
                .tracking(1.4)
                .foregroundStyle(MoonTheme.faint)
                .lineLimit(1)
            Text(value)
                .font(MoonTheme.mono(wide ? 16 : 15))
                .foregroundStyle(MoonTheme.ink)
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if !unit.isEmpty {
                Text(unit)
                    .font(MoonTheme.sans(wide ? 11 : 10))
                    .foregroundStyle(MoonTheme.muted)
            }
        }
    }
}

struct PersonDatePill: View {
    var store: MoonStore
    var index: Int
    var wide: Bool

    @State private var editing = false

    var body: some View {
        Button {
            store.selectPerson(index)
            editing = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "calendar")
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(MoonTheme.inkSecondary)
                Text(Shanghai.iso(store.people[index].date))
                    .font(MoonTheme.mono(wide ? 13 : 12))
                    .tracking(0.4)
                    .foregroundStyle(MoonTheme.ink)
            }
            .padding(.horizontal, 11)
            .frame(height: 32)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay {
                Capsule().stroke(Color.white.opacity(0.14), lineWidth: 0.6)
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("选择日期")
        .accessibilityValue(Shanghai.iso(store.people[index].date))
        .sheet(isPresented: $editing) {
            MoonDatePickerSheet(store: store, index: index)
                .presentationDetents([.height(420)])
                .presentationDragIndicator(.visible)
                .presentationBackground(.ultraThinMaterial)
        }
    }
}

/// A real, visible date editor. The old pills buried a 2.5%-opacity
/// DatePicker under the label, which made the calendar effectively
/// unreachable; a sheet also gives the year wheel room to breathe.
struct MoonDatePickerSheet: View {
    var store: MoonStore
    var index: Int

    @Environment(\.dismiss) private var dismiss
    @State private var draft: Date

    init(store: MoonStore, index: Int) {
        self.store = store
        self.index = index
        _draft = State(initialValue: store.people[index].date)
    }

    private var title: String {
        let name = store.people[index].name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "选择日期" : "\(name)的日期"
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(MoonTheme.serif(22))
                        .tracking(2)
                        .foregroundStyle(MoonTheme.ink)
                    Text(Shanghai.iso(draft))
                        .font(MoonTheme.mono(12))
                        .foregroundStyle(MoonTheme.muted)
                        .monospacedDigit()
                }
                Spacer()
                Button("今天") {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        draft = Date()
                    }
                }
                .font(MoonTheme.sans(13))
                .foregroundStyle(MoonTheme.muted)
                .buttonStyle(.plain)
            }

            DatePicker(
                "日期",
                selection: $draft,
                in: MoonStore.minimumDate...MoonStore.maximumDate,
                displayedComponents: .date
            )
            .datePickerStyle(.wheel)
            .labelsHidden()
            .colorScheme(.dark)
            .environment(\.timeZone, Shanghai.timeZone)
            .environment(\.calendar, Shanghai.calendar)
            .environment(\.locale, Locale(identifier: "zh_Hans_CN"))
            .frame(maxWidth: .infinity)
            .clipped()

            HStack(spacing: 12) {
                Button("取消") { dismiss() }
                    .font(MoonTheme.sans(14))
                    .foregroundStyle(MoonTheme.muted)
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
                    .moonGlass(in: Capsule(), interactive: true)

                Button("完成") {
                    store.setDate(draft, for: index)
                    dismiss()
                }
                .font(MoonTheme.sans(14, weight: .medium))
                .foregroundStyle(MoonTheme.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 42)
                .moonGlass(in: Capsule(), interactive: true)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 26)
        .padding(.bottom, 18)
        .presentationBackground(.ultraThinMaterial)
    }
}
