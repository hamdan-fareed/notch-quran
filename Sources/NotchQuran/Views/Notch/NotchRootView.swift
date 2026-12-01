import SwiftUI

/// Rounded Lantern-style notch drawer shape:
/// When anchored to a physical notch, a black top stem sits behind the hardware notch
/// and flares smoothly with concave fillets into a generously rounded card below.
struct NotchCardShape: Shape {
    let notchWidth: CGFloat
    let notchHeight: CGFloat
    let isNotchScreen: Bool
    let cardCornerRadius: CGFloat
    let filletRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        guard isNotchScreen, notchHeight > 4 else {
            return RoundedRectangle(cornerRadius: cardCornerRadius, style: .continuous)
                .path(in: rect)
        }

        let r = min(cardCornerRadius, (rect.height - notchHeight) * 0.45, rect.width * 0.25)
        let f = min(filletRadius, notchHeight * 0.6, (rect.width - notchWidth) * 0.2)
        let cardTop = notchHeight
        let stemHalf = notchWidth * 0.5
        let midX = rect.midX
        let stemLeft = midX - stemHalf
        let stemRight = midX + stemHalf

        var p = Path()
        p.move(to: CGPoint(x: stemLeft, y: 0))
        p.addLine(to: CGPoint(x: stemRight, y: 0))

        p.addLine(to: CGPoint(x: stemRight, y: max(0, cardTop - f)))
        p.addQuadCurve(
            to: CGPoint(x: stemRight + f, y: cardTop),
            control: CGPoint(x: stemRight, y: cardTop)
        )

        p.addLine(to: CGPoint(x: rect.maxX - r, y: cardTop))
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: cardTop + r),
            control: CGPoint(x: rect.maxX, y: cardTop)
        )

        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX - r, y: rect.maxY),
            control: CGPoint(x: rect.maxX, y: rect.maxY)
        )

        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY - r),
            control: CGPoint(x: rect.minX, y: rect.maxY)
        )

        p.addLine(to: CGPoint(x: rect.minX, y: cardTop + r))
        p.addQuadCurve(
            to: CGPoint(x: rect.minX + r, y: cardTop),
            control: CGPoint(x: rect.minX, y: cardTop)
        )

        p.addLine(to: CGPoint(x: stemLeft - f, y: cardTop))
        p.addQuadCurve(
            to: CGPoint(x: stemLeft, y: max(0, cardTop - f)),
            control: CGPoint(x: stemLeft, y: cardTop)
        )

        p.closeSubpath()
        return p
    }
}

struct NotchRootView: View {
    @ObservedObject var appState: AppState
    let geometry: NotchGeometry

    static let wingWidth: CGFloat = 90
    static let drawerWidth: CGFloat = 532
    static let drawerCardHeight: CGFloat = 348

    static func drawerTotalHeight(for geometry: NotchGeometry) -> CGFloat {
        let topOffset = geometry.isNotchScreen ? geometry.notchHeight : 8
        return topOffset + drawerCardHeight
    }

    var body: some View {
        VStack(spacing: 0) {
            if appState.isDrawerOpen {
                expandedDrawer
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            } else if appState.isPlaying {
                symmetricalPlayingWings
                    .transition(.opacity)
            } else {
                idlePill
                    .transition(.opacity)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.spring(response: 0.25, dampingFraction: 0.86), value: appState.openTrigger)
        .animation(.easeInOut(duration: 0.18), value: appState.isPlaying)
    }

    // MARK: - Collapsed State: Idle / Paused & Over Full-Screen Apps
    private var idlePill: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(
                    width: geometry.notchWidth,
                    height: geometry.isNotchScreen ? geometry.notchHeight + 3 : 6
                )
            Capsule(style: .continuous)
                .fill(Theme.idlePill)
                .frame(width: 52, height: 4.5)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            appState.openTrigger = .shortcut
        }
    }

    // MARK: - Collapsed State: Audio Playing (Strictly Symmetrical Wings)
    private var symmetricalPlayingWings: some View {
        let totalWidth = Self.wingWidth * 2 + geometry.notchWidth
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: geometry.isNotchScreen ? 0 : 16,
            bottomLeadingRadius: 16,
            bottomTrailingRadius: 16,
            topTrailingRadius: geometry.isNotchScreen ? 0 : 16,
            style: .continuous
        )

        return HStack(spacing: 0) {
            // Left Wing (exact same width as Right Wing)
            HStack(spacing: 6) {
                WaveformBarsView(isPlaying: appState.isPlaying)
                Spacer(minLength: 0)
            }
            .padding(.leading, 12)
            .padding(.trailing, 6)
            .frame(width: Self.wingWidth, height: geometry.notchHeight)

            // Center Notch Bridge
            Color.clear
                .frame(width: geometry.notchWidth, height: geometry.notchHeight)

            // Right Wing (exact same width as Left Wing)
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                Text(appState.currentChapterName)
                    .font(Theme.font(size: 11.5, weight: .medium))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.leading, 6)
            .padding(.trailing, 12)
            .frame(width: Self.wingWidth, height: geometry.notchHeight)
        }
        .frame(width: totalWidth, height: geometry.notchHeight)
        .background(Theme.background)
        .clipShape(shape)
        .overlay(
            shape.stroke(Theme.rimSubtle, lineWidth: 1)
        )
        .contentShape(shape)
        .onTapGesture {
            appState.openTrigger = .shortcut
        }
    }

    // MARK: - Expanded Notch Drawer (532 × 348 Card, Zero Clipped Shadow)
    private var expandedDrawer: some View {
        let totalHeight = Self.drawerTotalHeight(for: geometry)
        let notchTop = geometry.isNotchScreen ? geometry.notchHeight : 0
        let shape = NotchCardShape(
            notchWidth: geometry.notchWidth,
            notchHeight: notchTop,
            isNotchScreen: geometry.isNotchScreen,
            cardCornerRadius: 28,
            filletRadius: 14
        )

        return Group {
            if geometry.isNotchScreen {
                VStack(spacing: 0) {
                    Color.clear
                        .frame(height: geometry.notchHeight)

                    LanternQuranView(
                        appState: appState,
                        dataStore: appState.dataStore,
                        audioPlayer: appState.audioPlayer,
                        isExpandedWindow: false,
                        onExpandOrCollapseWindow: {
                            appState.requestExpandWindow()
                        }
                    )
                    .frame(height: Self.drawerCardHeight)
                }
                .frame(width: Self.drawerWidth, height: totalHeight)
                .background(Theme.cardCanvas)
                .clipShape(shape)
                .overlay(shape.stroke(Theme.rimSubtle, lineWidth: 1))
                .shadow(color: Color.black.opacity(0.55), radius: 18, x: 0, y: 10)
            } else {
                LanternQuranView(
                    appState: appState,
                    dataStore: appState.dataStore,
                    audioPlayer: appState.audioPlayer,
                    isExpandedWindow: false,
                    onExpandOrCollapseWindow: {
                        appState.requestExpandWindow()
                    }
                )
                .frame(width: Self.drawerWidth, height: Self.drawerCardHeight)
                .background(Theme.cardCanvas)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(Theme.rimSubtle, lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.55), radius: 18, x: 0, y: 10)
                .padding(.top, 8)
            }
        }
    }
}
