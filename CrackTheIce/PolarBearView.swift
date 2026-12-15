import SwiftUI

/// A little polar bear seen from above, facing up. Rotate it to face other directions.
/// Placeholder art, drawn with shapes so it scales cleanly and is easy to swap out.
struct PolarBearView: View {
    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            let origin = CGPoint(x: (size.width - s) / 2, y: (size.height - s) / 2)
            func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
                CGRect(x: origin.x + x * s, y: origin.y + y * s, width: w * s, height: h * s)
            }
            let fur = Color(hex: 0xFBFCFD)
            let shade = Color(hex: 0xC9D6DF)
            let outline = Color(hex: 0x51606B)
            let line = max(1, s * 0.035)

            // Shadow.
            context.fill(Ellipse().path(in: r(0.2, 0.3, 0.64, 0.68)), with: .color(.black.opacity(0.22)))

            // Paws peeking out from under the body.
            for paw in [r(0.17, 0.36, 0.17, 0.17), r(0.66, 0.36, 0.17, 0.17),
                        r(0.2, 0.74, 0.17, 0.17), r(0.63, 0.74, 0.17, 0.17)] {
                context.fill(Ellipse().path(in: paw), with: .color(fur))
                context.stroke(Ellipse().path(in: paw), with: .color(outline), lineWidth: line)
            }

            // Body and tail.
            context.fill(Ellipse().path(in: r(0.42, 0.86, 0.16, 0.12)), with: .color(fur))
            context.stroke(Ellipse().path(in: r(0.42, 0.86, 0.16, 0.12)), with: .color(outline), lineWidth: line)
            let body = Ellipse().path(in: r(0.22, 0.32, 0.56, 0.6))
            context.fill(body, with: .color(fur))
            context.fill(Ellipse().path(in: r(0.3, 0.55, 0.4, 0.33)), with: .color(shade.opacity(0.45)))
            context.stroke(body, with: .color(outline), lineWidth: line)

            // Ears.
            for ear in [r(0.27, 0.08, 0.14, 0.14), r(0.59, 0.08, 0.14, 0.14)] {
                context.fill(Ellipse().path(in: ear), with: .color(fur))
                context.stroke(Ellipse().path(in: ear), with: .color(outline), lineWidth: line)
                context.fill(Ellipse().path(in: ear.insetBy(dx: ear.width * 0.3, dy: ear.height * 0.3)),
                             with: .color(shade))
            }

            // Head, muzzle, nose and eyes.
            let head = Ellipse().path(in: r(0.29, 0.1, 0.42, 0.36))
            context.fill(head, with: .color(fur))
            context.stroke(head, with: .color(outline), lineWidth: line)
            context.fill(Ellipse().path(in: r(0.39, 0.02, 0.22, 0.18)), with: .color(fur))
            context.stroke(Ellipse().path(in: r(0.39, 0.02, 0.22, 0.18)), with: .color(outline), lineWidth: line)
            context.fill(Ellipse().path(in: r(0.45, 0.02, 0.1, 0.07)), with: .color(Color(hex: 0x1E2328)))
            context.fill(Ellipse().path(in: r(0.36, 0.2, 0.07, 0.07)), with: .color(Color(hex: 0x1E2328)))
            context.fill(Ellipse().path(in: r(0.57, 0.2, 0.07, 0.07)), with: .color(Color(hex: 0x1E2328)))
        }
        .accessibilityLabel("Polar bear")
    }
}

#Preview {
    HStack {
        ForEach([0.0, 90, 180, 270], id: \.self) { angle in
            PolarBearView().frame(width: 80, height: 80).rotationEffect(.degrees(angle))
        }
    }
    .padding()
    .background(Color(hex: 0x5FAED9))
}
