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

private struct SplitMix64 {
    var state: UInt64

    mutating func next() -> Double {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z = z ^ (z >> 31)
        return Double(z >> 11) / Double(1 << 53)
    }
}

enum StarFieldBuilder {
    private static let countFar = 40_000
    private static let countMid = 5_000
    private static let countBright = 220

    static func make(seed: UInt64) -> (vertices: [StarVertex], band: SIMD3<Float>) {
        var random = SplitMix64(state: seed == 0 ? 0x9E37_79B9 : seed)
        var band = SIMD3<Double>(0.22, 0.91, 0.18)
        let bandAngle = random.next() * .pi * 2
        let bandY = 0.25 + random.next() * 0.25
        let bandXZ = sqrt(1 - bandY * bandY)
        band = SIMD3<Double>(cos(bandAngle) * bandXZ, bandY, sin(bandAngle) * bandXZ)

        var vertices: [StarVertex] = []
        vertices.reserveCapacity(countFar + countMid + countBright)

        let populations: [(count: Int, radiusMin: Double, radiusMax: Double,
                           magMin: Double, magMax: Double, depth: Double,
                           sizeScale: Double, haloScale: Double, dim: Double,
                           plane: Double, spread: Double)] = [
            (countFar, 500, 820, 3.6, 6.2, 1.0, 1.0, 0.0, 0.9, 0.58, 0.13),
            (countMid, 240, 380, 1.5, 4.2, 0.48, 1.05, 0.5, 1.05, 0.2, 0.22),
            (countBright, 118, 186, -1.46, 2.1, 0.0, 1.3, 1.0, 1.2, 0.06, 0.3),
        ]

        for population in populations {
            let points = fillPopulation(
                random: &random,
                count: population.count,
                radiusMin: population.radiusMin,
                radiusMax: population.radiusMax,
                magMin: population.magMin,
                magMax: population.magMax,
                depth: population.depth,
                sizeScale: population.sizeScale,
                haloScale: population.haloScale,
                dim: population.dim,
                plane: population.plane,
                spread: population.spread,
                band: band
            )
            vertices.append(contentsOf: points)
        }
        return (vertices, SIMD3<Float>(Float(band.x), Float(band.y), Float(band.z)))
    }

    private static func fillPopulation(
        random: inout SplitMix64,
        count: Int,
        radiusMin: Double,
        radiusMax: Double,
        magMin: Double,
        magMax: Double,
        depth: Double,
        sizeScale: Double,
        haloScale: Double,
        dim: Double,
        plane: Double,
        spread: Double,
        band: SIMD3<Double>
    ) -> [StarVertex] {
        var vertices: [StarVertex] = []
        vertices.reserveCapacity(count)

        var clusterCenters: [SIMD3<Double>] = []
        if depth < 0.1 {
            let clusterCount = 3 + Int(random.next() * 2)
            for _ in 0..<clusterCount {
                clusterCenters.append(placeOnSphere(&random, radius: 1))
            }
        }

        var voidCenters: [SIMD3<Double>] = []
        let voidCount = 5 + Int(random.next() * 3)
        for _ in 0..<voidCount {
            voidCenters.append(placeOnSphere(&random, radius: 1))
        }

        for index in 0..<count {
            let u = random.next()
            let radius = radiusMin + u * u * (radiusMax - radiusMin)

            var position: SIMD3<Double>
            if depth < 0.1, index < Int(Double(count) * 0.38), !clusterCenters.isEmpty {
                let center = clusterCenters[Int(random.next() * Double(clusterCenters.count))]
                let jitter = 0.09
                let candidate = center + SIMD3<Double>(
                    (random.next() - 0.5) * jitter,
                    (random.next() - 0.5) * jitter,
                    (random.next() - 0.5) * jitter
                )
                position = simd_normalize(candidate) * radius
            } else if plane > 0, random.next() < plane {
                position = placeInBand(&random, radius: radius, spread: spread, band: band)
            } else {
                position = placeOnSphere(&random, radius: radius)
            }

            let direction = position / radius
            var voidFactor = 1.0
            for center in voidCenters {
                let alignment = simd_dot(direction, center)
                if alignment > 0.93 {
                    voidFactor = min(voidFactor, 0.4)
                    break
                }
                if alignment > 0.85 {
                    voidFactor = min(voidFactor, 0.7)
                }
            }

            let magnitude = sampleMagnitude(&random, faint: magMax, bright: magMin)
            let gain = fluxGain(magnitude) * dim * (0.88 + random.next() * 0.2) * voidFactor
            let tint = starTint(&random, magnitude: magnitude)
            let size = pointSize(magnitude) * sizeScale * (0.86 + random.next() * 0.28)
            let halo = haloAmount(magnitude) * haloScale
            var twinkle = 0.0
            if depth < 0.6, random.next() < 0.5 {
                let weight = magnitude < 2.4 ? 1.0 : 0.45
                twinkle = (0.02 + random.next() * 0.032) * weight
            }

            vertices.append(StarVertex(
                position: SIMD4<Float>(Float(position.x), Float(position.y), Float(position.z), 0),
                color: SIMD4<Float>(
                    Float(tint.x * gain),
                    Float(tint.y * gain),
                    Float(tint.z * gain),
                    0
                ),
                size: Float(size),
                halo: Float(halo),
                phase: Float(random.next()),
                twinkle: Float(twinkle),
                depth: Float(depth)
            ))
        }
        return vertices
    }

    private static func placeOnSphere(_ random: inout SplitMix64, radius: Double) -> SIMD3<Double> {
        let z = random.next() * 2 - 1
        let theta = random.next() * .pi * 2
        let ring = sqrt(max(0, 1 - z * z))
        return SIMD3<Double>(radius * ring * cos(theta), radius * z, radius * ring * sin(theta))
    }

    private static func placeInBand(
        _ random: inout SplitMix64,
        radius: Double,
        spread: Double,
        band: SIMD3<Double>
    ) -> SIMD3<Double> {
        let normal = simd_normalize(band)
        let up = abs(normal.y) < 0.85 ? SIMD3<Double>(0, 1, 0) : SIMD3<Double>(1, 0, 0)
        let tangent1 = simd_normalize(simd_cross(up, normal))
        let tangent2 = simd_cross(normal, tangent1)
        let height = max(-0.9, min(0.9, (random.next() + random.next() + random.next() - 1.5) * spread))
        let theta = random.next() * .pi * 2
        let ring = sqrt(max(0, 1 - height * height))
        let cosine = cos(theta)
        let sine = sin(theta)
        return (normal * height + (tangent1 * cosine + tangent2 * sine) * ring) * radius
    }

    private static func sampleMagnitude(_ random: inout SplitMix64, faint: Double, bright: Double) -> Double {
        let k = 0.6
        let a = pow(10, k * bright)
        let b = pow(10, k * faint)
        return log10(a + random.next() * (b - a)) / k
    }

    private static func spectralKelvin(_ random: inout SplitMix64, magnitude: Double) -> Double {
        let roll = random.next()
        if magnitude < 2.2 {
            if roll < 0.07 { return 12_000 + random.next() * 9_000 }
            if roll < 0.3 { return 8_200 + random.next() * 2_800 }
            if roll < 0.68 { return 6_200 + random.next() * 1_800 }
            if roll < 0.9 { return 5_000 + random.next() * 1_100 }
            return 3_600 + random.next() * 1_200
        }
        if roll < 0.035 { return 11_000 + random.next() * 7_000 }
        if roll < 0.1 { return 7_600 + random.next() * 2_200 }
        if roll < 0.24 { return 5_900 + random.next() * 1_400 }
        if roll < 0.48 { return 4_500 + random.next() * 1_300 }
        if roll < 0.74 { return 3_400 + random.next() * 1_000 }
        return 2_600 + random.next() * 900
    }

    private static func starTint(_ random: inout SplitMix64, magnitude: Double) -> SIMD3<Double> {
        let kelvin = spectralKelvin(&random, magnitude: magnitude)
        let rgb = kelvinToRGB(kelvin)
        let saturation: Double
        if magnitude < 0.5 { saturation = 1.0 }
        else if magnitude < 2 { saturation = 0.78 }
        else if magnitude < 4 { saturation = 0.38 }
        else { saturation = 0.16 }
        let mixed = min(1.0, max(0.08, saturation + (random.next() - 0.5) * 0.08))
        let neutral = SIMD3<Double>(0.84, 0.86, 0.92)
        return rgb * mixed + neutral * (1 - mixed)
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
        func clamp(_ value: Double) -> Double {
            min(255, max(0, value)) / 255
        }
        return SIMD3<Double>(clamp(red), clamp(green), clamp(blue))
    }

    private static func fluxGain(_ magnitude: Double) -> Double {
        let t = min(1, max(0, (magnitude + 1.35) / 8.15))
        return 1.35 - 0.78 * pow(t, 1.15)
    }

    private static func pointSize(_ magnitude: Double) -> Double {
        let t = min(1, max(0, (magnitude + 1.4) / 8.4))
        return 1.3 + 10.0 * pow(1 - t, 2.4)
    }

    private static func haloAmount(_ magnitude: Double) -> Double {
        if magnitude > 4.0 { return 0 }
        let u = min(1, max(0, (4.0 - magnitude) / 4.5))
        return u * u * 0.95
    }
}
