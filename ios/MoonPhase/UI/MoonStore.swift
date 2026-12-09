import Foundation
import Observation
import SwiftUI
import simd

struct MoonPerson: Identifiable, Equatable {
    let id: Int
    var name: String
    var date: Date
    var isLive: Bool
    var info: LunarInfo?
    var poem: Poem?
    var poemKey: String

    static func == (lhs: MoonPerson, rhs: MoonPerson) -> Bool {
        lhs.id == rhs.id
            && lhs.name == rhs.name
            && lhs.date == rhs.date
            && lhs.isLive == rhs.isLive
            && lhs.info == rhs.info
            && lhs.poem == rhs.poem
            && lhs.poemKey == rhs.poemKey
    }
}

@MainActor
@Observable
final class MoonStore {
    var page: AppPage = .observe
    var mode: MoonMode = .single
    var activeIndex: Int = 0
    var people: [MoonPerson]

    private var timer: Timer?

    static let minimumDate = Shanghai.date(year: 1000, month: 1, day: 1, hour: 12) ?? Date.distantPast
    static let maximumDate = Shanghai.date(year: 9999, month: 12, day: 31, hour: 12) ?? Date.distantFuture

    init() {
        let opened = Date()
        people = [
            MoonPerson(
                id: 0,
                name: "",
                date: opened,
                isLive: true,
                info: nil,
                poem: nil,
                poemKey: ""
            ),
            MoonPerson(
                id: 1,
                name: "",
                date: opened,
                isLive: false,
                info: nil,
                poem: nil,
                poemKey: ""
            ),
        ]
        refresh()
        startClock()
    }

    // MARK: Derived state

    var focusIndex: Int {
        mode == .single ? 0 : activeIndex
    }

    var focusPerson: MoonPerson {
        people[focusIndex]
    }

    var festival: Bool {
        mode == .single && focusPerson.info?.isMidAutumn == true
    }

    var showToday: Bool {
        !Shanghai.isSameDay(focusPerson.date, Date())
    }

    var phaseName: String {
        focusPerson.info?.name ?? "—"
    }

    var poem: Poem? {
        focusPerson.poem
    }

    var lightDirections: [SIMD3<Float>] {
        people.map { person in
            guard let direction = person.info?.sunDirection else {
                return SIMD3<Float>(0, 0, 1)
            }
            return SIMD3<Float>(Float(direction.x), Float(direction.y), Float(direction.z))
        }
    }

    var skyPose: Double {
        Double(Shanghai.dayIndex(focusPerson.date)) * AppPage.skyPosePerDay + AppPage.skyPoseOffset
    }

    func sceneState(reduceMotion: Bool) -> MoonSceneState {
        MoonSceneState(
            lights: lightDirections,
            pair: mode == .dual,
            dayIndex: Shanghai.dayIndex(focusPerson.date),
            page: page,
            reduceMotion: reduceMotion
        )
    }

    // MARK: Mutations

#if DEBUG
    /// Simulator-only launch hooks used by the CI screenshot pass.
    /// They are compiled out of Release builds.
    func applyLaunchOverrides() {
        let environment = ProcessInfo.processInfo.environment
        if let raw = environment["MOON_START_PAGE"], let page = AppPage(rawValue: raw) {
            self.page = page
        }
        if let raw = environment["MOON_START_MODE"], let mode = MoonMode(rawValue: raw) {
            setMode(mode)
        }
        if let raw = environment["MOON_START_DATE"],
           let parts = Shanghai.parseISO(raw),
           let date = Shanghai.date(year: parts.year, month: parts.month, day: parts.day, hour: 12) {
            setDate(date, for: 0)
        }
        if let raw = environment["MOON_SECOND_DATE"],
           let parts = Shanghai.parseISO(raw),
           let date = Shanghai.date(year: parts.year, month: parts.month, day: parts.day, hour: 12) {
            setDate(date, for: 1)
        }
    }
#endif

    func refresh() {
        for index in people.indices {
            people[index].info = LunarEngine.compute(people[index].date)
        }
        assignPoems()
    }

    func selectPage(_ page: AppPage) {
        guard self.page != page else { return }
        self.page = page
        if page == .share {
            refresh()
        }
    }

    func setMode(_ mode: MoonMode) {
        guard self.mode != mode else { return }
        self.mode = mode
        if mode == .single { activeIndex = 0 }
        refresh()
    }

    func selectPerson(_ index: Int) {
        guard mode == .dual, people.indices.contains(index), activeIndex != index else { return }
        activeIndex = index
        refresh()
    }

    func setDate(_ date: Date, for index: Int, live: Bool = false) {
        guard people.indices.contains(index) else { return }
        if live {
            people[index].date = Date()
        } else {
            people[index].date = Shanghai.clamped(date)
        }
        people[index].isLive = live
        refresh()
    }

    func setDate(iso: String, for index: Int) {
        guard people.indices.contains(index),
              let date = Shanghai.replacingYMD(people[index].date, iso: iso) else { return }
        let live = Shanghai.isSameDay(date, Date())
        setDate(date, for: index, live: live)
    }

    func step(days: Int) {
        let index = focusIndex
        let current = people[index].date
        let next = Shanghai.stepped(current, days: days)
        guard !Shanghai.isSameDay(next, current) else { return }
        people[index].date = next
        people[index].isLive = false
        refresh()
    }

    func goToday() {
        let index = focusIndex
        people[index].date = Date()
        people[index].isLive = true
        refresh()
    }

    func setName(_ name: String, for index: Int) {
        guard people.indices.contains(index) else { return }
        var cleaned = name.replacingOccurrences(of: "\n", with: "")
        cleaned = cleaned.replacingOccurrences(of: "\r", with: "")
        cleaned = cleaned.replacingOccurrences(of: "\t", with: "")
        if cleaned.count > 16 {
            cleaned = String(cleaned.prefix(16))
        }
        people[index].name = cleaned
    }

    func refreshLiveDates() {
        tickLive()
    }

    private func startClock() {
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tickLive()
            }
        }
    }

    private func tickLive() {
        guard people.contains(where: { $0.isLive }) else { return }
        let now = Date()
        for index in people.indices where people[index].isLive {
            people[index].date = now
        }
        refresh()
    }

    private func assignPoems() {
        if mode == .dual {
            for index in people.indices {
                people[index].poem = nil
                people[index].poemKey = ""
            }
            return
        }
        for index in people.indices {
            guard let info = people[index].info else { continue }
            let key = info.isMidAutumn ? "中秋" : info.name
            if people[index].poem != nil, people[index].poemKey == key { continue }
            let other = people[index == 0 ? 1 : 0]
            let avoid = other.poem?.text
            let next: Poem?
            if key == "中秋" {
                next = PoemLibrary.shared.pickMidAutumn(avoiding: avoid)
            } else {
                next = PoemLibrary.shared.pick(forPhase: info.name, avoiding: avoid)
            }
            people[index].poem = next
            people[index].poemKey = key
        }
    }
}

@MainActor
extension MoonStore {
    func nameBinding(for index: Int) -> Binding<String> {
        Binding(
            get: { self.people[index].name },
            set: { self.setName($0, for: index) }
        )
    }

    func dateBinding(for index: Int) -> Binding<Date> {
        Binding(
            get: { self.people[index].date },
            set: { value in
                self.selectPerson(index)
                let live = Shanghai.isSameDay(value, Date())
                self.setDate(value, for: index, live: live)
            }
        )
    }
}
