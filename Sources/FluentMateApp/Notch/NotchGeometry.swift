import AppKit
import CoreGraphics

public struct NotchMetrics: Equatable, Sendable {
    public static let defaultOverlayWidth: CGFloat = 390
    public static let compactOverlayWidth: CGFloat = 240
    public static let edgeMarginX: CGFloat = 16
    public static let edgeMarginTop: CGFloat = 12

    public let hasPhysicalNotch: Bool
    public let notchWidth: CGFloat
    public let notchHeight: CGFloat
    public let screenFrame: CGRect
    public let visibleFrame: CGRect

    public var compactSize: CGSize {
        CGSize(width: Self.compactOverlayWidth, height: 42)
    }

    public var expandedSize: CGSize {
        let clampedWidth = min(Self.defaultOverlayWidth, max(280, visibleFrame.width - (Self.edgeMarginX * 2)))
        return CGSize(width: clampedWidth, height: 120)
    }

    /// Anchors the floating Siri / Notification-style card at the top-right corner
    /// just beneath the menu bar, keeping the top edge steady as height changes.
    public func floatingPanelFrame(width: CGFloat, height: CGFloat) -> CGRect {
        let clampedWidth = min(width, max(260, visibleFrame.width - (Self.edgeMarginX * 2)))
        let clampedHeight = min(max(height, 42), max(120, visibleFrame.height - 60))
        let originX = visibleFrame.maxX - clampedWidth - Self.edgeMarginX
        let originY = visibleFrame.maxY - clampedHeight - Self.edgeMarginTop
        return CGRect(x: originX, y: originY, width: clampedWidth, height: clampedHeight)
    }

    public func panelFrame(forExpanded expanded: Bool, measuredHeight: CGFloat? = nil, preferredWidth: CGFloat? = nil) -> CGRect {
        if expanded {
            let w = preferredWidth ?? expandedSize.width
            let h = measuredHeight ?? expandedSize.height
            return floatingPanelFrame(width: w, height: h)
        }
        return floatingPanelFrame(width: compactSize.width, height: compactSize.height)
    }
}

public enum NotchGeometry {
    public static func currentMetrics(for screen: NSScreen? = nil) -> NotchMetrics {
        guard let target = screen ?? preferredScreen() else {
            let fallback = CGRect(x: 0, y: 0, width: 1440, height: 900)
            return NotchMetrics(
                hasPhysicalNotch: false,
                notchWidth: 0,
                notchHeight: 36,
                screenFrame: fallback,
                visibleFrame: fallback
            )
        }

        let safeTop = target.safeAreaInsets.top
        if safeTop > 0,
           let leftArea = target.auxiliaryTopLeftArea,
           let rightArea = target.auxiliaryTopRightArea {
            let gapWidth = max(140, target.frame.width - leftArea.width - rightArea.width)
            return NotchMetrics(
                hasPhysicalNotch: true,
                notchWidth: gapWidth,
                notchHeight: safeTop,
                screenFrame: target.frame,
                visibleFrame: target.visibleFrame
            )
        }

        return NotchMetrics(
            hasPhysicalNotch: false,
            notchWidth: 0,
            notchHeight: 36,
            screenFrame: target.frame,
            visibleFrame: target.visibleFrame
        )
    }

    public static func preferredScreen() -> NSScreen? {
        NSScreen.main ?? NSScreen.screens.first
    }
}
