//
//  BlobWidget.swift
//  Living Blob widget (iOS 17+, interactive)
//
//  The widget shows pre-drawn poses of the blob. Tapping it runs TickleIntent, which
//  stores the tap; the timeline provider then builds a short reaction (laughing,
//  running away, then happy / miffed / rarely angry) followed by his own little
//  stories (reaching for the bulb, fishing, spray camouflage ...).
//

import AppIntents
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
    let pose: String
    let secs: Double

    init(_ pose: String, _ secs: Double) {
        self.pose = pose
        self.secs = secs
    }
}

struct Beat {
    let at: Double
    let pose: String

    init(_ at: Double, _ pose: String) {
        self.at = at
        self.pose = pose
    }
}

enum BlobScript {
    static let kind = "LivingBlobWidget"

    /// Little stories he acts out on his own.
    static let arcs: [[Step]] = [
        [Step("reach", 1.8), Step("angry", 3.0), Step("idle", 1.5)],
        [Step("reach", 1.8), Step("reach", 1.5), Step("angry", 3.0)],
        [Step("mirror", 3.0), Step("fishing", 4.0), Step("catch", 3.0), Step("drink", 3.0), Step("joy", 2.5)],
        [Step("fishing", 4.0), Step("catch", 3.0), Step("joy", 2.5)],
        [Step("eat", 3.5), Step("slip", 2.5), Step("angry", 2.5)],
        [Step("hold", 3.5), Step("joy", 2.5)],
        [Step("hold_cheese", 3.5), Step("idle", 1.5)],
        [Step("spray", 2.5), Step("camo", 5.0), Step("tent", 3.5), Step("idle", 1.5)],
        [Step("toss", 2.5), Step("joy", 2.5)],
        [Step("push", 3.0), Step("joy", 2.5)],
        [Step("wave", 2.5)],
        [Step("yawn", 2.5)],
        [Step("stretch", 2.5)],
        [Step("think", 3.5), Step("idle_l", 2.0)],
        [Step("think2", 3.5)],
        [Step("idle_l", 3.0), Step("idle", 3.0)],
    ]

    /// Quiet things for the night.
    static let nightArcs: [[Step]] = [
        [Step("yawn", 3.0)],
        [Step("stretch", 3.0)],
        [Step("camo", 8.0)],
        [Step("idle_l", 5.0), Step("yawn", 3.0)],
    ]

    /// Reaction to a tap, as poses at offsets (seconds) from the tap.
    static func reaction(last: Date, streak: Int) -> [Beat] {
        var rng = Rng(seed: UInt64(last.timeIntervalSince1970 * 10))
        var beats: [Beat] = [
            Beat(0.0, "laugh_a"), Beat(0.5, "laugh_b"), Beat(1.0, "laugh_c"),
            Beat(1.5, "laugh_a"), Beat(2.0, "laugh_b"),
            Beat(2.5, "dodge_a"), Beat(2.9, "dodge_b"), Beat(3.3, "dodge_c"),
        ]
        let roll = rng.int(10)
        let ending: String
        if streak >= 6 {
            ending = "angry_r"
        } else if streak >= 3 {
            if roll == 9 {
                ending = "angry_r"
            } else if roll < 3 {
                ending = "joy_r"
            } else {
                ending = "miffed_r"
            }
        } else {
            ending = roll < 7 ? "joy_r" : "miffed_r"
        }
        beats.append(Beat(3.8, ending))
        beats.append(Beat(7.0, "walk_a"))
        beats.append(Beat(7.5, "walk_b"))
        beats.append(Beat(8.0, "idle"))
        return beats
    }

    static func timeline(now: Date) -> [BlobEntry] {
        var entries: [BlobEntry] = []
        var idleStart = now
        let tap = BlobStore.lastTap()
        if let last = tap.date, now.timeIntervalSince(last) < 8.4 {
            let beats = reaction(last: last, streak: tap.streak)
            var current = beats[0].pose
            for beat in beats {
                let when = last.addingTimeInterval(beat.at)
                if when <= now {
                    current = beat.pose
                } else {
                    if entries.isEmpty {
                        entries.append(BlobEntry(date: now, pose: current))
                    }
                    entries.append(BlobEntry(date: when, pose: beat.pose))
                }
            }
            if entries.isEmpty {
                entries.append(BlobEntry(date: now, pose: current))
            }
            let after = last.addingTimeInterval(8.5)
            idleStart = after > now ? after : now
        }
        if entries.isEmpty {
            entries.append(BlobEntry(date: now, pose: "idle"))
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
        var t = start.addingTimeInterval(rng.range(4.0, 10.0))
        let horizon = now.addingTimeInterval(20.0 * 60.0)
        var lastIndex = -1
        while t < horizon && out.count < 300 {
            var i = rng.int(pool.count)
            if i == lastIndex {
                i = (i + 1) % pool.count
            }
            lastIndex = i
            for step in pool[i] {
                out.append(BlobEntry(date: t, pose: step.pose))
                t = t.addingTimeInterval(step.secs)
            }
            out.append(BlobEntry(date: t, pose: "idle"))
            let gapLo = night ? 25.0 : 8.0
            let gapHi = night ? 70.0 : 30.0
            t = t.addingTimeInterval(rng.range(gapLo, gapHi))
        }
        return out
    }
}

// MARK: - Timeline

struct BlobEntry: TimelineEntry {
    let date: Date
    let pose: String
}

struct BlobProvider: TimelineProvider {
    func placeholder(in context: Context) -> BlobEntry {
        BlobEntry(date: Date(), pose: "idle")
    }

    func getSnapshot(in context: Context, completion: @escaping (BlobEntry) -> Void) {
        completion(BlobEntry(date: Date(), pose: "joy"))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BlobEntry>) -> Void) {
        let entries = BlobScript.timeline(now: Date())
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

// MARK: - View

enum PoseImage {
    static func load(_ name: String) -> UIImage? {
        guard let path = Bundle.main.path(forResource: name, ofType: "jpg", inDirectory: "Poses") else {
            return nil
        }
        return UIImage(contentsOfFile: path)
    }
}

struct BlobView: View {
    let entry: BlobEntry

    var body: some View {
        Button(intent: TickleIntent()) {
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .containerBackground(for: .widget) {
            ZStack {
                Color(red: 0.22, green: 0.22, blue: 0.23)
                if let ui = PoseImage.load(entry.pose) {
                    Image(uiImage: ui)
                        .resizable()
                        .scaledToFill()
                }
            }
        }
    }
}

// MARK: - Widget

struct BlobWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: BlobScript.kind, provider: BlobProvider()) { entry in
            BlobView(entry: entry)
        }
        .configurationDisplayName("Living Blob")
        .description("A little blob that lives on your Home Screen. Tap to tickle him.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}

@main
struct BlobWidgetBundle: WidgetBundle {
    var body: some Widget {
        BlobWidget()
    }
}
