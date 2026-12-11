//
//  ReelView.swift
//  Living Blob widget
//
//  Draws one timeline entry ("reel"). WidgetKit renders a still picture, but the private clock-hand
//  rotation effect (rebuilt by ClockHandKit) keeps turning views by the current time:
//
//  * Visibility windows: every sprite is masked by thin pie slices of a huge circle (radius ~18,000 pt).
//    The circle turns once per reel period P, so a slice covering seconds [s, e) of the reel shows the
//    sprite only during that time. Slices are plain filled polygons with a handful of corners (much
//    cheaper to draw every frame than stroked arcs of that size).
//    This is how frames of an animation follow each other (same idea as giljihun/KeyringWidget and
//    hhowell116/gif-widget, both MIT).
//  * Walking: a walker hangs on an arm about 120,000 pt long that turns once every few hours, so
//    near the top of its circle it slides sideways in a straight line at walking speed.
//
//  Everything is laid out in the page's own units (364 x 170) and scaled to fill the widget.
//

import ClockHandKit
import SwiftUI
import UIKit
import WidgetKit

let designW: CGFloat = 364
let designH: CGFloat = 170

/// UIImage wrapper so the engine file does not need UIKit.
final class UIImageBox {
    let image: UIImage

    init(_ image: UIImage) {
        self.image = image
    }

    static func load(_ path: String) -> UIImageBox? {
        guard let img = UIImage(contentsOfFile: path) else {
            return nil
        }
        return UIImageBox(img)
    }
}

// MARK: - Window slices

/// One filled ring slice per window. Seconds [s, e) of the period sit at angles
/// [-90 - e*360/P, -90 - s*360/P]; the room is at the top of the circle, `radius` away from its centre.
/// The slice runs from 400 pt inside the room to 2,500 pt outside it, with corners at most 30 degrees
/// apart, so its straight edges never cut into the room (checked numerically against an exact circle).
/// Being a thin band, a slice's bounds only reach the room while its window is near, which lets the
/// renderer skip sprites that are not showing.
struct SliceWindows: Shape {
    let wins: [[Double]]
    let period: Double
    let radius: Double

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let outer = radius + 2500
        let inner = radius - 400
        for w in wins where w.count == 2 {
            let a0 = -90.0 - 360.0 * w[1] / period
            let a1 = -90.0 - 360.0 * w[0] / period
            let span = a1 - a0
            guard span > 0 else { continue }
            let steps = max(1, Int((span / 30.0).rounded(.up)))
            for k in 0...steps {
                let a = (a0 + span * Double(k) / Double(steps)) * Double.pi / 180
                let pt = CGPoint(x: c.x + CGFloat(outer * cos(a)), y: c.y + CGFloat(outer * sin(a)))
                if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            for k in stride(from: steps, through: 0, by: -1) {
                let a = (a0 + span * Double(k) / Double(steps)) * Double.pi / 180
                p.addLine(to: CGPoint(x: c.x + CGFloat(inner * cos(a)), y: c.y + CGFloat(inner * sin(a))))
            }
            p.closeSubpath()
        }
        return p
    }
}

/// Shows the content only during the given windows of a period that starts at `ref` (unix seconds).
/// `ox`, `oy` is where the content's top-left corner sits in the 364 x 170 room, so the ring can be
/// lined up with the room centre while the masked layer stays as small as the sprite.
struct WindowMask: ViewModifier {
    let win: [[Double]]?
    let period: Double
    let ref: Double
    var ox: Double = 0
    var oy: Double = 0

    @ViewBuilder
    func body(content: Content) -> some View {
        if let win = win {
            let span = Double(designW)
            let radius = span * 50
            let alpha = 360.0 * (fmod(ref, period) / period)
            content.mask(alignment: .topLeading) {
                SliceWindows(wins: win, period: period, radius: radius)
                    .frame(width: designW, height: designH)
                    .rotationEffect(.degrees(-alpha))
                    .clockHandRotationEffect(period: .custom(period), in: .gmt)
                    .offset(y: CGFloat(radius))
                    .offset(x: CGFloat(-ox), y: CGFloat(-oy))
            }
        } else {
            content
        }
    }
}

extension Image {
    /// Keeps full colour when the Home Screen uses tinted or clear widgets.
    @ViewBuilder
    func fullColorInWidget() -> some View {
        if #available(iOS 18.0, *) {
            self.widgetAccentedRenderingMode(.fullColor)
        } else {
            self
        }
    }
}

// MARK: - Sprites

struct SpriteView: View {
    let s: Sprite
    let period: Double
    let ref: Double

    var body: some View {
        if let box = Assets.image(s.f) {
            Image(uiImage: box.image)
                .resizable()
                .interpolation(.medium)
                .fullColorInWidget()
                .frame(width: CGFloat(s.w), height: CGFloat(s.h))
                .modifier(Flip(on: (s.fl ?? 0) == 1))
                .modifier(Dim(on: (s.dim ?? 0) == 1))
                .modifier(WindowMask(win: s.win, period: period, ref: ref, ox: s.x, oy: s.y))
                .offset(x: CGFloat(s.x), y: CGFloat(s.y))
        }
    }
}

/// Only flipped sprites get a transform, and only dimmed ones get a colour filter: a filter on every
/// layer would make each one an extra off-screen pass on the Home Screen.
struct Flip: ViewModifier {
    let on: Bool
    @ViewBuilder
    func body(content: Content) -> some View {
        if on { content.scaleEffect(x: -1, y: 1) } else { content }
    }
}

struct Dim: ViewModifier {
    let on: Bool
    @ViewBuilder
    func body(content: Content) -> some View {
        if on { content.colorMultiply(Color(white: 0.17)) } else { content }
    }
}

struct WalkerView: View {
    let w: Walker
    let period: Double
    let ref: Double

    var body: some View {
        let alpha = 360.0 * (fmod(w.ts, w.Pw) / w.Pw)
        ZStack(alignment: .topLeading) {
            ForEach(Array(w.sprites.enumerated()), id: \.offset) { item in
                SpriteView(s: item.element, period: w.cyc, ref: w.ts)
            }
        }
        .frame(width: designW, height: designH, alignment: .topLeading)
        .offset(y: CGFloat(-w.R))
        .rotationEffect(.degrees(-alpha))
        .clockHandRotationEffect(period: .custom(w.Pw), in: .gmt)
        .offset(y: CGFloat(w.R))
        .scaleEffect(x: w.dir < 0 ? -1 : 1, y: 1)
        .frame(width: designW, height: designH, alignment: .topLeading)
        .modifier(WindowMask(win: w.win, period: period, ref: ref))
    }
}

struct ReelView: View {
    let reel: Reel

    var body: some View {
        let low = reel.sprites.filter { ($0.z ?? 1) == 0 }
        let mid = reel.sprites.filter { ($0.z ?? 1) == 1 }
        let top = reel.sprites.filter { ($0.z ?? 1) == 2 }
        ZStack(alignment: .topLeading) {
            if let plate = Assets.image(reel.plate) {
                Image(uiImage: plate.image)
                    .resizable()
                    .fullColorInWidget()
                    .frame(width: designW, height: designH)
            }
            ForEach(Array(low.enumerated()), id: \.offset) { item in
                SpriteView(s: item.element, period: reel.P, ref: reel.t)
            }
            ForEach(Array(reel.walkers.enumerated()), id: \.offset) { item in
                WalkerView(w: item.element, period: reel.P, ref: reel.t)
            }
            ForEach(Array(mid.enumerated()), id: \.offset) { item in
                SpriteView(s: item.element, period: reel.P, ref: reel.t)
            }
            ForEach(Array(top.enumerated()), id: \.offset) { item in
                SpriteView(s: item.element, period: reel.P, ref: reel.t)
            }
        }
        .frame(width: designW, height: designH, alignment: .topLeading)
        .clipped()
    }
}

/// A still picture for placeholders and the widget gallery.
struct PreviewPicture: View {
    var body: some View {
        if let box = Assets.image("preview.jpg") {
            Image(uiImage: box.image)
                .resizable()
                .fullColorInWidget()
                .frame(width: designW, height: designH)
        } else {
            Color(red: 0.30, green: 0.08, blue: 0.13)
                .frame(width: designW, height: designH)
        }
    }
}
