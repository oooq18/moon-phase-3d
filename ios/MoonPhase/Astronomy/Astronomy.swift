import Foundation
import simd

// MARK: - Shanghai civil time

/// The observatory keeps a flat UTC+8 for the whole picker range, the same
/// way the web build does. IANA Asia/Shanghai is not a flat eight hours in
/// 1900 and some later years, so a fixed offset is deliberate.
enum Shanghai {
    static let offset: TimeInterval = 8 * 60 * 60
    static let timeZone = TimeZone(secondsFromGMT: 8 * 60 * 60)!

    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.locale = Locale(identifier: "zh_Hans_CN")
        return calendar
    }()

    struct Parts {
        var year: Int
        var month: Int
        var day: Int
        var hour: Int
        var minute: Int
        var second: Int
    }

    static func parts(of date: Date) -> Parts {
        let components = calendar.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: date
        )
        return Parts(
            year: components.year ?? 1970,
            month: components.month ?? 1,
            day: components.day ?? 1,
            hour: components.hour ?? 0,
            minute: components.minute ?? 0,
            second: components.second ?? 0
        )
    }

    /// Whole Shanghai civil days since the Unix epoch.
    static func dayIndex(_ date: Date) -> Int {
        Int(floor((date.timeIntervalSince1970 + offset) / 86_400))
    }

    static func date(
        year: Int,
        month: Int,
        day: Int,
        hour: Int = 12,
        minute: Int = 0,
        second: Int = 0
    ) -> Date? {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        components.second = second
        return calendar.date(from: components)
    }

    static func addDays(_ date: Date, _ days: Int) -> Date {
        calendar.date(byAdding: .day, value: days, to: date) ?? date
    }

    static func iso(_ date: Date) -> String {
        let parts = parts(of: date)
        return String(format: "%04d-%02d-%02d", parts.year, parts.month, parts.day)
    }

    static func yearMonthDay(_ date: Date) -> String {
        let parts = parts(of: date)
        return "\(parts.year)年\(parts.month)月\(parts.day)日"
    }

    static func monthDay(_ date: Date) -> String {
        let parts = parts(of: date)
        return "\(parts.month)月\(parts.day)日"
    }

    static func isSameDay(_ a: Date, _ b: Date) -> Bool {
        iso(a) == iso(b)
    }

    static func isCivilISOInRange(_ iso: String) -> Bool {
        guard let value = parseISO(iso) else { return false }
        let key = value.year * 10_000 + value.month * 100 + value.day
        return key >= 10_000_101 && key <= 99_991_231
    }

    static func parseISO(_ source: String) -> (year: Int, month: Int, day: Int)? {
        let trimmed = source.trimmingCharacters(in: .whitespacesAndNewlines)
        let segments = trimmed.split(separator: "-", omittingEmptySubsequences: false)
        guard segments.count == 3,
              segments[0].count == 4,
              segments[1].count == 2,
              segments[2].count == 2,
              let year = Int(segments[0]),
              let month = Int(segments[1]),
              let day = Int(segments[2]),
              month >= 1, month <= 12,
              day >= 1, day <= 31 else { return nil }
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = 4
        guard let probe = calendar.date(from: components) else { return nil }
        let check = parts(of: probe)
        guard check.year == year, check.month == month, check.day == day else { return nil }
        return (year, month, day)
    }

    /// Keep the clock but replace the civil Shanghai date.
    static func replacingYMD(_ date: Date, iso: String) -> Date? {
        guard let value = parseISO(iso) else { return nil }
        let clock = parts(of: date)
        return self.date(
            year: value.year,
            month: value.month,
            day: value.day,
            hour: clock.hour,
            minute: clock.minute,
            second: clock.second
        )
    }

    static func clamped(_ date: Date) -> Date {
        let text = iso(date)
        if text < "1000-01-01" {
            return replacingYMD(date, iso: "1000-01-01") ?? date
        }
        if text > "9999-12-31" {
            return replacingYMD(date, iso: "9999-12-31") ?? date
        }
        return date
    }

    static func stepped(_ date: Date, days: Int) -> Date {
        clamped(addDays(date, days))
    }

    static func todayStart() -> Date {
        let now = Date()
        let clock = parts(of: now)
        return self.date(year: clock.year, month: clock.month, day: clock.day, hour: 12) ?? now
    }

    static func yearFraction(_ date: Date) -> Double {
        let parts = parts(of: date)
        let dayOfYear = calendar.ordinality(of: .day, in: .year, for: date) ?? 1
        return Double(parts.year) + Double(dayOfYear) / 365.25
    }
}

// MARK: - Lunar and solar positions (Meeus)

enum LunarMath {
    static let kmPerAU = 149_597_870.7
    static let synodicMonth = 29.530_588_861
    static let newMoonEpochJD = 2_451_550.097_66

    static func julianDay(_ date: Date) -> Double {
        date.timeIntervalSince1970 / 86_400 + 2_440_587.5
    }

    static func date(julianDay jd: Double) -> Date {
        Date(timeIntervalSince1970: (jd - 2_440_587.5) * 86_400)
    }

    static func normalize(_ degrees: Double) -> Double {
        var value = degrees.truncatingRemainder(dividingBy: 360)
        if value < 0 { value += 360 }
        return value
    }

    static func radians(_ degrees: Double) -> Double {
        degrees * .pi / 180
    }

    static func degrees(_ radians: Double) -> Double {
        radians * 180 / .pi
    }

    static func deltaT(secondsForYear year: Double) -> Double {
        let y = year
        if y < 500 {
            let u = y / 100
            return 10_583.6 - 1_014.41 * u + 33.78311 * pow(u, 2)
                - 5.952053 * pow(u, 3) - 0.1798452 * pow(u, 4)
                + 0.022174192 * pow(u, 5) + 0.0090316521 * pow(u, 6)
        }
        if y < 1600 {
            let u = (y - 1000) / 100
            return 1_574.2 - 556.01 * u + 71.23472 * pow(u, 2)
                + 0.319781 * pow(u, 3) - 0.8503463 * pow(u, 4)
                - 0.005050998 * pow(u, 5) + 0.0083572073 * pow(u, 6)
        }
        if y < 1700 {
            let t = y - 1600
            return 120 - 0.9808 * t - 0.01532 * t * t + pow(t, 3) / 7_129
        }
        if y < 1800 {
            let t = y - 1700
            return 8.83 + 0.1603 * t - 0.0059285 * t * t
                + 0.00013336 * pow(t, 3) - pow(t, 4) / 1_174_000
        }
        if y < 1860 {
            let t = y - 1800
            return 13.72 - 0.332447 * t + 0.0068612 * pow(t, 2)
                + 0.0041116 * pow(t, 3) - 0.00037436 * pow(t, 4)
                + 0.0000121272 * pow(t, 5) - 0.0000001699 * pow(t, 6)
                + 0.000000000875 * pow(t, 7)
        }
        if y < 1900 {
            let t = y - 1860
            return 7.62 + 0.5737 * t - 0.251754 * pow(t, 2)
                + 0.01680668 * pow(t, 3) - 0.0004473624 * pow(t, 4)
                + pow(t, 5) / 233_174
        }
        if y < 1920 {
            let t = y - 1900
            return -2.79 + 1.494119 * t - 0.0598939 * pow(t, 2)
                + 0.0061966 * pow(t, 3) - 0.000197 * pow(t, 4)
        }
        if y < 1941 {
            let t = y - 1920
            return 21.20 + 0.84493 * t - 0.076100 * pow(t, 2) + 0.0020936 * pow(t, 3)
        }
        if y < 1961 {
            let t = y - 1950
            return 29.07 + 0.407 * t - pow(t, 2) / 233 + pow(t, 3) / 2_547
        }
        if y < 1986 {
            let t = y - 1975
            return 45.45 + 1.067 * t - pow(t, 2) / 260 - pow(t, 3) / 718
        }
        if y < 2005 {
            let t = y - 2000
            return 63.86 + 0.3345 * t - 0.060374 * pow(t, 2)
                + 0.0017275 * pow(t, 3) + 0.000651814 * pow(t, 4)
                + 0.00002373599 * pow(t, 5)
        }
        if y < 2050 {
            let t = y - 2000
            return 62.92 + 0.32217 * t + 0.005589 * t * t
        }
        if y < 2150 {
            return -20 + 32 * pow((y - 1820) / 100, 2) - 0.5628 * (2150 - y)
        }
        let u = (y - 1820) / 100
        return -20 + 32 * u * u
    }

    // Table 47.A, reduced to the terms that carry visible precision.
    private static let periodicLongitude: [(d: Int, m: Int, mp: Int, f: Int, l: Double, r: Double)] = [
        (0, 0, 1, 0, 6_288_774, -20_905_355),
        (2, 0, -1, 0, 1_274_027, -3_699_111),
        (2, 0, 0, 0, 658_314, -2_955_968),
        (0, 0, 2, 0, 213_618, -569_925),
        (0, 1, 0, 0, -185_116, 48_888),
        (0, 0, 0, 2, -114_332, -3_149),
        (2, 0, -2, 0, 58_793, 246_158),
        (2, -1, -1, 0, 57_066, -152_138),
        (2, 0, 1, 0, 53_322, -170_733),
        (2, -1, 0, 0, 45_758, -204_586),
        (0, 1, -1, 0, -40_923, -129_620),
        (1, 0, 0, 0, -34_720, 108_743),
        (0, 1, 1, 0, -30_383, 104_755),
        (2, 0, 0, -2, 15_327, 10_321),
        (0, 0, 1, 2, -12_528, 0),
        (0, 0, 1, -2, 10_980, 79_661),
        (4, 0, -1, 0, 10_675, -34_782),
        (0, 0, 3, 0, 10_034, -23_210),
        (4, 0, -2, 0, 8_548, -21_636),
        (2, 1, -1, 0, -7_888, 24_208),
        (2, 1, 0, 0, -6_766, 30_824),
        (0, 1, -2, 0, -5_163, -8_379),
        (2, 0, 1, -2, 4_987, -16_675),
        (2, -1, 1, 0, 4_036, -12_831),
        (2, -2, 0, 0, 3_994, -10_445),
        (0, 1, 2, 0, 3_861, -11_650),
        (2, -2, -1, 0, 3_665, 14_403),
        (2, 0, -1, 2, -2_689, -7_003),
        (2, 0, 0, 2, -2_602, 0),
        (0, 2, -1, 0, -2_348, 10_056),
        (2, -2, 0, 2, 2_236, -9_884),
        (2, 0, 2, -2, 2_236, 5_751),
        (0, 2, 0, 0, 2_117, -2_057),
        (0, 1, -1, -2, -1_773, -3_551),
        (0, 0, 1, 0, 884, -1_018),
        (2, 0, -2, 2, 612, 0),
        (0, 0, 2, 2, 589, 0),
        (0, 0, 2, -2, -525, -1_224),
        (4, -1, -1, 0, 493, -356),
        (0, 0, 0, 3, 457, -205),
        (4, 0, -3, 0, 438, 0),
        (1, 1, 0, 0, 397, -124),
        (2, 1, 1, 0, -380, -277),
        (2, 0, 0, -1, 362, 0),
        (0, 1, 2, 2, 339, 0),
        (0, 1, -1, -2, 331, 0),
        (0, 2, 1, 0, -316, 0),
        (0, 0, 1, -1, -291, 0),
        (0, 1, 0, 2, -284, 0),
        (0, 0, 2, 3, -277, 0),
        (0, 1, -2, -2, -269, 0),
    ]

    private static let periodicLatitude: [(d: Int, m: Int, mp: Int, f: Int, b: Double)] = [
        (0, 0, 0, 1, 5_128_122),
        (0, 0, 1, 1, 280_602),
        (0, 0, 1, -1, 277_693),
        (2, 0, 0, -1, 173_237),
        (2, 0, -1, 1, 55_413),
        (2, 0, -1, -1, 46_271),
        (2, 0, 0, 1, 32_573),
        (0, 0, 2, 1, 17_198),
        (2, 0, 1, -1, 9_266),
        (0, 0, 2, -1, 8_822),
        (2, -1, 0, -1, 8_216),
        (2, 0, -2, -1, 4_324),
        (2, 0, 1, 1, 4_200),
        (2, 1, 0, -1, -3_359),
        (2, -1, -1, 1, 2_463),
        (2, -1, 0, 1, 2_211),
        (2, -1, -1, -1, 2_065),
        (0, 1, -1, -1, -1_870),
        (4, 0, -1, -1, 1_828),
        (0, 1, 0, 1, -1_794),
        (0, 0, 0, 3, -1_749),
        (0, 1, -1, 1, -1_565),
        (1, 0, 0, 1, -1_491),
        (0, 1, 1, 1, -1_475),
        (0, 1, 1, -1, -1_410),
        (0, 1, 0, -1, -1_344),
        (1, 0, 0, -1, -1_335),
        (0, 0, 3, 1, 1_107),
        (4, 0, 0, -1, 1_021),
        (4, 0, -1, 1, 833),
        (0, 0, 1, -3, 777),
        (4, 0, -2, 1, 671),
        (2, 0, 0, -3, 607),
        (2, 0, 2, -1, 596),
        (2, -1, 1, -1, 491),
        (2, 0, -2, 1, -451),
        (0, 0, 3, -1, 439),
        (2, 0, 2, 1, 422),
        (2, 0, -3, -1, 421),
        (2, 1, -1, 1, -366),
        (2, 1, 0, 1, -351),
        (4, 0, 0, 1, 331),
        (2, -1, 1, 1, 315),
        (2, -2, 0, -1, 302),
        (0, 0, 1, 3, -283),
        (2, 1, 1, -1, -229),
        (1, 1, 0, -1, 223),
        (1, 1, 0, 1, 223),
        (0, 1, -2, 1, -220),
        (2, 1, -1, -1, -220),
        (1, 0, 1, 1, -185),
        (2, -1, -2, -1, 181),
        (0, 1, 2, 1, -177),
        (4, 0, -2, -1, 176),
        (4, -1, -1, -1, 166),
        (1, 0, 1, -1, -164),
        (4, 0, 1, -1, 132),
        (1, 0, -1, -1, -119),
        (4, -1, 0, -1, 115),
        (2, -2, 0, 1, 107),
    ]

    struct MoonPosition {
        var longitude: Double
        var latitude: Double
        var distanceKm: Double
    }

    static func moonPosition(julianDay jd: Double) -> MoonPosition {
        let t = (jd - 2_451_545.0) / 36_525
        let lp = 218.3164477 + 481_267.881_234_21 * t - 0.0015786 * t * t
            + pow(t, 3) / 538_841 - pow(t, 4) / 65_194_000
        let d = 297.8501921 + 445_267.111_403_4 * t - 0.0018819 * t * t
            + pow(t, 3) / 545_868 - pow(t, 4) / 113_065_000
        let m = 357.5291092 + 35_999.050_290_9 * t - 0.0001536 * t * t
            + pow(t, 3) / 24_490_000
        let mp = 134.9633964 + 477_198.867_505_5 * t + 0.0087414 * t * t
            + pow(t, 3) / 69_699 - pow(t, 4) / 14_712_000
        let f = 93.2720950 + 483_202.017_523_3 * t - 0.0036539 * t * t
            - pow(t, 3) / 3_526_000 + pow(t, 4) / 863_310_000

        let a1 = 119.75 + 131.849 * t
        let a2 = 53.09 + 479_264.290 * t
        let a3 = 313.45 + 481_266.484 * t
        let e = 1 - 0.002516 * t - 0.0000074 * t * t

        var sumL = 0.0
        var sumR = 0.0
        for term in periodicLongitude {
            let argument = radians(Double(term.d) * d + Double(term.m) * m
                + Double(term.mp) * mp + Double(term.f) * f)
            let factor = pow(e, Double(abs(term.m)))
            sumL += term.l * factor * sin(argument)
            sumR += term.r * factor * cos(argument)
        }

        var sumB = 0.0
        for term in periodicLatitude {
            let argument = radians(Double(term.d) * d + Double(term.m) * m
                + Double(term.mp) * mp + Double(term.f) * f)
            sumB += term.b * pow(e, Double(abs(term.m))) * sin(argument)
        }

        sumL += 3_958 * sin(radians(a1))
            + 1_962 * sin(radians(lp - f))
            + 318 * sin(radians(a2))
        sumB += -2_235 * sin(radians(lp))
            + 382 * sin(radians(a3))
            + 175 * sin(radians(a1 - f))
            + 175 * sin(radians(a1 + f))
            + 127 * sin(radians(lp - mp))
            - 115 * sin(radians(lp + mp))

        return MoonPosition(
            longitude: normalize(lp + sumL / 1_000_000),
            latitude: sumB / 1_000_000,
            distanceKm: 385_000.56 + sumR / 1_000
        )
    }

    static func sunApparentLongitude(julianDay jd: Double) -> Double {
        let t = (jd - 2_451_545.0) / 36_525
        let l0 = normalize(280.46646 + 36_000.76983 * t + 0.0003032 * t * t)
        let m = normalize(357.52911 + 35_999.05029 * t - 0.0001537 * t * t)
        let c = (1.914602 - 0.004817 * t - 0.000014 * t * t) * sin(radians(m))
            + (0.019993 - 0.000101 * t) * sin(radians(2 * m))
            + 0.000289 * sin(radians(3 * m))
        let trueLongitude = l0 + c
        return normalize(trueLongitude - 0.00569 - 0.00478 * sin(radians(125.04 - 1_934.136 * t)))
    }

    static func obliquity(julianDay jd: Double) -> Double {
        let t = (jd - 2_451_545.0) / 36_525
        return 23.43929111 - 0.0130042 * t - 0.00000016 * t * t + 0.000000504 * pow(t, 3)
    }

    static func equatorialUnit(longitude: Double, latitude: Double, julianDay jd: Double) -> SIMD3<Double> {
        let epsilon = radians(obliquity(julianDay: jd))
        let lon = radians(longitude)
        let lat = radians(latitude)
        let x = cos(lat) * cos(lon)
        let y = cos(lat) * sin(lon) * cos(epsilon) - sin(lat) * sin(epsilon)
        let z = cos(lat) * sin(lon) * sin(epsilon) + sin(lat) * cos(epsilon)
        return SIMD3<Double>(x, y, z)
    }

    // MARK: New moons

    static func newMoonDate(k: Int) -> Date {
        let t = Double(k) / 1_236.85
        var jde = newMoonEpochJD + synodicMonth * Double(k)
            + 0.00015437 * t * t - 0.000000150 * pow(t, 3)
            + 0.00000000073 * pow(t, 4)

        let e = 1 - 0.002516 * t - 0.0000074 * t * t
        let m = normalize(2.5534 + 29.10535670 * Double(k) - 0.0000014 * t * t - 0.00000011 * pow(t, 3))
        let mp = normalize(201.5643 + 385.81693528 * Double(k) + 0.0107582 * t * t
            + 0.00001238 * pow(t, 3) - 0.000000058 * pow(t, 4))
        let f = normalize(160.7108 + 390.67050284 * Double(k) - 0.0016118 * t * t
            - 0.00000227 * pow(t, 3) + 0.000000011 * pow(t, 4))
        let omega = normalize(124.7746 - 1.56375588 * Double(k)
            + 0.0020672 * t * t + 0.00000215 * pow(t, 3))

        var correction = -0.40720 * sin(radians(mp))
            + 0.17241 * e * sin(radians(m))
            + 0.01608 * sin(radians(2 * mp))
            + 0.01039 * sin(radians(2 * f))
            + 0.00739 * e * sin(radians(mp - m))
            - 0.00514 * e * sin(radians(mp + m))
            + 0.00208 * e * e * sin(radians(2 * m))
            - 0.00111 * sin(radians(mp - 2 * f))
            - 0.00057 * sin(radians(mp + 2 * f))
            + 0.00056 * e * sin(radians(2 * mp + m))
            - 0.00042 * sin(radians(3 * mp))
            + 0.00042 * e * sin(radians(m + 2 * f))
            + 0.00038 * e * sin(radians(m - 2 * f))
            - 0.00024 * e * sin(radians(2 * mp - m))
            - 0.00017 * sin(radians(omega))
            - 0.00007 * sin(radians(mp + 2 * m))
            + 0.00004 * sin(radians(2 * mp - 2 * f))
            + 0.00004 * sin(radians(3 * m))
            + 0.00003 * sin(radians(mp + m - 2 * f))
            + 0.00003 * sin(radians(2 * mp + 2 * f))
            - 0.00003 * sin(radians(mp + m + 2 * f))
            + 0.00003 * sin(radians(mp - m + 2 * f))
            - 0.00002 * sin(radians(mp - m - 2 * f))
            - 0.00002 * sin(radians(3 * mp + m))
            + 0.00002 * sin(radians(4 * mp))

        let a: [Double] = [
            299.77 + 0.107408 * Double(k) - 0.009173 * t * t,
            251.88 + 0.016321 * Double(k),
            251.83 + 26.651886 * Double(k),
            349.42 + 36.412478 * Double(k),
            84.66 + 18.206239 * Double(k),
            141.74 + 53.303771 * Double(k),
            207.14 + 2.453732 * Double(k),
            154.84 + 7.306860 * Double(k),
            34.52 + 27.261239 * Double(k),
            207.19 + 0.121824 * Double(k),
            291.34 + 1.844379 * Double(k),
            161.72 + 24.198154 * Double(k),
            239.56 + 25.513099 * Double(k),
            331.55 + 3.592518 * Double(k),
        ]
        let coefficient: [Double] = [
            0.000325, 0.000165, 0.000164, 0.000126, 0.000110,
            0.000062, 0.000060, 0.000056, 0.000047, 0.000042,
            0.000040, 0.000037, 0.000035, 0.000023,
        ]
        for index in 0..<14 {
            correction += coefficient[index] * sin(radians(a[index]))
        }
        jde += correction

        let provisional = date(julianDay: jde)
        let delta = deltaT(secondsForYear: Shanghai.yearFraction(provisional))
        return date(julianDay: jde - delta / 86_400)
    }

    static func previousNewMoon(before date: Date) -> Date? {
        let jd = julianDay(date)
        let estimate = Int(floor((jd - newMoonEpochJD) / synodicMonth))
        var best: Date?
        for k in (estimate - 2)...(estimate + 2) {
            let candidate = newMoonDate(k: k)
            if candidate <= date {
                if best == nil || candidate > best! { best = candidate }
            }
        }
        return best
    }

    static func ageDays(_ date: Date) -> Double {
        guard let previous = previousNewMoon(before: date) else {
            return normalize(phaseAngleDegrees(date)) / 360 * synodicMonth
        }
        let age = date.timeIntervalSince(previous) / 86_400
        if age < 0 { return 0 }
        if age > 40 { return normalize(phaseAngleDegrees(date)) / 360 * synodicMonth }
        return age
    }

    static func phaseAngleDegrees(_ date: Date) -> Double {
        let jd = julianDay(date)
        let moon = moonPosition(julianDay: jd)
        let sun = sunApparentLongitude(julianDay: jd)
        return normalize(moon.longitude - sun)
    }

    // MARK: Solar longitude search

    static func normalizedDifference(_ longitude: Double, target: Double) -> Double {
        var difference = (longitude - target).truncatingRemainder(dividingBy: 360)
        if difference > 180 { difference -= 360 }
        if difference <= -180 { difference += 360 }
        return difference
    }

    /// Find the instant the Sun reaches `target` longitude inside a window.
    static func searchSunLongitude(_ target: Double, from startJD: Double, days: Double) -> Double? {
        let steps = max(1, Int(ceil(days)))
        var previousT = startJD
        var previousDiff = normalizedDifference(sunApparentLongitude(julianDay: startJD), target: target)
        for index in 1...steps {
            let t = startJD + Double(index)
            let diff = normalizedDifference(sunApparentLongitude(julianDay: t), target: target)
            if previousDiff <= 0 && diff > 0 {
                var low = previousT
                var high = t
                for _ in 0..<32 {
                    let mid = (low + high) / 2
                    let midDiff = normalizedDifference(sunApparentLongitude(julianDay: mid), target: target)
                    if midDiff <= 0 { low = mid } else { high = mid }
                }
                return (low + high) / 2
            }
            previousT = t
            previousDiff = diff
        }
        return nil
    }
}

// MARK: - Chinese lunisolar calendar

struct ChineseLunarDate: Equatable {
    var month: Int
    var day: Int
    var isLeap: Bool
}

enum ChineseCalendar {
    private static let majorTermMonths: [Int: Int] = [
        330: 1, 0: 2, 30: 3, 60: 4, 90: 5, 120: 6,
        150: 7, 180: 8, 210: 9, 240: 10, 270: 11, 300: 12,
    ]

    private static var cache: [Int: ChineseLunarDate] = [:]
    private static var missingDays: Set<Int> = []

    static func lunarDate(for date: Date) -> ChineseLunarDate? {
        let day = Shanghai.dayIndex(date)
        if let cached = cache[day] { return cached }
        if missingDays.contains(day) { return nil }
        let value = compute(date)
        if let value {
            cache[day] = value
        } else {
            missingDays.insert(day)
        }
        return value
    }

    static func isMidAutumn(_ date: Date) -> Bool {
        guard let lunar = lunarDate(for: date) else { return false }
        return lunar.month == 8 && lunar.day == 15 && !lunar.isLeap
    }

    private static func collectNewMoons(from start: Date, to end: Date) -> [Date] {
        var moons: [Date] = []
        let startJD = LunarMath.julianDay(start)
        var k = Int(floor((startJD - LunarMath.newMoonEpochJD) / LunarMath.synodicMonth)) - 2
        while true {
            let when = LunarMath.newMoonDate(k: k)
            if when >= end { break }
            if when >= start { moons.append(when) }
            k += 1
        }
        return moons
    }

    private static func collectSolstices(from start: Date, to end: Date) -> [Date] {
        var found: [Date] = []
        var cursor = Shanghai.addDays(start, -30)
        while cursor < end {
            if let hit = LunarMath.searchSunLongitude(
                270,
                from: LunarMath.julianDay(cursor),
                days: 40
            ) {
                let when = LunarMath.date(julianDay: hit)
                if when >= start && when < end {
                    if let last = found.last, when.timeIntervalSince(last) <= 100 * 86_400.0 {
                        // Too close to be a second solstice.
                    } else {
                        found.append(when)
                    }
                }
                cursor = Shanghai.addDays(when, 300)
            } else {
                cursor = Shanghai.addDays(cursor, 20)
            }
        }
        return found
    }

    private static func monthIndex(_ moons: [Date], containing instant: Date) -> Int {
        let day = Shanghai.dayIndex(instant)
        var index = -1
        for (offset, moon) in moons.enumerated() {
            if Shanghai.dayIndex(moon) <= day { index = offset } else { break }
        }
        return index
    }

    /// The 中气 whose Shanghai civil date sits in this lunar month.
    private static func majorTermLongitude(startMoon: Date, endMoon: Date) -> Int? {
        let startDay = Shanghai.dayIndex(startMoon)
        let endDay = Shanghai.dayIndex(endMoon)
        guard endDay > startDay else { return nil }
        let opening = Shanghai.addDays(startMoon, -1)
        let longitude = LunarMath.sunApparentLongitude(julianDay: LunarMath.julianDay(opening))
        var target = ceil((longitude - 0.0001) / 30) * 30
        if target >= 360 { target -= 360 }
        guard let hit = LunarMath.searchSunLongitude(
            target,
            from: LunarMath.julianDay(opening),
            days: Double(endDay - startDay + 3)
        ) else { return nil }
        let termDay = Shanghai.dayIndex(LunarMath.date(julianDay: hit))
        guard termDay >= startDay && termDay < endDay else { return nil }
        let rounded = Int(round(LunarMath.sunApparentLongitude(julianDay: hit) / 30) * 30)
        return ((rounded % 360) + 360) % 360
    }

    private static func compute(_ date: Date) -> ChineseLunarDate? {
        let dayIndex = Shanghai.dayIndex(date)
        let start = Shanghai.addDays(date, -450)
        let end = Shanghai.addDays(date, 450)
        let moons = collectNewMoons(from: start, to: end)
        let solstices = collectSolstices(from: start, to: end)
        guard !moons.isEmpty else { return nil }

        var startIndex = -1
        for (offset, moon) in moons.enumerated() {
            if Shanghai.dayIndex(moon) <= dayIndex { startIndex = offset } else { break }
        }
        guard startIndex >= 0, startIndex + 1 < moons.count else { return nil }
        let day = dayIndex - Shanghai.dayIndex(moons[startIndex]) + 1

        var anchors: [Int] = []
        for solstice in solstices {
            let index = monthIndex(moons, containing: solstice)
            if index >= 0, anchors.last != index { anchors.append(index) }
        }

        var from = -1
        var to = -1
        if anchors.count > 1 {
            for index in 0..<(anchors.count - 1) {
                if anchors[index] <= startIndex && startIndex < anchors[index + 1] {
                    from = anchors[index]
                    to = anchors[index + 1]
                    break
                }
            }
        }
        guard from >= 0, to > from else { return nil }

        let span = to - from
        var lastNamed = 10
        var leapUsed = false
        for index in from..<to {
            let term = majorTermLongitude(startMoon: moons[index], endMoon: moons[index + 1])
            let month: Int
            let leap: Bool
            if let term, let mapped = majorTermMonths[term] {
                month = mapped
                lastNamed = mapped
                leap = false
            } else if !leapUsed && span >= 13 {
                leap = true
                leapUsed = true
                month = lastNamed
            } else {
                month = lastNamed == 12 ? 1 : lastNamed + 1
                lastNamed = month
                leap = false
            }
            if index == startIndex {
                return ChineseLunarDate(month: month, day: day, isLeap: leap)
            }
        }
        return nil
    }
}

// MARK: - Public lunar model

struct LunarInfo: Equatable {
    var phaseDegrees: Double
    var phaseAngle: Double
    var illuminated: Double
    var distanceKm: Double
    var ageDays: Double
    var name: String
    var sunDirection: SIMD3<Double>
    var lunarDate: ChineseLunarDate?
    var isMidAutumn: Bool
}

enum LunarEngine {
    static let phaseNames = ["新月", "蛾眉月", "上弦月", "盈凸月", "满月", "亏凸月", "下弦月", "残月"]

    static func phaseName(_ phase: Double) -> String {
        let value = LunarMath.normalize(phase)
        if value < 12 || value >= 348 { return "新月" }
        if value < 84 { return "蛾眉月" }
        if value < 96 { return "上弦月" }
        if value < 168 { return "盈凸月" }
        if value < 192 { return "满月" }
        if value < 264 { return "亏凸月" }
        if value < 276 { return "下弦月" }
        return "残月"
    }

    static func compute(_ date: Date) -> LunarInfo {
        let jd = LunarMath.julianDay(date)
        let moon = LunarMath.moonPosition(julianDay: jd)
        let sunLongitude = LunarMath.sunApparentLongitude(julianDay: jd)
        let phase = LunarMath.normalize(moon.longitude - sunLongitude)

        let moonEquatorial = LunarMath.equatorialUnit(
            longitude: moon.longitude,
            latitude: moon.latitude,
            julianDay: jd
        )
        let sunEquatorial = LunarMath.equatorialUnit(
            longitude: sunLongitude,
            latitude: 0,
            julianDay: jd
        )

        let moonDistanceAU = moon.distanceKm / LunarMath.kmPerAU
        let toSun = simd_normalize(sunEquatorial - moonEquatorial * moonDistanceAU)
        let toEarth = -moonEquatorial
        let cosine = max(-1, min(1, simd_dot(toSun, toEarth)))
        let phaseAngle = LunarMath.degrees(acos(cosine))
        let illuminated = (1 + cosine) / 2

        let pole = SIMD3<Double>(0, 0, 1)
        var north = pole - toEarth * simd_dot(pole, toEarth)
        if simd_length(north) < 1e-8 { north = SIMD3<Double>(0, 1, 0) }
        north = simd_normalize(north)
        let right = simd_normalize(simd_cross(north, toEarth))
        let light = SIMD3<Double>(
            simd_dot(toSun, right),
            simd_dot(toSun, north),
            simd_dot(toSun, toEarth)
        )

        let lunarDate = ChineseCalendar.lunarDate(for: date)
        return LunarInfo(
            phaseDegrees: phase,
            phaseAngle: phaseAngle,
            illuminated: illuminated,
            distanceKm: moon.distanceKm,
            ageDays: LunarMath.ageDays(date),
            name: phaseName(phase),
            sunDirection: light,
            lunarDate: lunarDate,
            isMidAutumn: lunarDate?.month == 8 && lunarDate?.day == 15 && lunarDate?.isLeap == false
        )
    }
}

// MARK: - Display strings

enum LunarFormat {
    static func distance(_ km: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        formatter.locale = Locale(identifier: "en_US")
        return formatter.string(from: NSNumber(value: round(km))) ?? "\(Int(km))"
    }

    static func illumination(_ fraction: Double) -> String {
        String(format: "%.1f", min(100, max(0, fraction * 100)))
    }

    static func age(_ days: Double) -> String {
        String(format: "%.1f", days)
    }
}
