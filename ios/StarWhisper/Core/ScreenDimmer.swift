import UIKit

@MainActor
public final class ScreenDimmer {
    private var savedBrightness: CGFloat?

    public init() {}

    public func enterBedtimeDim(enabled: Bool) {
        UIApplication.shared.isIdleTimerDisabled = true
        guard enabled else { return }
        if savedBrightness == nil {
            savedBrightness = UIScreen.main.brightness
        }
        UIScreen.main.brightness = min(UIScreen.main.brightness, 0.18)
    }

    public func restore() {
        UIApplication.shared.isIdleTimerDisabled = false
        if let saved = savedBrightness {
            UIScreen.main.brightness = saved
            savedBrightness = nil
        }
    }
}
