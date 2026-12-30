import SwiftUI

struct BrandMark: View {
    // The same 24-unit outline as IconBook in the web client.
    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 24, y: size.height / 24)
            var path = Path()
            path.move(to: CGPoint(x: 4, y: 19.5))
            path.addArc(center: CGPoint(x: 6.5, y: 19.5), radius: 2.5, startAngle: .degrees(180),
                        endAngle: .degrees(270), clockwise: false)
            path.addLine(to: CGPoint(x: 20, y: 17))
            path.move(to: CGPoint(x: 6.5, y: 2))
            path.addLine(to: CGPoint(x: 20, y: 2))
            path.addLine(to: CGPoint(x: 20, y: 22))
            path.addLine(to: CGPoint(x: 6.5, y: 22))
            path.addArc(center: CGPoint(x: 6.5, y: 19.5), radius: 2.5, startAngle: .degrees(90),
                        endAngle: .degrees(180), clockwise: false)
            path.addLine(to: CGPoint(x: 4, y: 4.5))
            path.addArc(center: CGPoint(x: 6.5, y: 4.5), radius: 2.5, startAngle: .degrees(180),
                        endAngle: .degrees(270), clockwise: false)
            context.stroke(path, with: .color(.white), style: .init(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
        }
        .frame(width: 30, height: 30)
        .frame(width: 64, height: 64)
        .background(LinearGradient(colors: [Theme.lightPurple, Theme.deepPurple],
                                   startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 18))
        .shadow(color: Theme.purple.opacity(0.32), radius: 15, y: 6)
        .accessibilityHidden(true)
    }
}
