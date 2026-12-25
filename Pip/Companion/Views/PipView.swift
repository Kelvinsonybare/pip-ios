import SwiftUI

/// Pip. Rendered fur (see design/render_pip.py) with a face drawn on top, so the
/// eyes, mouth and arms can move freely.
///
/// Decorative for VoiceOver: whatever Pip expresses is also said in words.
struct PipView: View {
    let mood: PipMood
    let width: CGFloat
    var coat = Coat.blue

    @Environment(\.reduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            figure(time)
        }
        .frame(width: width, height: width * PipArt.aspect)
        .accessibilityHidden(true)
    }

    private func figure(_ time: Double) -> some View {
        let pose = PipPose(mood)
        let unit = width / PipArt.width
        return ZStack {
            arm(raised: pose.leftArm, wave: pose.leftWave * sin(time * pose.pace))
            arm(raised: pose.rightArm, wave: pose.rightWave * sin(time * pose.pace + 0.6))
                .scaleEffect(x: -1)
            Image(.pipBody).resizable().modifier(CoatColour(coat: coat))
            PipFace(pose: pose, coat: coat, blink: blink(time), glance: glance(time), unit: unit)
        }
        // Breathing, from the feet up.
        .scaleEffect(x: 1 - 0.006 * sin(time * 2), y: 1 + 0.010 * sin(time * 2), anchor: .bottom)
        .rotationEffect(.degrees(1.2 * sin(time * 0.9)), anchor: .bottom)
        .rotationEffect(.degrees(pose.tilt), anchor: .bottom)
        .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: mood)
    }

    /// Two rotations on purpose: the pose is animated by SwiftUI, the wave is
    /// driven by the clock, and neither interrupts the other.
    private func arm(raised: Double, wave: Double) -> some View {
        Image(.pipArm).resizable()
            .modifier(CoatColour(coat: coat))
            .rotationEffect(.degrees(wave), anchor: PipArt.shoulder)
            .rotationEffect(.degrees(-14 - 94 * (1 - raised)), anchor: PipArt.shoulder)
    }

    /// 0 open, 1 closed.
    private func blink(_ time: Double) -> Double {
        guard !reduceMotion else { return 0 }
        let moment = time.truncatingRemainder(dividingBy: 4.2)
        return moment < 0.2 ? sin(moment / 0.2 * .pi) : 0
    }

    /// Eyes wander off now and then, and come back.
    private func glance(_ time: Double) -> Double {
        let moment = time.truncatingRemainder(dividingBy: 9)
        guard (5.0...6.4).contains(moment) else { return 0 }
        return min((moment - 5) / 0.12, (6.4 - moment) / 0.12, 1)
    }
}

/// Measurements shared with design/render_pip.py. Points are in the render's own
/// units, with (0, 0) at the middle of Pip's body and y pointing up.
enum PipArt {
    static let width: CGFloat = 2.95 * 1600 / 1800
    static let height: CGFloat = 2.95
    static let aspect = height / width
    static let centreY: CGFloat = 0.10

    static let top: CGFloat = 1.42
    static let eyes: CGFloat = 0.27
    static let chin: CGFloat = -0.36
    /// Where a panel cuts Pip off when they peek over it.
    static let waist: CGFloat = -0.40
    static let feet: CGFloat = -1.27

    static let eyeX: CGFloat = 0.40
    static let eyeSize = CGSize(width: 0.265, height: 0.25)
    static let shoulder = UnitPoint(x: 0.5 - 0.66 / width, y: 0.5 + (0.12 + centreY) / height)
    /// The part of the canvas that pip-lids covers.
    static let lids = CGRect(x: -0.75, y: -0.08, width: 1.5, height: 0.70)
}

struct PipPose {
    var leftArm = 0.0
    var rightArm = 1.0
    var leftWave = 2.0
    var rightWave = 11.0
    var pace = 5.0
    var tilt = 0.0
    var mouth = 0.6
    /// How far the cheeks push up into the eyes.
    var cheeks = 0.0
    var brows = 0.0
    /// How far the eyes are closed, besides blinking.
    var lids = 0.0
    var gaze = CGSize.zero

    init(_ mood: PipMood) {
        switch mood {
        case .greeting: break
        case .idle:
            (rightArm, rightWave, mouth) = (0, 2, 0.25)
        case .resting:
            (rightArm, leftWave, rightWave, mouth, tilt, lids) = (0, 1, 1, 0.12, 3, 1)
        case .thinking:
            // Looks up at the answer, one hand on its way to the chin.
            (rightArm, rightWave, pace, mouth, tilt, brows) = (0.25, 4, 3, 0.1, 5, 0.9)
            gaze = CGSize(width: -0.8, height: -0.9)
        case .encouraging:
            // Both hands out: come on, together.
            (leftArm, rightArm, leftWave, rightWave, pace, mouth) = (0.35, 0.65, 7, 9, 4, 0.7)
            (tilt, cheeks, brows) = (-4, 0.2, 0.7)
        case .curious:
            // Lower than resting, because leaning over lifts this arm above the panel.
            (rightArm, rightWave, mouth, tilt, brows) = (-0.2, 2, 0.35, -5, 0.6)
            gaze = CGSize(width: 0.2, height: -0.8)
        case .comforting:
            // Arms open for a hug.
            (leftArm, rightArm, leftWave, rightWave, pace, mouth) = (0.45, 0.45, 5, 5, 3, 0.5)
            (cheeks, brows) = (0.25, 0.7)
        case .starting:
            // One arm up and leaning in, ready to set off.
            (leftArm, leftWave, rightWave, pace, mouth, tilt, brows) = (0.1, 3, 14, 12, 0.8, 5, 0.8)
        case .happy:
            (leftArm, leftWave, rightWave, pace, mouth, cheeks, brows) = (1, 9, 9, 9, 0.9, 0.35, 0.5)
        case .celebrating:
            (leftArm, leftWave, rightWave, pace, mouth, cheeks, brows) = (1, 16, 16, 13, 1, 0.6, 1)
        }
    }
}

private struct PipFace: View {
    let pose: PipPose
    let coat: Coat
    let blink: Double
    let glance: Double
    let unit: CGFloat

    private var closed: Double { max(blink, pose.lids) }

    private let ink = Color(red: 0.07, green: 0.08, blue: 0.20)
    private let brow = Color(red: 0.13, green: 0.18, blue: 0.52)

    var body: some View {
        ZStack {
            ForEach([-1.0, 1.0], id: \.self) { side in
                pupil(side)
            }
            lids
            ForEach([-1.0, 1.0], id: \.self) { side in
                closedEye(side)
                eyebrow(side)
            }
            mouth
        }
    }

    private func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(
            x: (PipArt.width / 2 + x) * unit,
            y: (PipArt.height / 2 - (y - PipArt.centreY)) * unit)
    }

    private func pupil(_ side: Double) -> some View {
        let size = 0.29 * unit
        let gaze = CGSize(width: pose.gaze.width + glance, height: pose.gaze.height)
        return Circle()
            .fill(ink)
            .overlay(alignment: .topTrailing) {
                Circle().fill(.white).frame(width: size * 0.2).padding(size * 0.17)
            }
            .frame(width: size, height: size)
            // Slightly cross-eyed, which reads as looking at you.
            .position(at(side * (PipArt.eyeX - 0.05), PipArt.eyes - 0.01))
            .offset(x: gaze.width * 0.055 * unit, y: gaze.height * 0.055 * unit)
    }

    /// The same fur without eyes, showing only where a lid covers one.
    private var lids: some View {
        let frame = PipArt.lids
        return Image(.pipLids).resizable()
            .frame(width: frame.width * unit, height: frame.height * unit)
            .modifier(CoatColour(coat: coat))
            .mask {
                LidShape(blink: closed, cheeks: pose.cheeks)
                    .blur(radius: 0.02 * unit)
            }
            .position(at(frame.midX, frame.midY))
    }

    private func closedEye(_ side: Double) -> some View {
        Arc(depth: 0.5)
            .stroke(ink, style: StrokeStyle(lineWidth: 0.035 * unit, lineCap: .round))
            .frame(width: 0.34 * unit, height: 0.10 * unit)
            .position(at(side * PipArt.eyeX, PipArt.eyes - 0.08))
            .opacity(closed > 0.85 ? 1 : 0)
    }

    private func eyebrow(_ side: Double) -> some View {
        Capsule()
            .fill(brow)
            .modifier(CoatColour(coat: coat))
            .frame(width: 0.24 * unit, height: 0.075 * unit)
            .rotationEffect(.degrees(side * (9 - 5 * pose.brows)))
            .position(at(side * 0.42, 0.62))
            .offset(y: -0.05 * pose.brows * unit)
    }

    private var mouth: some View {
        let shape = MouthShape(open: pose.mouth)
        return ZStack {
            shape.fill(ink)
            Ellipse()
                .fill(Color(red: 0.95, green: 0.55, blue: 0.56))
                .frame(width: 0.22 * unit, height: 0.17 * unit)
                .offset(y: (0.13 * pose.mouth - 0.05) * unit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mask(shape)
            shape.stroke(ink, style: StrokeStyle(lineWidth: 0.03 * unit, lineJoin: .round))
        }
        .frame(width: 0.36 * unit, height: 0.30 * unit)
        .position(at(0, -0.06))
    }
}

/// A smile that opens downwards.
private struct MouthShape: Shape {
    var open: Double
    var animatableData: Double {
        get { open }
        set { open = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let bottom = rect.minY + rect.height * (0.25 + 1.05 * open)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.12))
        path.addCurve(
            to: CGPoint(x: rect.minX, y: rect.minY),
            control1: CGPoint(x: rect.maxX - rect.width * 0.06, y: bottom),
            control2: CGPoint(x: rect.minX + rect.width * 0.06, y: bottom))
        path.closeSubpath()
        return path
    }
}

private struct Arc: Shape {
    let depth: Double

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.midX, y: rect.minY + rect.height * 2 * depth))
        return path
    }
}

/// The parts of both eyes that are covered, within `PipArt.lids`.
private struct LidShape: Shape {
    var blink: Double
    var cheeks: Double
    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(blink, cheeks) }
        set { (blink, cheeks) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        guard blink > 0.01 || cheeks > 0.01 else { return Path() }
        let unit = rect.width / PipArt.lids.width
        let eye = CGSize(width: PipArt.eyeSize.width * 1.24 * unit, height: PipArt.eyeSize.height * 1.24 * unit)
        let y = (PipArt.lids.maxY - PipArt.eyes) * unit
        var path = Path()
        for side in [-1.0, 1.0] {
            let centre = CGPoint(x: rect.midX + side * PipArt.eyeX * unit, y: y)
            let ellipse = Path(ellipseIn: CGRect(
                x: centre.x - eye.width, y: centre.y - eye.height,
                width: eye.width * 2, height: eye.height * 2))
            // The upper lid does most of the work and stops where the lower starts.
            let lower = centre.y + eye.height * (1 - 0.75 * cheeks)
            let upper = centre.y - eye.height + (lower - centre.y + eye.height) * blink
            var covered = Path()
            if blink > 0.01 {
                covered.addRect(CGRect(
                    x: centre.x - eye.width, y: centre.y - eye.height,
                    width: eye.width * 2, height: upper - centre.y + eye.height))
            }
            if cheeks > 0.01 {
                // Bulges upwards, like a cheek.
                covered.addEllipse(in: CGRect(
                    x: centre.x - eye.width * 1.5, y: lower,
                    width: eye.width * 3, height: eye.height * 2.4))
            }
            path.addPath(ellipse.intersection(covered))
        }
        return path
    }
}

/// The same fur in another colour. Leaves white, black and grey as they are.
private struct CoatColour: ViewModifier {
    let coat: Coat

    func body(content: Content) -> some View {
        if coat == .blue {
            content
        } else {
            content.hueRotation(.degrees(coat.turn)).saturation(coat.saturation).brightness(coat.brightness)
        }
    }
}

private extension Coat {
    /// How far around the colour wheel from blue.
    var turn: Double {
        switch self {
        case .blue: 0
        case .violet: 45
        case .mint: -90
        case .peach: 150
        }
    }
    var saturation: Double {
        switch self {
        case .blue: 1
        case .violet: 0.8
        case .mint: 0.7
        case .peach: 1.1
        }
    }
    var brightness: Double {
        switch self {
        case .blue: 0
        case .violet: 0.02
        case .mint, .peach: 0.06
        }
    }
}

#Preview {
    ScrollView {
        ForEach(PipMood.allCases, id: \.self) { PipView(mood: $0, width: 200) }
        ForEach(Coat.allCases, id: \.self) { PipView(mood: .greeting, width: 200, coat: $0) }
    }
}
