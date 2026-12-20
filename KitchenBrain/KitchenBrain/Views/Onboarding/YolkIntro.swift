// YolkIntro.swift
// Kitchen Brain, design Yolk: the first-launch intro, 01 and 02 (design/c-yolk/intro.html, stills 01-intro-a and
// 02-intro-b). IntroStage plays this under Yolk and the oven intro (IntroView, IntroTimeline) under Pilot.
//
//   0     ink, like the icon you just tapped
//   40    the thought dots spring in; 170 the bubble grows out of the big dot
//   290   "What's for dinner?" rises in, fully in at 510 (= 01-intro-a at 640), held to 1000
//   1000  the question folds away; 1120 the yolk drops into the bubble and lands at 1200 (medium haptic)
//   1200-1568 the camera pulls back: the ink gathers into a 320 pt disc on paper
//   1254  the wordmark rises; 1335 "Dinner, answered." (= 02-intro-b at 1620)
//   1670  the words leave; 1730 the mark flies to 03's header mark, its white turning ink as the disc closes
//   2110  it lands (selection haptic); 03 rises in from 1990; the flier fades off the real mark by 2210
//
// Every value is a function of time, like the Pilot intro, so the stills are frozen frames of the real run.
// Positions are the mockups' (393 x 852): x stays centred on wider screens, y scales with the height.

import SwiftUI

// MARK: - Beats

enum YolkIntroBeat {
    static let skipIn: Double = 150, skipInLen: Double = 200
    static let questionIn: Double = 290, questionLen: Double = 220
    static let questionOut: Double = 1000, questionOutLen: Double = 120
    static let yolkIn: Double = 1120, yolkLands: Double = 1200
    static let pullBack: Double = 1200, pullBackLen: Double = 368
    static let paperEdge: Double = 1261
    static let wordmarkIn: Double = 1254, answerIn: Double = 1335, wordsLen: Double = 250
    static let wordsOut: Double = 1670, wordsOutLen: Double = 70
    /// A tap before the fly jumps here.
    static let fly0: Double = 1730, flyLen: Double = 380
    static let discClose0: Double = 1700, discCloseLen: Double = 200
    static let land: Double = fly0 + flyLen
    static let handOff: Double = 100
    static let reveal0: Double = 1990, revealLen: Double = 280, rise: Double = 8
    static var end: Double { max(land + handOff, reveal0 + revealLen) }
    /// The stills: 01 (the question held) and 02 (the answer over its name).
    static let stillA: Double = 640, stillB: Double = 1620
}

// MARK: - Geometry

/// Where the intro's pieces sit on one screen, from the mockups' 393 x 852 phone.
struct YolkIntroLayout {
    let g: IntroGeometry

    static let markAspect: Double = 804.0 / 720.0
    static let headerMarkWidth: Double = 32

    private var dx: Double { (g.screenWidth - 393) / 2 }
    private var ky: Double { g.screenHeight / 852 }

    /// 01: the mark 305 pt wide at (44.5, 254).
    var markA: IntroRect { IntroRect(x: 44.5 + dx, y: 254 * ky, width: 305, height: 305 / Self.markAspect) }
    /// 02: the same mark with the camera pulled back, 234.4 pt wide at (79.3, 225).
    var markB: IntroRect { IntroRect(x: 79.3 + dx, y: 225 * ky, width: 234.4, height: 234.4 / Self.markAspect) }
    /// 02: the ink disc, 320 pt, centred at (196.5, 330).
    var discCentre: CGPoint { CGPoint(x: 196.5 + dx, y: 330 * ky) }
    /// Ink over the whole screen from the disc's centre.
    var coverRadius: Double {
        let c = discCentre
        let far = [CGPoint(x: 0, y: 0), CGPoint(x: g.screenWidth, y: 0), CGPoint(x: 0, y: g.screenHeight),
                   CGPoint(x: g.screenWidth, y: g.screenHeight)]
            .map { hypot(Double($0.x - c.x), Double($0.y - c.y)) }.max() ?? 600
        return far + 2
    }
    /// 01's question, centred on the egg's centre (242, 354.5).
    var question: CGPoint { CGPoint(x: 242 + dx, y: 354.5 * ky) }
    /// 02's answer: two 44 pt lines from y 532.
    var answer: CGPoint { CGPoint(x: g.screenWidth / 2, y: 532 * ky + 44) }
    /// 02's wordmark: 28 pt line, 72 pt over the bottom.
    var wordmark: CGPoint { CGPoint(x: g.screenWidth / 2, y: g.screenHeight - 72 - 14) }
    /// 03's header mark: 32 wide at the margin, centred in the flow bar.
    var dock: IntroRect {
        let w = Self.headerMarkWidth
        let h = w / Self.markAspect
        return IntroRect(x: g.safeLeading + IntroGeometry.margin, y: g.safeTop + (g.barHeight - h) / 2, width: w, height: h)
    }
    /// The Skip label, as 03's own Skip sits (trailing, in the bar).
    var skip: CGPoint { CGPoint(x: g.screenWidth - 8 - 12 - 18, y: g.safeTop + g.barHeight / 2) }
    var titleTop: Double { g.titleTop }

    static func lerp(_ a: IntroRect, _ b: IntroRect, _ p: Double) -> IntroRect {
        IntroRect(x: a.x + (b.x - a.x) * p, y: a.y + (b.y - a.y) * p,
                  width: a.width + (b.width - a.width) * p, height: a.height + (b.height - a.height) * p)
    }
}

// MARK: - One frame

struct YolkIntroFrame: Equatable {
    var mark: IntroRect
    var markOpacity: Double
    /// 0 white (on ink), 1 ink (on paper).
    var markInk: Double
    var bubbleScale: Double
    var bigDotScale: Double
    var smallDotScale: Double
    var yolkScale: Double
    var yolkShadow: Double
    var discRadius: Double
    var questionOpacity: Double
    var questionY: Double
    var questionScale: Double
    var answerOpacity: Double
    var answerY: Double
    var wordmarkOpacity: Double
    var wordmarkY: Double
    var skipOpacity: Double
    /// The Skip label and the status of the ground under it: white on ink until the paper's edge passes.
    var onInk: Bool
    var revealOpacity: Double
    var revealY: Double
    var coversMark: Bool
    var catchesTaps: Bool
    var interactive: Bool

    static func at(_ t: Double, _ l: YolkIntroLayout) -> YolkIntroFrame {
        typealias B = YolkIntroBeat
        typealias C = IntroCurve
        func u(_ start: Double, _ len: Double) -> Double { C.clamp((t - start) / len) }
        func pop(_ start: Double, _ len: Double, bounce: Double) -> Double {
            C.springTo1((t - start) / 1000, duration: len / 1000, bounce: bounce, length: len / 1000)
        }

        // The thought forms.
        let small = t < 40 ? 0.001 : max(0.001, pop(40, 150, bounce: 0.45))
        let big = t < 90 ? 0.001 : max(0.001, pop(90, 160, bounce: 0.45))
        let bubble = t < 170 ? 0 : 0.12 + 0.88 * pop(170, 300, bounce: 0.3)

        // The question.
        let qIn = C.easeOut(u(B.questionIn, B.questionLen))
        let qOut = C.easeIn(u(B.questionOut, B.questionOutLen))
        let qOpacity = qIn * (1 - qOut)
        let qY = 10 * (1 - qIn)
        let qScale = 1 - 0.15 * qOut

        // The yolk lands.
        let yolk = t < B.yolkIn ? 0 : pop(B.yolkIn, 260, bounce: 0.35)

        // The pull-back: the mark from 01's size to 02's, the ink into the disc.
        let pull = C.bezier(0.45, 0, 0.2, 1, u(B.pullBack, B.pullBackLen))
        let fly = t < B.fly0 ? 0 : C.springTo1((t - B.fly0) / 1000, duration: 0.38, bounce: 0, length: B.flyLen / 1000)
        var mark = YolkIntroLayout.lerp(l.markA, l.markB, pull)
        if fly > 0 { mark = YolkIntroLayout.lerp(l.markB, l.dock, fly) }

        let close = C.easeIn(u(B.discClose0, B.discCloseLen))
        let disc = (l.coverRadius + (160 - l.coverRadius) * pull) * (1 - close)
        let ink = C.smooth(u(B.fly0, 120))

        // The words of 02.
        let out = C.easeIn(u(B.wordsOut, B.wordsOutLen))
        let wIn = C.easeOut(u(B.wordmarkIn, B.wordsLen))
        let aIn = C.easeOut(u(B.answerIn, B.wordsLen))

        // Skip: in on ink, out with the words.
        let skip = C.easeOut(u(B.skipIn, B.skipInLen)) * (1 - out)

        // 03 under it.
        let r = u(B.reveal0, B.revealLen)
        let revealOpacity = C.easeOut(C.clamp(r / 0.6))
        let revealY = B.rise * (1 - C.easeOut(r))
        let handOff = t <= B.land ? 1 : 1 - C.clamp((t - B.land) / B.handOff)

        return YolkIntroFrame(mark: mark, markOpacity: handOff, markInk: ink, bubbleScale: bubble,
                              bigDotScale: big, smallDotScale: small, yolkScale: yolk,
                              yolkShadow: C.clamp(yolk) * (1 - ink), discRadius: disc,
                              questionOpacity: qOpacity, questionY: qY, questionScale: qScale,
                              answerOpacity: aIn * (1 - out), answerY: 16 * (1 - aIn) - 4 * out,
                              wordmarkOpacity: wIn * (1 - out), wordmarkY: 12 * (1 - wIn) - 4 * out,
                              skipOpacity: skip, onInk: t < B.paperEdge,
                              revealOpacity: revealOpacity, revealY: revealY,
                              coversMark: t < B.land, catchesTaps: t < B.fly0, interactive: t >= B.reveal0)
    }
}

// MARK: - The view

/// One frame of the Yolk intro over 03, in the safe area's coordinates. Hidden from VoiceOver; before the fly a tap
/// anywhere skips to it.
struct YolkIntroView: View {
    let frame: YolkIntroFrame
    let layout: YolkIntroLayout
    var onSkip: () -> Void = {}

    private var g: IntroGeometry { layout.g }

    var body: some View {
        ZStack {
            if frame.catchesTaps {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onSkip)
                    .ignoresSafeArea()
            }
            if frame.coversMark {
                let d = layout.dock
                PilotColor.canvas
                    .frame(width: d.width + 4, height: d.height + 4 + YolkIntroBeat.rise)
                    .position(point(d.midX, d.midY + YolkIntroBeat.rise / 2))
            }
            if frame.discRadius > 0.5 {
                Circle()
                    .fill(YolkPalette.ink)
                    .frame(width: frame.discRadius * 2, height: frame.discRadius * 2)
                    .position(point(Double(layout.discCentre.x), Double(layout.discCentre.y)))
            }
            YolkIntroMark(frame: frame)
                .frame(width: frame.mark.width, height: frame.mark.height)
                .opacity(frame.markOpacity)
                .position(point(frame.mark.midX, frame.mark.midY))
            YolkIntroLines(lines: ["What\u{2019}s for", "dinner?"], size: 28, lineHeight: 31, tracking: -0.025)
                .scaleEffect(frame.questionScale)
                .opacity(frame.questionOpacity)
                .position(point(Double(layout.question.x), Double(layout.question.y) + frame.questionY))
            YolkIntroLines(lines: ["Dinner,", "answered."], size: 44, lineHeight: 44, tracking: -0.04)
                .opacity(frame.answerOpacity)
                .position(point(Double(layout.answer.x), Double(layout.answer.y) + frame.answerY))
            YolkWordmark(size: 24)
                .opacity(frame.wordmarkOpacity)
                .position(point(Double(layout.wordmark.x), Double(layout.wordmark.y) + frame.wordmarkY))
            Text("Skip")
                .font(.pilot(.bold, fixedSize: 17))
                .foregroundStyle(frame.onInk ? Color.white : YolkPalette.ink)
                .fixedSize()
                .opacity(frame.skipOpacity)
                .position(point(Double(layout.skip.x), Double(layout.skip.y)))
        }
        .allowsHitTesting(frame.catchesTaps)
        .accessibilityHidden(true)
    }

    private func point(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: x - g.safeLeading, y: y - g.safeTop)
    }
}

/// Centred lines of 800 type at a set line height (lineSpacing cannot go negative, so the lines are stacked).
struct YolkIntroLines: View {
    let lines: [String]
    let size: CGFloat
    let lineHeight: CGFloat
    let tracking: CGFloat

    var body: some View {
        VStack(spacing: lineHeight - size * PilotTextStyle.naturalLine) {
            ForEach(lines, id: \.self) { line in
                Text(line)
                    .font(.pilot(.extraBold, fixedSize: size))
                    .kerning(tracking * size)
                    .lineLimit(1)
            }
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(YolkPalette.ink)
        .fixedSize()
    }
}

/// The thinking egg as the intro draws it (mark.svg, 804 x 720): the bubble without its cut-out, the two dots, and
/// the landed yolk (#F2AE00) with its contact shadow. White on the ink, turning ink as it flies to the header.
struct YolkIntroMark: View {
    let frame: YolkIntroFrame

    private static let bigDot = CGPoint(x: 191.4, y: 545.9)
    private static let smallDot = CGPoint(x: 61.6, y: 658.8)
    private static let yolkCentre = CGPoint(x: 594, y: 205)
    private static let landedYolk = Color(red: 0xF2 / 255, green: 0xAE / 255, blue: 0)
    private static let outline: Path = YolkPathText.path("M274.6 193.4C267.4 145.9 284.6 98 320.5 66C356.4 34 405.9 22.4 452.3 35C484.5 43.8 518.9 39.6 548.1 23.4C613.7 -12.9 695.3 -2.3 749.4 49.6C803.5 101.6 817.4 182.7 783.8 249.7C771.2 274.8 767.2 303.4 772.5 331C782 380.8 764.7 432 727 465.9C689.2 499.8 636.5 511.5 588 496.8C555.7 487 520.8 490.3 491 506.1C424.4 541.4 342.6 528.9 289.5 475.3C236.5 421.8 224.7 339.9 260.6 273.6C273.9 249.1 278.8 220.9 274.6 193.4Z")

    var body: some View {
        let colour = mix(Color.white, YolkPalette.ink, frame.markInk)
        Canvas { context, size in
            let k = min(size.width / 804, size.height / 720)
            var c = context
            c.translateBy(x: (size.width - 804 * k) / 2, y: (size.height - 720 * k) / 2)
            c.scaleBy(x: k, y: k)
            if frame.bubbleScale > 0.001 {
                c.fill(Self.outline.applying(Self.scale(frame.bubbleScale, about: Self.bigDot)), with: .color(colour))
            }
            c.fill(Self.circle(Self.bigDot, 90 * frame.bigDotScale), with: .color(colour))
            c.fill(Self.circle(Self.smallDot, 60 * frame.smallDotScale), with: .color(colour))
            if frame.yolkScale > 0.001 {
                if frame.yolkShadow > 0.01 {
                    var s = c
                    s.opacity = frame.yolkShadow
                    s.translateBy(x: 608, y: 246)
                    s.scaleBy(x: 1, y: 122.0 / 150.0)
                    let brown = Color(red: 0x7A / 255, green: 0x4A / 255, blue: 0)
                    s.fill(Path(ellipseIn: CGRect(x: -150, y: -150, width: 300, height: 300)),
                           with: .radialGradient(Gradient(stops: [
                               .init(color: brown.opacity(0.42), location: 0),
                               .init(color: brown.opacity(0.16), location: 0.6),
                               .init(color: brown.opacity(0), location: 1)]),
                               center: .zero, startRadius: 0, endRadius: 150))
                }
                c.fill(Self.circle(Self.yolkCentre, 133 * frame.yolkScale), with: .color(Self.landedYolk))
            }
        }
        .accessibilityHidden(true)
    }

    private static func circle(_ p: CGPoint, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
    }

    private static func scale(_ s: Double, about p: CGPoint) -> CGAffineTransform {
        CGAffineTransform(translationX: p.x, y: p.y).scaledBy(x: s, y: s).translatedBy(x: -p.x, y: -p.y)
    }

    /// White to ink (#141414) by `p`.
    private func mix(_ a: Color, _ b: Color, _ p: Double) -> Color {
        let v = 1 - (1 - 0x14 / 255.0) * p
        return Color(red: v, green: v, blue: v)
    }
}

// MARK: - The wordmark

/// Yolk's lettered wordmark (design/c-yolk/yolk.js): "Kitchen Brain" in Schibsted Grotesk 800 at -3%, hand-kerned,
/// a tighter word space, and the i of Brain dotted with the yolk, ringed in the word's own colour.
struct YolkWordmark: View {
    var size: CGFloat = 24
    var color: Color = YolkPalette.ink

    /// em after each letter (yolk.js KERN).
    private static let kern: [Character: CGFloat] = ["K": -0.012, "i": 0.004, "t": -0.008, "c": -0.004, "h": 0,
                                                     "e": -0.006, "n": 0, "B": -0.006, "r": -0.022, "a": -0.004]
    /// The space glyph is 394/2048 em; the wordmark's word space is 0.17 em.
    private static let spaceKern: CGFloat = 0.17 - 394.0 / 2048.0

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            letters("Kitchen Bra")
            ZStack(alignment: Alignment(horizontal: .leading, vertical: .firstTextBaseline)) {
                Text("\u{0131}")
                    .font(.pilot(.extraBold, fixedSize: size))
                    .kerning((-0.03 + 0.004) * size)
                ZStack {
                    Circle().fill(color)
                    Circle().fill(YolkPalette.yolk).padding(0.214 * size * 24 / 214)
                }
                .frame(width: 0.214 * size, height: 0.214 * size)
                .alignmentGuide(.firstTextBaseline) { d in d[.bottom] + 0.581 * size }
                .offset(x: 0.043 * size)
            }
            letters("n")
        }
        .foregroundStyle(color)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Kitchen Brain")
    }

    private func letters(_ s: String) -> Text {
        s.reduce(Text("")) { text, ch in
            let k: CGFloat = ch == " " ? Self.spaceKern : (-0.03 + (Self.kern[ch] ?? 0))
            return text + Text(String(ch)).font(.pilot(.extraBold, fixedSize: size)).kerning(k * size)
        }
    }
}
