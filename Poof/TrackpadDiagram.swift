import SwiftUI

struct TrackpadDiagram: View {
    let touchCount: Int
    let highlighted: Bool
    @Environment(\.timeZone) private var timeZone

    // These marks show the contact count, not measured finger positions.
    private let positions = [
        CGPoint(x: 22, y: 21), CGPoint(x: 35, y: 14),
        CGPoint(x: 49, y: 17), CGPoint(x: 62, y: 25),
        CGPoint(x: 16, y: 42)
    ]

    var body: some View {
        let face = RoundedRectangle(cornerRadius: 8)
        face
            .fill(LinearGradient(colors: [Color(white: 0.36), Color(white: 0.19)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                TimelineView(.everyMinute) { context in
                    let theme = TouchTheme(on: context.date, timeZone: timeZone)
                    let palette = theme.colors
                    let colors = positions.indices.map { palette[$0 % palette.count] }
                    if highlighted {
                        let tint = LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
                        let edge = face.strokeBorder(tint, lineWidth: 1.5)
                        edge.blur(radius: 3)
                        edge
                    } else {
                        face.strokeBorder(.white.opacity(0.28))
                    }
                    if touchCount > positions.count {
                        Text("\(touchCount) fingers").foregroundStyle(.white)
                    } else {
                        ForEach(positions.indices, id: \.self) { index in
                            let touching = index < touchCount
                            Circle()
                                .fill(touching ? colors[index] : .clear)
                                .strokeBorder(.white.opacity(touching ? 0.35 : 0.55), lineWidth: 1)
                                .frame(width: 10, height: 10)
                                .position(positions[index])
                        }
                        if theme == .thanksgiving && touchCount == 5 {
                            Text("🦃")
                                .font(.title)
                                .position(x: 41, y: 38)
                                .accessibilityHidden(true)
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

    var colors: [Color] {
        switch self {
        case .standard: [Color(red: 0.2, green: 0.66, blue: 1)]
        case .christmas: [.red, .green]
        case .thanksgiving: [Color(red: 0.69, green: 0.42, blue: 0.24)]
        case .pride: [.red, .yellow, .green, .blue, .purple]
        }
    }
}
