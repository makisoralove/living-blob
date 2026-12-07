//
//  BlobWidget.swift
//  Living Blob widget (iOS 26.1+ for smooth loops, iOS 17+ for taps)
//
//  The widget plays short pre-drawn animation loops of the blob (frames recorded from
//  the web version). Tapping it runs TickleIntent, which stores the tap; the timeline
//  provider then builds a reaction (laughing, then happy / miffed / rarely angry)
//  followed by his own little stories (reaching for the bulb, fishing, spray ...).
//
//  Loop playback uses ClockHandKit (see THIRD_PARTY_NOTICES.md and ArcFramePlayer below).
//

import AppIntents
import ClockHandKit
import SwiftUI
import UIKit
import WidgetKit

// MARK: - Tap storage (lives in the widget extension's own container)

enum BlobStore {
    private static let lastKey = "lastTickle"
    private static let streakKey = "tickleStreak"

    static func lastTap() -> (date: Date?, streak: Int) {
        let d = UserDefaults.standard
        let t = d.double(forKey: lastKey)
        let date: Date? = t > 0 ? Date(timeIntervalSince1970: t) : nil
        return (date, d.integer(forKey: streakKey))
    }

    static func registerTap() {
        let d = UserDefaults.standard
        let now = Date().timeIntervalSince1970
        let t = d.double(forKey: lastKey)
        var s = d.integer(forKey: streakKey)
        if t > 0 && now - t < 9 {
            s += 1
        } else {
            s = 1
        }
        d.set(now, forKey: lastKey)
        d.set(s, forKey: streakKey)
    }
}

// MARK: - The tap

struct TickleIntent: AppIntent {
    static var title: LocalizedStringResource = "Tickle"

    func perform() async throws -> some IntentResult {
        BlobStore.registerTap()
        WidgetCenter.shared.reloadTimelines(ofKind: BlobScript.kind)
        return .result()
    }
}

// MARK: - Small deterministic random generator

struct Rng {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed &+ 0x9E3779B97F4A7C15
    }

    mutating func next() -> UInt64 {
        state = state &+ 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    mutating func unit() -> Double {
        return Double(next() >> 11) / 9007199254740992.0
    }

    mutating func int(_ n: Int) -> Int {
        return Int(next() % UInt64(n))
    }

    mutating func range(_ lo: Double, _ hi: Double) -> Double {
        return lo + (hi - lo) * unit()
    }
}

// MARK: - What the blob does

struct Step {
    let scene: String
    let secs: Double

    init(_ scene: String, _ secs: Double) {
        self.scene = scene
        self.secs = secs
    }
}

struct Beat {
    let at: Double
    let scene: String

    init(_ at: Double, _ scene: String) {
        self.at = at
        self.scene = scene
    }
}

enum BlobScript {
    static let kind = "LivingBlobWidget"

    /// Little stories he acts out on his own.
    static let arcs: [[Step]] = [
        [Step("reach", 4.5), Step("angry", 3.0), Step("idle", 1.5)],
        [Step("reach", 3.5), Step("miffed", 3.0)],
        [Step("mirror", 3.5), Step("fishing", 4.5), Step("catch", 3.0), Step("drink", 3.5), Step("joy", 3.0)],
        [Step("fishing", 4.5), Step("catch", 3.0), Step("joy", 3.0)],
        [Step("eat", 3.5), Step("slip", 2.5), Step("angry", 3.0)],
        [Step("hold", 3.5), Step("joy", 3.0)],
        [Step("hold_cheese", 3.5), Step("idle", 2.0)],
        [Step("spray", 3.0), Step("camo", 5.0), Step("tent", 3.8), Step("idle", 2.0)],
        [Step("toss", 2.5), Step("joy", 3.0)],
        [Step("push", 3.5), Step("joy", 3.0)],
        [Step("wave", 3.0)],
        [Step("yawn", 2.5)],
        [Step("stretch", 2.5)],
        [Step("think", 3.5), Step("idle_l", 2.5)],
        [Step("think2", 3.5)],
        [Step("idle_l", 4.0), Step("idle", 3.0)],
    ]

    /// Quiet things for the night.
    static let nightArcs: [[Step]] = [
        [Step("yawn", 3.0)],
        [Step("stretch", 3.0)],
        [Step("camo", 8.0)],
        [Step("idle_l", 5.0), Step("yawn", 3.0)],
    ]

    /// Reaction to a tap, as scenes at offsets (seconds) from the tap.
    static func reaction(last: Date, streak: Int) -> [Beat] {
        var rng = Rng(seed: UInt64(last.timeIntervalSince1970 * 10))
        let roll = rng.int(10)
        let ending: String
        if streak >= 6 {
            ending = "angry"
        } else if streak >= 3 {
            if roll == 9 {
                ending = "angry"
            } else if roll < 3 {
                ending = "joy"
            } else {
                ending = "miffed"
            }
        } else {
            ending = roll < 7 ? "joy" : "miffed"
        }
        return [
            Beat(0.0, "laugh"),
            Beat(1.6, ending),
            Beat(4.2, "idle"),
        ]
    }

    /// Length of one pass of a scene's loop, in seconds.
    static func loopLength(_ scene: String) -> Double {
        let info = Scenes.info[scene] ?? SceneInfo(1, 1.0)
        return Double(info.count) * info.secs
    }

    /// The loops are driven by the wall clock, so a scene shown at a time that is a whole
    /// number of loops since 1970 starts from its first frame instead of mid-way.
    static func aligned(_ date: Date, _ scene: String) -> Date {
        let p = loopLength(scene)
        guard p > 0.05 else { return date }
        let t = date.timeIntervalSince1970
        return Date(timeIntervalSince1970: (t / p).rounded(.up) * p)
    }

    /// Duration rounded to whole loops, so a scene ends on its last frame.
    static func whole(_ secs: Double, _ scene: String) -> Double {
        let p = loopLength(scene)
        guard p > 0.05 else { return secs }
        return max(1.0, (secs / p).rounded()) * p
    }

    static func timeline(now: Date) -> [BlobEntry] {
        var entries: [BlobEntry] = []
        var idleStart = now
        let tap = BlobStore.lastTap()
        var beats: [Beat] = []
        var reactionEnd = 0.0
        if let last = tap.date {
            let raw = reaction(last: last, streak: tap.streak)
            let ending = raw[1].scene
            let endAt = aligned(last.addingTimeInterval(1.6), ending).timeIntervalSince(last)
            reactionEnd = endAt + whole(2.2, ending)
            beats = [Beat(0.0, raw[0].scene), Beat(endAt, ending), Beat(reactionEnd, "idle")]
        }
        if let last = tap.date, now.timeIntervalSince(last) < reactionEnd {
            var current = beats[0].scene
            for beat in beats {
                let when = last.addingTimeInterval(beat.at)
                if when <= now {
                    current = beat.scene
                } else {
                    if entries.isEmpty {
                        entries.append(BlobEntry(date: now, scene: current))
                    }
                    entries.append(BlobEntry(date: when, scene: beat.scene))
                }
            }
            if entries.isEmpty {
                entries.append(BlobEntry(date: now, scene: current))
            }
            let after = last.addingTimeInterval(reactionEnd + 0.1)
            idleStart = after > now ? after : now
        }
        if entries.isEmpty {
            entries.append(BlobEntry(date: now, scene: "idle"))
        }
        entries.append(contentsOf: idleEntries(from: idleStart, now: now))
        return entries
    }

    static func idleEntries(from start: Date, now: Date) -> [BlobEntry] {
        var rng = Rng(seed: UInt64(now.timeIntervalSince1970))
        let hour = Calendar.current.component(.hour, from: now)
        let night = hour >= 23 || hour < 6
        let pool = night ? nightArcs : arcs
        var out: [BlobEntry] = []
        var t = start.addingTimeInterval(rng.range(2.0, 4.0))
        let horizon = now.addingTimeInterval(6.0 * 60.0)
        var lastIndex = -1
        while t < horizon && out.count < 45 {
            var i = rng.int(pool.count)
            if i == lastIndex {
                i = (i + 1) % pool.count
            }
            lastIndex = i
            for step in pool[i] {
                t = aligned(t, step.scene)
                out.append(BlobEntry(date: t, scene: step.scene))
                t = t.addingTimeInterval(whole(step.secs, step.scene))
            }
            out.append(BlobEntry(date: t, scene: "idle"))
            let gapLo = night ? 15.0 : 3.0
            let gapHi = night ? 40.0 : 8.0
            t = t.addingTimeInterval(rng.range(gapLo, gapHi))
        }
        return out
    }
}

// MARK: - Timeline

struct BlobEntry: TimelineEntry {
    let date: Date
    let scene: String
}

struct BlobProvider: TimelineProvider {
    func placeholder(in context: Context) -> BlobEntry {
        BlobEntry(date: Date(), scene: "idle")
    }

    func getSnapshot(in context: Context, completion: @escaping (BlobEntry) -> Void) {
        completion(BlobEntry(date: Date(), scene: "joy"))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BlobEntry>) -> Void) {
        let entries = BlobScript.timeline(now: Date())
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

// MARK: - Playing a loop of frames inside a widget
//
// WidgetKit renders a static snapshot, but its private clock-hand rotation effect (used by
// Apple's Clock widget) keeps rotating a view by the current time. ClockHandKit rebuilds
// that effect for iOS 26.1+. Each frame is masked by an arc of a huge circle; the arcs of
// all frames tile 360 degrees, each sized by the frame's duration, and rotating the masks
// once per loop shows one frame at a time. Technique from giljihun/KeyringWidget (MIT),
// as used in hhowell116/gif-widget (MIT).

struct ArcShape: Shape {
    let startAngle: Double
    let endAngle: Double
    let radius: Double

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addArc(
            center: CGPoint(x: rect.midX, y: rect.midY),
            radius: radius,
            startAngle: .degrees(startAngle),
            endAngle: .degrees(endAngle),
            clockwise: false
        )
        return path
    }
}

struct ArcFramePlayer<Frame: View>: View {
    let durations: [Double]
    @ViewBuilder let content: (Int) -> Frame

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height
            let span = max(width, height)
            let radius = Double(span) * 50
            let total = max(durations.reduce(0, +), 0.05)
            let starts = durations.reduce(into: [0.0]) { $0.append($0.last! + $1) }

            ZStack {
                ForEach(durations.indices, id: \.self) { i in
                    let startAngle = starts[i] / total * 360
                    let endAngle = starts[i + 1] / total * 360

                    content(i)
                        .frame(width: width, height: height)
                        .clipped()
                        .mask(
                            ArcShape(startAngle: -endAngle, endAngle: -startAngle, radius: radius)
                                .stroke(style: StrokeStyle(lineWidth: span * 1.5, lineCap: .butt))
                                .frame(width: width, height: height)
                                .clockHandRotationEffect(period: .custom(total))
                                .offset(y: radius)
                        )
                }
            }
            .frame(width: width, height: height)
            .clipped()
        }
    }
}

extension Image {
    /// Keeps the picture in full colour when the Home Screen uses tinted or clear widgets.
    @ViewBuilder
    func fullColorInWidget() -> some View {
        if #available(iOS 18.0, *) {
            self.widgetAccentedRenderingMode(.fullColor)
        } else {
            self
        }
    }
}

// MARK: - Views

enum SceneImages {
    // Decoded frames of the scene being drawn. Kept for one scene only, so memory stays
    // well under the widget extension limit while repeated renders of the same scene
    // (idle, mostly) skip decoding.
    private static var cachedScene = ""
    private static var cache: [Int: UIImage] = [:]
    private static let lock = NSLock()

    static func frame(_ scene: String, _ index: Int) -> UIImage? {
        lock.lock()
        defer { lock.unlock() }
        if scene != cachedScene {
            cache.removeAll()
            cachedScene = scene
        }
        if let hit = cache[index] {
            return hit
        }
        let name = String(format: "%02d", index)
        guard let path = Bundle.main.path(forResource: name, ofType: "jpg", inDirectory: "Loops/" + scene),
              let raw = UIImage(contentsOfFile: path) else {
            return nil
        }
        // Force the decode now (once) instead of on every draw.
        let image = raw.preparingForDisplay() ?? raw
        cache[index] = image
        return image
    }
}

struct SceneFrame: View {
    let scene: String
    let index: Int

    var body: some View {
        if let ui = SceneImages.frame(scene, index) {
            Image(uiImage: ui)
                .resizable()
                .interpolation(.high)
                .fullColorInWidget()
                .scaledToFill()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
        } else {
            Color(red: 0.22, green: 0.22, blue: 0.23)
        }
    }
}

struct SceneView: View {
    let scene: String

    var body: some View {
        let info = Scenes.info[scene] ?? SceneInfo(1, 1.0)
        ZStack {
            // Underlay: if the loop masks render empty on some iOS build, a still frame shows.
            SceneFrame(scene: scene, index: 0)
            if info.count > 1 {
                ArcFramePlayer(durations: Array(repeating: info.secs, count: info.count)) { i in
                    SceneFrame(scene: scene, index: i)
                }
            }
        }
    }
}

struct BlobView: View {
    let entry: BlobEntry

    var body: some View {
        ZStack {
            SceneView(scene: entry.scene)
            Button(intent: TickleIntent()) {
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Widget

struct BlobWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: BlobScript.kind, provider: BlobProvider()) { entry in
            BlobView(entry: entry)
                .containerBackground(for: .widget) { Color(red: 0.22, green: 0.22, blue: 0.23) }
        }
        .configurationDisplayName("Living Blob")
        .description("A little blob that lives on your Home Screen. Tap to tickle him.")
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
