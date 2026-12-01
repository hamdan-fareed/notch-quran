import AppKit
import SwiftUI

/// Unboxed Lantern-style verse row with fixed typography and fixed trailing padding
/// so hovering or switching active ayahs never alters font weight, wrapping, or row height.
struct VerseRowView: View {
    let verse: Verse
    let surahName: String
    let surahId: Int
    let isActive: Bool
    let soundEnabled: Bool
    let isCompact: Bool
    let onSelect: () -> Void

    @State private var isHovered = false
    @State private var justCopied = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button {
                SoundEffects.playClick(enabled: soundEnabled)
                onSelect()
            } label: {
                HStack(alignment: .top, spacing: isCompact ? 12 : 14) {
                    Text("\(verse.ayah)")
                        .font(Theme.font(size: isCompact ? 12 : 13, weight: .medium))
                        .foregroundStyle(isActive ? Theme.stormGreenNumber : (isHovered ? Theme.secondaryText : Theme.inactiveVerseNumber))
                        .frame(width: isCompact ? 22 : 26, alignment: .trailing)
                        .padding(.top, 1)

                    Text(verse.text)
                        .font(Theme.font(size: isCompact ? 13 : 14.5, weight: .regular))
                        .foregroundStyle(verseTextColor)
                        .lineSpacing(isCompact ? 3 : 4.5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.trailing, 28) // Constant reserved space so hover never reflows text
                }
                .padding(.vertical, isCompact ? 6 : 8.5)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                copyVerse()
            } label: {
                Image(systemName: justCopied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: isCompact ? 10 : 11, weight: .medium))
                    .foregroundStyle(Theme.primaryText)
                    .frame(width: 22, height: 22)
                    .background(Theme.surfaceControl)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(Theme.rimSubtle, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .padding(.top, isCompact ? 4 : 6)
            .padding(.trailing, 2)
            .opacity(isHovered || justCopied ? 1 : 0)
            .allowsHitTesting(isHovered || justCopied)
            .help("Copy verse")
        }
        .onHover { hovering in
            isHovered = hovering
        }
    }

    private var verseTextColor: Color {
        if isActive {
            return Theme.primaryText
        }
        if isHovered {
            return Color.white.opacity(0.76)
        }
        return Theme.inactiveVerseText
    }

    private func copyVerse() {
        SoundEffects.playClick(enabled: soundEnabled)
        let formatted = "\"\(verse.text)\" — \(surahName) \(surahId):\(verse.ayah)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(formatted, forType: .string)

        justCopied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            justCopied = false
        }
    }
}
