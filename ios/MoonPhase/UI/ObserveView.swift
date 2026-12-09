import SwiftUI

struct ObserveView: View {
    var store: MoonStore
    var wide: Bool

    @State private var appeared = false

    var body: some View {
        VStack(alignment: .leading, spacing: wide ? 12 : 10) {
            VStack(alignment: .leading, spacing: 7) {
                if store.festival {
                    Text("中秋")
                        .font(MoonTheme.mono(wide ? 10 : 9))
                        .tracking(wide ? 5 : 4)
                        .foregroundStyle(MoonTheme.muted)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }

                Text(store.focusPerson.info == nil ? "无法计算" : store.phaseName)
                    .font(MoonTheme.serif(wide ? 46 : 33))
                    .tracking(wide ? 7.5 : 3.6)
                    .foregroundStyle(MoonTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .contentTransition(.interpolate)
                    .animation(.easeInOut(duration: 0.45), value: store.phaseName)

                if let poem = store.poem {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Text(poem.text)
                        Text("·")
                            .font(MoonTheme.sans(wide ? 13 : 11))
                            .foregroundStyle(MoonTheme.faint)
                            .padding(.leading, 7)
                            .padding(.trailing, 5)
                        Text(poem.author)
                            .font(MoonTheme.sans(wide ? 14 : 11))
                            .tracking(1.4)
                            .foregroundStyle(MoonTheme.faint)
                    }
                    .font(MoonTheme.serif(wide ? 16 : 14))
                    .tracking(0.5)
                    .foregroundStyle(MoonTheme.inkSecondary)
                    .lineLimit(2)
                    .id(poem.id)
                    .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.4), value: store.festival)
            .animation(.easeInOut(duration: 0.4), value: store.poem?.id)

            DateCapsule(store: store, wide: wide)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 10)
        .onAppear {
            withAnimation(.easeOut(duration: 0.55)) { appeared = true }
        }
        .onDisappear { appeared = false }
    }
}

struct DateCapsule: View {
    var store: MoonStore
    var wide: Bool

    private var atMinimum: Bool {
        Shanghai.iso(store.focusPerson.date) <= "1000-01-01"
    }

    private var atMaximum: Bool {
        Shanghai.iso(store.focusPerson.date) >= "9999-12-31"
    }

    var body: some View {
        HStack(spacing: 1) {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) { store.step(days: -1) }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 34, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(atMinimum)
            .opacity(atMinimum ? 0.22 : 0.72)

            ZStack {
                HStack(spacing: 7) {
                    Image(systemName: "calendar")
                        .font(.system(size: 10, weight: .regular))
                        .foregroundStyle(MoonTheme.faint)
                    Text(Shanghai.iso(store.focusPerson.date))
                        .font(MoonTheme.mono(wide ? 14 : 12.5))
                        .tracking(0.7)
                        .foregroundStyle(MoonTheme.ink)
                }
                .frame(height: 36)
                .padding(.horizontal, 10)
                .contentShape(Rectangle())

                DatePicker(
                    "",
                    selection: store.dateBinding(for: store.focusIndex),
                    in: MoonStore.minimumDate...MoonStore.maximumDate,
                    displayedComponents: .date
                )
                .datePickerStyle(.compact)
                .labelsHidden()
                .environment(\.timeZone, Shanghai.timeZone)
                .environment(\.calendar, Shanghai.calendar)
                .environment(\.locale, Locale(identifier: "zh_Hans_CN"))
                .opacity(0.025)
                .frame(width: 150, height: 36)
                .clipped()
            }

            Button {
                withAnimation(.easeInOut(duration: 0.25)) { store.step(days: 1) }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 34, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(atMaximum)
            .opacity(atMaximum ? 0.22 : 0.72)

            if store.showToday {
                Button {
                    withAnimation(.easeInOut(duration: 0.3)) { store.goToday() }
                } label: {
                    Text("今天")
                        .font(MoonTheme.sans(12))
                        .tracking(0.8)
                        .foregroundStyle(MoonTheme.muted)
                        .padding(.horizontal, 9)
                        .frame(height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .transition(.opacity.combined(with: .move(edge: .trailing)))
            }
        }
        .padding(3)
        .moonGlass(in: Capsule(), interactive: false)
        .animation(.easeInOut(duration: 0.3), value: store.showToday)
        .animation(.easeInOut(duration: 0.3), value: Shanghai.iso(store.focusPerson.date))
    }
}
