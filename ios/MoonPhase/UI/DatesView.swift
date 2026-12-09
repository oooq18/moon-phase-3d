import SwiftUI

struct DatesView: View {
    var store: MoonStore
    var wide: Bool

    @Namespace private var modeSelection
    @State private var appeared = false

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
        .frame(maxWidth: 560, alignment: .leading)
        .moonGlass(in: RoundedRectangle(cornerRadius: 30, style: .continuous), interactive: false)
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 12)
        .onAppear {
            withAnimation(.easeOut(duration: 0.6)) { appeared = true }
        }
        .onDisappear { appeared = false }
        .animation(.easeInOut(duration: 0.3), value: store.mode)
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
                unit: info == nil ? "" : "天"
            )
            Spacer(minLength: 8)
            dot
            Spacer(minLength: 8)
            MetricItem(
                label: "亮面",
                value: info.map { LunarFormat.illumination($0.illuminated) } ?? "—",
                unit: info == nil ? "" : "%"
            )
            Spacer(minLength: 8)
            dot
            Spacer(minLength: 8)
            MetricItem(
                label: "地月距离",
                value: info.map { LunarFormat.distance($0.distanceKm) } ?? "—",
                unit: info == nil ? "" : "km"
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

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(label)
                .font(MoonTheme.mono(9.5))
                .tracking(1.4)
                .foregroundStyle(MoonTheme.faint)
                .lineLimit(1)
            Text(value)
                .font(MoonTheme.mono(15))
                .foregroundStyle(MoonTheme.ink)
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if !unit.isEmpty {
                Text(unit)
                    .font(MoonTheme.sans(10))
                    .foregroundStyle(MoonTheme.muted)
            }
        }
    }
}

struct PersonDatePill: View {
    var store: MoonStore
    var index: Int
    var wide: Bool

    var body: some View {
        ZStack {
            HStack(spacing: 5) {
                Image(systemName: "calendar")
                    .font(.system(size: 9, weight: .regular))
                    .foregroundStyle(MoonTheme.faint)
                Text(Shanghai.iso(store.people[index].date))
                    .font(MoonTheme.mono(wide ? 12.5 : 11.5))
                    .tracking(0.4)
                    .foregroundStyle(MoonTheme.inkSecondary)
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(Capsule().fill(Color.white.opacity(0.06)))
            .contentShape(Capsule())

            DatePicker(
                "",
                selection: store.dateBinding(for: index),
                in: MoonStore.minimumDate...MoonStore.maximumDate,
                displayedComponents: .date
            )
            .datePickerStyle(.compact)
            .labelsHidden()
            .environment(\.timeZone, Shanghai.timeZone)
            .environment(\.calendar, Shanghai.calendar)
            .environment(\.locale, Locale(identifier: "zh_Hans_CN"))
            .opacity(0.025)
            .frame(width: 130, height: 32)
            .clipped()
        }
        .simultaneousGesture(
            TapGesture().onEnded {
                store.selectPerson(index)
            }
        )
    }
}
