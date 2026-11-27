import SwiftUI

struct Wave: Shape {
    var offset: Angle
    var percent: Double
    // Amplitude as a fraction of height — layered waves use different values for depth
    var amplitudeFraction: CGFloat = 0.05

    var animatableData: Double {
        get { offset.degrees }
        set { offset = Angle(degrees: newValue) }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let waveHeight = amplitudeFraction * rect.height
        let yOffset    = rect.height * (1 - percent)
        let phase      = offset.radians

        p.move(to: CGPoint(x: 0, y: yOffset))
        // stride by 2 halves path complexity with imperceptible quality loss
        for x in stride(from: CGFloat(0), to: rect.width, by: 2) {
            let sine = sin(x / rect.width * 10 + phase)
            p.addLine(to: CGPoint(x: x, y: yOffset + waveHeight * sine))
        }
        p.addLine(to: CGPoint(x: rect.width, y: rect.height))
        p.addLine(to: CGPoint(x: 0, y: rect.height))
        p.closeSubpath()
        return p
    }
}
