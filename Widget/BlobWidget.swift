//
//  BlobWidget.swift
//  Living Blob widget (smooth animation needs iOS 26.1+, taps work from iOS 17)
//
//  The blob is recorded from the web page frame by frame (same drawing, same timing). planner.js
//  decides what he does, the reels in ReelView.swift play it. Taps: the bulb switches the light,
//  a tap on him pokes him, a tap on the floor sends him to sniff the spot, a tap on a thing makes
//  him pocket it and carry it out.
//

import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Taps

struct TapIntent: AppIntent {
    static var title: LocalizedStringResource = "Tap"
    static var isDiscoverable: Bool = false

    /// -1 is the bulb, 0...6 are strips of the room from left to right.
    @Parameter(title: "Spot")
    var spot: Int

    init() {}

    init(spot: Int) {
        self.spot = spot
    }

    func perform() async throws -> some IntentResult {
        TapStore.add(spot)
        WidgetCenter.shared.reloadTimelines(ofKind: BlobWidget.kind)
        return .result()
    }
}

// MARK: - Settings (long-press the widget > Edit Widget)

enum Smoothness: String, AppEnum {
    case ultra, smooth, normal, saver

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Smoothness"
    static var caseDisplayRepresentations: [Smoothness: DisplayRepresentation] = [
        .ultra: "Ultra (60 fps)",
        .smooth: "Smooth (30 fps)",
        .normal: "Normal (15 fps)",
        .saver: "Light (10 fps)",
    ]

    /// Frames per second of the blob's animation. Lower rates draw fewer layers at once.
    var fps: Int {
        switch self {
        case .ultra: return 60
        case .smooth: return 30
        case .normal: return 15
        case .saver: return 10
        }
    }
}

struct BlobSettings: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Living Blob"
    static var description = IntentDescription("How smoothly the blob moves. Pick a lower rate if your Home Screen feels slow.")

    @Parameter(title: "Smoothness", default: .ultra)
    var smoothness: Smoothness

    init() {}
}

// MARK: - Timeline

struct BlobEntry: TimelineEntry {
    let date: Date
    let reel: Reel?
}

struct BlobProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> BlobEntry {
        BlobEntry(date: Date(), reel: nil)
    }

    func snapshot(for configuration: BlobSettings, in context: Context) async -> BlobEntry {
        if context.isPreview {
            return BlobEntry(date: Date(), reel: nil)
        }
        let reels = Planner.run(now: Date().timeIntervalSince1970, persist: false, fps: configuration.smoothness.fps)
        return BlobEntry(date: Date(), reel: reels.first)
    }

    func timeline(for configuration: BlobSettings, in context: Context) async -> Timeline<BlobEntry> {
        let now = Date().timeIntervalSince1970
        let reels = Planner.run(now: now, fps: configuration.smoothness.fps)
        var entries: [BlobEntry] = []
        for (i, reel) in reels.enumerated() {
            let t = i == 0 ? min(reel.t, now) : reel.t
            entries.append(BlobEntry(date: Date(timeIntervalSince1970: t), reel: reel))
        }
        if entries.isEmpty {
            entries.append(BlobEntry(date: Date(), reel: nil))
            return Timeline(entries: entries, policy: .after(Date().addingTimeInterval(60)))
        }
        return Timeline(entries: entries, policy: .atEnd)
    }
}

// MARK: - View

struct TapLayer: View {
    let scale: CGFloat
    let origin: CGPoint

    var body: some View {
        ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Button(intent: TapIntent(spot: i)) {
                        Color.clear
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(width: designW * scale, height: designH * scale)
            .offset(x: origin.x, y: origin.y)

            Button(intent: TapIntent(spot: -1)) {
                Color.clear
                    .frame(width: 64 * scale, height: 50 * scale)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .offset(x: origin.x + (designW / 2 - 32) * scale, y: origin.y)
        }
    }
}

struct BlobView: View {
    let entry: BlobEntry

    var body: some View {
        GeometryReader { geo in
            let k = max(geo.size.width / designW, geo.size.height / designH)
            let ox = (geo.size.width - designW * k) / 2
            let oy = (geo.size.height - designH * k) / 2
            ZStack(alignment: .topLeading) {
                Group {
                    if let reel = entry.reel {
                        ReelView(reel: reel)
                    } else {
                        PreviewPicture()
                    }
                }
                .scaleEffect(k, anchor: .topLeading)
                .offset(x: ox, y: oy)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)

                TapLayer(scale: k, origin: CGPoint(x: ox, y: oy))
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .clipped()
        }
        .transition(.identity)
        .contentTransition(.identity)
    }
}

// MARK: - Widget

struct BlobWidget: Widget {
    static let kind = "LivingBlobWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Self.kind, intent: BlobSettings.self, provider: BlobProvider()) { entry in
            BlobView(entry: entry)
                .containerBackground(for: .widget) { Color(red: 0.30, green: 0.08, blue: 0.13) }
        }
        .configurationDisplayName("Living Blob")
        .description("A little blob that lives on your Home Screen. Poke him, tap the bulb, tap the floor.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
        .containerBackgroundRemovable(false)
    }
}

@main
struct BlobWidgetBundle: WidgetBundle {
    var body: some Widget {
        BlobWidget()
    }
}
