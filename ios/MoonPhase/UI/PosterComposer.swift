import Foundation
import UIKit
import Metal
import simd

struct PosterCaption {
    var phase: String
    var name: String
    var dateLabel: String
    var poemText: String?
    var poemAuthor: String?
}

enum PosterComposer {
    static let singleSize = CGSize(width: 2160, height: 3840)
    static let dualSize = CGSize(width: 2880, height: 3840)

    private static let renderer: MoonRenderer? = {
        guard let device = MTLCreateSystemDefaultDevice() else { return nil }
        return MoonRenderer(offscreen: device)
    }()

    static func filename(pair: Bool, dates: [String]) -> String {
        if pair, dates.count >= 2 {
            return "moon-\(dates[0])_\(dates[1]).png"
        }
        return "moon-\(dates.first ?? "today").png"
    }

    static func title(pair: Bool, captions: [PosterCaption], fallbackPhase: String) -> String {
        let names = captions.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if !names.isEmpty {
            return "观月 · " + names.joined(separator: " · ")
        }
        let phase = captions.first?.phase ?? fallbackPhase
        return phase.isEmpty || phase == "—" || phase == "无法计算" ? "观月" : "观月 · \(phase)"
    }

    static func render(
        pair: Bool,
        captions: [PosterCaption],
        lights: [SIMD3<Float>],
        skyAngle: Double
    ) -> UIImage? {
        guard let renderer else { return nil }
        let size = pair ? dualSize : singleSize
        guard let plate = renderer.renderPoster(
            size: size,
            lights: lights,
            pair: pair,
            skyAngle: skyAngle,
            reveal: 1
        ) else { return nil }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard

        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let ctx = context.cgContext
            // The Metal readback arrives bottom-up; flip the plate once so the
            // moon sits where the layout expects it and the type stays upright.
            ctx.saveGState()
            ctx.translateBy(x: 0, y: size.height)
            ctx.scaleBy(x: 1, y: -1)
            ctx.draw(plate, in: CGRect(origin: .zero, size: size))
            ctx.restoreGState()
            if pair {
                paintDual(ctx: ctx, size: size, captions: captions)
            } else {
                paintSingle(ctx: ctx, size: size, caption: captions.first)
            }
        }
    }

    // MARK: Single plate

    private static func paintSingle(ctx: CGContext, size: CGSize, caption: PosterCaption?) {
        guard let caption else { return }
        paintVignette(ctx: ctx, size: size)

        let width = size.width
        let height = size.height
        let minSide = min(width, height)
        let x0 = round(width * 0.08)
        let maxText = round(width * 0.84)
        let phaseSize = max(64, round(minSide * 0.052))
        let nameSize = max(40, round(minSide * 0.03))
        let dateSize = max(36, round(minSide * 0.026))
        let poemSize = max(36, round(minSide * 0.03))
        let authorSize = max(28, round(minSide * 0.022))

        let phase = caption.phase
        let showPhase = !phase.isEmpty && phase != "—" && phase != "无法计算"

        var stack: [TextLine] = []
        if let author = caption.poemAuthor, !author.isEmpty {
            stack.append(TextLine(
                text: author,
                size: authorSize,
                font: UIFont.systemFont(ofSize: authorSize, weight: .regular),
                fontKind: .sans,
                color: UIColor(red: 236 / 255, green: 240 / 255, blue: 246 / 255, alpha: 0.70),
                tracking: authorSize * 0.14
            ))
        }
        if let poem = caption.poemText, !poem.isEmpty {
            let wrapped = wrapGlyphs(
                poem,
                maxWidth: maxText,
                tracking: poemSize * 0.06,
                font: MoonTheme.serifUIFont(poemSize)
            )
            for line in wrapped.reversed() {
                stack.append(TextLine(
                    text: line,
                    size: poemSize,
                    font: MoonTheme.serifUIFont(poemSize),
                    fontKind: .serif,
                    color: UIColor(red: 236 / 255, green: 240 / 255, blue: 246 / 255, alpha: 0.90),
                    tracking: poemSize * 0.06
                ))
            }
        }
        if !caption.dateLabel.isEmpty {
            stack.append(TextLine(
                text: caption.dateLabel,
                size: dateSize,
                font: UIFont.systemFont(ofSize: dateSize, weight: .regular),
                fontKind: .sans,
                color: UIColor(red: 236 / 255, green: 240 / 255, blue: 246 / 255, alpha: 0.84),
                tracking: dateSize * 0.16
            ))
        }
        let trimmedName = caption.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedName.isEmpty {
            stack.append(TextLine(
                text: trimmedName,
                size: nameSize,
                font: UIFont.systemFont(ofSize: nameSize, weight: .regular),
                fontKind: .sans,
                color: UIColor(red: 236 / 255, green: 240 / 255, blue: 246 / 255, alpha: 0.92),
                tracking: nameSize * 0.14
            ))
        }
        if showPhase {
            stack.append(TextLine(
                text: phase,
                size: phaseSize,
                font: MoonTheme.serifUIFont(phaseSize),
                fontKind: .serif,
                color: UIColor(red: 236 / 255, green: 240 / 255, blue: 246 / 255, alpha: 0.94),
                tracking: phaseSize * 0.16
            ))
        }

        var baseline = height - round(height * 0.07)
        for line in stack {
            drawLine(
                ctx: ctx,
                text: line.text,
                font: line.font,
                color: line.color,
                tracking: line.tracking,
                x: x0,
                baseline: baseline,
                centeredAt: nil,
                shadowBlur: line.size * 0.35
            )
            baseline -= round(line.size * 1.5)
        }
    }

    // MARK: Dual plate

    private struct DualRow {
        var key: String
        var size: CGFloat
        var baseline: CGFloat
    }

    private static func paintDual(ctx: CGContext, size: CGSize, captions: [PosterCaption]) {
        let width = size.width
        let height = size.height
        let targetPx = width * 0.30
        let moonBottom = height * 0.40 + targetPx * 0.5

        let scrim = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [
                UIColor.clear.cgColor,
                UIColor.black.withAlphaComponent(0.18).cgColor,
                UIColor.black.withAlphaComponent(0.50).cgColor,
            ] as CFArray,
            locations: [0, 0.22, 1]
        )
        if let scrim {
            ctx.saveGState()
            ctx.drawLinearGradient(
                scrim,
                start: CGPoint(x: 0, y: moonBottom + targetPx * 0.02),
                end: CGPoint(x: 0, y: height),
                options: []
            )
            ctx.restoreGState()
        }

        let gutter = round(width * 0.03)
        let pad = round(width * 0.05)
        let half = width / 2
        let offsetX = targetPx * 2 / 3
        let centers = [half - offsetX, half + offsetX]
        let edge = round(height * 0.072)
        let regionTop = moonBottom + round(targetPx * 0.34)
        let regionBottom = height - edge

        var columns: [(centerX: CGFloat, maxWidth: CGFloat)] = []
        for centerX in centers {
            let leftLimit = centerX < half ? pad : half + gutter
            let rightLimit = centerX < half ? half - gutter : width - pad
            let maxWidth = min(centerX - leftLimit, rightLimit - centerX) * 2
            columns.append((centerX, floor(maxWidth)))
        }

        var scale: CGFloat = 1
        var built = buildDual(captions: captions, columns: columns, px: targetPx * scale)
        for _ in 0..<6 {
            if built.height <= regionBottom - regionTop || scale <= 0.72 { break }
            scale *= 0.90
            built = buildDual(captions: captions, columns: columns, px: targetPx * scale)
        }

        let room = max(0, regionBottom - regionTop - built.height)
        let top = regionTop + min(room * 0.18, round(height * 0.04))
        let type = dualType(px: targetPx * scale)

        for (index, column) in columns.enumerated() {
            guard index < captions.count else { continue }
            let caption = captions[index]
            let prepared = preparedColumn(caption, maxWidth: column.maxWidth, type: type)
            for row in built.rows {
                let drawText: String
                let font: UIFont
                let color: UIColor
                let tracking: CGFloat
                if row.key == "phase" {
                    guard prepared.showPhase, row.key == "phase" else { continue }
                    drawText = prepared.phase
                    font = MoonTheme.serifUIFont(row.size)
                    color = UIColor(red: 236 / 255, green: 240 / 255, blue: 246 / 255, alpha: 0.96)
                    tracking = row.size * 0.18
                } else if row.key.hasPrefix("name:") {
                    let slot = Int(row.key.dropFirst(5)) ?? 0
                    guard slot < prepared.nameLines.count else { continue }
                    drawText = prepared.nameLines[slot]
                    font = UIFont.systemFont(ofSize: row.size, weight: .regular)
                    color = UIColor(red: 236 / 255, green: 240 / 255, blue: 246 / 255, alpha: 0.92)
                    tracking = row.size * 0.12
                } else {
                    guard row.key == "date", !prepared.dateLabel.isEmpty else { continue }
                    drawText = prepared.dateLabel
                    font = UIFont.systemFont(ofSize: row.size, weight: .regular)
                    color = UIColor(red: 236 / 255, green: 240 / 255, blue: 246 / 255, alpha: 0.84)
                    tracking = row.size * 0.12
                }
                let baseline = top + built.ascent + row.baseline
                drawLine(
                    ctx: ctx,
                    text: drawText,
                    font: font,
                    color: color,
                    tracking: tracking,
                    x: 0,
                    baseline: baseline,
                    centeredAt: column.centerX,
                    shadowBlur: row.size * 0.40
                )
            }
        }
    }

    private struct PreparedColumn {
        var phase: String
        var showPhase: Bool
        var nameLines: [String]
        var dateLabel: String
    }

    private struct DualType {
        var phaseSize: CGFloat
        var nameSize: CGFloat
        var dateSize: CGFloat
    }

    private static func dualType(px: CGFloat) -> DualType {
        DualType(
            phaseSize: max(60, round(px * 0.17)),
            nameSize: max(34, round(px * 0.082)),
            dateSize: max(32, round(px * 0.074))
        )
    }

    private static func preparedColumn(
        _ caption: PosterCaption,
        maxWidth: CGFloat,
        type: DualType
    ) -> PreparedColumn {
        let phase = caption.phase
        let showPhase = !phase.isEmpty && phase != "—" && phase != "无法计算"
        let name = caption.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let nameLines = name.isEmpty
            ? []
            : fittedLines(
                name,
                maxWidth: maxWidth,
                tracking: type.nameSize * 0.12,
                font: UIFont.systemFont(ofSize: type.nameSize, weight: .regular)
            )
        return PreparedColumn(
            phase: showPhase ? phase : "",
            showPhase: showPhase,
            nameLines: nameLines,
            dateLabel: caption.dateLabel
        )
    }

    private static func buildDual(
        captions: [PosterCaption],
        columns: [(centerX: CGFloat, maxWidth: CGFloat)],
        px: CGFloat
    ) -> (rows: [DualRow], ascent: CGFloat, height: CGFloat) {
        let type = dualType(px: px)
        var prepared: [PreparedColumn] = []
        for (index, column) in columns.enumerated() {
            let caption = index < captions.count ? captions[index] : PosterCaption(
                phase: "", name: "", dateLabel: "", poemText: nil, poemAuthor: nil
            )
            prepared.append(preparedColumn(caption, maxWidth: column.maxWidth, type: type))
        }

        let nameSlots = prepared.contains(where: { !$0.nameLines.isEmpty })
            ? prepared.map { $0.nameLines.count }.max() ?? 0
            : 0

        var rows: [DualRow] = []
        var cursor: CGFloat = 0
        func add(_ key: String, _ size: CGFloat, _ step: CGFloat) {
            rows.append(DualRow(key: key, size: size, baseline: cursor))
            cursor += step
        }

        if prepared.contains(where: { $0.showPhase }) {
            add("phase", type.phaseSize, round(type.phaseSize * 1.14))
        }
        for slot in 0..<nameSlots {
            let last = slot == nameSlots - 1
            add("name:\(slot)", type.nameSize, round(type.nameSize * (last ? 1.45 : 1.32)))
        }
        add("date", type.dateSize, round(type.dateSize * 1.05))

        let ascent = rows.first.map { $0.size * 0.86 } ?? 0
        let lastRow = rows.last
        let height = lastRow.map { ascent + $0.baseline + round($0.size * 0.32) } ?? 0
        return (rows, ascent, height)
    }

    // MARK: Paint helpers

    private struct TextLine {
        enum FontKind { case serif, sans }
        var text: String
        var size: CGFloat
        var font: UIFont
        var fontKind: FontKind
        var color: UIColor
        var tracking: CGFloat
    }

    private static func paintVignette(ctx: CGContext, size: CGSize) {
        let width = size.width
        let height = size.height
        let center = CGPoint(x: width * 0.5, y: height * 0.38)
        let start = min(width, height) * 0.12
        let end = max(width, height) * 0.72
        guard let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [
                UIColor.clear.cgColor,
                UIColor.black.withAlphaComponent(0.28).cgColor,
            ] as CFArray,
            locations: [0, 1]
        ) else { return }
        ctx.saveGState()
        ctx.drawRadialGradient(
            gradient,
            startCenter: center,
            startRadius: start,
            endCenter: CGPoint(x: width * 0.5, y: height * 0.40),
            endRadius: end,
            options: [.drawsAfterEndLocation]
        )
        ctx.restoreGState()
    }

    private static func drawLine(
        ctx: CGContext,
        text: String,
        font: UIFont,
        color: UIColor,
        tracking: CGFloat,
        x: CGFloat,
        baseline: CGFloat,
        centeredAt: CGFloat?,
        shadowBlur: CGFloat
    ) {
        guard !text.isEmpty else { return }
        let shadow = NSShadow()
        shadow.shadowColor = UIColor(red: 5 / 255, green: 7 / 255, blue: 13 / 255, alpha: 0.72)
        shadow.shadowOffset = CGSize(width: 0, height: 2)
        shadow.shadowBlurRadius = shadowBlur

        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .kern: tracking,
            .shadow: shadow,
        ]
        let attributed = NSAttributedString(string: text, attributes: attributes)
        let measured = attributed.size()
        let startX: CGFloat
        if let centeredAt {
            startX = centeredAt - measured.width / 2
        } else {
            startX = x
        }
        attributed.draw(
            with: CGRect(
                x: startX,
                y: baseline - font.ascender,
                width: measured.width + 12,
                height: ceil(font.lineHeight) + 6
            ),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
    }

    private static func trackedWidth(_ text: String, font: UIFont, tracking: CGFloat) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: font, .kern: tracking]).width
    }

    private static func wrapGlyphs(
        _ text: String,
        maxWidth: CGFloat,
        tracking: CGFloat,
        font: UIFont
    ) -> [String] {
        var lines: [String] = []
        var line = ""
        var width: CGFloat = 0
        for character in text {
            let glyph = String(character)
            let advance = (glyph as NSString).size(withAttributes: [.font: font]).width + tracking
            if !line.isEmpty, width + advance > maxWidth {
                lines.append(line)
                line = glyph
                width = advance
            } else {
                line += glyph
                width += advance
            }
        }
        if !line.isEmpty { lines.append(line) }
        return lines.isEmpty ? [""] : lines
    }

    private static func fittedLines(
        _ text: String,
        maxWidth: CGFloat,
        tracking: CGFloat,
        font: UIFont
    ) -> [String] {
        guard !text.isEmpty else { return [] }
        if trackedWidth(text, font: font, tracking: tracking) <= maxWidth { return [text] }
        return wrapGlyphs(text, maxWidth: maxWidth, tracking: tracking, font: font)
    }
}
