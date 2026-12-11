//
//  Engine.swift
//  Living Blob widget
//
//  Runs planner.js (shared with the web page tools) in JavaScriptCore to decide what the blob
//  does next, keeps its state between timeline reloads and collects the taps.
//

import Foundation
import JavaScriptCore

// MARK: - What the planner returns

struct Sprite: Codable {
    let f: String
    let x: Double
    let y: Double
    let w: Double
    let h: Double
    let fl: Int?
    let dim: Int?
    let z: Int?
    let win: [[Double]]?
}

struct Walker: Codable {
    let ts: Double
    let x0: Double
    let dir: Int
    let Pw: Double
    let R: Double
    let cyc: Double
    let sprites: [Sprite]
    let win: [[Double]]
}

struct Reel: Codable {
    let t: Double
    let P: Double
    let plate: String
    let sprites: [Sprite]
    let walkers: [Walker]
}

// MARK: - Files inside the widget bundle

enum Assets {
    static let root = Bundle.main.bundlePath + "/BlobAssets/"

    static func text(_ name: String) -> String? {
        try? String(contentsOfFile: root + name, encoding: .utf8)
    }

    /// Decoded images, capped by size: a widget extension is stopped by iOS at about 30 MB, and one
    /// reel needs at most ~9 MB of pictures, so ~12 MB of cache keeps the next reel warm without risk.
    private static let cache: NSCache<NSString, UIImageBox> = {
        let c = NSCache<NSString, UIImageBox>()
        c.totalCostLimit = 12_000_000
        return c
    }()

    /// The same instance is reused for every sprite that shows it.
    static func image(_ name: String) -> UIImageBox? {
        if let hit = cache.object(forKey: name as NSString) {
            return hit
        }
        guard let img = UIImageBox.load(root + name) else {
            return nil
        }
        let px = img.image.size.width * img.image.scale * img.image.size.height * img.image.scale
        cache.setObject(img, forKey: name as NSString, cost: Int(px * 4))
        return img
    }
}

// MARK: - Taps waiting for the next timeline

enum TapStore {
    private static let key = "pendingTaps"

    static func add(_ spot: Int) {
        let d = UserDefaults.standard
        var list = d.array(forKey: key) as? [[String: Double]] ?? []
        list.append(["t": Date().timeIntervalSince1970, "spot": Double(spot)])
        if list.count > 8 {
            list.removeFirst(list.count - 8)
        }
        d.set(list, forKey: key)
    }

    static func take(now: Double) -> [[String: Double]] {
        let d = UserDefaults.standard
        let list = d.array(forKey: key) as? [[String: Double]] ?? []
        d.removeObject(forKey: key)
        return list.filter { now - ($0["t"] ?? 0) < 25 }
    }
}

// MARK: - Planner bridge

enum Planner {
    private static let stateKey = "plannerState"

    /// Plans the next few minutes. With `persist == false` nothing is saved (gallery previews).
    static func run(now: Double, persist: Bool = true, fps: Int = 60) -> [Reel] {
        // The JavaScript engine and the parsed manifest are freed as soon as planning is done.
        autoreleasepool { plan(now: now, persist: persist, fps: fps) }
    }

    private static func plan(now: Double, persist: Bool, fps: Int) -> [Reel] {
        guard let js = Assets.text("planner.js"), let manifest = Assets.text("manifest.json"),
              let ctx = JSContext() else {
            return []
        }
        ctx.exceptionHandler = { _, _ in }
        ctx.evaluateScript(js)
        _ = ctx.objectForKeyedSubscript("setManifest")?.call(withArguments: [manifest])

        let d = UserDefaults.standard
        let state = persist ? (d.string(forKey: stateKey) ?? "null") : "null"
        let taps = persist ? TapStore.take(now: now) : []
        let tapsJSON = (try? JSONSerialization.data(withJSONObject: taps)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        let tz = TimeZone.current.secondsFromGMT(for: Date(timeIntervalSince1970: now))
        let input = "{\"now\":\(now),\"tz\":\(tz),\"fps\":\(fps),\"taps\":\(tapsJSON),\"state\":\(state)}"

        guard let out = ctx.objectForKeyedSubscript("plan")?.call(withArguments: [input])?.toString(),
              let data = out.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entries = obj["entries"],
              let entriesData = try? JSONSerialization.data(withJSONObject: entries),
              let reels = try? JSONDecoder().decode([Reel].self, from: entriesData) else {
            if persist {
                d.removeObject(forKey: stateKey)
            }
            return []
        }
        if persist, let st = obj["state"],
           let stData = try? JSONSerialization.data(withJSONObject: st),
           let stString = String(data: stData, encoding: .utf8) {
            d.set(stString, forKey: stateKey)
        }
        return reels
    }
}
