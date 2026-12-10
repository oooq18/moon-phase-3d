import SwiftUI
import UIKit

enum MoonTheme {
    static let ink = Color(red: 0.965, green: 0.953, blue: 0.925)
    static let inkSecondary = Color(red: 0.94, green: 0.925, blue: 0.9).opacity(0.68)
    static let muted = Color(red: 0.94, green: 0.925, blue: 0.9).opacity(0.56)
    static let faint = Color(red: 0.94, green: 0.925, blue: 0.9).opacity(0.38)
    static let hairline = Color(red: 0.94, green: 0.925, blue: 0.9).opacity(0.16)
    static let hover = Color.white.opacity(0.08)

    static func serif(_ size: CGFloat) -> Font {
        if UIFont(name: "SongtiSC-Regular", size: size) != nil {
            return .custom("SongtiSC-Regular", size: size)
        }
        return .system(size: size, weight: .regular, design: .serif)
    }

    static func serifUIFont(_ size: CGFloat) -> UIFont {
        UIFont(name: "SongtiSC-Regular", size: size) ?? UIFont.systemFont(ofSize: size, weight: .regular)
    }

    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    static func sans(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }
}
