import SwiftUI
import UIKit

struct ShareView: View {
    var store: MoonStore
    var wide: Bool

    @State private var poster: UIImage?
    @State private var shareURL: URL?
    @State private var shareTitle = "观月"
    @State private var isRendering = false
    @State private var renderToken = 0
    @State private var errorMessage: String?
    @State private var appeared = false

    private var pair: Bool { store.mode == .dual }

    private var visiblePeople: [MoonPerson] {
        pair ? store.people : [store.people[0]]
    }

    private var captions: [PosterCaption] {
        visiblePeople.map { person in
            PosterCaption(
                phase: person.info?.name ?? "无法计算",
                name: person.name,
                dateLabel: Shanghai.yearMonthDay(person.date),
                poemText: pair ? nil : person.poem?.text,
                poemAuthor: pair ? nil : person.poem?.author
            )
        }
    }

    private var dates: [String] {
        visiblePeople.map { Shanghai.iso($0.date) }
    }

    private var posterKey: String {
        let names = visiblePeople.map(\.name).joined(separator: "|")
        return "\(pair)-\(dates.joined(separator: "|"))-\(names)"
    }

    private var previewSize: CGSize {
        if pair {
            return CGSize(width: 108, height: 144)
        }
        return CGSize(width: 82, height: 146)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("留下这一轮月亮。")
                        .font(MoonTheme.serif(wide ? 26 : (pair ? 19 : 23)))
                        .tracking(wide ? 4 : 2.6)
                        .foregroundStyle(MoonTheme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                    Text("单月的图片带一句诗。双月没有诗，左右各写月相、名字和日期。")
                        .font(MoonTheme.sans(wide ? 13 : 12))
                        .lineSpacing(4)
                        .foregroundStyle(MoonTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                preview
            }

            action

            if let errorMessage {
                Text(errorMessage)
                    .font(MoonTheme.sans(11))
                    .foregroundStyle(Color(red: 0.9, green: 0.62, blue: 0.55))
            }
        }
        .padding(wide ? 20 : 17)
        .frame(maxWidth: 560, alignment: .leading)
        .moonGlass(in: RoundedRectangle(cornerRadius: 30, style: .continuous), interactive: false)
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 12)
        .onAppear {
            withAnimation(.easeOut(duration: 0.6)) { appeared = true }
        }
        .onDisappear { appeared = false }
        .task(id: posterKey) {
            await regenerate()
        }
    }

    @ViewBuilder
    private var preview: some View {
        if let poster {
            Image(uiImage: poster)
                .resizable()
                .scaledToFill()
                .frame(width: previewSize.width, height: previewSize.height)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .stroke(Color.white.opacity(0.16), lineWidth: 0.6)
                }
                .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
        } else {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.white.opacity(0.045))
                .frame(width: previewSize.width, height: previewSize.height)
                .overlay {
                    ProgressView()
                        .tint(MoonTheme.muted)
                        .scaleEffect(0.8)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .stroke(Color.white.opacity(0.10), lineWidth: 0.6)
                }
        }
    }

    @ViewBuilder
    private var action: some View {
        if let shareURL {
            ShareLink(
                item: shareURL,
                subject: Text(shareTitle),
                preview: SharePreview(shareTitle, image: Image(uiImage: poster ?? UIImage()))
            ) {
                Label("分享", systemImage: "square.and.arrow.up")
                    .font(MoonTheme.sans(14, weight: .medium))
                    .tracking(1.8)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
            }
            .glassProminentButton()
            .tint(Color(red: 0.965, green: 0.953, blue: 0.925))
            .foregroundStyle(Color(red: 0.09, green: 0.08, blue: 0.06))
        } else {
            Button {
                Task { await regenerate() }
            } label: {
                HStack(spacing: 8) {
                    if isRendering {
                        ProgressView()
                            .tint(MoonTheme.inkSecondary)
                            .scaleEffect(0.65)
                    }
                    Text(isRendering ? "生成中" : "生成图片")
                        .font(MoonTheme.sans(14, weight: .medium))
                        .tracking(1.8)
                }
                .foregroundStyle(MoonTheme.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
            }
            .buttonStyle(.plain)
            .moonGlass(in: Capsule(), interactive: true)
        }
    }

    @MainActor
    private func regenerate() async {
        renderToken += 1
        let token = renderToken
        isRendering = true
        errorMessage = nil

        let snapshotCaptions = self.captions
        let snapshotLights = store.lightDirections
        let snapshotSky = store.skyPose
        let snapshotPair = pair
        let snapshotDates = dates
        let title = PosterComposer.title(
            pair: snapshotPair,
            captions: snapshotCaptions,
            fallbackPhase: store.phaseName
        )

        let image = await Task.detached(priority: .userInitiated) {
            PosterComposer.render(
                pair: snapshotPair,
                captions: snapshotCaptions,
                lights: snapshotLights,
                skyAngle: snapshotSky
            )
        }.value

        guard token == renderToken, !Task.isCancelled else { return }
        isRendering = false

        guard let image, let data = image.pngData() else {
            errorMessage = "图片生成失败，请稍后再试。"
            return
        }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(PosterComposer.filename(pair: snapshotPair, dates: snapshotDates))
        do {
            try data.write(to: url, options: .atomic)
            poster = image
            shareURL = url
            shareTitle = title
        } catch {
            errorMessage = "图片写入失败，请稍后再试。"
        }
    }
}
