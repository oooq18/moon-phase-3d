import Foundation
import simd

struct MoonVertex {
    var position: SIMD4<Float>
    var normal: SIMD4<Float>
    var uv: SIMD2<Float>
}

enum MoonSphere {
    /// A UV sphere whose u = 0.5 sits on +Z (the near side facing the camera),
    /// and whose v = 0 is the north pole, matching the NASA map's top row.
    static func make(
        segments: Int = 256,
        rings: Int = 128,
        radius: Float = 1.16
    ) -> (vertices: [MoonVertex], indices: [UInt32]) {
        var vertices: [MoonVertex] = []
        vertices.reserveCapacity((segments + 1) * (rings + 1))

        for ring in 0...rings {
            let v = Float(ring) / Float(rings)
            let latitude = (0.5 - v) * Float.pi
            let cosLatitude = cos(latitude)
            let sinLatitude = sin(latitude)
            for segment in 0...segments {
                let u = Float(segment) / Float(segments)
                let longitude = (u - 0.5) * 2 * Float.pi
                let cosLongitude = cos(longitude)
                let sinLongitude = sin(longitude)
                let normal = SIMD3<Float>(
                    cosLatitude * sinLongitude,
                    sinLatitude,
                    cosLatitude * cosLongitude
                )
                vertices.append(MoonVertex(
                    position: SIMD4<Float>(
                        normal.x * radius,
                        normal.y * radius,
                        normal.z * radius,
                        1
                    ),
                    normal: SIMD4<Float>(normal.x, normal.y, normal.z, 1),
                    uv: SIMD2<Float>(u, v)
                ))
            }
        }

        var indices: [UInt32] = []
        indices.reserveCapacity(segments * rings * 6)
        for ring in 0..<rings {
            for segment in 0..<segments {
                let a = UInt32(ring * (segments + 1) + segment)
                let b = a + 1
                let c = UInt32((ring + 1) * (segments + 1) + segment)
                let d = c + 1
                indices.append(contentsOf: [a, c, b, b, c, d])
            }
        }
        return (vertices, indices)
    }
}
