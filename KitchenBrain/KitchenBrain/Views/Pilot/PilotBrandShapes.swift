// PilotBrandShapes.swift
// Kitchen Brain, direction "Pilot": the oven mark, the pilot flame and the wordmark as SwiftUI shapes.
//
// GENERATED from design/a-pilot/w5/tools/geo.js (the same geometry as icon.svg, mark.svg and wordmark.svg) by
// handoff/pilot/assets-tools/scripts/build_assets.py. Do not edit the numbers by hand; re-run the script.
//
// How the numbers work: every shape is written in unit coordinates of its design box (0...1 across and down) and is
// drawn into the largest rect of the box's aspect ratio centred in the rect it is given, so it never stretches and
// all oven layers line up when they share one frame. Paths have no overlaps and their holes wind the other way,
// so the default non-zero fill and an even-odd fill give the same result.
//
// Sizes in the design: header mark 28 pt wide (03, 04, 06b); intro oven 152 pt wide (01, 02); wordmark 40 pt tall (02);
// pilot knob flame 13 x 26.325 pt in a 44 pt knob.

import SwiftUI

// MARK: - Boxes

/// The design boxes the shapes are drawn in (source units: the 1024 icon grid for the oven, glyph units for the wordmark).
enum BrandBox {
    /// Oven: x 212 to 812, y 222 to 802 on the icon grid (600 x 580).
    static let ovenAspect: CGFloat = 600.0 / 580.0
    /// Flame: 80 x 162.
    static let flameAspect: CGFloat = 80.0 / 162.0
    /// Wordmark: x -10 to 5821, y -820 to 20 in glyph units (5831 x 840); the baseline is at y 0.
    static let wordmarkAspect: CGFloat = 5831.0 / 840.0
    /// Where the lamp's centre (708, 312) sits in the oven box: the anchor for the intro's lamp click (scaleEffect).
    static let lampAnchor = UnitPoint(x: 0.826667, y: 0.155172)
    /// The wordmark's baseline, as a fraction of its height from the top.
    static let wordmarkBaseline: CGFloat = 0.97619
}

/// Maps unit coordinates into the largest rect of `aspect` (width / height) centred in `rect`.
struct BrandUnit {
    let origin: CGPoint
    let size: CGSize

    init(_ rect: CGRect, aspect: CGFloat) {
        let w = min(rect.width, rect.height * aspect)
        let h = aspect > 0 ? w / aspect : 0
        origin = CGPoint(x: rect.midX - w / 2, y: rect.midY - h / 2)
        size = CGSize(width: w, height: h)
    }

    subscript(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: origin.x + x * size.width, y: origin.y + y * size.height)
    }
}

// MARK: - Shapes (generated)

/// The oven's ink body: 600 x 580 on the 1024 icon grid, corner radius 104.
struct OvenBody: Shape {
    func path(in rect: CGRect) -> Path {
        let u = BrandUnit(rect, aspect: BrandBox.ovenAspect)
        var p = Path()
        p.move(to: u[0.173333, 0])
        p.addLine(to: u[0.826667, 0])
        p.addCurve(to: u[1, 0.17931], control1: u[0.922396, 0], control2: u[1, 0.08028])
        p.addLine(to: u[1, 0.82069])
        p.addCurve(to: u[0.826667, 1], control1: u[1, 0.91972], control2: u[0.922396, 1])
        p.addLine(to: u[0.173333, 1])
        p.addCurve(to: u[0, 0.82069], control1: u[0.077604, 1], control2: u[0, 0.91972])
        p.addLine(to: u[0, 0.17931])
        p.addCurve(to: u[0.173333, 0], control1: u[0, 0.08028], control2: u[0.077604, 0])
        p.closeSubpath()
        return p
    }
}

/// The two knobs, r 32 at (316, 312) and (408, 312).
struct OvenKnobs: Shape {
    func path(in rect: CGRect) -> Path {
        let u = BrandUnit(rect, aspect: BrandBox.ovenAspect)
        var p = Path()
        p.move(to: u[0.12, 0.155172])
        p.addCurve(to: u[0.173333, 0.1], control1: u[0.12, 0.124702], control2: u[0.143878, 0.1])
        p.addCurve(to: u[0.226667, 0.155172], control1: u[0.202789, 0.1], control2: u[0.226667, 0.124702])
        p.addCurve(to: u[0.173333, 0.210345], control1: u[0.226667, 0.185643], control2: u[0.202789, 0.210345])
        p.addCurve(to: u[0.12, 0.155172], control1: u[0.143878, 0.210345], control2: u[0.12, 0.185643])
        p.closeSubpath()
        p.move(to: u[0.273333, 0.155172])
        p.addCurve(to: u[0.326667, 0.1], control1: u[0.273333, 0.124702], control2: u[0.297211, 0.1])
        p.addCurve(to: u[0.38, 0.155172], control1: u[0.356122, 0.1], control2: u[0.38, 0.124702])
        p.addCurve(to: u[0.326667, 0.210345], control1: u[0.38, 0.185643], control2: u[0.356122, 0.210345])
        p.addCurve(to: u[0.273333, 0.155172], control1: u[0.297211, 0.210345], control2: u[0.273333, 0.185643])
        p.closeSubpath()
        return p
    }
}

/// The "on" lamp, r 34 at (708, 312). Scale it about `BrandBox.lampAnchor`.
struct OvenLamp: Shape {
    func path(in rect: CGRect) -> Path {
        let u = BrandUnit(rect, aspect: BrandBox.ovenAspect)
        var p = Path()
        p.move(to: u[0.77, 0.155172])
        p.addCurve(to: u[0.826667, 0.096552], control1: u[0.77, 0.122797], control2: u[0.79537, 0.096552])
        p.addCurve(to: u[0.883333, 0.155172], control1: u[0.857963, 0.096552], control2: u[0.883333, 0.122797])
        p.addCurve(to: u[0.826667, 0.213793], control1: u[0.883333, 0.187548], control2: u[0.857963, 0.213793])
        p.addCurve(to: u[0.77, 0.155172], control1: u[0.79537, 0.213793], control2: u[0.77, 0.187548])
        p.closeSubpath()
        return p
    }
}

/// The door handle, a capsule from x 316 to 708, y 387 to 421.
struct OvenHandle: Shape {
    func path(in rect: CGRect) -> Path {
        let u = BrandUnit(rect, aspect: BrandBox.ovenAspect)
        var p = Path()
        p.move(to: u[0.173333, 0.343103])
        p.addCurve(to: u[0.145, 0.313793], control1: u[0.157685, 0.343103], control2: u[0.145, 0.329981])
        p.addCurve(to: u[0.173333, 0.284483], control1: u[0.145, 0.297605], control2: u[0.157685, 0.284483])
        p.addLine(to: u[0.826667, 0.284483])
        p.addCurve(to: u[0.855, 0.313793], control1: u[0.842315, 0.284483], control2: u[0.855, 0.297605])
        p.addCurve(to: u[0.826667, 0.343103], control1: u[0.855, 0.329981], control2: u[0.842315, 0.343103])
        p.addLine(to: u[0.173333, 0.343103])
        p.closeSubpath()
        return p
    }
}

/// The window, 440 x 270 at (292, 460), corner radius 48: the part that lights.
struct OvenWindow: Shape {
    func path(in rect: CGRect) -> Path {
        let u = BrandUnit(rect, aspect: BrandBox.ovenAspect)
        var p = Path()
        p.move(to: u[0.213333, 0.410345])
        p.addLine(to: u[0.786667, 0.410345])
        p.addCurve(to: u[0.866667, 0.493103], control1: u[0.830849, 0.410345], control2: u[0.866667, 0.447397])
        p.addLine(to: u[0.866667, 0.793103])
        p.addCurve(to: u[0.786667, 0.875862], control1: u[0.866667, 0.83881], control2: u[0.830849, 0.875862])
        p.addLine(to: u[0.213333, 0.875862])
        p.addCurve(to: u[0.133333, 0.793103], control1: u[0.169151, 0.875862], control2: u[0.133333, 0.83881])
        p.addLine(to: u[0.133333, 0.493103])
        p.addCurve(to: u[0.213333, 0.410345], control1: u[0.133333, 0.447397], control2: u[0.169151, 0.410345])
        p.closeSubpath()
        return p
    }
}

/// The cocotte in the window (lid knob, dome, rim, pot and two handles), drawn over the window.
struct OvenPot: Shape {
    func path(in rect: CGRect) -> Path {
        let u = BrandUnit(rect, aspect: BrandBox.ovenAspect)
        var p = Path()
        p.move(to: u[0.288, 0.611035])
        p.addLine(to: u[0.712, 0.611035])
        p.addCurve(to: u[0.72, 0.61931], control1: u[0.716418, 0.611035], control2: u[0.72, 0.61474])
        p.addLine(to: u[0.72, 0.636823])
        p.addCurve(to: u[0.732, 0.633793], control1: u[0.72359, 0.634887], control2: u[0.727672, 0.633793])
        p.addLine(to: u[0.752, 0.633793])
        p.addCurve(to: u[0.778, 0.66069], control1: u[0.766359, 0.633793], control2: u[0.778, 0.645835])
        p.addCurve(to: u[0.752, 0.687586], control1: u[0.778, 0.675544], control2: u[0.766359, 0.687586])
        p.addLine(to: u[0.732, 0.687586])
        p.addCurve(to: u[0.72, 0.684556], control1: u[0.727672, 0.687586], control2: u[0.72359, 0.686492])
        p.addLine(to: u[0.72, 0.737241])
        p.addCurve(to: u[0.616, 0.844828], control1: u[0.72, 0.79666], control2: u[0.673438, 0.844828])
        p.addLine(to: u[0.384, 0.844828])
        p.addCurve(to: u[0.28, 0.737241], control1: u[0.326562, 0.844828], control2: u[0.28, 0.79666])
        p.addLine(to: u[0.28, 0.684556])
        p.addCurve(to: u[0.268, 0.687586], control1: u[0.27641, 0.686492], control2: u[0.272328, 0.687586])
        p.addLine(to: u[0.248, 0.687586])
        p.addCurve(to: u[0.222, 0.66069], control1: u[0.233641, 0.687586], control2: u[0.222, 0.675544])
        p.addCurve(to: u[0.248, 0.633793], control1: u[0.222, 0.645835], control2: u[0.233641, 0.633793])
        p.addLine(to: u[0.268, 0.633793])
        p.addCurve(to: u[0.28, 0.636823], control1: u[0.272328, 0.633793], control2: u[0.27641, 0.634887])
        p.addLine(to: u[0.28, 0.61931])
        p.addCurve(to: u[0.288, 0.611035], control1: u[0.28, 0.61474], control2: u[0.283582, 0.611035])
        p.closeSubpath()
        p.move(to: u[0.279, 0.569655])
        p.addLine(to: u[0.292209, 0.569655])
        p.addCurve(to: u[0.707791, 0.569655], control1: u[0.352454, 0.493793], control2: u[0.647546, 0.493793])
        p.addLine(to: u[0.721, 0.569655])
        p.addCurve(to: u[0.736, 0.585172], control1: u[0.729284, 0.569655], control2: u[0.736, 0.576602])
        p.addCurve(to: u[0.721, 0.60069], control1: u[0.736, 0.593742], control2: u[0.729284, 0.60069])
        p.addLine(to: u[0.279, 0.60069])
        p.addCurve(to: u[0.264, 0.585172], control1: u[0.270716, 0.60069], control2: u[0.264, 0.593742])
        p.addCurve(to: u[0.279, 0.569655], control1: u[0.264, 0.576602], control2: u[0.270716, 0.569655])
        p.closeSubpath()
        p.move(to: u[0.464, 0.474483])
        p.addCurve(to: u[0.5, 0.437241], control1: u[0.464, 0.453915], control2: u[0.480118, 0.437241])
        p.addCurve(to: u[0.536, 0.474483], control1: u[0.519882, 0.437241], control2: u[0.536, 0.453915])
        p.addCurve(to: u[0.5, 0.511724], control1: u[0.536, 0.495051], control2: u[0.519882, 0.511724])
        p.addCurve(to: u[0.464, 0.474483], control1: u[0.480118, 0.511724], control2: u[0.464, 0.495051])
        p.closeSubpath()
        return p
    }
}

/// mark.svg: the oven in one colour, window, lamp and handle cut out, the pot standing in the window.
struct OvenMono: Shape {
    func path(in rect: CGRect) -> Path {
        let u = BrandUnit(rect, aspect: BrandBox.ovenAspect)
        var p = Path()
        p.move(to: u[0.173333, 0])
        p.addLine(to: u[0.826667, 0])
        p.addCurve(to: u[1, 0.17931], control1: u[0.922396, 0], control2: u[1, 0.08028])
        p.addLine(to: u[1, 0.82069])
        p.addCurve(to: u[0.826667, 1], control1: u[1, 0.91972], control2: u[0.922396, 1])
        p.addLine(to: u[0.173333, 1])
        p.addCurve(to: u[0, 0.82069], control1: u[0.077604, 1], control2: u[0, 0.91972])
        p.addLine(to: u[0, 0.17931])
        p.addCurve(to: u[0.173333, 0], control1: u[0, 0.08028], control2: u[0.077604, 0])
        p.closeSubpath()
        p.move(to: u[0.213333, 0.410345])
        p.addCurve(to: u[0.133333, 0.493103], control1: u[0.169151, 0.410345], control2: u[0.133333, 0.447397])
        p.addLine(to: u[0.133333, 0.793103])
        p.addCurve(to: u[0.213333, 0.875862], control1: u[0.133333, 0.83881], control2: u[0.169151, 0.875862])
        p.addLine(to: u[0.786667, 0.875862])
        p.addCurve(to: u[0.866667, 0.793103], control1: u[0.830849, 0.875862], control2: u[0.866667, 0.83881])
        p.addLine(to: u[0.866667, 0.493103])
        p.addCurve(to: u[0.786667, 0.410345], control1: u[0.866667, 0.447397], control2: u[0.830849, 0.410345])
        p.closeSubpath()
        p.move(to: u[0.288, 0.611035])
        p.addLine(to: u[0.712, 0.611035])
        p.addCurve(to: u[0.72, 0.61931], control1: u[0.716418, 0.611035], control2: u[0.72, 0.61474])
        p.addLine(to: u[0.72, 0.636823])
        p.addCurve(to: u[0.732, 0.633793], control1: u[0.72359, 0.634887], control2: u[0.727672, 0.633793])
        p.addLine(to: u[0.752, 0.633793])
        p.addCurve(to: u[0.778, 0.66069], control1: u[0.766359, 0.633793], control2: u[0.778, 0.645835])
        p.addCurve(to: u[0.752, 0.687586], control1: u[0.778, 0.675544], control2: u[0.766359, 0.687586])
        p.addLine(to: u[0.732, 0.687586])
        p.addCurve(to: u[0.72, 0.684556], control1: u[0.727672, 0.687586], control2: u[0.72359, 0.686492])
        p.addLine(to: u[0.72, 0.737241])
        p.addCurve(to: u[0.616, 0.844828], control1: u[0.72, 0.79666], control2: u[0.673438, 0.844828])
        p.addLine(to: u[0.384, 0.844828])
        p.addCurve(to: u[0.28, 0.737241], control1: u[0.326562, 0.844828], control2: u[0.28, 0.79666])
        p.addLine(to: u[0.28, 0.684556])
        p.addCurve(to: u[0.268, 0.687586], control1: u[0.27641, 0.686492], control2: u[0.272328, 0.687586])
        p.addLine(to: u[0.248, 0.687586])
        p.addCurve(to: u[0.222, 0.66069], control1: u[0.233641, 0.687586], control2: u[0.222, 0.675544])
        p.addCurve(to: u[0.248, 0.633793], control1: u[0.222, 0.645835], control2: u[0.233641, 0.633793])
        p.addLine(to: u[0.268, 0.633793])
        p.addCurve(to: u[0.28, 0.636823], control1: u[0.272328, 0.633793], control2: u[0.27641, 0.634887])
        p.addLine(to: u[0.28, 0.61931])
        p.addCurve(to: u[0.288, 0.611035], control1: u[0.28, 0.61474], control2: u[0.283582, 0.611035])
        p.closeSubpath()
        p.move(to: u[0.173333, 0.343103])
        p.addLine(to: u[0.826667, 0.343103])
        p.addCurve(to: u[0.855, 0.313793], control1: u[0.842315, 0.343103], control2: u[0.855, 0.329981])
        p.addCurve(to: u[0.826667, 0.284483], control1: u[0.855, 0.297605], control2: u[0.842315, 0.284483])
        p.addLine(to: u[0.173333, 0.284483])
        p.addCurve(to: u[0.145, 0.313793], control1: u[0.157685, 0.284483], control2: u[0.145, 0.297605])
        p.addCurve(to: u[0.173333, 0.343103], control1: u[0.145, 0.329981], control2: u[0.157685, 0.343103])
        p.closeSubpath()
        p.move(to: u[0.279, 0.569655])
        p.addLine(to: u[0.292209, 0.569655])
        p.addCurve(to: u[0.707791, 0.569655], control1: u[0.352454, 0.493793], control2: u[0.647546, 0.493793])
        p.addLine(to: u[0.721, 0.569655])
        p.addCurve(to: u[0.736, 0.585172], control1: u[0.729284, 0.569655], control2: u[0.736, 0.576602])
        p.addCurve(to: u[0.721, 0.60069], control1: u[0.736, 0.593742], control2: u[0.729284, 0.60069])
        p.addLine(to: u[0.279, 0.60069])
        p.addCurve(to: u[0.264, 0.585172], control1: u[0.270716, 0.60069], control2: u[0.264, 0.593742])
        p.addCurve(to: u[0.279, 0.569655], control1: u[0.264, 0.576602], control2: u[0.270716, 0.569655])
        p.closeSubpath()
        p.move(to: u[0.77, 0.155172])
        p.addCurve(to: u[0.826667, 0.213793], control1: u[0.77, 0.187548], control2: u[0.79537, 0.213793])
        p.addCurve(to: u[0.883333, 0.155172], control1: u[0.857963, 0.213793], control2: u[0.883333, 0.187548])
        p.addCurve(to: u[0.826667, 0.096552], control1: u[0.883333, 0.122797], control2: u[0.857963, 0.096552])
        p.addCurve(to: u[0.77, 0.155172], control1: u[0.79537, 0.096552], control2: u[0.77, 0.122797])
        p.closeSubpath()
        p.move(to: u[0.464, 0.474483])
        p.addCurve(to: u[0.5, 0.437241], control1: u[0.464, 0.453915], control2: u[0.480118, 0.437241])
        p.addCurve(to: u[0.536, 0.474483], control1: u[0.519882, 0.437241], control2: u[0.536, 0.453915])
        p.addCurve(to: u[0.5, 0.511724], control1: u[0.536, 0.495051], control2: u[0.519882, 0.511724])
        p.addCurve(to: u[0.464, 0.474483], control1: u[0.480118, 0.511724], control2: u[0.464, 0.495051])
        p.closeSubpath()
        return p
    }
}

/// The pilot flame (knob and tittle): 80 x 162, tip at (46, 0), its core cut out.
struct Flame: Shape {
    func path(in rect: CGRect) -> Path {
        let u = BrandUnit(rect, aspect: BrandBox.flameAspect)
        var p = Path()
        p.move(to: u[0.575, 0])
        p.addCurve(to: u[0.717769, 0.352367], control1: u[0.563013, 0.106555], control2: u[0.637245, 0.224465])
        p.addCurve(to: u[0.9, 0.802469], control1: u[0.805178, 0.491207], control2: u[0.9, 0.641821])
        p.addCurve(to: u[0.5, 1], control1: u[0.9, 0.911562], control2: u[0.720914, 1])
        p.addCurve(to: u[0.1, 0.802469], control1: u[0.279086, 1], control2: u[0.1, 0.911562])
        p.addCurve(to: u[0.575, 0], control1: u[0.1, 0.518519], control2: u[0.425, 0.320988])
        p.closeSubpath()
        p.move(to: u[0.5125, 0.580247])
        p.addCurve(to: u[0.35, 0.851852], control1: u[0.475, 0.67284], control2: u[0.35, 0.746914])
        p.addCurve(to: u[0.5, 0.925926], control1: u[0.35, 0.892762], control2: u[0.417157, 0.925926])
        p.addCurve(to: u[0.65, 0.851852], control1: u[0.582843, 0.925926], control2: u[0.65, 0.892762])
        p.addCurve(to: u[0.5125, 0.580247], control1: u[0.65, 0.746914], control2: u[0.5375, 0.666667])
        p.closeSubpath()
        return p
    }
}

/// "kitchen brain" in Figtree ExtraBold outlines (single-storey a), without the tittle of the second i.
struct WordmarkLetters: Shape {
    func path(in rect: CGRect) -> Path {
        let u = BrandUnit(rect, aspect: BrandBox.wordmarkAspect)
        var p = Path()
        p.move(to: u[0.660093, 0.990476])
        p.addQuadCurve(to: u[0.645687, 0.967262], control: u[0.651861, 0.990476])
        p.addQuadCurve(to: u[0.635397, 0.9], control: u[0.639513, 0.944048])
        p.addLine(to: u[0.634368, 0.97619])
        p.addLine(to: u[0.608986, 0.97619])
        p.addLine(to: u[0.608986, 0.142857])
        p.addLine(to: u[0.63574, 0.142857])
        p.addLine(to: u[0.63574, 0.452381])
        p.addQuadCurve(to: u[0.645944, 0.38869], control: u[0.639856, 0.410714])
        p.addQuadCurve(to: u[0.660093, 0.366667], control: u[0.652032, 0.366667])
        p.addQuadCurve(to: u[0.680844, 0.404167], control: u[0.672097, 0.366667])
        p.addQuadCurve(to: u[0.694221, 0.51131], control: u[0.68959, 0.441667])
        p.addQuadCurve(to: u[0.698851, 0.678571], control: u[0.698851, 0.580952])
        p.addQuadCurve(to: u[0.694221, 0.845238], control: u[0.698851, 0.775])
        p.addQuadCurve(to: u[0.680844, 0.952976], control: u[0.68959, 0.915476])
        p.addQuadCurve(to: u[0.660093, 0.990476], control: u[0.672097, 0.990476])
        p.closeSubpath()
        p.move(to: u[0.802092, 0.990476])
        p.addQuadCurve(to: u[0.781427, 0.952976], control: u[0.790087, 0.990476])
        p.addQuadCurve(to: u[0.76805, 0.845238], control: u[0.772766, 0.915476])
        p.addQuadCurve(to: u[0.763334, 0.678571], control: u[0.763334, 0.775])
        p.addQuadCurve(to: u[0.76805, 0.51131], control: u[0.763334, 0.580952])
        p.addQuadCurve(to: u[0.781427, 0.404167], control: u[0.772766, 0.441667])
        p.addQuadCurve(to: u[0.802092, 0.366667], control: u[0.790087, 0.366667])
        p.addQuadCurve(to: u[0.816241, 0.38869], control: u[0.810153, 0.366667])
        p.addQuadCurve(to: u[0.826445, 0.45119], control: u[0.822329, 0.410714])
        p.addLine(to: u[0.826445, 0.380952])
        p.addLine(to: u[0.853198, 0.380952])
        p.addLine(to: u[0.853198, 0.97619])
        p.addLine(to: u[0.827645, 0.97619])
        p.addLine(to: u[0.826959, 0.90119])
        p.addQuadCurve(to: u[0.81667, 0.967262], control: u[0.823015, 0.944048])
        p.addQuadCurve(to: u[0.802092, 0.990476], control: u[0.810324, 0.990476])
        p.closeSubpath()
        p.move(to: u[0.299606, 0.97619])
        p.addLine(to: u[0.299606, 0.142857])
        p.addLine(to: u[0.326359, 0.142857])
        p.addLine(to: u[0.326359, 0.452381])
        p.addQuadCurve(to: u[0.336649, 0.388095], control: u[0.330647, 0.409524])
        p.addQuadCurve(to: u[0.350026, 0.366667], control: u[0.342651, 0.366667])
        p.addQuadCurve(to: u[0.367518, 0.395833], control: u[0.360487, 0.366667])
        p.addQuadCurve(to: u[0.378066, 0.484524], control: u[0.37455, 0.425])
        p.addQuadCurve(to: u[0.381581, 0.636905], control: u[0.381581, 0.544048])
        p.addLine(to: u[0.381581, 0.97619])
        p.addLine(to: u[0.354828, 0.97619])
        p.addLine(to: u[0.354828, 0.671429])
        p.addQuadCurve(to: u[0.353284, 0.595833], control: u[0.354828, 0.62381])
        p.addQuadCurve(to: u[0.348825, 0.554762], control: u[0.351741, 0.567857])
        p.addQuadCurve(to: u[0.341965, 0.540476], control: u[0.34591, 0.541667])
        p.addQuadCurve(to: u[0.330304, 0.569643], control: u[0.334248, 0.539286])
        p.addQuadCurve(to: u[0.326359, 0.661905], control: u[0.326359, 0.6])
        p.addLine(to: u[0.326359, 0.97619])
        p.closeSubpath()
        p.move(to: u[0.010461, 0.97619])
        p.addLine(to: u[0.010461, 0.142857])
        p.addLine(to: u[0.037215, 0.142857])
        p.addLine(to: u[0.037215, 0.580952])
        p.addLine(to: u[0.063111, 0.380952])
        p.addLine(to: u[0.094495, 0.380952])
        p.addLine(to: u[0.062082, 0.638095])
        p.addLine(to: u[0.096724, 0.97619])
        p.addLine(to: u[0.065683, 0.97619])
        p.addLine(to: u[0.045104, 0.772619])
        p.addLine(to: u[0.037215, 0.833333])
        p.addLine(to: u[0.037215, 0.97619])
        p.closeSubpath()
        p.move(to: u[0.434574, 0.990476])
        p.addQuadCurve(to: u[0.410907, 0.950595], control: u[0.421197, 0.990476])
        p.addQuadCurve(to: u[0.394786, 0.840476], control: u[0.400617, 0.910714])
        p.addQuadCurve(to: u[0.388956, 0.678571], control: u[0.388956, 0.770238])
        p.addQuadCurve(to: u[0.394872, 0.515476], control: u[0.388956, 0.585714])
        p.addQuadCurve(to: u[0.411079, 0.405952], control: u[0.400789, 0.445238])
        p.addQuadCurve(to: u[0.434917, 0.366667], control: u[0.421369, 0.366667])
        p.addQuadCurve(to: u[0.456868, 0.407143], control: u[0.447093, 0.366667])
        p.addQuadCurve(to: u[0.472389, 0.527381], control: u[0.466644, 0.447619])
        p.addQuadCurve(to: u[0.478134, 0.72619], control: u[0.478134, 0.607143])
        p.addLine(to: u[0.416738, 0.72619])
        p.addQuadCurve(to: u[0.422826, 0.807738], control: u[0.417596, 0.777381])
        p.addQuadCurve(to: u[0.43526, 0.838095], control: u[0.428057, 0.838095])
        p.addQuadCurve(to: u[0.445978, 0.818452], control: u[0.441605, 0.838095])
        p.addQuadCurve(to: u[0.452067, 0.769048], control: u[0.450352, 0.79881])
        p.addLine(to: u[0.475733, 0.825])
        p.addQuadCurve(to: u[0.466044, 0.917857], control: u[0.472303, 0.880952])
        p.addQuadCurve(to: u[0.451724, 0.972619], control: u[0.459784, 0.954762])
        p.addQuadCurve(to: u[0.434574, 0.990476], control: u[0.443663, 0.990476])
        p.closeSubpath()
        p.move(to: u[0.485337, 0.97619])
        p.addLine(to: u[0.485337, 0.380952])
        p.addLine(to: u[0.510547, 0.380952])
        p.addLine(to: u[0.511576, 0.457143])
        p.addQuadCurve(to: u[0.522037, 0.390476], control: u[0.515863, 0.414286])
        p.addQuadCurve(to: u[0.535929, 0.366667], control: u[0.528211, 0.366667])
        p.addQuadCurve(to: u[0.55325, 0.395833], control: u[0.546218, 0.366667])
        p.addQuadCurve(to: u[0.563797, 0.484524], control: u[0.560281, 0.425])
        p.addQuadCurve(to: u[0.567313, 0.636905], control: u[0.567313, 0.544048])
        p.addLine(to: u[0.567313, 0.97619])
        p.addLine(to: u[0.540559, 0.97619])
        p.addLine(to: u[0.540559, 0.671429])
        p.addQuadCurve(to: u[0.539016, 0.595833], control: u[0.540559, 0.62381])
        p.addQuadCurve(to: u[0.534642, 0.554762], control: u[0.537472, 0.567857])
        p.addQuadCurve(to: u[0.527697, 0.540476], control: u[0.531813, 0.541667])
        p.addQuadCurve(to: u[0.516035, 0.569643], control: u[0.519979, 0.539286])
        p.addQuadCurve(to: u[0.512091, 0.661905], control: u[0.512091, 0.6])
        p.addLine(to: u[0.512091, 0.97619])
        p.closeSubpath()
        p.move(to: u[0.908764, 0.97619])
        p.addLine(to: u[0.908764, 0.380952])
        p.addLine(to: u[0.933974, 0.380952])
        p.addLine(to: u[0.935003, 0.457143])
        p.addQuadCurve(to: u[0.945464, 0.390476], control: u[0.93929, 0.414286])
        p.addQuadCurve(to: u[0.959355, 0.366667], control: u[0.951638, 0.366667])
        p.addQuadCurve(to: u[0.976676, 0.395833], control: u[0.969645, 0.366667])
        p.addQuadCurve(to: u[0.987223, 0.484524], control: u[0.983708, 0.425])
        p.addQuadCurve(to: u[0.990739, 0.636905], control: u[0.990739, 0.544048])
        p.addLine(to: u[0.990739, 0.97619])
        p.addLine(to: u[0.963986, 0.97619])
        p.addLine(to: u[0.963986, 0.671429])
        p.addQuadCurve(to: u[0.962442, 0.595833], control: u[0.963986, 0.62381])
        p.addQuadCurve(to: u[0.958069, 0.554762], control: u[0.960899, 0.567857])
        p.addQuadCurve(to: u[0.951123, 0.540476], control: u[0.955239, 0.541667])
        p.addQuadCurve(to: u[0.939461, 0.569643], control: u[0.943406, 0.539286])
        p.addQuadCurve(to: u[0.935517, 0.661905], control: u[0.935517, 0.6])
        p.addLine(to: u[0.935517, 0.97619])
        p.closeSubpath()
        p.move(to: u[0.252101, 0.990476])
        p.addQuadCurve(to: u[0.227662, 0.950595], control: u[0.238381, 0.990476])
        p.addQuadCurve(to: u[0.210942, 0.839881], control: u[0.216944, 0.910714])
        p.addQuadCurve(to: u[0.204939, 0.678571], control: u[0.204939, 0.769048])
        p.addQuadCurve(to: u[0.210942, 0.516667], control: u[0.204939, 0.586905])
        p.addQuadCurve(to: u[0.227491, 0.406548], control: u[0.216944, 0.446429])
        p.addQuadCurve(to: u[0.251758, 0.366667], control: u[0.238038, 0.366667])
        p.addQuadCurve(to: u[0.275939, 0.413095], control: u[0.264963, 0.366667])
        p.addQuadCurve(to: u[0.291717, 0.547619], control: u[0.286915, 0.459524])
        p.addLine(to: u[0.266335, 0.607143])
        p.addQuadCurve(to: u[0.260075, 0.560119], control: u[0.264449, 0.578571])
        p.addQuadCurve(to: u[0.250386, 0.541667], control: u[0.255702, 0.541667])
        p.addQuadCurve(to: u[0.241039, 0.558929], control: u[0.245069, 0.541667])
        p.addQuadCurve(to: u[0.234694, 0.607143], control: u[0.237009, 0.57619])
        p.addQuadCurve(to: u[0.232379, 0.678571], control: u[0.232379, 0.638095])
        p.addQuadCurve(to: u[0.234694, 0.749405], control: u[0.232379, 0.719048])
        p.addQuadCurve(to: u[0.241211, 0.797619], control: u[0.237009, 0.779762])
        p.addQuadCurve(to: u[0.250729, 0.815476], control: u[0.245412, 0.815476])
        p.addQuadCurve(to: u[0.260333, 0.796429], control: u[0.256045, 0.815476])
        p.addQuadCurve(to: u[0.266678, 0.746429], control: u[0.26462, 0.777381])
        p.addLine(to: u[0.29206, 0.805952])
        p.addQuadCurve(to: u[0.276196, 0.942857], control: u[0.287086, 0.895238])
        p.addQuadCurve(to: u[0.252101, 0.990476], control: u[0.265306, 0.990476])
        p.closeSubpath()
        p.move(to: u[0.181101, 0.990476])
        p.addQuadCurve(to: u[0.158378, 0.939881], control: u[0.165838, 0.990476])
        p.addQuadCurve(to: u[0.150918, 0.795238], control: u[0.150918, 0.889286])
        p.addLine(to: u[0.150918, 0.536905])
        p.addLine(to: u[0.137541, 0.536905])
        p.addLine(to: u[0.137541, 0.380952])
        p.addLine(to: u[0.150918, 0.380952])
        p.addLine(to: u[0.150918, 0.195238])
        p.addLine(to: u[0.177671, 0.195238])
        p.addLine(to: u[0.177671, 0.380952])
        p.addLine(to: u[0.197222, 0.380952])
        p.addLine(to: u[0.197222, 0.536905])
        p.addLine(to: u[0.177671, 0.536905])
        p.addLine(to: u[0.177671, 0.74881])
        p.addQuadCurve(to: u[0.179558, 0.80119], control: u[0.177671, 0.784524])
        p.addQuadCurve(to: u[0.185388, 0.817857], control: u[0.181444, 0.817857])
        p.addQuadCurve(to: u[0.18899, 0.8125], control: u[0.186932, 0.817857])
        p.addQuadCurve(to: u[0.192763, 0.79881], control: u[0.191048, 0.807143])
        p.addLine(to: u[0.202024, 0.934524])
        p.addQuadCurve(to: u[0.192163, 0.974405], control: u[0.197908, 0.958333])
        p.addQuadCurve(to: u[0.181101, 0.990476], control: u[0.186417, 0.990476])
        p.closeSubpath()
        p.move(to: u[0.707083, 0.97619])
        p.addLine(to: u[0.707083, 0.380952])
        p.addLine(to: u[0.733836, 0.380952])
        p.addLine(to: u[0.733836, 0.491667])
        p.addQuadCurve(to: u[0.747385, 0.407143], control: u[0.739153, 0.435714])
        p.addQuadCurve(to: u[0.764191, 0.378571], control: u[0.755617, 0.378571])
        p.addLine(to: u[0.764191, 0.559524])
        p.addQuadCurve(to: u[0.749357, 0.571429], control: u[0.756303, 0.559524])
        p.addQuadCurve(to: u[0.738124, 0.607738], control: u[0.742411, 0.583333])
        p.addQuadCurve(to: u[0.733836, 0.670238], control: u[0.733836, 0.632143])
        p.addLine(to: u[0.733836, 0.97619])
        p.closeSubpath()
        p.move(to: u[0.103241, 0.97619])
        p.addLine(to: u[0.103241, 0.380952])
        p.addLine(to: u[0.129995, 0.380952])
        p.addLine(to: u[0.129995, 0.97619])
        p.closeSubpath()
        p.move(to: u[0.86709, 0.97619])
        p.addLine(to: u[0.86709, 0.380952])
        p.addLine(to: u[0.893843, 0.380952])
        p.addLine(to: u[0.893843, 0.97619])
        p.closeSubpath()
        p.move(to: u[0.653233, 0.819048])
        p.addQuadCurve(to: u[0.662322, 0.80119], control: u[0.658378, 0.819048])
        p.addQuadCurve(to: u[0.668667, 0.751786], control: u[0.666267, 0.783333])
        p.addQuadCurve(to: u[0.671068, 0.678571], control: u[0.671068, 0.720238])
        p.addQuadCurve(to: u[0.668839, 0.605357], control: u[0.671068, 0.636905])
        p.addQuadCurve(to: u[0.662579, 0.555952], control: u[0.66661, 0.57381])
        p.addQuadCurve(to: u[0.653404, 0.538095], control: u[0.658549, 0.538095])
        p.addQuadCurve(to: u[0.644229, 0.555952], control: u[0.648259, 0.538095])
        p.addQuadCurve(to: u[0.637969, 0.605952], control: u[0.640199, 0.57381])
        p.addQuadCurve(to: u[0.63574, 0.678571], control: u[0.63574, 0.638095])
        p.addQuadCurve(to: u[0.637969, 0.751786], control: u[0.63574, 0.720238])
        p.addQuadCurve(to: u[0.644143, 0.80119], control: u[0.640199, 0.783333])
        p.addQuadCurve(to: u[0.653233, 0.819048], control: u[0.648088, 0.819048])
        p.closeSubpath()
        p.move(to: u[0.809124, 0.819048])
        p.addQuadCurve(to: u[0.817613, 0.803571], control: u[0.813926, 0.819048])
        p.addQuadCurve(to: u[0.823615, 0.758929], control: u[0.8213, 0.788095])
        p.addQuadCurve(to: u[0.826445, 0.694048], control: u[0.82593, 0.729762])
        p.addLine(to: u[0.826445, 0.663095])
        p.addQuadCurve(to: u[0.823615, 0.59881], control: u[0.82593, 0.627381])
        p.addQuadCurve(to: u[0.817527, 0.554167], control: u[0.8213, 0.570238])
        p.addQuadCurve(to: u[0.808952, 0.538095], control: u[0.813754, 0.538095])
        p.addQuadCurve(to: u[0.799777, 0.555952], control: u[0.803807, 0.538095])
        p.addQuadCurve(to: u[0.793432, 0.605357], control: u[0.795747, 0.57381])
        p.addQuadCurve(to: u[0.791116, 0.678571], control: u[0.791116, 0.636905])
        p.addQuadCurve(to: u[0.793517, 0.751786], control: u[0.791116, 0.720238])
        p.addQuadCurve(to: u[0.799949, 0.80119], control: u[0.795918, 0.783333])
        p.addQuadCurve(to: u[0.809124, 0.819048], control: u[0.803979, 0.819048])
        p.closeSubpath()
        p.move(to: u[0.116618, 0.304762])
        p.addQuadCurve(to: u[0.106071, 0.273214], control: u[0.110616, 0.304762])
        p.addQuadCurve(to: u[0.101526, 0.2], control: u[0.101526, 0.241667])
        p.addQuadCurve(to: u[0.106071, 0.125595], control: u[0.101526, 0.155952])
        p.addQuadCurve(to: u[0.116618, 0.095238], control: u[0.110616, 0.095238])
        p.addQuadCurve(to: u[0.127251, 0.125595], control: u[0.122792, 0.095238])
        p.addQuadCurve(to: u[0.13171, 0.2], control: u[0.13171, 0.155952])
        p.addQuadCurve(to: u[0.127251, 0.273214], control: u[0.13171, 0.241667])
        p.addQuadCurve(to: u[0.116618, 0.304762], control: u[0.122792, 0.304762])
        p.closeSubpath()
        p.move(to: u[0.417424, 0.602381])
        p.addLine(to: u[0.45018, 0.602381])
        p.addQuadCurve(to: u[0.446922, 0.545833], control: u[0.449494, 0.566667])
        p.addQuadCurve(to: u[0.440919, 0.516071], control: u[0.444349, 0.525])
        p.addQuadCurve(to: u[0.434059, 0.507143], control: u[0.437489, 0.507143])
        p.addQuadCurve(to: u[0.427199, 0.516071], control: u[0.430801, 0.507143])
        p.addQuadCurve(to: u[0.42094, 0.545833], control: u[0.423598, 0.525])
        p.addQuadCurve(to: u[0.417424, 0.602381], control: u[0.418282, 0.566667])
        p.closeSubpath()
        return p
    }
}

/// The flame tittle on the i of "brain", in the wordmark's box.
struct WordmarkFlame: Shape {
    func path(in rect: CGRect) -> Path {
        let u = BrandUnit(rect, aspect: BrandBox.wordmarkAspect)
        var p = Path()
        p.move(to: u[0.881961, 0.021429])
        p.addCurve(to: u[0.884814, 0.120428], control1: u[0.881721, 0.051365], control2: u[0.883205, 0.08449])
        p.addCurve(to: u[0.888456, 0.246886], control1: u[0.886561, 0.159435], control2: u[0.888456, 0.201751])
        p.addCurve(to: u[0.880462, 0.302383], control1: u[0.888456, 0.277536], control2: u[0.884877, 0.302383])
        p.addCurve(to: u[0.872467, 0.246886], control1: u[0.876046, 0.302383], control2: u[0.872467, 0.277536])
        p.addCurve(to: u[0.881961, 0.021429], control1: u[0.872467, 0.167109], control2: u[0.878963, 0.111611])
        p.closeSubpath()
        p.move(to: u[0.880712, 0.184451])
        p.addCurve(to: u[0.877464, 0.26076], control1: u[0.879962, 0.210466], control2: u[0.877464, 0.231277])
        p.addCurve(to: u[0.880462, 0.281571], control1: u[0.877464, 0.272254], control2: u[0.878806, 0.281571])
        p.addCurve(to: u[0.88346, 0.26076], control1: u[0.882117, 0.281571], control2: u[0.88346, 0.272254])
        p.addCurve(to: u[0.880712, 0.184451], control1: u[0.88346, 0.231277], control2: u[0.881211, 0.208731])
        p.closeSubpath()
        return p
    }
}

// MARK: - Colours

/// The oven's colours. `light` is icon.svg; `dark` is the dark app icon's oven (also the mark in dark mode);
/// `off` is the intro's first frame, lights off.
struct OvenPalette: Equatable {
    var body: Color
    var knob: Color
    var lamp: Color
    var handle: Color
    var window: Color
    var pot: Color

    static let light = OvenPalette(body: Color(brandHex: 0x161616), knob: Color(brandHex: 0x474747), lamp: Color(brandHex: 0xE4002B),
                                   handle: Color(brandHex: 0xCFCFCF), window: Color(brandHex: 0xFFE7A6), pot: Color(brandHex: 0x161616))
    static let dark = OvenPalette(body: Color(brandHex: 0x3A3A3C), knob: Color(brandHex: 0x636366), lamp: Color(brandHex: 0xFF2D48),
                                  handle: Color(brandHex: 0x98989D), window: Color(brandHex: 0xFFE7A6), pot: Color(brandHex: 0x161616))
    /// Intro, 0 to 440 ms: dark glass window, the lamp grey like the knobs.
    static let off = OvenPalette(body: Color(brandHex: 0x161616), knob: Color(brandHex: 0x474747), lamp: Color(brandHex: 0x474747),
                                 handle: Color(brandHex: 0xCFCFCF), window: Color(brandHex: 0x2C2C2E), pot: Color(brandHex: 0x161616))
}

/// The intro's light (intro.html): the window flashes to `flash`, its glow is two blurred copies of the window
/// clipped to the body, then it settles to the palette's window colour (#FFE7A6).
enum OvenLight {
    static let flash = Color(brandHex: 0xFFF8E6)
    static let glowWide = Color(brandHex: 0xFFD27A)    // opacity 0.75, blur = oven width x 46 / 600 (11.65 pt at 152 pt)
    static let glowTight = Color(brandHex: 0xFFF3CF)   // opacity 0.95, blur = oven width x 16 / 600 (4.05 pt at 152 pt)
    static let glowWideBlurPerWidth: CGFloat = 46.0 / 600.0
    static let glowTightBlurPerWidth: CGFloat = 16.0 / 600.0
}

extension Color {
    /// sRGB colour from 0xRRGGBB. Named so it cannot clash with a design-system initialiser.
    init(brandHex: UInt32) {
        self.init(.sRGB, red: Double((brandHex >> 16) & 0xFF) / 255, green: Double((brandHex >> 8) & 0xFF) / 255,
                  blue: Double(brandHex & 0xFF) / 255, opacity: 1)
    }
}

// MARK: - Composed views

/// The oven mark in colour, layered as icon.svg paints it (no ground). nil palette: `.light`, or `.dark` in dark mode.
/// Header: `OvenMark().frame(width: 28)`. Intro: `OvenMark(palette: ...).frame(width: 152)` plus `OvenGlow`.
struct OvenMark: View {
    var palette: OvenPalette? = nil
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let c: OvenPalette = palette ?? (colorScheme == .dark ? OvenPalette.dark : OvenPalette.light)
        ZStack {
            OvenBody().fill(c.body)
            OvenKnobs().fill(c.knob)
            OvenLamp().fill(c.lamp)
            OvenHandle().fill(c.handle)
            OvenWindow().fill(c.window)
            OvenPot().fill(c.pot)
        }
        .aspectRatio(BrandBox.ovenAspect, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The window's light spilling over the oven's face (intro beat at 510 ms). Put it in the oven's ZStack between
/// OvenHandle and OvenWindow, in the same frame. `amount` 0...1 drives both copies' opacity.
struct OvenGlow: View {
    var amount: Double

    var body: some View {
        GeometryReader { geo in
            let w = min(geo.size.width, geo.size.height * BrandBox.ovenAspect)
            ZStack {
                OvenWindow().fill(OvenLight.glowWide).opacity(0.75 * amount).blur(radius: w * OvenLight.glowWideBlurPerWidth)
                OvenWindow().fill(OvenLight.glowTight).opacity(0.95 * amount).blur(radius: w * OvenLight.glowTightBlurPerWidth)
            }
            .mask { OvenBody() }
        }
        .aspectRatio(BrandBox.ovenAspect, contentMode: .fit)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The lowercase wordmark: ink letters and the red flame tittle. nil colours: #161616 and #E4002B, or the night ink
/// #F2F2F2 and #FF2D48 in dark mode. Size it by height: `Wordmark().frame(height: 40)` is 277.7 x 40 pt.
struct Wordmark: View {
    var ink: Color? = nil
    var flame: Color? = nil
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        ZStack {
            WordmarkLetters().fill(ink ?? Color(brandHex: dark ? 0xF2F2F2 : 0x161616))
            WordmarkFlame().fill(flame ?? Color(brandHex: dark ? 0xFF2D48 : 0xE4002B))
        }
        .aspectRatio(BrandBox.wordmarkAspect, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Kitchen Brain"))
    }
}
