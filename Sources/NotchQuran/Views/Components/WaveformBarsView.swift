import SwiftUI

/// Subtle animated waveform bars shown in the LEFT collapsed notch wing while audio is playing.
struct WaveformBarsView: View {
    var isPlaying: Bool
    private let barCount = 4

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !isPlaying)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(spacing: 2.5) {
                ForEach(0..<barCount, id: \.self) { index in
                    let height = barHeight(for: index, at: t)
                    RoundedRectangle(cornerRadius: 1.25, style: .continuous)
                        .fill(index == 1 || index == 2 ? Theme.primaryText : Theme.primaryText.opacity(0.72))
                        .frame(width: 2.2, height: height)
                }
            }
            .frame(height: 14, alignment: .center)
        }
    }

    private func barHeight(for index: Int, at t: TimeInterval) -> CGFloat {
        guard isPlaying else { return 4.0 }
        let speeds: [Double] = [5.2, 6.8, 5.9, 7.4]
        let phases: [Double] = [0.0, 1.4, 2.7, 0.8]
        let val = (sin(t * speeds[index] + phases[index]) + 1.0) * 0.5
        return 4.0 + CGFloat(val) * 9.0
    }
}
