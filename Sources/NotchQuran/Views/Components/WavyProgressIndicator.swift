import SwiftUI

/// Material You squiggly loading indicator:
/// Smooth animated sinusoidal wave drawn with rounded stroke caps in flat Storm Green (#113333)
/// with a subtle #FFFFFF highlight pulse (strictly zero gradients).
struct WavyProgressIndicator: View {
    var progress: Double? = nil
    var statusText: String? = nil
    var height: CGFloat = 14
    var lineWidth: CGFloat = 2.8

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    let midY = size.height / 2.0
                    let amplitude = max(2.2, (size.height - lineWidth * 2) * 0.38)
                    let wavelength: CGFloat = 22.0
                    let phase = CGFloat(t * 4.2)

                    let clampedProgress = progress.map { min(max($0, 0.04), 1.0) }
                    let activeEndX = clampedProgress.map { size.width * CGFloat($0) } ?? size.width

                    // Track (subtle #1A1A1A hairline) when determinate
                    if clampedProgress != nil {
                        var trackPath = Path()
                        trackPath.move(to: CGPoint(x: activeEndX, y: midY))
                        trackPath.addLine(to: CGPoint(x: size.width, y: midY))
                        context.stroke(
                            trackPath,
                            with: .color(Theme.hairlineBorder),
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                        )
                    }

                    // Storm Green (#113333) sinusoidal wave
                    let wavePath = makeWavePath(
                        startX: lineWidth,
                        endX: max(lineWidth + 2, activeEndX - lineWidth),
                        midY: midY,
                        amplitude: amplitude,
                        wavelength: wavelength,
                        phase: phase
                    )
                    context.stroke(
                        wavePath,
                        with: .color(Theme.stormGreen),
                        style: StrokeStyle(lineWidth: lineWidth + 0.6, lineCap: .round, lineJoin: .round)
                    )

                    // Subtle #FFFFFF crisp highlight traveling along the wave
                    let span = max(18.0, (activeEndX - lineWidth * 2) * 0.28)
                    let travelWidth = max(1.0, activeEndX - lineWidth * 2)
                    let normPos = (t * 0.65).truncatingRemainder(dividingBy: 1.0)
                    let hlStart = lineWidth + CGFloat(normPos) * max(0, travelWidth - span)
                    let hlEnd = min(activeEndX - lineWidth, hlStart + span)
                    if hlEnd > hlStart + 2 {
                        let highlightPath = makeWavePath(
                            startX: hlStart,
                            endX: hlEnd,
                            midY: midY,
                            amplitude: amplitude,
                            wavelength: wavelength,
                            phase: phase
                        )
                        context.stroke(
                            highlightPath,
                            with: .color(Theme.primaryText.opacity(0.65)),
                            style: StrokeStyle(lineWidth: max(1.4, lineWidth * 0.55), lineCap: .round, lineJoin: .round)
                        )
                    }
                }
            }
            .frame(height: height)

            if let statusText, !statusText.isEmpty {
                Text(statusText)
                    .font(Theme.font(size: 11, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
            }
        }
    }

    private func makeWavePath(
        startX: CGFloat,
        endX: CGFloat,
        midY: CGFloat,
        amplitude: CGFloat,
        wavelength: CGFloat,
        phase: CGFloat
    ) -> Path {
        var path = Path()
        guard endX > startX else { return path }
        let step: CGFloat = 1.5
        var x = startX
        var isFirst = true
        while x <= endX {
            let angle = (x / wavelength) * .pi * 2.0 - phase
            let y = midY + sin(angle) * amplitude
            if isFirst {
                path.move(to: CGPoint(x: x, y: y))
                isFirst = false
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
            x += step
        }
        let finalAngle = (endX / wavelength) * .pi * 2.0 - phase
        path.addLine(to: CGPoint(x: endX, y: midY + sin(finalAngle) * amplitude))
        return path
    }
}
