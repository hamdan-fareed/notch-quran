import SwiftUI

struct VerseListView: View {
    let verses: [Verse]
    let surahName: String
    let surahId: Int
    let currentAyah: Int
    let soundEnabled: Bool
    let isCompact: Bool
    let onSelectAyah: (Int) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: isCompact ? 4 : 6) {
                    ForEach(verses) { verse in
                        VerseRowView(
                            verse: verse,
                            surahName: surahName,
                            surahId: surahId,
                            isActive: verse.ayah == currentAyah,
                            soundEnabled: soundEnabled,
                            isCompact: isCompact,
                            onSelect: {
                                onSelectAyah(verse.ayah)
                            }
                        )
                        .id(verse.ayah)
                    }
                }
                .padding(.vertical, isCompact ? 10 : 14)
            }
            .mask(
                VStack(spacing: 0) {
                    LinearGradient(
                        colors: [.clear, .black],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 14)

                    Rectangle().fill(Color.black)

                    LinearGradient(
                        colors: [.black, .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 18)
                }
            )
            .onAppear {
                scrollToAyah(currentAyah, using: proxy, animated: false)
            }
            .onChange(of: currentAyah) { _, newAyah in
                scrollToAyah(newAyah, using: proxy, animated: true)
            }
            .onChange(of: surahId) { _, _ in
                scrollToAyah(currentAyah, using: proxy, animated: false)
            }
        }
    }

    private func scrollToAyah(_ ayah: Int, using proxy: ScrollViewProxy, animated: Bool) {
        guard verses.contains(where: { $0.ayah == ayah }) else { return }
        if animated {
            withAnimation(.easeInOut(duration: 0.25)) {
                proxy.scrollTo(ayah, anchor: .center)
            }
        } else {
            DispatchQueue.main.async {
                proxy.scrollTo(ayah, anchor: .center)
            }
        }
    }
}
