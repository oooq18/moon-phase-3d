import Foundation
import simd

struct StarVertex {
    var position: SIMD4<Float>
    var color: SIMD4<Float>
    var size: Float
    var halo: Float
    var phase: Float
    var twinkle: Float
    var depth: Float
}

/// The bright half of the night sky, taken from the HYG database (which merges
/// Hipparcos, Yale BSC, and Gaia). Stars down to magnitude 7.5 are kept: still
/// a small buffer, but dense enough that the sky reads as a real star field
/// rather than a handful of dots.
enum StarFieldBuilder {
    static var debugSummary = "stars ?"
    private static let starRadius: Double = 380

    static func make() -> [StarVertex] {
        let fallback: [[Double]] = [
            [6.7525, -16.716, -1.44, -0.1],
            [6.399, -52.696, -0.62, 0.2],
            [14.261, 19.182, -0.05, 0.8],
            [14.660, -60.835, -0.01, 0.9],
            [18.615, 38.784, 0.03, 0.0],
            [5.278, 45.998, 0.08, 0.4],
            [5.242, 8.202, 0.18, -0.2],
            [7.655, 5.225, 0.40, 0.0],
            [5.919, 7.407, 0.45, 1.2],
            [1.629, -57.237, 0.46, -0.1],
            [14.064, -60.373, 0.61, 0.1],
            [19.846, 8.868, 0.76, 0.2],
            [12.443, -63.099, 0.77, 0.0],
            [4.599, 16.509, 0.85, 1.1],
            [16.490, -26.432, 0.96, 1.4],
            [13.420, -11.161, 0.98, -0.1],
            [7.755, 28.026, 1.14, 0.6],
            [22.961, -29.622, 1.16, 0.0],
            [20.690, 45.280, 1.25, -0.1],
            [10.140, 11.967, 1.35, -0.2],
        ]

        var rows: [[Double]] = []
        if let url = Bundle.main.url(forResource: "bright_stars", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([[Double]].self, from: data),
           !decoded.isEmpty {
            rows = decoded
        } else {
            rows = fallback
        }

        var vertices: [StarVertex] = []
        vertices.reserveCapacity(rows.count)

        for row in rows where row.count >= 4 {
            let raHours = row[0]
            let decDegrees = row[1]
            let magnitude = row[2]
            let colorIndex = row[3]

            let ra = raHours * .pi / 12
            let dec = decDegrees * .pi / 180
            let direction = SIMD3<Double>(
                cos(dec) * cos(ra),
                sin(dec),
                cos(dec) * sin(ra)
            )

            let flux = pow(10, -0.4 * (magnitude - 6.5))
            let gain = min(2.4, 0.10 + 0.30 * pow(flux, 0.32))
            let tint = starTint(colorIndex)
            let brightness = clamp((6.5 - magnitude) / 8.0, 0, 1)
            let size = 1.35 + 2.2 * pow(brightness, 2.2)
            let halo = magnitude < 1.8
                ? clamp(pow((1.8 - magnitude) / 3.4, 2), 0, 1)
                : 0
            let twinkle = magnitude < 4
                ? 0.008 + 0.018 * pow(brightness, 2)
                : 0

            vertices.append(StarVertex(
                position: SIMD4<Float>(
                    Float(direction.x * starRadius),
                    Float(direction.y * starRadius),
                    Float(direction.z * starRadius),
                    0
                ),
                color: SIMD4<Float>(
                    Float(tint.x * gain),
                    Float(tint.y * gain),
                    Float(tint.z * gain),
                    0
                ),
                size: Float(size),
                halo: Float(halo),
                phase: Float((raHours * 6.2831853).truncatingRemainder(dividingBy: 6.2831853)),
                twinkle: Float(twinkle),
                depth: 1
            ))
        }
#if DEBUG
        NSLog("StarFieldBuilder: %d stars", vertices.count)
        debugSummary = "stars \(vertices.count) stride \(MemoryLayout<StarVertex>.stride)"
#endif
        return vertices
    }

    private static func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
        min(high, max(low, value))
    }

    private static func starTint(_ colorIndex: Double) -> SIMD3<Double> {
        let temperature = 4600 * (
            1 / (0.92 * colorIndex + 1.7) +
            1 / (0.92 * colorIndex + 0.62)
        )
        let rgb = kelvinToRGB(temperature)
        let neutral = SIMD3<Double>(0.86, 0.88, 0.92)
        return rgb * 0.88 + neutral * 0.12
    }

    private static func kelvinToRGB(_ kelvin: Double) -> SIMD3<Double> {
        let temperature = kelvin / 100
        let red: Double
        let green: Double
        let blue: Double
        if temperature <= 66 {
            red = 255
            green = 99.4708025861 * log(temperature) - 161.1195681661
        } else {
            red = 329.698727446 * pow(temperature - 60, -0.1332047592)
            green = 288.1221695283 * pow(temperature - 60, -0.0755148492)
        }
        if temperature >= 66 {
            blue = 255
        } else if temperature <= 19 {
            blue = 0
        } else {
            blue = 138.5177312231 * log(temperature - 10) - 305.0447927307
        }
        func channel(_ value: Double) -> Double {
            min(255, max(0, value)) / 255
        }
        return SIMD3<Double>(channel(red), channel(green), channel(blue))
    }
}
