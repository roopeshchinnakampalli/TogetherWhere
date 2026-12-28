import SwiftUI

extension Path {
    /// Reads the simple drawings below: M, L and C with absolute numbers, and Z
    init(drawing: String) {
        self.init()
        var numbers: [CGFloat] = []
        var command: Character = "M"
        func draw(_ path: inout Path) {
            switch command {
            case "M" where numbers.count == 2: path.move(to: CGPoint(x: numbers[0], y: numbers[1]))
            case "L" where numbers.count == 2: path.addLine(to: CGPoint(x: numbers[0], y: numbers[1]))
            case "C" where numbers.count == 6:
                path.addCurve(to: CGPoint(x: numbers[4], y: numbers[5]), control1: CGPoint(x: numbers[0], y: numbers[1]), control2: CGPoint(x: numbers[2], y: numbers[3]))
            default: return
            }
            numbers = []
        }
        for piece in drawing.split(separator: " ") {
            if let number = Double(piece) { numbers.append(number); draw(&self) } else if piece == "Z" { closeSubpath() } else if let letter = piece.first { command = letter }
        }
    }
}

/// Hills, water and a few trees, drawn 390 points wide and scaled to fit
struct Terrain: View {
    var lakes = ["M 250 -10 C 240 40 300 70 290 110 C 280 150 330 176 400 168 L 400 -10 Z", "M -10 420 C 60 440 96 470 90 500 C 84 530 30 560 -10 556 Z"]
    var trees: [(CGFloat, CGFloat, CGFloat)] = [(22, 262, 1), (372, 372, 1), (354, 392, 0.8), (18, 505, 0.9), (372, 640, 1), (300, 206, 0.8), (376, 196, 1), (20, 730, 1), (362, 738, 1)]
    var firstHill: CGFloat = 150

    var body: some View {
        Canvas { canvas, size in
            let scale = size.width / 390
            canvas.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.land))
            canvas.scaleBy(x: scale, y: scale)
            for y in stride(from: firstHill, to: size.height / scale + 60, by: 46) {
                let hill = Path(drawing: "M -20 \(y) C 80 \(y - 46) 150 \(y + 30) 240 \(y - 14) C 330 \(y - 58) 390 \(y - 60) 420 \(y - 20)")
                canvas.stroke(hill, with: .color(.contour), lineWidth: 2.5)
            }
            for lake in lakes { canvas.fill(Path(drawing: lake), with: .color(.water)) }
            for (x, y, size) in trees {
                var tree = canvas
                tree.translateBy(x: x, y: y)
                tree.scaleBy(x: size, y: size)
                tree.fill(Path(CGRect(x: -1.5, y: 10, width: 3, height: 5)), with: .color(.trunk))
                tree.fill(Path(drawing: "M 0 -16 L 8 0 L -8 0 Z M 0 -8 L 10 10 L -10 10 Z"), with: .color(.tree))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The flag at the end of the trail
struct TripFlag: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            Path(drawing: "M 10 48 L 10 4").stroke(Color.ink, style: StrokeStyle(lineWidth: 4, lineCap: .round))
            Path(drawing: "M 12 5 L 38 5 L 31 14 L 38 23 L 12 23 Z").fill(Color.trail)
        }
        .frame(width: 44, height: 50)
    }
}
