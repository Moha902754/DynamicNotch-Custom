internal import EventKit
import SwiftUI
internal import AppKit

struct NotchInteractiveBodyView: View {
    @ObservedObject var notchViewModel: NotchViewModel
    @ObservedObject var settingsViewModel: SettingsViewModel
    
    var body: some View {
        NotchSurfaceContainerView(
            notchViewModel: notchViewModel,
            settingsViewModel: settingsViewModel
        )
        .opacity(isVisiblyHiddenInFullscreen ? 0 : 1)
        .frame(
            width: notchViewModel.presentedNotchSize.width,
            height: notchViewModel.presentedNotchSize.height
        )
        .customNotchPressable(
            notchViewModel: notchViewModel,
            isPressed: $notchViewModel.isPressed,
            baseSize: notchViewModel.presentedNotchSize
        )
        .customNotchMouseSwipeable(
            notchViewModel: notchViewModel,
            isEnabled: shouldEnableNotchSwipeGestures
        )
        .customNotchSwipeDismissable(
            notchViewModel: notchViewModel,
            isEnabled: shouldEnableNotchSwipeGestures
        )
        .offset(y: notchViewModel.isDynamicIsland ? 6.5 : 1)
        .overlay(alignment: .topTrailing) {
            NotchDotView(notchViewModel: notchViewModel)
        }
        .contextMenu {
            NotchContextMenu(settingsViewModel: settingsViewModel)
        }
        .environment(\.colorScheme, .dark)
        .animation(notchViewModel.animations.strokeVisibility, value: notchViewModel.shouldRenderStroke)
        .animation(notchViewModel.animations.strokeVisibility, value: settingsViewModel.isShowNotchStrokeEnabled)
    }
    
    private var isVisiblyHiddenInFullscreen: Bool {
        guard notchViewModel.isDynamicIsland else { return false }
        guard settingsViewModel.application.isDynamicIslandHiddenInFullscreenEnabled else { return false }
        guard let screen = NSScreen.preferredNotchScreen(for: settingsViewModel) ?? NSScreen.main else { return false }
        return SkyLightOperator.shared.isFullscreenSpaceActive(on: screen) && !notchViewModel.hasDisplayedContent
    }
    
    private var shouldEnableNotchSwipeGestures: Bool {
        !(
            notchViewModel.isDisplayingExpandedLiveActivity &&
            notchViewModel.displayedContent?.id == NotchContentRegistry.DragAndDrop.trayActive.id
        )
    }
}

/// Small round bubble beside the pill that shows a background activity.
struct NotchDotView: View {
    @ObservedObject var notchViewModel: NotchViewModel
    private static let gap: CGFloat = 8

    private var activeDotContent: NotchContentProtocol? {
        guard !notchViewModel.isDisplayingExpandedLiveActivity else { return nil }
        return notchViewModel.dotContent
    }

    var body: some View {
        let size = notchViewModel.notchModel.baseHeight
        ZStack {
            if let content = activeDotContent {
                dotBubble(for: content, size: size)
            }
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.68, blendDuration: 0.2), value: activeDotContent?.id)
        .offset(x: size + Self.gap, y: notchViewModel.isDynamicIsland ? 6.5 : 1)
    }

    @MainActor
    @ViewBuilder
    private func dotBubble(for content: NotchContentProtocol, size: CGFloat) -> some View {
        content.dotView()
            .frame(width: size, height: size)
            .background(Circle().fill(Color.black))
            .overlay {
                if notchViewModel.shouldRenderStroke {
                    Circle().stroke(content.strokeColor.opacity(0.6), lineWidth: 1.5)
                }
            }
            .clipShape(Circle())
            .contentShape(Circle())
            .onTapGesture {
                if let link = content.windowLink {
                    link()
                }
            }
            .onLongPressGesture(minimumDuration: 0.35) {
                // Force the engine to swap to whatever content this dot represents
                if let downloadContent = content as? DownloadNotchContent {
                    notchViewModel.send(.showLiveActivity(downloadContent))
                } else {
                    // For Timer, Screen Recording, etc. — send a showLiveActivity event
                    notchViewModel.send(.showLiveActivity(content))
                }
                notchViewModel.setPreferredLiveActivity(id: content.id)
                // Expand after a tiny delay so the swap processes
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) {
                        notchViewModel.expandActiveLiveActivity()
                    }
                }
            }
            .id(content.id)
            .transition(.scale(scale: 0.15, anchor: .leading).combined(with: .opacity))
    }
}

struct DownloadDotIndicatorView: View {
    @ObservedObject var downloadViewModel: DownloadViewModel
    var body: some View {
        DownloadProgressIndicatorView(
            progress: downloadViewModel.primaryDownload?.progress ?? 0.08,
            indicatorStyle: .circle, barWidth: 34, barHeight: 4, circleSize: 16, circleLineWidth: 2.6, percentFontSize: 14
        )
    }
}

struct DownloadDotRingView: View {
    @ObservedObject var downloadViewModel: DownloadViewModel
    var notchViewModel: NotchViewModel? = nil
    @State private var showThumbnail = false
    @State private var isHovered = false
    @State private var pulseScale: CGFloat = 1.0

    private let ringSize: CGFloat = 17
    private let lineWidth: CGFloat = 2.6

    private var isFinished: Bool { downloadViewModel.isShowingCompletion && !downloadViewModel.didFailRecently }
    private var isFailed: Bool { downloadViewModel.isShowingCompletion && downloadViewModel.didFailRecently }
    private var progress: Double { downloadViewModel.combinedProgress }
    // Only show spinner if we ACTUALLY have active downloads, otherwise hide the ring completely
    private var isIndeterminate: Bool {
        !downloadViewModel.isShowingCompletion && 
        downloadViewModel.hasActiveDownloads && 
        progress < 0.01
    }

    private var isStalled: Bool {
        guard !downloadViewModel.isShowingCompletion, let primary = downloadViewModel.primaryDownload else { return false }
        return primary.bytesPerSecond == 0 && Date().timeIntervalSince(primary.lastUpdatedAt) > 4.0
    }

    private var ringColor: Color {
        if isFailed { return .red }
        if isFinished { return .green }
        if isStalled { return .orange }
        return Color.accentColor
    }

    private var displayPercent: String {
        if isFinished { return "100" }
        return "\(Int(progress * 100))"
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            ZStack {
                if isFinished, showThumbnail, let url = downloadViewModel.lastCompletedURL {
                    DownloadFileThumbnailView(url: url, size: 16)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                } else if isHovered {
                    HStack(spacing: 2) {
                        Image(systemName: "arrow.down")
                            .font(.system(size: 7, weight: .bold))
                            .foregroundStyle(.white)
                        Text("\(displayPercent)%")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.black.opacity(0.85)))
                    .overlay(Capsule().stroke(ringColor.opacity(0.6), lineWidth: 1))
                    // Increased width to 54 to fit "100%"
                    .frame(width: 54, height: 22)
                    .offset(x: 6)
                } else {
                    ringContent
                }

                // (Badge removed for cleaner UI)
            }
            .frame(width: isHovered ? 64 : ringSize + 4, height: isHovered ? 24 : ringSize + 4)
            .scaleEffect(pulseScale)
        }
        .onHover { hovering in
            withAnimation(.spring(response: 0.35, dampingFraction: 0.65)) {
                isHovered = hovering
            }
        }
        .onTapGesture {
            if downloadViewModel.isPersistent {
                // Instantly clear state and signal the notch to hide the dot
                downloadViewModel.dismissPersistentDot()
                if let notchVM = notchViewModel {
                    notchVM.send(.hideLiveActivity(id: NotchContentRegistry.Media.download.id))
                }
            }
        }
        .onChange(of: isFinished) { _, finished in
            if finished {
                showThumbnail = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) {
                    if downloadViewModel.isShowingCompletion && !downloadViewModel.didFailRecently {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.7)) { showThumbnail = true }
                    }
                }
            } else {
                showThumbnail = false
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.6), value: isFinished)
        .animation(.spring(response: 0.35, dampingFraction: 0.6), value: isFailed)
        .animation(.spring(response: 0.35, dampingFraction: 0.65), value: isHovered)
        .onAppear {
            if isStalled {
                withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) {
                    pulseScale = 1.15
                }
            }
        }
        .onChange(of: isStalled) { _, stalled in
            if stalled {
                withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) {
                    pulseScale = 1.15
                }
            } else {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    pulseScale = 1.0
                }
            }
        }
    }

    @ViewBuilder
    private var ringContent: some View {
        ZStack {
            Circle().stroke(ringColor.opacity(0.24), lineWidth: lineWidth)
            if isIndeterminate {
                DownloadSpinningArc(lineWidth: lineWidth)
            } else {
                Circle()
                    .trim(from: 0, to: (isFinished || isFailed) ? 1 : CGFloat(min(max(progress, 0.03), 1)))
                    .stroke(ringColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.3), value: progress)
            }

            if isFailed {
                Image(systemName: "exclamationmark").font(.system(size: 8.5, weight: .heavy)).foregroundStyle(Color.red)
            } else if isFinished {
                Image(systemName: "checkmark").font(.system(size: 8, weight: .heavy)).foregroundStyle(Color.green)
            } else {
                Image(systemName: "arrow.down").font(.system(size: 7.5, weight: .bold)).foregroundStyle(.white)
            }
        }
        .frame(width: ringSize, height: ringSize)
    }
}

private struct DownloadSpinningArc: View {
    let lineWidth: CGFloat
    @State private var spin = false
    var body: some View {
        Circle()
            .trim(from: 0, to: 0.28)
            .stroke(Color.white, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            .rotationEffect(.degrees(spin ? 360 : 0))
            .animation(.linear(duration: 0.9).repeatForever(autoreverses: false), value: spin)
            .onAppear { spin = true }
    }
}

struct ScreenRecordingDotView: View {
    @ObservedObject var viewModel: ScreenRecordingViewModel
    @State private var pulse = false
    var body: some View {
        ZStack {
            Circle().fill(Color.red.opacity(0.3)).frame(width: 15, height: 15).scaleEffect(pulse ? 1.25 : 0.85)
            Circle().fill(Color.red).frame(width: 8, height: 8)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

struct BluetoothDotView: View {
    @ObservedObject var bluetoothViewModel: BluetoothViewModel
    var body: some View {
        ZStack {
            BluetoothBatteryIndicatorView(batteryLevel: bluetoothViewModel.batteryLevel, circleSize: 17, circleLineWidth: 2.2, usesTintedTrackStroke: true)
            Image(systemName: bluetoothViewModel.deviceType.sfSymbol).font(.system(size: 7.5, weight: .semibold)).foregroundStyle(.white)
        }
    }
}

struct CalendarDotView: View {
    @ObservedObject var calendarViewModel: CalendarViewModel
    private var progress: CGFloat {
        guard let event = calendarViewModel.nextEvent else { return 0.5 }
        let remaining = max(0, event.startDate.timeIntervalSinceNow)
        return CGFloat(min(max(1.0 - (remaining / 900.0), 0.08), 1.0))
    }
    var body: some View {
        ZStack {
            Circle().stroke(Color.red.opacity(0.28), lineWidth: 2.2)
            Circle().trim(from: 0, to: progress).stroke(Color.red, style: StrokeStyle(lineWidth: 2.2, lineCap: .round)).rotationEffect(.degrees(-90))
            Image(systemName: "calendar").font(.system(size: 7.5, weight: .bold)).foregroundStyle(.white)
        }
        .frame(width: 17, height: 17)
    }
}

// MARK: - Notification System

struct NotificationDotView: View {
    var count: Int
    
    var body: some View {
        ZStack {
            Image(systemName: "bell.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white)
            
            if count > 0 {
                Text("\(count)")
                    .font(.system(size: 7, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 3)
                    .background(Capsule().fill(Color.red))
                    .offset(x: 6, y: -6)
            }
        }
    }
}

struct NotificationContent: NotchContentProtocol, DynamicIslandCustomizable {
    let id = NotchContentRegistry.Notifications.system.id
    var priority: Int { NotchContentRegistry.Notifications.system.priority }
    var supportsDot: Bool { true }
    var isExpandable: Bool { true }
    
    var count: Int
    var notchViewModel: NotchViewModel? = nil
    
    init(count: Int, notchViewModel: NotchViewModel? = nil) {
        self.count = count
        self.notchViewModel = notchViewModel
    }
    
    @MainActor
    func dotView() -> AnyView {
        AnyView(NotificationDotView(count: count))
    }
    
    func compactSize(baseWidth: CGFloat, baseHeight: CGFloat) -> CGSize {
        .init(width: baseWidth + 110, height: baseHeight)
    }
    
    func dynamicIslandSize(baseWidth: CGFloat, baseHeight: CGFloat) -> CGSize {
        .init(width: baseWidth + 110, height: baseHeight)
    }
    
    func expandedSize(baseWidth: CGFloat, baseHeight: CGFloat) -> CGSize {
        .init(width: baseWidth + 120, height: baseHeight + 60)
    }
    
    func expandedDynamicIslandSize(baseWidth: CGFloat, baseHeight: CGFloat) -> CGSize {
        .init(width: baseWidth + 100, height: baseHeight + 50)
    }
    
    func expandedCornerRadius(baseRadius: CGFloat) -> (top: CGFloat, bottom: CGFloat) {
        (top: 20, bottom: 38)
    }
    
    func expandedDynamicIslandCornerRadius(baseHeight: CGFloat) -> CGFloat {
        baseHeight * 0.5
    }
    
    @MainActor
    @Environment(\.isNotchlessScreen) var isNotchlessScreen
    @Environment(\.notchScale) var scale

    func compactView() -> AnyView {
        AnyView(
            HStack(spacing: 0) {
                // Left Wing: The Bell
                Image(systemName: "bell.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.red)
                
                Spacer(minLength: 0) // Skips over the black notch in the middle
                
                // Right Wing: A perfectly round count badge
                Text("\(count)")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(width: 16, height: 16)
                    .background(Circle().fill(Color.red.opacity(0.9)))
            }
            .padding(.horizontal, isNotchlessScreen ? 14.scaled(by: scale) : 24.scaled(by: scale))
        )
    }
    
    @MainActor
    func expandedView() -> AnyView {
        AnyView(NotificationExpandedView(count: count, notchViewModel: notchViewModel))
    }
}

struct NotificationExpandedView: View {
    let count: Int
    let notchViewModel: NotchViewModel?
    
    // Dummy data to simulate a list of notifications
    private var mockNotifications: [(String, String, String)] {
        if count == 1 {
            return [("message.fill", "Messages", "Just now")]
        }
        return [
            ("message.fill", "Messages", "Just now"),
            ("envelope.fill", "Mail", "5m ago")
        ]
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(0..<mockNotifications.count, id: \.self) { index in
                let item = mockNotifications[index]
                HStack(spacing: 10) {
                    Image(systemName: item.0)
                        .font(.system(size: 14))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.red.opacity(0.8)))
                    
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.1)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("New notification")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    
                    Spacer()
                    
                    Text(item.2)
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.4))
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .onTapGesture {
            guard let vm = notchViewModel else { return }
            let id = NotchContentRegistry.Notifications.system.id
            let content = vm.visibleActivities.first(where: { $0.id == id })
            
            vm.setPreferredLiveActivity(id: nil)
            if let content {
                vm.send(.hideLiveActivity(id: id))
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    vm.send(.showLiveActivity(content))
                }
            }
        }
    }
}
