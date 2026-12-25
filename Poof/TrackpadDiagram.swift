import SwiftUI

struct TrackpadDiagram: View {
    let touchCount: Int
    let highlighted: Bool
    @Environment(\.timeZone) private var timeZone

    var body: some View {
        let face = RoundedRectangle(cornerRadius: 8)
        face
            .fill(LinearGradient(colors: [Color(white: 0.36), Color(white: 0.19)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                TimelineView(.everyMinute) { context in
                    let theme = TouchTheme(on: context.date, timeZone: timeZone)
                    if highlighted {
                        let tint = LinearGradient(colors: theme.borderColors, startPoint: .leading, endPoint: .trailing)
                        let edge = face.strokeBorder(tint, lineWidth: 1.5)
                        edge.blur(radius: 3)
                        edge
                    } else {
                        face.strokeBorder(.white.opacity(0.28))
                    }
                    if touchCount > Finger.allCases.count {
                        Text("\(touchCount) fingers").foregroundStyle(.white)
                    } else if theme == .thanksgiving && touchCount == Finger.allCases.count {
                        HandTurkey()
                            .accessibilityHidden(true)
                    } else {
                        ForEach(Finger.allCases, id: \.self) { finger in
                            finger.mark(theme.color(for: finger), touching: finger.rawValue < touchCount)
                        }
                    }
                }
            }
            .frame(width: 82, height: 56)
            .background(face.fill(Color(white: 0.1)).offset(y: 1))
            .shadow(color: .black.opacity(0.18), radius: 2, y: 2)
    }
}

private enum TouchTheme {
    case standard, christmas, thanksgiving, pride

    init(on date: Date, timeZone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let day = calendar.dateComponents([.month, .day, .weekday, .weekdayOrdinal], from: date)
        switch (day.month, day.day, day.weekday, day.weekdayOrdinal) {
        case (12, 25, _, _): self = .christmas
        case (11, _, 5, 4): self = .thanksgiving // Fourth Thursday in November.
        case (6, _, _, _): self = .pride
        default: self = .standard
        }
    }

    var borderColors: [Color] {
        self == .christmas ? [.red, .green, .red, .green, .red] : Finger.allCases.map(color)
    }

    func color(for finger: Finger) -> Color {
        switch self {
        case .standard: Color(red: 0.2, green: 0.66, blue: 1)
        case .christmas: finger == .index || finger == .ring ? .red : .green
        case .thanksgiving: Color(red: 0.69, green: 0.42, blue: 0.24)
        case .pride: [.red, .yellow, .green, .blue, .purple][finger.rawValue]
        }
    }
}

// Contacts fill in this order. Positions illustrate the count.
private enum Finger: Int, CaseIterable {
    case index, middle, ring, little, thumb

    nonisolated var position: CGPoint {
        switch self {
        case .index: CGPoint(x: 22, y: 21)
        case .middle: CGPoint(x: 35, y: 14)
        case .ring: CGPoint(x: 49, y: 17)
        case .little: CGPoint(x: 62, y: 25)
        case .thumb: CGPoint(x: 16, y: 42)
        }
    }

    func mark(_ color: Color, touching: Bool = true) -> some View {
        Circle()
            .fill(touching ? color : .clear)
            .strokeBorder(.white.opacity(touching ? 0.35 : 0.55), lineWidth: 1)
            .frame(width: 10, height: 10)
            .position(position)
    }
}

private struct HandTurkey: View {
    var body: some View {
        let ink = Color(red: 1, green: 0.81, blue: 0.5)
        let pen = StrokeStyle(lineWidth: 1.2, lineJoin: .round)
        let brown = TouchTheme.thanksgiving.color(for: .thumb)
        feet.stroke(.orange, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        outline
            .fill(LinearGradient(colors: [.orange.opacity(0.25), brown.opacity(0.65)], startPoint: .top, endPoint: .bottom))
            .stroke(ink, style: pen)
        wing.fill(ink.opacity(0.3)).stroke(ink, style: pen)

        Finger.index.mark(.red)
        Finger.middle.mark(.orange)
        Finger.ring.mark(.yellow)
        Finger.little.mark(.orange)
        Finger.thumb.mark(brown)
        face
    }

    @ViewBuilder
    private var face: some View {
        let thumb = Finger.thumb.position
        Capsule()
            .fill(.red)
            .frame(width: 4, height: 7.5)
            .rotationEffect(.degrees(18))
            .position(x: thumb.x - 5, y: thumb.y + 4.5)
        Path { path in
            path.addLines([CGPoint(x: -5, y: -3), CGPoint(x: -12, y: 0), CGPoint(x: -4, y: 2)])
        }
        .offsetBy(dx: thumb.x, dy: thumb.y)
        .fill(.yellow)
        Circle()
            .fill(.black)
            .strokeBorder(.white, lineWidth: 1)
            .frame(width: 4.5, height: 4.5)
            .position(x: thumb.x - 1, y: thumb.y - 1)
    }

    private var outline: Path {
        Path { path in
            let radius: CGFloat = 6.3
            func trace(_ finger: Finger, from start: Double, to end: Double) {
                path.addArc(center: finger.position, radius: radius, startAngle: .degrees(start), endAngle: .degrees(end), clockwise: false)
            }

            trace(.thumb, from: 90, to: 284)
            path.addQuadCurve(to: CGPoint(x: 21.5, y: 32.5), control: CGPoint(x: 24, y: 37.5))
            trace(.index, from: 156, to: 345)
            path.addLine(to: CGPoint(x: 30, y: 28))
            path.addQuadCurve(to: CGPoint(x: 32, y: 28), control: CGPoint(x: 31.5, y: 31))
            trace(.middle, from: 168, to: 360)
            path.addLine(to: CGPoint(x: 40, y: 26))
            path.addQuadCurve(to: CGPoint(x: 42, y: 26), control: CGPoint(x: 41, y: 29))
            trace(.ring, from: 187, to: 376)
            path.addLine(to: CGPoint(x: 51, y: 29))
            path.addQuadCurve(to: CGPoint(x: 53, y: 30), control: CGPoint(x: 51, y: 32))
            trace(.little, from: 210, to: 395)
            path.addCurve(to: CGPoint(x: 42, y: 47.5), control1: CGPoint(x: 59, y: 41), control2: CGPoint(x: 57, y: 47.5))
            path.addCurve(to: CGPoint(x: 25, y: 45), control1: CGPoint(x: 31, y: 47.5), control2: CGPoint(x: 28, y: 42))
            let thumb = Finger.thumb.position
            path.addQuadCurve(to: CGPoint(x: thumb.x, y: thumb.y + radius), control: CGPoint(x: 20, y: thumb.y + radius))
            path.closeSubpath()
        }
    }

    private var wing: Path {
        Path { path in
            path.move(to: CGPoint(x: 49, y: 33.5))
            path.addCurve(to: CGPoint(x: 42, y: 42), control1: CGPoint(x: 23, y: 25), control2: CGPoint(x: 26, y: 48))
            path.addLine(to: CGPoint(x: 40, y: 40.5))
            path.addQuadCurve(to: CGPoint(x: 47, y: 38), control: CGPoint(x: 44, y: 41))
            path.addLine(to: CGPoint(x: 44, y: 37))
            path.closeSubpath()
        }
    }

    private var feet: Path {
        Path { path in
            for x: CGFloat in [36, 45] {
                path.move(to: CGPoint(x: x, y: 47.5))
                path.addLine(to: CGPoint(x: x, y: 50.5))
                path.addLine(to: CGPoint(x: x - 3, y: 51.5))
                path.move(to: CGPoint(x: x, y: 50.5))
                path.addLine(to: CGPoint(x: x + 1.5, y: 51.5))
            }
        }
    }
}
